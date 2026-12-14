#!/bin/bash

# 颜色定义
# 退格键兼容（FinalShell等终端发送^H）
stty erase '^H' 2>/dev/null || true
GREEN="\033[0;32m"
YELLOW="\033[0;33m"
BLUE="\033[0;36m"
RED="\033[0;31m"
PLAIN="\033[0m"

# 脚本自身路径（cd之前记下，快捷命令用）；合并自5.sh的快捷命令/可选优化
SCRIPT_PATH="$(realpath "$0" 2>/dev/null || echo "$0")"
SCRIPT_URL="https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root/s.sh"

# ---- 当前架构/IP显示 + IPv6机型先装WARP ----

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

# 检查是否为root用户
if [[ $EUID -ne 0 ]]; then
    echo -e "${RED}错误: 请使用root用户运行此脚本${PLAIN}"
    exit 1
fi

# 检测虚拟化环境
check_virt() {
    echo -e "${BLUE}正在检测虚拟化环境...${PLAIN}"
    
    if grep -q docker /proc/1/cgroup 2>/dev/null; then
        echo -e "${YELLOW}检测到Docker环境${PLAIN}"
    elif grep -q lxc /proc/1/cgroup 2>/dev/null; then
        echo -e "${YELLOW}检测到LXC环境${PLAIN}"
    elif [[ -f /proc/user_beancounters ]]; then
        echo -e "${YELLOW}检测到OpenVZ环境${PLAIN}"
    elif grep -q -E "(vmx|svm)" /proc/cpuinfo; then
        echo -e "${YELLOW}检测到KVM环境${PLAIN}"
    elif dmesg | grep -q -i "vmware"; then
        echo -e "${YELLOW}检测到VMware环境${PLAIN}"
    elif dmesg | grep -q -i "xen"; then
        echo -e "${YELLOW}检测到Xen环境${PLAIN}"
    elif dmesg | grep -q -i "hyper-v"; then
        echo -e "${YELLOW}检测到Hyper-V环境${PLAIN}"
    fi
    
    # 检测NAT
    local wan_ip=$(curl -s https://api.ipify.org)
    local lan_ip=$(hostname -I 2>/dev/null | awk '{print $1}')
    [[ -z "$lan_ip" ]] && lan_ip=$(ip -4 addr show scope global 2>/dev/null | awk '/inet /{split($2,a,"/"); print a[1]; exit}')
    
    if [[ "$wan_ip" != "$lan_ip" ]]; then
        echo -e "${YELLOW}检测到可能是NAT环境${PLAIN}"
    fi
}

# 获取公网IP
get_ip() {
    echo -e "${BLUE}正在获取公网IP...${PLAIN}"
    IP=$(curl -s https://api.ipify.org)
    if [[ -z "$IP" ]]; then
        IP=$(curl -s https://ipinfo.io/ip)
    fi
    if [[ -z "$IP" ]]; then
        IP=$(curl -s https://api.ip.sb/ip)
    fi
    if [[ -z "$IP" ]]; then
        echo -e "${RED}无法获取公网IP，请检查网络连接${PLAIN}"
        exit 1
    fi
    echo -e "${GREEN}公网IP: ${IP}${PLAIN}"
}

# 检测系统架构
check_arch() {
    echo -e "${BLUE}正在检测系统架构...${PLAIN}"
    ARCH=$(uname -m)
    case $ARCH in
        x86_64)
            ARCH="amd64"
            ;;
        aarch64)
            ARCH="arm64"
            ;;
        armv7l)
            ARCH="arm"
            ;;
        *)
            echo -e "${YELLOW}架构 $ARCH 未在常见列表，microsocks源码编译不限架构，继续正常运行${PLAIN}"
            ;;
    esac
    echo -e "${GREEN}系统架构: $ARCH${PLAIN}"
}

# 安装依赖
install_deps() {
    echo -e "${BLUE}正在安装依赖...${PLAIN}"
    
    if command -v apt &>/dev/null; then
        apt update -y
        apt install -y curl wget tar gzip
    elif command -v yum &>/dev/null; then
        yum install -y curl wget tar gzip
    elif command -v dnf &>/dev/null; then
        dnf install -y curl wget tar gzip
    elif command -v apk &>/dev/null; then
        apk add --no-cache curl wget tar gzip bash
    else
        echo -e "${RED}不支持的包管理器${PLAIN}"
        exit 1
    fi
}

# 下载并安装microsocks
install_microsocks() {
    echo -e "${BLUE}正在下载并安装microsocks...${PLAIN}"
    
    # 创建临时目录
    TMP_DIR=$(mktemp -d)
    cd $TMP_DIR
    
    # 下载microsocks
    GITHUB_URL="https://github.com/rofl0r/microsocks/archive/refs/heads/master.tar.gz"
    wget -q $GITHUB_URL -O microsocks.tar.gz
    
    if [[ $? -ne 0 ]]; then
        echo -e "${RED}下载microsocks失败${PLAIN}"
        exit 1
    fi
    
    # 解压
    tar -xzf microsocks.tar.gz
    cd microsocks-master
    
    # 安装编译依赖
    if command -v apt &>/dev/null; then
        apt install -y gcc make
    elif command -v yum &>/dev/null; then
        yum install -y gcc make
    elif command -v dnf &>/dev/null; then
        dnf install -y gcc make
    elif command -v apk &>/dev/null; then
        apk add --no-cache gcc make musl-dev
    fi
    
    # 编译
    make
    
    # 安装
    cp microsocks /usr/local/bin/
    
    # 清理
    cd /
    rm -rf $TMP_DIR
    
    echo -e "${GREEN}microsocks安装完成${PLAIN}"
}

# 配置systemd服务
setup_service() {
    # 保留 systemd unit 文件（看门狗靠它解析启动命令），按系统实际启动
    mkdir -p /etc/systemd/system
    cat > /etc/systemd/system/microsocks.service << EOF
[Unit]
Description=MicroSocks SOCKS5 Server
After=network.target

[Service]
Type=simple
ExecStart=/usr/local/bin/microsocks -i 0.0.0.0 -p $PORT -u $USERNAME -P $PASSWORD
Restart=on-failure
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF

    if [[ -d /run/systemd/system ]] && command -v systemctl >/dev/null 2>&1; then
        echo -e "${BLUE}正在配置systemd服务...${PLAIN}"
        systemctl daemon-reload
        systemctl enable microsocks
        systemctl restart microsocks
        echo -e "${GREEN}systemd服务配置完成并已启动${PLAIN}"
    elif command -v rc-service >/dev/null 2>&1; then
        echo -e "${BLUE}检测到Alpine/OpenRC，正在配置OpenRC服务...${PLAIN}"
        cat > /etc/init.d/microsocks <<RC_EOF
#!/sbin/openrc-run
name="microsocks"
description="MicroSocks SOCKS5 Server"
command="/usr/local/bin/microsocks"
command_args="-i 0.0.0.0 -p $PORT -u $USERNAME -P $PASSWORD"
command_background=true
pidfile="/run/microsocks.pid"
depend() { use net; }
RC_EOF
        chmod +x /etc/init.d/microsocks
        rc-update add microsocks default >/dev/null 2>&1
        rc-service microsocks restart
        echo -e "${GREEN}OpenRC服务配置完成并已启动（开机自启）${PLAIN}"
    else
        echo -e "${YELLOW}无systemd/OpenRC，直接启动（建议装看门狗守护）${PLAIN}"
        pkill -x microsocks 2>/dev/null || true
        nohup /usr/local/bin/microsocks -i 0.0.0.0 -p "$PORT" -u "$USERNAME" -P "$PASSWORD" >/dev/null 2>&1 &
        echo -e "${GREEN}microsocks已直接启动${PLAIN}"
    fi
}

# 生成Telegram代理URL
generate_tg_url() {
    echo -e "${BLUE}正在生成Telegram代理URL...${PLAIN}"
    
    # SOCKS5格式
    TG_SOCKS_URL="tg://socks?server=$IP&port=$PORT"
    if [[ -n "$USERNAME" && -n "$PASSWORD" ]]; then
        TG_SOCKS_URL="$TG_SOCKS_URL&user=$USERNAME&pass=$PASSWORD"
    fi
    
    # Telegram网页格式 (使用/socks路径)
    TG_WEB_URL="https://t.me/socks?server=$IP&port=$PORT"
    if [[ -n "$USERNAME" && -n "$PASSWORD" ]]; then
        TG_WEB_URL="$TG_WEB_URL&user=$USERNAME&pass=$PASSWORD"
    fi
    
    echo -e "${GREEN}Telegram SOCKS5代理URL (点击可直接使用): ${TG_SOCKS_URL}${PLAIN}"
    echo -e "${GREEN}Telegram 网页链接格式 (点击可直接使用): ${TG_WEB_URL}${PLAIN}"
}

# 可选系统优化（合并自5.sh，温和版：只释放缓存/调swappiness，不停任何服务）
optimize_system() {
    echo -e "${BLUE}正在优化系统资源...${PLAIN}"
    sync
    echo 3 > /proc/sys/vm/drop_caches 2>/dev/null 2>/dev/null || true
    echo 10 > /proc/sys/vm/swappiness 2>/dev/null 2>/dev/null || true
    echo -e "${GREEN}系统资源优化完成${PLAIN}"
}

# 快捷命令 s：链接到脚本自身，进程替换运行时从仓库下载校验
setup_shortcut() {
    if [[ -f "$SCRIPT_PATH" && "$SCRIPT_PATH" != "/usr/local/bin/s" && "$SCRIPT_PATH" != /tmp/* && "$SCRIPT_PATH" != /dev/fd/* ]] && grep -q 'microsocks' "$SCRIPT_PATH" 2>/dev/null; then
        chmod +x "$SCRIPT_PATH" 2>/dev/null || true
        ln -sf "$SCRIPT_PATH" /usr/local/bin/s
    else
        if curl -fsSL "$SCRIPT_URL" -o /usr/local/bin/s 2>/dev/null && head -n 1 /usr/local/bin/s | grep -q '^#!/bin/bash'; then
            chmod +x /usr/local/bin/s
        else
            rm -f /usr/local/bin/s
            return
        fi
    fi
    echo -e "${GREEN}快捷命令已创建: 输入 s 查看配置${PLAIN}"
}

# 查看配置（快捷命令 s 走这里）
show_info() {
    local unit=/etc/systemd/system/microsocks.service
    if [[ ! -f "$unit" ]]; then
        echo -e "${YELLOW}未安装 microsocks SOCKS5${PLAIN}"; return
    fi
    local line port user pass
    line=$(grep -m1 '^ExecStart=' "$unit")
    port=$(echo "$line" | grep -oE -- '-p [0-9]+' | awk '{print $2}')
    user=$(echo "$line" | grep -oE -- '-u [^ ]+' | awk '{print $2}')
    pass=$(echo "$line" | grep -oE -- '-P [^ ]+' | awk '{print $2}')
    get_ip
    echo -e "${GREEN}========================================${PLAIN}"
    echo -e "SOCKS5(microsocks) 配置"
    echo -n "服务状态: "
    if [[ -d /run/systemd/system ]]; then systemctl is-active microsocks 2>/dev/null || true
    elif pgrep -x microsocks >/dev/null 2>&1; then echo "active (OpenRC/直接运行)"
    else echo "inactive"; fi
    echo -e "IP: ${IP}  端口: ${port}"
    if [[ -n "$user" ]]; then
        echo -e "用户名: ${user}  密码: ${pass}"
        echo -e "${BLUE}TG一点连接: https://t.me/socks?server=${IP}&port=${port}&user=${user}&pass=${pass}${PLAIN}"
    else
        echo -e "认证: 无"
        echo -e "${BLUE}TG一点连接: https://t.me/socks?server=${IP}&port=${port}${PLAIN}"
    fi
    echo -e "${GREEN}========================================${PLAIN}"
}

# 主函数
main() {
    if [[ "$1" == "uninstall" ]]; then
        systemctl stop microsocks >/dev/null 2>&1
        systemctl disable microsocks >/dev/null 2>&1
        rc-service microsocks stop >/dev/null 2>&1
        rc-update del microsocks default >/dev/null 2>&1
        pkill -x microsocks 2>/dev/null || true
        rm -f /etc/systemd/system/microsocks.service /etc/init.d/microsocks /usr/local/bin/microsocks /usr/local/bin/s
        systemctl daemon-reload >/dev/null 2>&1 || true
        echo -e "${GREEN}microsocks SOCKS5 已卸载（看门狗保留，工具箱菜单9可卸载）${PLAIN}"
        return
    fi
    if [[ "$1" == "info" || "$1" == "s" || "$(basename "$0")" == "s" ]]; then
        show_info
        return
    fi
    clear
    echo -e "${GREEN}========================================${PLAIN}"
    echo -e "${GREEN}      SOCKS5 一键安装脚本              ${PLAIN}"
    echo -e "${GREEN}========================================${PLAIN}"
    echo -e "${BLUE}当前架构: ${CUR_ARCH}  IPv4: ${PUB_IPV4:-无}  IPv6: ${PUB_IPV6:-无}${PLAIN}"
    echo -e "${GREEN}快捷命令: s（输入 s 查看配置/链接，s uninstall 卸载）  djkyc（工具箱）${PLAIN}"
    
    # 可选优化，默认不做
    read -p "是否做系统资源优化(释放缓存/调swappiness)? [y/N]: " DO_OPT
    if [[ "$DO_OPT" == "y" || "$DO_OPT" == "Y" ]]; then
        optimize_system
    fi

    # 检测虚拟化环境
    check_virt
    
    # 获取公网IP
    get_ip
    
    # 检测系统架构
    check_arch
    
    # 安装依赖
    install_deps
    
    # 设置端口、用户名和密码
    read -p "请输入SOCKS5端口 [默认: 1080]: " PORT
    PORT=${PORT:-1080}
    
    read -p "请输入SOCKS5用户名 [留空为无认证]: " USERNAME
    
    if [[ -n "$USERNAME" ]]; then
        read -p "请输入SOCKS5密码: " PASSWORD
        if [[ -z "$PASSWORD" ]]; then
            echo -e "${RED}用户名已设置，密码不能为空${PLAIN}"
            exit 1
        fi
    fi
    
    # 下载并安装microsocks
    install_microsocks
    
    # 配置systemd服务
    setup_service
    
    # 快捷命令 s
    setup_shortcut

    # 生成Telegram代理URL
    generate_tg_url
    
    echo -e "${GREEN}========================================${PLAIN}"
    echo -e "${GREEN}SOCKS5代理安装成功!${PLAIN}"
    echo -e "${GREEN}IP: ${IP}${PLAIN}"
    echo -e "${GREEN}端口: ${PORT}${PLAIN}"
    if [[ -n "$USERNAME" ]]; then
        echo -e "${GREEN}用户名: ${USERNAME}${PLAIN}"
        echo -e "${GREEN}密码: ${PASSWORD}${PLAIN}"
    else
        echo -e "${GREEN}认证: 无${PLAIN}"
    fi
    echo -e "${GREEN}========================================${PLAIN}"
    echo -e "${YELLOW}卸载/停止命令 (复制后可一键卸载): ${PLAIN}"
    UNINSTALL_CMD="systemctl stop microsocks && systemctl disable microsocks && rm -f /etc/systemd/system/microsocks.service /usr/local/bin/microsocks && systemctl daemon-reload"
    echo -e "${BLUE}${UNINSTALL_CMD}${PLAIN}"
    ensure_watchdog
    echo -e "${GREEN}快捷命令: s（输入 s 查看配置/链接，s uninstall 卸载）  djkyc（工具箱）${PLAIN}"
    echo -e "${GREEN}========================================${PLAIN}"
}

main "$@"
