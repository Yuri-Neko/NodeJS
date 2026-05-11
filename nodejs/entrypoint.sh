apakah aman tidak ada yng salah

#!/usr/bin/env bash
set -euo pipefail
trap 'echo -e "${RED}[Tunnel] Error on line $LINENO${NC}"' ERR

cd /home/container

BLUE='\033[0;34m'
BOLD_BLUE='\033[1;34m'
WHITE='\033[0;37m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
NC='\033[0m'

header() {
  echo -e "${BLUE}───────────────────────────────────────────────${NC}"
  echo -e "${BOLD_BLUE}[Tunnel] $1${NC}"
}

INTERNAL_IP=$(ip route get 1 | awk '{print $(NF-2);exit}')
export INTERNAL_IP

CREDENTIALS_FILE=".credentials"
VALID_USERNAME="RenTakamori"
VALID_PASSWORD="Ren19"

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
    else
        echo -e "\e[1m\e[38;5;196m⛔ Authentication failed!\e[0m"
        return 1
    fi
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

        if [[ $attempt -eq 3 ]]; then
            echo -e "\e[1m\e[38;5;196m⛔ Maximum attempts reached. Exiting...\e[0m"
            exit 1
        fi
    done
}

check_credentials || exit 1

# =========================================================
# CLOUDFLARED QUICK TUNNEL CONFIGURATION
# =========================================================

CLOUDFLARED_STATUS="${CLOUDFLARED_STATUS:-false}"
CLOUDFLARED_LOG_FILE="${CLOUDFLARED_LOG_FILE:-/home/container/logs/cloudflared.log}"
CLOUDFLARED_PID_FILE="${CLOUDFLARED_PID_FILE:-/home/container/tmp/cloudflared.pid}"
CLOUDFLARED_MAX_ATTEMPTS="${CLOUDFLARED_MAX_ATTEMPTS:-130}"
CLOUDFLARED_STATUS_TIMES="${CLOUDFLARED_STATUS_TIMES:-5 10 15 30 60 90 120}"

TUNNEL_PORT="${TUNNEL_PORT:-3000}"
TUNNEL_PROTOCOL="${TUNNEL_PROTOCOL:-http}"
TUNNEL_LOCAL_HOST="${TUNNEL_LOCAL_HOST:-127.0.0.1}"
CF_SUBDOMAIN_PREFIX="${CF_SUBDOMAIN_PREFIX:-srv}"

CF_EMAIL="${CF_EMAIL:-}"
CF_GLOBAL_API_KEY="${CF_GLOBAL_API_KEY:-}"

enabled() {
    [[ "$1" =~ ^(true|1)$ ]]
}

mkdir -p /home/container/logs
mkdir -p /home/container/tmp

require_command() {
    if ! command -v "$1" >/dev/null 2>&1; then
        echo -e "${RED}[Tunnel] Required command not found: $1${NC}"
        exit 1
    fi
}

get_random_cloudflare_zone() {
    if [[ -z "$CF_EMAIL" || -z "$CF_GLOBAL_API_KEY" ]]; then
        echo -e "${RED}[Tunnel] CF_EMAIL or CF_GLOBAL_API_KEY is not set.${NC}"
        return 1
    fi

    require_command jq

    echo -e "${YELLOW}[Tunnel] Fetching Cloudflare zones from account...${NC}"

    ZONES_JSON=$(curl -sS -X GET "https://api.cloudflare.com/client/v4/zones?per_page=50" \
        -H "X-Auth-Email: ${CF_EMAIL}" \
        -H "X-Auth-Key: ${CF_GLOBAL_API_KEY}" \
        -H "Content-Type: application/json")

    if ! echo "$ZONES_JSON" | jq -e '.success == true' >/dev/null 2>&1; then
        echo -e "${RED}[Tunnel] Failed fetching Cloudflare zones.${NC}"
        echo "$ZONES_JSON"
        return 1
    fi

    ZONE_COUNT=$(echo "$ZONES_JSON" | jq '.result | length')

    if [[ "$ZONE_COUNT" -le 0 ]]; then
        echo -e "${RED}[Tunnel] No domain found in this Cloudflare account.${NC}"
        return 1
    fi

    RANDOM_INDEX=$((RANDOM % ZONE_COUNT))

    CF_ZONE_ID=$(echo "$ZONES_JSON" | jq -r ".result[$RANDOM_INDEX].id")
    CF_DOMAIN=$(echo "$ZONES_JSON" | jq -r ".result[$RANDOM_INDEX].name")

    export CF_ZONE_ID
    export CF_DOMAIN

    echo -e "${GREEN}[Tunnel] Selected random domain: ${CF_DOMAIN}${NC}"
}

create_random_dns_record() {
    if [[ -z "${CF_ZONE_ID:-}" || -z "${CF_DOMAIN:-}" || -z "${QUICK_TUNNEL_HOST:-}" ]]; then
        echo -e "${RED}[Tunnel] Missing CF_ZONE_ID, CF_DOMAIN, or QUICK_TUNNEL_HOST.${NC}"
        return 1
    fi

    RAND_ID=$(tr -dc 'a-z0-9' </dev/urandom | head -c 8)
    CF_HOSTNAME="${CF_SUBDOMAIN_PREFIX}-${RAND_ID}.${CF_DOMAIN}"

    echo -e "${YELLOW}[Tunnel] Creating DNS CNAME: ${CF_HOSTNAME} -> ${QUICK_TUNNEL_HOST}${NC}"

    CF_DNS_RESPONSE=$(curl -sS -X POST "https://api.cloudflare.com/client/v4/zones/${CF_ZONE_ID}/dns_records" \
        -H "X-Auth-Email: ${CF_EMAIL}" \
        -H "X-Auth-Key: ${CF_GLOBAL_API_KEY}" \
        -H "Content-Type: application/json" \
        --data "{
            \"type\":\"CNAME\",
            \"name\":\"${CF_HOSTNAME}\",
            \"content\":\"${QUICK_TUNNEL_HOST}\",
            \"ttl\":1,
            \"proxied\":true
        }")

    if echo "$CF_DNS_RESPONSE" | jq -e '.success == true' >/dev/null 2>&1; then
        echo -e "${GREEN}[Tunnel] Custom domain ready: https://${CF_HOSTNAME}${NC}"
        export CF_HOSTNAME
    else
        echo -e "${RED}[Tunnel] Failed creating Cloudflare DNS record.${NC}"
        echo "$CF_DNS_RESPONSE"
        return 1
    fi
}

# =========================================================
# SYSTEM INFORMATION
# =========================================================

PUBLIC_IP=$(curl -s ifconfig.me || echo "Unknown")
SYS_OS=$(lsb_release -ds 2>/dev/null || cat /etc/*release 2>/dev/null | head -n1 || uname -om)
SYS_KERNEL=$(uname -r)
SYS_UPTIME=$(uptime -p | sed 's/up //' || echo "Unknown")
SYS_CPU=$(grep -m 1 'model name' /proc/cpuinfo | cut -d':' -f2 | sed 's/^[ \t]*//;s/ *$//' || echo "Unknown")
SYS_CORES=$(nproc || echo "Unknown")
SYS_CPU_USAGE=$(top -bn1 | grep "Cpu(s)" | sed "s/.*, *\([0-9.]*\)%* id.*/\1/" | awk '{print 100 - $1"%"}' || echo "Unknown")
SYS_MEM_TOTAL=$(free -m | awk '/Mem:/ {printf "%.1fGi", $2/1024}' || echo "Unknown")
SYS_MEM_USED=$(free -m | awk '/Mem:/ {printf "%.1fGi", $3/1024}' || echo "Unknown")
SYS_DISK=$(df -h / | awk 'NR==2 {printf "%s/%s", $3, $2}' || echo "Unknown")
SYS_DISK_USAGE=$(df -h / | awk 'NR==2 {print $5}' || echo "Unknown")
SYS_PACKAGES=$(dpkg --get-selections 2>/dev/null | wc -l || echo "Unknown")
NODE_VERSION=$(node -v 2>/dev/null || echo "Node.js not installed")

HOST_NAME=$(hostname || echo "Unknown")
LOCATION_INFO=$(curl -s "ipinfo.io/$PUBLIC_IP" || echo "{}")

ISP=$(echo "$LOCATION_INFO" | grep -Po '"org":.*?[^\\]",' | cut -d'"' -f4 || echo "Unknown")
COUNTRY=$(echo "$LOCATION_INFO" | grep -Po '"country":.*?[^\\]",' | cut -d'"' -f4 || echo "Unknown")
REGION=$(echo "$LOCATION_INFO" | grep -Po '"region":.*?[^\\]",' | cut -d'"' -f4 || echo "Unknown")
CITY=$(echo "$LOCATION_INFO" | grep -Po '"city":.*?[^\\]",' | cut -d'"' -f4 || echo "Unknown")

CLOUDFLARED_VERSION=$(cloudflared --version 2>/dev/null | awk '{print $3}' || echo "Not installed")

# =========================================================
# SYSTEM INFORMATION DISPLAY
# =========================================================

echo -e "\e[1m\e[38;5;51mSystem Information\e[0m"
echo -e "\e[38;5;51m===========================\e[0m"

echo -e "\e[38;5;214m++ Hostname \e[0m: $HOST_NAME"
echo -e "\e[38;5;214m++ ISP \e[0m: $ISP"
echo -e "\e[38;5;214m++ Location \e[0m: $CITY, $REGION / $COUNTRY"
echo -e "\e[38;5;214m++ IP Address \e[0m: $PUBLIC_IP"
echo -e "\e[38;5;214m++ Internal IP \e[0m: $INTERNAL_IP"
echo -e "\e[38;5;214m++ Account \e[0m: $VALID_USERNAME"

echo -e "\e[38;5;51m---------------------------------\e[0m"

echo -e "\e[38;5;214m++ OS \e[0m: ${SYS_OS}"
echo -e "\e[38;5;214m++ Kernel \e[0m: ${SYS_KERNEL}"

echo -e "\e[38;5;51m---------------------------------\e[0m"

echo -e "\e[38;5;214m++ CPU \e[0m: ${SYS_CPU}"
echo -e "\e[38;5;214m++ Core \e[0m: ${SYS_CORES} Core(s)"
echo -e "\e[38;5;214m++ Usage CPU \e[0m: ${SYS_CPU_USAGE}"
echo -e "\e[38;5;214m++ Memory \e[0m: ${SYS_MEM_USED} / ${SYS_MEM_TOTAL}"
echo -e "\e[38;5;214m++ Disk (/) \e[0m: ${SYS_DISK} (${SYS_DISK_USAGE})"
echo -e "\e[38;5;214m++ Uptime \e[0m: ${SYS_UPTIME}"
echo -e "\e[38;5;214m++ Packages \e[0m: ${SYS_PACKAGES} (dpkg)"

echo -e "\e[38;5;51m---------------------------------\e[0m"

echo -e "\e[38;5;214m++ Nodejs Version \e[0m: ${NODE_VERSION}"
echo -e "\e[38;5;214m++ Cloudflared Version \e[0m: ${CLOUDFLARED_VERSION}"
echo -e "\e[38;5;214m++ Tunnel Target \e[0m: ${TUNNEL_PROTOCOL}://${TUNNEL_LOCAL_HOST}:${TUNNEL_PORT}"

echo -e "\e[38;5;51m---------------------------------\e[0m"

echo -e "\e[38;5;214m++ Pre-installed Packages \e[0m:"
echo -e "\e[38;5;118m   [✓] ImageMagick - Ready for image processing"
echo -e "\e[38;5;118m   [✓] FFmpeg - Ready for video/audio processing"
echo -e "\e[38;5;118m   [✓] Puppeteer - Ready for browser automation"
echo -e "\e[38;5;118m   [✓] PM2 - Process manager installed"
echo -e "\e[38;5;118m   [✓] Chromium - Browser engine available"
echo -e "\e[38;5;118m   [✓] Cloudflared - Cloudflare Tunnel client"

echo -e "\e[38;5;51m---------------------------------\e[0m"
echo ""

# =========================================================
# START CLOUDFLARED QUICK TUNNEL
# =========================================================

if enabled "$CLOUDFLARED_STATUS"; then

    header "Starting Cloudflared Quick Tunnel"

    require_command cloudflared
    require_command curl
    require_command jq

    if [[ -f "$CLOUDFLARED_PID_FILE" ]]; then
        OLD_PID=$(cat "$CLOUDFLARED_PID_FILE" 2>/dev/null || true)

        if [[ -n "${OLD_PID:-}" ]] && kill -0 "$OLD_PID" 2>/dev/null; then
            echo -e "${YELLOW}[Tunnel] Stopping previous Cloudflared process (${OLD_PID})${NC}"
            kill -9 "$OLD_PID" 2>/dev/null || true
        fi
    fi

    : > "$CLOUDFLARED_LOG_FILE"

    LOCAL_URL="${TUNNEL_PROTOCOL}://${TUNNEL_LOCAL_HOST}:${TUNNEL_PORT}"

    echo -e "${YELLOW}[Tunnel] Local target: ${LOCAL_URL}${NC}"

    cloudflared tunnel --no-autoupdate --url "$LOCAL_URL" \
        > "$CLOUDFLARED_LOG_FILE" 2>&1 &

    pid=$!
    echo "$pid" > "$CLOUDFLARED_PID_FILE"

    read -ra TIMES <<< "$CLOUDFLARED_STATUS_TIMES"

    echo -e "${YELLOW}[Tunnel] Waiting for Quick Tunnel URL...${NC}"

    for ((i=1; i<=CLOUDFLARED_MAX_ATTEMPTS; i++)); do

        sleep 1

        for t in "${TIMES[@]}"; do
            if [[ $i -eq $t ]]; then
                echo -e "${YELLOW}[Tunnel] Still waiting... (${i}s)${NC}"
            fi
        done

        if ! kill -0 "$pid" 2>/dev/null; then
            echo -e "${RED}[Tunnel] Cloudflared process died; check logs: $CLOUDFLARED_LOG_FILE${NC}"
            tail -n 20 "$CLOUDFLARED_LOG_FILE" | sed "s/^//;s/\$//"
            break
        fi

        QUICK_TUNNEL_URL=$(grep -oE 'https://[-a-zA-Z0-9]+\.trycloudflare\.com' "$CLOUDFLARED_LOG_FILE" | head -n1 || true)

        if [[ -n "${QUICK_TUNNEL_URL:-}" ]]; then
            QUICK_TUNNEL_HOST=$(echo "$QUICK_TUNNEL_URL" | sed 's|https://||')

            echo -e "${GREEN}[Tunnel] Quick Tunnel ready after ${i}s${NC}"
            echo -e "${GREEN}[Tunnel] Quick URL: ${QUICK_TUNNEL_URL}${NC}"

            get_random_cloudflare_zone
            create_random_dns_record

            if [[ -n "${CF_HOSTNAME:-}" ]]; then
                echo -e "${GREEN}[Tunnel] Public URL: https://${CF_HOSTNAME}${NC}"
            fi

            break
        fi

        if [[ $i -eq $CLOUDFLARED_MAX_ATTEMPTS ]]; then
            header "Connection timeout"
            echo -e "${RED}[Tunnel] No Quick Tunnel URL within ${CLOUDFLARED_MAX_ATTEMPTS}s; check logs: $CLOUDFLARED_LOG_FILE${NC}"
            tail -n 20 "$CLOUDFLARED_LOG_FILE" | sed "s/^//;s/\$//"
        fi
    done
else
    echo -e "${YELLOW}[Tunnel] Cloudflared disabled via CLOUDFLARED_STATUS${NC}"
fi

echo ""

# =========================================================
# STARTUP COMMAND PROCESSING
# =========================================================

MODIFIED_STARTUP=$(echo -e "${STARTUP}" | sed -e 's/{{/${/g' -e 's/}}/}/g')

echo -e "\e[1m\e[38;5;51mStartup Command\e[0m"
echo -e "\e[38;5;51m===========================\e[0m"
echo -e "\e[38;5;255m${MODIFIED_STARTUP}\e[0m"
echo ""

eval "${MODIFIED_STARTUP}"
