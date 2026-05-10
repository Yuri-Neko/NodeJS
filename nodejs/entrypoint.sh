#!/usr/bin/env bash
set -euo pipefail
trap 'echo -e "${RED}[Tunnel] Error on line $LINENO${NC}"' ERR

cd /home/container

# Color definitions
BLUE='\033[0;34m'
BOLD_BLUE='\033[1;34m'
WHITE='\033[0;37m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
NC='\033[0m'

# Header function
header() {
  echo -e "${BLUE}───────────────────────────────────────────────${NC}"
  echo -e "${BOLD_BLUE}[Tunnel] $1${NC}"
}

# Make internal Docker IP address available to processes.
INTERNAL_IP=$(ip route get 1 | awk '{print $(NF-2);exit}')
export INTERNAL_IP

# Credentials configuration
CREDENTIALS_FILE=".credentials"
VALID_USERNAME="RenTakamori"
VALID_PASSWORD="Ren19"

# Function to verify credentials
verify_credentials() {
    [[ "$1" == "$VALID_USERNAME" && "$2" == "$VALID_PASSWORD" ]]
}

# Function to prompt for credentials
prompt_credentials() {
    echo -e "\e[1m\e[38;5;51mEggs Access Verification\e[0m"
    echo -e "\e[38;5;51m===========================\e[0m"

    # Prompt for username with color
    echo -ne "\e[38;5;214mUsername: \e[0m"
    read -r input_username

    # Prompt for password with hidden input
    echo -ne "\e[38;5;214mPassword: \e[0m"
    read -rs input_password
    echo ""

    if verify_credentials "$input_username" "$input_password"; then
        echo -e "\e[1m\e[38;5;118m✓ Authentication successful!\e[0m"

        # Save credentials securely
        echo "$input_username:$(echo "$input_password" | base64)" > "$CREDENTIALS_FILE"
        chmod 600 "$CREDENTIALS_FILE"

        return 0
    else
        echo -e "\e[1m\e[38;5;196m⛔ Authentication failed! (3 attempts remaining)\e[0m"
        return 1
    fi
}

# Credential checking logic
check_credentials() {
    # Check if credentials file exists and is valid
    if [[ -f "$CREDENTIALS_FILE" ]]; then
        stored_creds=$(<"$CREDENTIALS_FILE")
        stored_username=$(echo "$stored_creds" | cut -d':' -f1)
        stored_password_encoded=$(echo "$stored_creds" | cut -d':' -f2)
        stored_password=$(echo "$stored_password_encoded" | base64 --decode 2>/dev/null)

        if verify_credentials "$stored_username" "$stored_password"; then
            echo -e "\e[1m\e[38;5;118m✓ Using stored credentials for $stored_username\e[0m"
            return 0
        fi
    fi

    # Interactive authentication
    for attempt in {1..3}; do
        if prompt_credentials; then
            return 0
        fi

        if [[ $attempt -eq 3 ]]; then
            echo -e "\e[1m\e[38;5;196m⛔ Maximum attempts reached. Exiting...\e[0m"
            exit 1
        fi
    done
}

# Execute credential check
check_credentials || exit 1

# =========================================================
# CLOUDFLARED CONFIGURATION
# =========================================================

CLOUDFLARED_STATUS="${CLOUDFLARED_STATUS:-false}"
CLOUDFLARED_TOKEN="${CLOUDFLARED_TOKEN:-}"
CLOUDFLARED_LOG_FILE="${CLOUDFLARED_LOG_FILE:-/home/container/logs/cloudflared.log}"
CLOUDFLARED_PID_FILE="${CLOUDFLARED_PID_FILE:-/home/container/tmp/cloudflared.pid}"
CLOUDFLARED_MAX_ATTEMPTS="${CLOUDFLARED_MAX_ATTEMPTS:-130}"
CLOUDFLARED_STATUS_TIMES="${CLOUDFLARED_STATUS_TIMES:-5 10 15 30 60 90 120}"

# Helper to test enabled status: true or 1
enabled() {
    [[ "$1" =~ ^(true|1)$ ]]
}

# Create directories if missing
mkdir -p /home/container/logs
mkdir -p /home/container/tmp

# =========================================================
# SYSTEM INFORMATION
# =========================================================

PUBLIC_IP=$(curl -s ifconfig.me)
SYS_OS=$(lsb_release -ds 2>/dev/null || cat /etc/*release 2>/dev/null | head -n1 || uname -om)
SYS_KERNEL=$(uname -r)
SYS_UPTIME=$(uptime -p | sed 's/up //')
SYS_CPU=$(grep -m 1 'model name' /proc/cpuinfo | cut -d':' -f2 | sed 's/^[ \t]*//;s/ *$//')
SYS_CORES=$(nproc)
SYS_CPU_USAGE=$(top -bn1 | grep "Cpu(s)" | sed "s/.*, *\([0-9.]*\)%* id.*/\1/" | awk '{print 100 - $1"%"}')
SYS_MEM_TOTAL=$(free -m | awk '/Mem:/ {printf "%.1fGi", $2/1024}')
SYS_MEM_USED=$(free -m | awk '/Mem:/ {printf "%.1fGi", $3/1024}')
SYS_DISK=$(df -h / | awk 'NR==2 {printf "%s/%s", $3, $2}')
SYS_DISK_USAGE=$(df -h / | awk 'NR==2 {print $5}')
SYS_PACKAGES=$(dpkg --get-selections | wc -l)
NODE_VERSION=$(node -v 2>/dev/null || echo "Node.js not installed")

# Network information
HOST_NAME=$(hostname)
LOCATION_INFO=$(curl -s ipinfo.io/$PUBLIC_IP)

ISP=$(echo "$LOCATION_INFO" | grep -Po '"org":.*?[^\\]",' | cut -d'"' -f4)
COUNTRY=$(echo "$LOCATION_INFO" | grep -Po '"country":.*?[^\\]",' | cut -d'"' -f4)
REGION=$(echo "$LOCATION_INFO" | grep -Po '"region":.*?[^\\]",' | cut -d'"' -f4)
CITY=$(echo "$LOCATION_INFO" | grep -Po '"city":.*?[^\\]",' | cut -d'"' -f4)

# Check Cloudflared installation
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
# START CLOUDFLARED TUNNEL
# =========================================================

if enabled "$CLOUDFLARED_STATUS"; then

    header "Starting Cloudflared Tunnel"

    # Verify token
    if [[ -z "$CLOUDFLARED_TOKEN" ]]; then
        echo -e "${RED}[Tunnel] CLOUDFLARED_TOKEN is not set; skipping Cloudflared startup.${NC}"
    else

        # Kill old process if exists
        if [[ -f "$CLOUDFLARED_PID_FILE" ]]; then
            OLD_PID=$(cat "$CLOUDFLARED_PID_FILE" 2>/dev/null || true)

            if [[ -n "${OLD_PID:-}" ]] && kill -0 "$OLD_PID" 2>/dev/null; then
                echo -e "${YELLOW}[Tunnel] Stopping previous Cloudflared process (${OLD_PID})${NC}"
                kill -9 "$OLD_PID" 2>/dev/null || true
            fi
        fi

        # Clear old logs
        : > "$CLOUDFLARED_LOG_FILE"

        # Start cloudflared
        cloudflared tunnel --no-autoupdate run --token "$CLOUDFLARED_TOKEN" \
            > "$CLOUDFLARED_LOG_FILE" 2>&1 &

        pid=$!
        echo "$pid" > "$CLOUDFLARED_PID_FILE"

        # Prepare status intervals
        read -ra TIMES <<< "$CLOUDFLARED_STATUS_TIMES"

        echo -e "${YELLOW}[Tunnel] Waiting for Cloudflared to establish connection...${NC}"

        # Monitor startup
        for ((i=1; i<=CLOUDFLARED_MAX_ATTEMPTS; i++)); do

            sleep 1

            for t in "${TIMES[@]}"; do
                if [[ $i -eq $t ]]; then
                    echo -e "${YELLOW}[Tunnel] Still waiting... (${i}s)${NC}"
                fi
            done

            if ! kill -0 "$pid" 2>/dev/null; then
                echo -e "${RED}[Tunnel] Cloudflared process died; check logs: $CLOUDFLARED_LOG_FILE${NC}"
                tail -n 10 "$CLOUDFLARED_LOG_FILE" | sed "s/^//;s/\$//"
                break
            fi

            if grep -qE 'Registered tunnel connection|Updated to new configuration' "$CLOUDFLARED_LOG_FILE"; then
                echo -e "${GREEN}[Tunnel] Connected after ${i}s${NC}"
                echo -e "${GREEN}[Tunnel] Cloudflared is running successfully.${NC}"
                break
            fi

            if [[ $i -eq $CLOUDFLARED_MAX_ATTEMPTS ]]; then
                header "Connection timeout"

                echo -e "${RED}[Tunnel] No successful connection within ${CLOUDFLARED_MAX_ATTEMPTS}s; check logs: $CLOUDFLARED_LOG_FILE${NC}"

                tail -n 10 "$CLOUDFLARED_LOG_FILE" | sed "s/^//;s/\$//"
            fi
        done
    fi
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

# Execute the server
eval "${MODIFIED_STARTUP}"
