# InspectionRegistry

Praktikum Blockchain & Distributed Ledger Technology

| | |
|---|---|
| Nama | Ferdian Dwi Ditama |
| NIM | 2313000004 |
| URL repo | https://github.com/ferdiandwftma/inspection-registry |

## Lingkungan

| Komponen | Versi |
|---|---|
| Node.js | v22.23.5 |
| npm | 10.9.9 |
| Hardhat | 3.25.0 (template `node-test-runner-viem`) |
| Solidity | 0.8.39 (kompatibel `pragma ^0.8.24`) |
| OpenZeppelin Contracts | 5.4.0 (versi dipatok) |

Dikerjakan di laptop bersama (milik rekan praktikum) dalam folder terpisah `~/blockchain-lab-ferdian/` dengan identitas git sendiri.

`hardhat.config.ts` punya variabel opsional `SOLC_PATH` untuk compiler lokal. Pada pengerjaan di laptop variabel ini tidak dipakai; Hardhat mengunduh solc sendiri.

## Cara menjalankan ulang

```bash
npm ci
npx hardhat compile
npx hardhat test solidity
npx hardhat run scripts/week10-scenario.ts   # opsional: skenario manual 10 langkah
```

---

## Minggu ke-9: V1 (baseline)

Commit `418710d` (branch `main`): `InspectionRegistry.sol` dengan satu regulator `immutable`, `submit` terbuka untuk semua address, error tanpa konteks, dan `revoke(id)` tanpa alasan. Ada 4 test dasar; hasilnya 4 passing (`bukti/minggu-10/00-baseline-v1.txt`).

V1 dibuat ulang dari deskripsi di panduan minggu ke-10 karena file minggu ke-9 tidak tersedia. File V1 tidak diubah sesudahnya.

---

## Minggu ke-10: kontrol akses dan correctness (V2)

Branch `praktikum/minggu-10` · baseline `418710d` · V2 acuan `f4d32f0` · final: commit terakhir branch ini.

### V1 dibanding V2

| | V1 | V2 |
|---|---|---|
| Siapa boleh submit | semua address | pemegang `VENDOR_ROLE` |
| Approve / revoke | satu `regulator` tetap | pemegang `REGULATOR_ROLE`, dapat diganti admin |
| Pengelola role | tidak ada | `DEFAULT_ADMIN_ROLE` (grant/revoke) |
| Cek state | `if` di tiap fungsi | modifier `atStatus(id, expected)` |
| Error | `Unauthorized()`, `InvalidStatus()` | `AccessControlUnauthorizedAccount`, `InvalidStatus(id, expected, actual)`, `ZeroAddress`, `EmptyId`, `EmptyEvidence`, `EmptyReason` |
| Event | `StatusChanged(id, status)` | `StatusChanged(id, from, to, actor)`, `InspectionRevoked(id, reasonHash, actor)` |
| Pencabutan | `revoke(id)` | `revoke(id, reasonHash)`, alasan wajib diisi dan disimpan |

**ABI yang berubah:** constructor kini `(admin_, regulator_)`, `revoke` mendapat parameter kedua, topic0 `StatusChanged` berubah karena parameternya bertambah, getter `regulator()` hilang, dan ada fungsi `AccessControl` baru. V2 di-deploy sebagai kontrak baru, bukan upgrade, sehingga data V1 tidak ikut.

### Role dan transisi

| Role | Boleh melakukan |
|---|---|
| `DEFAULT_ADMIN_ROLE` | memberi/mencabut role; tidak otomatis boleh submit/approve/revoke |
| `VENDOR_ROLE` | `submit` ID baru |
| `REGULATOR_ROLE` | `approve` dari SUBMITTED, `revoke` dari APPROVED |
| tanpa role | hanya membaca getter |

`NONE --submit(vendor)--> SUBMITTED --approve(regulator)--> APPROVED --revoke(regulator)--> REVOKED`. Kombinasi lain ditolak dengan `InvalidStatus`. Urutan guard: `onlyRole`, lalu `atStatus`, lalu validasi input.

### Hasil test

`npx hardhat test solidity`: **23 passing** = 4 V1 + 16 acuan V2 + 3 individual (`bukti/minggu-10/04-final-dengan-individual.txt`).

| Test | State awal | Actor | Aksi | Expected | Actual |
|---|---|---|---|---|---|
| VendorCannotApprove | SUBMITTED | vendor | `approve(ID)` | `AccessControlUnauthorizedAccount(vendor, REGULATOR_ROLE)`; record tetap | ✔ |
| ApprovalEmitsExactAuditEvent | SUBMITTED | regulator | `approve(ID)` | 1 log `StatusChanged`, from=1 to=2, actor regulator | ✔ |
| DuplicateCannotOverwriteRecord | SUBMITTED | vendor | `submit(ID, lain)` | `InvalidStatus(ID, NONE, SUBMITTED)`; record tetap | ✔ |
| EmptyReasonLeavesApprovedRecordUnchanged | APPROVED | regulator | `revoke(ID, 0x0)` | `EmptyReason()`; record dan alasan tetap | ✔ |
| RevokedVendorCannotSubmitNewRecord | SUBMITTED | vendor (role dicabut) | `submit(ID baru)` | unauthorized; histori tetap | ✔ |
| 11 test acuan lainnya | | | | lihat `contracts/InspectionRegistryV2.t.sol` | ✔ |
| *Individual:* RevokeEmitsReasonEventMatchingStorage | APPROVED | regulator | `revoke(LIFT, REASON)` | tepat 1 `InspectionRevoked`: emitter, ID, actor, reasonHash = storage | ✔ |
| *Individual:* SecondRevokeRejectedKeepsOriginalReason | REVOKED | regulator | `revoke(LIFT, REASON_2)` | `InvalidStatus(LIFT, APPROVED, REVOKED)`; alasan asli, record tetap, 0 log | ✔ |
| *Individual:* ReasonsAreStoredPerInspection | APPROVED (2 ID) | regulator | revoke kedua ID dengan alasan berbeda | alasan per ID tidak saling menimpa | ✔ |

### Bukti call gagal tidak mengubah record

`testSecondRevokeRejectedKeepsOriginalReason` mengambil `_snapshot` (vendor, evidence, status, updatedAt, alasan), memajukan waktu ke 2000, lalu mencoba revoke kedua. Snapshot sesudahnya identik, alasan tetap `REASON`, dan tidak ada log. Skenario manual 10 langkah (pengganti tabel Remix) ada di `bukti/minggu-10/06-skenario-manual-10-langkah.txt` dengan nilai `records` sebelum/sesudah setiap langkah.

### Mutation check

| | |
|---|---|
| Kontrol dihapus | `approve`: `onlyRole(REGULATOR_ROLE)` dihapus |
| Test yang gagal | `testVendorCannotApprove`, `testUnauthorizedCallLeavesNoContractLogs`, `testAdminCanReplaceRegulator` (17 passing, 3 failing; vendor dan regulator lama kini bisa approve) |
| Setelah dipulihkan | 20 passing |

Bukti: `bukti/minggu-10/02-mutasi-approve.txt`, `03-pulih.txt`.

### Perubahan individual: Pilihan B (alasan pencabutan yang bisa diaudit)

File: `contracts/InspectionRegistryV2RevocationReason.t.sol`.

V1 minggu ke-9 belum menyimpan alasan pencabutan. Penyimpanan alasan dan event `InspectionRevoked` sudah ada di kode acuan V2, jadi **tidak diklaim sebagai fitur baru**. Kontribusi individualnya adalah tiga test yang memastikan alasan itu benar-benar bisa diaudit: isi event sama dengan storage, alasan tidak tertimpa oleh percobaan revoke kedua, dan alasan tersimpan per inspeksi.

**Mengapa test ini perlu:** dari 16 test acuan, tidak ada yang memeriksa isi event `InspectionRevoked`. Saat actor di event itu sengaja diubah menjadi `address(0)`, hanya `testRevokeEmitsReasonEventMatchingStorage` yang gagal (`wrong actor`, 22 passing, 1 failing); test acuan tetap hijau. Bukti: `bukti/minggu-10/05-mutasi-actor-event-revoke.txt`. Mutasi ini sudah dipulihkan.

### Analisis CEI

Fungsi bisnis V2 tidak memanggil kontrak lain: urutannya cek role/status/input, ubah storage, lalu emit event (emit bukan interaction).

Seandainya `approve` memanggil notify contract **sebelum** status menjadi APPROVED, lalu notify contract memanggil balik `approve`:
- caller panggilan balik adalah alamat notify contract, sehingga `onlyRole(REGULATOR_ROLE)` menolaknya, kecuali admin memberi role regulator kepada kontrak itu;
- status yang terlihat masih SUBMITTED, jadi `atStatus` akan lolos bila guard role terlewati;
- risiko yang tersisa: jika kontrak notifikasi memegang role regulator, approval tercatat dua kali (event `StatusChanged` ganda); kontrak lain bisa membaca state basi saat callback; dan notify contract yang revert dapat menggagalkan semua approval.

Mitigasinya: ubah state sebelum panggilan eksternal, pakai `ReentrancyGuard` bila perlu, dan jangan memberi role bisnis ke kontrak notifikasi.

### Keterbatasan

`reasonHash` hanya fingerprint; kontrak tidak tahu apakah dokumen alasannya ada atau benar. Inspeksi yang sudah REVOKED tidak bisa diaktifkan atau diajukan ulang dengan ID yang sama. Satu address masih boleh memegang role vendor dan regulator sekaligus.

### Refleksi (draf, tulis ulang dengan kata-kata sendiri, 100–150 kata)

> Asumsi V1 yang berubah adalah bahwa pencabutan cukup mengubah status. Di V2 pencabutan harus disertai alasan, dan saya ingin memastikan alasan itu bisa dipercaya sebagai catatan audit. Test yang menangkap bug adalah `testRevokeEmitsReasonEventMatchingStorage`: ketika actor pada event `InspectionRevoked` diganti `address(0)`, hanya test ini yang gagal, sementara 16 test acuan tetap lulus. Artinya event bisa salah tanpa ketahuan kalau tidak diperiksa secara khusus. `testSecondRevokeRejectedKeepsOriginalReason` menunjukkan bahwa guard `atStatus` juga melindungi alasan asli dari penimpaan. Risiko yang belum diatasi: `reasonHash` tidak membuktikan dokumen alasannya benar, dan belum ada cara resmi untuk mengoreksi pencabutan yang keliru.

### Deklarasi penggunaan AI

| | |
|---|---|
| Alat | Claude (Anthropic) |
| Bagian yang dibantu | Rekonstruksi V1, penyalinan kode acuan V2 dari panduan, 3 test Pilihan B, mutasi pembukti, draf README dan refleksi |
| Cara verifikasi | Menjalankan ulang `npm ci` dan seluruh test di WSL (37 passing); membaca ketiga test Pilihan B dan mencocokkannya dengan expected behavior |

---

## Minggu ke-11: automated testing pada V2

Branch `praktikum/minggu-11` · baseline `4472db1` (akhir minggu 10) · final: commit terakhir branch ini. Kontrak V2 tidak diubah selama minggu 11.

### File baru

| File | Isi |
|---|---|
| `contracts/InspectionRegistryWeek11.t.sol` | 8 test acuan: 2 constructor, matrix 12 skenario, event revoke, timestamp sama, urutan guard, 2 fuzz |
| `contracts/InspectionRegistryMockWeek11.t.sol` | 4 test acuan: consumer `InspectionGateWeek11`, mock, integrasi lokal |
| `contracts/InspectionRegistryWeek11RoleAdmin.t.sol` | 2 regression test individual (hasil peer review) |

### Hitungan test

| | Jumlah |
|---|---|
| Test function acuan (16 + 8 + 4) | 28 |
| Total di repo (+4 V1, +3 Pilihan B minggu 10, +2 individual minggu 11) | **37 passing** (`bukti/minggu-11/09-final-aman.txt`) |
| Skenario di `testAllTwelveStateOperationPairs` | 12 (3 sah, 9 ditolak) |
| Run fuzz (output aktual) | `testFuzzTwoRecordsRemainIndependent` 256 run, `testFuzzDuplicateCannotChangeEvidence` 256 run |

Sebelum file minggu 11: 23 passing (`00-baseline.txt`). Setelah file acuan: 35 passing (`01-suite-baru.txt`).

<!-- Screenshot dari laptop: ganti/aktifkan setelah file disalin ke bukti/screenshot -->
![37 passing di laptop](bukti/screenshot/ss-37-passing.png)

### Test matrix

| Requirement | Actor | State awal | Input | Expected | Actual |
|---|---|---|---|---|---|
| submit hanya dari NONE | vendor | 4 state | ID, EVIDENCE | SUBMITTED / `InvalidStatus(ID,0,s)` | ✔ matrix |
| approve hanya dari SUBMITTED | regulator | 4 state | ID | APPROVED / `InvalidStatus(ID,1,s)` | ✔ matrix |
| revoke hanya dari APPROVED | regulator | 4 state | ID, REASON | REVOKED / `InvalidStatus(ID,2,s)` | ✔ matrix |
| call gagal tidak mengubah record | sesuai op | 9 pasangan ilegal | | snapshot tetap | ✔ matrix |
| alamat otoritas tidak nol | deployer | | admin/regulator 0x0 | `ZeroAddress()` | ✔ |
| event revoke = storage | regulator | APPROVED | ID, REASON | 2 log benar, reason tersimpan | ✔ |
| timestamp boleh sama | vendor, regulator | NONE | 3 aksi di t=1000 | REVOKED, `updatedAt` 1000 | ✔ |
| role dicek sebelum state | vendor | NONE | approve | `AccessControlUnauthorizedAccount` | ✔ |
| record independen | vendor, regulator | dua ID (fuzz) | approve ID pertama | ID kedua tetap | ✔ 256 run |
| ID tidak dipakai ulang | vendor | SUBMITTED | replacement acak (fuzz) | `InvalidStatus(ID,0,1)` | ✔ 256 run |
| consumer hormati status | gate | mock APPROVED / REVOKED / rusak | ID | true / `NotApproved` / `DependencyUnavailable` | ✔ |
| integrasi lokal | gate + V2 nyata | APPROVED → REVOKED | ID | true, lalu `NotApproved` | ✔ |
| *Individual:* hanya admin boleh mencabut regulator | vendor, stranger, regulator | — | `revokeRole(REGULATOR_ROLE, regulator)` | `AccessControlUnauthorizedAccount(caller, 0x00)`; role tetap; regulator masih bisa approve | ✔ |
| *Individual:* pencabutan oleh admin berlaku | admin, regulator | SUBMITTED | `revokeRole` lalu `approve` | regulator lama ditolak | ✔ |

### Batas fuzz

Fuzz dua record menormalkan input (nonzero, berbeda), sehingga zero ID dan duplicate tidak diuji di sana; kasus itu ditangani test lain. Fuzz duplicate menerima replacement 0x0 dan tetap mengharapkan `InvalidStatus` karena `atStatus` berjalan sebelum cek evidence. Keduanya bukan stateful invariant testing dan bukan bukti formal.

### Coverage

`npx hardhat test solidity --coverage` (bawaan Hardhat 3). Bukti: `bukti/minggu-11/10-coverage.txt`.

| File | Line % | Statement % |
|---|---|---|
| `InspectionRegistry.sol` (V1) | 73.91 | 66.67 |
| `InspectionRegistryV2.sol` | **100.00** | **100.00** |

- **Branch coverage tidak tersedia**: `lcov.info` tidak berisi data branch. Tulisan "Branches 0/0" di HTML berarti tidak diukur.
- **Denominator**: hanya file non-test di `contracts/` (V1 + V2); test, mock, dan OpenZeppelin tidak dihitung.
- **Baris dan assertion-nya**: `revocationReasons[id] = reasonHash;` diperiksa oleh `require(registry.revocationReasons(LIFT) == REASON, "original reason overwritten")` di `testSecondRevokeRejectedKeepsOriginalReason`.
- **Yang belum dijamin walau 100%**: pengelolaan role oleh library tidak masuk hitungan coverage V2, sehingga mutasi M3 di bawah lolos dari 35 test.

![Coverage](bukti/screenshot/ss-coverage.png)

### Mutation check

| Eksperimen | Kode berubah | Test yang mendeteksi | Mengapa | Setelah dipulihkan |
|---|---|---|---|---|
| M1 | `approve` tanpa `onlyRole(REGULATOR_ROLE)` | `testVendorCannotApprove`, `testUnauthorizedCallLeavesNoContractLogs`, `testAdminCanReplaceRegulator` (akses terlarang berhasil) + `testUnauthorizedBeforeStateValidation` (hanya urutan error berubah). 31/4 | | 35 passing |
| M2 | `emit InspectionRevoked` dikomentari | `testRevokeAuditEventAndReason` (acuan minggu 11) **dan** `testRevokeEmitsReasonEventMatchingStorage` (Pilihan B minggu 10 milik saya). 33/2 | bukti audit hilang, state tetap benar | 35 passing |

M2 menunjukkan test Pilihan B minggu 10 sudah menutup celah yang menurut panduan tidak tertangkap oleh 16 test acuan. Bukti: `bukti/minggu-11/03` s.d. `06`.

### Peer review dan regression test individual

| | |
|---|---|
| Reviewer | **(isi nama pasangan setelah review)** |
| Temuan | Tidak ada test yang memanggil `revokeRole` dari akun non-admin. Mutasi M3 (override `revokeRole` tanpa `onlyRole(getRoleAdmin(role))`) → **35 passing, 0 failing** (`07-M3-...SEBELUM-test-individual.txt`) |
| Dampak bug | vendor atau orang luar bisa mencabut regulator sehingga approve/revoke berhenti total |
| Respons | Menulis test dulu, membuktikannya gagal pada M3, memulihkan kode. Kontrak V2 sendiri sudah benar, jadi tidak ada perubahan produksi |
| Test tambahan | `testNonAdminCannotRevokeRegulatorRole` gagal pada M3 (`non-admin revoked regulator`, 36/1, `08-M3-SESUDAH-test-individual.txt`); `testAdminRevokeRegulatorTakesEffect` sebagai pembanding positif |

**Beda dari test yang ada:** `testVendorCannotGrantItselfRegulatorRole` hanya menguji `grantRole`, dan `testAdminCanReplaceRegulator` hanya memakai admin. Belum ada yang mencoba `revokeRole` dari akun yang tidak berwenang.

![Mutasi M3: 36 passing, 1 failing](bukti/screenshot/ss-mutasi-gagal.png)

![Setelah dipulihkan: 37 passing](bukti/screenshot/ss-mutasi-pulih.png)

### Keterbatasan mock dan fuzz

Mock hanya mengembalikan status yang ditentukan sendiri, jadi tidak membuktikan registry, RPC, atau frontend nyata. `testGateAgainstRealRegistry` adalah integrasi lokal dua kontrak, bukan end-to-end DApp.

### Refleksi (draf, tulis ulang dengan kata-kata sendiri, 100–150 kata)

> Suite minggu 10 tidak memeriksa event `InspectionRevoked`; menurut panduan, mutasi M2 tidak tertangkap oleh 16 test lama. Di repo saya M2 ikut tertangkap oleh `testRevokeEmitsReasonEventMatchingStorage` dari Pilihan B, jadi pekerjaan minggu 10 ternyata berguna sebagai pelindung audit. Keterbatasan yang saya catat: `RegistryReadMockWeek11` hanya mengembalikan status buatan, dan fuzz dua record tidak pernah mencoba zero ID. Test individual paling penting adalah `testNonAdminCannotRevokeRegulatorRole`. Coverage V2 sudah 100%, tetapi `revokeRole` berasal dari library sehingga perilakunya tidak ikut diukur; ketika revokeRole dibuat terbuka untuk semua orang, 35 test tetap hijau. Coverage tinggi belum berarti semua jalur berbahaya sudah diuji.

### Deklarasi penggunaan AI (minggu 11)

| | |
|---|---|
| Alat | Claude (Anthropic) |
| Bagian yang dibantu | Penyalinan 12 test acuan dari panduan, mutasi M1–M3, 2 regression test individual, draf README dan refleksi |
| Cara verifikasi | Menjalankan 37 test dan coverage di WSL; mengulang sendiri mutasi `revokeRole` tanpa kontrol admin (36 passing, 1 failing) lalu memulihkannya (37 passing) |
