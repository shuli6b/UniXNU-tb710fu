#!/system/bin/sh
# Shared helpers for UniXNU TB710FU dual-boot switcher (Android A <-> macOS/UEFI B)

LOG=/data/local/tmp/unixnu_switch.log
FLAG_DIR=/data/adb/unixnu_dualboot
ALWAYS_MENU=$FLAG_DIR/always_uefi_menu
MARKER=tb710fu-unixnu

log() {
  echo "$(date '+%m-%d %H:%M:%S') $*" >>"$LOG"
}

# Read next active boot slot (0 = _a, 1 = _b) via AIDL IBootControl/default txn 1 (getActiveBootSlot)
get_active_slot() {
  if command -v service >/dev/null 2>&1; then
    out=$(service call android.hardware.boot.IBootControl/default 1 2>/dev/null) || return 1
    set -- $out
    [ "$3" = "00000000" ] || return 1
    case "$4" in
      00000000) echo 0; return 0 ;;
      00000001) echo 1; return 0 ;;
    esac
  fi
  return 1
}

# Set next active boot slot (0 = _a, 1 = _b) via AIDL IBootControl/default txn 9 (setActiveBootSlot)
set_active_slot() {
  if command -v service >/dev/null 2>&1; then
    out=$(service call android.hardware.boot.IBootControl/default 9 i32 "$1" 2>/dev/null) || return 1
    set -- $out
    [ "$3" = "00000000" ]
    return $?
  fi
  return 1
}

verify_uefi_slot() {
  PART="$1"
  [ -e "$PART" ] || return 1
  SIG=0
  dd if="$PART" bs=1 skip=40 count=4 2>/dev/null | grep -q '_FVH' && SIG=1
  if [ "$SIG" = 0 ] && head -c 8 "$PART" 2>/dev/null | grep -q 'ANDROID!'; then
    dd if="$PART" bs=4096 skip=1 count=1024 2>/dev/null | gzip -dc 2>/dev/null | grep -aq '_FVH' && SIG=1
  fi
  if [ "$SIG" = 0 ]; then
    dd if="$PART" bs=1048576 count=8 2>/dev/null | grep -aq "$MARKER" && SIG=1
  fi
  [ "$SIG" = 1 ]
}
