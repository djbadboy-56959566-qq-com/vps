#!/bin/bash

# Djkyc VPS 工具箱：一条命令集中所有脚本，按机型/内存推荐安装
# 用法: bash <(curl -sSL https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root/tool.sh)

# 退格键兼容（FinalShell等终端发送^H）
stty erase '^H' 2>/dev/null || true
GREEN="\033[0;32m"
YELLOW="\033[0;33m"
BLUE="\033[0;36m"
RED="\033[0;31m"
PLAIN="\033[0m"

REPO_RAW="https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root"

# 快捷命令 djkyc：运行一次自动创建，之后直接输入 djkyc 打开
SCRIPT_PATH="$(realpath "$0" 2>/dev/null || echo "$0")"
ensure_shortcut() {
    [[ $EUID -ne 0 ]] && return
    [[ "$SCRIPT_PATH" == "/usr/local/bin/djkyc" ]] && return
    if [[ -f "$SCRIPT_PATH" && "$SCRIPT_PATH" != "/usr/local/bin/djkyc" && "$SCRIPT_PATH" != /tmp/* && "$SCRIPT_PATH" != /dev/fd/* ]] && grep -q '工具箱' "$SCRIPT_PATH" 2>/dev/null; then
        chmod +x "$SCRIPT_PATH" 2>/dev/null || true
        ln -sf "$SCRIPT_PATH" "/usr/local/bin/djkyc" 2>/dev/null
    else
        if curl -fsSL "https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root/tool.sh" -o "/usr/local/bin/djkyc" 2>/dev/null \
            && head -n 1 "/usr/local/bin/djkyc" | grep -q '^#!/bin/bash'; then
            chmod +x "/usr/local/bin/djkyc"
        else
            rm -f "/usr/local/bin/djkyc"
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

# ---------- 机型检测 ----------
detect_machine() {
    ARCH=$(uname -m)
    if [[ -f /etc/os-release ]]; then
        OS_NAME=$(. /etc/os-release && echo "$PRETTY_NAME")
    else
        OS_NAME=$(uname -s)
    fi
    MEM_MB=$(awk '/MemTotal/ {printf "%d", $2/1024}' /proc/meminfo 2>/dev/null)
    [[ -z "$MEM_MB" ]] && MEM_MB=0
    DISK_GB=$(df -BG / 2>/dev/null | awk 'NR==2 {gsub("G","",$4); print $4}')
    [[ -z "$DISK_GB" ]] && DISK_GB="?"
    VIRT=$(systemd-detect-virt 2>/dev/null)
    if [[ -z "$VIRT" || "$VIRT" == "none" ]]; then
        # Alpine/LXC 无 systemd-detect-virt，按容器特征识别
        if grep -qa 'container=lxc' /proc/1/environ 2>/dev/null || grep -qa 'lxc' /proc/1/cgroup 2>/dev/null || [[ -f /proc/vz/version ]]; then
            VIRT="lxc"
        elif grep -qa 'container=docker' /proc/1/environ 2>/dev/null || [[ -f /.dockerenv ]]; then
            VIRT="docker"
        elif grep -qa 'container=' /proc/1/environ 2>/dev/null; then
            VIRT=$(tr '\0' '\n' < /proc/1/environ 2>/dev/null | grep -m1 '^container=' | cut -d= -f2)
        elif grep -qi 'hypervisor' /proc/cpuinfo 2>/dev/null; then
            VIRT="kvm"
        elif [[ -n "$VIRT" ]]; then
            VIRT="独立机/物理机"
        else
            VIRT="未知"
        fi
    fi

    # 按内存推荐：microsocks 1MB级 / 3proxy 几MB / hy2、xray 几十MB
    if [[ "$MEM_MB" -lt 256 ]]; then
        RECOMMEND=1
        RECOMMEND_TEXT="内存 ${MEM_MB}MB 偏小，推荐 1) s.sh（microsocks，占用最小，TG一点连接）"
    elif [[ "$MEM_MB" -lt 512 ]]; then
        RECOMMEND=2
        RECOMMEND_TEXT="内存 ${MEM_MB}MB，推荐 2) s5.sh（3proxy菜单管理）或 1) s.sh（最省）"
    else
        RECOMMEND=4
        RECOMMEND_TEXT="内存 ${MEM_MB}MB 充足，可选 4) hy2.sh / 5) xray（协议伪装），只挂TG仍推荐 1) s.sh"
    fi
}

show_header() {
    clear
    echo -e "${GREEN}========================================${PLAIN}"
    echo -e "${GREEN}        Djkyc VPS 工具箱                ${PLAIN}"
    echo -e "${GREEN}========================================${PLAIN}"
    echo -e " 系统: ${OS_NAME}"
    echo -e " 当前架构: ${CUR_ARCH}  IPv4: ${PUB_IPV4:-无}  IPv6: ${PUB_IPV6:-无}"
    echo -e " 快捷命令: djkyc（输入 djkyc 打开工具箱）"
    echo -e " 虚拟化: ${VIRT}"
    echo -e " 内存: ${MEM_MB}MB    磁盘可用: ${DISK_GB}GB"
    if [[ $EUID -ne 0 ]]; then
        echo -e " ${YELLOW}当前非root：s.sh/s5.sh/sb.sh/hy2.sh 需要root，xray和监控可直接跑${PLAIN}"
    fi
    echo -e "${BLUE}----------------------------------------${PLAIN}"
    echo -e " ${YELLOW}★ ${RECOMMEND_TEXT}${PLAIN}"
    echo -e "${BLUE}----------------------------------------${PLAIN}"
}

show_menu() {
    # 已装的用绿色 ●已装 标记，未装灰色 ○
    local m1 m2 m3 m4 m5 m6 m8
    [[ -x /usr/local/bin/microsocks ]] && m1="${GREEN}●已装${PLAIN}" || m1="○     "
    [[ -x /usr/local/bin/3proxy ]]     && m2="${GREEN}●已装${PLAIN}" || m2="○     "
    [[ -x /usr/local/bin/sing-box ]]   && m3="${GREEN}●已装${PLAIN}" || m3="○     "
    [[ -x /usr/local/bin/hysteria ]]   && m4="${GREEN}●已装${PLAIN}" || m4="○     "
    [[ -x /usr/local/bin/xray ]]       && m5="${GREEN}●已装${PLAIN}" || m5="○     "
    [[ -x /usr/local/bin/mtg ]]        && m6="${GREEN}●已装${PLAIN}" || m6="○     "
    [[ -x /usr/local/bin/djkyc-watchdog ]] && m8="${GREEN}●已装${PLAIN}" || m8="○     "
    printf " 1. %-8s %-12s 快捷:%-6s %b 适合:内存≤128MB\n"    "s.sh" "microsocks" "s" "$m1"
    printf " 2. %-8s %-12s 快捷:%-6s %b 适合:内存128-256MB\n" "s5.sh" "3proxy" "s5" "$m2"
    printf " 3. %-8s %-12s 快捷:%-6s %b 适合:内存256-512MB\n" "sb.sh" "sing-box" "sb" "$m3"
    printf " 4. %-8s %-12s 快捷:%-6s %b 适合:内存256-512MB\n" "hy2.sh" "hysteria2" "hy2" "$m4"
    printf " 5. %-8s %-12s 快捷:%-6s %b 适合:内存≥512MB\n"   "xray" "xray+argo" "xargo" "$m5"
    printf " 6. %-8s %-12s 快捷:%-6s %b 适合:内存128-256MB\n" "mt.sh" "mtg-mtproto" "mt" "$m6"
    printf " 7. %-8s %-12s 快捷:%-6s %b 适合:任意内存\n"      "ha.sh" "cpu-monitor" "ha" "○     "
    printf " 8. %-8s %-12s 快捷:%-6s %b 适合:任意内存\n"      "watchdog" "auto-restart" "-" "$m8"
    echo -e " 9. 卸载看门狗"
    printf "10. %-8s %-12s 快捷:%-6s %b 适合:任意内存\n"      "update" "sys-update" "-" "○     "
    echo -e " 0. 退出"
    echo -e "${BLUE}----------------------------------------${PLAIN}"
}

# ---------- 下载并运行子脚本 ----------
# 先下载到临时文件再执行，保证子脚本的交互输入正常（不能 curl | bash）
run_script() {
    local file="$1" name="$2"
    local tmp
    tmp=$(mktemp /tmp/djkyc-tool.XXXXXX)
    echo -e "${BLUE}正在下载 ${name} ...${PLAIN}"
    if ! curl -fsSL "${REPO_RAW}/${file}" -o "$tmp" || ! head -n 1 "$tmp" | grep -q '^#!/bin/bash'; then
        echo -e "${RED}${name} 下载失败，请检查网络后重试${PLAIN}"
        rm -f "$tmp"
        return 1
    fi
    bash "$tmp"
    local rc=$?
    rm -f "$tmp"
    return $rc
}

# ---------- 看门狗 ----------
install_watchdog() {
    if [[ $EUID -ne 0 ]]; then
        echo -e "${RED}安装看门狗需要root权限${PLAIN}"; return 1
    fi
    local tmp
    tmp=$(mktemp /tmp/djkyc-watchdog.XXXXXX) || return 1
    if curl -fsSL "${REPO_RAW}/watchdog.sh" -o "$tmp" \
        && head -n 1 "$tmp" | grep -q '^#!/bin/bash'; then
        bash "$tmp" install
        echo -e "守护对象（装了哪个守哪个）：microsocks / 3proxy / sing-box / mtg / hysteria / xray"
        echo -e "日志: /var/log/djkyc-watchdog.log"
    else
        echo -e "${RED}看门狗下载失败${PLAIN}"
    fi
    rm -f "$tmp"
}

uninstall_watchdog() {
    if [[ $EUID -ne 0 ]]; then
        echo -e "${RED}卸载看门狗需要root权限${PLAIN}"; return 1
    fi
    local tmp
    tmp=$(mktemp /tmp/djkyc-watchdog.XXXXXX) || return 1
    if curl -fsSL "${REPO_RAW}/watchdog.sh" -o "$tmp" \
        && head -n 1 "$tmp" | grep -q '^#!/bin/bash'; then
        bash "$tmp" uninstall
    else
        rm -f /usr/local/bin/djkyc-watchdog
        echo -e "${GREEN}看门狗已卸载（代理服务本身不受影响）${PLAIN}"
    fi
    rm -f "$tmp"
}

# ---------- 系统更新（自适应包管理器） ----------
update_system() {
    echo -e "${BLUE}系统: ${OS_NAME}  架构: ${CUR_ARCH}${PLAIN}"
    if [[ $EUID -ne 0 ]]; then
        echo -e "${RED}错误: 系统更新需要root权限${PLAIN}"
        return 1
    fi
    if command -v apt-get >/dev/null 2>&1; then
        echo -e "${BLUE}检测到 apt (Debian/Ubuntu)，开始一键更新...${PLAIN}"
        export DEBIAN_FRONTEND=noninteractive
        apt-get update && apt-get upgrade -y && apt-get autoremove -y
    elif command -v apk >/dev/null 2>&1; then
        echo -e "${BLUE}检测到 apk (Alpine)，开始一键更新...${PLAIN}"
        apk update && apk upgrade
    elif command -v dnf >/dev/null 2>&1; then
        echo -e "${BLUE}检测到 dnf (Fedora/RHEL系)，开始一键更新...${PLAIN}"
        dnf upgrade -y
    elif command -v yum >/dev/null 2>&1; then
        echo -e "${BLUE}检测到 yum (CentOS系)，开始一键更新...${PLAIN}"
        yum update -y
    elif command -v pacman >/dev/null 2>&1; then
        echo -e "${BLUE}检测到 pacman (Arch)，开始一键更新...${PLAIN}"
        pacman -Syu --noconfirm
    elif command -v zypper >/dev/null 2>&1; then
        echo -e "${BLUE}检测到 zypper (openSUSE)，开始一键更新...${PLAIN}"
        zypper --non-interactive update
    else
        echo -e "${RED}未识别的包管理器，无法自动更新${PLAIN}"
        return 1
    fi
    local rc=$?
    if [[ $rc -eq 0 ]]; then
        echo -e "${GREEN}系统更新完成${PLAIN}"
        if [[ -f /var/run/reboot-required ]]; then
            echo -e "${YELLOW}提示: 有更新需要重启生效，可执行 reboot${PLAIN}"
        fi
    else
        echo -e "${RED}系统更新失败 (exit=$rc)，请看上方报错${PLAIN}"
    fi
    return $rc
}

main() {
    detect_machine
    while true; do
        show_header
        show_menu
        read -r -p "请选择 [0-10]（直接回车=推荐项 ${RECOMMEND}）: " choice
        [[ -z "$choice" ]] && choice=$RECOMMEND
        case "$choice" in
            1) run_script "s.sh" "s.sh SOCKS5(microsocks)" ;;
            2) run_script "s5.sh" "s5.sh SOCKS5(3proxy)" ;;
            3) run_script "sb.sh" "sb.sh SOCKS5(sing-box)" ;;
            4) run_script "hy2.sh" "hy2.sh Hysteria2" ;;
            5) run_script "xray-argo-onekey.sh" "xray-argo-onekey.sh" ;;
            6) run_script "mt.sh" "mt.sh MTProto(mtg)" ;;
            7) run_script "ha.sh" "ha.sh CPU线程监控" ;;
            8) install_watchdog ;;
            9) uninstall_watchdog ;;
            10) update_system ;;
            0) echo "已退出"; exit 0 ;;
            *) echo -e "${RED}无效选择，请输入 0-10${PLAIN}" ;;
        esac
        echo
        read -r -p "按回车返回工具箱菜单..." _
    done
}

main
