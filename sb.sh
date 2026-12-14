#!/bin/bash
# Djkyc sing-box 内核 SOCKS5 一键脚本
# 用法: bash <(curl -sSL https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps1/main/sb.sh)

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
ensure_shortcut() {
    [[ $EUID -ne 0 ]] && return
    [[ "$SCRIPT_PATH" == "/usr/local/bin/sb" ]] && return
    if [[ -f "$SCRIPT_PATH" ]] && grep -q 'sing-box' "$SCRIPT_PATH" 2>/dev/null; then
        chmod +x "$SCRIPT_PATH" 2>/dev/null || true
        ln -sf "$SCRIPT_PATH" "/usr/local/bin/sb" 2>/dev/null
    else
        if curl -fsSL "https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps1/main/sb.sh" -o "/usr/local/bin/sb" 2>/dev/null \
            && head -n 1 "/usr/local/bin/sb" | grep -q '^#!/bin/bash'; then
            chmod +x "/usr/local/bin/sb"
        else
            rm -f "/usr/local/bin/sb"
        fi
    fi
}
ensure_shortcut

banner() {
    clear
    echo -e "${GREEN} ____  ___ _   _  ____      ____   _____  __ ${PLAIN}"
    echo -e "${GREEN}/ ___||_ _| \\ | |/ ___|    | __ ) / _ \\ \\/ / ${PLAIN}"
    echo -e "${GREEN}\\___ \\ | ||  \\| | |  _ ____|  _ \\| | | \\  /  ${PLAIN}"
    echo -e "${GREEN} ___) || || |\\  | |_| |____| |_) | |_| /  \\  ${PLAIN}"
    echo -e "${GREEN}|____/|___|_| \\_|\\____|    |____/ \\___/_/\\_\\ ${PLAIN}"
    echo -e "${GREEN}sing-box内核版 SOCKS5 - By:Djkyc${PLAIN}"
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
    echo -e "${GREEN}========================================${PLAIN}"
}

install_sb() {
    case "$(uname -m)" in
        x86_64)  SB_ARCH="amd64" ;;
        aarch64) SB_ARCH="arm64" ;;
        armv7l)  SB_ARCH="armv7" ;;
        *) echo -e "${RED}不支持的架构: $(uname -m)${PLAIN}"; return 1 ;;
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

    TMP_DIR=$(mktemp -d)
    PKG="sing-box-${VERSION}-linux-${SB_ARCH}.tar.gz"
    echo -e "${BLUE}正在下载...${PLAIN}"
    if ! curl -fsSL --max-time 300 "https://github.com/SagerNet/sing-box/releases/download/v${VERSION}/${PKG}" -o "${TMP_DIR}/${PKG}"; then
        echo -e "${RED}下载失败${PLAIN}"; rm -rf "$TMP_DIR"; return 1
    fi
    if ! tar -xzf "${TMP_DIR}/${PKG}" -C "$TMP_DIR"; then
        echo -e "${RED}解压失败，下载内容无效${PLAIN}"; rm -rf "$TMP_DIR"; return 1
    fi
    install -m 755 "${TMP_DIR}/sing-box-${VERSION}-linux-${SB_ARCH}/sing-box" "$BIN" || {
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
    systemctl daemon-reload
    systemctl enable sing-box >/dev/null 2>&1
    systemctl restart sing-box
    sleep 2
    if systemctl is-active --quiet sing-box; then
        show_link "$PORT" "$USER_NAME" "$PASSWORD"
    else
        echo -e "${RED}服务启动失败，查看日志: journalctl -u sing-box -n 30${PLAIN}"
        return 1
    fi
}

uninstall_sb() {
    systemctl stop sing-box >/dev/null 2>&1
    systemctl disable sing-box >/dev/null 2>&1
    rm -f "$BIN" "$UNIT"
    rm -rf "$CONF_DIR"
    systemctl daemon-reload
    echo -e "${GREEN}sing-box SOCKS5 已卸载${PLAIN}"
}

status_sb() {
    if [[ ! -x "$BIN" ]]; then
        echo -e "${YELLOW}未安装 sing-box${PLAIN}"; return
    fi
    "$BIN" version | head -1
    echo -n "服务状态: "; systemctl is-active sing-box
    if [[ -f "$INFO" ]]; then
        read -r PORT USER_NAME PASSWORD < "$INFO"
        show_link "$PORT" "$USER_NAME" "$PASSWORD"
    fi
}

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
    4) systemctl restart sing-box && echo -e "${GREEN}已重启${PLAIN}" ;;
    5) exit 0 ;;
    *) echo -e "${RED}无效选择${PLAIN}" ;;
esac
