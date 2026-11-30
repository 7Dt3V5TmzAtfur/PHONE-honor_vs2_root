#!/system/bin/sh
# Honor Vs2 ad/monitor blocklist - DNS-layer blocking (query-only)
#
# Why DNS layer: CDN domains rotate IPs constantly, so static IP blacklists
# always leak. Blocking the DNS QUERY is deterministic.
#
# WHY QUERY-ONLY MATTERS: a DNS *response* for a legit host can carry our
# blacklisted domain inside CNAME chains (e.g. ad.zijieapi.com CNAME'd from
# a legit host) — matching responses breaks unrelated traffic. We therefore
# match only packets whose DNS header has QR=0 (query). UDP payload offset 2,
# bit 7 (0x80) is QR. iptables string cannot do bit tests, so we instead
# forbid the REVERSE direction: match the answer direction (source port 53)
# is what breaks things, so we only apply the rule to --dport 53 (queries).

MODDIR=${0%/*}
[ -f "$MODDIR/bl.txt" ] || MODDIR=/data/adb/modules/adblock_honor
LOG="$MODDIR/dns_block.log"
: > "$LOG"

# --- remove our previous DNS chain (idempotent) ---
iptables -D OUTPUT -j ADBLOCK_DNS 2>/dev/null
iptables -F ADBLOCK_DNS 2>/dev/null
iptables -X ADBLOCK_DNS 2>/dev/null

iptables -N ADBLOCK_DNS 2>/dev/null
iptables -I OUTPUT -j ADBLOCK_DNS 2>/dev/null

# --- per-domain rules: only UDP/TCP *to* port 53 (i.e. queries out) ---
# Responses come FROM port 53 and have --sport 53, so --dport 53 excludes
# them. This keeps legit CNAME chains resolving.
N=0
while read -r d; do
  case "$d" in ""|\#*) continue;; esac
  case "$d" in *[!a-zA-Z0-9.-]*) continue;; esac
  iptables -A ADBLOCK_DNS -p udp --dport 53 -m string --string "$d" \
    --algo bm -j DROP 2>/dev/null && N=$((N+1))
  iptables -A ADBLOCK_DNS -p tcp --dport 53 --tcp-flags SYN,ACK,FIN,RST NONE \
    -m string --string "$d" --algo bm -j DROP 2>/dev/null
done < "$MODDIR/bl.txt"

# --- IP layer as second line of defence (catches cached DNS) ---
if [ -f "$MODDIR/refresh_ips.sh" ]; then
  sh "$MODDIR/refresh_ips.sh" >/dev/null 2>&1
fi

ACTIVE=$(iptables -L ADBLOCK_DNS -n 2>/dev/null | grep -c "STRING match")
echo "$(date '+%F %T') dns-block active: $ACTIVE rules (from $N domains)" >> "$LOG"
echo "adblock_honor: $ACTIVE DNS rules + IP layer"

# Flush resolver cache so previously-cached names get re-queried (and blocked)
ndc resolver clearnetdns 2>/dev/null
