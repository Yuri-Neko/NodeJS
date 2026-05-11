#!/usr/bin/env bash

set -Eeuo pipefail

BLUE='\033[0;34m'
BOLD_BLUE='\033[1;34m'
WHITE='\033[0;37m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
NC='\033[0m'

trap 'echo -e "${RED}[Tunnel] Error on line $LINENO${NC}"' ERR

cd /home/container

header() {
  echo -e "${BLUE}───────────────────────────────────────────────${NC}"
  echo -e "${BOLD_BLUE}[Tunnel] $1${NC}"
}

# =========================================================
# BASIC VARIABLES
# =========================================================

INTERNAL_IP=$(ip route get 1 | awk '{print $(NF-2); exit}')
export INTERNAL_IP

CREDENTIALS_FILE=".credentials"

VALID_USERNAME="RenTakamori"
VALID_PASSWORD="Ren19"

# =========================================================
# AUTH SYSTEM
# =========================================================

verify_credentials() {
    [[ "$1" == "$VALID_USERNAME" && "$2" == "$VALID_PASSWORD" ]]
}

prompt_credentials() {

    echo -e "\e[1m\e[38;5;51mEggs Access Verification\e[0m"
    echo -e "\e[38;5;51m===========================\e[0m"

    echo -ne "\e[38;5;214mUsername: \e[0m"
    read -r input_username

    echo -ne "\e[38;5;214mPassword: \e[0m"
    read -rs input_password
    echo ""

    if verify_credentials "$input_username" "$input_password"; then

        echo -e "\e[1m\e[38;5;118m✓ Authentication successful!\e[0m"

        echo "$input_username:$(echo "$input_password" | base64)" > "$CREDENTIALS_FILE"

        chmod 600 "$CREDENTIALS_FILE"

        return 0
    fi

    echo -e "\e[1m\e[38;5;196m⛔ Authentication failed!\e[0m"

    return 1
}

check_credentials() {

    if [[ -f "$CREDENTIALS_FILE" ]]; then

        stored_creds=$(<"$CREDENTIALS_FILE")

        stored_username=$(echo "$stored_creds" | cut -d':' -f1)

        stored_password_encoded=$(echo "$stored_creds" | cut -d':' -f2)

        stored_password=$(echo "$stored_password_encoded" | base64 --decode 2>/dev/null || true)

        if verify_credentials "$stored_username" "$stored_password"; then

            echo -e "\e[1m\e[38;5;118m✓ Using stored credentials for $stored_username\e[0m"

            return 0
        fi
    fi

    for attempt in {1..3}; do

        if prompt_credentials; then
            return 0
        fi

        remaining=$((3 - attempt))

        if [[ $remaining -gt 0 ]]; then
            echo -e "\e[1m\e[38;5;196m⛔ Authentication failed! (${remaining} attempts remaining)\e[0m"
        fi
    done

    echo -e "\e[1m\e[38;5;196m⛔ Maximum attempts reached. Exiting...\e[0m"

    exit 1
}

check_credentials || exit 1

# =========================================================
# TUNNEL CONFIG
# =========================================================

CLOUDFLARED_STATUS="${CLOUDFLARED_STATUS:-false}"

CLOUDFLARED_LOG_FILE="${CLOUDFLARED_LOG_FILE:-/home/container/logs/cloudflared.log}"

CLOUDFLARED_PID_FILE="${CLOUDFLARED_PID_FILE:-/home/container/tmp/cloudflared.pid}"

CLOUDFLARED_MAX_ATTEMPTS="${CLOUDFLARED_MAX_ATTEMPTS:-120}"

TUNNEL_PORT="${TUNNEL_PORT:-3000}"

TUNNEL_PROTOCOL="${TUNNEL_PROTOCOL:-http}"

TUNNEL_LOCAL_HOST="${TUNNEL_LOCAL_HOST:-127.0.0.1}"

CF_SUBDOMAIN_PREFIX="${CF_SUBDOMAIN_PREFIX:-srv}"

CF_EMAIL="${CF_EMAIL:-}"

CF_GLOBAL_API_KEY="${CF_GLOBAL_API_KEY:-}"

CF_SAVE_GENERATED="${CF_SAVE_GENERATED:-true}"

enabled() {
    [[ "$1" =~ ^(true|1)$ ]]
}

mkdir -p /home/container/logs
mkdir -p /home/container/tmp
mkdir -p /home/container/.cloudflared

require_command() {

    if ! command -v "$1" >/dev/null 2>&1; then

        echo -e "${RED}[Tunnel] Required command not found: $1${NC}"

        exit 1
    fi
}

# =========================================================
# SYSTEM INFO
# =========================================================

PUBLIC_IP=$(curl -s ifconfig.me || echo "Unknown")

SYS_OS=$(lsb_release -ds 2>/dev/null || uname -om)

SYS_KERNEL=$(uname -r)

SYS_UPTIME=$(uptime -p | sed 's/up //' || echo "Unknown")

SYS_CPU=$(grep -m 1 'model name' /proc/cpuinfo | cut -d':' -f2 | sed 's/^[ \t]*//')

SYS_CORES=$(nproc || echo "Unknown")

SYS_MEM_TOTAL=$(free -m | awk '/Mem:/ {printf "%.1fGi", $2/1024}')

SYS_MEM_USED=$(free -m | awk '/Mem:/ {printf "%.1fGi", $3/1024}')

SYS_DISK=$(df -h / | awk 'NR==2 {printf "%s/%s", $3, $2}')

SYS_DISK_USAGE=$(df -h / | awk 'NR==2 {print $5}')

NODE_VERSION=$(node -v 2>/dev/null || echo "Unknown")

CLOUDFLARED_VERSION=$(cloudflared --version 2>/dev/null | awk '{print $3}' || echo "Unknown")

HOST_NAME=$(hostname || echo "Unknown")

LOCATION_INFO=$(curl -s "ipinfo.io/$PUBLIC_IP" || echo "{}")

ISP=$(echo "$LOCATION_INFO" | grep -Po '"org":.*?[^\\]",' | cut -d'"' -f4 || echo "Unknown")

COUNTRY=$(echo "$LOCATION_INFO" | grep -Po '"country":.*?[^\\]",' | cut -d'"' -f4 || echo "Unknown")

REGION=$(echo "$LOCATION_INFO" | grep -Po '"region":.*?[^\\]",' | cut -d'"' -f4 || echo "Unknown")

CITY=$(echo "$LOCATION_INFO" | grep -Po '"city":.*?[^\\]",' | cut -d'"' -f4 || echo "Unknown")

# =========================================================
# DISPLAY INFO
# =========================================================

echo -e "\e[1m\e[38;5;51mSystem Information\e[0m"
echo -e "\e[38;5;51m===========================\e[0m"

echo -e "\e[38;5;214m++ Hostname \e[0m: $HOST_NAME"
echo -e "\e[38;5;214m++ ISP \e[0m: $ISP"
echo -e "\e[38;5;214m++ Location \e[0m: $CITY, $REGION / $COUNTRY"
echo -e "\e[38;5;214m++ IP Address \e[0m: $PUBLIC_IP"
echo -e "\e[38;5;214m++ Internal IP \e[0m: $INTERNAL_IP"

echo -e "\e[38;5;51m---------------------------------\e[0m"

echo -e "\e[38;5;214m++ OS \e[0m: ${SYS_OS}"
echo -e "\e[38;5;214m++ Kernel \e[0m: ${SYS_KERNEL}"

echo -e "\e[38;5;51m---------------------------------\e[0m"

echo -e "\e[38;5;214m++ CPU \e[0m: ${SYS_CPU}"
echo -e "\e[38;5;214m++ Core \e[0m: ${SYS_CORES} Core(s)"
echo -e "\e[38;5;214m++ Memory \e[0m: ${SYS_MEM_USED} / ${SYS_MEM_TOTAL}"
echo -e "\e[38;5;214m++ Disk (/) \e[0m: ${SYS_DISK} (${SYS_DISK_USAGE})"
echo -e "\e[38;5;214m++ Uptime \e[0m: ${SYS_UPTIME}"

echo -e "\e[38;5;51m---------------------------------\e[0m"

echo -e "\e[38;5;214m++ Nodejs Version \e[0m: ${NODE_VERSION}"
echo -e "\e[38;5;214m++ Cloudflared Version \e[0m: ${CLOUDFLARED_VERSION}"

echo ""

# =========================================================
# CLOUDFLARE FUNCTIONS
# =========================================================

get_random_cloudflare_zone() {

    [[ -z "$CF_EMAIL" ]] && return 1
    [[ -z "$CF_GLOBAL_API_KEY" ]] && return 1

    require_command jq

    echo -e "${YELLOW}[Tunnel] Fetching Cloudflare zones from account...${NC}"

    ZONES_JSON=$(curl -sS \
        -X GET "https://api.cloudflare.com/client/v4/zones?per_page=50" \
        -H "X-Auth-Email: ${CF_EMAIL}" \
        -H "X-Auth-Key: ${CF_GLOBAL_API_KEY}" \
        -H "Content-Type: application/json"
    )

    if ! echo "$ZONES_JSON" | jq -e '.success == true' >/dev/null 2>&1; then
        echo -e "${RED}[Tunnel] Failed fetching Cloudflare zones.${NC}"
        return 1
    fi

    ZONE_COUNT=$(echo "$ZONES_JSON" | jq '.result | length')

    [[ "$ZONE_COUNT" -le 0 ]] && return 1

    RANDOM_INDEX=$((RANDOM % ZONE_COUNT))

    CF_ZONE_ID=$(echo "$ZONES_JSON" | jq -r ".result[$RANDOM_INDEX].id")

    CF_DOMAIN=$(echo "$ZONES_JSON" | jq -r ".result[$RANDOM_INDEX].name")

    export CF_ZONE_ID
    export CF_DOMAIN

    echo -e "${GREEN}[Tunnel] Selected random domain: ${CF_DOMAIN}${NC}"
}

load_saved_tunnel() {

    if [[ ! -f "/home/container/.cloudflared/saved_tunnel.json" ]]; then
        return 1
    fi

    SAVED_TUNNEL_ID=$(jq -r '.tunnel_id' /home/container/.cloudflared/saved_tunnel.json)

    SAVED_TUNNEL_TOKEN=$(jq -r '.tunnel_token' /home/container/.cloudflared/saved_tunnel.json)

    SAVED_HOSTNAME=$(jq -r '.hostname' /home/container/.cloudflared/saved_tunnel.json)

    if [[ -z "$SAVED_TUNNEL_ID" || "$SAVED_TUNNEL_ID" == "null" ]]; then
        return 1
    fi

    if [[ -z "$SAVED_TUNNEL_TOKEN" || "$SAVED_TUNNEL_TOKEN" == "null" ]]; then
        return 1
    fi

    if [[ -z "$SAVED_HOSTNAME" || "$SAVED_HOSTNAME" == "null" ]]; then
        return 1
    fi

    echo -e "${GREEN}[Tunnel] Using saved tunnel${NC}"

    echo -e "${GREEN}[Tunnel] Public URL: https://${SAVED_HOSTNAME}${NC}"

    cat > /home/container/.cloudflared/config.yml <<EOF
tunnel: ${SAVED_TUNNEL_ID}

ingress:
  - hostname: ${SAVED_HOSTNAME}
    service: ${TUNNEL_PROTOCOL}://${TUNNEL_LOCAL_HOST}:${TUNNEL_PORT}
  - service: http_status:404
EOF

    : > "$CLOUDFLARED_LOG_FILE"

    cloudflared tunnel run \
        --token "${SAVED_TUNNEL_TOKEN}" \
        > "$CLOUDFLARED_LOG_FILE" 2>&1 &

    pid=$!

    echo "$pid" > "$CLOUDFLARED_PID_FILE"

    return 0
}

create_zero_trust_tunnel() {

    [[ -z "${CF_ZONE_ID:-}" ]] && return 1
    [[ -z "${CF_DOMAIN:-}" ]] && return 1

    ACCOUNT_JSON=$(curl -sS \
        -X GET "https://api.cloudflare.com/client/v4/accounts" \
        -H "X-Auth-Email: ${CF_EMAIL}" \
        -H "X-Auth-Key: ${CF_GLOBAL_API_KEY}" \
        -H "Content-Type: application/json"
    )

    ACCOUNT_ID=$(echo "$ACCOUNT_JSON" | jq -r '.result[0].id')

    [[ -z "$ACCOUNT_ID" || "$ACCOUNT_ID" == "null" ]] && return 1

    RAND_ID=$(openssl rand -hex 4)

    CF_HOSTNAME="${CF_SUBDOMAIN_PREFIX}-${RAND_ID}.${CF_DOMAIN}"

    TUNNEL_NAME="tunnel-${RAND_ID}"

    echo -e "${YELLOW}[Tunnel] Creating Zero Trust Tunnel...${NC}"

    CREATE_TUNNEL_RESPONSE=$(curl -sS \
        -X POST "https://api.cloudflare.com/client/v4/accounts/${ACCOUNT_ID}/cfd_tunnel" \
        -H "X-Auth-Email: ${CF_EMAIL}" \
        -H "X-Auth-Key: ${CF_GLOBAL_API_KEY}" \
        -H "Content-Type: application/json" \
        --data "{
            \"name\":\"${TUNNEL_NAME}\"
        }"
    )

    TUNNEL_ID=$(echo "$CREATE_TUNNEL_RESPONSE" | jq -r '.result.id')

    TUNNEL_TOKEN=$(echo "$CREATE_TUNNEL_RESPONSE" | jq -r '.result.token')

    [[ -z "$TUNNEL_ID" || "$TUNNEL_ID" == "null" ]] && return 1

    DNS_RESPONSE=$(curl -sS \
        -X POST "https://api.cloudflare.com/client/v4/zones/${CF_ZONE_ID}/dns_records" \
        -H "X-Auth-Email: ${CF_EMAIL}" \
        -H "X-Auth-Key: ${CF_GLOBAL_API_KEY}" \
        -H "Content-Type: application/json" \
        --data "{
            \"type\":\"CNAME\",
            \"name\":\"${CF_HOSTNAME}\",
            \"content\":\"${TUNNEL_ID}.cfargotunnel.com\",
            \"proxied\":true
        }"
    )

    if ! echo "$DNS_RESPONSE" | jq -e '.success == true' >/dev/null 2>&1; then
        echo "$DNS_RESPONSE"
        return 1
    fi

    cat > /home/container/.cloudflared/config.yml <<EOF
tunnel: ${TUNNEL_ID}

ingress:
  - hostname: ${CF_HOSTNAME}
    service: ${TUNNEL_PROTOCOL}://${TUNNEL_LOCAL_HOST}:${TUNNEL_PORT}
  - service: http_status:404
EOF

    echo -e "${GREEN}[Tunnel] Public URL: https://${CF_HOSTNAME}${NC}"

    : > "$CLOUDFLARED_LOG_FILE"

    cloudflared tunnel run \
        --token "${TUNNEL_TOKEN}" \
        > "$CLOUDFLARED_LOG_FILE" 2>&1 &

    pid=$!

    echo "$pid" > "$CLOUDFLARED_PID_FILE"

    if enabled "$CF_SAVE_GENERATED"; then

        cat > /home/container/.cloudflared/saved_tunnel.json <<EOF
{
    "tunnel_id":"${TUNNEL_ID}",
    "tunnel_token":"${TUNNEL_TOKEN}",
    "hostname":"${CF_HOSTNAME}"
}
EOF

        echo -e "${GREEN}[Tunnel] Tunnel saved for next restart${NC}"
    fi

    return 0
}

# =========================================================
# START TUNNEL
# =========================================================

if enabled "$CLOUDFLARED_STATUS"; then

    header "Starting Cloudflare Zero Trust Tunnel"

    require_command cloudflared
    require_command curl
    require_command jq
    require_command openssl

    LOCAL_URL="${TUNNEL_PROTOCOL}://${TUNNEL_LOCAL_HOST}:${TUNNEL_PORT}"

    echo -e "${YELLOW}[Tunnel] Local target: ${LOCAL_URL}${NC}"

    if enabled "$CF_SAVE_GENERATED"; then

        if load_saved_tunnel; then

            true

        else

            if get_random_cloudflare_zone; then
                create_zero_trust_tunnel || true
            fi
        fi

    else

        rm -f /home/container/.cloudflared/saved_tunnel.json

        if get_random_cloudflare_zone; then
            create_zero_trust_tunnel || true
        fi
    fi
fi

echo ""

# =========================================================
# START SERVER
# =========================================================

MODIFIED_STARTUP=$(echo -e "${STARTUP}" | sed -e 's/{{/${/g' -e 's/}}/}/g')

echo -e "\e[1m\e[38;5;51mStartup Command\e[0m"
echo -e "\e[38;5;51m===========================\e[0m"

echo -e "\e[38;5;255m${MODIFIED_STARTUP}\e[0m"

echo ""

exec bash -c "${MODIFIED_STARTUP}"
