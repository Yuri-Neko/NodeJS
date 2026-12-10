#!/usr/bin/env bash

set -Eeuo pipefail

# Ensure UTF-8 character counting for crisp Unicode box alignment
if locale -a 2>/dev/null | grep -iqE '^C\.utf-?8$'; then
    export LC_ALL=C.UTF-8
    export LANG=C.UTF-8
fi

# =========================================================
# ANSI TRUECOLOR & PITCH-BLACK CANVAS (Pterodactyl xterm.js)
# =========================================================

RESET=$'\033[0m'
BOLD=$'\033[1m'
UNDERLINE=$'\033[4m'

# Pitch-black canvas background (pure black #000000, universal 256/truecolor)
BG_BLK=$'\033[48;5;16m'
# Reset foreground/styles while preserving pitch-black background
R="${RESET}${BG_BLK}"

rgb_fg() { printf '\033[38;2;%sm' "$1"; }
rgb_bg() { printf '\033[48;2;%sm' "$1"; }

FG_WHITE=$(rgb_fg "248;250;252")
FG_MUTED=$(rgb_fg "166;173;200")
FG_DIM=$(rgb_fg "108;112;134")
FG_GREEN=$(rgb_fg "74;222;128")
FG_YELLOW=$(rgb_fg "250;204;21")
FG_ORANGE=$(rgb_fg "251;146;60")
FG_RED=$(rgb_fg "248;113;113")
FG_RED_SOFT=$(rgb_fg "252;165;165")
FG_EMPTY_BAR=$(rgb_fg "96;94;124")

trap 'printf "%s✖ [Entrypoint] Error on line %s%s\n" "${FG_RED}" "${LINENO}" "${RESET}"' ERR

cd /home/container 2>/dev/null || true

# =========================================================
# BASIC VARIABLES & TUNNEL CONFIG
# =========================================================

INTERNAL_IP=$(ip route get 1 2>/dev/null | awk '{print $(NF-2); exit}' || true)
INTERNAL_IP="${INTERNAL_IP:-127.0.0.1}"
export INTERNAL_IP

export CARGO_HOME="${CARGO_HOME:-/home/container/.cargo}"
export PATH="${CARGO_HOME}/bin:/usr/local/cargo/bin:${PATH}"

CLOUDFLARED_STATUS="${CLOUDFLARED_STATUS:-false}"
CLOUDFLARED_LOG_FILE="${CLOUDFLARED_LOG_FILE:-/home/container/logs/cloudflared.log}"
CLOUDFLARED_PID_FILE="${CLOUDFLARED_PID_FILE:-/home/container/tmp/cloudflared.pid}"
CLOUDFLARED_MAX_ATTEMPTS="${CLOUDFLARED_MAX_ATTEMPTS:-120}"
TUNNEL_PORT="${TUNNEL_PORT:-${SERVER_PORT:-8080}}"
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

# High School DxD Theme Mode:
#   auto   = rotate character theme on every restart (default)
#   random = random character excluding previous restart
#   rias | boosted | akeno | koneko = pin a specific character theme
DXD_THEME="${DXD_THEME:-auto}"
DXD_THEME_STATE_FILE="${DXD_THEME_STATE_FILE:-/home/container/tmp/.dxd_last_theme}"
DXD_THEMES=("rias" "boosted" "akeno" "koneko")

enabled() {
    case "${1:-}" in
        true|TRUE|True|1|yes|YES|on|ON) return 0 ;;
        *) return 1 ;;
    esac
}

mkdir -p "$(dirname "$CLOUDFLARED_LOG_FILE")" "$(dirname "$CLOUDFLARED_PID_FILE")" /home/container/.cloudflared "${CARGO_HOME}" 2>/dev/null || true

require_command() {
    if ! command -v "$1" >/dev/null 2>&1; then
        CF_ERROR_MSG="Required command not found: $1"
        return 1
    fi
    return 0
}

# =========================================================
# HIGH SCHOOL DXD AUTO-ROTATING CHARACTER THEMES
# =========================================================

ACTIVE_THEME="rias"
select_dxd_theme() {
    local req="${DXD_THEME,,}"
    case "$req" in
        rias|boosted|akeno|koneko)
            ACTIVE_THEME="$req"
            return 0
            ;;
    esac

    local last=""
    if [[ -f "$DXD_THEME_STATE_FILE" ]]; then
        last=$(tr -d '[:space:]' < "$DXD_THEME_STATE_FILE" 2>/dev/null || true)
    fi

    if [[ "$req" == "random" ]]; then
        local candidates=() t
        for t in "${DXD_THEMES[@]}"; do
            [[ "$t" != "$last" ]] && candidates+=("$t")
        done
        ACTIVE_THEME="${candidates[$(( RANDOM % ${#candidates[@]} ))]}"
    else
        local next_idx=-1 i
        for (( i = 0; i < ${#DXD_THEMES[@]}; i++ )); do
            if [[ "${DXD_THEMES[$i]}" == "$last" ]]; then
                next_idx=$(( (i + 1) % ${#DXD_THEMES[@]} ))
                break
            fi
        done
        if (( next_idx < 0 )); then
            next_idx=$(( RANDOM % ${#DXD_THEMES[@]} ))
        fi
        ACTIVE_THEME="${DXD_THEMES[$next_idx]}"
    fi

    printf '%s\n' "$ACTIVE_THEME" > "$DXD_THEME_STATE_FILE" 2>/dev/null || true
}

declare -A SP_COL=()
T_FACTION=""
T_CAPTION=""
T_START_LABEL=""
T_GRAD0="" T_GRAD1="" T_GRAD2="" T_GRAD3="" T_GRAD4="" T_GRAD5=""
T_PRIMARY="" T_SECONDARY="" T_JEWEL="" T_NET=""
T_BORDER="" T_BORDER_SOFT="" T_START_BADGE=""

load_dxd_theme() {
    case "$ACTIVE_THEME" in
        boosted)
            T_FACTION="SEKIRYUUTEI · BOOSTED"
            T_CAPTION="◆ Boosted Gear ◆"
            T_START_LABEL=" ◆ BOOST! "
            T_GRAD0=$(rgb_fg "220;38;38")
            T_GRAD1=$(rgb_fg "239;68;68")
            T_GRAD2=$(rgb_fg "249;115;22")
            T_GRAD3=$(rgb_fg "250;204;21")
            T_GRAD4=$(rgb_fg "34;197;94")
            T_GRAD5=$(rgb_fg "52;211;153")
            T_PRIMARY=$(rgb_fg "239;68;68")
            T_SECONDARY=$(rgb_fg "52;211;153")
            T_JEWEL=$(rgb_fg "34;197;94")
            T_NET=$(rgb_fg "251;191;36")
            T_BORDER=$(rgb_fg "168;32;32")
            T_BORDER_SOFT=$(rgb_fg "105;42;42")
            T_START_BADGE="$(rgb_bg "34;197;94")$(rgb_fg "5;46;22")${BOLD}"
            SP_COL=(
                [D]="127;17;17" [R]="220;38;38"  [r]="248;69;69"  [H]="252;165;165"
                [S]="255;224;200" [s]="236;188;164" [B]="255;148;168" [M]="218;114;130"
                [K]="28;25;23"  [k]="68;64;60"   [E]="21;128;61"  [e]="74;222;128"
                [W]="255;255;255" [w]="226;232;240" [G]="250;204;21" [V]="20;83;45" [v]="34;197;94"
            )
            ;;
        akeno)
            T_FACTION="PRIESTESS OF THUNDER"
            T_CAPTION="✧ Akeno Himejima ✧"
            T_START_LABEL=" ✧ ARA~ "
            T_GRAD0=$(rgb_fg "124;58;237")
            T_GRAD1=$(rgb_fg "147;51;234")
            T_GRAD2=$(rgb_fg "168;85;247")
            T_GRAD3=$(rgb_fg "192;132;252")
            T_GRAD4=$(rgb_fg "251;191;36")
            T_GRAD5=$(rgb_fg "253;224;71")
            T_PRIMARY=$(rgb_fg "192;132;252")
            T_SECONDARY=$(rgb_fg "253;224;71")
            T_JEWEL=$(rgb_fg "250;204;21")
            T_NET=$(rgb_fg "56;189;248")
            T_BORDER=$(rgb_fg "126;34;206")
            T_BORDER_SOFT=$(rgb_fg "88;44;130")
            T_START_BADGE="$(rgb_bg "250;204;21")$(rgb_fg "30;16;56")${BOLD}"
            SP_COL=(
                [D]="34;18;64"  [R]="58;33;102"  [r]="88;52;148"  [H]="168;132;232"
                [S]="255;224;200" [s]="236;188;164" [B]="255;148;168" [M]="218;114;130"
                [K]="26;20;38"  [k]="58;44;76"   [E]="126;34;206" [e]="216;180;254"
                [W]="255;255;255" [w]="220;224;238" [G]="253;224;71" [V]="76;29;149" [v]="168;85;247"
            )
            ;;
        koneko)
            T_FACTION="WHITE DRAGON · NEKO"
            T_CAPTION="❖ Koneko Toujou ❖"
            T_START_LABEL=" ❖ DIVIDE "
            T_GRAD0=$(rgb_fg "226;232;240")
            T_GRAD1=$(rgb_fg "203;213;225")
            T_GRAD2=$(rgb_fg "125;211;252")
            T_GRAD3=$(rgb_fg "56;189;248")
            T_GRAD4=$(rgb_fg "129;140;248")
            T_GRAD5=$(rgb_fg "165;180;252")
            T_PRIMARY=$(rgb_fg "125;211;252")
            T_SECONDARY=$(rgb_fg "226;232;240")
            T_JEWEL=$(rgb_fg "56;189;248")
            T_NET=$(rgb_fg "165;180;252")
            T_BORDER=$(rgb_fg "82;102;130")
            T_BORDER_SOFT=$(rgb_fg "58;72;96")
            T_START_BADGE="$(rgb_bg "125;211;252")$(rgb_fg "12;25;44")${BOLD}"
            SP_COL=(
                [D]="100;116;139" [R]="203;213;225" [r]="241;245;249" [H]="255;255;255"
                [S]="255;228;208" [s]="235;192;170" [B]="253;164;175" [M]="218;124;138"
                [K]="30;41;59"  [k]="51;65;85"   [E]="217;119;6"  [e]="252;211;77"
                [W]="255;255;255" [w]="226;232;240" [G]="56;189;248" [V]="30;58;138" [v]="96;165;250"
            )
            ;;
        *)
            ACTIVE_THEME="rias"
            T_FACTION="HOUSE OF GREMORY"
            T_CAPTION="✦ Rias Gremory ✦"
            T_START_LABEL=" ✦ BOOST! "
            T_GRAD0=$(rgb_fg "220;38;38")
            T_GRAD1=$(rgb_fg "239;68;68")
            T_GRAD2=$(rgb_fg "244;63;94")
            T_GRAD3=$(rgb_fg "251;113;133")
            T_GRAD4=$(rgb_fg "251;191;36")
            T_GRAD5=$(rgb_fg "245;158;11")
            T_PRIMARY=$(rgb_fg "244;63;94")
            T_SECONDARY=$(rgb_fg "251;191;36")
            T_JEWEL=$(rgb_fg "52;211;153")
            T_NET=$(rgb_fg "56;189;248")
            T_BORDER=$(rgb_fg "168;24;64")
            T_BORDER_SOFT=$(rgb_fg "110;36;60")
            T_START_BADGE="$(rgb_bg "225;29;72")$(rgb_fg "255;255;255")${BOLD}"
            SP_COL=(
                [D]="110;14;34" [R]="190;22;50"  [r]="234;52;82"  [H]="255;140;165"
                [S]="255;224;200" [s]="236;188;164" [B]="255;148;168" [M]="218;114;130"
                [K]="26;20;38"  [k]="58;44;76"   [E]="14;142;152" [e]="80;232;226"
                [W]="255;255;255" [w]="220;224;238" [G]="250;204;21" [V]="76;24;58" [v]="148;38;84"
            )
            ;;
    esac
}

# =========================================================
# CHIBI ANIME PORTRAIT (26x24 HALF-BLOCK PIXEL ART -> 12 LINES)
# =========================================================

CHIBI_GRID=(
    ".............rr..........."
    "............rD............"
    "........DRrrrrrrRD........"
    "......DRrrrrrrrrrrRD......"
    ".....DRrHHrHrrHrHHrRD....."
    "....DRrrrrrrrrrrrrrrRD...."
    "....DRrrRrrrrrrrrRrrRD...."
    "...DRrrRrDRrrrrRDrRrrRD..."
    "...DRrRrsSrrSSrrSsrRrRD..."
    "...DRrRSSSSSSSSSSSSRrRD..."
    ".v.DRrRSSKKSSSSKKSSRrRD.v."
    "vV.DRrRSSWESSSSWESSRrRD.Vv"
    "VVvDRrRSSeeSSSSeeSSRrRDvVV"
    ".VVDRrRSBSSSSSSSSBSRrRDVV."
    "..vDRrR.SsSSMMSSsS.RrRDv.."
    "...DRrrR..sSSSSs..RrrRD..."
    "...DRrrrR.WWSsWW.RrrrRD..."
    "...DRrrrRKWWrrWWKRrrrRD..."
    "...DRrrrRKKrrrrKKRrrrRD..."
    "...DRrrRDkKWrrWKkDRrrRD..."
    "...DRrrD.kWWGGWWk.DrrRD..."
    "....DRD..wWWWWWWw..DRD...."
    "....DD...wWWWWWWw...DD...."
    ".........................."
)

CHIBI_LINES=()
build_chibi_sprite() {
    CHIBI_LINES=()
    local y x top_row bot_row tc bc line prev_key key
    for (( y = 0; y < 24; y += 2 )); do
        top_row="${CHIBI_GRID[$y]}"
        bot_row="${CHIBI_GRID[$((y + 1))]}"
        line=""
        prev_key=""
        for (( x = 0; x < 26; x++ )); do
            tc="${top_row:$x:1}"
            bc="${bot_row:$x:1}"
            if [[ "$tc" == "." && "$bc" == "." ]]; then
                key="BLK"
                if [[ "$key" != "$prev_key" ]]; then
                    line+="${R}"
                    prev_key="$key"
                fi
                line+=" "
            elif [[ "$tc" != "." && "$bc" == "." ]]; then
                key="T:${tc}"
                if [[ "$key" != "$prev_key" ]]; then
                    line+="${BG_BLK}"$'\033'"[38;2;${SP_COL[$tc]}m"
                    prev_key="$key"
                fi
                line+="▀"
            elif [[ "$tc" == "." && "$bc" != "." ]]; then
                key="B:${bc}"
                if [[ "$key" != "$prev_key" ]]; then
                    line+="${BG_BLK}"$'\033'"[38;2;${SP_COL[$bc]}m"
                    prev_key="$key"
                fi
                line+="▄"
            elif [[ "$tc" == "$bc" ]]; then
                key="F:${tc}"
                if [[ "$key" != "$prev_key" ]]; then
                    line+="${BG_BLK}"$'\033'"[38;2;${SP_COL[$tc]}m"
                    prev_key="$key"
                fi
                line+="█"
            else
                key="TB:${tc}:${bc}"
                if [[ "$key" != "$prev_key" ]]; then
                    line+=$'\033'"[38;2;${SP_COL[$tc]};48;2;${SP_COL[$bc]}m"
                    prev_key="$key"
                fi
                line+="▀"
            fi
        done
        CHIBI_LINES+=("${line}${R}")
    done
}

# =========================================================
# UI LAYOUT & BOX ALIGNMENT HELPERS (80-COL PITCH-BLACK CANVAS)
# =========================================================

CANVAS_W=80
BOX_INNER=74
RIGHT_INNER=43
_VLEN=0

calc_vis_len() {
    local s="$1"
    local re=$'\033''\[[0-9;?]*[A-Za-z]'
    while [[ "$s" =~ $re ]]; do
        s="${s//"${BASH_REMATCH[0]}"/}"
    done
    _VLEN=${#s}
}

repeat_str() {
    local ch="$1" n="$2" out="" i
    for (( i = 0; i < n; i++ )); do out+="$ch"; done
    printf '%s' "$out"
}

trunc_str() {
    local s="$1" max="$2"
    if (( ${#s} > max )); then
        if (( max > 1 )); then
            printf '%s…' "${s:0:$((max - 1))}"
        else
            printf '%s' "${s:0:$max}"
        fi
    else
        printf '%s' "$s"
    fi
}

short_host() {
    local h="$1"
    if (( ${#h} > 18 )); then
        printf '%s…%s' "${h:0:8}" "${h: -5}"
    else
        printf '%s' "$h"
    fi
}

print_canvas() {
    local content="$1"
    calc_vis_len "$content"
    local pad=$(( CANVAS_W - _VLEN ))
    local trail=""
    if (( pad > 0 )); then
        trail=$(printf '%*s' "$pad" '')
    fi
    printf '%s%s%s%s\n' "${BG_BLK}" "$content" "${R}${trail}" "${RESET}"
}

print_box_rule() {
    local bd="$1" lch="$2" rch="$3" left_txt="${4:-}" right_txt="${5:-}"
    local left_part="" right_part=""
    local l_len=0 r_len=0
    if [[ -n "$left_txt" ]]; then
        left_part="${bd}─${R} ${left_txt} "
        calc_vis_len "$left_part"
        l_len=$_VLEN
    fi
    if [[ -n "$right_txt" ]]; then
        right_part=" ${right_txt} ${bd}─${R}"
        calc_vis_len "$right_part"
        r_len=$_VLEN
    fi
    local fill_n=$(( BOX_INNER - l_len - r_len ))
    (( fill_n < 1 )) && fill_n=1
    local dashes
    dashes=$(repeat_str "─" "$fill_n")
    print_canvas "  ${bd}${lch}${R}${left_part}${bd}${dashes}${R}${right_part}${bd}${rch}${R}"
}

print_box_row() {
    local bd="$1" inner="$2"
    calc_vis_len "$inner"
    local pad=$(( BOX_INNER - _VLEN ))
    local sp=""
    if (( pad > 0 )); then
        sp=$(printf '%*s' "$pad" '')
    fi
    print_canvas "  ${bd}│${R}${inner}${R}${sp}${bd}│${R}"
}

make_bar() {
    local pct="${1:-0}" width="${2:-16}"
    [[ "$pct" =~ ^[0-9]+$ ]] || pct=0
    (( pct < 0 )) && pct=0
    (( pct > 100 )) && pct=100

    local filled=$(( (pct * width + 50) / 100 ))
    if (( pct > 0 && filled == 0 )); then filled=1; fi
    if (( filled > width )); then filled=$width; fi
    local empty=$(( width - filled ))

    local bar_color="$T_JEWEL"
    if (( pct >= 85 )); then
        bar_color="$FG_RED"
    elif (( pct >= 60 )); then
        bar_color="$FG_YELLOW"
    fi

    local fill_str empty_str
    fill_str=$(repeat_str "▰" "$filled")
    empty_str=$(repeat_str "▱" "$empty")
    printf '%s%s%s%s%s' "$bar_color" "$fill_str" "$FG_EMPTY_BAR" "$empty_str" "$R"
}

pct_color() {
    local pct="${1:-0}"
    [[ "$pct" =~ ^[0-9]+$ ]] || pct=0
    if (( pct >= 85 )); then
        printf '%s' "$FG_RED"
    elif (( pct >= 60 )); then
        printf '%s' "$FG_YELLOW"
    else
        printf '%s' "$FG_GREEN"
    fi
}

# =========================================================
# SYSTEM INFO COLLECTION
# =========================================================

HOST_NAME=$(hostname 2>/dev/null || echo "Unknown")
HOST_SHORT=$(short_host "$HOST_NAME")
SYS_ARCH=$(uname -m 2>/dev/null || echo "unknown")
SYS_KERNEL=$(uname -r 2>/dev/null || echo "Unknown")

SYS_OS_FULL=$(lsb_release -ds 2>/dev/null || (source /etc/os-release 2>/dev/null && echo "${PRETTY_NAME:-Linux}") || uname -om)
SYS_DATE=$(date '+%Y-%m-%d' 2>/dev/null || echo "Unknown")
SYS_CLOCK=$(date '+%H:%M:%S %Z' 2>/dev/null || echo "Unknown")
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

RUST_RAW=$(rustc --version 2>/dev/null | awk '{print $2}' || echo "N/A")
if [[ -n "$RUST_RAW" && "$RUST_RAW" != "N/A" ]]; then
    RUST_VERSION="v${RUST_RAW#v}"
else
    RUST_VERSION="N/A"
fi
CARGO_VERSION=$(cargo --version 2>/dev/null | awk '{print $2}' || echo "N/A")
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

# Auto-detect installed Rust & system tools (fast checks)
TOOLS_LIST=()
if command -v cargo-watch >/dev/null 2>&1; then
    TOOLS_LIST+=("cargo-watch")
fi
if command -v gcc >/dev/null 2>&1; then
    GCC_VER=$(gcc -dumpversion 2>/dev/null | cut -d'.' -f1-2 || true)
    TOOLS_LIST+=("gcc${GCC_VER:+ $GCC_VER}")
fi
if command -v sqlite3 >/dev/null 2>&1; then
    SQLITE_VER=$(sqlite3 --version 2>/dev/null | awk '{print $1}' | cut -d'.' -f1-2 || true)
    TOOLS_LIST+=("sqlite3${SQLITE_VER:+ $SQLITE_VER}")
fi
if command -v openssl >/dev/null 2>&1; then
    SSL_VER=$(openssl version 2>/dev/null | awk '{print $2}' | cut -d'.' -f1-2 || true)
    TOOLS_LIST+=("openssl${SSL_VER:+ $SSL_VER}")
fi
if command -v ffmpeg >/dev/null 2>&1; then
    FFMPEG_VER=$(ffmpeg -version 2>/dev/null | awk 'NR==1 {print $3}' | cut -d'-' -f1 || true)
    TOOLS_LIST+=("ffmpeg${FFMPEG_VER:+ $FFMPEG_VER}")
fi
if command -v aria2c >/dev/null 2>&1; then
    TOOLS_LIST+=("aria2")
fi
if command -v git >/dev/null 2>&1; then
    GIT_VER=$(git --version 2>/dev/null | awk '{print $3}' | cut -d'.' -f1-2 || true)
    TOOLS_LIST+=("git${GIT_VER:+ $GIT_VER}")
fi

TOOLS_DISPLAY="${FG_MUTED}none${R}"
if (( ${#TOOLS_LIST[@]} > 0 )); then
    TOOLS_DISPLAY=""
    TOOLS_PLAIN_LEN=0
    for t in "${TOOLS_LIST[@]}"; do
        add_len=${#t}
        [[ -n "$TOOLS_DISPLAY" ]] && add_len=$(( add_len + 3 ))
        if (( TOOLS_PLAIN_LEN + add_len > 65 )); then
            TOOLS_DISPLAY+="${FG_DIM} · …${R}"
            break
        fi
        if [[ -n "$TOOLS_DISPLAY" ]]; then
            TOOLS_DISPLAY+="${FG_DIM} · ${R}${FG_WHITE}${t}${R}"
        else
            TOOLS_DISPLAY+="${FG_WHITE}${t}${R}"
        fi
        TOOLS_PLAIN_LEN=$(( TOOLS_PLAIN_LEN + add_len ))
    done
fi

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

    # 1) Match explicit CF_DOMAIN (exact zone or full hostname like api.domain.com)
    if [[ -n "$requested_domain" ]]; then
        CF_ZONE_ID=$(echo "$zones_json" | jq -r --arg d "$requested_domain" '.result[] | select(.name == $d) | .id' | head -n 1)
        if [[ -n "$CF_ZONE_ID" ]]; then
            CF_ACTIVE_ZONE="$requested_domain"
        else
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
    # 2) If CF_CUSTOM_DOMAIN=true and CF_SUBDOMAIN_PREFIX is already a FQDN (e.g. api.takamori.xyz)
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
# INITIALIZE CLOUDFLARE TUNNEL BEFORE UNIFIED GRIMOIRE RENDER
# =========================================================

LOCAL_URL="${TUNNEL_PROTOCOL}://${TUNNEL_LOCAL_HOST}:${TUNNEL_PORT}"
CF_MODE_LABEL="Random"
if enabled "$CF_CUSTOM_DOMAIN"; then
    CF_MODE_LABEL="Custom"
fi

if enabled "$CLOUDFLARED_STATUS"; then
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
fi

# =========================================================
# RENDER HIGH SCHOOL DXD CHIBI GRIMOIRE (PITCH-BLACK CANVAS)
# =========================================================

select_dxd_theme
load_dxd_theme
build_chibi_sprite

RAW_STARTUP="${STARTUP:-${STARTUP_CMD:-bash}}"
PARSED_STARTUP=$(printf '%s' "${RAW_STARTUP}" | sed -e 's/{{/${/g' -e 's/}}/}/g')
ESCAPED_STARTUP=$(printf '%s' "$PARSED_STARTUP" | sed 's/"/\\"/g')
RESOLVED_STARTUP=$(eval "printf '%s' \"${ESCAPED_STARTUP}\"" 2>/dev/null || printf '%s' "$PARSED_STARTUP")

# Safe display values fitted to column widths
DISP_OS=$(trunc_str "$SYS_OS_FULL" 36)
DISP_KERN=$(trunc_str "$SYS_KERNEL" 36)
DISP_UP=$(trunc_str "${SYS_UPTIME} · ${SYS_CLOCK}" 36)
DISP_ISP=$(trunc_str "$ISP" 36)
DISP_LOC=$(trunc_str "$LOCATION" 36)
DISP_CPU=$(trunc_str "$SYS_CPU" 36)
DISP_STARTUP=$(trunc_str "$RESOLVED_STARTUP" 48)

LOCAL_NET_LINE="${FG_WHITE}${INTERNAL_IP}${R}"
if [[ -n "${SERVER_PORT:-}" ]]; then
    LOCAL_NET_LINE+=" ${FG_DIM}·${R} ${FG_MUTED}Port${R} ${FG_YELLOW}${BOLD}${SERVER_PORT}${R}"
fi

# Top-right Gate status indicator
if [[ "$CF_STATE" == "connected" ]]; then
    CF_TOP_STATUS="${FG_GREEN}${BOLD}● GATE: LIVE${R}"
elif [[ "$CF_STATE" == "failed" ]]; then
    CF_TOP_STATUS="${FG_RED}${BOLD}✖ GATE: ERR${R}"
else
    CF_TOP_STATUS="${FG_MUTED}○ GATE: OFF${R}"
fi

# Right side of 12-line Chibi Grimoire split panel (43 cols inner)
RIGHT_PANEL=(
    "${T_PRIMARY}${BOLD}♛ REALM · SYSTEM${R}"
    "${FG_MUTED}Host  ${R} ${FG_WHITE}${HOST_SHORT}${R} ${FG_DIM}(${SYS_ARCH})${R}"
    "${FG_MUTED}OS    ${R} ${FG_WHITE}${DISP_OS}${R}"
    "${FG_MUTED}Kern  ${R} ${FG_WHITE}${DISP_KERN}${R}"
    "${FG_MUTED}Up    ${R} ${FG_WHITE}${DISP_UP}${R}"
    "${T_BORDER_SOFT}┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄${R}"
    "${T_SECONDARY}${BOLD}♞ PORTAL · NETWORK${R}"
    "${FG_MUTED}Public${R} ${T_NET}${BOLD}${PUBLIC_IP}${R}"
    "${FG_MUTED}Local ${R} ${LOCAL_NET_LINE}"
    "${FG_MUTED}ISP   ${R} ${FG_WHITE}${DISP_ISP}${R}"
    "${FG_MUTED}Region${R} ${FG_WHITE}${DISP_LOC}${R}"
    "${FG_MUTED}Date  ${R} ${FG_WHITE}${SYS_DATE}${R} ${FG_DIM}·${R} ${T_SECONDARY}${T_CAPTION}${R}"
)

MEM_BAR=$(make_bar "$SYS_MEM_PCT" 16)
MEM_PC=$(pct_color "$SYS_MEM_PCT")
MEM_LABEL=$(printf '%-18s' "${SYS_MEM_USED} / ${SYS_MEM_TOTAL}")
MEM_PCT_FMT=$(printf '%2s%%' "$SYS_MEM_PCT")

DISK_BAR=$(make_bar "$SYS_DISK_PCT" 16)
DISK_PC=$(pct_color "$SYS_DISK_PCT")
DISK_LABEL=$(printf '%-18s' "${SYS_DISK_USED} / ${SYS_DISK_TOTAL}")
DISK_PCT_FMT=$(printf '%2s%%' "$SYS_DISK_PCT")
DISK_EXTRA=""
if [[ -n "$APP_SIZE" ]]; then
    DISK_EXTRA="  ${FG_DIM}·${R}  ${FG_MUTED}App ${APP_SIZE}${R}"
fi

HEADER_LEFT="${T_SECONDARY}${BOLD}✦${R} ${T_PRIMARY}${BOLD}${T_FACTION}${R} ${FG_DIM}·${R} ${FG_WHITE}${RUST_VERSION}${R} ${FG_DIM}·${R} ${FG_MUTED}cargo ${CARGO_VERSION}${R}"

# Top pitch-black breathing row
echo ""
print_canvas ""

# Dragon Wings + DxD ◆ RUST Hero Banner (centered on 80 cols)
print_canvas "          ${T_GRAD0}▄████▄${R}       ${T_GRAD1}${BOLD}█▀▄ ▀▄▀ █▀▄${R}   ${T_SECONDARY}✦${R}   ${T_GRAD4}${BOLD}█▀█ █░█ █▀▀ ▀█▀${R}       ${T_GRAD0}▄████▄${R}"
print_canvas "         ${T_GRAD1}██▀  ▀██▄▄${R}    ${T_GRAD2}${BOLD}█░█ ▄▀▄ █░█${R}   ${T_JEWEL}${BOLD}◆${R}   ${T_GRAD5}${BOLD}█▀▄ █░█ ▀▀█ ░█░${R}    ${T_GRAD1}▄▄██▀  ▀██${R}"
print_canvas "          ${T_GRAD2}▀██▄▄  ▀▀▀${R}   ${T_GRAD3}${BOLD}▀▀░ ▀░▀ ▀▀░${R}   ${T_SECONDARY}✦${R}   ${T_GRAD5}${BOLD}▀░▀ ▀▀▀ ▀▀▀ ░▀░${R}   ${T_GRAD2}▀▀▀  ▄▄██▀${R}"
print_canvas ""

# Grimoire Card Header
print_box_rule "$T_BORDER" "╭" "╮" "$HEADER_LEFT" "$CF_TOP_STATUS"

# 12-Line Framed Chibi Portrait + REALM/PORTAL Split Panel
for (( i = 0; i < 12; i++ )); do
    r_html="${RIGHT_PANEL[$i]:-}"
    calc_vis_len "$r_html"
    pad_r=$(( RIGHT_INNER - _VLEN ))
    sp_r=""
    if (( pad_r > 0 )); then
        sp_r=$(printf '%*s' "$pad_r" '')
    fi
    print_canvas "  ${T_BORDER}│${R} ${CHIBI_LINES[$i]} ${T_BORDER_SOFT}│${R}  ${r_html}${R}${sp_r}${T_BORDER}│${R}"
done

# T-Junction Divider into Sacred Gear Section (aligned with inner │ at col 28)
SG_TITLE="${T_JEWEL}${BOLD}♜ SACRED GEAR · COMPUTE & TOOLS${R}"
SG_LEFT="${T_BORDER}$(repeat_str "─" 28)${R}${T_BORDER_SOFT}┴${R}${T_BORDER}─${R} ${SG_TITLE} "
calc_vis_len "$SG_LEFT"
SG_FILL=$(( BOX_INNER - _VLEN ))
(( SG_FILL < 1 )) && SG_FILL=1
print_canvas "  ${T_BORDER}├${R}${SG_LEFT}${T_BORDER}$(repeat_str "─" "$SG_FILL")┤${R}"

# Compute & Tools Rows
print_box_row "$T_BORDER" "  ${FG_MUTED}CPU  ${R} ${FG_WHITE}${DISP_CPU} (${SYS_CORES} Cores)${R}  ${FG_DIM}·${R}  ${FG_MUTED}Load${R} ${FG_WHITE}${SYS_LOAD}${R}"
print_box_row "$T_BORDER" "  ${FG_MUTED}RAM  ${R} ${MEM_BAR}   ${FG_WHITE}${MEM_LABEL}${R}   ${MEM_PC}${BOLD}${MEM_PCT_FMT}${R}"
print_box_row "$T_BORDER" "  ${FG_MUTED}Disk ${R} ${DISK_BAR}   ${FG_WHITE}${DISK_LABEL}${R}   ${DISK_PC}${BOLD}${DISK_PCT_FMT}${R}${DISK_EXTRA}"
print_box_row "$T_BORDER" "  ${FG_MUTED}Gear ${R} ${TOOLS_DISPLAY}"

# Dimensional Gate (Cloudflare Tunnel) Section
if [[ "$CF_STATE" == "connected" ]]; then
    print_box_rule "$T_BORDER" "├" "┤" "${FG_ORANGE}${BOLD}✦ DIMENSIONAL GATE · CF TUNNEL${R}" "${FG_GREEN}${BOLD}● LINKED${R} ${FG_MUTED}· ${CF_SOURCE}${R}"
    print_box_row "$T_BORDER" "  ${FG_ORANGE}${BOLD}Portal${R} ${T_NET}${BOLD}${UNDERLINE}https://${CF_PUBLIC_HOSTNAME}${R}"
    DISP_ROUTE=$(trunc_str "${LOCAL_URL} → ${CF_ACTIVE_ZONE}" 40)
    print_box_row "$T_BORDER" "  ${FG_ORANGE}${BOLD}Route ${R} ${FG_WHITE}${DISP_ROUTE}${R}  ${FG_DIM}·${R}  ${FG_MUTED}PID ${CF_ACTIVE_PID}${R}  ${FG_DIM}·${R}  ${FG_MUTED}${CF_VER_TAG}${R}"
elif [[ "$CF_STATE" == "failed" ]]; then
    print_box_rule "$T_BORDER" "├" "┤" "${FG_RED}${BOLD}✦ DIMENSIONAL GATE · CF TUNNEL${R}" "${FG_RED}${BOLD}✖ RUPTURED${R}"
    DISP_CF_ERR=$(trunc_str "${CF_ERROR_MSG:-Unknown Cloudflare Tunnel error}" 62)
    DISP_CF_LOG=$(trunc_str "${CLOUDFLARED_LOG_FILE}" 40)
    print_box_row "$T_BORDER" "  ${FG_RED}${BOLD}Error ${R} ${FG_RED_SOFT}${DISP_CF_ERR}${R}"
    print_box_row "$T_BORDER" "  ${FG_RED}${BOLD}Log   ${R} ${FG_MUTED}${DISP_CF_LOG}${R}  ${FG_DIM}·${R}  ${FG_MUTED}${TUNNEL_LOCAL_HOST}:${TUNNEL_PORT}${R}"
else
    print_box_rule "$T_BORDER_SOFT" "├" "┤" "${FG_MUTED}${BOLD}✦ DIMENSIONAL GATE · CF TUNNEL${R}" "${FG_MUTED}○ SEALED · ${CF_VER_TAG}${R}"
    print_box_row "$T_BORDER_SOFT" "  ${FG_MUTED}Gate inactive${R}  ${FG_DIM}·${R}  ${FG_MUTED}Set${R} ${FG_WHITE}CLOUDFLARED_STATUS=true${R} ${FG_MUTED}to unseal Zero Trust${R}"
fi

# Grimoire Card Footer
print_box_rule "$T_BORDER" "╰" "╯"

# Startup Command Footer
print_canvas "  ${T_START_BADGE}${T_START_LABEL}${R}  ${FG_WHITE}${BOLD}${DISP_STARTUP}${R}  ${FG_MUTED}(/home/container)${R}"
print_canvas ""
printf '%s\n' "${RESET}"

# =========================================================
# START SERVER
# =========================================================

exec bash -c "${RESOLVED_STARTUP}"
