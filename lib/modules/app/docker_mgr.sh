#!/usr/bin/env bash
# lib/modules/app/docker_mgr.sh — Docker container lifecycle management

[[ -n "${_ACMA_DOCKER_MGR_LOADED:-}" ]] && return 0
readonly _ACMA_DOCKER_MGR_LOADED=1

docker_list() {
    ui_section_title "Danh sách Docker Containers"
    acma_has_cmd docker || { log_warn "Docker chưa được cài đặt trên máy chủ."; return 0; }
    docker ps -a --format "table {{.ID}}\t{{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}"
}

docker_control() {
    local action="$1"
    local target="$2"
    acma_has_cmd docker || { log_err "Docker chưa được cài đặt."; return 1; }
    [[ "${target}" =~ ^[a-zA-Z0-9_.-]+$ ]] || { log_err "Tên/ID container không hợp lệ: '${target}'"; return 1; }

    case "${action}" in
        start|stop|restart)
            docker "${action}" "${target}"
            log_ok "Đã ${action} container '${target}'."
            ;;
        rm|remove)
            docker rm -f "${target}"
            log_warn "Đã xóa container '${target}'."
            ;;
        logs)
            docker logs --tail 100 "${target}"
            ;;
        *)
            log_err "Hành động Docker không hợp lệ: '${action}' (start|stop|restart|rm|logs)."
            return 1
            ;;
    esac
}
