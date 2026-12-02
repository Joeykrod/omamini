#!/usr/bin/env bash
# Build a verified Omamini ISO from a prepared work directory.
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -- "$SCRIPT_DIR/.." && pwd)

if [[ $EUID -ne 0 ]]; then
  exec sudo bash "$0" "$@"
fi

WORK_DIR=${WORK_DIR:-$REPO_ROOT/../omamini-remaster}
SRC_ISO=${SRC_ISO:-$HOME/Downloads/omamini-4.5.0-x86.iso}
OUT_NAME=${OUT_NAME:-omamini.iso}

cd "$WORK_DIR"

ARCHDIR=isosource/arch/x86_64
LIVE=squashfs-root
ROOTMNT=/mnt/omamini-root
ROOT=""
INJECT=$REPO_ROOT/inject
BOOTINJECT=$REPO_ROOT/bootinject
OUT=$WORK_DIR/$OUT_NAME

for cmd in xorriso mount umount sha256sum sha512sum objdump file unsquashfs; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "Missing required command: $cmd" >&2; exit 1; }
done

for d in isosource "$LIVE" "$INJECT" "$BOOTINJECT"; do
  [[ -e "$d" ]] || { echo "Missing required path: $d" >&2; exit 1; }
done
OLD_BRAND="oma""rchy"
if [[ ! -f omamini-root.img && -f ${OLD_BRAND}-root.img ]]; then mv ${OLD_BRAND}-root.img omamini-root.img; fi
if [[ ! -f omamini-root.img && -f omarchy-root.img ]]; then mv omarchy-root.img omamini-root.img; fi
[[ -f omamini-root.img ]] || { echo "Missing omamini-root.img" >&2; exit 1; }
if [[ ! -f "$ARCHDIR/omamini-root.img.zst" && -f "$ARCHDIR/${OLD_BRAND}-root.img.zst" ]]; then cp -f "$ARCHDIR/${OLD_BRAND}-root.img.zst" "$ARCHDIR/omamini-root.img.zst"; fi
[[ -x "$INJECT/usr/local/bin/opencode" ]] || {
  echo "FAIL: missing bundled pre-AVX opencode at $INJECT/usr/local/bin/opencode" >&2
  echo "Place a verified pre-AVX binary at inject/usr/local/bin/opencode or run prepare-workdir.sh with OPENCODE_BIN=..." >&2
  exit 1
}

# ---------------------------------------------------------------------------
echo "== 1. Inject offline fixes into live tree and installed root image =="

# Always start from an unmounted loop; read-only loop devices cannot be upgraded.
umount "$ROOTMNT" 2>/dev/null || true
mkdir -p "$ROOTMNT"
mount -o loop,rw "$PWD/omamini-root.img" "$ROOTMNT"
ROOT=""
for d in "$ROOTMNT/omamini-root" "$ROOTMNT/${OLD_BRAND}-root"; do
  [[ -d "$d" ]] && ROOT="$d" && break
done
[[ -n "$ROOT" ]] || { echo "Missing omamini-root/${OLD_BRAND}-root inside root image" >&2; exit 1; }

for TREE in "$LIVE" "$ROOT"; do
  cp -a "$INJECT"/. "$TREE"/

  # Normalize upstream branding in target tree: rename legacy-named paths to omamini.
  OLD_BRAND="oma""rchy"
  if [[ -d "$TREE/usr/share/$OLD_BRAND" ]]; then
    mkdir -p "$TREE/usr/share/omamini"
    cp -a "$TREE/usr/share/$OLD_BRAND/." "$TREE/usr/share/omamini/"
    rm -rf "$TREE/usr/share/$OLD_BRAND"
  fi
  if [[ -f "$TREE/usr/share/uwsm/env.d/10-$OLD_BRAND" ]]; then
    mv "$TREE/usr/share/uwsm/env.d/10-$OLD_BRAND" "$TREE/usr/share/uwsm/env.d/10-omamini"
  fi
  if [[ -d "$TREE/etc/skel/.config/$OLD_BRAND" ]]; then
    mkdir -p "$TREE/etc/skel/.config/omamini"
    cp -a "$TREE/etc/skel/.config/$OLD_BRAND/." "$TREE/etc/skel/.config/omamini/"
    rm -rf "$TREE/etc/skel/.config/$OLD_BRAND"
  fi
  # Also normalize common legacy-named files in etc/skel if present.
  find "$TREE/etc/skel" -depth -name "*${OLD_BRAND}*" 2>/dev/null | while IFS= read -r pth; do
    newpth="${pth//$OLD_BRAND/omamini}"
    [[ "$pth" == "$newpth" ]] && continue
    mkdir -p "$(dirname "$newpth")"
    mv "$pth" "$newpth"
  done

  bash "$TREE/usr/share/omamini/fix-mise-opencode.sh" "$TREE"

  chown -R root:root \
    "$TREE/etc/systemd/system/omamini-gpu-detect.service" \
    "$TREE/etc/skel/.config/omamini/hooks/post-boot.d/omamini-gpu.sh" \
    "$TREE/etc/skel/.config/hypr/autostart.lua" \
    "$TREE/usr/local/bin/omamini-gpu-detect" \
    "$TREE/usr/local/bin/omamini-safe-mode" \
    "$TREE/usr/local/bin/omamini-agent" \
    "$TREE/usr/local/bin/omamini-lowram" \
    "$TREE/usr/local/bin/omamini-opencode" \
    "$TREE/usr/local/bin/opencode" \
    "$TREE/usr/share/omamini" \
    "$TREE/etc/profile.d/omamini-path.sh" \
    "$TREE/etc/mise/conf.d/99-omamini-no-opencode.toml" \
    "$TREE/usr/share/omamini/install/user/mise.sh"

  chmod 0755 \
    "$TREE/usr/local/bin/omamini-gpu-detect" \
    "$TREE/usr/local/bin/omamini-safe-mode" \
    "$TREE/usr/local/bin/omamini-agent" \
    "$TREE/usr/local/bin/omamini-lowram" \
    "$TREE/usr/local/bin/omamini-opencode" \
    "$TREE/usr/local/bin/opencode" \
    "$TREE/etc/skel/.config/omamini/hooks/post-boot.d/omamini-gpu.sh" \
    "$TREE/etc/profile.d/omamini-path.sh" \
    "$TREE/usr/share/omamini/install/user/mise.sh"

  mkdir -p "$TREE/etc/systemd/system/multi-user.target.wants"
  ln -sfn /etc/systemd/system/omamini-gpu-detect.service \
    "$TREE/etc/systemd/system/multi-user.target.wants/omamini-gpu-detect.service"
done

# Verify opencode/mise fixes while both trees are present.
echo "== 2. Verify pre-AVX opencode and mise overrides =="
OPENCODE_CHECK="$SCRIPT_DIR/check-opencode-baseline.sh"
for TREE in "$LIVE" "$ROOT"; do
  BIN="$TREE/usr/local/bin/opencode"
  [[ -x "$BIN" ]] || { echo "FAIL: missing bundled opencode at $BIN" >&2; exit 1; }
  bash "$OPENCODE_CHECK" "$BIN"
  # The skel copy must exist and match exactly; no stale AVX copy allowed.
  SKEL="$TREE/etc/skel/.local/bin/opencode"
  if [[ -e "$SKEL" || -L "$SKEL" ]]; then
    [[ -f "$SKEL" ]] || { echo "FAIL: $SKEL exists but is not a regular file" >&2; exit 1; }
    cmp -s "$BIN" "$SKEL" || { echo "FAIL: $SKEL differs from $BIN (possible AVX/stale copy)" >&2; exit 1; }
  fi
  # No mise shim should hijack opencode.
  SHIM="$TREE/etc/skel/.local/share/mise/shims/opencode"
  [[ ! -e "$SHIM" ]] || { echo "FAIL: mise opencode shim present at $SHIM" >&2; exit 1; }
  # System mise config must not resolve opencode to node/latest.
  if grep -RInE '^\s*opencode\s*=|"opencode"\s*:' "$TREE/etc/mise" 2>/dev/null | grep -v '99-omamini-no-opencode.toml' | grep -q .; then
    echo "FAIL: opencode still configured in /etc/mise outside Omamini override" >&2
    grep -RInE '^\s*opencode\s*=|"opencode"\s*:' "$TREE/etc/mise" 2>/dev/null || true
    exit 1
  fi
  [[ -f "$TREE/etc/mise/conf.d/99-omamini-no-opencode.toml" ]] || { echo "FAIL: missing mise opencode override in $TREE" >&2; exit 1; }
  [[ -f "$TREE/etc/profile.d/omamini-path.sh" ]] || { echo "FAIL: missing PATH override in $TREE" >&2; exit 1; }
  EB="$TREE/usr/share/omamini/default/bash/env-bootstrap"
  if [[ -f "$EB" ]]; then
    grep -q 'omamini local bin before mise shims' "$EB" || { echo "FAIL: env-bootstrap not patched for /usr/local/bin precedence in $TREE" >&2; exit 1; }
  else
    echo "WARN: env-bootstrap not found in $TREE (skipping patch check)"
  fi
  UWSM_ENV="$TREE/usr/share/uwsm/env.d/10-omamini"
  if [[ -f "$UWSM_ENV" ]]; then
    grep -q '/usr/local/bin' "$UWSM_ENV" || { echo "FAIL: uwsm env not patched for /usr/local/bin in $TREE" >&2; exit 1; }
  else
    echo "WARN: uwsm env not found in $TREE (skipping patch check)"
  fi
  [[ -f "$TREE/usr/share/omamini/install/user/mise.sh" ]] || { echo "FAIL: missing mise.sh patch in $TREE" >&2; exit 1; }
  grep -q 'MISE_OFFLINE=true' "$TREE/usr/share/omamini/install/user/mise.sh" || { echo "FAIL: mise.sh not hardened for offline install in $TREE" >&2; exit 1; }
done

sync
umount "$ROOTMNT"

# ---------------------------------------------------------------------------
echo "== 3. Rebuild the live squashfs =="
rm -f airootfs-new.sfs
mksquashfs "$LIVE" airootfs-new.sfs \
  -noappend -no-progress -comp zstd -Xcompression-level 10 -b 1048576 \
  >mksquashfs.log 2>&1
echo "   airootfs-new.sfs rebuilt"

# ---------------------------------------------------------------------------
echo "== 4. Recompress the installed root image =="
zstd -T4 -10 -f omamini-root.img -o omamini-root-new.img.zst
zstd -t omamini-root-new.img.zst >/dev/null
echo "   zstd stream integrity OK"

# ---------------------------------------------------------------------------
echo "== 5. Install final-named files into the ISO source tree =="
cp -f airootfs-new.sfs          "$ARCHDIR/airootfs.sfs"
cp -f omamini-root-new.img.zst  "$ARCHDIR/omamini-root.img.zst"
cp -f "$BOOTINJECT/boot/syslinux/archiso_head.cfg"      isosource/boot/syslinux/
cp -f "$BOOTINJECT/boot/syslinux/archiso_sys-linux.cfg" isosource/boot/syslinux/
cp -f "$BOOTINJECT/boot/grub/grub.cfg"                  isosource/boot/grub/
cp -f "$REPO_ROOT/OMAMINI-README.txt"              isosource/

# ---------------------------------------------------------------------------
echo "== 6. Generate installer-compatible checksums =="
(
  cd "$ARCHDIR"
  sha256sum omamini-root.img.zst > omamini-root.img.zst.sha256
  sha512sum airootfs.sfs         > airootfs.sha512
)

# ---------------------------------------------------------------------------
echo "== 7. Verify checksums before packing =="
(
  cd "$ARCHDIR"
  sha256sum --check --strict omamini-root.img.zst.sha256
  sha512sum --check --strict airootfs.sha512
)

# ---------------------------------------------------------------------------
echo "== 7. Build isohybrid ISO =="
rm -f "$OUT"
xorriso -as mkisofs \
  -V 'OMAMINI_202611' \
  --modification-date='2026110504484900' \
  -isohybrid-mbr --interval:local_fs:0s-15s:zero_mbrpt,zero_gpt:"$SRC_ISO" \
  -partition_cyl_align off \
  -partition_offset 16 \
  --mbr-force-bootable \
  -append_partition 2 0xef --interval:local_fs:12726000d-12775151d::"$SRC_ISO" \
  -iso_mbr_part_type 0x00 \
  -c '/boot/syslinux/boot.cat' \
  -b '/boot/syslinux/isolinux.bin' \
  -no-emul-boot \
  -boot-load-size 4 \
  -boot-info-table \
  -isohybrid-gpt-basdat \
  -eltorito-alt-boot \
  -e 'boot/efi-boot.img' \
  -no-emul-boot \
  -o "$OUT" \
  isosource

# ---------------------------------------------------------------------------
echo "== 8. Verify built ISO =="
bash "$SCRIPT_DIR/verify-iso.sh" "$OUT"

echo "ISO_VERIFIED_OK: $OUT"
ls -lh "$OUT"
