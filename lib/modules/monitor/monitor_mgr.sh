#!/usr/bin/env bash
# lib/modules/monitor/monitor_mgr.sh — Resource usage overview, top TCP IPs, Telegram threshold alerts & Cron

[[ -n "${_ACMA_MONITOR_MGR_LOADED:-}" ]] && return 0
readonly _ACMA_MONITOR_MGR_LOADED=1

monitor_overview() {
    ui_section_title "Tổng quan Tài nguyên & Kết nối Máy chủ"
    printf '  Uptime : %s\n' "$(uptime -p 2>/dev/null || uptime)"
    printf '  Load   : %s\n' "$(awk '{print $1, $2, $3}' /proc/loadavg 2>/dev/null || echo '-')"
    if acma_has_cmd free; then
        printf '  RAM    : %s\n' "$(free -h | awk '/^Mem:/ {print $3 " / " $2 " (Available: " $7 ")"}')"
    fi
    printf '  Disk / : %s\n' "$(df -h / | awk 'NR==2 {print $3 " / " $2 " (" $5 ")"}')"

    if acma_has_cmd ss; then
        ui_section_title "Top 10 IP có nhiều kết nối TCP nhất"
        ss -ntu state established 2>/dev/null | awk 'NR>1 {
            split($5, a, ":");
            ip=a[1];
            if (ip != "" && ip != "127.0.0.1") cnt[ip]++
        } END {
            for (i in cnt) printf "%6d  %s\n", cnt[i], i
        }' | sort -rn | head -n 10
    fi
}

monitor_check_alerts() {
    local disk_pct
    disk_pct="$(df -P / | awk 'NR==2 {gsub(/%/, "", $5); print $5}')"
    if [[ "${disk_pct}" =~ ^[0-9]+$ ]] && (( disk_pct >= 85 )); then
        log_warn "Cảnh báo ổ đĩa / đã sử dụng ${disk_pct}%."
        notify_telegram "disk_alert" 3600 "[Resource Alert] Host: $(hostname 2>/dev/null || echo VPS) - Disk / usage: ${disk_pct}%"
    fi

    if acma_has_cmd ss; then
        local tcp_count
        tcp_count="$(ss -nt state established 2>/dev/null | tail -n +2 | wc -l)"
        if (( tcp_count >= 2000 )); then
            log_warn "Cảnh báo số lượng kết nối TCP cao: ${tcp_count}"
            notify_telegram "tcp_alert" 600 "[Traffic Alert] Host: $(hostname 2>/dev/null || echo VPS) - Active TCP connections: ${tcp_count}"
        fi
    fi

    log_ok "Đã kiểm tra ngưỡng tài nguyên (Disk: ${disk_pct}%)."
}

monitor_cron_list() {
    ui_section_title "Danh sách Cronjob (root)"
    crontab -l 2>/dev/null || printf '  (Chưa có cronjob nào)\n'
}
