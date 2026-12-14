# Disposable Ubuntu 24.04 test

Use a Linux x86-64 host with KVM access, qemu-system-x86_64, qemu-img, genisoimage, GCC with static libc, Bash, curl, gpgv, ubuntu-cloudimage-keyring and internet. From the checkout, use an empty working directory for downloads. Verify the Ubuntu image before boot.

```bash
set -e
url=https://cloud-images.ubuntu.com/noble/current
for file in SHA256SUMS SHA256SUMS.gpg noble-server-cloudimg-amd64.img; do
  curl -fsS "$url/$file" -o "$file"
done
gpgv --keyring /usr/share/keyrings/ubuntu-cloudimage-keyring.gpg SHA256SUMS.gpg SHA256SUMS
grep 'noble-server-cloudimg-amd64.img$' SHA256SUMS | sha256sum -c -
bash tests/vm/run.sh noble-server-cloudimg-amd64.img
```

The runner creates a temporary copy-on-write disk, boots with user networking and no forwarded ports, and discards the guest after shutdown. Never execute guest.sh directly. Only the signed Ubuntu image and its packages are real here. The test uses a dummy SteamCMD package and a small compiled process that opens loopback sockets and writes a sample save on SIGINT. A second named instance then checks separate accounts and services, both servers running together, retention, export, import and that the first installation's files are unchanged. It cannot validate Steam terms, a live server download, Rust startup, actual RCON authentication, world generation or persistence. Use the checklist under "Qualification beyond the automated tests" in CONTRIBUTING.md to qualify those.
