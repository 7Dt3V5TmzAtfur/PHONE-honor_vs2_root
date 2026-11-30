#!/system/bin/sh
MODDIR=${0%/*}
# start scan killer in background
setsid /system/bin/sh $MODDIR/kscan_kill.sh >/dev/null 2>&1 &
