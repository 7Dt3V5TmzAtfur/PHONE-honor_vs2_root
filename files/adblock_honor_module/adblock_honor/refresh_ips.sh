#!/system/bin/sh
# Re-resolve all blocklist domains and apply iptables DROP rules.
# Called by late-load.sh. Handles CDN IP rotation.

MODDIR=${0%/*}
[ -f "$MODDIR/bl.txt" ] || MODDIR=/data/adb/modules/adblock_honor

IPS="$MODDIR/ips.txt"
LOG="$MODDIR/refresh.log"
: > "$LOG"

# --- Step 1: delete ALL our previous DROP rules (by old ips.txt) ---
if [ -f "$IPS" ]; then
  while read -r line; do
    ip=$(echo "$line" | awk '{print $NF}')
    case "$ip" in
      [0-9]*.[0-9]*.[0-9]*.[0-9]*)
        while iptables -D OUTPUT -d "$ip" -j DROP 2>/dev/null; do :; done
        ;;
    esac
  done < "$IPS"
fi

# --- Step 2: re-resolve every domain; keep BOTH old and new IPs ---
# DNS can flap between runs, so accumulate: never drop a previously-seen IP.
: > "$IPS.new"
while read -r d; do
  case "$d" in ""|\#*) continue;; esac
  # ping resolves via netd (works even when hosts is ignored)
  ip=$(ping -c1 -W1 "$d" 2>/dev/null | head -1 | grep -oE '\(([0-9]+\.){3}[0-9]+\)' | tr -d '()')
  if [ -n "$ip" ]; then
    echo "$d $ip" >> "$IPS.new"
  else
    # resolution failed this round: carry over every IP we knew for this domain
    grep "^$d " "$IPS" 2>/dev/null >> "$IPS.new"
  fi
done < "$MODDIR/bl.txt"
# also carry over historical IPs that resolved to a DIFFERENT address today
while read -r line; do
  d=$(echo "$line" | awk '{print $1}')
  ip=$(echo "$line" | awk '{print $NF}')
  case "$ip" in
    [0-9]*.[0-9]*.[0-9]*.[0-9]*)
      grep -qxF "$d $ip" "$IPS.new" 2>/dev/null || echo "$d $ip" >> "$IPS.new"
      ;;
  esac
done < "$IPS" 2>/dev/null
# de-duplicate
sort -u "$IPS.new" -o "$IPS.new" 2>/dev/null

# --- Step 3: add rules for fresh IPs ---
N=0
while read -r line; do
  ip=$(echo "$line" | awk '{print $NF}')
  case "$ip" in
    [0-9]*.[0-9]*.[0-9]*.[0-9]*)
      iptables -I OUTPUT -d "$ip" -j DROP 2>/dev/null && N=$((N+1))
      ;;
  esac
done < "$IPS.new"

# --- Step 4: replace ips.txt (keep old as .prev for rollback) ---
[ -f "$IPS" ] && cp "$IPS" "$IPS.prev" 2>/dev/null
[ -s "$IPS.new" ] && mv "$IPS.new" "$IPS"
rm -f "$IPS.new"

echo "$(date '+%F %T') refreshed: $N rules from $(wc -l < "$IPS") domains" >> "$LOG"
echo "adblock_honor: $N DROP rules (refreshed)"
