#!/usr/bin/env bash
# ============================================================
#  CUSTOM PANAL - generic one-click VPS installer
#  Any VPS (Ubuntu/Debian x86_64 or arm64, root or sudo)
#
#  One-click command:
#    bash <(curl -fsSL https://raw.githubusercontent.com/mr-rean-x/CASTOM/main/install.sh)
#
#  Prompt order:
#    1. Panel name            (e.g. SHADOW PANAL)
#    2. Postimg direct photo link (https, empty = default logo)
#       -> name + photo + all fixes/customization auto-apply
#    3. Username, password, Gmail, then ONLY Cloudflare
#       Tunnel token (hidden). Routes auto-set before connect:
#       panel -> http://localhost:6767
#       node  -> https://localhost:8080 (noTLSVerify ON)
#       -> everything else auto-completes
# ============================================================
set -e
set -o pipefail

REPO_URL="${REPO_URL:-https://github.com/mr-rean-x/CASTOM.git}"
INSTALL_DIR="${INSTALL_DIR:-$HOME/CUSTOM-PANEL}"
PANEL_PORT="${PANEL_PORT:-6767}"

# Interactive input must come from the terminal even when piped via curl.
TTY_IN="/dev/tty"
[ -r "$TTY_IN" ] || TTY_IN="/dev/stdin"

# ---- Menu UI (colors + box banner, plain when not a terminal) ---------
if [ -t 1 ] || [ -w /dev/tty ]; then
  C_CYAN=$'\033[38;5;196m'; C_GREEN=$'\033[38;5;160m'; C_YELLOW=$'\033[38;5;202m'
  C_RED=$'\033[38;5;196m'; C_WHITE=$'\033[97m'; C_GRAY=$'\033[38;5;245m'
  C_BOLD=$'\033[1m'; C_RESET=$'\033[0m'
else
  C_CYAN=""; C_GREEN=""; C_YELLOW=""; C_RED=""; C_WHITE=""; C_GRAY=""; C_BOLD=""; C_RESET=""
fi
ui_banner() { # ui_banner <title> <subtitle>
  printf '%s\n' "${C_CYAN}${C_BOLD}╔══════════════════════════════════════════════════════╗${C_RESET}"
  printf '%s\n' "${C_CYAN}${C_BOLD}║${C_RESET}  ${C_WHITE}${C_BOLD}⚡ $1${C_RESET}"
  printf '%s\n' "${C_CYAN}${C_BOLD}║${C_RESET}  ${C_GRAY}$2${C_RESET}"
  printf '%s\n' "${C_CYAN}${C_BOLD}╚══════════════════════════════════════════════════════╝${C_RESET}"
}
ui_step() { printf '%s\n' "${C_CYAN}${C_BOLD}▶ [$1/7]${C_RESET} ${C_WHITE}$2${C_RESET}"; }
ui_ok()   { printf '%s\n' "  ${C_GREEN}✔${C_RESET} $1"; }
ui_warn() { printf '%s\n' "  ${C_YELLOW}⚠${C_RESET} $1"; }
ui_err()  { printf '%s\n' "  ${C_RED}✘${C_RESET} $1"; }
ui_head() { printf '\n%s\n' "${C_CYAN}${C_BOLD}┌─ $1${C_RESET}"; }

prompt() { # prompt <var> <label>
  local __var="$1" __label="$2" __val=""
  printf '%s' "$__label" > /dev/tty 2>/dev/null || printf '%s' "$__label"
  IFS= read -r __val < "$TTY_IN" || true
  printf -v "$__var" '%s' "$__val"
}
prompt_secret() { # prompt_secret <var> <label>
  local __var="$1" __label="$2" __val=""
  printf '%s' "$__label" > /dev/tty 2>/dev/null || printf '%s' "$__label"
  IFS= read -r -s __val < "$TTY_IN" || true
  printf '\n' > /dev/tty 2>/dev/null || printf '\n'
  printf -v "$__var" '%s' "$__val"
}

slugify() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//'
}

# Verify a downloaded file is really an image (magic bytes). Echoes extension.
image_ext() {
  local f="$1" hex
  hex="$(od -An -tx1 -N16 "$f" 2>/dev/null | tr -d ' \n')"
  case "$hex" in
    89504e47*) echo "png" ;;
    ffd8ff*) echo "jpg" ;;
    47494638*) echo "gif" ;;
    424d*) echo "bmp" ;;
    52494646????????57454250*) echo "webp" ;;
    ????????66747970*) echo "avif" ;;
    *) echo "" ;;
  esac
}

# ---- Customization: name + photo everywhere, settings, .env ----------
# apply_customization <dir> <panel-name> <photo-file-or-empty> <photo-ext>
apply_customization() {
  local dir="$1" name="$2" photo="$3" ext="${4:-png}" slug
  slug="$(slugify "$name")"
  [ -n "$slug" ] || slug="custom-panal"
  echo "      Applying customization: name='$name' slug='$slug' photo=${photo:-default}"

  PANEL_NAME_IN="$name" PANEL_SLUG_IN="$slug" PANEL_EXT_IN="$ext" python3 - "$dir" <<'PYEOF'
import os, sys, json
root = sys.argv[1]
name = os.environ["PANEL_NAME_IN"]
slug = os.environ["PANEL_SLUG_IN"]
ext = os.environ["PANEL_EXT_IN"]
upper = slug.upper()
repls = [
    ("CUSTOM PANAL", name),
    ("Custom Panal", name),
    ("CUSTOM-PANAL", upper),
    ("custom-panal", slug),
    ("custom-panel", slug + "-panel"),
    ("custom-main", slug + "-main"),
    ("custom-admin", slug + "-admin"),
    ("CUSTOM-PANEL", upper + "-PANEL"),
    ("CUSTOM", name.split()[0].upper() if name.split() else "CUSTOM"),
]
if ext != "png":
    repls += [("panel-logo.png", f"panel-logo.{ext}"),
              ("panel-login.png", f"panel-login.{ext}"),
              ("favicon.png", f"favicon.{ext}")]
skip_dirs = {".git", "node_modules", ".data", "dist", "backups"}
skip_files = {"package-lock.json", "install.sh"}
for cur, dirs, files in os.walk(root):
    dirs[:] = [d for d in dirs if d not in skip_dirs]
    for fn in files:
        if fn in skip_files or fn.endswith((".png", ".jpg", ".jpeg", ".gif", ".webp", ".b64", ".ico")):
            continue
        p = os.path.join(cur, fn)
        try:
            t = open(p, encoding="utf-8").read()
        except Exception:
            continue
        o = t
        for a, b in repls:
            t = t.replace(a, b)
        if t != o:
            open(p, "w", encoding="utf-8").write(t)
# package.json description/name safety
try:
    pj_path = os.path.join(root, "package.json")
    pj = json.load(open(pj_path))
    pj["name"] = slug
    pj["description"] = name
    json.dump(pj, open(pj_path, "w"), indent=2)
except Exception:
    pass
# .data/settings.json (merge, never wipe existing settings/users/servers)
data_dir = os.path.join(root, ".data")
os.makedirs(data_dir, exist_ok=True)
settings_path = os.path.join(data_dir, "settings.json")
settings = {}
if os.path.exists(settings_path):
    try:
        settings = json.load(open(settings_path)) or {}
    except Exception:
        settings = {}
settings["panelName"] = name
settings["panelLogo"] = f"/panel-logo.{ext}"
settings["panelBackgroundImage"] = f"/panel-login.{ext}"
json.dump(settings, open(settings_path, "w"), indent=2)
print("      settings.json panelName/panelLogo/panelBackgroundImage set")
PYEOF

  mkdir -p "$dir/public"
  if [ -n "$photo" ] && [ -f "$photo" ]; then
    cp "$photo" "$dir/public/panel-logo.$ext"
    cp "$photo" "$dir/public/panel-login.$ext"
    cp "$photo" "$dir/public/favicon.$ext"
  else
    # Default logo ships as base64 text in the repo (binary-safe upload).
    if [ -f "$dir/public/panel-logo.png.b64" ]; then
      base64 -d "$dir/public/panel-logo.png.b64" > "$dir/public/panel-logo.png"
      cp "$dir/public/panel-logo.png" "$dir/public/panel-login.png"
      cp "$dir/public/panel-logo.png" "$dir/public/favicon.png"
    fi
  fi

  # .env: create if missing, keep existing JWT on re-run, chmod 600.
  local env_fresh=0
  if [ ! -f "$dir/.env" ]; then
    env_fresh=1
    if [ -f "$dir/.env.example" ]; then cp "$dir/.env.example" "$dir/.env"; else : > "$dir/.env"; fi
  fi
  if [ "$env_fresh" = "1" ] || ! grep -q '^JWT_SECRET=.\+' "$dir/.env" || grep -qiE '^JWT_SECRET=(change|your|placeholder|example)' "$dir/.env"; then
    local secret
    secret="$(openssl rand -hex 32 2>/dev/null || head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')"
    if grep -q '^JWT_SECRET=' "$dir/.env"; then
      sed -i "s|^JWT_SECRET=.*|JWT_SECRET=$secret|" "$dir/.env"
    else
      echo "JWT_SECRET=$secret" >> "$dir/.env"
    fi
    echo "      JWT_SECRET generated into .env (never shown)"
  fi
  if grep -q '^PORT=' "$dir/.env"; then
    sed -i "s|^PORT=.*|PORT=$PANEL_PORT|" "$dir/.env"
  else
    echo "PORT=$PANEL_PORT" >> "$dir/.env"
  fi
  grep -q '^NODE_ENV=' "$dir/.env" || echo "NODE_ENV=production" >> "$dir/.env"
  if grep -q '^DEFAULT_RUNTIME=' "$dir/.env"; then
    sed -i 's|^DEFAULT_RUNTIME=.*|DEFAULT_RUNTIME="local"|' "$dir/.env"
  else
    echo 'DEFAULT_RUNTIME="local"' >> "$dir/.env"
  fi
  if grep -q '^ENABLE_DOCKER=' "$dir/.env"; then
    sed -i 's|^ENABLE_DOCKER=.*|ENABLE_DOCKER="false"|' "$dir/.env"
  else
    echo 'ENABLE_DOCKER="false"' >> "$dir/.env"
  fi
  chmod 600 "$dir/.env"
}

# Dry-run / test mode: CUSTOMIZE_ONLY=1 PANEL_NAME="X PANAL" PHOTO_FILE=/path/img.png INSTALL_DIR=/tmp/copy bash install.sh
if [ "${CUSTOMIZE_ONLY:-0}" = "1" ]; then
  _ext="png"
  if [ -n "${PHOTO_FILE:-}" ]; then _ext="$(image_ext "$PHOTO_FILE")"; [ -n "$_ext" ] || { echo "ERROR: PHOTO_FILE is not an image" >&2; exit 1; }; fi
  apply_customization "$INSTALL_DIR" "${PANEL_NAME:-CUSTOM PANAL}" "${PHOTO_FILE:-}" "$_ext"
  echo "CUSTOMIZE_ONLY done: $INSTALL_DIR"
  exit 0
fi

clear 2>/dev/null || true
ui_banner "DRAGON PANAL MACKER" "Custom panel maker  •  any VPS  •  auto setup"
echo "  ${C_GRAY}Name + photo dao, baki sob auto hoiya jaibo.${C_RESET}"
ui_head "STEP 1/3 — PANEL CUSTOMIZATION"

# ---- 1+2. FIRST prompts: panel name + Postimg direct photo link ------
PANEL_NAME="${PANEL_NAME:-}"
while [ -z "$PANEL_NAME" ]; do
  prompt PANEL_NAME "  ${C_CYAN}${C_BOLD}[1]${C_RESET} ${C_WHITE}${C_BOLD}Panel name${C_RESET} ${C_GRAY}(e.g. SHADOW PANAL)${C_RESET}: "
  PANEL_NAME="$(printf '%s' "$PANEL_NAME" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
  [ -n "$PANEL_NAME" ] || echo "Panel name cannot be empty."
done
PANEL_SLUG="$(slugify "$PANEL_NAME")"
[ -n "$PANEL_SLUG" ] || PANEL_SLUG="custom-panal"

PHOTO_TMP="" PHOTO_EXT="png"
while :; do
  PHOTO_URL="${PHOTO_URL:-}"
  if [ -z "$PHOTO_URL" ]; then
    prompt PHOTO_URL "  ${C_CYAN}${C_BOLD}[2]${C_RESET} ${C_WHITE}${C_BOLD}Postimg direct photo link${C_RESET} ${C_GRAY}(empty = default logo)${C_RESET}: "
  fi
  PHOTO_URL="$(printf '%s' "$PHOTO_URL" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
  if [ -z "$PHOTO_URL" ]; then
    ui_warn "No photo link - default logo will be used."
    break
  fi
  case "$PHOTO_URL" in
    https://*) ;;
    *) echo "ERROR: photo link must start with https:// (Postimg 'Direct link'). Try again."; PHOTO_URL=""; continue ;;
  esac
  PHOTO_TMP="$(mktemp)"
  if ! curl -fsSL --max-time 60 "$PHOTO_URL" -o "$PHOTO_TMP"; then
    echo "ERROR: could not download that photo link. Check it and try again."
    rm -f "$PHOTO_TMP"; PHOTO_TMP=""; PHOTO_URL=""; continue
  fi
  PHOTO_EXT="$(image_ext "$PHOTO_TMP")"
  if [ -z "$PHOTO_EXT" ]; then
    echo "ERROR: that link is not a direct image (got a web page?). On Postimg copy the 'Direct link' (ends .png/.jpg). Try again."
    rm -f "$PHOTO_TMP"; PHOTO_TMP=""; PHOTO_URL=""; continue
  fi
  ui_ok "Photo OK (.$PHOTO_EXT) - logo + login background + favicon auto bosbe."
  break
done

# ---- System packages ---------------------------------------------------
SUDO=""
if [ "$(id -u)" -ne 0 ]; then
  if command -v sudo >/dev/null 2>&1; then SUDO="sudo"; else echo "ERROR: run as root or install sudo first." >&2; exit 1; fi
fi
ui_step 1 "apt update + upgrade + sob packages install (auto)..."
export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a
export NEEDRESTART_SUSPEND=1
export UCF_FORCE_CONFFOLD=1
APT_OPTS="-y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold"
# Prothomei sob ready: apt lock thakle wait + retry, jate pore issue na ase.
apt_retry() {
  local try=1
  while [ "$try" -le 5 ]; do
    if $SUDO apt-get "$@"; then return 0; fi
    ui_warn "apt busy/fail (try $try/5) - 15s wait koira abar try kortasi..."
    sleep 15; try=$((try+1))
  done
  return 1
}
apt_retry update -y
apt_retry upgrade $APT_OPTS
# Memory theke: panel/tunnel/bot install-e ja ja package lagse sob ekhane, prothomei.
apt_retry install $APT_OPTS ca-certificates curl wget gnupg git unzip zip tar xz-utils jq build-essential python3 python3-pip python3-venv iproute2 openssl openssh-client sudo procps psmisc lsof file net-tools dnsutils iputils-ping
# Low RAM VPS-e build OOM jate na hoy: swap na thakle 2GB swap banaiya naw (agei).
TOTAL_MEM=$(free -m 2>/dev/null | awk '/^Mem:/{print $2}'); TOTAL_MEM=${TOTAL_MEM:-2048}
TOTAL_SWAP=$(free -m 2>/dev/null | awk '/^Swap:/{print $2}'); TOTAL_SWAP=${TOTAL_SWAP:-0}
if [ "$TOTAL_MEM" -lt 2048 ] && [ "$TOTAL_SWAP" -lt 512 ] && [ ! -f /swapfile ]; then
  ui_warn "RAM kom ($TOTAL_MEM MB) - build issue erate 2GB swap banaitasi..."
  if $SUDO fallocate -l 2G /swapfile 2>/dev/null || $SUDO dd if=/dev/zero of=/swapfile bs=1M count=2048 status=none 2>/dev/null; then
    $SUDO chmod 600 /swapfile 2>/dev/null || true
    $SUDO mkswap /swapfile >/dev/null 2>&1 || true
    if $SUDO swapon /swapfile 2>/dev/null; then
      grep -q '^/swapfile' /etc/fstab 2>/dev/null || echo '/swapfile none swap sw 0 0' | $SUDO tee -a /etc/fstab >/dev/null 2>&1 || true
      ui_ok "Swap ready - build-e OOM issue hobe na."
    else
      ui_warn "Swap on kora jay nai (container hote pare) - install continue hobe."
    fi
  fi
fi
# Java (Minecraft server) + ffmpeg (bot media) - na paileo panel install atkabe na.
$SUDO apt-get install $APT_OPTS openjdk-21-jre-headless ffmpeg || \
  $SUDO apt-get install $APT_OPTS openjdk-17-jre-headless ffmpeg || \
  $SUDO apt-get install $APT_OPTS default-jre-headless ffmpeg || \
  ui_warn "Java/ffmpeg install hoy nai - panel cholbe, Minecraft/media server-e lagte pare."
ui_ok "apt update + upgrade + packages done."

ui_step 2 "Node.js 20 + PM2..."
if command -v node >/dev/null 2>&1 && node -v | grep -qE '^v(20|2[1-9])\.'; then
  echo "      Node.js $(node -v) already installed."
else
  curl -fsSL https://deb.nodesource.com/setup_20.x | $SUDO -E bash -
  $SUDO apt-get install -y nodejs
fi
$SUDO npm install -g pm2
$SUDO corepack enable >/dev/null 2>&1 || true
echo "      node $(node -v) / npm $(npm -v) / pm2 $(pm2 -v)"

ui_step 3 "cloudflared..."
ARCH="$(uname -m)"
case "$ARCH" in
  x86_64) CF_ARCH="amd64" ;;
  aarch64|arm64) CF_ARCH="arm64" ;;
  *) echo "ERROR: unsupported architecture $ARCH" >&2; exit 1 ;;
esac
$SUDO curl -fsSL "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-$CF_ARCH" -o /usr/local/bin/cloudflared
$SUDO chmod +x /usr/local/bin/cloudflared
cloudflared --version || true

# Preflight: pore issue erate ekhanei sob check - missing thakle ekhanei bolbe.
MISSING=""
for cmd in curl wget git unzip zip tar jq python3 pip3 node npm pm2 cloudflared openssl ssh ss dig; do
  command -v "$cmd" >/dev/null 2>&1 || MISSING="$MISSING $cmd"
done
if [ -n "$MISSING" ]; then
  ui_err "Missing packages:$MISSING - apt install fail hoise, upore error dekho."
  exit 1
fi
command -v java >/dev/null 2>&1 || ui_warn "Java nai - Minecraft server-e lagbe."
command -v ffmpeg >/dev/null 2>&1 || ui_warn "ffmpeg nai - bot media-te lagte pare."
if ss -tln 2>/dev/null | grep -q ":$PANEL_PORT "; then
  ui_warn "Port $PANEL_PORT age thekei use hoitase - purano panel thakle oita replace hobe."
fi
FREE_DISK=$(df -Pm "$HOME" 2>/dev/null | awk 'NR==2{print $4}'); FREE_DISK=${FREE_DISK:-9999}
[ "$FREE_DISK" -lt 2048 ] && ui_warn "Disk free kom (${FREE_DISK}MB) - build-e issue hote pare."
ui_ok "Preflight PASS - sob package ready, ekhon panel bosbe."

ui_step 4 "Getting panel source into $INSTALL_DIR ..."
if [ -d "$INSTALL_DIR/.git" ]; then
  git -C "$INSTALL_DIR" pull --ff-only || echo "      Pull skipped (local changes) - keeping existing source, .data untouched."
elif [ -f "$INSTALL_DIR/package.json" ]; then
  echo "      Existing panel folder found, keeping it (.data/users/servers untouched)."
else
  git clone "$REPO_URL" "$INSTALL_DIR"
fi
cd "$INSTALL_DIR"

# Stale/incomplete .venv from a previous partial install breaks Python servers.
# If it is not a working venv, move it aside (never delete user data outright).
if [ -d ".venv" ] && { [ ! -x ".venv/bin/python" ] || [ ! -f ".venv/pyvenv.cfg" ] || ! ".venv/bin/python" -c "import sys" >/dev/null 2>&1; }; then
  _venv_bak=".venv.stale.$(date +%s)"
  echo "      Stale/incomplete .venv found - moving to $_venv_bak (fresh one will be created when needed)."
  mv ".venv" "$_venv_bak" || rm -rf ".venv"
fi

echo "      Auto-applying name + photo + customization before build..."
apply_customization "$INSTALL_DIR" "$PANEL_NAME" "$PHOTO_TMP" "$PHOTO_EXT"
[ -n "$PHOTO_TMP" ] && rm -f "$PHOTO_TMP"

# ---- 3. ONLY these prompts now: user / pass / Gmail / tunnel token --
ui_head "STEP 2/3 — OWNER ACCOUNT + TUNNEL TOKEN"
echo "  ${C_GRAY}Last questions, tarpor sob auto. Route chaibe na.${C_RESET}"
OWNER_USER_IN="${OWNER_USER:-}"
while [ "${#OWNER_USER_IN}" -lt 3 ]; do
  prompt OWNER_USER_IN "  ${C_CYAN}${C_BOLD}[3]${C_RESET} ${C_WHITE}${C_BOLD}Username${C_RESET} ${C_GRAY}(min 3 chars)${C_RESET}: "
  [ "${#OWNER_USER_IN}" -ge 3 ] || echo "Username must be at least 3 characters."
done
OWNER_PASS_IN="${OWNER_PASS:-}"
while :; do
  if [ -z "$OWNER_PASS_IN" ]; then prompt_secret OWNER_PASS_IN "  ${C_CYAN}${C_BOLD}[4]${C_RESET} ${C_WHITE}${C_BOLD}Password${C_RESET} ${C_GRAY}(hidden, min 6 chars)${C_RESET}: "; fi
  if [ "${#OWNER_PASS_IN}" -lt 6 ]; then echo "Password must be at least 6 characters."; OWNER_PASS_IN=""; continue; fi
  prompt_secret OWNER_PASS_CONFIRM "  ${C_CYAN}${C_BOLD}[4]${C_RESET} ${C_WHITE}${C_BOLD}Confirm password${C_RESET} ${C_GRAY}(hidden)${C_RESET}: "
  if [ "$OWNER_PASS_IN" != "$OWNER_PASS_CONFIRM" ]; then echo "Passwords do not match. Try again."; OWNER_PASS_IN=""; continue; fi
  break
done
OWNER_EMAIL_IN="${OWNER_EMAIL:-}"
while ! printf '%s' "$OWNER_EMAIL_IN" | grep -qE '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$'; do
  prompt OWNER_EMAIL_IN "  ${C_CYAN}${C_BOLD}[5]${C_RESET} ${C_WHITE}${C_BOLD}Gmail${C_RESET} ${C_GRAY}(owner email)${C_RESET}: "
  printf '%s' "$OWNER_EMAIL_IN" | grep -qE '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$' || echo "That does not look like a valid email. Try again."
done
TUNNEL_TOKEN="${TUNNEL_TOKEN:-__unset__}"
if [ "$TUNNEL_TOKEN" = "__unset__" ]; then
  prompt_secret TUNNEL_TOKEN "  ${C_CYAN}${C_BOLD}[6]${C_RESET} ${C_WHITE}${C_BOLD}Cloudflare Tunnel token${C_RESET} ${C_GRAY}(hidden, empty = skip)${C_RESET}: "
fi


# Auto-set tunnel routes BEFORE connecting (no route/domain prompt).
# panel -> http://localhost:6767 ; node -> https://localhost:8080 (noTLSVerify)
write_route_config() {
  local cfg_dir="$HOME/.cloudflared" cfg
  mkdir -p "$cfg_dir"
  cfg="$cfg_dir/config.yml"
  if [ -f "$cfg" ] && ! grep -q "CUSTOM PANAL auto routes" "$cfg"; then
    cp "$cfg" "$cfg.bak.$(date +%s)"
  fi
  cat > "$cfg" <<EOF
# CUSTOM PANAL auto routes (written by install.sh before tunnel connect)
# Dashboard public hostnames must match these services:
#   panel hostname -> http://localhost:$PANEL_PORT
#   node hostname  -> https://localhost:8080  (Disable TLS verification ON)
ingress:
  - path: ^/node(/.*)?\$
    service: https://localhost:8080
    originRequest:
      noTLSVerify: true
  - service: http://localhost:$PANEL_PORT
  - service: http_status:404
EOF
  chmod 600 "$cfg"
  cp "$cfg" "$INSTALL_DIR/cloudflared-routes.yml" 2>/dev/null || true
  echo "      Routes auto-set before connect: panel -> http://localhost:$PANEL_PORT | node -> https://localhost:8080 (noTLSVerify ON)"
  echo "      Route config: $cfg"
  cloudflared tunnel --config "$cfg" ingress validate >/dev/null 2>&1 && echo "      Route config validate: OK" || echo "      Route config validate: skipped/failed (token tunnels use dashboard routes)"
}

# ---- Auto everything else ---------------------------------------------
ui_step 5 "Installing panel packages + building (auto)..."
npm install --no-audit --no-fund
npm run build

ui_step 6 "Creating owner account (auto)..."
OWNER_USER="$OWNER_USER_IN" OWNER_PASS="$OWNER_PASS_IN" OWNER_EMAIL="$OWNER_EMAIL_IN" npm run createuser
OWNER_PASS_IN="" OWNER_PASS_CONFIRM=""

ui_step 7 "Starting $PANEL_NAME with PM2 (auto)..."
pm2 delete "$PANEL_SLUG-panel" >/dev/null 2>&1 || true
pm2 delete custom-panel >/dev/null 2>&1 || true
PORT="$PANEL_PORT" NODE_ENV=production pm2 start npm --name "$PANEL_SLUG-panel" -- start
pm2 save
$SUDO env PATH="$PATH" pm2 startup systemd -u "$(id -un)" --hp "$HOME" >/dev/null 2>&1 || true
pm2 save >/dev/null 2>&1 || true

write_route_config
TUNNEL_DONE=0
if [ -n "$TUNNEL_TOKEN" ]; then
  TUNNEL_DONE=1
  echo "      Starting Cloudflare Tunnel (token hidden)..."
  if $SUDO cloudflared service install "$TUNNEL_TOKEN" >/dev/null 2>&1; then
    echo "      Tunnel service installed."
  else
    pm2 delete "$PANEL_SLUG-tunnel" >/dev/null 2>&1 || true
    pm2 start cloudflared --name "$PANEL_SLUG-tunnel" -- tunnel --no-autoupdate run --token "$TUNNEL_TOKEN" >/dev/null 2>&1 || true
    pm2 save >/dev/null 2>&1 || true
    echo "      Tunnel started via PM2."
  fi
  TUNNEL_TOKEN=""
fi

echo "      Health check http://localhost:$PANEL_PORT/api/health ..."
HEALTH="not answering yet"
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
  if curl -fsS --max-time 3 "http://localhost:$PANEL_PORT/api/health" >/dev/null 2>&1; then HEALTH="OK"; break; fi
  sleep 2
done
echo "      Health: $HEALTH"

echo
ui_banner "$PANEL_NAME INSTALLED ✔" "Panel ready  •  PM2 auto-restart ON"
echo "  Local URL : http://localhost:$PANEL_PORT"
echo "  Routes    : panel -> http://localhost:$PANEL_PORT | node -> https://localhost:8080 (noTLSVerify ON)"
echo "  Username  : $OWNER_USER_IN"
echo "  Logs      : pm2 logs $PANEL_SLUG-panel"
echo "  Restart   : pm2 restart $PANEL_SLUG-panel"
if [ "$TUNNEL_DONE" = "0" ]; then
  echo
  echo "  Tunnel not connected (no token given). Routes already auto-set in ~/.cloudflared/config.yml"
  echo "  Connect later:  cloudflared service install <YOUR_TUNNEL_TOKEN>"
  echo "  (paste the token yourself here; never share it in chat)"
else
  echo "  Tunnel connected with token. NOTE: dashboard public hostnames must match:"
  echo "    panel hostname -> http://localhost:$PANEL_PORT"
  echo "    node hostname  -> https://localhost:8080 (Disable TLS verification ON)"
  echo "  A tunnel token alone cannot create dashboard hostnames/DNS routes."
  echo "  DNS issue check: panel link-e Error 1033 / NXDOMAIN ashle bujhba"
  echo "  dashboard route ba DNS CNAME nai, ba onno tunnel-e point kortase."
  echo "  Fix: Cloudflare -> Zero Trust -> Networks -> Tunnels -> ei tunnel"
  echo "  -> Public Hostname-e panel/node route add koro; DNS-e oi naam-er"
  echo "  Tunnel CNAME auto-create na hoile purano record delete koira route"
  echo "  abar save koro. Local panel thik thakle localhost:$PANEL_PORT cholbe."
fi
printf '%s\n' "${C_GREEN}${C_BOLD}╚══════════════════════════════════════════════════════╝${C_RESET}"
