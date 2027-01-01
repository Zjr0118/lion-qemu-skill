# lion-qemu-skill 🦁

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Companion kit](https://img.shields.io/github/v/release/Zjr0118/Lion-QEMU-Kit?label=companion%20kit)](https://github.com/Zjr0118/Lion-QEMU-Kit/releases/latest)
[![Kit stars](https://img.shields.io/github/stars/Zjr0118/Lion-QEMU-Kit?style=social)](https://github.com/Zjr0118/Lion-QEMU-Kit)

**An agent skill that packages the fully verified deployment of stock Mac OS X Lion 10.7.5 in QEMU (pure TCG) on Windows / Linux** — install → Setup Assistant → localized desktop → clean shutdown → daily boot, all tested end-to-end. Companion of [Lion-QEMU-Kit](https://github.com/Zjr0118/Lion-QEMU-Kit).

▶ **48-second install demo (Bilibili, Chinese):** https://www.bilibili.com/video/BV1xb2aziECb/
🌐 **Kit website (install timelapse + checksums):** https://zjr0118.github.io/Lion-QEMU-Kit/

## What's inside

```
SKILL.md                      entry point: workflow, red lines, pointers
scripts/                      Get-LionISO / Wrap-LionGPT / Start-Lion-Installer / Lion-Go (.ps1 + .sh)
references/hashes-layout.md   checksums, Apple official CDN link, GPT constants, full QEMU parameter block
references/troubleshooting.md every pitfall and verified dead end — read first on any error
references/publishing.md      GitHub auth/permission notes for kit maintainers
assets/lion.ico               desktop shortcut icon
agents/                       agent manifests (doubao / openai)
```

No Apple binaries are bundled: scripts fetch the installer from Apple's official CDN and verify hashes at every stage.

## Install as a skill

- **Doubao / SKILL.md-compatible agents**: clone this repo into your user skills directory as `lion-qemu` (e.g. `.user_skills/lion-qemu/`), then invoke by name ("老苹果虚拟机" in the Doubao skill panel).
- **Any other agent**: point it at `SKILL.md`; the workflow, hard constraints and references are self-contained.
- **Humans**: you probably want the [kit repo](https://github.com/Zjr0118/Lion-QEMU-Kit) (one-click scripts + boot image + README) instead.

## The three red lines (do not change)

`-smp 1` · `accel=tcg` · `DummyPowerManagement=true` inside `OC-Boot.img`.
Multi-core → unsynchronized-TSC panic; no DummyPM → AppleIntelCPUPowerManagement panic; KVM/WHPX unusable with this configuration. Details and every other pitfall: `references/troubleshooting.md`.

## 中文简介

把「Windows / Linux 纯 QEMU（TCG）安装并日常使用原版 Mac OS X Lion 10.7.5」的完整验证方案打包成 Agent 技能：一键脚本（ps1 + sh）、哈希校验链、GPT 包裹工具、全部踩坑记录。安装器由脚本自苹果官方直链获取，仓库不含任何 Apple 二进制。

- 配套套件仓库：<https://github.com/Zjr0118/Lion-QEMU-Kit>（官网含安装 timelapse）
- 48 秒实测视频（B 站）：<https://www.bilibili.com/video/BV1xb2aziECb/>
- 红线：`-smp 1`、`accel=tcg`、OC 内 `DummyPowerManagement=true`，详见 `references/troubleshooting.md`
- 安装为技能：克隆本仓库到技能目录命名 `lion-qemu`（豆包技能面板名「老苹果虚拟机」）

## License

MIT (scripts & docs). OpenCore BSD-3, OVMF BSD-2-Clause-Patent are fetched from their upstreams by the kit; Mac OS X Lion © Apple Inc. — not distributed here.