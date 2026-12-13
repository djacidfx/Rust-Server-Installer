#!/bin/bash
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
test "$(id -un)" = rustserver
test "$HOME" = /opt/rustserver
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
rustctl restart
rustctl stop
cd /opt/rustserver/game/server/rustserver
test "$(cat example.sav)" = saved
rustctl admin moderatorid 76561198000000001
rustctl backup
name=$(find /opt/rustserver/backups -mindepth 1 -maxdepth 1 -type d -printf "%f")
rustctl verify "$name"
printf changed >example.sav
printf 'RESTORE rustserver\n' | rustctl restore "$name"
cd /opt/rustserver/game/server/rustserver
test "$(cat example.sav)" = saved
if bash /root/trial/ubuntu-install.sh; then exit 1; fi
cd /
printf 'UPDATE rustserver\n' | rustctl update
rustctl start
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
echo 'GUEST PASS'
