---
name: lion-qemu
display_name: "老苹果虚拟机"
description: 在 Windows/Linux 的 QEMU（纯 TCG）中安装、启动、排障 Mac OS X Lion 10.7.5 的已验证方案：OpenCore+OVMF 引导套件、官方安装器下载与 GPT 包裹转 ISO 脚本、一键安装/日常启动脚本、哈希校验与踩坑实录。当用户提到 Lion / 10.7 / 老 Mac / 旧 macOS 虚拟机、QEMU 跑苹果系统、OC 不识别安装 ISO、Lion 安装器或 Setup Assistant 卡住、或要把该方案发布到 GitHub 时使用。不用于 Sonoma/Tahoe 等新系统黑苹果。
---

# 老苹果虚拟机

在 QEMU 纯 TCG 下部署原版 Mac OS X Lion 10.7.5 的完整验证方案（安装→Setup Assistant→中文桌面→日常启动已实测闭环）。公开仓库：<https://github.com/Zjr0118/Lion-QEMU-Kit>。

## 资源导航

- `scripts/Get-LionISO.ps1` / `scripts/get-lion-iso.sh`：官方 dmg 下载→XAR 精确解包→raw→GPT 包裹→哈希自检；断点续跑；sh 第二参数可 wrap-only
- `scripts/Wrap-LionGPT.ps1`：已有 raw 整盘镜像秒转 OC 可识别的 GPT 包裹结构
- `scripts/Start-Lion-Installer.ps1` / `scripts/start-lion-installer.sh`：一键进安装器（自动建目标 qcow2；ps1 用 `-TargetGB`、sh 用第二参数）
- `scripts/Lion-Go.ps1` / `scripts/lion-go.sh`：装好后一键日常启动（Win / Linux）
- `assets/lion.ico`：桌面快捷方式图标
- `references/hashes-layout.md`：校验值、官方直链、GPT 布局常量、完整 QEMU 参数块 —— 改参数或核对产物前必读
- `references/troubleshooting.md`：全部踩坑与已验证死路 —— 任何报错先查这里
- `references/publishing.md`：套件发布/更新到 GitHub 的认证与权限要点
- B 站 48 秒实测演示视频：<https://www.bilibili.com/video/BV1xb2aziECb/>（给用户看效果/对外宣传用；官网与 README 同入口）

## 核心工作流

1. **取套件**：`git clone https://github.com/Zjr0118/Lion-QEMU-Kit` 或下载 ZIP。**OC-Boot.img / OVMF_CODE.fd / OVMF_VARS.fd 只从仓库取**（skill 不 bundling 二进制）。本 skill 的 scripts 与仓库同源可直接用。
2. **做安装源**：Windows 右键运行 `Get-LionISO.ps1`；Linux `bash get-lion-iso.sh`。产物 `Lion-InstallESD.iso` 应为 5,149,360,640 字节、SHA256 `30003bba…`（全值见 hashes-layout.md）。已有 raw 只包裹：`Wrap-LionGPT.ps1 -RawIso <raw>` 或 `bash get-lion-iso.sh <outdir> <raw>`。
3. **安装**：运行 `Start-Lion-Installer.ps1`。OC picker 选 "Mac OS X Install ESD" → 磁盘工具抹目标盘为 **Mac OS 扩展（日志式）**、名 `Lion` → 重新安装 Mac OS X → 同意 → 选 `Lion`。一阶段约 45min；自动重启后 picker 选目标盘 install 项（`Mac OS X Install Data`/`Lion`）进二阶段约 25min。**进度冻结 15–25min 且 qcow2 仍在增长 = 正常解包，别关**。Setup Assistant：注册字段必填（可 dummy）、密码两遍一致、"Connecting to Apple…" 超时自动跳过、时区在地图点选。完成后苹果菜单关机。
4. **日常**：Windows `Lion-Go.ps1`、Linux `bash lion-go.sh`，直接进桌面。中文界面：系统偏好设置→Language & Text→拖「简体中文」到顶→注销重登；时区在日期与时间里地图点选。快捷方式目标 `powershell.exe -ExecutionPolicy Bypass -File …\Lion-Go.ps1`，图标用 `assets/lion.ico`。
5. **排障/改参数**：先读 `references/troubleshooting.md`；核对哈希与参数读 `references/hashes-layout.md`。

## 硬约束（红线）

- **三不要改**：`-smp 1`、`accel=tcg`、OC config 内 `Kernel→Emulate→DummyPowerManagement=true`。多核触发 TSC panic；无 DummyPM 触发 AICPM invalid-opcode panic；KVM/WHPX 本配置不可用。
- 安装源必须 **GPT 包裹** 且按硬盘挂 `if=ide,index=2,media=disk`；APM 整盘 raw 或 `media=cdrom`（2048 扇区呈现）都会让 OC 0.6.6 读不到。
- USB 用 `usb-ehci` + `usb-tablet` + `usb-kbd`（Lion 无 xHCI 驱动）；`-nodefaults` 消除空光驱 blank DVD 弹窗。
- 不分发任何 Apple 二进制（整盘/InstallESD/ISO 不入库）；安装器只从苹果官方直链取。
- 修改使用者既有的虚拟机磁盘、启动脚本或系统设置前必须先征得同意；已装好的机器日常只跑 `Lion-Go.ps1`，不要重建或覆盖其 qcow2。