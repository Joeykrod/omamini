OMARCHY LITE - old CPU / low RAM build
======================================

Based on official Omarchy 4.5.0 x86_64 ISO, reconfigured for old 2-core
x86-64 PCs with less than 2 GB of RAM. The Omarchy launcher (Super+Space),
top bar, and theme are unchanged.

FIRST BOOT NOTE
---------------
The first boot from the USB can take a few minutes on the old Dell. The screen
may stay black for up to 3 minutes before the mouse appears and the desktop
loads, while Mesa builds its software shader cache. Please wait — do not power
off or reflash. Later boots are faster.

WHAT IS DIFFERENT
-----------------
* Boot menu default: "Omarchy Lite - low RAM / old CPU"
  - mitigations=off for old CPUs
  - quiet splash removed so boot errors are visible
  - copytoram=n retained (keeps RAM use low)
  - All boot options are kept intentionally so they can be compared on real
    hardware without reflashing:
      * Omarchy Lite - low RAM / old CPU (recommended default)
      * Omarchy Lite - 512MB RAM / very old PC (text console, no GUI; for ~512MB)
      * Omarchy Lite - Safe Graphics Mode (black-screen recovery)
      * Omarchy Lite - Correct Colors alternate (softpipe, slower fallback)
      * Omarchy - stock settings (original behavior)
      * Omarchy install medium with speech
      * Memtest86+ / UEFI Shell when supplied by the source ISO

* Low-RAM graphics settings applied to installed system:
  - Hyprland animations disabled
  - blur/shadow off
  - GDK_SCALE 1 instead of 2 (much smaller framebuffers)
  - Correct colors on old GPUs: real Mesa software GLES 3.2 (no fake version),
    Hyprland color management disabled, and one startup reload applied

* Automatic, fully offline legacy GPU detection:
  - Intel GMA 950 / 915 / 945 / G31 / X3100 / X4500 and similar GPUs are
    detected via lspci/sysfs at boot.
  - On those GPUs only: LIBGL/GALLIUM/GBM software rendering, split-monitor-
    workspaces plugin disabled, and the Limine mitigations=off boot tweak
    are applied.
  - On modern GPUs: nothing is applied; full GPU acceleration is preserved.
  - No network, package download, or internet connection is required.

* Terminal agent (two tools), bound to Super+Alt+A:
  - omarchy-lite-agent : guided setup/repair menu (gum TUI)
  - opencode           : OpenCode AI coding agent, bundled pre-AVX x86-64
                         binary required (Core 2 Duo / no AVX). Build/verify
                         scripts reject AVX/AVX2/AVX-512 binaries. mise
                         opencode hijack is disabled for offline safety.

INSTALL
-------
Boot the USB (F12 on Dell), choose the "Omarchy Lite" entry, then run the
normal Omarchy installer. It installs to the internal disk; do NOT point it
at the USB stick.

AFTER INSTALL
-------------
* Super+Space  -> Omarchy launcher (unchanged)
* Super+Alt+A  -> Omarchy Lite guided agent
* `omarchy agent` or terminal `opencode` -> launches bundled pre-AVX AI agent

USING THE AI AGENT (opencode)
-----------------------------
The bundled `opencode` is a lightweight pre-AVX x86-64-v1 CLI (works on Core 2
Duo / Pentium Dual-Core; no AVX/AVX2/AVX-512). It talks to OpenAI-compatible
chat endpoints and defaults to the local OptiPlex Ollama server:

  http://10.10.10.1:11434/v1

Quick start:
  opencode --help
  opencode --version
  opencode --offline
  opencode --base http://10.10.10.1:11434/v1 --model llama3.2
  opencode "explain this boot error"

Interactive commands: /help, /model, /base, /exit

Environment overrides:
  OPENCODE_BASE_URL / OLLAMA_HOST / OPENAI_BASE_URL
  OPENCODE_MODEL / OLLAMA_MODEL
  OPENCODE_API_KEY / OPENAI_API_KEY (optional)

Offline behavior:
  --help/--version/--offline work with no network. AI responses need a reachable
  OpenAI-compatible endpoint; connection errors are reported gracefully.

RECOVERY
--------
If the screen is black or Hyprland will not start:
* From a TTY (Ctrl+Alt+F3):  omarchy-lite-safe-mode
* From the Omarchy Lite agent menu: "Repair legacy GPU (offline Safe Graphics Mode)"
* From the USB boot menu: "Omarchy Lite - Safe Graphics Mode"

Logs:
* /var/log/omarchy-lite-gpu.log (system-wide)
* ~/.local/state/omarchy-lite/gpu-setup.log (per user)
