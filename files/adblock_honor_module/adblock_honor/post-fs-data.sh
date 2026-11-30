#!/system/bin/sh
MODDIR=${0%/*}
# hosts bind (may not take effect on MagicOS netd, kept for completeness)
mount --bind $MODDIR/system/etc/hosts /system/etc/hosts 2>/dev/null
# iptables DROP rules (primary protection)
while read -r line; do
  ip=$(echo "$line" | awk "{print \$NF}")
  case "$ip" in
    [0-9]*.[0-9]*.[0-9]*.[0-9]*) iptables -I OUTPUT -d "$ip" -j DROP 2>/dev/null ;;
  esac
done < $MODDIR/ips.txt
