#!/usr/bin/env bash
# WildCat Studio - guided Rust (game) dedicated server installer for Ubuntu
set -Eeuo pipefail
trap 'echo "Installation stopped at line $LINENO. Review the error above." >&2' ERR
if [[ ${EUID} -ne 0 ]]; then echo "Run with: sudo bash ubuntu-install.sh"; exit 1; fi
if [[ ! -f /etc/os-release ]]; then echo "Ubuntu is required"; exit 1; fi
. /etc/os-release
if [[ "${ID:-}" != ubuntu || "$(uname -m)" != x86_64 ]]; then echo "Ubuntu x86_64 is required"; exit 1; fi
echo "Rust Dedicated Server - Ubuntu guided installer"
echo "This installs the vanilla game server; it does not install Oxide/Carbon."
echo "This changes system packages and creates a systemd service."
read -r -p "Proceed? [y/N] " ok
[[ "$ok" =~ ^[Yy]$ ]] || exit 0
read -r -p "Server identity (letters, digits, underscore, dash) [rustserver]: " identity
identity=${identity:-rustserver}
[[ "$identity" =~ ^[a-zA-Z0-9_-]{1,32}$ ]] || { echo "Invalid identity"; exit 1; }
read -r -p "Server name [My Rust Server]: " hostname
hostname=${hostname:-My Rust Server}
[[ "$hostname" != *$'\n'* && "$hostname" != *'"'* && "$hostname" != *'\\'* && "$hostname" != *'$'* && "$hostname" != *'`'* ]] || { echo "Invalid server name"; exit 1; }
read -r -p "Map seed [1337]: " seed
seed=${seed:-1337}
[[ "$seed" =~ ^[0-9]{1,10}$ ]] || { echo "Invalid seed"; exit 1; }
read -r -p "World size [3500]: " world
world=${world:-3500}
[[ "$world" =~ ^[0-9]{4}$ ]] && ((world >= 1000 && world <= 6000)) || { echo "Invalid world size"; exit 1; }
read -r -p "Maximum players [50]: " players
players=${players:-50}
[[ "$players" =~ ^[0-9]{1,3}$ ]] && ((players >= 1 && players <= 500)) || { echo "Invalid player count"; exit 1; }
read -r -p "Game UDP port [28015]: " gameport
gameport=${gameport:-28015}
read -r -p "Query UDP port [28017]: " queryport
queryport=${queryport:-28017}
read -r -p "RCON TCP port (localhost only) [28016]: " rconport
rconport=${rconport:-28016}
for p in "$gameport" "$queryport" "$rconport"; do
  [[ "$p" =~ ^[0-9]{2,5}$ ]] && ((p >= 1024 && p <= 65535)) || { echo "Invalid port: $p"; exit 1; }
done
[[ "$gameport" != "$queryport" && "$gameport" != "$rconport" && "$queryport" != "$rconport" ]] || { echo "Ports must differ"; exit 1; }
if id rustserver &>/dev/null; then echo "Using existing rustserver account"; else useradd --system --create-home --home-dir /opt/rustserver --shell /usr/sbin/nologin rustserver; fi
install -d -o rustserver -g rustserver -m 0750 /opt/rustserver /opt/rustserver/game
if [[ -e /etc/systemd/system/rust-dedicated.service ]]; then
  echo "Existing rust-dedicated.service found; refusing to overwrite. Back it up or manage manually."
  exit 1
fi
echo "Installing SteamCMD dependencies..."
dpkg --add-architecture i386
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y software-properties-common curl ca-certificates lib32gcc-s1 lib32stdc++6 tar gzip openssl
add-apt-repository -y multiverse
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y steamcmd
STEAMCMD=$(command -v steamcmd || true)
[[ -n "$STEAMCMD" ]] || STEAMCMD=/usr/games/steamcmd
[[ -x "$STEAMCMD" ]] || { echo "SteamCMD not found"; exit 1; }
echo "Downloading Rust Dedicated Server (app 258550). This may take a while..."
runuser -u rustserver -- "$STEAMCMD" +force_install_dir /opt/rustserver/game +login anonymous +app_update 258550 validate +quit
[[ -f /opt/rustserver/game/RustDedicated ]] || { echo "RustDedicated missing after install"; exit 1; }
install -d -m 0700 /etc/rust-dedicated
password=$(openssl rand -hex 24)
printf 'RCON_PASSWORD=%s\n' "$password" > /etc/rust-dedicated/credentials
chmod 0600 /etc/rust-dedicated/credentials
cat > /opt/rustserver/start.sh <<'START'
#!/usr/bin/env bash
set -Eeuo pipefail
cd /opt/rustserver/game
source /etc/rust-dedicated/credentials
exec ./RustDedicated -batchmode -nographics -logfile /opt/rustserver/server.log \
  +server.port "__GAMEPORT__" +server.queryport "__QUERYPORT__" \
  +server.level "Procedural Map" +server.seed "__SEED__" +server.worldsize "__WORLD__" \
  +server.maxplayers "__PLAYERS__" +server.hostname "__HOSTNAME__" \
  +server.identity "__IDENTITY__" +rcon.port "__RCONPORT__" \
  +rcon.ip "127.0.0.1" +rcon.password "$RCON_PASSWORD" +rcon.web 1
START
for pair in "GAMEPORT:$gameport" "QUERYPORT:$queryport" "SEED:$seed" "WORLD:$world" "PLAYERS:$players" "IDENTITY:$identity" "RCONPORT:$rconport" "HOSTNAME:$hostname"; do
  key=${pair%%:*}; value=${pair#*:}
  value=${value//&/\\&}
  sed -i "s|__$key__|$value|g" /opt/rustserver/start.sh
done
chown rustserver:rustserver /opt/rustserver/start.sh
chmod 0750 /opt/rustserver/start.sh
cat > /etc/systemd/system/rust-dedicated.service <<'UNIT'
[Unit]
Description=Rust Dedicated Game Server
Wants=network-online.target
After=network-online.target
[Service]
Type=simple
User=rustserver
Group=rustserver
WorkingDirectory=/opt/rustserver/game
ExecStart=/opt/rustserver/start.sh
Restart=on-failure
RestartSec=15
TimeoutStopSec=120
LimitNOFILE=100000
NoNewPrivileges=true
[Install]
WantedBy=multi-user.target
UNIT
# The dedicated account must be able to read credentials without making them world-readable.
chgrp rustserver /etc/rust-dedicated/credentials
chmod 0640 /etc/rust-dedicated/credentials
chmod 0750 /etc/rust-dedicated
systemctl daemon-reload
systemctl enable --now rust-dedicated.service
echo "Service started. Inspect with: sudo systemctl status rust-dedicated"
echo "Live logs: sudo journalctl -u rust-dedicated -f"
echo "Game UDP port: $gameport; query UDP port: $queryport"
echo "RCON is bound to 127.0.0.1; do not forward its port."
if command -v ufw >/dev/null && ufw status | grep -q 'Status: active'; then
  read -r -p "Open game and query UDP ports in UFW? [y/N] " fw
  if [[ "$fw" =~ ^[Yy]$ ]]; then ufw allow "$gameport/udp"; ufw allow "$queryport/udp"; fi
fi
echo "RCON password is stored in /etc/rust-dedicated/credentials (restricted permissions)."
echo "To update: sudo systemctl stop rust-dedicated && sudo -u rustserver $STEAMCMD +force_install_dir /opt/rustserver/game +login anonymous +app_update 258550 validate +quit && sudo systemctl start rust-dedicated"
echo "Back up /opt/rustserver/game/server before updating or wiping. Router port forwarding is a separate manual step."
