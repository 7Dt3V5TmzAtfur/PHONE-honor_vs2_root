#!/system/bin/sh
# Honor Magic Vs2 (VER-AN00) hardening — one-shot script
# Requires: adb root (uid=0, context=u:r:ksu:s0)
# Targets: 1) OTA block  2) installer scan weaken  3) ad/monitor block
# Safe: does NOT modify any partition.

KSU_MOD=/data/adb/modules/adblock_honor

echo "=========================================="
echo " Honor Vs2 Hardening"
echo "=========================================="
echo "uid=$(id -u) selinux=$(getenforce) kernel=$(uname -r)"
echo ""

# ---------------------------------------------------------------- 1. OTA
echo "=== [1/4] Disable OTA packages ==="
for p in com.hihonor.ouc \
         com.hihonor.android.upgradeguide \
         com.hihonor.systemappsupdater \
         com.hihonor.hnstartupguide; do
  if pm disable-user --user 0 "$p" >/dev/null 2>&1; then
    echo "  OK   $p"
  else
    if pm list packages --user 0 -d 2>/dev/null | grep -q "$p"; then
      echo "  OK   $p (already disabled)"
    else
      echo "  SKIP $p (not installed)"
    fi
  fi
done

# ------------------------------------------------------- 2. OTA cache
echo ""
echo "=== [2/4] Purge OTA cache ==="
if [ -d /data/update/HnOUC ]; then
  BEFORE=$(du -sm /data/update/HnOUC 2>/dev/null | awk '{print $1}')
  rm -rf /data/update/HnOUC/* 2>/dev/null
  AFTER=$(du -sm /data/update/HnOUC 2>/dev/null | awk '{print $1}')
  echo "  purged: ${BEFORE:-0} MB -> ${AFTER:-0} MB"
else
  echo "  SKIP: /data/update/HnOUC not present"
fi

# --------------------------------------------- 3. security/telemetry
echo ""
echo "=== [3/4] Disable security & telemetry packages ==="
for p in com.hihonor.securityserver \
         com.hihonor.securitypluginbase \
         com.hihonor.android.UEInfoCheck; do
  if pm disable-user --user 0 "$p" >/dev/null 2>&1; then
    echo "  OK   $p"
  else
    if pm list packages --user 0 -d 2>/dev/null | grep -q "$p"; then
      echo "  OK   $p (already disabled)"
    else
      echo "  SKIP $p (not installed)"
    fi
  fi
done

# Kill current scan child process (transient; module daemon keeps killing)
SCAN_PIDS=$(ps -A -o PID,NAME 2>/dev/null | grep "systemmanager:security_scan" | awk '{print $1}')
for pid in $SCAN_PIDS; do
  kill -9 "$pid" 2>/dev/null && echo "  killed security_scan pid=$pid"
done

# ---------------------------------------------------- 4. ad blocking
echo ""
echo "=== [4/4] Ad/monitor blocklist (iptables) ==="
if [ -f "$KSU_MOD/post-fs-data.sh" ]; then
  sh "$KSU_MOD/post-fs-data.sh" >/dev/null 2>&1
  RULES=$(iptables -L OUTPUT -n 2>/dev/null | grep -c DROP)
  echo "  applied: $RULES DROP rules"
else
  echo "  WARNING: module not found at $KSU_MOD"
  echo "  Install it first:"
  echo "    adb push files/adblock_honor_module/adblock_honor /data/local/tmp/"
  echo "    adb shell 'mkdir -p $KSU_MOD && cp -r /data/local/tmp/adblock_honor/* $KSU_MOD/'"
fi

# ---------------------------------------------- 3b. clear update badge
echo ""
echo "=== [3b] Clear software-update red dot badge ==="
settings put secure hn_new_system_update 0 2>/dev/null && echo "  hn_new_system_update=0"
settings put secure hn_new_cota_update 0 2>/dev/null && echo "  hn_new_cota_update=0"
settings put system upgrade_guide_lightpot "" 2>/dev/null && echo "  lightpot cleared"
settings put system sys_update_service_state 0 2>/dev/null
settings put system ota_service_updated 0 2>/dev/null
am force-stop com.android.settings 2>/dev/null
echo "  settings app restarted"

# ---------------------------------------------------------- verify
echo ""
echo "=========================================="
echo " VERIFY"
echo "=========================================="
echo -n "root          : "
[ "$(id -u)" = "0" ] && echo "uid=0 OK" || echo "NOT ROOT (run 'adb root' first)"

echo -n "SELinux       : "
getenforce

echo -n "kernelsu.ko   : "
grep -q kernelsu /proc/modules 2>/dev/null && echo "Live OK" || echo "NOT LOADED"

echo -n "OTA packages  : "
N=0
for p in com.hihonor.ouc com.hihonor.android.upgradeguide \
         com.hihonor.systemappsupdater com.hihonor.hnstartupguide; do
  pm list packages --user 0 -d 2>/dev/null | grep -q "$p" && N=$((N+1))
done
echo "$N/4 disabled"

echo -n "update_engine : "
getprop init.svc.update_engine

echo -n "update badge  : "
V=$(settings get secure hn_new_system_update 2>/dev/null)
[ "$V" = "0" ] && echo "off OK" || echo "ON ($V)"

echo -n "iptables DROP : "
iptables -L OUTPUT -n 2>/dev/null | grep -c DROP

echo -n "scan killer   : "
ps -A -o NAME 2>/dev/null | grep -q kscan_kill && echo "running" || echo "not running (starts on module load)"

echo ""
echo "Done. Note: iptables rules vanish on reboot unless KSU module loads."
echo "      Re-run GhostLock after every reboot to restore root + rules."
