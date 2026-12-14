#!/bin/bash
# Djkyc sing-box 内核 SOCKS5 一键脚本
# 用法: bash <(curl -sSL https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root/sb.sh)

# 退格键兼容（FinalShell等终端发送^H）
stty erase '^H' 2>/dev/null || true
GREEN="\033[0;32m"
YELLOW="\033[0;33m"
BLUE="\033[0;36m"
RED="\033[0;31m"
PLAIN="\033[0m"

BIN="/usr/local/bin/sing-box"
CONF_DIR="/etc/sing-box"
CONF="${CONF_DIR}/config.json"
INFO="${CONF_DIR}/info.txt"
UNIT="/etc/systemd/system/sing-box.service"

if [[ $EUID -ne 0 ]]; then
    echo -e "${RED}错误: 请使用root用户运行此脚本${PLAIN}"
    exit 1
fi

# 快捷命令 sb：运行一次自动创建，之后直接输入 sb 打开
SCRIPT_PATH="$(realpath "$0" 2>/dev/null || echo "$0")"

# 安装完成自动装看门狗（重启自启+掉线拉起）
ensure_watchdog() {
    local tmp
    tmp=$(mktemp /tmp/djkyc-watchdog.XXXXXX) || return 0
    if curl -fsSL "https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root/watchdog.sh" -o "$tmp" \
        && head -n 1 "$tmp" | grep -q '^#!/bin/bash'; then
        bash "$tmp" install
    else
        echo "看门狗自动安装失败，可稍后在工具箱菜单8手动安装"
    fi
    rm -f "$tmp"
}

ensure_shortcut() {
    [[ $EUID -ne 0 ]] && return
    [[ "$SCRIPT_PATH" == "/usr/local/bin/sb" ]] && return
    if [[ -f "$SCRIPT_PATH" && "$SCRIPT_PATH" != "/usr/local/bin/sb" && "$SCRIPT_PATH" != /tmp/* && "$SCRIPT_PATH" != /dev/fd/* ]] && grep -q 'sing-box' "$SCRIPT_PATH" 2>/dev/null; then
        chmod +x "$SCRIPT_PATH" 2>/dev/null || true
        ln -sf "$SCRIPT_PATH" "/usr/local/bin/sb" 2>/dev/null
    else
        if curl -fsSL "https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root/sb.sh" -o "/usr/local/bin/sb" 2>/dev/null \
            && head -n 1 "/usr/local/bin/sb" | grep -q '^#!/bin/bash'; then
            chmod +x "/usr/local/bin/sb"
        else
            rm -f "/usr/local/bin/sb"
        fi
    fi
}
ensure_shortcut

# ---- 当前架构/IP显示 + IPv6机型先装WARP ----
show_machine_info() {
    CUR_ARCH=$(uname -m)
    PUB_IPV4=$(curl -s4 --max-time 6 https://api.ipify.org 2>/dev/null)
    PUB_IPV6=$(curl -s6 --max-time 6 https://api64.ipify.org 2>/dev/null)
}
ensure_warp_if_ipv6_only() {
    # 有IPv4出口就不用WARP
    if curl -s4 --max-time 6 https://api.ipify.org >/dev/null 2>&1; then
        return 0
    fi
    echo -e "\033[1;33m检测到IPv6机型（无IPv4出口），先安装Cloudflare WARP补IPv4...\033[0m"
    if [[ $EUID -ne 0 ]]; then
        echo -e "\033[1;33m非root无法装WARP，跳过（后续下载可能失败）\033[0m"; return 0
    fi
    if ! command -v warp-cli >/dev/null 2>&1; then
        local arch
        case "$(uname -m)" in
            x86_64) arch="amd64" ;;
            aarch64) arch="arm64" ;;
            *) echo -e "\033[0;31mWARP不支持此架构: $(uname -m)\033[0m"; return 0 ;;
        esac
        if command -v apt-get >/dev/null 2>&1; then
            apt-get update -y >/dev/null 2>&1
            apt-get install -y curl gpg >/dev/null 2>&1
            curl -fsSL https://pkg.cloudflareclient.com/pubkey.gpg | gpg --yes --dearmor --output /usr/share/keyrings/cloudflare-warp-archive-keyring.gpg
            echo "deb [arch=${arch} signed-by=/usr/share/keyrings/cloudflare-warp-archive-keyring.gpg] https://pkg.cloudflareclient.com/ $(. /etc/os-release && echo "$VERSION_CODENAME") main" > /etc/apt/sources.list.d/cloudflare-client.list
            apt-get update -y >/dev/null 2>&1
            apt-get install -y cloudflare-warp
        elif command -v dnf >/dev/null 2>&1 || command -v yum >/dev/null 2>&1; then
            curl -fsSL https://pkg.cloudflareclient.com/cloudflare-warp-ascii.repo -o /etc/yum.repos.d/cloudflare-warp.repo
            (dnf install -y cloudflare-warp || yum install -y cloudflare-warp)
        else
            echo -e "\033[0;31m未知包管理器，无法自动装WARP\033[0m"; return 0
        fi
    fi
    systemctl enable --now warp-svc >/dev/null 2>&1
    warp-cli --accept-tos registration new >/dev/null 2>&1 || warp-cli --accept-tos register >/dev/null 2>&1
    warp-cli --accept-tos mode warp >/dev/null 2>&1
    warp-cli --accept-tos connect >/dev/null 2>&1
    sleep 5
    if curl -s4 --max-time 8 https://api.ipify.org >/dev/null 2>&1; then
        echo -e "\033[0;32mWARP已连接，IPv4出口: $(curl -s4 --max-time 8 https://api.ipify.org)\033[0m"
    else
        echo -e "\033[1;33mWARP连接未确认，继续执行（可手动 warp-cli status 检查）\033[0m"
    fi
}
show_machine_info
ensure_warp_if_ipv6_only

banner() {
    clear
    echo -e "${GREEN} ____  ___ _   _  ____      ____   _____  __ ${PLAIN}"
    echo -e "${GREEN}/ ___||_ _| \\ | |/ ___|    | __ ) / _ \\ \\/ / ${PLAIN}"
    echo -e "${GREEN}\\___ \\ | ||  \\| | |  _ ____|  _ \\| | | \\  /  ${PLAIN}"
    echo -e "${GREEN} ___) || || |\\  | |_| |____| |_) | |_| /  \\  ${PLAIN}"
    echo -e "${GREEN}|____/|___|_| \\_|\\____|    |____/ \\___/_/\\_\\ ${PLAIN}"
    echo -e "${GREEN}sing-box内核版 SOCKS5 - By:Djkyc${PLAIN}"
    echo -e "${BLUE}当前架构: ${CUR_ARCH}  IPv4: ${PUB_IPV4:-无}  IPv6: ${PUB_IPV6:-无}${PLAIN}"
    echo -e "${GREEN}快捷命令: sb（输入 sb 打开菜单）  djkyc（工具箱）${PLAIN}"
    echo "=================================================="
}

get_ip() {
    PUBLIC_IP=$(curl -s4 --max-time 8 https://api.ipify.org 2>/dev/null)
    [[ -z "$PUBLIC_IP" ]] && PUBLIC_IP=$(curl -s4 --max-time 8 https://ip.sb 2>/dev/null)
    [[ -z "$PUBLIC_IP" ]] && PUBLIC_IP="你的服务器IP"
}

show_link() {
    local port="$1" user="$2" pass="$3"
    get_ip
    echo -e "${GREEN}========================================${PLAIN}"
    echo -e "${GREEN}SOCKS5(sing-box) 安装成功!${PLAIN}"
    echo -e "服务器: ${PUBLIC_IP}"
    echo -e "端口: ${port}"
    echo -e "用户名: ${user}"
    echo -e "密码: ${pass}"
    echo -e "${BLUE}Telegram一点连接: https://t.me/socks?server=${PUBLIC_IP}&port=${port}&user=${user}&pass=${pass}${PLAIN}"
    echo -e "${BLUE}tg://socks?server=${PUBLIC_IP}&port=${port}&user=${user}&pass=${pass}${PLAIN}"
    echo -e "${GREEN}快捷命令: sb（输入 sb 打开菜单）  djkyc（工具箱）${PLAIN}"
    echo -e "${GREEN}========================================${PLAIN}"
}

install_sb() {
    case "$(uname -m)" in
        x86_64)  SB_ARCH="amd64" ;;
        aarch64) SB_ARCH="arm64" ;;
        armv7l)  SB_ARCH="armv7" ;;
        armv6l)  SB_ARCH="armv6" ;;
        armv5*)  SB_ARCH="armv5" ;;
        i386|i686) SB_ARCH="386" ;;
        riscv64) SB_ARCH="riscv64" ;;
        mips64le) SB_ARCH="mips64le" ;;
        mipsle)  SB_ARCH="mipsle" ;;
        loong64) SB_ARCH="loong64" ;;
        s390x)   SB_ARCH="s390x" ;;
        ppc64le) SB_ARCH="ppc64le" ;;
        *) SB_ARCH="$(uname -m)"
           echo -e "${YELLOW}架构 ${SB_ARCH} 未在常见列表，按同名官方包尝试下载，继续正常运行${PLAIN}" ;;
    esac

    read -r -p "请输入端口 (回车随机10000-60000): " PORT
    [[ -z "$PORT" ]] && PORT=$((RANDOM % 50001 + 10000))
    if ! [[ "$PORT" =~ ^[0-9]+$ ]] || [[ "$PORT" -lt 1 || "$PORT" -gt 65535 ]]; then
        echo -e "${RED}端口无效${PLAIN}"; return 1
    fi
    read -r -p "请输入用户名 (回车随机): " USER_NAME
    [[ -z "$USER_NAME" ]] && USER_NAME="user$(tr -dc 'a-z0-9' </dev/urandom | head -c 6)"
    read -r -p "请输入密码 (回车随机): " PASSWORD
    [[ -z "$PASSWORD" ]] && PASSWORD=$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 12)
    if ! [[ "$USER_NAME" =~ ^[A-Za-z0-9._-]+$ && "$PASSWORD" =~ ^[A-Za-z0-9._-]+$ ]]; then
        echo -e "${RED}用户名/密码只能用字母数字和 . _ -${PLAIN}"; return 1
    fi

    echo -e "${BLUE}正在获取 sing-box 最新版本...${PLAIN}"
    VERSION=$(curl -fsSL --max-time 20 https://api.github.com/repos/SagerNet/sing-box/releases/latest \
        | grep -m1 '"tag_name"' | cut -d'"' -f4 | sed 's/^v//')
    if [[ -z "$VERSION" ]]; then
        echo -e "${RED}获取版本失败，请检查网络${PLAIN}"; return 1
    fi
    echo -e "sing-box v${VERSION} (${SB_ARCH})"

    # Alpine/musl 必须用 musl 版官方包，glibc 版跑不起来
    SB_SUFFIX=""
    if [[ -f /etc/alpine-release ]] || ldd --version 2>&1 | grep -qi musl; then
        case "$SB_ARCH" in
            amd64|arm64|armv7) SB_SUFFIX="-musl" ;;
        esac
    fi
    TMP_DIR=$(mktemp -d)
    PKG="sing-box-${VERSION}-linux-${SB_ARCH}${SB_SUFFIX}.tar.gz"
    echo -e "${BLUE}正在下载...${PLAIN}"
    if ! curl -fsSL --max-time 300 "https://github.com/SagerNet/sing-box/releases/download/v${VERSION}/${PKG}" -o "${TMP_DIR}/${PKG}"; then
        echo -e "${RED}下载失败${PLAIN}"; rm -rf "$TMP_DIR"; return 1
    fi
    if ! tar -xzf "${TMP_DIR}/${PKG}" -C "$TMP_DIR"; then
        echo -e "${RED}解压失败，下载内容无效${PLAIN}"; rm -rf "$TMP_DIR"; return 1
    fi
    install -m 755 "${TMP_DIR}/sing-box-${VERSION}-linux-${SB_ARCH}${SB_SUFFIX}/sing-box" "$BIN" || {
        echo -e "${RED}安装二进制失败${PLAIN}"; rm -rf "$TMP_DIR"; return 1; }
    rm -rf "$TMP_DIR"

    mkdir -p "$CONF_DIR"
    cat > "$CONF" <<JSON
{
  "log": { "level": "warn", "timestamp": true },
  "dns": {
    "servers": [ { "type": "local", "tag": "local" } ],
    "final": "local",
    "strategy": "prefer_ipv4"
  },
  "inbounds": [
    {
      "type": "socks",
      "tag": "socks-in",
      "listen": "::",
      "listen_port": ${PORT},
      "users": [
        { "username": "${USER_NAME}", "password": "${PASSWORD}" }
      ]
    }
  ],
  "outbounds": [
    { "type": "direct", "tag": "direct" }
  ]
}
JSON
    if ! "$BIN" check -c "$CONF"; then
        echo -e "${RED}配置校验失败${PLAIN}"; return 1
    fi
    printf '%s %s %s\n' "$PORT" "$USER_NAME" "$PASSWORD" > "$INFO"
    chmod 600 "$INFO"

    cat > "$UNIT" <<'UNIT_EOF'
[Unit]
Description=sing-box SOCKS5 service
After=network.target nss-lookup.target

[Service]
Type=simple
ExecStart=/usr/local/bin/sing-box run -c /etc/sing-box/config.json
Restart=on-failure
RestartSec=3
LimitNOFILE=1048576

[Install]
WantedBy=multi-user.target
UNIT_EOF
    if [[ -d /run/systemd/system ]] && command -v systemctl >/dev/null 2>&1; then
        systemctl daemon-reload
        systemctl enable sing-box >/dev/null 2>&1
        systemctl restart sing-box
    elif command -v rc-service >/dev/null 2>&1; then
        cat > /etc/init.d/sing-box <<'RC_EOF'
#!/sbin/openrc-run
name="sing-box"
description="sing-box SOCKS5 service"
command="/usr/local/bin/sing-box"
command_args="run -c /etc/sing-box/config.json"
command_background=true
pidfile="/run/sing-box.pid"
depend() { use net; }
RC_EOF
        chmod +x /etc/init.d/sing-box
        rc-update add sing-box default >/dev/null 2>&1
        rc-service sing-box restart
    else
        pkill -x sing-box 2>/dev/null || true
        nohup "$BIN" run -c "$CONF" >/dev/null 2>&1 &
    fi
    sleep 2
    if pgrep -x sing-box >/dev/null 2>&1 || ss -ltn 2>/dev/null | grep -q ":${PORT} " || netstat -ltn 2>/dev/null | grep -q ":${PORT} " || (exec 3<>"/dev/tcp/127.0.0.1/${PORT}") 2>/dev/null; then
        ensure_watchdog
        show_link "$PORT" "$USER_NAME" "$PASSWORD"
    else
        echo -e "${RED}服务启动失败，查看日志: journalctl -u sing-box -n 30${PLAIN}"
        return 1
    fi
}

uninstall_sb() {
    systemctl stop sing-box >/dev/null 2>&1
    systemctl disable sing-box >/dev/null 2>&1
    rc-service sing-box stop >/dev/null 2>&1
    rc-update del sing-box default >/dev/null 2>&1
    pkill -x sing-box 2>/dev/null || true
    rm -f "$BIN" "$UNIT" /etc/init.d/sing-box
    rm -rf "$CONF_DIR"
    systemctl daemon-reload 2>/dev/null || true
    echo -e "${GREEN}sing-box SOCKS5 已卸载${PLAIN}"
}

status_sb() {
    if [[ ! -x "$BIN" ]]; then
        echo -e "${YELLOW}未安装 sing-box${PLAIN}"; return
    fi
    "$BIN" version | head -1
    echo -n "服务状态: "
    if pgrep -x sing-box >/dev/null 2>&1; then echo active; else echo inactive; fi
    if [[ -f "$INFO" ]]; then
        read -r PORT USER_NAME PASSWORD < "$INFO"
        show_link "$PORT" "$USER_NAME" "$PASSWORD"
    fi
}

while true; do
banner
echo "1.安装"
echo "2.卸载"
echo "3.查看状态/链接"
echo "4.重启服务"
echo "5.退出"
echo "By:Djkyc"
read -r -p "请选择 [1-5]: " choice
case "$choice" in
    1) install_sb ;;
    2) uninstall_sb ;;
    3) status_sb ;;
    4) if [[ -d /run/systemd/system ]]; then systemctl restart sing-box
       elif command -v rc-service >/dev/null 2>&1; then rc-service sing-box restart
       else pkill -x sing-box 2>/dev/null; nohup "$BIN" run -c "$CONF" >/dev/null 2>&1 & fi
       echo -e "${GREEN}已重启${PLAIN}" ;;
    5) exit 0 ;;
    *) echo -e "${RED}无效选择${PLAIN}" ;;
esac
echo
read -r -p "按回车返回菜单..." _
done
