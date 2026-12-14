# vps 脚本集

NAT VPS / 小鸡 / 大鸡通用的极简一键脚本集：SOCKS5（microsocks / 3proxy / sing-box）、Hysteria2、Xray + Argo，外加一个 CPU 线程监控。

> TG 一点连接只支持 SOCKS5 格式（`t.me/socks` 链接）。Hysteria2 和 Xray 输出的链接要导入代理客户端（v2rayN、NekoBox 等），TG 里点不开。

---

## 一条命令工具箱（推荐）

所有脚本集中在一个菜单里，自动检测系统/架构/虚拟化/内存/磁盘；每个脚本运行时都会显示当前架构和 IPv4/IPv6，检测到 IPv6 机型（无 IPv4 出口）会先自动安装 Cloudflare WARP 补 IPv4 再继续，按内存给出推荐（<256MB 推 s.sh，256-512MB 推 s5.sh，≥512MB 可选 hy2/xray），直接回车即装推荐项：

```bash
bash <(curl -sSL https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root/tool.sh)
```

每个安装脚本装完会自动安装看门狗（重启自启+掉线拉起）并提示快捷命令。菜单：1) s.sh 2) s5.sh 3) sb.sh 4) hy2.sh 5) xray 6) mt.sh 7) ha.sh 监控 8) 安装看门狗 9) 卸载看门狗 10) 系统更新（一键，自适应 apt/apk/dnf/yum/pacman/zypper）0) 退出。子脚本先下载校验再执行，交互输入正常。

---

## 1. s.sh — SOCKS5 一键安装（推荐）

- 核心：microsocks（现场下载源码编译）
- 适用：root 权限的 VPS，apt / yum / apk(Alpine)，systemd 或 OpenRC / dnf / apk(Alpine)，systemd 或 OpenRC，架构不限（源码编译）
- 功能：检测虚拟化环境、公网 IP、架构；自定义端口/用户名/密码（可无认证）；systemd 托管；快捷命令 `s` 查看配置；可选系统优化（默认不做，合并自原 5.sh，5.sh 已删除）
- 输出：`tg://socks?...` + `https://t.me/socks?...`，TG 一点连接

```bash
bash <(curl -sSL https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root/s.sh)
```

## 2. s5.sh — 3proxy 管理器

- 核心：3proxy 0.9.4（源码编译），适合内存小于 256MB 的小鸡
- 适用：root 权限的 VPS，apt / yum / apk(Alpine)，systemd 或 OpenRC
- 功能：菜单式管理——安装 / 卸载 / 修改配置 / 查看状态 / 网络修复 / 深度测试；自定义端口用户密码；systemd 托管
- 输出：`https://t.me/socks?...`，TG 一点连接
- 备注：2026-12-14 已修复密码文件格式（`用户:CL:密码`），旧版认证永远失败

```bash
bash <(curl -sSL https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root/s5.sh)
```

## 3. sb.sh — SOCKS5 一键安装（sing-box 内核）

- 核心：sing-box 官方最新版（自动获取，amd64 / arm64 / armv7）
- 适用：root 权限的 VPS，内存建议 256MB 以上（内核二进制约 79MB，运行时几十 MB）
- 功能：菜单式——安装 / 卸载 / 查看状态链接 / 重启；自定义端口用户密码（可随机）；systemd 托管；配置带 DNS 本地解析
- 输出：`tg://socks?...` + `https://t.me/socks?...`，TG 一点连接

```bash
bash <(curl -sSL https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root/sb.sh)
```

## 4. hy2.sh — Hysteria2 安装/卸载

- 核心：Hysteria2 官方安装脚本
- 适用：Debian 10+ / Ubuntu，root 权限，IPv4 / IPv6 双栈可选
- 功能：10 个自签证书域名可选、自定义端口/密码、systemd 托管、带卸载，节点信息存 `~/_hy2_url_`
- 输出：`hysteria2://` 链接，导入代理客户端使用（TG 不支持）
- 注意：网卡名不是 eth/ens/eno/enp 开头时可能检测不到公网 IP，生成的链接地址会空，需手动补 IP

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root/hy2.sh)
```

## 5. xray-argo-onekey.sh — Xray + Argo 一键脚本

- 核心：Xray + Cloudflared Argo 隧道，可选 WARP 全局出站
- 适用：主流 Linux VPS，支持非 root 运行
- 功能：菜单式——安装 VLESS+Reality+Vision / VMess+WebSocket+Argo / Shadowsocks-2022 / WARP，修改端口、查看配置、重新生成链接、重置、完全卸载
- 输出：`vless://`、`vmess://`、`ss://` 链接，导入代理客户端使用（TG 不支持）
- 备注：2026-12-14 已修复新版 Xray `x25519` 输出格式变化导致 Reality 私钥为空、服务启动失败的问题

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root/xray-argo-onekey.sh)"
```

## 6. mt.sh — MTProto 代理（mtg 内核）

- 核心：mtg（9seconds/mtg，Go 静态二进制，小内存优化，concurrency 已调小适配小鸡）
- 适用：root 权限的 VPS，内存 128MB 起，amd64 / arm64 / armv7 / armv6 / 386 / mips，systemd 或 OpenRC
- 功能：菜单式——安装 / 卸载 / 查看状态链接 / 重启；自定义端口（默认 443）和伪装域名（FakeTLS）；systemd/OpenRC 托管
- 输出：`tg://proxy?...` + `https://t.me/proxy?...`，TG 一点连接（MTProto 专用，只能给 Telegram 用）

```bash
bash <(curl -sSL https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root/mt.sh)
```

## 7. ha.sh — CPU 线程监控

- 核心：`ps` + `awk`，无安装、无依赖
- 功能：每秒刷新，显示 CPU 占用最高的 20 个线程，超过 10% 高亮标红，Ctrl+C 退出
- 输出：无节点，终端表格

```bash
bash <(curl -sSL https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root/ha.sh)
```

---

## 快捷命令

每个脚本运行一次后自动创建快捷命令（需 root），之后直接输入即可打开对应菜单/查看配置：

| 快捷命令 | 打开 |
|---|---|
| `djkyc` | 工具箱总菜单 |
| `s` | s.sh 配置查看（microsocks） |
| `s5` | s5.sh 菜单（3proxy） |
| `sb` | sb.sh 菜单（sing-box） |
| `hy2` | hy2.sh 菜单（Hysteria2） |
| `mt` | mt.sh 菜单（MTProto） |
| `xargo` | xray-argo 菜单（xray 已被内核占用，故用 xargo） |
| `ha` | ha.sh CPU 线程监控 |

## 按内存选脚本

| 内存 | 推荐 | 说明 |
|---|---|---|
| <128MB | s.sh | microsocks 占用 1MB 级，TG 一点连接 |
| 128-256MB | s.sh / s5.sh | s5 是 3proxy 菜单管理，运行时几 MB |
| 256-512MB | sb.sh / hy2.sh | sing-box、Hysteria2 内核几十 MB，性能和伪装更好 |
| ≥512MB | xray-argo | VLESS Reality / VMess+Argo / SS2022，功能最全，占用最高 |

只给 TG 挂代理：任何内存都优先 s.sh；要协议伪装过墙：512MB 以上选 hy2 或 xray。

## 看门狗 watchdog.sh — 重启自启 + 掉线拉起

通过工具箱菜单 7 安装（需 root）。自动检测服务器上装了哪些脚本的服务（microsocks / 3proxy / sing-box / mtg / hysteria / xray），装了哪个守哪个：

- 有 systemd：开机 30 秒后巡检，之后每 5 分钟一次（timer），并把已装服务设为开机自启
- 无 systemd（LXC/NAT 机）：走 cron，`@reboot` + 每 5 分钟巡检，无 systemd 时按 unit 文件里的启动命令直接拉起
- 日志：`/var/log/djkyc-watchdog.log`
- 注意：Argo 临时隧道重启后域名会变、旧链接失效，不自动拉起，需重跑 xray 脚本选项 2

---

联系方式：电报 https://t.me/djkyc2_bot
