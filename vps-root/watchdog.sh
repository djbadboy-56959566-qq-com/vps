#!/bin/bash
# Djkyc 看门狗：服务器重启后按已安装的脚本自动拉起服务，平时每5分钟巡检一次
# 由 tool.sh 菜单 7 安装到 /usr/local/bin/djkyc-watchdog，systemd timer 或 cron 定时调用
# 检测对象：microsocks(s.sh) / 3proxy(s5.sh) / sing-box(sb.sh) / mtg(mt.sh) / hysteria(hy2.sh) / xray(xray-argo)
# 说明：Argo临时隧道重启后域名会变、旧链接失效，不自动拉起，需重跑xray脚本选项2

LOG="/var/log/djkyc-watchdog.log"
log() { echo "[$(date '+%F %T')] $*" >> "$LOG" 2>/dev/null; }

has_systemd() { [[ -d /run/systemd/system ]] && command -v systemctl >/dev/null 2>&1; }

# 从 systemd unit 文件里取 ExecStart 直接运行（无 systemd 的 LXC/NAT 机用）
start_from_unit() {
    local unit="$1"
    local cmd
    cmd=$(grep -m1 '^ExecStart=' "$unit" 2>/dev/null | cut -d= -f2-)
    [[ -z "$cmd" ]] && return 1
    nohup bash -c "$cmd" >/dev/null 2>&1 &
    return 0
}

ensure() {
    # $1 显示名 $2 进程名 $3 systemd服务名 $4 unit文件 $5 直接启动命令(可空)
    local name="$1" proc="$2" svc="$3" unit="$4" direct="$5"
    if pgrep -x "$proc" >/dev/null 2>&1; then
        return 0
    fi
    log "$name 未运行，尝试拉起"
    if has_systemd && [[ -f "$unit" ]]; then
        systemctl start "$svc" >/dev/null 2>&1
        sleep 2
        if pgrep -x "$proc" >/dev/null 2>&1; then log "$name 已通过 systemd 拉起"; return 0; fi
    fi
    if [[ -n "$direct" ]]; then
        nohup bash -c "$direct" >/dev/null 2>&1 &
    elif [[ -f "$unit" ]]; then
        start_from_unit "$unit"
    fi
    sleep 2
    if pgrep -x "$proc" >/dev/null 2>&1; then
        log "$name 已直接拉起"
    else
        log "$name 拉起失败，请手动检查"
    fi
}

# 只管服务器上实际装了的，没装的跳过
[[ -x /usr/local/bin/microsocks ]] && \
    ensure "microsocks(s.sh)" microsocks microsocks /etc/systemd/system/microsocks.service ""
[[ -x /usr/local/bin/3proxy ]] && \
    ensure "3proxy(s5.sh)" 3proxy 3proxy /etc/systemd/system/3proxy.service \
        "cd /usr/local/etc/3proxy && /usr/local/bin/3proxy 3proxy.cfg"
[[ -x /usr/local/bin/sing-box ]] && \
    ensure "sing-box(sb.sh)" sing-box sing-box /etc/systemd/system/sing-box.service \
        "/usr/local/bin/sing-box run -c /etc/sing-box/config.json"
[[ -x /usr/local/bin/mtg ]] && \
    ensure "mtg(mt.sh)" mtg mtg /etc/systemd/system/mtg.service \
        "/usr/local/bin/mtg run /etc/mtg/config.toml"
[[ -x /usr/local/bin/hysteria ]] && \
    ensure "hysteria(hy2.sh)" hysteria hysteria-server /etc/systemd/system/hysteria-server.service \
        "/usr/local/bin/hysteria server -c /etc/hysteria/config.yaml"
[[ -x /usr/local/bin/xray ]] && \
    ensure "xray(xray-argo)" xray xray /etc/systemd/system/xray.service \
        "/usr/local/bin/xray run -config /usr/local/etc/xray/config.json"
exit 0
