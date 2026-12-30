# CUSTOM PANAL

Generic game/bot server management panel (file manager, terminal, backups,
Node/Python/Minecraft servers). One command on any VPS asks your panel name
and photo, auto-applies all customization, then asks only username /
password / Gmail / route link and finishes everything automatically.

## One-click install (any VPS)

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/mr-rean-x/CASTOM/main/install.sh)
```

Prompt order:

1. **Panel name** — e.g. `SHADOW PANAL`
2. **Postimg direct photo link** — https direct image link (Postimg →
   "Direct link"); empty keeps the default logo. The photo becomes the
   logo, login background and favicon. Name + photo are applied everywhere
   (title, login, sidebar, settings, terminal banner, package description)
   before the build.
3. **Username, password (hidden + confirm), Gmail**, then **only the
   Cloudflare Tunnel token** (hidden). No route/domain prompt: before
   connecting, the installer auto-sets the routes in
   `~/.cloudflared/config.yml` — panel → `http://localhost:6767`,
   node → `https://localhost:8080` with `noTLSVerify: true`
   (Disable TLS verification ON).

Everything else is automatic: `apt-get update` + `apt-get upgrade`
(noninteractive, config prompts auto-kept), all packages panel/tunnel/bot
installs needed before (curl, wget, git, unzip/zip, tar, xz-utils, jq,
build-essential, python3 + pip + venv, iproute2, openssl, openssh-client,
sudo, procps, psmisc, lsof, file, net-tools, dnsutils, iputils-ping,
Java JRE headless, ffmpeg) with apt-lock wait/retry, 2GB swap auto-created
on low-RAM VPS (build OOM guard), and a preflight check that stops early
naming any missing package before the panel build starts, Node.js 20, PM2, cloudflared,
source clone/update, `npm install`, build, owner creation, PM2 start +
save + boot startup, tunnel start (if token given), health check on
`http://localhost:6767/api/health`.

Re-running the installer does **not** wipe `.data/` (users, servers,
settings are merged/kept).

## Included fixes / features (verified in code)

- Custom startup command honoured for Node/Python/local servers
  (empty = auto entry file); auto package install on every start
  (`npm install --omit=dev` / `pip install -r requirements.txt`) with a
  deps-hash cache so unchanged deps are skipped.
- Python import scanner: scans `.py` imports, maps common modules to pip
  packages (Pillow, python-telegram-bot, discord.py, ...) and installs
  missing ones automatically.
- Built-in node reports the machine's real total RAM and **all** disk
  storage (no fixed 50 GB cap).
- File manager: rename/move with `../` and subfolder paths, **multiple
  files/folders select kore ekloge Move** (floating bar + row menu,
  destination `../`, `/` root, or any folder; same-name conflict per-item
  report, baki gula move hoy), delete, upload, zip/unzip.
- Correct online/offline status + usage stats endpoint, normal backups.
- PM2 autorestart + `pm2 save` + systemd boot startup.

## Not included / honest limits

- No separate main-file field: changing the entry file is done through the
  custom Startup Command (main-file → startup auto-sync is not in this
  source).
- No custom watchdog daemon beyond PM2 autorestart/health check.
- Docker runtime is optional/off by default (`ENABLE_DOCKER="false"`);
  local runtime is the default path. No Docker is required to install.
- A remotely-managed tunnel **token alone cannot create Cloudflare
  dashboard public hostnames/DNS routes**. The installer writes the local
  route config above and connects with your token; the dashboard public
  hostnames must already match (panel hostname → `http://localhost:6767`,
  node hostname → `https://localhost:8080`, Disable TLS verification ON).
  Without a token it still writes the route config and prints the exact
  connect command.
- **DNS record issue:** if the panel link shows Cloudflare Error 1033 or
  NXDOMAIN, the dashboard route or its DNS CNAME is missing, or the DNS
  record points to a different tunnel. Fix in Cloudflare → Zero Trust →
  Networks → Tunnels → this tunnel → Public Hostname: add the panel/node
  routes; if the Tunnel CNAME does not auto-create, delete the old DNS
  record for that name and save the route again. The local panel itself
  still runs at `http://localhost:6767`.

## Manual run

```bash
npm install
npm run build
npm run createuser   # or OWNER_USER/OWNER_PASS/OWNER_EMAIL env
npm start            # port 6767
```

Never commit `.env`, `.data/`, tokens or passwords. The installer
generates `JWT_SECRET` into `.env` (chmod 600) and hashes the owner
password into `.data/users.json`.
