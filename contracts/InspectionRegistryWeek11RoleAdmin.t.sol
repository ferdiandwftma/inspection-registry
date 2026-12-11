// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {InspectionRegistryV2} from "./InspectionRegistryV2.sol";
import {VmWeek10} from "./InspectionRegistryV2.t.sol";

/// Regression test individual minggu ke-11 (test-driven correction).
///
/// Temuan review: tidak ada test yang mencoba `revokeRole` oleh caller non-admin.
/// Mutasi M3 (override `revokeRole` tanpa `onlyRole(getRoleAdmin(role))`) lolos dari
/// seluruh 35 test (lihat bukti/minggu-11/07). Akibatnya vendor atau orang luar bisa
/// mencabut regulator dan menghentikan seluruh proses approve/revoke.
///
/// Requirement: hanya DEFAULT_ADMIN_ROLE yang boleh mencabut REGULATOR_ROLE.
contract InspectionRegistryWeek11RoleAdminTest {
    VmWeek10 constant vm = VmWeek10(address(uint160(uint256(keccak256("hevm cheat code")))));

    InspectionRegistryV2 registry;
    address constant VENDOR = address(0xBEEF);
    address constant REGULATOR = address(0xCAFE);
    address constant STRANGER = address(0xBAD);
    bytes32 constant VENDOR_ROLE = keccak256("VENDOR_ROLE");
    bytes32 constant REGULATOR_ROLE = keccak256("REGULATOR_ROLE");
    bytes32 constant DEFAULT_ADMIN_ROLE = 0x00;
    bytes32 constant ID = keccak256("LIFT-01");

    function setUp() public {
        vm.warp(1000);
        registry = new InspectionRegistryV2(address(this), REGULATOR);
        registry.grantRole(VENDOR_ROLE, VENDOR);
    }

    function _unauthorized(address caller, bytes32 role) internal pure returns (bytes memory) {
        return abi.encodeWithSignature(
            "AccessControlUnauthorizedAccount(address,bytes32)", caller, role
        );
    }

    /// Negatif: vendor, orang luar, dan regulator sendiri tidak bisa memakai revokeRole
    /// untuk mencabut REGULATOR_ROLE. Membership tetap, dan regulator tetap bisa bekerja.
    function testNonAdminCannotRevokeRegulatorRole() public {
        address[3] memory callers = [VENDOR, STRANGER, REGULATOR];
        for (uint256 i = 0; i < callers.length; i++) {
            vm.recordLogs();
            vm.prank(callers[i]);
            (bool ok, bytes memory data) = address(registry).call(
                abi.encodeCall(registry.revokeRole, (REGULATOR_ROLE, REGULATOR))
            );
            require(!ok, "non-admin revoked regulator");
            require(keccak256(data) == keccak256(_unauthorized(callers[i], DEFAULT_ADMIN_ROLE)), "wrong error");
            require(vm.getRecordedLogs().length == 0, "unexpected log");
            require(registry.hasRole(REGULATOR_ROLE, REGULATOR), "membership changed");
        }

        vm.prank(VENDOR);
        registry.submit(ID, keccak256("report-v1"));
        vm.prank(REGULATOR);
        registry.approve(ID);
        (,, InspectionRegistryV2.Status status,) = registry.records(ID);
        require(status == InspectionRegistryV2.Status.APPROVED, "regulator blocked");
    }

    /// Positif (pembanding): admin tetap bisa mencabut regulator, dan setelah itu
    /// regulator lama ditolak saat approve.
    function testAdminRevokeRegulatorTakesEffect() public {
        registry.revokeRole(REGULATOR_ROLE, REGULATOR);
        require(!registry.hasRole(REGULATOR_ROLE, REGULATOR), "role still held");

        vm.prank(VENDOR);
        registry.submit(ID, keccak256("report-v1"));
        vm.prank(REGULATOR);
        (bool ok, bytes memory data) = address(registry).call(abi.encodeCall(registry.approve, (ID)));
        require(!ok, "revoked regulator approved");
        require(keccak256(data) == keccak256(_unauthorized(REGULATOR, REGULATOR_ROLE)), "wrong error");
    }
}
