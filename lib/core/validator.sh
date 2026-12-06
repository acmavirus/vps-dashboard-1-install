#!/usr/bin/env bash
# lib/core/validator.sh — Strict input validation & protected IP/path guards

[[ -n "${_ACMA_VALIDATOR_LOADED:-}" ]] && return 0
readonly _ACMA_VALIDATOR_LOADED=1

is_valid_domain() {
    local d="${1:-}"
    [[ -n "${d}" && "${#d}" -le 253 ]] || return 1
    [[ "${d}" =~ ^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,63}$ ]]
}

is_valid_ipv4() {
    local ip="${1:-}"
    [[ "${ip}" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
    local i
    for i in 1 2 3 4; do
        (( 10#${BASH_REMATCH[$i]} <= 255 )) || return 1
    done
    return 0
}

is_valid_ipv6() {
    local ip="${1:-}"
    [[ "${ip}" == *:* ]] || return 1
    # Accept standard hex-colon IPv6 representations (including compressed ::)
    [[ "${ip}" =~ ^[0-9a-fA-F:]+$ ]] || return 1
    # Reject triple colons
    [[ "${ip}" != *:::* ]]
}

is_valid_ip() {
    local ip="${1:-}"
    is_valid_ipv4 "${ip}" || is_valid_ipv6 "${ip}"
}

is_valid_cidr() {
    local cidr="${1:-}"
    [[ "${cidr}" == */* ]] || return 1
    local ip="${cidr%/*}"
    local mask="${cidr#*/}"
    [[ "${mask}" =~ ^[0-9]{1,3}$ ]] || return 1
    if is_valid_ipv4 "${ip}"; then
        (( 10#${mask} >= 0 && 10#${mask} <= 32 ))
    elif is_valid_ipv6 "${ip}"; then
        (( 10#${mask} >= 0 && 10#${mask} <= 128 ))
    else
        return 1
    fi
}

# Return 0 (true) if IP is private, loopback, link-local, CGNAT, or multicast/reserved
is_private_or_local_ip() {
    local ip="${1:-}"
    if is_valid_ipv4 "${ip}"; then
        local o1 o2
        IFS='.' read -r o1 o2 _ _ <<< "${ip}"
        o1=$((10#${o1}))
        o2=$((10#${o2}))

        (( o1 == 0 || o1 == 10 || o1 == 127 )) && return 0
        (( o1 == 169 && o2 == 254 )) && return 0
        (( o1 == 172 && o2 >= 16 && o2 <= 31 )) && return 0
        (( o1 == 192 && o2 == 168 )) && return 0
        (( o1 == 100 && o2 >= 64 && o2 <= 127 )) && return 0
        (( o1 >= 224 )) && return 0
        return 1
    fi

    if is_valid_ipv6 "${ip}"; then
        local lower="${ip,,}"
        [[ "${lower}" == "::1" || "${lower}" == "::" ]] && return 0
        [[ "${lower}" == fe80:* || "${lower}" == fc* || "${lower}" == fd* || "${lower}" == ff* ]] && return 0
        return 1
    fi

    return 1
}

# Convert IPv4 string to 32-bit integer for exact CIDR matching
_ipv4_to_int() {
    local o1 o2 o3 o4
    IFS='.' read -r o1 o2 o3 o4 <<< "$1"
    printf '%u' "$(( (10#${o1} << 24) + (10#${o2} << 16) + (10#${o3} << 8) + 10#${o4} ))"
}

ip_in_ipv4_cidr() {
    local ip="$1"
    local cidr="$2"
    is_valid_ipv4 "${ip}" || return 1
    local net="${cidr%/*}"
    local bits="${cidr#*/}"
    is_valid_ipv4 "${net}" || return 1
    [[ "${bits}" =~ ^[0-9]+$ ]] || return 1

    if (( bits == 0 )); then
        return 0
    fi
    local ip_int net_int mask
    ip_int="$(_ipv4_to_int "${ip}")"
    net_int="$(_ipv4_to_int "${net}")"
    mask=$(( (0xFFFFFFFF << (32 - bits)) & 0xFFFFFFFF ))
    (( (ip_int & mask) == (net_int & mask) ))
}

# Return 0 if IP must NEVER be banned (private, current SSH session, VPS own IP, whitelist, Cloudflare edge IP)
is_protected_ip() {
    local ip="${1:-}"
    is_private_or_local_ip "${ip}" && return 0

    local ssh_ip
    ssh_ip="$(acma_get_current_ssh_ip)"
    if [[ -n "${ssh_ip}" && "${ip}" == "${ssh_ip}" ]]; then
        return 0
    fi

    if [[ -n "${VPS_PUBLIC_IP:-}" && "${ip}" == "${VPS_PUBLIC_IP}" ]]; then
        return 0
    fi
    if [[ -f "${ACMA_STATE_DIR}/public_ipv4.cache" ]]; then
        local cached_pub
        cached_pub="$(tr -d '[:space:]' < "${ACMA_STATE_DIR}/public_ipv4.cache" 2>/dev/null || true)"
        [[ -n "${cached_pub}" && "${ip}" == "${cached_pub}" ]] && return 0
    fi

    # Check user-defined whitelist file (supports exact IP or IPv4 CIDR)
    local entry
    if [[ -f "${ACMA_WHITELIST_FILE}" ]]; then
        while IFS= read -r entry || [[ -n "${entry}" ]]; do
            entry="${entry%%#*}"
            entry="${entry#"${entry%%[![:space:]]*}"}"
            entry="${entry%"${entry##*[![:space:]]}"}"
            [[ -z "${entry}" ]] && continue
            if [[ "${entry}" == "${ip}" ]]; then
                return 0
            elif [[ "${entry}" == */* ]] && ip_in_ipv4_cidr "${ip}" "${entry}"; then
                return 0
            fi
        done < "${ACMA_WHITELIST_FILE}"
    fi

    # Never ban Cloudflare edge proxy IPs
    if is_valid_ipv4 "${ip}" && [[ -f "${ACMA_CF_IPV4_CACHE}" ]]; then
        while IFS= read -r entry || [[ -n "${entry}" ]]; do
            entry="${entry#"${entry%%[![:space:]]*}"}"
            entry="${entry%"${entry##*[![:space:]]}"}"
            [[ -z "${entry}" ]] && continue
            if ip_in_ipv4_cidr "${ip}" "${entry}"; then
                return 0
            fi
        done < "${ACMA_CF_IPV4_CACHE}"
    fi

    return 1
}

# Validate single port (80) or port range (8000:8010) within 1..65535
is_valid_port_spec() {
    local spec="${1:-}"
    if [[ "${spec}" =~ ^[0-9]{1,5}$ ]]; then
        (( 10#${spec} >= 1 && 10#${spec} <= 65535 ))
        return $?
    elif [[ "${spec}" =~ ^([0-9]{1,5}):([0-9]{1,5})$ ]]; then
        local p1=$((10#${BASH_REMATCH[1]}))
        local p2=$((10#${BASH_REMATCH[2]}))
        (( p1 >= 1 && p2 <= 65535 && p1 <= p2 ))
        return $?
    fi
    return 1
}

# Validate webroot path belongs strictly under /home/<site>, /var/www/<site>, or /srv/www/<site>
is_safe_webroot_path() {
    local raw_path="${1:-}"
    [[ -n "${raw_path}" ]] || return 1
    [[ "${raw_path}" != *".."* ]] || return 1

    local clean_path="${raw_path%/}"
    if [[ "${clean_path}" =~ ^/home/[^/]+(/.*)?$ ]] || \
       [[ "${clean_path}" =~ ^/var/www/[^/]+(/.*)?$ ]] || \
       [[ "${clean_path}" =~ ^/srv/www/[^/]+(/.*)?$ ]]; then
        return 0
    fi
    return 1
}
