#!/system/bin/sh
# Persistently kill Honor security_scan child process
LOG=/data/local/tmp/kscan_kill.log
while true; do
  PIDS=$(ps -A -o PID,NAME 2>/dev/null | grep "systemmanager:security_scan" | awk '{print $1}')
  for p in $PIDS; do
    kill -9 "$p" 2>/dev/null && echo "$(date +%H:%M:%S) killed $p" >> "$LOG"
  done
  sleep 5
done
