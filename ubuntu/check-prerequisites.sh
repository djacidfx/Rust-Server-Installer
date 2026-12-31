#!/usr/bin/env bash
# Read-only Ubuntu preflight diagnostics. No package installs or configuration changes.
set -u
failed=0
say() { printf '[%s] %s\n' "$1" "$2"; }
arch="$(uname -m 2>/dev/null || true)"
if [[ "$arch" == "x86_64" ]]; then say PASS "x86-64 CPU architecture"; else say FAIL "Expected x86_64; detected $arch"; failed=1; fi
if [[ -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  . /etc/os-release
  say INFO "OS: ${PRETTY_NAME:-unknown}"
  if [[ "${ID:-}" == "ubuntu" && "${VERSION_ID:-}" == "24.04" ]]; then say PASS "Documented Ubuntu 24.04 LTS platform"; else say WARN "Not the documented Ubuntu 24.04 LTS qualification target"; fi
else say WARN "Cannot read /etc/os-release"; fi
for cmd in bash python3 sudo; do
  if command -v "$cmd" >/dev/null 2>&1; then say PASS "$cmd available"; else say FAIL "$cmd missing"; failed=1; fi
done
if [[ -d /run/systemd/system ]] && command -v systemctl >/dev/null 2>&1; then say PASS "systemd runtime detected"; else say FAIL "systemd runtime not detected"; failed=1; fi
if command -v df >/dev/null 2>&1; then
  free_kib="$(df -Pk . 2>/dev/null | awk 'NR==2 {print $4}')"
  if [[ "$free_kib" =~ ^[0-9]+$ ]]; then
    free_gib=$((free_kib / 1024 / 1024))
    if ((free_gib >= 20)); then say PASS "Current filesystem: at least 20 GiB free"; else say WARN "Current filesystem: about ${free_gib} GiB free; actual install volume needs at least 20 GiB plus backup space"; fi
  else say WARN "Could not determine free space"; fi
fi
if [[ -r /proc/meminfo ]]; then
  avail_kib="$(awk '/^MemAvailable:/ {print $2; exit}' /proc/meminfo)"
  if [[ "$avail_kib" =~ ^[0-9]+$ ]]; then
    avail_gib=$((avail_kib / 1024 / 1024))
    if ((avail_gib >= 12)); then say PASS "Available RAM: about ${avail_gib} GiB"; else say WARN "Available RAM: about ${avail_gib} GiB; 12 GB free is baseline planning guidance"; fi
  fi
fi
say INFO "SteamCMD libraries, network, ports, firewall, framework compatibility and live-server readiness require separate validation"
exit "$failed"
