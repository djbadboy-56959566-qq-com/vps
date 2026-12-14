#!/bin/bash
# Djkyc 看门狗：服务器重启后按已安装的脚本自动拉起服务，平时每5分钟巡检一次
# 由 tool.sh 菜单或各安装脚本自动安装到 /usr/local/bin/djkyc-watchdog，systemd timer 或 cron 定时调用
# 检测对象：microsocks(s.sh) / 3proxy(s5.sh) / sing-box(sb.sh) / mtg(mt.sh) / hysteria(hy2.sh) / xray(xray-argo)
# 说明：Argo临时隧道重启后域名会变、旧链接失效，不自动拉起，需重跑xray脚本选项2

# 退格键兼容（FinalShell等终端发送^H）
stty erase '^H' 2>/dev/null || true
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


# ---------- 自安装/卸载（tool.sh 和各安装脚本调用） ----------
self_install() {
    if [[ $EUID -ne 0 ]]; then echo "安装看门狗需要root权限"; return 1; fi
    if [[ "$0" != "/usr/local/bin/djkyc-watchdog" ]]; then
        cp "$0" /usr/local/bin/djkyc-watchdog 2>/dev/null || {
            curl -fsSL "https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps/main/vps-root/watchdog.sh" \
                -o /usr/local/bin/djkyc-watchdog || return 1; }
    fi
    chmod +x /usr/local/bin/djkyc-watchdog
    if has_systemd; then
        for svc in microsocks 3proxy sing-box mtg hysteria-server xray; do
            [[ -f "/etc/systemd/system/${svc}.service" ]] && systemctl enable "$svc" >/dev/null 2>&1
        done
        cat > /etc/systemd/system/djkyc-watchdog.service <<'UNIT'
[Unit]
Description=Djkyc watchdog - restart installed proxy services
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/djkyc-watchdog
UNIT
        cat > /etc/systemd/system/djkyc-watchdog.timer <<'UNIT'
[Unit]
Description=Djkyc watchdog timer

[Timer]
OnBootSec=30s
OnUnitActiveSec=5min
Unit=djkyc-watchdog.service

[Install]
WantedBy=timers.target
UNIT
        systemctl daemon-reload
        systemctl enable --now djkyc-watchdog.timer >/dev/null 2>&1
        echo "看门狗已自动安装（systemd）：开机30秒后巡检，之后每5分钟一次，掉线自动拉起"
    else
        ( crontab -l 2>/dev/null | grep -v djkyc-watchdog
          echo "@reboot sleep 30 && /usr/local/bin/djkyc-watchdog"
          echo "*/5 * * * * /usr/local/bin/djkyc-watchdog" ) | crontab -
        echo "看门狗已自动安装（cron）：重启后30秒巡检，之后每5分钟一次，掉线自动拉起"
    fi
    /usr/local/bin/djkyc-watchdog
}
self_uninstall() {
    if has_systemd; then
        systemctl disable --now djkyc-watchdog.timer >/dev/null 2>&1
        rm -f /etc/systemd/system/djkyc-watchdog.service /etc/systemd/system/djkyc-watchdog.timer
        systemctl daemon-reload
    fi
    crontab -l 2>/dev/null | grep -v djkyc-watchdog | crontab - 2>/dev/null
    rm -f /usr/local/bin/djkyc-watchdog
    echo "看门狗已卸载（代理服务本身不受影响）"
}
case "$1" in
    install) self_install; exit $? ;;
    uninstall) self_uninstall; exit 0 ;;
esac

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
