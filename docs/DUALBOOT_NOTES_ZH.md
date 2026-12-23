# TB710FU 安卓 + macOS 27.3 无损双系统自建与实机避坑指南

> 本文整理自 **Lenovo Xiaoxin Pad Pro GT（`TB710FU`，SM8650Q-AB，8 GB RAM，A 槽 ColorOS 16 移植包 + B 槽原生 macOS 27.3 `26C5035r`）** 从零自建、重分区、排障到最终**默认直进安卓 + 一键切换 macOS** 的完整实机踩坑记录。

---

## 1. 无损双系统分区与槽位架构

核心原则：**绝对不动 A 槽核心分区，所有 macOS 载荷严格隔离在 B 槽与独立 UFS 分区 `sda15` 中。**

| 区域 | 承载系统 | 说明 |
| --- | --- | --- |
| **A 槽**（`boot_a` / `vendor_boot_a` / `vbmeta_a` / `super` 等） | 原安卓（实测 ColorOS 16 `OPD2513` 移植包） | **全程只读不写**；刷前记录 SHA-256，完成后回读核验 100% 未改动 |
| **`sda14` (`userdata`)** | 安卓数据分区 | 从原分区缩小划出空间（示例保留 `115.0 GiB`），必须保留原 GPT `TypeGUID` / `UniqueGUID` |
| **B 槽**（`boot_b` / `vendor_boot_b` / `vbmeta_b`） | `unixnu-tb710uefi` + macOS 27.3 载荷 | `boot_b` 放 UEFI 菜单固件，`vendor_boot_b` 放 86 MiB FAT32 载荷（内核/ADT/固件/驱动），`vbmeta_b` 放 AVB 签名 |
| **`sda15` (`unixnu`)** | macOS 根卷 + 80 GiB 持久化 APFS Data | 示例 `99.7 GiB`，GPT TypeCode `8300`；存放 SHNGROOT v2 镜像与 `.vroot` 哈希表 |

### 重分区与还原安卓 `/data` 注意事项
1. **先做完整备份**：至少备份所有关键分区、各 LUN（`sda..sdf`）GPT 表，以及 TWRP 下打包 `/data` 与 `/data/media`（建议使用 `tar` + `zstd` 实时校验 SHA-256）。
2. **F2FS 格式化参数必须与原系统完全匹配**：
   - ColorOS 16 实测参数：`encrypt,extra_attr,project_quota,quota,verity,casefold`，并指定 `-C utf8 -w 4096 -g android`（加密层级与原分区一致）。
   - 还原完成后务必执行 `fsck.f2fs --dry-run /dev/block/sda14` 确认 0 错误再重启。

---

## 2. 实机踩坑与已验证修复清单

以下每一条均在 8 GB 版 `TB710FU` 真机上定位到根因并验证修复通过：

### 坑 1：从 TWRP 软重启回 ColorOS 16 时 `remoteproc-spss` 崩溃进 900E Ramdump
- **现象**：`/data` 已正常挂载，但在开机约 3 秒时 `/vendor/bin/spdaemon` 触发 `Kernel panic: auth and reset failed for remoteproc 188101c.remoteproc-spss`，掉入 Qualcomm 900E（Sahara Ramdump）。检查 `md_KCONSOLE.BIN` 可见 DRAM 仍保留着 TWRP 阶段的日志，说明 `adb reboot` 与热复位并未对 SPU 硬件彻底掉电。
- **解决**：不要反复软重启，直接**长按电源键 12–15 秒执行硬件冷断电重启**，清掉 SPU 粘滞状态后即可正常启动 ColorOS 16。

### 坑 2：`dc zva` 触发内核 Panic（`Unaligned kernel data abort`, `ESR 0x96000061`）
- **根因**：8 GB 机型 ADT 中若 `/chosen/dram-size` 未覆盖 Bank 0 + Bank 1 完整物理跨度，`wimg_to_pte(VM_WIMG_WCOMB)` 会把高地址 Bank 1 错误映射为 Device-GRE 而非 Normal-NC，执行 `dc zva` 指令立刻触发对齐异常。
- **修复**：在 `kernel.macho.adt` 中设置：
  - `/chosen/dram-base = 0x80000000`
  - `/chosen/dram-size = 0x980000000`

### 坑 3：`NativeUfs: root preparation failed phase=1 window=0`
- **根因**：仅写入 SHNGROOT v1（`ver=1, count=3`）镜像，缺少 `OS` / `SystemOS` / `App` 三个窗口对应的 `.vroot` 块哈希表，导致内核无法通过根卷校验策略。
- **修复**：依据 `scripts/policies/26C5035r/{OS,SystemOS,App}/manifest.header.bin[88:120]` 生成并逐位核验 `OS.vroot`、`SystemOS.vroot`、`App.vroot`，将 `sda15` 升级为 **SHNGROOT v2（`ver=2, count=6`）** 并写入尾部哈希表，刷完后对头部、尾部及窗口起始扇区执行物理 UFS 回读 SHA-256 校验。

### 坑 4：`machine_routines.c:3671 Assertion failed: _unsafe_kernel_text_initialized`
- **根因**：ADT 缺少 `/chosen/kernel-ctrr-to-be-enabled`，导致 `_ml_unsafe_kernel_text_init` 未将 `_unsafe_kernel_text_initialized` 置 1，启动到 `bsd_init` 时断言崩溃。
- **修复**：在 ADT `/chosen` 节点显式写入 `kernel-ctrr-to-be-enabled = u32(0)`。
- **避坑提醒**：`TB710FU` 为真机裸金属启动，**切勿**在 ADT 中照搬虚拟机配置写入 `vmm-present` 或手写 `boot-manifest-hash`（真机运行时自动从 `RootPolicies` 计算）。

### 坑 5：首次启动 `disk2s1: device is not ready` / `GPU addon 23 failed (16)`
- **根因**：全新的 `sda15` 分区尚未建立 80 GiB 持久化 APFS Data 卷头，`NativeAdrenoMetal.bundle` 运行时文件也未写入 Data 卷。
- **修复（必须分两步）**：
  1. 先打包一个带 `data-reset=1` 的**一次性初始化 `vendor_boot_b` + `vbmeta_b`** 刷入 B 槽并启动一次，等待 Data 卷初始化完成并确认 `NativeAdrenoMetal.bundle` 23/23 文件全部写入成功；
  2. **立即替换**为正式生产版 `vendor_boot_b` + `vbmeta_b`（基于 `board.toml` 标准启动参数，**移除 `data-reset=1` 与 `-v vc-text=1`**），否则每次重启都会清空用户数据并停留在冗长串口输出模式。

### 坑 6：开机进度条卡死 / 桌面黑屏 / `WindowServer` `SIGABRT`
- **现象**：内核与驱动启动正常，但进度条停滞或黑屏；CDC 日志中 `WindowServer` 在 `IOMFBDisplay::update_framebuffer_locked`（`x27=0xe00002bc`）反复崩溃。
- **根因**：ADT 中 `/cpus/cpu0..5/timebase-frequency` 误设为 `24000000`，而 SM8650 硬件真实 `CNTFRQ_EL0` 为 **19.2 MHz**（`19200000`）。错误配置使 `timebase-hz=24000000` 的 `5/4` 倍率换算未生效，`GopDisplay` 将面板实际帧率误测为 `150 Hz`，导致 `setDigitalOutMode` 拒绝切频、`WindowServer` 终止。
- **修复**：将 ADT 中全部 6 颗 CPU（`cpu0`–`cpu5`）的 `timebase-frequency` 修正为 `u32(19200000)`。修复后实测 `panel measured_hz=144`、3200×2000 144 Hz 零拷贝直通（`copy=0, err=0`）与 Adreno 750 `NativeAdrenoMetal`（`stage=9/9 live=1, faults=0/0/0`）稳定进入桌面。

### 坑 7：GitHub Actions 自建 APFS Data 种子（`data.dbr`）
- 若在 `macos-15`（arm64）runner 上执行 Data 种子构建遇到环境兼容问题，可改用 `macos-15-intel` runner 生成 80 GiB APFS `data.dbr` 种子包。

---

## 3. 默认启动安卓 + 随时一键切换 macOS 方案

### 为什么不直接用默认的常驻 `slotarm` 模块？
1. 原版 `unixnu-tb710fu-slotarm` 会在安卓每次开机后自动把活动槽切回 B 槽，导致日常重启都先进入 UEFI 菜单（且默认倒计时进入 UniXNU），不符合「日常默认启动安卓」的习惯。
2. 在 ColorOS 16 + KernelSU 实机环境中：
   - `/data/adb/ksu/bin/bootctl` 仅支持旧版 HIDL v1.0，执行会报 `Error getting bootctrl v1.0 module.`；
   - 原版脚本回读时误用了 `bootctl get-current-slot`（返回**当前运行槽**而非**下次启动的活动槽**），会导致回读校验失败。

### 实机验证方案（源码见 [`tools/ksu-dualboot-switch/`](../tools/ksu-dualboot-switch/)）
- **切槽机制**：改用 Android AIDL BootControl HAL 直接调用：
  - 写入下次活动槽：`service call android.hardware.boot.IBootControl/default 9 i32 1`（`setActiveBootSlot`）
  - 回读校验活动槽：`service call android.hardware.boot.IBootControl/default 1`（`getActiveBootSlot`）
- **日常体验**：
  - **默认启动安卓**：模块 `service.sh` 默认不修改槽位，日常开机/重启 0 延迟直进安卓。
  - **安卓 → macOS**：打开 **KernelSU 管理器 → 模块 → 「切换至 macOS（UniXNU 双系统）」 → 点击右侧「操作 / ▶」按钮**，模块自动校验 `boot_b` UEFI 签名、切到 B 槽并回读确认后自动重启进入 UEFI 菜单（8 秒自动进 macOS，或点 `UniXNU` 立刻进入）。
  - **macOS → 安卓**：在 macOS 中选择 ** → 重新启动** → 在 UEFI 中文菜单点 **「Android（切换至槽位 A）」** → 自动切回 A 槽进入安卓，并自动恢复默认启动安卓。
  - **可选切换为每次重启弹菜单**：`touch /data/adb/unixnu_dualboot/always_uefi_menu` 开启，删除即恢复默认直进安卓。

---

## 4. USB CDC 串口调试与快速兜底

| 阶段 | USB 串口标识 | 常用命令 |
| --- | --- | --- |
| **UEFI 菜单阶段** | `TB710FUUEFI001`（`VID 1209 / PID 0001`） | `boot` / `android` / `fastboot` / `recovery` / `edl` / `slot` / `resetslot` / `reboot` |
| **macOS 运行阶段** | `TB710FUCDC001`（`VID 1209 / PID 0001`） | `help` / `disp` / `gpu` / `power` / `cores` / `ps` / `reboot` / `bootloader`（直进 Fastboot） |

**兜底回安卓**：无论在何种情况下，只要进入 Fastboot 执行以下两条命令即可无损回到原安卓系统（前提是 A 槽从未被改动）：

```sh
fastboot --set-active=a
fastboot reboot
```

---

## 5. 已知小项（非阻塞）
- **内置扬声器无声**：若 macOS 日志显示 `TB710FU audio: acf: unavailable on Data and in the boot addon (error 2)`，属于缺少 AW88461 `.acf` 固件配置（蓝牙音频正常，可后续参考安卓侧 `/vendor/firmware/aw882xx_acf.bin` 补充配置）。
- **`locationd` 后台崩溃**：日志中偶尔可见 `locationd` `EXC_ARM_PAC_FAIL`，属无 SEP 硬件的常见现象，不影响日常桌面与图形加速。
