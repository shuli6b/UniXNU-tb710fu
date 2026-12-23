# KernelSU 双系统一键切换模块（默认安卓 / 一键切 macOS）

适用于 **TB710FU（SM8650Q-AB）** A 槽安卓（ColorOS / Android 14–16）+ B 槽 `unixnu-tb710uefi` / macOS 27.3 双系统场景。

## 特性
- **默认直进安卓**：开机不自动改槽，日常重启零延迟，不产生多余的 GPT 写入。
- **AIDL `IBootControl` 直调**：绕开部分设备上旧版 HIDL `bootctl` 报 `Error getting bootctrl v1.0 module.` 的问题，并使用 `getActiveBootSlot`（事务 1）准确回读下次启动槽位。
- **刷前安全校验**：切槽前先检查 `boot_b` 是否为有效的 UniXNU UEFI 固件（`_FVH` / gzip 封装 `_FVH` / `tb710fu-unixnu` 标记），校验失败绝不改槽。
- **一键切换**：在 KernelSU 管理器模块页点击 **「操作 / ▶」** 按钮即自动切到 B 槽并重启进入 macOS；在 macOS 重启并在 UEFI 菜单点击 **「Android」** 即可切回并恢复默认启动安卓。
- **可选常驻菜单模式**：如需每次重启都进 UEFI 菜单，以 root 执行 `touch /data/adb/unixnu_dualboot/always_uefi_menu`（删除即可恢复默认直进安卓）。

## 打包为 KernelSU 模块 zip

```sh
cd tools/ksu-dualboot-switch
zip -r unixnu-tb710fu-switch.zip module.prop lib.sh service.sh action.sh customize.sh META-INF
```

在 KernelSU 管理器中直接刷入生成的 `unixnu-tb710fu-switch.zip`，重启一次生效。
