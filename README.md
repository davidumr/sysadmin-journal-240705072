# sysadmin-journal-240705072

UAS Praktikum Sistem Administrasi Server — Server Arsip Departemen.

- **Nama:** Bunayya Althaf
- **NIM:** 240705072
- **Digit NIM:** 2
- **Kata:** laporan
- **LV:** `lv_laporan` (VG `vg_data`) -> `/srv/laporan`
- **IP Host-only:** `192.168.56.32/24`
- **Port layanan:** `8092`
- **Rute statis:** `172.16.2.0/24 via 192.168.56.1`

## Isi folder `uas/`

- `bukti-sebelum-reboot.txt` — bukti storage, permission, jaringan, firewall sebelum reboot.
- `bukti-setelah-reboot.txt` — verifikasi setelah reboot pertama.
- `bukti-setelah-reboot-tambahan.txt` — pemeriksaan tambahan setelah reboot.
- `bukti-bagian-a.txt` — bukti LV 1 GB sebelum dan 1,5 GB sesudah perbesaran online.
- `bukti-bagian-b.txt` — enam pembuktian Bagian B.
- `bukti-bagian-c.txt` — layanan web dan aturan nft.
- `bukti-dua-jalur.txt` — uji akses dari laptop sebelum reboot.
- `bukti-dua-jalur-setelah-reboot.txt` — uji akses dari laptop setelah reboot pertama.
- `bukti-bonus-nft-persisten.txt` — bukti aturan nft bertahan setelah reboot kedua (bonus).
- `bukti-bonus-dua-jalur.txt` — uji dua jalur setelah reboot kedua.
- `decision-log.md` — Decision Log lengkap (Bagian D + evaluasi AI + bonus).
- `start-layanan.sh` — menyalakan kembali web server dan aturan nft saat demo.
- `checklist-demo.md` — urutan perintah dan antisipasi tugas dadakan saat demo.

## Catatan demo

Storage, permission, dan jaringan bersifat permanen. Layanan web dan (tanpa bonus) aturan nft tidak persisten. Pada konfigurasi ini bonus firewall persisten sudah diterapkan, jadi setelah reboot aturan nft langsung aktif; layanan web tetap perlu dinyalakan dengan `uas/start-layanan.sh`.
