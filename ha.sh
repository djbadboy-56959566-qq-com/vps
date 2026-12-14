#!/bin/bash
# 文件名：highcpu_threads.sh
# 实时显示线程 CPU 使用率，超过阈值高亮

THRESHOLD=10  # CPU 使用率阈值百分比
INTERVAL=1    # 刷新间隔，秒

# 快捷命令 ha：运行一次自动创建，之后直接输入 ha 打开
SCRIPT_PATH="$(realpath "$0" 2>/dev/null || echo "$0")"
ensure_shortcut() {
    [[ $EUID -ne 0 ]] && return
    [[ "$SCRIPT_PATH" == "/usr/local/bin/ha" ]] && return
    if [[ -f "$SCRIPT_PATH" ]] && grep -q 'High CPU' "$SCRIPT_PATH" 2>/dev/null; then
        chmod +x "$SCRIPT_PATH" 2>/dev/null || true
        ln -sf "$SCRIPT_PATH" "/usr/local/bin/ha" 2>/dev/null
    else
        if curl -fsSL "https://raw.githubusercontent.com/djbadboy-56959566-qq-com/vps1/main/ha.sh" -o "/usr/local/bin/ha" 2>/dev/null \
            && head -n 1 "/usr/local/bin/ha" | grep -q '^#!/bin/bash'; then
            chmod +x "/usr/local/bin/ha"
        else
            rm -f "/usr/local/bin/ha"
        fi
    fi
}
ensure_shortcut

while true; do
    clear
    echo "High CPU Threads Monitor (Threshold: $THRESHOLD%) - $(date)"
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
