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

# ------------------------------------ 3c. cloud monitoring (2026-12-01)
echo ""
echo "=== [3c] Disable cloud monitoring packages ==="
# Honor's own telemetry stack, verified on 2026-12-01 (see docs/05 §3.5):
#   ddmp     HnDRSP - Device Report/Statistics Platform. 92x Tracker,
#            48x deviceinfo, 17x StatisticInfo. PERSISTENT.
#   collect  HnCollect - HiAnalytics SDK (hianalytics/HAEvent/eventId),
#            467x Exception (crash reporting). Collects imei/oaid/udid/
#            androidId/latitude/longitude. Holds CAPTURE_VIDEO_OUTPUT,
#            READ_FRAME_BUFFER, BIND_ACCESSIBILITY_SERVICE.
#
# NOT touched on purpose:
#   collectcenter    Honor Notes/Favourites (Memo/Note/Workspace)
#   dmsdp            Distributed device virtualization (screen share)
#   hiview*          already disabled in an earlier batch
for p in com.hihonor.ddmp com.hihonor.collect; do
  if pm disable-user --user 0 "$p" >/dev/null 2>&1; then
    echo "  OK   $p"
  else
    if pm list packages --user 0 -d 2>/dev/null | grep -q "$p"; then
      echo "  OK   $p (already disabled)"
    else
      echo "  SKIP $p (not installed)"
    fi
  fi
  cmd appops set "$p" RUN_ANY_IN_BACKGROUND deny >/dev/null 2>&1
  am force-stop "$p" >/dev/null 2>&1
done

# Google ad stack (same packages already handled on the OPPO device).
for p in com.android.adservices.api \
         com.android.ondevicepersonalization.services; do
  if pm disable-user --user 0 "$p" >/dev/null 2>&1; then
    echo "  OK   $p"
  elif pm list packages --user 0 -d 2>/dev/null | grep -q "$p"; then
    echo "  OK   $p (already disabled)"
  else
    echo "  SKIP $p (not installed)"
  fi
  cmd appops set "$p" RUN_ANY_IN_BACKGROUND deny >/dev/null 2>&1
  am force-stop "$p" >/dev/null 2>&1
done

# ------------------------------------ 3d. Qualcomm QDMA (2026-12-01)
echo ""
echo "=== [3d] Neutralize Qualcomm QDMA (com.qti.qcc) ==="
# Qualcomm Device Management and Analytics: 212x "qdma", 44x "Collectors",
# 19x "QDMASTATSD". Declared android:persistent="true", so ActivityManager
# respawns it (*PERS*) - disable/suspend/kill all fail to stop the process.
# After enabled=3 however it writes nothing and opens no sockets, so the
# remaining step is a UID-level iptables DROP as a safety net.
QCC_PKG=com.qti.qcc
if pm list packages 2>/dev/null | grep -q "^package:$QCC_PKG$"; then
  pm disable-user --user 0 "$QCC_PKG" >/dev/null 2>&1 && echo "  OK   $QCC_PKG disabled"
  cmd appops set "$QCC_PKG" RUN_ANY_IN_BACKGROUND deny >/dev/null 2>&1
  pm suspend --user 0 "$QCC_PKG" >/dev/null 2>&1 && echo "  OK   $QCC_PKG suspended"
  am force-stop "$QCC_PKG" >/dev/null 2>&1

  QCC_UID=$(pm list packages -U 2>/dev/null | grep "$QCC_PKG" | grep -oE 'uid:[0-9]+' | cut -d: -f2)
  if [ -n "$QCC_UID" ]; then
    iptables -D OUTPUT -m owner --uid-owner "$QCC_UID" -j DROP 2>/dev/null
    if iptables -I OUTPUT -m owner --uid-owner "$QCC_UID" -j DROP 2>/dev/null; then
      echo "  OK   iptables DROP uid=$QCC_UID ($QCC_PKG)"
    else
      echo "  WARN could not add iptables rule for uid=$QCC_UID"
    fi
  fi
else
  echo "  SKIP $QCC_PKG (not installed)"
fi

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

echo -n "cloud monitor : "
CM=0
for p in com.hihonor.ddmp com.hihonor.collect \
         com.android.adservices.api com.android.ondevicepersonalization.services; do
  pm list packages --user 0 -d 2>/dev/null | grep -q "$p" && CM=$((CM+1))
done
echo "$CM/4 disabled"

echo -n "qualcomm qdma : "
if pm list packages --user 0 -d 2>/dev/null | grep -q '^package:com.qti.qcc$'; then
  U=$(pm list packages -U 2>/dev/null | grep com.qti.qcc | grep -oE 'uid:[0-9]+' | cut -d: -f2)
  if iptables -S OUTPUT 2>/dev/null | grep -q "uid-owner $U"; then
    echo "disabled + net-blocked (uid=$U)"
  else
    echo "disabled (iptables rule missing)"
  fi
else
  echo "NOT disabled"
fi

echo ""
echo "Done. Note: iptables rules vanish on reboot unless KSU module loads."
echo "      Re-run GhostLock after every reboot to restore root + rules."
echo "      The UID DROP rule for com.qti.qcc is re-applied by this script."
