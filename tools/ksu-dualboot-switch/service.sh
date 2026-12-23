#!/system/bin/sh
# Default behavior: DO NOTHING — keep Android (Slot A) as the default boot OS.
# Only if the user explicitly creates /data/adb/unixnu_dualboot/always_uefi_menu,
# auto-arm Slot B on boot so every reboot shows the UEFI menu.

MODDIR=${0%/*}
. "$MODDIR/lib.sh"

[ -f "$ALWAYS_MENU" ] || exit 0

i=0
while [ "$(getprop sys.boot_completed)" != "1" ]; do
  i=$((i + 1))
  [ $i -gt 90 ] && { log "service: boot_completed 超时，跳过"; exit 0; }
  sleep 2
done
sleep 15

[ -f "$ALWAYS_MENU" ] || exit 0

CUR=$(getprop ro.boot.slot_suffix)
case "$CUR" in
  _a) TARGET=1; UEFI=_b ;;
  _b) TARGET=0; UEFI=_a ;;
  *)  log "service: 无法识别当前槽位 '$CUR'"; exit 0 ;;
esac

PART=/dev/block/by-name/boot$UEFI
verify_uefi_slot "$PART" || { log "service: $PART 未通过 UniXNU UEFI 校验，跳过"; exit 0; }

NOW=$(get_active_slot 2>/dev/null) || { log "service: 无法读取 IBootControl"; exit 0; }
[ "$NOW" = "$TARGET" ] && exit 0

if set_active_slot "$TARGET"; then
  CHK=$(get_active_slot 2>/dev/null)
  log "service(always_uefi_menu): 已设置活动槽=$CHK"
else
  log "service(always_uefi_menu): 切槽失败"
fi
exit 0
