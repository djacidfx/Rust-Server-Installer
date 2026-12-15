#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Pass a verified Ubuntu 24.04 amd64 cloud image. Never boot the base writable.
set -euo pipefail
base=$(realpath "$1")
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
gcc -Wall -Wextra -Werror -static tests/vm/server.c -o "$tmp/fake-rust"
tar czf "$tmp/files.tar.gz" ubuntu-install.sh ubuntu tests/vm/guest.sh -C "$tmp" fake-rust
cd "$tmp"
echo 'instance-id: rust-test' >meta-data
cat >user-data <<'CLOUD'
#!/bin/bash
set -e
trap 'cat /root/test.log >/dev/ttyS0; poweroff' EXIT
mkdir /root/trial
touch /run/installer-vm-test
base64 -d <<'ARCHIVE' | tar xz -C /root/trial
CLOUD
base64 files.tar.gz >>user-data
printf 'ARCHIVE\nbash /root/trial/tests/vm/guest.sh >/root/test.log 2>&1\n' >>user-data
genisoimage -quiet -output seed.iso -volid cidata -joliet -rock user-data meta-data
qemu-img create -q -f qcow2 -F qcow2 -b "$base" disk.img 36G
timeout 900 qemu-system-x86_64 -enable-kvm -cpu host -m 3072 -smp 2 -display none \
  -serial stdio -monitor none -no-reboot -nic user,model=virtio-net-pci \
  -drive file=disk.img,if=virtio,format=qcow2 -cdrom seed.iso | tee console.log
grep -q '^GUEST PASS' console.log
