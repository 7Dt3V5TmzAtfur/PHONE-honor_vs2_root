#!/system/bin/sh
# Clear old DROP rules
iptables -L OUTPUT -n --line-numbers 2>/dev/null | grep DROP | awk '{print $1}' | sort -rn | while read n; do
  iptables -D OUTPUT "$n" 2>/dev/null
done
ip6tables -L OUTPUT -n --line-numbers 2>/dev/null | grep DROP | awk '{print $1}' | sort -rn | while read n; do
  ip6tables -D OUTPUT "$n" 2>/dev/null
done
# Add rules from resolved IPs (last field = IP)
N=0
while read -r line; do
  ip=$(echo "$line" | awk '{print $NF}')
  case "$ip" in
    [0-9]*.[0-9]*.[0-9]*.[0-9]*)
      iptables -I OUTPUT -d "$ip" -j DROP 2>/dev/null && N=$((N+1))
      ;;
  esac
done < /data/local/tmp/ips.txt
echo "added rules: $N"
echo "--- verify ---"
iptables -L OUTPUT -n 2>/dev/null | grep -c DROP
