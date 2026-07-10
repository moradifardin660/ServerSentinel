#!/usr/bin/env bash
# ServerSentinel Bash Companion Script v2.0

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PID_FILE="/tmp/sentinel_daemon.pid"
LOG_DIR="${SCRIPT_DIR}/logs"
PYTHON="${PYTHON:-python3}"
DISK_THRESHOLD="${DISK_THRESHOLD:-85}"
CPU_THRESHOLD="${CPU_THRESHOLD:-90}"
MEM_THRESHOLD="${MEM_THRESHOLD:-90}"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

ok()   { echo -e "${GREEN}[✓]${NC} $*"; }
warn() { echo -e "${YELLOW}[!]${NC} $*"; }
err()  { echo -e "${RED}[✗]${NC} $*" >&2; }
info() { echo -e "${CYAN}[i]${NC} $*"; }
hdr()  { echo -e "\n${BOLD}${CYAN}── $* ──${NC}"; }

color_metric() {
    local value="$1" threshold="$2" label="$3" text="$4"
    local int_val=$(echo "$value" | cut -d. -f1); int_val=${int_val:-0}
    if [[ "$int_val" -ge "$threshold" ]]; then
        printf "  ${RED}%-15s %s${NC}\n" "$label" "$text"
    elif [[ "$int_val" -ge $(( threshold * 75 / 100 )) ]]; then
        printf "  ${YELLOW}%-15s %s${NC}\n" "$label" "$text"
    else
        printf "  ${GREEN}%-15s %s${NC}\n" "$label" "$text"
    fi
}

kb_to_human() {
    local kb="$1"
    if [[ "$kb" -ge 1048576 ]]; then awk -v k="$kb" 'BEGIN{printf "%.1fGB", k/1048576}'
    elif [[ "$kb" -ge 1024 ]]; then awk -v k="$kb" 'BEGIN{printf "%.1fMB", k/1024}'
    else echo "${kb}KB"; fi
}

quick_status() {
    echo -e "${BOLD}\n  ╔══════════════════════════════════════╗"
    echo    "  ║    ServerSentinel Quick Status       ║"
    echo -e "  ╚══════════════════════════════════════╝${NC}"

    local hostname=$(hostname 2>/dev/null || echo "unknown")
    local os_name=$(uname -sr 2>/dev/null || echo "unknown")
    local uptime_str="N/A"
    if [[ -f /proc/uptime ]]; then
        local up_sec=$(awk '{print int($1)}' /proc/uptime)
        uptime_str="$(( up_sec/86400 ))d $(( (up_sec%86400)/3600 ))h $(( (up_sec%3600)/60 ))m"
    fi

    hdr "System"
    printf "  %-15s %s\n" "Hostname:" "$hostname"
    printf "  %-15s %s\n" "OS:" "$os_name"
    printf "  %-15s %s\n" "Uptime:" "$uptime_str"
    printf "  %-15s %s\n" "Date:" "$(date '+%Y-%m-%d %H:%M:%S')"
    [[ -f /proc/loadavg ]] && printf "  %-15s %s\n" "Load avg:" "$(awk '{print $1,$2,$3}' /proc/loadavg)"

    hdr "CPU"
    local c1=$(grep '^cpu ' /proc/stat); sleep 0.5; local c2=$(grep '^cpu ' /proc/stat)
    local idle1=$(echo "$c1"|awk '{print $5}') total1=$(echo "$c1"|awk '{for(i=2;i<=NF;i++)s+=$i;print s}')
    local idle2=$(echo "$c2"|awk '{print $5}') total2=$(echo "$c2"|awk '{for(i=2;i<=NF;i++)s+=$i;print s}')
    local cpu_pct=$(awk -v i1="$idle1" -v t1="$total1" -v i2="$idle2" -v t2="$total2" \
        'BEGIN{di=i2-i1;dt=t2-t1;if(dt>0)printf "%.1f",(1-(di/dt))*100;else print 0}')
    color_metric "$cpu_pct" "$CPU_THRESHOLD" "Usage:" "${cpu_pct}% ($(nproc) cores)"

    hdr "Memory"
    if [[ -f /proc/meminfo ]]; then
        local mt=$(awk '/^MemTotal:/{print $2}' /proc/meminfo)
        local ma=$(awk '/^MemAvailable:/{print $2}' /proc/meminfo)
        local mu=$(( mt - ma ))
        local mp=$(awk -v u="$mu" -v t="$mt" 'BEGIN{printf "%.1f",(u/t)*100}')
        color_metric "$mp" "$MEM_THRESHOLD" "RAM:" "${mp}% ($(kb_to_human $mu) / $(kb_to_human $mt))"
        local st=$(awk '/^SwapTotal:/{print $2}' /proc/meminfo)
        local sf=$(awk '/^SwapFree:/{print $2}' /proc/meminfo)
        if [[ "$st" -gt 0 ]]; then
            local su=$(( st - sf ))
            local sp=$(awk -v u="$su" -v t="$st" 'BEGIN{printf "%.1f",(u/t)*100}')
            color_metric "$sp" "80" "Swap:" "${sp}% ($(kb_to_human $su) / $(kb_to_human $st))"
        fi
    fi

    hdr "Disk"
    df -h 2>/dev/null | grep -v tmpfs | grep -v udev | tail -n +2 | while read -r line; do
        local pct=$(echo "$line"|awk '{print $5}'|tr -d '%')
        local mp=$(echo "$line"|awk '{print $6}')
        color_metric "$pct" "$DISK_THRESHOLD" "$mp:" "$(echo "$line"|awk '{print $2" total, "$3" used, "$4" free ("$5")"}')"
    done

    hdr "Processes"
    printf "  %-15s %s\n" "Total:" "$(ps aux 2>/dev/null | wc -l)"
    printf "  %-15s %s\n" "Running:" "$(ps aux 2>/dev/null | awk '$8=="R"' | wc -l)"
    echo ""
}

top_cpu() {
    hdr "Top 10 by CPU"
    ps aux --sort=-%cpu 2>/dev/null | tail -n +2 | head -10 | \
    awk '{printf "  %-8s %-6s %-6s %-10s %s\n",$2,$3,$4,$1,$11}'
}

top_mem() {
    hdr "Top 10 by Memory"
    ps aux --sort=-%mem 2>/dev/null | tail -n +2 | head -10 | \
    awk '{printf "  %-8s %-6s %-6s %-10s %s\n",$2,$3,$4,$1,$11}'
}

check_services() {
    hdr "Service Status"
    for svc in nginx apache2 mysql postgresql redis-server ssh docker; do
        if command -v systemctl &>/dev/null; then
            if systemctl is-active --quiet "$svc" 2>/dev/null; then
                printf "  ${GREEN}[●] %-20s RUNNING${NC}\n" "$svc"
            elif systemctl list-unit-files 2>/dev/null | grep -q "^${svc}.service"; then
                printf "  ${RED}[○] %-20s STOPPED${NC}\n" "$svc"
            fi
        fi
    done
}

check_disk() {
    hdr "Disk Check (threshold: ${DISK_THRESHOLD}%)"
    while IFS= read -r line; do
        local pct=$(echo "$line"|awk '{print $5}'|tr -d '%')
        local mp=$(echo "$line"|awk '{print $6}')
        [[ "$pct" -ge "$DISK_THRESHOLD" ]] && \
            printf "  ${RED}[ALERT] %s at %s%%${NC}\n" "$mp" "$pct" || \
            printf "  ${GREEN}[OK]    %s at %s%%${NC}\n" "$mp" "$pct"
    done < <(df -h 2>/dev/null | grep -v tmpfs | grep -v udev | tail -n +2)
}

start_daemon() {
    [[ -f "$PID_FILE" ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null && { warn "Already running"; return 1; }
    mkdir -p "$LOG_DIR"
    nohup "$PYTHON" "${SCRIPT_DIR}/monitor.py" --daemon "$@" >> "${LOG_DIR}/daemon.log" 2>&1 &
    echo $! > "$PID_FILE"
    ok "Started (PID: $!)"
}

stop_daemon() {
    [[ ! -f "$PID_FILE" ]] && { warn "Not running"; return 1; }
    local pid=$(cat "$PID_FILE")
    kill -0 "$pid" 2>/dev/null && kill -TERM "$pid" && ok "Stopped (PID: $pid)" || warn "Not found"
    rm -f "$PID_FILE"
}

daemon_status() {
    [[ -f "$PID_FILE" ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null && \
        ok "RUNNING (PID: $(cat "$PID_FILE"))" || warn "NOT running"
}

install_deps() {
    command -v pip3 &>/dev/null && pip3 install psutil && ok "psutil installed" || err "pip3 not found"
}

setup_cron() {
    local interval="${1:-5}"
    (crontab -l 2>/dev/null | grep -v "monitor.py"
     echo "*/${interval} * * * * ${PYTHON} ${SCRIPT_DIR}/monitor.py --report >> ${LOG_DIR}/cron.log 2>&1") | crontab -
    ok "Cron set: every ${interval} minutes"
}

remove_cron() { crontab -l 2>/dev/null | grep -v "monitor.py" | crontab - && ok "Cron removed"; }

install_service() {
    [[ $EUID -ne 0 ]] && { err "Run as root"; exit 1; }
    cat > /etc/systemd/system/sentinel.service <<EOF
[Unit]
Description=ServerSentinel Monitor
After=network.target
[Service]
Type=simple
WorkingDirectory=${SCRIPT_DIR}
ExecStart=${PYTHON} ${SCRIPT_DIR}/monitor.py --daemon --interval 5
Restart=always
RestartSec=10
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload && systemctl enable sentinel && systemctl start sentinel
    ok "Service installed and started"
}

remove_service() {
    [[ $EUID -ne 0 ]] && { err "Run as root"; exit 1; }
    systemctl stop sentinel 2>/dev/null || true
    systemctl disable sentinel 2>/dev/null || true
    rm -f /etc/systemd/system/sentinel.service
    systemctl daemon-reload && ok "Service removed"
}

tail_logs() {
    local f="${LOG_DIR}/sentinel_$(date +%Y%m%d).log"
    [[ -f "$f" ]] && tail -f "$f" || { warn "No log found"; ls -lh "${LOG_DIR}"/ 2>/dev/null || true; }
}

show_help() {
    echo -e "${BOLD}ServerSentinel v2.0${NC}\nUsage: ./sentinel.sh [command]\n"
    echo "  install         Install psutil"
    echo "  start           Launch TUI dashboard"
    echo "  daemon          Background daemon"
    echo "  stop            Stop daemon"
    echo "  status          Daemon status"
    echo "  report          Quick bash report"
    echo "  top-cpu         Top CPU processes"
    echo "  top-mem         Top Memory processes"
    echo "  check-disk      Disk usage check"
    echo "  check-services  Service status"
    echo "  setup-cron [N]  Cron every N minutes"
    echo "  remove-cron     Remove cron"
    echo "  install-service Systemd service (root)"
    echo "  remove-service  Remove service (root)"
    echo "  logs            Tail log file"
    echo "  help            This help"
}

CMD="${1:-help}"; shift 2>/dev/null || true
case "$CMD" in
    install)         install_deps ;;
    start)           "$PYTHON" "${SCRIPT_DIR}/monitor.py" "$@" ;;
    daemon)          start_daemon "$@" ;;
    stop)            stop_daemon ;;
    status)          daemon_status ;;
    report)          quick_status ;;
    top-cpu)         top_cpu ;;
    top-mem)         top_mem ;;
    check-disk)      check_disk ;;
    check-services)  check_services ;;
    setup-cron)      setup_cron "$@" ;;
    remove-cron)     remove_cron ;;
    install-service) install_service ;;
    remove-service)  remove_service ;;
    logs)            tail_logs ;;
    help|--help|-h)  show_help ;;
    *)               err "Unknown: $CMD"; show_help; exit 1 ;;
esac
