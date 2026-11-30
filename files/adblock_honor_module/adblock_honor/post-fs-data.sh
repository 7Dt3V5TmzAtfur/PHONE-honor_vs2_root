#!/system/bin/sh
# Honor Vs2 ad/monitor blocklist — apply iptables DROP rules (IDEMPOTENT)
# Safe to run any number of times: deletes our own rules before re-adding.
MODDIR=${0%/*}

# hosts bind (MagicOS netd may ignore it; kept as harmless double-insurance)
mount --bind "$MODDIR/system/etc/hosts" /system/etc/hosts 2>/dev/null

# --- Step 1: remove our previously-added DROP rules (idempotent) ---
# We only delete rules whose destination matches an IP from ips.txt, so
# unrelated DROP rules installed by other subsystems are left untouched.
while read -r line; do
  ip=$(echo "$line" | awk '{print $NF}')
  case "$ip" in
    [0-9]*.[0-9]*.[0-9]*.[0-9]*)
      while iptables -D OUTPUT -d "$ip" -j DROP 2>/dev/null; do :; done
      ;;
  esac
done < "$MODDIR/ips.txt"

# --- Step 2: add fresh rules ---
N=0
while read -r line; do
  ip=$(echo "$line" | awk '{print $NF}')
  case "$ip" in
    [0-9]*.[0-9]*.[0-9]*.[0-9]*)
      iptables -I OUTPUT -d "$ip" -j DROP 2>/dev/null && N=$((N+1))
      ;;
  esac
done < "$MODDIR/ips.txt"

echo "adblock_honor: $N DROP rules active"
