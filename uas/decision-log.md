# Decision Log — UAS Praktikum Sistem Administrasi Server

- **Nama:** Bunayya Althaf
- **NIM:** 240705072
- **Digit NIM:** 2
- **Kata:** laporan
- **Parameter:** LV `lv_laporan` di VG `vg_data` -> mount `/srv/laporan`; IP Host-only `192.168.56.32/24`; port layanan `8092`; rute statis `172.16.2.0/24 via 192.168.56.1`
- **VM:** Ubuntu Server 24.04.5 LTS, hostname `sysadmin-lab`, user `labuser`

## 1. Permasalahan (menurut pemahaman saya)

Departemen membutuhkan server arsip kecil yang menyimpan tiga jenis berkas dengan hak akses berbeda: arsip internal dosen, ruang tugas mahasiswa, dan folder publik yang boleh dibaca semua orang. Folder publik harus disajikan lewat web, tetapi hanya boleh diakses dari laptop administrator. Karena itu server perlu: (1) volume penyimpanan terpisah yang dapat tumbuh tanpa mengganggu sistem, (2) kontrol akses berbasis group yang ketat, (3) alamat IP dan rute yang tetap setelah reboot, serta (4) layanan web yang dilindungi firewall dua lapis (VirtualBox dan nftables). Semua konfigurasi harus terbukti bertahan setelah reboot, kecuali layanan web dan aturan nft yang memang tidak persisten.

## 2. Keputusan Teknis

### 2.1 Storage

Saya memakai LVM karena kebutuhan arsip akan tumbuh, sedangkan partisi biasa sulit diperbesar tanpa repartisi. LV `lv_laporan` dibuat 1 GB di `vg_data`, diformat ext4, di-mount ke `/srv/laporan`, lalu didaftarkan di `/etc/fstab` memakai bentuk `/dev/mapper/vg_data-lv_laporan /srv/laporan ext4 defaults 0 2`. Saya memilih nama perangkat mapper, bukan `/dev/sdb`, karena nama mapper stabil terhadap urutan disk. Sebelum reboot, fstab divalidasi dengan `findmnt --verify --verbose` agar kesalahan nama perangkat atau mount point tidak membuat sistem gagal boot. Setelah ada isinya, volume diperbesar menjadi 1,5 GB secara online dengan `lvextend -L 1.5G -r`, sehingga `resize2fs` ikut dijalankan dan filesystem benar-benar membesar (dibuktikan `lvs` dan `df -h`).

Catatan kondisi awal: VM yang saya pakai adalah instalasi baru (bukan kondisi P4-selesai), sehingga belum ada `vg_data` dan root berada langsung di ext4. Saya menambahkan disk data 8 GiB (`/dev/sdb`), menjalankan `pvcreate`, lalu `vgcreate vg_data /dev/sdb`. Setelah itu barulah `lv_laporan` dibuat. Penyimpangan ini saya catat agar sesuai ketentuan modul.

### 2.2 Permission

| Direktori | Pemilik:Group | Mode | Alasan |
|---|---|---|---|
| `dosen-only` | root:dosen | 2770 (`drwxrws---`) | Group dosen perlu baca/tulis/eksekusi; orang lain tidak boleh masuk sama sekali. Angka 2 (SetGID) membuat berkas baru otomatis bergroup `dosen`. |
| `tugas` | root:mahasiswa | 3770 (`drwxrws--T`) | Group mahasiswa perlu baca/tulis/eksekusi; orang lain tidak boleh masuk. SetGID mewariskan group `mahasiswa`; Sticky Bit mencegah mahasiswa menghapus/mengganti nama berkas milik mahasiswa lain. |
| `publik` | root:dosen | 2775 (`drwxrwsr-x`) | Group dosen boleh menulis; semua orang boleh membaca dan masuk (r-x) tetapi tidak boleh menulis. SetGID menjaga berkas baru tetap bergroup `dosen`. |

Saya tidak memakai `chmod 777` karena izin itu memberi semua orang hak tulis dan hapus, bertentangan dengan least-privilege dan berbahaya untuk arsip. Pembatasan dilakukan lewat group, bukan memberi izin ke seluruh dunia.

Pada `tugas` muncul huruf **T** (bukan **t**) karena direktori tidak memberi hak eksekusi kepada others (`---`); sticky bit tetap berlaku: hanya pemilik berkas, pemilik direktori, atau root yang boleh menghapus/mengganti nama berkas. Huruf kecil `t` akan muncul jika others juga punya hak eksekusi. Saya sengaja memilih `T` karena others tidak boleh masuk ke direktori ini.

Berkas baru dibuat dengan `umask 0002` agar group tetap mendapat hak tulis; tanpa itu, umask 0022 menghapus bit group-write dan anggota group lain tidak bisa mengedit berkas kolaborasi.

Catatan lingkungan (Ubuntu 24.04): nilai default `fs.protected_regular=2` memblokir anggota group menulis ke berkas milik anggota lain di direktori sticky yang group-writable (`tugas` 3770), meskipun izin group `rw` sudah benar. Karena soal mensyaratkan anggota group `mahasiswa` dapat saling mengedit berkas, saya menetapkan `fs.protected_regular=1` melalui `/etc/sysctl.d/99-uas-protected-regular.conf`; direktori world-writable tetap terlindungi dan nilai ini bertahan setelah reboot. Ini bukan pengganti izin atau firewall, hanya penyesuaian agar Sticky Bit tetap membatasi hapus/ganti nama tanpa memblokir kolaborasi group.

### 2.3 Jaringan

Saya memakai Netplan, bukan `ip addr add`, karena Netplan bersifat deklaratif dan diterapkan ulang saat boot; `ip addr add` hanya berlaku sampai reboot. Berkas `70-uas.yaml` dibuat dengan izin 600 dan hanya mengatur `enp0s8`: `dhcp4: false`, alamat `192.168.56.32/24`, serta rute `172.16.2.0/24 via 192.168.56.1`. Saya tidak menambah default route di adaptor Host-only karena default route yang ada (via NAT `10.0.2.2`) sudah benar dan dipakai untuk akses keluar; menambah default route kedua bisa membingungkan routing. Saya juga tidak memakai `gateway4` karena sudah deprecated; rute ditulis dengan `routes:`.

Penerapan dilakukan dengan `netplan try --timeout 15` agar konfigurasi otomatis kembali jika terjadi kesalahan yang memutus koneksi. Setelah IP dan rute terverifikasi, konfigurasi diterima (di-keep).

### 2.4 Firewall

Urutan aturan nft di `inet filter` chain `input` (policy `accept`):

1. `tcp dport 22 accept` — memastikan SSH tetap bisa dipakai mengelola server.
2. `ip saddr 192.168.56.1 tcp dport 8092 accept` — hanya laptop administrator di jaringan Host-only yang boleh membuka layanan web.
3. `tcp dport 8092 drop` — semua sumber lain yang menuju port 8092 dibuang.

Aturan spesifik (accept) harus berada **sebelum** aturan umum (drop). Jika dibalik, paket dari 192.168.56.1 akan terkena drop lebih dulu dan laptop pun tidak bisa membuka halaman. Policy `accept` dipertahankan agar DHCP, DNS, dan koneksi lain tidak ikut terputus; ini juga mencegah kekeliruan yang bisa mengunci SSH.

Analisis dual-layer: pada jalur Host-only, paket dari laptop masuk ke `enp0s8` dengan alamat sumber `192.168.56.1`, sehingga aturan nomor 2 cocok dan halaman terbuka (HTTP 200). Pada jalur Port Forwarding `127.0.0.1:8092`, VirtualBox NAT meneruskan paket ke guest, tetapi di dalam guest paket tersebut berasal dari `10.0.2.2` (gateway NAT), bukan `192.168.56.1`. Aturan nomor 2 tidak cocok, lalu aturan nomor 3 men-drop paket. Handshake TCP ke `127.0.0.1:8092` diselesaikan oleh NAT VirtualBox di sisi host, sehingga `curl` melaporkan "connection established", tetapi permintaan HTTP tidak pernah dijawab dan menggantung sampai timeout. Inilah "hole mismatch": lubang firewall dibuka untuk satu alamat sumber, sedangkan jalur NAT datang dari alamat sumber lain.

## 3. Jawaban Bagian D

### Kasus 1 — Halaman tidak terbuka dari laptop (`127.0.0.1:8094` menggantung)

**Penyebab:** Mapping Port Forwarding VirtualBox salah ketik: Host Port 8094 diteruskan ke Guest Port **8049**, sedangkan layanan mendengarkan di 8094. Jadi koneksi diteruskan ke port yang tidak ada layanannya. Di dalam VM `curl localhost:8094` berhasil karena tidak melewati NAT. Aturan nft yang ada hanya mengizinkan 22 dan policy-nya accept, jadi nft bukan penyebab pada kasus ini.

**Urutan pemeriksaan:** (1) pastikan layanan benar-benar mendengarkan dan di port berapa: `sudo ss -tulpn | grep 8094`; (2) uji dari dalam VM: `curl -s localhost:8094`; (3) periksa `sudo nft list ruleset` (apakah ada drop yang relevan); (4) periksa tabel Port Forwarding VirtualBox, cocokkan Host Port dengan Guest Port; (5) uji ulang setelah mapping diperbaiki.

**Perbaikan:**
```bash
VBoxManage controlvm "NAMA-VM" natpf1 delete web
VBoxManage controlvm "NAMA-VM" natpf1 "web,tcp,127.0.0.1,8094,,8094"
```
(Secara ekuivalen: ubah Guest Port menjadi 8094 di GUI VirtualBox, lalu simpan.)

### Kasus 2 — `/srv/riset` kosong dan layanan gagal setelah reboot

**Penyebab:** Baris fstab memakai nama perangkat yang tidak ada: `/dev/mapper/vg_data-lv-riset`, sedangkan nama LV sebenarnya `lv_riset` di VG `vg_data`, sehingga path yang benar adalah `/dev/mapper/vg_data-lv_riset` (tanda hubung pemisah VG-LV, sedangkan garis bawah adalah bagian nama LV). Karena mount gagal saat boot, `/srv/riset` menunjuk ke direktori kosong di root filesystem, dan layanan yang membaca direktori itu ikut gagal. `lvs` juga menunjukkan `lv_riset` berstatus `-wi-a-----` (belum aktif), berbeda dengan `lv_storage` yang `-wi-ao----`. `findmnt --verify` memberi `[E] unreachable on boot required source`.

**Urutan pemeriksaan:** (1) `df -h /srv/riset` dan `findmnt /srv/riset` untuk memastikan tidak ter-mount; (2) `tail -2 /etc/fstab` untuk melihat baris yang dipakai; (3) `ls -l /dev/mapper/` untuk membandingkan nama perangkat nyata; (4) `sudo lvs` untuk memastikan LV ada dan aktif; (5) `sudo findmnt --verify --verbose`; (6) `journalctl -b` untuk melihat pesan kegagalan mount.

**Perbaikan:**
```bash
sudo sed -i 's#/dev/mapper/vg_data-lv-riset#/dev/mapper/vg_data-lv_riset#' /etc/fstab
sudo systemctl daemon-reload
sudo vgchange -ay vg_data
sudo mount -a
sudo findmnt --verify --verbose
```
Setelah mount berhasil, restart layanan yang bergantung pada `/srv/riset`.

### Kasus 3 — dosen2 tidak bisa mengedit berkas dosen1

**Penyebab (dua hal terpisah):**
1. Direktori `dosen-only` memiliki mode `drwxrwx---` tanpa SetGID (seharusnya `drwxrws---` / 2770). Akibatnya berkas baru mewarisi **primary group pembuat** (`dosen1`), bukan group direktori (`dosen`).
2. Berkas `laporan.txt` bermode `644` (`-rw-r--r--`) dan bergroup `dosen1`; group tidak punya hak tulis. Ini terjadi karena umask pembuat (0022) menghapus bit group-write saat berkas dibuat.

Jadi meskipun `dosen2` sudah anggota group `dosen`, ia tetap tidak bisa menulis karena (a) group berkas bukan `dosen`, dan (b) mode berkas tidak memberi hak tulis ke group.

**Urutan pemeriksaan:** (1) `id dosen2` untuk memastikan keanggotaan group; (2) `ls -ld /srv/riset/dosen-only` untuk melihat ada/tidaknya SetGID; (3) `ls -l /srv/riset/dosen-only` untuk melihat group dan mode berkas; (4) cek `umask` pada sesi pembuat berkas.

**Perbaikan untuk berkas yang sudah ada:**
```bash
sudo chgrp dosen /srv/riset/dosen-only/laporan.txt
sudo chmod 664 /srv/riset/dosen-only/laporan.txt
```
**Perbaikan agar tidak terulang:**
```bash
sudo chmod 2770 /srv/riset/dosen-only
```
Lalu pastikan pembuat berkas memakai `umask 0002` (misalnya ditambahkan di `~/.bashrc` atau konfigurasi group), sehingga berkas baru selalu group-writable dan group-nya diwariskan dari direktori.

## 4. Laporan Penggunaan dan Evaluasi Kritis AI

**Penggunaan AI.** Saya memakai asisten AI (OpenCode) selama Bagian A–D: AI membantu menyusun rencana, menghasilkan perintah, mengeksekusi konfigurasi lewat SSH, dan menyusun draf Decision Log ini. Saya mengarahkan langkah kerja, memeriksa keluaran perintah, dan akan menjelaskan semua keputusan pada demo. Selama demo saya tidak memakai AI.

**Contoh prompt yang saya berikan:**
> "Kerjakan UAS Praktikum Sistem Administrasi Server 'Server Arsip Departemen' dari awal langkah demi langkah. Digit terakhir NIM saya 2: kata laporan, LV lv_laporan, mount /srv/laporan, IP 192.168.56.32/24, port 8092, rute 172.16.2.0/24 via 192.168.56.1, VG vg_data. Jangan memakai chmod 777, jangan mengubah policy firewall menjadi drop, jangan memblokir SSH, dan validasi fstab sebelum reboot."

**Bagian yang sesuai dengan jawaban saya:** urutan lapisan LVM (PV -> VG -> LV -> ext4 -> fstab), perbesaran online dengan `lvextend -r`, pemakaian path `/dev/mapper/...` di fstab, `findmnt --verify` sebelum reboot, angka izin 2770/3770/2775 beserta SetGID dan Sticky Bit, urutan aturan nft (accept spesifik sebelum drop), policy `accept`, `netplan try`, dan larangan `gateway4`.

**Bagian yang berbahaya atau keliru jika diikuti tanpa kritis:**
- AI bisa saja menyarankan `chmod 777` atau `chmod -R` pada direktori sistem; saya menolak dan memakai izin numerik berbasis group.
- Mengubah policy chain menjadi `drop` tanpa aturan SSH yang benar bisa mengunci akses; saya mempertahankan `accept` dan menaruh aturan SSH di urutan pertama.
- Beberapa perintah awal gagal karena masalah quoting (mis. `$(date)` dan tanda kutip di `sudo`); saya memperbaikinya dan menjalankan ulang, bukan menganggap konfigurasi sudah benar.
- AI awalnya berasumsi VM sudah memiliki `vg_data` dan `60-hostonly.yaml` dari minggu sebelumnya. Kenyataannya VM ini instalasi baru; saya membuat `vg_data` di disk data `/dev/sdb` dan mencatat penyimpangan tersebut.

**Syarat yang sempat terlewat:** snapshot `UAS-awal` sebelum perubahan tidak diambil karena VM baru dibuat dan kondisinya sudah diketahui; berkas `60-hostonly.yaml` tidak ada sehingga tidak perlu dipindahkan. Keduanya saya catat agar transparan.

## 5. Bukti Pengujian

- `uas/bukti-sebelum-reboot.txt` — storage, permission, jaringan, firewall sebelum reboot.
- `uas/bukti-setelah-reboot.txt` — hasil verifikasi setelah reboot.
- `uas/bukti-bagian-b.txt` — enam pembuktian Bagian B.
- `uas/bukti-bagian-c.txt` — layanan web dan aturan nft.
- `uas/bukti-dua-jalur.txt` — hasil dua pengujian akses dari laptop sebelum reboot:
  - Host-only `http://192.168.56.32:8092/` -> HTTP 200, menampilkan `index.html`.
  - Port Forwarding `http://127.0.0.1:8092/` -> menggantung sampai timeout (curl exit code 28), sesuai desain firewall.
- `uas/bukti-dua-jalur-setelah-reboot.txt` — pengujian yang sama setelah reboot pertama dan layanan dinyalakan ulang.
- `uas/bukti-bonus-nft-persisten.txt` dan `uas/bukti-bonus-dua-jalur.txt` — bukti bonus firewall persisten setelah reboot kedua.

## 6. Bonus — Firewall Persisten (+5)

Aturan nft juga saya jadikan persisten: ruleset ditulis ke `/etc/nftables.conf` (policy `accept`, SSH diizinkan paling awal, port 8092 hanya dari `192.168.56.1`, lalu drop untuk sumber lain) dan `nftables.service` di-`enable`. Sebelum diaktifkan, file divalidasi dengan `nft -c -f /etc/nftables.conf`. Saya menguji dengan reboot kedua: unit `nftables` berstatus `enabled`/`active` dan aturan yang sama langsung ada setelah boot, tanpa perlu ditambahkan manual. Kedua jalur tetap berperilaku sama (Host-only HTTP 200, Port Forwarding timeout). Langkah ini aman untuk SSH karena policy tetap `accept` dan aturan port 22 berada di urutan pertama; hanya port 8092 yang dibatasi.
