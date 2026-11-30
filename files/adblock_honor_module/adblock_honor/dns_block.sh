#!/system/bin/sh
# Honor Vs2 ad/monitor blocklist - DNS-layer blocking via iptables raw table
#
# WHY RAW TABLE (not filter) — this cost us hours:
#   On MagicOS 9, netd resolves through a path that BYPASSES the filter
#   table's OUTPUT chain. Verified empirically: 114 filter rules present and
#   correct, yet never matched; a single raw/PREROUTING rule matched the very
#   next query. The raw table sits before conntrack, so it sees every packet
#   the resolver emits.
#
# WHY QUERY-ONLY (--dport 53):
#   DNS responses arrive from port 53 (--sport 53). Matching responses also
#   drops legitimate answers whose CNAME chain mentions a blocked name —
#   observed: baidu became unresolvable. Restricting to --dport 53 keeps
#   normal traffic intact.
#
# WHY --algo kmp (not bm) — this cost another hour:
#   On this 5.10 kernel the bm matcher silently never matches (verified via
#   iptables counters: rules stayed at 0 pkts despite live DNS traffic).
#   kmp matched on the very first packet. Use kmp, always.
#
# WHY STRING MATCH (not IP):
#   ByteDance/Ali/Tencent CDNs rotate addresses across hundreds of edge IPs
#   every few minutes. Blocking the QUERY is deterministic; blocking the
#   ANSWER always leaks (measured: 8 domains, only 3 blocked by IP).

MODDIR=${0%/*}
[ -f "$MODDIR/bl.txt" ] || MODDIR=/data/adb/modules/adblock_honor
LOG="$MODDIR/dns_block.log"
: > "$LOG"

# --- tear down previous chains in BOTH tables (idempotent) ---
for t in raw filter; do
  iptables -t $t -D OUTPUT -j ADBLOCK_DNS 2>/dev/null
  iptables -t $t -D PREROUTING -j ADBLOCK_DNS 2>/dev/null
  iptables -t $t -F ADBLOCK_DNS 2>/dev/null
  iptables -t $t -X ADBLOCK_DNS 2>/dev/null
done

# --- primary chain: raw table (the one that actually works here) ---
iptables -t raw -N ADBLOCK_DNS 2>/dev/null
iptables -t raw -I PREROUTING -j ADBLOCK_DNS 2>/dev/null
iptables -t raw -I OUTPUT -j ADBLOCK_DNS 2>/dev/null

# --- per-domain rules ---
N=0
while read -r d; do
  case "$d" in ""|\#*) continue;; esac
  # Reject anything that is not a plain hostname. A short token such as "cn"
  # would substring-match every .cn domain and break the whole internet.
  case "$d" in *[!a-zA-Z0-9.-]*) continue;; esac
  iptables -t raw -A ADBLOCK_DNS -p udp --dport 53 \
    -m string --string "$d" --algo kmp -j DROP 2>/dev/null && N=$((N+1))
  iptables -t raw -A ADBLOCK_DNS -p tcp --dport 53 \
    -m string --string "$d" --algo kmp -j DROP 2>/dev/null
done < "$MODDIR/bl.txt"

# --- second line of defence: IP layer (covers already-cached answers) ---
if [ -f "$MODDIR/refresh_ips.sh" ]; then
  sh "$MODDIR/refresh_ips.sh" >/dev/null 2>&1
fi

ACTIVE=$(iptables -t raw -L ADBLOCK_DNS -n 2>/dev/null | grep -c "STRING match")
echo "$(date '+%F %T') dns-block raw-table: $ACTIVE rules (from $N domains)" >> "$LOG"
echo "adblock_honor: $ACTIVE DNS rules (raw) + IP layer"

# --- flush resolver cache: a cached answer never hits the wire ---
# Without this the rules are inert for every already-resolved name.
ndc resolver clearnetdns 2>/dev/null
ip netns exec default ndc resolver clearnetdns 2>/dev/null
killall -USR1 netd 2>/dev/null
rm -rf /data/misc/dhcp/dnsmasq* 2>/dev/null
