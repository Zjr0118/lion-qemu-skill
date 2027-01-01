# 踩坑实录与已验证死路

目录：1 引导/内核红线 · 2 安装源结构 · 3 解包与转换 · 4 安装过程 · 5 脚本语言坑 · 6 环境坑 · 7 已否决路线

## 1 引导/内核红线

- **三不要改**：`-smp 1`、`accel=tcg`、OC config `Kernel→Emulate→DummyPowerManagement=true`。
  - 多核 → `Unsynchronized TSC for cpu 1` panic。
  - 无 DummyPM → `AppleIntelCPUPowerManagement` invalid-opcode panic。
  - KVM/WHPX：本配置不可用（WHPX 嵌套报 hr80370302）；只能 TCG，性能约 2011 上网本，属预期。
- OC 0.6.6 的 quirks 全开曾致 #PF；现 config 已收敛，勿随意加 quirks。
- Lion 无 xHCI 驱动：键盘鼠标必须 `usb-ehci`+`usb-tablet`+`usb-kbd`；ps2 键盘通道在部分挂法下无效。
- QEMU 默认空光驱 → 桌面 "blank DVD" 弹窗：加 `-nodefaults` 消除。

## 2 安装源结构（OC 不识别 ISO 的根因）

- qemu-img 直转产物是**整盘 APM raw**（'ER'@0、'PM'@2048、H+ MDB@37888）；OC 0.6.6 只认 **GPT 包裹的 HFS+ 分区** → 必须 Wrap。
- 挂法必须 `media=disk`；`media=cdrom` 按 2048 字节扇区呈现 → 读错。
- APM 条目字段偏移非标准（name@+16/type@+48，start/cnt 读不出）→ 定位卷改用 **MDB 签名扫描**（H+ @ 卷start+1024，blockSize/totalBlocks BE @MDB+40/+44）。
- GPT 尾长真实 = 33 sectors；历史 build/build_img.py 写 1MB 与实物不符，勿照抄。常量全表见 hashes-layout.md。

## 3 解包与转换

- **7z 解 InstallMacOSX.pkg 的 XAR 不全**：4.7GB 被当 tail data，Payload 仅 24.7MB app bundle → 必须按 XAR TOC 偏移字节级提取 InstallESD.dmg，并与内嵌 SHA1 比对（79e39ccb…）。
- 网络文件系统（如云机 /home）拒 qemu-img 输出锁（"Failed to get resize lock"）；`-o locking=off` 报 Invalid parameter → 回退**本地 /tmp 转换再 mv**。
- 断点续跑：SHA1 校验通过的 InstallESD.dmg 跳过下载与解包。

## 4 安装过程

- 一阶段 ~45min、二阶段 ~25min；**进度条冻结 15–25min 且 qcow2 持续增长 = 正常解包**，不要关。
- 重启后 OC picker 选目标盘 install 项（`Mac OS X Install Data`/`Lion`）才进二阶段。
- Setup Assistant：注册页字段**必填**（dummy 可过）；Password/Verify 两遍必须一致否则红字；"Connecting to Apple…" 超时自动跳过；时区默认洛杉矶，需地图点选+城市下拉。
- 磁盘工具抹盘：Mac OS 扩展（日志式）、名 `Lion`；CLI `installer` 在 Recovery 下 /tmp 只读且报 damaged 误报 → 走 GUI。
- 中文界面：Language & Text 拖简体中文到顶后**注销重登**才生效；时区另在 Date & Time 改。
- 干净关机 = QEMU 进程自动退出、qcow2 停止增长；据此判断卸载完成。

## 5 脚本语言坑（pwsh / python）

- `Math.Min` 需显式 `[int64]` 参数，否则 int32 重载溢出。
- hex 字面量 >int32（0xFFFFFFFF/0xEDB88320）在 pwsh 变 -1/long → 用十进制 `[uint32]4294967295` / `[uint32]3988292384`（crc32）。
- Linux pwsh 下反斜杠拼接成**字面文件名** → 一律 `Join-Path`。
- 函数内改脚本级变量用 `$script:`。
- MemoryStream 整体拷贝会覆盖先写字段（GUID）→ GUID 拷贝放在拷贝之后；备份头另用随机 GUID。
- 字节偏移误乘 512 致 EOF 死循环 → 加 guard。
- 旧 Lion-Go 按精确尺寸校验会在 qcow2 长大后误报"删盘" → fast-path（盘存在即跳过哈希）+ `-lt` 下限校验 + 失败停窗。

## 6 环境坑

- 云机 /usr、/tmp 每轮重置；apt 需 `-o Dir::Etc::sourcelist=/tmp/aliyun.list -o Dir::Etc::sourceparts=-`；便携 pwsh 解出后需 chmod +x。
- Windows 本机 PowerShell 执行策略：快捷方式/右键运行带 `-ExecutionPolicy Bypass`。
- 用户 PATH 曾缺 System32 致 cmd 不识别命令 → 脚本内用全路径探测 QEMU。

## 7 已否决路线（别再试）

OC4VM、VMware+Unlocker（无 macOS 选项/校验失败）、PPC/OpenBIOS、UTM、Clover 单盘挂法（LegacyBoot Not Found/黑屏）、SeaBIOS 直引导。VMware 仅曾用于 Sonoma 盘转换，不用于 Lion。