#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Only inside the disposable NoCloud guest created by run.sh.
set -euo pipefail
test -f /run/installer-vm-test
trap 'echo "GUEST FAIL $LINENO"; journalctl -u rust-dedicated -n 10 --no-pager' ERR
cd /root/trial
dpkg --add-architecture i386
mkdir -p stub/DEBIAN stub/usr/games
cat >stub/DEBIAN/control <<'CONTROL'
Package: steamcmd
Version: 99
Architecture: i386
Maintainer: Test <test@example.invalid>
Description: Disposable test fixture
CONTROL
cat >stub/usr/games/steamcmd <<'STEAM'
#!/bin/bash
set -eu
case "$(id -un):$HOME" in
    rustserver:/opt/rustserver | rust-second:/opt/rustserver-instances/second) ;;
    *) exit 1 ;;
esac
# Installs write to game; updates stage into a .version-* folder first.
case "$2" in
    "$HOME"/game | "$HOME"/.version-*/game) ;;
    *) exit 1 ;;
esac
test "$1" = +force_install_dir
test "$6" = 258550
cp /usr/local/bin/fake-rust "$2/RustDedicated"
cp "$2/RustDedicated" "$2/steamclient.so"
echo "Success! App '258550' fully installed."
STEAM
chmod 755 stub/usr/games/steamcmd
dpkg-deb --build stub
dpkg -i stub.deb
install -m 755 fake-rust /usr/local/bin/
printf '\n\n\nINSTALL\nn\nn\n' | bash ubuntu-install.sh
rustctl status
if systemctl is-enabled --quiet rust-dedicated; then exit 1; fi
if rustctl backup; then exit 1; fi
commands=/etc/rust-dedicated/commands
"$commands/RestartServer.sh"
"$commands/StopServer.sh"
cd /opt/rustserver/game/server/rustserver
test "$(cat example.sav)" = saved
rustctl admin moderatorid 76561198000000001
rustctl backup
name=$(find /opt/rustserver/backups -mindepth 1 -maxdepth 1 -type d -printf "%f")
rustctl verify "$name"
printf changed >example.sav
printf '%s\nRESTORE rustserver\n' "$name" | "$commands/RestoreServer.sh"
cd /opt/rustserver/game/server/rustserver
test "$(cat example.sav)" = saved
if bash /root/trial/ubuntu-install.sh; then exit 1; fi
cd /
printf 'UPDATE rustserver\n' | "$commands/UpdateServer.sh"
"$commands/StartServer.sh"
rustctl stop
printf 'ROLLBACK rustserver\n' | rustctl rollback
rustctl start
printf 'y\nn\nn\n' | rustctl finish
before=$(find /opt/rustserver/backups -mindepth 1 -maxdepth 1 -type d | wc -l)
rustctl restart
rustctl stop
after=$(find /opt/rustserver/backups -mindepth 1 -maxdepth 1 -type d | wc -l)
test "$after" -gt "$before"
systemctl start rust-offline-backup.service
test "$(systemctl show -p Result --value rust-offline-backup.service)" = success
printf 'y\n' | rustctl schedule
systemctl is-active --quiet rust-offline-backup.timer
printf 'n\ny\n' | rustctl schedule
if systemctl is-enabled --quiet rust-offline-backup.timer; then exit 1; fi
world=/opt/rustserver/game/server/rustserver
save="$world/proceduralmap.3500.1337.99.sav"
runuser -u rustserver -- touch "$save" "$world/player.blueprints.20.db"
rustctl start
at=$(date -u -d '+75 seconds' '+%F %H:%M')
printf 'new\nweekly\n%s\n%s\nUTC\nmap\ny\nSCHEDULE map rustserver\n' "${at% *}" "${at#* }" | rustctl wipes
systemctl is-active --quiet rust-wipe.timer
for _ in {1..110}; do
    if [[ ! -f $save ]] && systemctl is-active --quiet rust-dedicated && [[ $(systemctl show -p ActiveState --value rust-wipe.service) == inactive ]]; then break; fi
    sleep 1
done
journalctl -u rust-wipe.service -n 20 --no-pager
test "$(systemctl show -p Result --value rust-wipe.service)" = success
journalctl -u rust-wipe.service --no-pager | grep "Scheduled maintenance finished."
test ! -f "$save"
test -f "$world/player.blueprints.20.db"
systemctl is-active --quiet rust-dedicated
printf 'pause\nPAUSE\n' | rustctl wipes
printf 'resume\nSCHEDULE map rustserver\n' | rustctl wipes
printf 'disable\nDISABLE\n' | rustctl wipes
test ! -e /etc/rust-dedicated/wipe.json
rustctl stop

# A second instance must leave the first one and its backups untouched.
default_state() {
    (cd /opt/rustserver && find . -type f -print0 | sort -z | xargs -0 sha256sum)
    sha256sum /etc/rust-dedicated/settings.json
}
before=$(default_state)
printf '\n\n\nINSTALL\nn\nn\n' | bash /root/trial/ubuntu-install.sh --instance second
rustctl instances
systemctl is-active --quiet rust-dedicated@second
test "$(systemctl show -p User --value rust-dedicated@second)" = rust-second
if runuser -u rust-second -- test -r /opt/rustserver/game; then exit 1; fi
rustctl start
systemctl is-active --quiet rust-dedicated
rustctl --instance second stop
test ! -e /opt/rustserver-instances/second/unclean-run
rustctl stop
test ! -e /opt/rustserver/unclean-run
before=$(default_state)
printf '3\nKEEP 3 second\n' | rustctl --instance second retention
for _ in 1 2 3 4; do rustctl --instance second backup; sleep 1; done
second=/opt/rustserver-instances/second
test "$(find "$second/backups" -mindepth 1 -maxdepth 1 -type d | wc -l)" = 3
name=$(find "$second/backups" -mindepth 1 -maxdepth 1 -type d -printf "%f\n" | sort | tail -n 1)
mkdir /root/export
printf 'EXPORT second\n' | rustctl --instance second export "$name" /root/export
rm -rf -- "${second:?}/backups/${name:?}"
printf 'IMPORT second\n' | rustctl --instance second import "/root/export/$name"
rustctl --instance second verify "$name"
test "$(stat -c %U "$second/backups/$name")" = rust-second
systemctl start rust-offline-backup@second.service
test "$(systemctl show -p Result --value rust-offline-backup@second.service)" = success
test "$before" = "$(default_state)"
echo 'GUEST PASS'
