#!/usr/bin/env bash
# lib/core/notify.sh — Rate-limited Telegram alerts

[[ -n "${_ACMA_NOTIFY_LOADED:-}" ]] && return 0
readonly _ACMA_NOTIFY_LOADED=1

# Send a Telegram message with optional cooldown key to avoid alert storms.
# Usage: notify_telegram <cooldown_key> <cooldown_seconds> <plain_text_message>
notify_telegram() {
    local key="$1"
    local cooldown="${2:-0}"
    local message="$3"

    local bot_token="${TELEGRAM_BOT_TOKEN:-}"
    local chat_id="${TELEGRAM_CHAT_ID:-}"
    [[ -n "${bot_token}" && -n "${chat_id}" ]] || return 0

    if (( cooldown > 0 )) && [[ -n "${key}" ]]; then
        local safe_key="${key//[^a-zA-Z0-9_.-]/_}"
        local stamp_file="${ACMA_STATE_DIR}/cooldown_${safe_key}.ts"
        mkdir -p "${ACMA_STATE_DIR}" 2>/dev/null || true
        if [[ -f "${stamp_file}" ]]; then
            local last_ts now_ts
            last_ts="$(tr -d '[:space:]' < "${stamp_file}" 2>/dev/null || echo 0)"
            now_ts="$(date +%s)"
            if [[ "${last_ts}" =~ ^[0-9]+$ ]] && (( now_ts - last_ts < cooldown )); then
                return 0
            fi
        fi
        date +%s > "${stamp_file}" 2>/dev/null || true
    fi

    if ! acma_has_cmd curl; then
        return 0
    fi

    local api_url="https://api.telegram.org/bot${bot_token}/sendMessage"
    if acma_has_cmd jq; then
        local payload
        payload="$(jq -nc --arg cid "${chat_id}" --arg txt "${message}" \
            '{chat_id: $cid, text: $txt, disable_web_page_preview: true}')"
        curl -fsSL --max-time 8 -X POST "${api_url}" \
            -H "Content-Type: application/json" \
            -d "${payload}" >/dev/null 2>&1 || true
    else
        curl -fsSL --max-time 8 -X POST "${api_url}" \
            --data-urlencode "chat_id=${chat_id}" \
            --data-urlencode "text=${message}" \
            -d "disable_web_page_preview=true" >/dev/null 2>&1 || true
    fi
}
