#!/bin/bash
# 文件名：highcpu_threads.sh
# 实时显示线程 CPU 使用率，超过阈值高亮

# 退格键兼容（FinalShell等终端发送^H）
stty erase '^H' 2>/dev/null || true
THRESHOLD=10  # CPU 使用率阈值百分比
INTERVAL=1    # 刷新间隔，秒

# 快捷命令 ha：运行一次自动创建，之后直接输入 ha 打开
SCRIPT_PATH="$(realpath "$0" 2>/dev/null || echo "$0")"
ensure_shortcut() {
    [[ $EUID -ne 0 ]] && return
    [[ "$SCRIPT_PATH" == "/usr/local/bin/ha" ]] && return
    if [[ -f "$SCRIPT_PATH" && "$SCRIPT_PATH" != "/usr/local/bin/ha" && "$SCRIPT_PATH" != /tmp/* && "$SCRIPT_PATH" != /dev/fd/* ]] && grep -q 'High CPU' "$SCRIPT_PATH" 2>/dev/null; then
        chmod +x "$SCRIPT_PATH" 2>/dev/null || true
        ln -sf "$SCRIPT_PATH" "/usr/local/bin/ha" 2>/dev/null
    else
        if curl -fsSL "https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root/ha.sh" -o "/usr/local/bin/ha" 2>/dev/null \
            && head -n 1 "/usr/local/bin/ha" | grep -q '^#!/bin/bash'; then
            chmod +x "/usr/local/bin/ha"
        else
            rm -f "/usr/local/bin/ha"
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

while true; do
    clear
    echo "High CPU Threads Monitor (Threshold: $THRESHOLD%) - $(date)"
    echo "当前架构: ${CUR_ARCH}  IPv4: ${PUB_IPV4:-无}  IPv6: ${PUB_IPV6:-无}"
    echo "快捷命令: ha（输入 ha 打开监控）  djkyc（工具箱）"
    echo "PID     TID     CPU%    MEM%    COMMAND"
    echo "-----------------------------------------"
    ps -eLo pid,tid,%cpu,%mem,comm --sort=-%cpu | tail -n +2 | head -n 20 | \
    awk -v threshold=$THRESHOLD '{
        if($3+0 > threshold)
            printf "\033[1;31m%s %s %s %s %s\033[0m\n", $1,$2,$3,$4,$5;
        else
            printf "%s %s %s %s %s\n", $1,$2,$3,$4,$5;
    }'
    sleep $INTERVAL
done
