# KernelSU module install hook
set_perm "$MODPATH/lib.sh"     0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/action.sh"  0 0 0755
mkdir -p /data/adb/unixnu_dualboot 2>/dev/null
rm -f /data/adb/unixnu_dualboot/always_uefi_menu 2>/dev/null
ui_print "- 已安装 UniXNU 双系统切换模块（默认启动安卓）"
ui_print "- 在 KernelSU 模块页点「操作 / ▶」即可一键重启进入 macOS 27.3"
