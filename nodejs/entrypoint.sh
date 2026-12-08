#!/usr/bin/env bash

set -Eeuo pipefail

# =========================================================
# ANSI COLORS & BADGES (Pterodactyl xterm.js safe)
# =========================================================

RESET='\033[0m'
BOLD='\033[1m'
DIM='\033[2m'
UNDERLINE='\033[4m'

FG_WHITE='\033[97m'
FG_GRAY='\033[90m'
FG_LIGHT='\033[37m'
FG_CYAN='\033[96m'
FG_SKY='\033[36m'
FG_GREEN='\033[92m'
FG_YELLOW='\033[93m'
FG_ORANGE='\033[33m'
FG_RED='\033[91m'

BG_CYAN='\033[46;97;1m'
BG_SLATE='\033[100;97m'
BG_GREEN='\033[42;97;1m'
BG_ORANGE='\033[43;30;1m'
BG_RED='\033[41;97;1m'
BG_DIM='\033[100;37m'

trap 'echo -e "  ${FG_RED}✖ [Entrypoint] Error on line ${LINENO}${RESET}"' ERR

cd /home/container 2>/dev/null || true

# =========================================================
# BASIC VARIABLES & TUNNEL CONFIG
# =========================================================

INTERNAL_IP=$(ip route get 1 2>/dev/null | awk '{print $(NF-2); exit}' || true)
INTERNAL_IP="${INTERNAL_IP:-127.0.0.1}"
export INTERNAL_IP

CLOUDFLARED_STATUS="${CLOUDFLARED_STATUS:-false}"
CLOUDFLARED_LOG_FILE="${CLOUDFLARED_LOG_FILE:-/home/container/logs/cloudflared.log}"
CLOUDFLARED_PID_FILE="${CLOUDFLARED_PID_FILE:-/home/container/tmp/cloudflared.pid}"
CLOUDFLARED_MAX_ATTEMPTS="${CLOUDFLARED_MAX_ATTEMPTS:-120}"
TUNNEL_PORT="${TUNNEL_PORT:-3000}"
TUNNEL_PROTOCOL="${TUNNEL_PROTOCOL:-http}"
TUNNEL_LOCAL_HOST="${TUNNEL_LOCAL_HOST:-127.0.0.1}"

CF_CUSTOM_DOMAIN="${CF_CUSTOM_DOMAIN:-false}"
CF_DOMAIN="${CF_DOMAIN:-}"
CF_SUBDOMAIN_PREFIX="${CF_SUBDOMAIN_PREFIX:-srv}"
CF_EMAIL="${CF_EMAIL:-}"
CF_GLOBAL_API_KEY="${CF_GLOBAL_API_KEY:-}"
CF_SAVE_GENERATED="${CF_SAVE_GENERATED:-true}"

SAVED_TUNNEL_FILE="/home/container/.cloudflared/saved_tunnel.json"
CF_CONFIG_FILE="/home/container/.cloudflared/config.yml"

enabled() {
    case "${1:-}" in
        true|TRUE|True|1|yes|YES|on|ON) return 0 ;;
        *) return 1 ;;
    esac
}

mkdir -p "$(dirname "$CLOUDFLARED_LOG_FILE")" "$(dirname "$CLOUDFLARED_PID_FILE")" /home/container/.cloudflared 2>/dev/null || true

require_command() {
    if ! command -v "$1" >/dev/null 2>&1; then
        CF_ERROR_MSG="Required command not found: $1"
        return 1
    fi
    return 0
}

# =========================================================
# UI HELPERS
# =========================================================

DIVIDER="  ${FG_GRAY}──────────────────────────────────────────────────────────────${RESET}"

make_bar() {
    local pct="${1:-0}"
    local width="${2:-10}"
    [[ "$pct" =~ ^[0-9]+$ ]] || pct=0
    (( pct < 0 )) && pct=0
    (( pct > 100 )) && pct=100

    local filled=$(( (pct * width + 50) / 100 ))
    (( pct > 0 && filled == 0 )) && filled=1
    (( filled > width )) && filled=$width
    local empty=$(( width - filled ))

    local bar_color="$FG_GREEN"
    if (( pct >= 85 )); then
        bar_color="$FG_RED"
    elif (( pct >= 60 )); then
        bar_color="$FG_YELLOW"
    fi

    local fill_str="" empty_str="" i
    for (( i = 0; i < filled; i++ )); do fill_str+="█"; done
    for (( i = 0; i < empty; i++ )); do empty_str+="░"; done

    printf "%b[%s%b%s%b]%b" "$bar_color" "$fill_str" "$FG_GRAY" "$empty_str" "$bar_color" "$RESET"
}

pct_color() {
    local pct="${1:-0}"
    [[ "$pct" =~ ^[0-9]+$ ]] || pct=0
    if (( pct >= 85 )); then
        printf "%b" "$FG_RED"
    elif (( pct >= 60 )); then
        printf "%b" "$FG_YELLOW"
    else
        printf "%b" "$FG_GREEN"
    fi
}

print_row() {
    local label="$1"
    local value="$2"
    printf "  ${FG_CYAN}◈${RESET} ${FG_LIGHT}%-6s${RESET} %b\n" "$label" "$value"
}

print_cf_row() {
    local label="$1"
    local value="$2"
    printf "  ${FG_ORANGE}▸${RESET} ${FG_LIGHT}%-6s${RESET} %b\n" "$label" "$value"
}

# =========================================================
# SYSTEM INFO COLLECTION
# =========================================================

HOST_NAME=$(hostname 2>/dev/null || echo "Unknown")
SYS_ARCH=$(uname -m 2>/dev/null || echo "unknown")
SYS_KERNEL=$(uname -r 2>/dev/null || echo "Unknown")

SYS_OS_FULL=$(lsb_release -ds 2>/dev/null || (source /etc/os-release 2>/dev/null && echo "${PRETTY_NAME:-Linux}") || uname -om)
SYS_OS_SHORT=$(echo "$SYS_OS_FULL" | sed -E 's/GNU\/Linux //g; s/ \([^)]*\)//g')

SYS_TIME=$(date '+%Y-%m-%d %H:%M:%S %Z' 2>/dev/null || echo "Unknown")
SYS_UPTIME=$(uptime -p 2>/dev/null | sed -E 's/^up //; s/ weeks?/w/g; s/ days?/d/g; s/ hours?/h/g; s/ minutes?/m/g; s/,//g' || echo "Unknown")

SYS_CPU=$(grep -m 1 'model name' /proc/cpuinfo 2>/dev/null | cut -d':' -f2 | sed 's/^[ \t]*//' || true)
if [[ -z "$SYS_CPU" ]]; then
    SYS_CPU=$(grep -m 1 -E '^(Model|Hardware)' /proc/cpuinfo 2>/dev/null | cut -d':' -f2 | sed 's/^[ \t]*//' || echo "Unknown CPU")
fi
SYS_CORES=$(nproc 2>/dev/null || echo "?")
SYS_LOAD=$(awk '{print $1}' /proc/loadavg 2>/dev/null || echo "0.00")

MEM_LINE=$(free -m 2>/dev/null | awk '/Mem:/ {printf "%.1fGi %.1fGi %d", $3/1024, $2/1024, ($2>0 ? int(($3*100)/$2) : 0)}' || echo "0.0Gi 0.0Gi 0")
read -r SYS_MEM_USED SYS_MEM_TOTAL SYS_MEM_PCT <<< "$MEM_LINE"

DISK_LINE=$(df -h / 2>/dev/null | awk 'NR==2 {gsub(/%/,"",$5); printf "%s %s %s", $3, $2, $5}' || echo "0G 0G 0")
read -r SYS_DISK_USED SYS_DISK_TOTAL SYS_DISK_PCT <<< "$DISK_LINE"
APP_SIZE=$(timeout 1 du -sh /home/container 2>/dev/null | awk '{print $1}' || true)

NODE_VERSION=$(node -v 2>/dev/null || echo "N/A")
NPM_VERSION=$(npm -v 2>/dev/null || echo "N/A")
CLOUDFLARED_VERSION=$(cloudflared --version 2>/dev/null | awk '{print $3}' || echo "N/A")
if [[ -n "$CLOUDFLARED_VERSION" && "$CLOUDFLARED_VERSION" != "N/A" ]]; then
    CF_VER_TAG="v${CLOUDFLARED_VERSION#v}"
else
    CF_VER_TAG="N/A"
fi

# Network & GeoIP (single fast call with fallback)
IPINFO_JSON=$(curl -sS --max-time 3 "https://ipinfo.io/json" 2>/dev/null || echo "{}")
PUBLIC_IP=$(echo "$IPINFO_JSON" | jq -r '.ip // empty' 2>/dev/null || true)
if [[ -z "$PUBLIC_IP" ]]; then
    PUBLIC_IP=$(curl -sS --max-time 3 "https://ifconfig.me" 2>/dev/null || echo "Unknown")
fi
ISP=$(echo "$IPINFO_JSON" | jq -r '.org // empty' 2>/dev/null || true)
CITY=$(echo "$IPINFO_JSON" | jq -r '.city // empty' 2>/dev/null || true)
COUNTRY=$(echo "$IPINFO_JSON" | jq -r '.country // empty' 2>/dev/null || true)
ISP="${ISP:-Unknown}"
if [[ -n "$CITY" && -n "$COUNTRY" ]]; then
    LOCATION="${CITY}, ${COUNTRY}"
elif [[ -n "$COUNTRY" ]]; then
    LOCATION="${COUNTRY}"
else
    LOCATION="Unknown"
fi

# Auto-detect installed tools (fast checks)
TOOLS_LIST=()
if command -v pm2 >/dev/null 2>&1; then
    PM2_PKG="$(npm root -g 2>/dev/null || echo /usr/local/lib/node_modules)/pm2/package.json"
    PM2_VER=$(jq -r '.version // empty' "$PM2_PKG" 2>/dev/null || jq -r '.version // empty' /usr/local/lib/node_modules/pm2/package.json 2>/dev/null || true)
    TOOLS_LIST+=("pm2${PM2_VER:+ $PM2_VER}")
fi
if command -v pnpm >/dev/null 2>&1; then
    PNPM_VER=$(pnpm -v 2>/dev/null || true)
    TOOLS_LIST+=("pnpm${PNPM_VER:+ $PNPM_VER}")
fi
if command -v ffmpeg >/dev/null 2>&1; then
    FFMPEG_VER=$(ffmpeg -version 2>/dev/null | awk 'NR==1 {print $3}' | cut -d'-' -f1 || true)
    TOOLS_LIST+=("ffmpeg${FFMPEG_VER:+ $FFMPEG_VER}")
fi
if command -v convert >/dev/null 2>&1 || command -v magick >/dev/null 2>&1; then
    TOOLS_LIST+=("imagemagick")
fi
if command -v chromium >/dev/null 2>&1 || command -v chromium-browser >/dev/null 2>&1; then
    TOOLS_LIST+=("chromium")
fi

TOOLS_DISPLAY="none"
if (( ${#TOOLS_LIST[@]} > 0 )); then
    TOOLS_DISPLAY=""
    for t in "${TOOLS_LIST[@]}"; do
        if [[ -n "$TOOLS_DISPLAY" ]]; then
            TOOLS_DISPLAY+="${FG_GRAY} · ${RESET}${FG_WHITE}${t}${RESET}"
        else
            TOOLS_DISPLAY+="${FG_WHITE}${t}${RESET}"
        fi
    done
fi

# =========================================================
# DISPLAY HEADER & SYSTEM INFO (STYLE C PRO)
# =========================================================

echo ""
if enabled "$CLOUDFLARED_STATUS"; then
    if enabled "$CF_CUSTOM_DOMAIN"; then
        CF_HEADER_BADGE="${BG_ORANGE} CF TUNNEL: CUSTOM ${RESET}"
    else
        CF_HEADER_BADGE="${BG_ORANGE} CF TUNNEL: ON ${RESET}"
    fi
else
    CF_HEADER_BADGE="${BG_DIM} CF TUNNEL: OFF ${RESET}"
fi

echo -e "  ${BG_CYAN} NODE.JS ${NODE_VERSION} ${RESET} ${BG_SLATE} npm ${NPM_VERSION} ${RESET} ${BG_SLATE} ${SYS_OS_SHORT} ${RESET} ${CF_HEADER_BADGE}"
echo ""

print_row "Host" "${FG_WHITE}${HOST_NAME}${RESET} ${FG_GRAY}(${SYS_ARCH})${RESET}"
print_row "OS" "${FG_WHITE}${SYS_OS_FULL}${RESET} ${FG_GRAY}· Kernel ${SYS_KERNEL}${RESET}"
print_row "Time" "${FG_WHITE}${SYS_TIME}${RESET} ${FG_GRAY}· Uptime: ${FG_WHITE}${SYS_UPTIME}${RESET}"

NET_VAL="${FG_SKY}${PUBLIC_IP}${RESET} ${FG_GRAY}/${RESET} ${FG_WHITE}${INTERNAL_IP}${RESET}"
if [[ -n "${SERVER_PORT:-}" ]]; then
    NET_VAL+=" ${FG_GRAY}· Port: ${FG_YELLOW}${SERVER_PORT}${RESET}"
fi
print_row "Net" "$NET_VAL"
print_row "ISP" "${FG_WHITE}${ISP}${RESET} ${FG_GRAY}· ${LOCATION}${RESET}"
print_row "CPU" "${FG_WHITE}${SYS_CPU} (${SYS_CORES} Cores)${RESET} ${FG_GRAY}· Load: ${FG_WHITE}${SYS_LOAD}${RESET}"

MEM_BAR=$(make_bar "$SYS_MEM_PCT" 10)
MEM_PC=$(pct_color "$SYS_MEM_PCT")
print_row "RAM" "${MEM_BAR} ${FG_WHITE}${SYS_MEM_USED} / ${SYS_MEM_TOTAL}${RESET} ${MEM_PC}(${SYS_MEM_PCT}%)${RESET}"

DISK_BAR=$(make_bar "$SYS_DISK_PCT" 10)
DISK_PC=$(pct_color "$SYS_DISK_PCT")
DISK_VAL="${DISK_BAR} ${FG_WHITE}${SYS_DISK_USED} / ${SYS_DISK_TOTAL}${RESET} ${DISK_PC}(${SYS_DISK_PCT}%)${RESET}"
if [[ -n "$APP_SIZE" ]]; then
    DISK_VAL+=" ${FG_GRAY}· App: ${APP_SIZE}${RESET}"
fi
print_row "Disk" "$DISK_VAL"
print_row "Tools" "$TOOLS_DISPLAY"

# =========================================================
# CLOUDFLARE ZERO TRUST TUNNEL FUNCTIONS
# =========================================================

CF_STATE="disabled"
CF_SOURCE="New"
CF_PUBLIC_HOSTNAME=""
CF_ACTIVE_ZONE=""
CF_ACTIVE_PID=""
CF_ERROR_MSG=""
CF_EXACT_HOSTNAME=""

resolve_cloudflare_zone() {
    if [[ -z "$CF_EMAIL" || -z "$CF_GLOBAL_API_KEY" ]]; then
        CF_ERROR_MSG="CF_EMAIL or CF_GLOBAL_API_KEY is empty"
        return 1
    fi

    require_command jq || return 1

    local zones_json
    zones_json=$(curl -sS --max-time 15 \
        -X GET "https://api.cloudflare.com/client/v4/zones?per_page=50" \
        -H "X-Auth-Email: ${CF_EMAIL}" \
        -H "X-Auth-Key: ${CF_GLOBAL_API_KEY}" \
        -H "Content-Type: application/json" 2>/dev/null || echo "{}")

    if ! echo "$zones_json" | jq -e '.success == true' >/dev/null 2>&1; then
        CF_ERROR_MSG=$(echo "$zones_json" | jq -r '.errors[0].message // "Failed fetching Cloudflare zones"' 2>/dev/null || echo "Failed fetching Cloudflare zones")
        return 1
    fi

    local zone_count
    zone_count=$(echo "$zones_json" | jq '.result | length')
    if [[ -z "$zone_count" || "$zone_count" -le 0 ]]; then
        CF_ERROR_MSG="No zones found in Cloudflare account"
        return 1
    fi

    CF_ZONE_ID=""
    CF_ACTIVE_ZONE=""
    CF_EXACT_HOSTNAME=""

    local requested_domain="${CF_DOMAIN#http://}"
    requested_domain="${requested_domain#https://}"
    requested_domain="${requested_domain%%/*}"

    local clean_prefix="${CF_SUBDOMAIN_PREFIX#http://}"
    clean_prefix="${clean_prefix#https://}"
    clean_prefix="${clean_prefix%%/*}"

    # 1) Match explicit CF_DOMAIN (exact zone or full hostname like bot.domain.com)
    if [[ -n "$requested_domain" ]]; then
        CF_ZONE_ID=$(echo "$zones_json" | jq -r --arg d "$requested_domain" '.result[] | select(.name == $d) | .id' | head -n 1)
        if [[ -n "$CF_ZONE_ID" ]]; then
            CF_ACTIVE_ZONE="$requested_domain"
        else
            # Check if user passed a full subdomain in CF_DOMAIN (e.g. bot.takamori.xyz)
            local matched_line
            matched_line=$(echo "$zones_json" | jq -r --arg d "$requested_domain" '.result[] | select($d | endswith("." + .name)) | "\(.id) \(.name)"' | head -n 1)
            if [[ -n "$matched_line" ]]; then
                read -r CF_ZONE_ID CF_ACTIVE_ZONE <<< "$matched_line"
                CF_EXACT_HOSTNAME="$requested_domain"
            else
                CF_ERROR_MSG="Domain '${requested_domain}' not found in Cloudflare account"
                return 1
            fi
        fi
    # 2) If CF_CUSTOM_DOMAIN=true and CF_SUBDOMAIN_PREFIX is already a FQDN (e.g. bot.takamori.xyz)
    elif enabled "$CF_CUSTOM_DOMAIN" && [[ "$clean_prefix" == *.* ]]; then
        local matched_line
        matched_line=$(echo "$zones_json" | jq -r --arg d "$clean_prefix" '.result[] | select(.name == $d or ($d | endswith("." + .name))) | "\(.id) \(.name)"' | head -n 1)
        if [[ -n "$matched_line" ]]; then
            read -r CF_ZONE_ID CF_ACTIVE_ZONE <<< "$matched_line"
            CF_EXACT_HOSTNAME="$clean_prefix"
        fi
    fi

    # 3) Fallback: pick a zone from the account
    if [[ -z "$CF_ZONE_ID" ]]; then
        local idx=0
        if ! enabled "$CF_CUSTOM_DOMAIN"; then
            idx=$(( RANDOM % zone_count ))
        fi
        CF_ZONE_ID=$(echo "$zones_json" | jq -r ".result[$idx].id")
        CF_ACTIVE_ZONE=$(echo "$zones_json" | jq -r ".result[$idx].name")
    fi

    export CF_ZONE_ID
    export CF_DOMAIN="$CF_ACTIVE_ZONE"
    return 0
}

compute_target_hostname() {
    local rand_id="$1"
    local clean_prefix="${CF_SUBDOMAIN_PREFIX#http://}"
    clean_prefix="${clean_prefix#https://}"
    clean_prefix="${clean_prefix%%/*}"

    if enabled "$CF_CUSTOM_DOMAIN"; then
        if [[ -n "$CF_EXACT_HOSTNAME" ]]; then
            echo "$CF_EXACT_HOSTNAME"
        elif [[ -z "$clean_prefix" || "$clean_prefix" == "@" ]]; then
            echo "${CF_ACTIVE_ZONE}"
        elif [[ "$clean_prefix" == "${CF_ACTIVE_ZONE}" || "$clean_prefix" == *".${CF_ACTIVE_ZONE}" ]]; then
            echo "$clean_prefix"
        else
            echo "${clean_prefix}.${CF_ACTIVE_ZONE}"
        fi
    else
        local prefix="${clean_prefix:-srv}"
        echo "${prefix}-${rand_id}.${CF_ACTIVE_ZONE}"
    fi
}

start_cloudflared_process() {
    local tunnel_id="$1"
    local tunnel_token="$2"
    local hostname="$3"

    cat > "$CF_CONFIG_FILE" <<EOF
tunnel: ${tunnel_id}
ingress:
  - hostname: ${hostname}
    service: ${TUNNEL_PROTOCOL}://${TUNNEL_LOCAL_HOST}:${TUNNEL_PORT}
  - service: http_status:404
EOF

    : > "$CLOUDFLARED_LOG_FILE"
    cloudflared tunnel run --token "${tunnel_token}" > "$CLOUDFLARED_LOG_FILE" 2>&1 &
    local pid=$!
    echo "$pid" > "$CLOUDFLARED_PID_FILE"
    CF_ACTIVE_PID="$pid"

    sleep 1
    if ! kill -0 "$pid" 2>/dev/null; then
        CF_ERROR_MSG=$(tail -n 1 "$CLOUDFLARED_LOG_FILE" 2>/dev/null || echo "cloudflared exited unexpectedly")
        CF_STATE="failed"
        return 1
    fi

    CF_PUBLIC_HOSTNAME="$hostname"
    CF_STATE="connected"
    return 0
}

load_saved_tunnel() {
    [[ -f "$SAVED_TUNNEL_FILE" ]] || return 1

    local saved_id saved_token saved_host saved_zone
    saved_id=$(jq -r '.tunnel_id // empty' "$SAVED_TUNNEL_FILE" 2>/dev/null || true)
    saved_token=$(jq -r '.tunnel_token // empty' "$SAVED_TUNNEL_FILE" 2>/dev/null || true)
    saved_host=$(jq -r '.hostname // empty' "$SAVED_TUNNEL_FILE" 2>/dev/null || true)
    saved_zone=$(jq -r '.zone // empty' "$SAVED_TUNNEL_FILE" 2>/dev/null || true)

    [[ -n "$saved_id" && -n "$saved_token" && -n "$saved_host" ]] || return 1

    # If custom domain mode is enabled and user explicitly requested a different domain/subdomain, recreate
    if enabled "$CF_CUSTOM_DOMAIN"; then
        local req_domain="${CF_DOMAIN#http://}"
        req_domain="${req_domain#https://}"
        req_domain="${req_domain%%/*}"
        local req_prefix="${CF_SUBDOMAIN_PREFIX:-}"

        if [[ -n "$req_domain" ]]; then
            local expected_host=""
            if [[ "$req_domain" == *.*.* ]] || [[ -n "$saved_zone" && "$req_domain" == *".${saved_zone}" ]]; then
                expected_host="$req_domain"
            elif [[ -z "$req_prefix" || "$req_prefix" == "@" ]]; then
                expected_host="$req_domain"
            elif [[ "$req_prefix" == "$req_domain" || "$req_prefix" == *".${req_domain}" ]]; then
                expected_host="$req_prefix"
            else
                expected_host="${req_prefix}.${req_domain}"
            fi

            if [[ -n "$expected_host" && "$saved_host" != "$expected_host" ]]; then
                return 1
            fi
        elif [[ -n "$saved_zone" ]]; then
            local expected_host=""
            if [[ -z "$req_prefix" || "$req_prefix" == "@" ]]; then
                expected_host="$saved_zone"
            elif [[ "$req_prefix" == "$saved_zone" || "$req_prefix" == *".${saved_zone}" ]]; then
                expected_host="$req_prefix"
            else
                expected_host="${req_prefix}.${saved_zone}"
            fi

            if [[ -n "$expected_host" && "$saved_host" != "$expected_host" ]]; then
                return 1
            fi
        fi
    fi

    CF_SOURCE="Saved"
    CF_ACTIVE_ZONE="${saved_zone:-${saved_host#*.}}"
    start_cloudflared_process "$saved_id" "$saved_token" "$saved_host"
}

upsert_cloudflare_dns() {
    local zone_id="$1"
    local hostname="$2"
    local tunnel_id="$3"

    local existing_id=""
    local existing_json
    existing_json=$(curl -sS --max-time 15 \
        -X GET "https://api.cloudflare.com/client/v4/zones/${zone_id}/dns_records?type=CNAME&name=${hostname}" \
        -H "X-Auth-Email: ${CF_EMAIL}" \
        -H "X-Auth-Key: ${CF_GLOBAL_API_KEY}" \
        -H "Content-Type: application/json" 2>/dev/null || echo "{}")

    existing_id=$(echo "$existing_json" | jq -r '.result[0].id // empty' 2>/dev/null || true)

    local payload
    payload=$(jq -n \
        --arg name "$hostname" \
        --arg content "${tunnel_id}.cfargotunnel.com" \
        '{type:"CNAME", name:$name, content:$content, proxied:true}')

    local dns_resp
    if [[ -n "$existing_id" ]]; then
        dns_resp=$(curl -sS --max-time 15 \
            -X PUT "https://api.cloudflare.com/client/v4/zones/${zone_id}/dns_records/${existing_id}" \
            -H "X-Auth-Email: ${CF_EMAIL}" \
            -H "X-Auth-Key: ${CF_GLOBAL_API_KEY}" \
            -H "Content-Type: application/json" \
            --data "$payload" 2>/dev/null || echo "{}")
    else
        dns_resp=$(curl -sS --max-time 15 \
            -X POST "https://api.cloudflare.com/client/v4/zones/${zone_id}/dns_records" \
            -H "X-Auth-Email: ${CF_EMAIL}" \
            -H "X-Auth-Key: ${CF_GLOBAL_API_KEY}" \
            -H "Content-Type: application/json" \
            --data "$payload" 2>/dev/null || echo "{}")
    fi

    if ! echo "$dns_resp" | jq -e '.success == true' >/dev/null 2>&1; then
        CF_ERROR_MSG=$(echo "$dns_resp" | jq -r '.errors[0].message // "Failed configuring Cloudflare DNS record"' 2>/dev/null || echo "Failed configuring Cloudflare DNS record")
        return 1
    fi
    return 0
}

create_zero_trust_tunnel() {
    [[ -n "${CF_ZONE_ID:-}" && -n "${CF_ACTIVE_ZONE:-}" ]] || return 1

    local account_json account_id
    account_json=$(curl -sS --max-time 15 \
        -X GET "https://api.cloudflare.com/client/v4/accounts" \
        -H "X-Auth-Email: ${CF_EMAIL}" \
        -H "X-Auth-Key: ${CF_GLOBAL_API_KEY}" \
        -H "Content-Type: application/json" 2>/dev/null || echo "{}")

    account_id=$(echo "$account_json" | jq -r '.result[0].id // empty' 2>/dev/null || true)
    if [[ -z "$account_id" ]]; then
        CF_ERROR_MSG=$(echo "$account_json" | jq -r '.errors[0].message // "Failed fetching Cloudflare account ID"' 2>/dev/null || echo "Failed fetching Cloudflare account ID")
        return 1
    fi

    local rand_id cf_hostname tunnel_name
    rand_id=$(openssl rand -hex 4)
    cf_hostname=$(compute_target_hostname "$rand_id")
    tunnel_name="tunnel-${rand_id}"

    local create_resp tunnel_id tunnel_token
    create_resp=$(curl -sS --max-time 15 \
        -X POST "https://api.cloudflare.com/client/v4/accounts/${account_id}/cfd_tunnel" \
        -H "X-Auth-Email: ${CF_EMAIL}" \
        -H "X-Auth-Key: ${CF_GLOBAL_API_KEY}" \
        -H "Content-Type: application/json" \
        --data "{\"name\":\"${tunnel_name}\"}" 2>/dev/null || echo "{}")

    tunnel_id=$(echo "$create_resp" | jq -r '.result.id // empty' 2>/dev/null || true)
    tunnel_token=$(echo "$create_resp" | jq -r '.result.token // empty' 2>/dev/null || true)
    if [[ -z "$tunnel_id" || -z "$tunnel_token" ]]; then
        CF_ERROR_MSG=$(echo "$create_resp" | jq -r '.errors[0].message // "Failed creating Zero Trust Tunnel"' 2>/dev/null || echo "Failed creating Zero Trust Tunnel")
        return 1
    fi

    # Configure remote tunnel ingress so --token routes directly to local service
    local ingress_payload
    ingress_payload=$(jq -n \
        --arg host "$cf_hostname" \
        --arg svc "${TUNNEL_PROTOCOL}://${TUNNEL_LOCAL_HOST}:${TUNNEL_PORT}" \
        '{config:{ingress:[{hostname:$host, service:$svc}, {service:"http_status:404"}]}}')

    curl -sS --max-time 15 \
        -X PUT "https://api.cloudflare.com/client/v4/accounts/${account_id}/cfd_tunnel/${tunnel_id}/configurations" \
        -H "X-Auth-Email: ${CF_EMAIL}" \
        -H "X-Auth-Key: ${CF_GLOBAL_API_KEY}" \
        -H "Content-Type: application/json" \
        --data "$ingress_payload" >/dev/null 2>&1 || true

    upsert_cloudflare_dns "$CF_ZONE_ID" "$cf_hostname" "$tunnel_id" || return 1

    CF_SOURCE="New"
    start_cloudflared_process "$tunnel_id" "$tunnel_token" "$cf_hostname" || return 1

    if enabled "$CF_SAVE_GENERATED"; then
        jq -n \
            --arg tid "$tunnel_id" \
            --arg tok "$tunnel_token" \
            --arg host "$cf_hostname" \
            --arg zone "$CF_ACTIVE_ZONE" \
            --argjson custom "$(enabled "$CF_CUSTOM_DOMAIN" && echo true || echo false)" \
            '{tunnel_id:$tid, tunnel_token:$tok, hostname:$host, zone:$zone, custom_domain:$custom}' \
            > "$SAVED_TUNNEL_FILE"
    fi

    return 0
}

# =========================================================
# START & DISPLAY CLOUDFLARE TUNNEL
# =========================================================

echo -e "$DIVIDER"

if enabled "$CLOUDFLARED_STATUS"; then
    LOCAL_URL="${TUNNEL_PROTOCOL}://${TUNNEL_LOCAL_HOST}:${TUNNEL_PORT}"
    CF_MODE_LABEL="Random Subdomain"
    if enabled "$CF_CUSTOM_DOMAIN"; then
        CF_MODE_LABEL="Custom Domain"
    fi

    if require_command cloudflared && require_command curl && require_command jq && require_command openssl; then
        if enabled "$CF_SAVE_GENERATED"; then
            if ! load_saved_tunnel; then
                if resolve_cloudflare_zone; then
                    create_zero_trust_tunnel || CF_STATE="failed"
                else
                    CF_STATE="failed"
                fi
            fi
        else
            rm -f "$SAVED_TUNNEL_FILE"
            if resolve_cloudflare_zone; then
                create_zero_trust_tunnel || CF_STATE="failed"
            else
                CF_STATE="failed"
            fi
        fi
    else
        CF_STATE="failed"
    fi

    if [[ "$CF_STATE" == "connected" ]]; then
        echo -e "  ${BG_ORANGE} CF TUNNEL ${RESET}  ${FG_GREEN}${BOLD}● CONNECTED${RESET} ${FG_GRAY}(${CF_MODE_LABEL} · ${CF_SOURCE} · ${CF_VER_TAG})${RESET}"
        print_cf_row "Domain" "${FG_SKY}${BOLD}${UNDERLINE}https://${CF_PUBLIC_HOSTNAME}${RESET}"
        print_cf_row "Target" "${FG_WHITE}${LOCAL_URL}${RESET} ${FG_GRAY}· Zone: ${FG_WHITE}${CF_ACTIVE_ZONE}${RESET}"
        print_cf_row "Status" "${FG_WHITE}PID ${CF_ACTIVE_PID}${RESET} ${FG_GRAY}· Log: ${CLOUDFLARED_LOG_FILE}${RESET}"
    else
        echo -e "  ${BG_RED} CF TUNNEL ${RESET}  ${FG_RED}${BOLD}✖ FAILED${RESET} ${FG_GRAY}(${CF_MODE_LABEL} · ${CF_VER_TAG})${RESET}"
        print_cf_row "Target" "${FG_WHITE}${LOCAL_URL}${RESET}"
        print_cf_row "Error" "${FG_RED}${CF_ERROR_MSG:-Unknown Cloudflare Tunnel error}${RESET}"
        print_cf_row "Log" "${FG_GRAY}${CLOUDFLARED_LOG_FILE}${RESET}"
    fi
else
    echo -e "  ${FG_GRAY}◈ Tunnel ○ Disabled · Cloudflared ${CF_VER_TAG} (set CLOUDFLARED_STATUS=true)${RESET}"
fi

# =========================================================
# START SERVER
# =========================================================

PARSED_STARTUP=$(printf '%s' "${STARTUP:-bash}" | sed -e 's/{{/${/g' -e 's/}}/}/g')
ESCAPED_STARTUP=$(printf '%s' "$PARSED_STARTUP" | sed 's/"/\\"/g')
RESOLVED_STARTUP=$(eval "printf '%s' \"${ESCAPED_STARTUP}\"" 2>/dev/null || printf '%s' "$PARSED_STARTUP")

echo -e "$DIVIDER"
echo -e "  ${BG_GREEN} START ${RESET}  ${FG_WHITE}${BOLD}${RESOLVED_STARTUP}${RESET}  ${FG_GRAY}(/home/container)${RESET}"
echo ""

exec bash -c "${RESOLVED_STARTUP}"
