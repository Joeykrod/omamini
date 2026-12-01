#!/usr/bin/env bash
# Omarchy Lite: remove mise opencode hijack from a live/installed tree.
# Called by build-iso.sh for both live and root image trees.
set -euo pipefail
TREE=${1:?tree path required}

# Remove any opencode shims that could resolve to node/AVX builds.
rm -f "$TREE/etc/skel/.local/share/mise/shims/opencode" \
      "$TREE/usr/local/share/mise/shims/opencode" 2>/dev/null || true
find "$TREE/home" -path '*/.local/share/mise/shims/opencode' -delete 2>/dev/null || true
find "$TREE/root" -path '*/.local/share/mise/shims/opencode' -delete 2>/dev/null || true

# Remove opencode from system mise tool config; our override disables it.
if [[ -f "$TREE/etc/mise/conf.d/omarchy-tools.toml" ]]; then
  sed -i '/^opencode[[:space:]]*=/d' "$TREE/etc/mise/conf.d/omarchy-tools.toml"
fi

# Ensure /usr/local/bin is early in PATH for UWSM session env bootstrap.
UWSM_ENV="$TREE/usr/share/uwsm/env.d/10-omarchy"
if [[ -f "$UWSM_ENV" ]] && ! grep -q 'omarchy-lite-path' "$UWSM_ENV"; then
  cat >>"$UWSM_ENV" <<'EOF'

# Omarchy Lite: bundled pre-AVX binaries must win over mise shims.
case ":$PATH:" in
  *:/usr/local/bin:*) ;;
  *) export PATH="/usr/local/bin${PATH:+:$PATH}" ;;
esac
EOF
fi

# Ensure env-bootstrap puts /usr/local/bin before mise shims for login shells.
EB="$TREE/usr/share/omarchy/default/bash/env-bootstrap"
if [[ -f "$EB" ]] && ! grep -q 'omarchy-lite local bin before mise shims' "$EB"; then
  python3 - <<'PY' "$EB"
import sys
p=sys.argv[1]
s=open(p).read()
old='''# User-level tool paths, appended so system binaries keep precedence. This is
# what lets login shells (ssh, bash -lc) and the uwsm session find mise-managed
# tools without an interactive rc. Keep these directories in sync with the PAM
# PATH line from install/config/ssh-command-path.sh, which covers SSH commands
# that run no shell setup at all.
case ":$PATH:" in
  *":$HOME/.local/share/mise/shims:"*) ;;
  *) PATH="${PATH:+$PATH:}$HOME/.local/share/mise/shims" ;;
esac
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) PATH="${PATH:+$PATH:}$HOME/.local/bin" ;;
esac
export PATH'''
new='''# omarchy-lite local bin before mise shims: keep bundled pre-AVX binaries first.
case ":$PATH:" in
  *:/usr/local/bin:*) ;;
  *) PATH="/usr/local/bin${PATH:+:$PATH}" ;;
esac

# User-level tool paths, appended so system binaries keep precedence. This is
# what lets login shells (ssh, bash -lc) and the uwsm session find mise-managed
# tools without an interactive rc. Keep these directories in sync with the PAM
# PATH line from install/config/ssh-command-path.sh, which covers SSH commands
# that run no shell setup at all.
case ":$PATH:" in
  *":$HOME/.local/share/mise/shims:"*) ;;
  *) PATH="${PATH:+$PATH:}$HOME/.local/share/mise/shims" ;;
esac
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) PATH="${PATH:+$PATH:}$HOME/.local/bin" ;;
esac
export PATH'''
if old in s:
    open(p,'w').write(s.replace(old,new))
PY
fi

# Remove stale opencode copies outside /usr/local/bin (mise shims, skel dupes handled below).
find "$TREE" -path '*/bin/opencode' -not -path "$TREE/usr/local/bin/opencode" -not -path '*/proc/*' -print -delete 2>/dev/null || true

# Keep a single canonical bundled binary at /usr/local/bin/opencode.
if [[ -f "$TREE/usr/local/bin/opencode" ]]; then
  install -Dm755 "$TREE/usr/local/bin/opencode" "$TREE/etc/skel/.local/bin/opencode"
fi
