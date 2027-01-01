# 发布/更新套件到 GitHub

仓库：<https://github.com/Zjr0118/Lion-QEMU-Kit>（账号 Zjr0118，公开）。云侧 kit 源目录：`/home/user/Doubao/chats/38461148020988930/Lion-QEMU/kit/`（与本 skill scripts 同源）。

## 认证与权限（实测）

- 细粒度 PAT（`github_pat_…`，用户记忆 p1_BAFupcOkZqg/p1_BANEg9p7SMo）**无建库权限**：POST /user/repos 报 "Resource not accessible by personal access token"；读 /user 正常。
- classic token（`ghp_…`，记忆 p1_BAJOBTuoCiQ，repo 全 scope 含 delete_repo/workflow）可建库可推送。**建库用 classic**。
- git 智能 HTTP **只认 Basic**：`-c http.extraHeader="Authorization: Basic $(printf 'x-access-token:%s' "$TOKEN" | base64 -w0)"`；Bearer 头对 git 无效（会回落问 Username）。API（curl）则 Bearer 可用。
- 变量展开顺序坑：`PAT=x nohup git -c http.extraHeader="…$PAT"` 中 $PAT 在当前 shell 展开为空 → 先 `export` 再引用。
- 加 `-c credential.helper=` 禁掉 gh credential helper 干扰（否则报 erase not supported）。
- 推送输出含 token 时先脱敏再展示：`sed 's/ghp_[A-Za-z0-9]*/ghp_***/g'`。

## 更新流程

1. 改 kit/ 内文件（脚本改动须实测：pwsh 语法 Parser + 全链路哈希自检 30003bba…）。
2. `git add -A && git commit`；push 用上述 Basic 头；大文件加 `-c http.postBuffer=524288000`。
3. 验证：匿名 `curl -o /dev/null -w '%{http_code}' https://github.com/Zjr0118/Lion-QEMU-Kit` 与 raw README 均 200；API contents 列表核对文件齐全。
4. 同步本 skill：scripts/ 与 kit 保持同源拷贝；红线/常量变更同步 references。

## 分发边界（用户已批准）

只传开源/自创：OC-Boot.img（内含 OpenCore BSD-3）、OVMF（BSD-2-Clause-Patent）、脚本与文档（MIT）、lion.ico。**不传任何 Apple 二进制**（整盘 qcow2/dmg/InstallESD/ISO）——EULA 再分发侵权 + 盘内含用户账户隐私 + GitHub 单文件 100MB/Release 2GB 限额。README 与 LICENSE 已声明"不含 Apple 软件、安装器自官方直链获取"。