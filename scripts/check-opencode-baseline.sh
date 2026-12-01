#!/usr/bin/env bash
# Verify an opencode binary is safe for pre-AVX x86-64 CPUs (Core 2 Duo).
# Fails if disassembly contains AVX/AVX2/AVX-512 register/instruction usage.
set -euo pipefail

BIN=${1:-}
if [[ -z "$BIN" || ! -f "$BIN" ]]; then
  echo "Usage: $0 /path/to/opencode" >&2
  exit 2
fi

for cmd in objdump file; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "Missing required command: $cmd" >&2; exit 1; }
done

echo "== opencode binary check: $BIN =="
file "$BIN"

# Scan for AVX/AVX2/AVX-512 registers and common AVX-only mnemonics.
# This catches ymm/zmm registers and v* instructions that require AVX.
BAD=$(objdump -d "$BIN" | grep -nE '%ymm|%zmm|\bvzeroupper\b|\bvextract[if]128\b|\bvinsert[if]128\b|\bvperm2[if]128\b|\bvpbroadcast|vmaskmov|vbroadcast' | head -20 || true)
if [[ -n "$BAD" ]]; then
  echo "FAIL: AVX/AVX2/AVX-512 instructions detected in $BIN" >&2
  echo "$BAD" >&2
  echo "This binary will SIGILL on pre-AVX CPUs (Pentium Dual-Core/Core 2 Duo)." >&2
  exit 1
fi

# Also reject x86-64-v2/v3 ELF markers if present in notes (best effort).
if command -v readelf >/dev/null 2>&1; then
  readelf -W -n "$BIN" 2>/dev/null | grep -i 'x86-64-v[23]' && {
    echo "FAIL: ELF notes indicate x86-64-v2/v3 requirement" >&2
    exit 1
  } || true
fi

echo "OK: no AVX/AVX2/AVX-512 instructions detected"
