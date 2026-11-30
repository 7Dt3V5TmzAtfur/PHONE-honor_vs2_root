#!/system/bin/sh
: > /data/local/tmp/ips.txt
while read -r d; do
  case "$d" in ""|\#*) continue;; esac
  ping -c1 -W1 "$d" 2>/dev/null | head -1 | sed -n 's/.*(\([0-9.]\{7,15\}\)).*/\1/p' >> /data/local/tmp/ips.txt.tmp
  sed -i "s/^/$d /" /data/local/tmp/ips.txt.tmp 2>/dev/null
  cat /data/local/tmp/ips.txt.tmp >> /data/local/tmp/ips.txt 2>/dev/null
  : > /data/local/tmp/ips.txt.tmp
done < /data/local/tmp/bl.txt
wc -l /data/local/tmp/ips.txt
head -10 /data/local/tmp/ips.txt
