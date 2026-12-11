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

