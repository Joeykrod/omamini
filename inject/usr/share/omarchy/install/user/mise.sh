#!/bin/bash
# Build the lazy shims for Omarchy's default tools and the account dispatchers,
# both declared by /etc/mise/conf.d, without resolving versions over the network.
# In offline / pre-AVX Omarchy Lite installs, mise tool/plugin resolution can
# fail (no network, or opencode intentionally disabled). This must not fail the
# installer finalization.

set -uo pipefail

offline=0
case "${MISE_OFFLINE:-}" in
  1|true|yes|TRUE|YES) offline=1 ;;
esac

if ! command -v mise >/dev/null 2>&1; then
  exit 0
fi

# Never do online tool/plugin installs here. Reshim only uses local config.
export MISE_OFFLINE=true

if (( offline )); then
  mise reshim --system >/dev/null 2>&1 || true
  mise reshim >/dev/null 2>&1 || true
  exit 0
fi

# Even when not explicitly offline, keep this step non-fatal and network-free.
mise reshim --system >/dev/null 2>&1 || true
mise reshim >/dev/null 2>&1 || true
exit 0
