#!/system/bin/sh
# Honor Vs2 ad/monitor blocklist - late-load hook (KSU late-load mode)
# This is the ONLY hook that runs in KernelSU late-load mode.
MODDIR=${0%/*}

# hosts bind (MagicOS netd may ignore it; kept as harmless double-insurance)
mount --bind "$MODDIR/system/etc/hosts" /system/etc/hosts 2>/dev/null

# --- Primary: DNS-layer blocking (immune to CDN IP rotation) ---
if [ -x "$MODDIR/dns_block.sh" ]; then
  sh "$MODDIR/dns_block.sh"
  exit 0
fi

# --- Fallback: IP-layer only ---
if [ -x "$MODDIR/refresh_ips.sh" ]; then
  sh "$MODDIR/refresh_ips.sh"
  exit 0
fi

# --- Fallback: static ips.txt (Step 1) ---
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
