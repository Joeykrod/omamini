#!/usr/bin/env bash
# Verify an Omarchy Lite ISO locally before flashing.
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 /path/to/omarchy-lite.iso" >&2
  exit 2
fi

ISO=$(readlink -f "$1")
[[ -f "$ISO" ]] || { echo "ISO not found: $ISO" >&2; exit 1; }

if [[ $EUID -ne 0 ]]; then
  exec sudo bash "$0" "$ISO"
fi

for cmd in xorriso mount umount sha256sum sha512sum unsquashfs objdump; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "Missing required command: $cmd" >&2; exit 1; }
done

mkdir -p /tmp/opencode
MOUNT=$(mktemp -d /tmp/opencode/isoverify.XXXXXX)
TMP_EXTRACT=""
cleanup() {
  umount "$MOUNT" 2>/dev/null || true
  rmdir "$MOUNT" 2>/dev/null || true
  [[ -n "$TMP_EXTRACT" ]] && rm -rf "$TMP_EXTRACT" 2>/dev/null || true
}
trap cleanup EXIT

echo "== ISO metadata =="
xorriso -indev "$ISO" -pvd_info 2>/dev/null | grep -E 'Volume Id|Creation Time|Modif. Time'
xorriso -indev "$ISO" -report_el_torito as_mkisofs 2>/dev/null | grep -E \
  'isohybrid-mbr|mbr-force-bootable|boot-info-table|append_partition|eltorito-alt-boot'

mount -o loop,ro "$ISO" "$MOUNT"

echo "== Checksum files on ISO =="
cat "$MOUNT/arch/x86_64/omarchy-root.img.zst.sha256"
cat "$MOUNT/arch/x86_64/airootfs.sha512"

echo "== Verify checksums from ISO =="
(
  cd "$MOUNT/arch/x86_64"
  sha256sum --check --strict omarchy-root.img.zst.sha256
  sha512sum --check --strict airootfs.sha512
)

echo "== Boot markers =="
grep -m1 'Omarchy Lite' "$MOUNT/boot/syslinux/archiso_sys-linux.cfg"
grep -m1 'Safe Graphics Mode' "$MOUNT/boot/grub/grub.cfg"
grep -m1 'mitigations=off' "$MOUNT/boot/grub/grub.cfg"

echo "== ISO root files =="
ls -lh "$MOUNT/OMARCHY-LITE-README.txt"

echo "== Bundled opencode checks =="
TMP_EXTRACT=$(mktemp -d /tmp/opencode/iso-opencode.XXXXXX)
unsquashfs -no-progress -d "$TMP_EXTRACT/live" "$MOUNT/arch/x86_64/airootfs.sfs" \
  usr/local/bin/opencode \
  etc/mise/conf.d \
  usr/share/omarchy/default/bash/env-bootstrap \
  usr/share/uwsm/env.d/10-omarchy \
  usr/share/omarchy/install/user/mise.sh \
  etc/profile.d/omarchy-lite-path.sh >/dev/null
bash "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/check-opencode-baseline.sh" "$TMP_EXTRACT/live/usr/local/bin/opencode"
grep -q '/usr/local/bin' "$TMP_EXTRACT/live/etc/profile.d/omarchy-lite-path.sh" || { echo "FAIL: missing /usr/local/bin PATH override" >&2; exit 1; }
[[ -f "$TMP_EXTRACT/live/etc/mise/conf.d/99-omarchy-lite-no-opencode.toml" ]] || { echo "FAIL: missing mise opencode override" >&2; exit 1; }
if grep -RInE '^\s*opencode\s*=|"opencode"\s*:' "$TMP_EXTRACT/live/etc/mise" 2>/dev/null | grep -v '99-omarchy-lite-no-opencode.toml' | grep -q .; then
  echo "FAIL: opencode still configured in /etc/mise" >&2
  grep -RInE '^\s*opencode\s*=|"opencode"\s*:' "$TMP_EXTRACT/live/etc/mise" 2>/dev/null || true
  exit 1
fi
# User env-bootstrap currently appends mise shims; verify our /usr/local/bin override exists system-wide.
[[ -f "$TMP_EXTRACT/live/etc/profile.d/omarchy-lite-path.sh" ]] || { echo "FAIL: missing omarchy-lite-path.sh" >&2; exit 1; }
[[ -f "$TMP_EXTRACT/live/usr/share/omarchy/install/user/mise.sh" ]] || { echo "FAIL: missing mise.sh" >&2; exit 1; }
grep -q 'MISE_OFFLINE=true' "$TMP_EXTRACT/live/usr/share/omarchy/install/user/mise.sh" || { echo "FAIL: mise.sh not hardened for offline install" >&2; exit 1; }

echo "ISO_VERIFY_OK: $ISO"
