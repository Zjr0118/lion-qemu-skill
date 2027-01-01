# 校验值、官方直链、GPT 布局与 QEMU 参数

## 校验值链（实测）

| 对象 | 尺寸（字节） | 哈希 |
|---|---|---|
| 官方 InstallMacOSX.dmg | 4,720,237,409 | —（下载后按尺寸核对） |
| InstallESD.dmg（XAR 提取中间产物） | 4,706,314,020 | SHA1 `79e39ccb6f8a8c40e500be55a9bf8de0275bd669` |
| raw 整盘 ISO（qemu-img 直转，APM） | 5,148,338,176 | SHA256 `90996331d1da0688a3d8feb751ec33ac012b40ce5a5f0c20cdb685e437401913` |
| **Lion-InstallESD.iso（GPT 包裹，最终安装源）** | 5,149,360,640 | SHA256 `30003bba17b11c9c0a6b6cf911ed18b58fda0a51340f11097548d236896dee7a` |
| HFS+ payload（GPT 分区内容） | 5,148,295,168 | SHA256 `66ec83d12f904f202a33f1609d94a3d98b699842a3a0545662403763e046c52c` |
| OC-Boot.img | 33,554,432 | SHA256 `6c8d527bfd89533ee0d3688cdedc5b77b35ba7b526a8ef762cfdab1685d3f1b9` |
| OVMF_CODE.fd / OVMF_VARS.fd | 1,966,080 / 131,072 | 随仓库分发 |

官方安装器直链（脚本内置；来源页 <https://support.apple.com/102662>）：
`https://updates.cdn-apple.com/2021/macos/041-7683-20210614-E610947E-C7CE-46EB-8860-D26D71F0D3EA/InstallMacOSX.dmg`

## GPT 包裹布局常量（Wrap-LionGPT.ps1 / sh 内嵌 python 共用）

- 分区起始偏移 PART_OFF = 1 MiB；分区 LBA 2048..10057311
- 备份头尾长 = **33 sectors（16,896 B）**，不是 1 MB（历史 build_img.py 写 1MB 是错的，勿照抄）
- 分区 type GUID 字节：`00 53 46 48 00 00 AA 11 AA 11 00 30 65 43 EC AC`（HFS+）
- entry unique GUID：`7B 48 54 77 F2 F8 4C 21 B8 E5 D8 7D BA D1 C1 52`
- 主头 disk GUID：`6D F8 11 DC 6F 56 4C 47 A5 EF 55 6D B9 94 6F 58`
- 备份头 disk GUID：`94 67 BE E1 EE F2 4D 24 B5 2E A0 2D DA 5B 4C C5`（与主头不同，随机常量）
- 分区名 UTF-16LE `Mac OS X Install ESD` 写在 entry+56
- HFS+ 卷定位：MDB 签名 `H+` 位于 卷start+1024；blockSize/totalBlocks 大端 @MDB+40/+44 = 4096 / 1,256,908；卷 start=36,864（raw 内）；**不要解析 APM 条目**（其 name/type 字段偏移非标准，start/cnt 读不出）

## 完整 QEMU 参数块（安装态；日常态去掉 index=2 安装源）

```
-machine q35,accel=tcg
-nodefaults
-cpu Penryn,+ssse3,+sse4.2,+popcnt,+aes,+xsave
-smp 1 -m 4096
-device isa-applesmc,osk="ourhardworkbythesewordsguardedpleasedontsteal(c)AppleComputerInc"
-drive if=pflash,format=raw,readonly=on,file=OVMF_CODE.fd
-drive if=pflash,format=raw,file=vars.fd            # 每次从 OVMF_VARS.fd 复制
-drive file=OC-Boot.img,format=raw,if=ide,index=0,media=disk
-drive file=Lion-installed.qcow2,format=qcow2,if=ide,index=1,media=disk
-drive file=Lion-InstallESD.iso,format=raw,if=ide,index=2,media=disk   # 仅安装态
-vga std -display sdl
-device usb-ehci,id=ehci0 -device usb-tablet,bus=ehci0.0 -device usb-kbd,bus=ehci0.0
-netdev user,id=n0 -device e1000,netdev=n0
```

OSK 串为公开 hackintosh 惯例（OSX-KVM 等公开库同款），SMC 模拟必需。