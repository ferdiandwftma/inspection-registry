// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {InspectionRegistryV2} from "./InspectionRegistryV2.sol";
import {VmWeek10} from "./InspectionRegistryV2.t.sol";

/// Perubahan individual minggu ke-10 — Pilihan B: alasan pencabutan yang bisa diaudit.
///
/// Catatan: V1 minggu ke-9 belum menyimpan alasan pencabutan. Penyimpanan alasan
/// (`revocationReasons`) dan event `InspectionRevoked` berasal dari kode acuan V2,
/// jadi tidak diklaim sebagai fitur baru. Kontribusi individual adalah test berikut.
///
/// Expected behavior (ditulis sebelum coding):
/// 1. revoke yang sah memancarkan InspectionRevoked(id, reasonHash, actor) dengan
///    id dan actor sebagai topic indexed, reasonHash di data, sama dengan storage.
/// 2. Percobaan revoke kedua (status sudah REVOKED) ditolak dengan
///    InvalidStatus(id, APPROVED, REVOKED); alasan asli, record, dan log tidak berubah.
/// 3. Alasan disimpan per inspeksi: mencabut ID kedua tidak menimpa alasan ID pertama.
contract InspectionRegistryV2RevocationReasonTest {
    VmWeek10 constant vm = VmWeek10(address(uint160(uint256(keccak256("hevm cheat code")))));

    InspectionRegistryV2 registry;
    address constant VENDOR = address(0xBEEF);
    address constant REGULATOR = address(0xCAFE);
    bytes32 constant VENDOR_ROLE = keccak256("VENDOR_ROLE");
    bytes32 constant LIFT = keccak256("LIFT-01");
    bytes32 constant ESCALATOR = keccak256("ESC-07");
    bytes32 constant EVIDENCE = keccak256("report-v1");
    bytes32 constant REASON = keccak256("sertifikat-kedaluwarsa");
    bytes32 constant REASON_2 = keccak256("alasan-pengganti");

    function setUp() public {
        vm.warp(1000);
        registry = new InspectionRegistryV2(address(this), REGULATOR);
        registry.grantRole(VENDOR_ROLE, VENDOR);
    }

    function _approved(bytes32 id) internal {
        vm.prank(VENDOR);
        registry.submit(id, EVIDENCE);
        vm.prank(REGULATOR);
        registry.approve(id);
    }

    function _snapshot(bytes32 id) internal view returns (bytes32) {
        (address v, bytes32 e, InspectionRegistryV2.Status s, uint64 t) = registry.records(id);
        return keccak256(abi.encode(v, e, s, t, registry.revocationReasons(id)));
    }

    /// Positif: event pencabutan memuat ID, actor, dan reasonHash yang sama dengan storage.
    function testRevokeEmitsReasonEventMatchingStorage() public {
        _approved(LIFT);
        vm.recordLogs();
        vm.prank(REGULATOR);
        registry.revoke(LIFT, REASON);
        VmWeek10.Log[] memory logs = vm.getRecordedLogs();

        bytes32 sig = keccak256("InspectionRevoked(bytes32,bytes32,address)");
        uint256 found;
        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].topics.length > 0 && logs[i].topics[0] == sig) {
                found++;
                require(logs[i].emitter == address(registry), "wrong emitter");
                require(logs[i].topics.length == 3, "wrong topic count");
                require(logs[i].topics[1] == LIFT, "wrong id");
                require(logs[i].topics[2] == bytes32(uint256(uint160(REGULATOR))), "wrong actor");
                require(abi.decode(logs[i].data, (bytes32)) == REASON, "wrong logged reason");
            }
        }
        require(found == 1, "expected exactly one InspectionRevoked");
        require(registry.revocationReasons(LIFT) == REASON, "reason not stored");
    }

    /// Negatif: revoke kedua ditolak; alasan asli dan seluruh record tetap, tanpa log.
    function testSecondRevokeRejectedKeepsOriginalReason() public {
        _approved(LIFT);
        vm.prank(REGULATOR);
        registry.revoke(LIFT, REASON);
        bytes32 beforeRecord = _snapshot(LIFT);

        vm.warp(2000);
        vm.recordLogs();
        vm.prank(REGULATOR);
        (bool ok, bytes memory data) = address(registry).call(
            abi.encodeCall(registry.revoke, (LIFT, REASON_2))
        );
        require(!ok, "second revoke accepted");
        require(keccak256(data) == keccak256(abi.encodeWithSelector(
            InspectionRegistryV2.InvalidStatus.selector,
            LIFT, InspectionRegistryV2.Status.APPROVED, InspectionRegistryV2.Status.REVOKED
        )), "wrong error");
        require(vm.getRecordedLogs().length == 0, "unexpected log");
        require(registry.revocationReasons(LIFT) == REASON, "original reason overwritten");
        require(_snapshot(LIFT) == beforeRecord, "record changed");
    }

    /// Positif: alasan disimpan per ID dan tidak saling menimpa.
    function testReasonsAreStoredPerInspection() public {
        _approved(LIFT);
        _approved(ESCALATOR);
        vm.prank(REGULATOR);
        registry.revoke(LIFT, REASON);
        vm.prank(REGULATOR);
        registry.revoke(ESCALATOR, REASON_2);

        require(registry.revocationReasons(LIFT) == REASON, "first reason changed");
        require(registry.revocationReasons(ESCALATOR) == REASON_2, "second reason wrong");
    }
}
