# Checklist Demo UAS (±15 menit)

## Persiapan
- VM `sysadmin-lab` dalam keadaan **mati**.
- Laptop: VirtualBox, terminal, browser/curl.
- Repo: `~/sysadmin-journal-240705072` (folder `uas/` lengkap).

## 1. Nyalakan VM dan SSH
```powershell
VBoxManage startvm "sysadmin-lab" --type headless
```
```bash
ssh -p 2222 labuser@127.0.0.1     # password: labuser
```
Tunggu ±20-40 detik. Jika `ssh` belum siap, coba lagi.

## 2. Buktikan Storage (A) — semua harus otomatis tanpa intervensi
```bash
sudo lvs -o +lv_time
findmnt /srv/laporan
df -h /srv/laporan
grep laporan /etc/fstab
sudo findmnt --verify --verbose
```

## 3. Buktikan Permission (B)
```bash
ls -ld /srv/laporan/dosen-only /srv/laporan/tugas /srv/laporan/publik
getent group dosen mahasiswa
id dosen1; id dosen2; id mhs1; id mhs2
```
Enam uji cepat (detail ada di `uas/bukti-bagian-b.txt`):
```bash
sudo -u dosen2 bash -c 'echo ok >> /srv/laporan/dosen-only/laporan.txt'
sudo -u mhs1 bash -c 'ls /srv/laporan/dosen-only'          # harus Permission denied
sudo -u mhs1 bash -c 'umask 0002; touch /srv/laporan/tugas/uji-mhs1.txt'
sudo -u mhs2 bash -c 'echo ok >> /srv/laporan/tugas/uji-mhs1.txt'   # harus berhasil
sudo -u mhs2 bash -c 'rm /srv/laporan/tugas/uji-mhs1.txt'   # harus Operation not permitted
sudo ls -l /srv/laporan/dosen-only/laporan.txt /srv/laporan/tugas/uji-mhs1.txt
sudo -u mhs1 cat /srv/laporan/publik/index.html
```

## 4. Buktikan Jaringan (C.1)
```bash
ip -br a
ip route
sudo cat /etc/netplan/70-uas.yaml
ip route get 172.16.2.1        # harus lewat 192.168.56.1
```

## 5. Nyalakan layanan web; nft sudah persisten (bonus)
```bash
bash ~/sysadmin-journal-240705072/uas/start-layanan.sh
sudo nft -a list chain inet filter input
sudo ss -tulpn | grep 8092
```

## 6. Uji dua jalur dari laptop
```powershell
curl.exe http://192.168.56.32:8092/           # harus menampilkan index.html (HTTP 200)
curl.exe --max-time 8 http://127.0.0.1:8092/   # harus menggantung lalu timeout (exit 28)
```
Alasan: jalur Host-only sumbernya `192.168.56.1` (diizinkan), jalur NAT sumbernya `10.0.2.2` (terkena drop).

## 7. Contoh tugas dadakan yang mungkin diminta
- **Perbesar LV lagi (online):**
  ```bash
  sudo lvextend -L +512M -r /dev/mapper/vg_data-lv_laporan
  df -h /srv/laporan
  sudo lvs
  ```
- **Tambah user/group:**
  ```bash
  sudo useradd -m -G mahasiswa mhs3
  id mhs3
  sudo -u mhs3 bash -c 'umask 0002; touch /srv/laporan/tugas/uji-mhs3.txt'
  ```
- **Ubah izin (contoh: dosen-only tetap 2770):**
  ```bash
  sudo chmod 2770 /srv/laporan/dosen-only
  ls -ld /srv/laporan/dosen-only
  ```
- **Tambah aturan firewall sementara (insert di depan):**
  ```bash
  sudo nft insert rule inet filter input ip saddr 192.168.56.10 tcp dport 8092 accept
  sudo nft -a list chain inet filter input
  sudo nft delete rule inet filter input handle N   # ganti N dengan handle yang muncul
  ```
- **Cek mount unit:**
  ```bash
  systemctl status srv-laporan.mount --no-pager
  ```

## 8. Pertanyaan lisan yang perlu disiapkan
- Mengapa LVM, bukan partisi biasa? Mengapa 1 GB lalu 1,5 GB?
- Mengapa fstab divalidasi sebelum reboot?
- Mengapa 2770 / 3770 / 2775? Mengapa bukan 777?
- Mengapa `T` pada `tugas` dan apa bedanya dengan `t`?
- Mengapa Netplan, bukan `ip addr add`? Mengapa tanpa default route baru? Mengapa `netplan try`?
- Mengapa urutan nft accept dulu baru drop? Mengapa policy accept?
- Mengapa Host-only bisa, Port Forwarding tidak? (analisis dual-layer)
- Mengapa `fs.protected_regular` diset 1? (default 2 memblokir edit antargroup di direktori sticky group-writable; nilai 1 tetap melindungi direktori world-writable)
- Apa itu bonus firewall persisten dan mengapa aman untuk SSH?

## 9. Mematikan VM
```bash
sudo poweroff
```
atau dari Windows:
```powershell
VBoxManage controlvm "sysadmin-lab" poweroff
```
