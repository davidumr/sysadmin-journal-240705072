#!/bin/bash
# Menyalakan kembali layanan web dan aturan nft setelah reboot.
# Konfigurasi storage/jaringan/permission bersifat permanen; dua hal ini memang non-persisten.
set -e

if ! pgrep -f "http.server 8092" >/dev/null; then
  nohup python3 -m http.server 8092 --directory /srv/laporan/publik --bind 0.0.0.0 >/tmp/web-uas.log 2>&1 &
  sleep 1
fi

if ! sudo -n nft list table inet filter >/dev/null 2>&1; then
  sudo -n nft add table inet filter
  sudo -n nft add chain inet filter input '{ type filter hook input priority filter; policy accept; }'
  sudo -n nft add rule inet filter input tcp dport 22 accept
  sudo -n nft add rule inet filter input ip saddr 192.168.56.1 tcp dport 8092 accept
  sudo -n nft add rule inet filter input tcp dport 8092 drop
fi

echo "=== listener ==="
sudo -n ss -tulpn | grep 8092
echo "=== aturan nft ==="
sudo -n nft -a list chain inet filter input
