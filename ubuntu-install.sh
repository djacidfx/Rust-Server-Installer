#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Run from a trusted, complete checkout.
set -Eeuo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
umask 022
step='' stages=0 number=0 since=0
# Service files of an added server, and those of the first server beside its main service.
templates=(ubuntu/rust-{dedicated@.service,wipe@.service,wipe@.timer,offline-backup@.service,offline-backup@.timer}
  ubuntu/rust-{history,auto-update}@.{service,timer} ubuntu/rust-alert@.service)
others=(ubuntu/rust-{wipe,offline-backup,history,auto-update,manager-update,manager-restart}.{service,timer}
  ubuntu/rust-{alert,manager-recover}.service)
# Stages are reported only as they happen: started, then done or failed.
finished() {
  if [[ -n $step ]]; then echo "== Stage $number of $stages done: $step ($((SECONDS - since)) s)"; fi
  step=''
}
stage() {
  finished
  number=$((number + 1)) step=$1 since=$SECONDS
  echo "== Stage $number of $stages: $step"
}
stopped() {
  if [[ -n $step ]]; then echo "== Stage $number of $stages failed: $step ($((SECONDS - since)) s)" >&2; fi
  echo "Stopped at line $1. Keep partial files for diagnosis. See ubuntu/README.md." >&2
}
trap 'stopped $LINENO' ERR
cd -- "$(dirname -- "$0")"
instance='' upgrade=''
# The menu for servers on other computers. It runs as the person, not as root: its profiles and keys are theirs.
if [[ $# == 1 && $1 == --remote ]]; then
  if (( ! EUID )); then echo 'Run it without sudo: bash ubuntu-install.sh --remote'; exit 1; fi
  command -v python3 >/dev/null || { echo 'Install python3 with apt first.'; exit 1; }
  exec python3 -I remote/rustremote.py menu
fi
if [[ $# == 1 && $1 == --upgrade ]]; then
  upgrade=1
elif (( $# )); then
  if [[ $# != 2 || $1 != --instance ]]; then echo 'Usage: sudo bash ubuntu-install.sh [--instance NAME | --upgrade], or without sudo: bash ubuntu-install.sh --remote'; exit 1; fi
  instance=$2
  # The name becomes part of account, unit and folder names. Keep in step with rustctl.py.
  if [[ ! $instance =~ ^[a-z]([a-z0-9-]{0,22}[a-z0-9])?$ || $instance =~ ^(default|rustserver|con|prn|aux|nul|com[0-9]|lpt[0-9])$ ]]; then
    echo 'Instance name: 1-24 lowercase letters, digits or inner hyphens, starting with a letter. Some names are reserved.'
    exit 1
  fi
fi
if (( EUID )); then echo 'Run sudo bash ubuntu-install.sh'; exit 1; fi
if ! grep -qx "ID=ubuntu" /etc/os-release; then echo "Requires Ubuntu."; exit 1; fi
if [[ $(uname -m) != x86_64 || ! -d /run/systemd/system ]]; then
  echo "Requires Ubuntu x86-64 with systemd."; exit 1
fi
command -v python3 >/dev/null || { echo 'Install python3 with apt first.'; exit 1; }
if [[ -z $instance && -z $upgrade && -f /etc/rust-dedicated/settings.json && -x /usr/local/bin/rustctl && -e /opt/rustserver/configured && -t 0 ]]; then
  echo "Existing managed server found. Opening management without overwriting files."
  exec /usr/local/bin/rustctl menu
fi
exec 9>/run/rust-dedicated-install.lock
flock -n 9 || { echo 'Another installation is running.'; exit 1; }
root=/opt/rustserver
unit=rust-dedicated.service
tool=/usr/local/bin/rustctl

manager_revision() {
  local found
  found=$(sed -n 's/^MANAGER_REVISION = \([0-9]\{1,9\}\)\r*$/\1/p' "$1")
  echo "${found:-0}"
}

refuse_interrupted_update() {
  if [[ -e /etc/rust-dedicated/update/journal.json ]]; then
    echo 'An update from the Update Center was interrupted. Finish it first: sudo rustctl update-center status'
    exit 1
  fi
}

# Adding a server or finishing an installation must not take the shared manager back to an older version.
refuse_older_manager() {
  refuse_interrupted_update
  if [[ -f $tool ]] && (( $(manager_revision "$tool") > $(manager_revision ubuntu/rustctl.py) )); then
    echo 'The installed management software is newer than this package. Nothing was changed. Use a package of the installed version or newer.'
    exit 1
  fi
}

# The keys that update-center trusts. Installed keys may have been rotated, so they are replaced only by
# the keys of a newer revision. An installation without keys takes the first ones a package brings.
# Call before the manager is replaced.
install_trust() {
  local file=/etc/rust-dedicated/update-trust.json record=/etc/rust-dedicated/update/trust-revision
  local offered held=0 recorded=''
  if [[ ! -f ubuntu/update-trust.json ]]; then return 0; fi
  offered=$(manager_revision ubuntu/rustctl.py)
  if [[ -f $file ]]; then
    if grep -Eq '"keys":[[:space:]]*\[\]' ubuntu/update-trust.json; then return 0; fi
    if ! grep -Eq '"keys":[[:space:]]*\[\]' "$file"; then
      if [[ -f $tool ]]; then held=$(manager_revision "$tool"); fi
      # After a rollback the manager is older than the keys, so the revision that brought them counts too.
      if [[ -f $record ]]; then recorded=$(tr -dc 0-9 <"$record"); fi
      if [[ -n $recorded ]] && (( recorded > held )); then held=$recorded; fi
      if (( held >= offered )); then return 0; fi
    fi
  fi
  install -m 644 ubuntu/update-trust.json "$file"
  if ! grep -Eq '"keys":[[:space:]]*\[\]' "$file"; then
    install -d -m 700 /etc/rust-dedicated/update
    printf '%s\n' "$offered" >"$record"
  fi
}

install_documents() {
  local file
  for file in Rust_Server_Administrator_Handbook.html LICENSE THIRD_PARTY.md; do
    if [[ -f $file && ! -L $file ]]; then install -m 644 "$file" /etc/rust-dedicated/; fi
  done
  # rustctl clone adds a server without the package, so it needs these.
  install -d -m 755 /etc/rust-dedicated/templates
  install -m 644 "${templates[@]}" /etc/rust-dedicated/templates/
}

# Replaces the shared manager, keeping the copy that was there.
install_manager() {
  local previous
  if ! cmp -s ubuntu/rustctl.py "$tool"; then
    previous=/etc/rust-dedicated/rustctl-previous-$(date +%Y%m%d-%H%M%S)-$$
    cp -p -- "$tool" "$previous"
    install -m 755 ubuntu/rustctl.py "$tool"
    echo "Previous manager retained at $previous"
  fi
}

# Runs at boot only when an update was cut off by a power loss. It contacts nothing.
enable_recovery() {
  if [[ -f /etc/systemd/system/rust-manager-recover.service ]]; then
    systemctl enable rust-manager-recover.service
  fi
}

# Every step here may be repeated.
install_packages() {
  echo 'Installing dependencies. Read the Steam license and choose whether to accept it when prompted.'
  dpkg --add-architecture i386
  apt-get -o APT::Update::Error-Mode=any update
  apt-get install -y ca-certificates tzdata lib32gcc-s1 lib32stdc++6 iproute2
  if ! apt-cache show steamcmd:i386 2>/dev/null | grep '^Package: steamcmd$' >/dev/null; then
    if ! command -v add-apt-repository >/dev/null; then
      apt-get install -y software-properties-common
    fi
    add-apt-repository -y multiverse
    apt-get -o APT::Update::Error-Mode=any update
  fi
  DEBIAN_FRONTEND=readline apt-get install -y steamcmd:i386
  test -x /usr/games/steamcmd
}

add_instance() {
  local config=/etc/rust-dedicated registry=/etc/rust-dedicated/instances parent=/opt/rustserver-instances
  local account=rust-$instance home=/opt/rustserver-instances/$instance file path
  if [[ ! -f $config/settings.json || ! -x $tool || ! -f $root/configured ]]; then
    echo 'Install the first server (without --instance) before adding another.'; exit 1
  fi
  refuse_older_manager
  for path in "$registry" "$parent"; do
    if [[ -L $path || ( -e $path && ! -d $path ) ]]; then echo "Preserving unexpected $path"; exit 1; fi
  done
  for path in "$registry/$instance" "$home" /etc/systemd/system/rust-{dedicated,wipe,offline-backup,history,auto-update,alert}@"$instance".{service,timer}{,.d}; do
    if [[ -e $path || -L $path ]]; then echo "Preserving $path. See ubuntu/README.md."; exit 1; fi
  done
  if getent passwd "$account" || getent group "$account"; then echo 'Existing user or group. Refusing to reuse it.'; exit 1; fi
  for file in "${templates[@]}"; do
    path=/etc/systemd/system/${file#ubuntu/}
    if [[ -L $path ]] || { [[ -e $path ]] && ! cmp -s "$file" "$path"; }; then
      echo "Preserving changed $path. From an older version? Run: sudo bash ubuntu-install.sh --upgrade"; exit 1
    fi
  done
  test -x /usr/games/steamcmd
  tmp=$(mktemp -d)
  trap 'rm -rf -- "$tmp"' EXIT
  python3 -I ubuntu/rustctl.py --instance "$instance" wizard "$tmp/settings.json"
  if [[ ! -f $tmp/settings.json ]]; then echo Cancelled; exit 0; fi
  stages=2
  stage 'Create the instance account and services'
  refuse_older_manager
  install_trust
  install_manager
  install_documents
  install -m 644 "${templates[@]}" /etc/systemd/system/
  install -d -m 755 "$registry" "$registry/$instance" "$parent"
  install -m 644 "$tmp/settings.json" "$registry/$instance/settings.json"
  useradd --system --user-group --create-home --home-dir "$home" --shell /usr/sbin/nologin "$account"
  chmod 700 "$home"
  systemctl daemon-reload
  stage 'Download and configure the game server'
  "$tool" --instance "$instance" download
  finished
  "$tool" --instance "$instance" installed
}
if [[ -n $instance ]]; then add_instance; exit 0; fi

busy_servers() {
  local running
  running=$(systemctl list-units --no-legend --state=active,activating,deactivating,reloading \
    'rust-dedicated.service' 'rust-dedicated@*.service' 'rust-wipe*.service' 'rust-offline-backup*.service' \
    'rust-auto-update*.service')
  if [[ -n $running ]]; then echo 'Stop every Rust server first (sudo rustctl stop), and let maintenance finish.'; exit 1; fi
}

manager_version() {
  local found
  found=$(sed -n "s/^PRODUCT = '.*| \(.*\)'\r*$/\1/p" "$1")
  echo "${found:-unknown}"
}

# Newer manager and service files for servers this installer already set up. Game files and saves are not touched.
upgrade_management() {
  local file path kept answer='' added=''
  if [[ ! -f /etc/rust-dedicated/settings.json || ! -f $tool || -L $tool || ! -f $root/configured ]]; then
    echo 'No finished installation to upgrade.'; exit 1
  fi
  refuse_older_manager
  busy_servers
  for file in ubuntu/rust-*.{service,timer}; do
    path=/etc/systemd/system/${file#ubuntu/}
    if [[ -L $path || ( -e $path && ! -f $path ) ]]; then echo "Preserving unexpected $path"; exit 1; fi
  done
  echo "Installed version: $(manager_version "$tool"). This package: $(manager_version ubuntu/rustctl.py)."
  echo "This installs the package's manager, service files and documents."
  echo 'Game files, saves, backups and settings stay as they are.'
  echo 'The replaced manager and service files are kept in /etc/rust-dedicated.'
  read -r -p 'Type UPGRADE to continue: ' answer || true
  if [[ $answer != UPGRADE ]]; then echo 'Cancelled. Nothing changed.'; exit 1; fi
  busy_servers
  stages=2
  stage 'Check and install the manager'
  # Refuse a damaged download before replacing a working manager.
  python3 -I -c 'import sys; compile(open(sys.argv[1], "rb").read(), sys.argv[1], "exec")' ubuntu/rustctl.py
  refuse_older_manager
  install_trust
  install_manager
  install_documents
  stage 'Update the service files'
  kept=/etc/rust-dedicated/units-previous-$(date +%Y%m%d-%H%M%S)-$$
  for file in ubuntu/rust-*.{service,timer}; do
    path=/etc/systemd/system/${file#ubuntu/}
    if [[ ! -e $path ]]; then
      # Added by a newer version. Template files exist only where a second server was added.
      if [[ $file != *@* || -e /etc/systemd/system/rust-dedicated@.service ]]; then
        install -m 644 "$file" "$path"
        added=1
      fi
      continue
    fi
    if cmp -s "$file" "$path"; then continue; fi
    install -d -m 755 "$kept"
    cp -p -- "$path" "$kept/"
    install -m 644 "$file" "$path"
    echo "Updated $path (previous copy in $kept)"
  done
  if [[ -n $added ]]; then echo 'Added the new service files. Nothing new is turned on until you turn it on.'; fi
  systemctl daemon-reload
  enable_recovery
  finished
  echo 'Upgrade finished. Check with: sudo rustctl status'
}
if [[ -n $upgrade ]]; then upgrade_management; exit 0; fi

# A first installation by this installer that stopped before the server was configured.
unfinished() {
  [[ -f /etc/rust-dedicated/settings.json && ! -L /etc/rust-dedicated/settings.json && ! -L /etc/rust-dedicated ]] &&
    [[ -f $tool && -x $tool && ! -L $tool && -d $root && ! -L $root ]] &&
    [[ ! -e $root/configured && ! -L $root/configured && ! -e $root/game/server && ! -L $root/game/server ]] &&
    [[ $(getent passwd rustserver | cut -d: -f6,7) == "$root:/usr/sbin/nologin" ]] &&
    [[ ! -L /etc/systemd/system/$unit ]] && cmp -s "ubuntu/$unit" "/etc/systemd/system/$unit"
}

resume() {
  local file path answer=''
  for file in "${others[@]}"; do
    path=/etc/systemd/system/${file#ubuntu/}
    if [[ -L $path ]] || { [[ -e $path ]] && ! cmp -s "$file" "$path"; }; then echo "Preserving changed $path"; exit 1; fi
  done
  refuse_older_manager
  echo 'An earlier installation stopped before the server was configured.'
  echo 'Finishing keeps your saved settings, checks the packages and services again and resumes the download.'
  read -r -p 'Type FINISH to continue: ' answer || true
  if [[ $answer != FINISH ]]; then echo 'Cancelled. Nothing changed.'; exit 1; fi
  stages=3
  stage 'Install system packages'
  install_packages
  stage 'Install the manager and services'
  refuse_older_manager
  install_trust
  install_manager
  install_documents
  systemd-analyze verify "$PWD/ubuntu/$unit"
  chmod 700 "$root"
  install -m 644 "${others[@]}" /etc/systemd/system/
  systemctl daemon-reload
  enable_recovery
  stage 'Download and configure the game server'
  "$tool" download
  finished
  "$tool" installed
}
if unfinished; then resume; exit 0; fi

for path in "${others[@]/#ubuntu/\/etc\/systemd\/system}" "$root" "/etc/systemd/system/$unit" "$tool" /etc/rust-dedicated; do
  if [[ -e $path || -L $path ]]; then echo "Preserving $path. See ubuntu/README.md."; exit 1; fi
done
for name in "${others[@]#ubuntu/}"; do
  if systemctl cat "$name" &>/dev/null; then echo "Preserving $name"; exit 1; fi
done
if getent passwd rustserver || getent group rustserver || systemctl cat "$unit" &>/dev/null; then
  echo 'Existing service, group or user. Refusing to reuse it.'; exit 1
fi
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
python3 -I ubuntu/rustctl.py wizard "$tmp/settings.json"
if [[ ! -f $tmp/settings.json ]]; then echo Cancelled; exit 0; fi
stages=4
stage 'Install system packages'
install_packages
stage 'Install the manager and settings'
mkdir -m 755 /etc/rust-dedicated
install -m 644 "$tmp/settings.json" /etc/rust-dedicated/settings.json
install_trust
install_documents
install -m 755 ubuntu/rustctl.py "$tool"
stage 'Create the service account and services'
systemd-analyze verify "$PWD/ubuntu/$unit"
useradd --system --user-group --create-home --home-dir "$root" --shell /usr/sbin/nologin rustserver
chmod 700 "$root"
install -m 644 "ubuntu/$unit" "/etc/systemd/system/$unit"
install -m 644 "${others[@]}" /etc/systemd/system/
systemctl daemon-reload
enable_recovery
stage 'Download and configure the game server'
"$tool" download
finished
"$tool" installed
