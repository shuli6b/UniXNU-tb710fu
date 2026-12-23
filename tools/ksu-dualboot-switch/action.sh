#!/system/bin/sh
# KernelSU Action Button: 1-tap switch from Android (Slot A) to macOS 27.3 (Slot B / UEFI)
# Pass --no-reboot when invoking manually if you only want to arm Slot B without immediate reboot.

MODDIR=${0%/*}
. "$MODDIR/lib.sh"

NO_REBOOT=0
[ "$1" = "--no-reboot" ] && NO_REBOOT=1

CUR=$(getprop ro.boot.slot_suffix)
case "$CUR" in
  _a) TARGET=1; UEFI=_b ;;
  _b) TARGET=0; UEFI=_a ;;
  *)  echo "! 无法识别当前槽位 ($CUR)"; exit 1 ;;
esac

PART=/dev/block/by-name/boot$UEFI
echo "- 正在校验 $UEFI 槽 UniXNU UEFI 固件..."
if ! verify_uefi_slot "$PART"; then
  log "action: $PART 未通过 UniXNU UEFI 校验"
  echo "! 校验失败：$PART 不是有效的 UniXNU UEFI 镜像，未改动槽位"
  exit 1
fi
echo "- 固件校验通过（当前安卓槽 $CUR -> 目标 macOS/UEFI 槽 $UEFI）"

if ! set_active_slot "$TARGET"; then
  log "action: setActiveBootSlot($TARGET) 失败"
  echo "! 切换活动槽位失败，未改动现有设置"
  exit 1
fi

CHK=$(get_active_slot 2>/dev/null)
if [ "$CHK" != "$TARGET" ]; then
  log "action: 写入后回读 '$CHK' != '$TARGET'"
  echo "! 写入后回读为 '$CHK'（预期 $TARGET），已中止重启"
  exit 1
fi

log "action: 已切至槽位 $TARGET ($UEFI)，准备重启进入 macOS 27.3"
echo "- 已成功将活动槽位切换至 B 槽（macOS 27.3 / UniXNU）"
echo "- 提示：切回安卓时，在 macOS 重启并在 UEFI 菜单点「Android」即可恢复默认启动安卓"

if [ "$NO_REBOOT" = 1 ]; then
  echo "- (--no-reboot) 未执行立即重启，下次重启将进入 UEFI / macOS"
  exit 0
fi

echo "- 2 秒后自动重启进入 macOS 27.3..."
sync
sleep 2
svc power reboot 2>/dev/null || reboot
exit 0
