# Omarchy Lite

A remastered, **offline-first** Omarchy 4.5.0 ISO for old x86-64 PCs with
small amounts of RAM and legacy integrated graphics.

This is not an official Omarchy edition. It is a local remaster of the official
`omarchy-4.5.0-x86.iso` that keeps the normal Omarchy desktop, theme, top bar,
and `SUPER + SPACE` launcher, while adding low-RAM defaults, a guided repair
agent, a bundled AI coding agent, and automatic legacy-GPU workarounds.

> **First boot note:** On the old Dell, the first boot from the USB can take a
> few minutes. The screen may stay black for **up to 3 minutes** before the
> mouse pointer appears and the desktop finishes loading. This is Mesa's
> software shader cache being built. Please wait it out — do not power off or
> reflash. Later boots are faster.

---

## Guided overview

### 1. Who this is for

- Old 2-core x86-64 machines, for example a 2008 Dell Inspiron 530s.
- Less than 2 GB RAM.
- Legacy Intel integrated graphics such as GMA 950 / 915 / 945 / G31 / X3100 /
  X4500.
- Machines with **no reliable internet connection** during setup.
- People who want normal Omarchy, not a completely different desktop.

### 2. What stays the same

- Omarchy launcher: `SUPER + SPACE` — unchanged.
- Omarchy theme, bar, notifications, and menus — unchanged.
- Normal Omarchy installer — unchanged.
- Stock boot entry — still available if the tuned one misbehaves.

### 3. What is added

| Feature | What it does |
|---|---|
| Low-RAM boot entry | Disables costly boot noise, uses `copytoram=n`, adds `mitigations=off` |
| Low-RAM desktop defaults | Animations off, blur/shadow off, `GDK_SCALE=1` |
| Correct colors on old GPUs | Real Mesa software GLES 3.2, color management off, one startup reload |
| Bundled AI agent (`opencode`) | Pre-AVX x86-64-v1 compatible CLI (no AVX/AVX2/AVX-512), built for Core 2 Duo-era CPUs; talks to OpenAI-compatible/Ollama endpoints |
| Guided agent | `omarchy-lite-agent` on `SUPER + ALT + A` |
| Automatic legacy GPU detection | Applies software-rendering workarounds only on old Intel GPUs |
| Safe Graphics Mode | Boot entry, TTY command, and agent menu option for black-screen recovery |
| Offline operation | No package downloads, no internet-dependent setup |

### 3a. Boot menu options

All of these options are intentionally kept on the USB. They are offline and
do not require reinstalling or changing the desktop.

| Boot option | What it is for |
|---|---|
| **Omarchy Lite - low RAM / old CPU** | Recommended default. Low-RAM boot settings plus Mesa software GLES with llvmpipe and the color fix. |
| **Omarchy Lite - 512MB RAM / very old PC** | Boots to a text console (`multi-user.target`) with no Hyprland/GUI, keeping memory use minimal. Good for very old 512MB machines; log in and run `omarchy-lite-agent` or start install manually. |
| **Omarchy Lite - Safe Graphics Mode** | Recovery entry for black screens or a failed graphics setup. Uses the same corrected software stack. |
| **Omarchy Lite - Correct Colors alternate (softpipe)** | Slower fallback that uses Mesa softpipe. Use this only if people still look blue in the default entry. |
| **Omarchy - stock settings** | The original Omarchy boot settings, unchanged. Useful for comparison or newer hardware. |
| **Omarchy install medium with speech** | Original accessibility boot option with speakup. |
| **Memtest86+ / UEFI Shell** | Present when supplied by the source ISO. |

Because the alternate entries are kept, you can compare them on real hardware
without reflashing. The default and Safe Graphics entries already include the
final color fix.

### 4. How the automatic GPU fix works

At boot, before the display manager starts, a systemd unit runs:

```text
/usr/local/bin/omarchy-lite-gpu-detect --system --quiet
```

It checks `lspci` and falls back to sysfs. If it finds a known legacy Intel GPU,
it writes:

- `~/.config/uwsm/env.d/60-intel-gles-override`
- `~/.config/uwsm/env.d/61-software-render`
- `~/.config/environment.d/omarchy-lite-gpu.conf`
- `/etc/environment.d/omarchy-lite-gpu.conf`
- `/etc/limine-entry-tool.d/omarchy-lite.conf` containing `mitigations=off`

The Mesa files contain:

```text
LIBGL_ALWAYS_SOFTWARE=1
GALLIUM_DRIVER=llvmpipe
GBM_ALWAYS_SOFTWARE=1
```

It then rebuilds the Limine entries with `limine-mkinitcpio` and
`limine-update`.

On a modern GPU, it does the opposite: it removes those files and leaves the
machine on full hardware acceleration. A newer PC is therefore not forced into
slow software rendering.

### 5. Use the AI agent

Omarchy Lite ships a lightweight **pre-AVX x86-64-v1** `opencode` CLI at
`/usr/local/bin/opencode`. It is built to run on Core 2 Duo / Pentium Dual-Core
CPUs (no AVX/AVX2/AVX-512) and works as an OpenAI-compatible chat client.

**Quick start**

- Press `SUPER + ALT + A` to open the Omarchy Lite guided agent, then choose
  **Launch OpenCode AI agent**.
- Or open a terminal and run:
  ```bash
  opencode
  ```

**Useful commands**

```bash
opencode --help                 # show usage
opencode --version              # show bundled client version
opencode --offline              # no network calls; confirms binary works offline
opencode "explain this error"   # one-shot prompt
```

Inside the interactive prompt:

```text
/help   show help
/model  show current model
/base   show current API base URL
/exit   quit
```

**Connect to the local OptiPlex Ollama server**

By default, `opencode` targets:

```text
http://10.10.10.1:11434/v1
```

That fits an Ollama/OpenAI-compatible server on the LAN. You can override it:

```bash
opencode --base http://10.10.10.1:11434/v1 --model llama3.2
# or
export OPENCODE_BASE_URL=http://10.10.10.1:11434/v1
export OPENCODE_MODEL=llama3.2
opencode
```

Supported env vars: `OPENCODE_BASE_URL`, `OLLAMA_HOST`, `OPENAI_BASE_URL`,
`OPENCODE_MODEL`, `OLLAMA_MODEL`, `OPENCODE_API_KEY`, `OPENAI_API_KEY`.

**Offline behavior**

- `opencode --help`, `--version`, and `--offline` work with no network.
- Actual AI responses require a reachable OpenAI-compatible endpoint (for example
  Ollama on `10.10.10.1`). If the network/server is unavailable, the client
  reports the error gracefully and stays usable.
- Omarchy Lite intentionally prevents `mise` from hijacking `opencode` and keeps
  `/usr/local/bin` ahead of mise shims so the pre-AVX binary is used.

### 6. Recovery

If Hyprland gives a black screen:

1. Reboot the USB and choose **Omarchy Lite - Safe Graphics Mode** from the boot
   menu.
2. On an installed system, press `Ctrl+Alt+F3`, log in, and run:
   ```bash
   omarchy-lite-safe-mode
   ```
3. Or open the guided agent with `SUPER + ALT + A` and choose:
   ```text
   Repair legacy GPU (offline Safe Graphics Mode)
   ```

`omarchy-lite-safe-mode` forces llvmpipe, re-runs the GPU fix, and restarts the
display manager. It does not need internet.

---

## Repository contents

```text
.
├── README.md                       # this guided description
├── OMARCHY-LITE-README.txt         # plain-text copy placed on the ISO root
├── LICENSE                         # MIT for repo-authored files
├── checksums/
│   └── omarchy-lite.iso.sha256     # SHA-256 of the published build
├── bootinject/
│   └── boot/
│       ├── grub/grub.cfg
│       └── syslinux/archiso_head.cfg
│       └── syslinux/archiso_sys-linux.cfg
├── inject/
│   ├── etc/
│   │   ├── environment.d/
│   │   ├── skel/
│   │   │   ├── .config/hypr/
│   │   │   └── .config/omarchy/
│   │   └── systemd/system/
│   └── usr/
│       ├── local/bin/
│       └── share/omarchy-lite/
├── scripts/
│   ├── prepare-workdir.sh          # verify + extract official ISO
│   ├── build-iso.sh                # inject, repack, checksum, build, verify
│   ├── verify-iso.sh               # verify a built ISO
│   └── flash-usb.sh                # guarded USB writer
└── docs/
    ├── HOW-WE-MADE-IT.md           # detailed build notes / chronology
    ├── HARDWARE-SUPPORT.md         # detected GPUs and PCI IDs
    └── TROUBLESHOOTING.md          # common failure paths
```

The 6.3 GB ISO itself is **not committed** to git. Build it locally with the
scripts below.

---

## Build it yourself

### Prerequisites

On an Arch/Omarchy machine:

```bash
sudo pacman -S --needed xorriso squashfs-tools zstd jq rsync bubblewrap
```

You also need the official ISO:

```text
omarchy-4.5.0-x86.iso
SHA-256: 5d6288bc57f96f6231719830457582c846a2291985201c36a9a7d1216978b00f
```

### 1. Prepare the work directory

```bash
export SRC_ISO=/path/to/omarchy-4.5.0-x86.iso
./scripts/prepare-workdir.sh
```

This verifies the source ISO, extracts it to `../omarchy-remaster/isosource`,
unpacks the live squashfs, decompresses the installed root image, and copies the
repo's injection files into the work directory.

### 2. Build and verify

```bash
./scripts/build-iso.sh
```

The script:

1. injects the offline fixes into the live tree and installed root image,
2. rebuilds `airootfs.sfs`,
3. recompresses `omarchy-root.img.zst`,
4. regenerates checksums in the exact format the installer expects,
5. builds a BIOS+UEFI isohybrid ISO,
6. mounts the ISO and re-verifies both checksum files.

Expected output:

```text
ISO_VERIFIED_OK: .../omarchy-lite.iso
```

### 3. Optional standalone verification

```bash
./scripts/verify-iso.sh ../omarchy-remaster/omarchy-lite.iso
```

### 4. Flash to USB

Put the USB device in place, check `lsblk`, then run:

```bash
USB_DEV=/dev/sdX CONFIRM_USB=YES ./scripts/flash-usb.sh ../omarchy-remaster/omarchy-lite.iso
```

The script refuses to write unless the device reports as a SanDisk Cruzer by
default. Override `EXPECTED_VENDOR` / `EXPECTED_MODEL` for another stick.

---

## Install

1. Boot the target machine and press `F12` on Dell to choose the USB.
2. Select **Omarchy Lite - low RAM / old CPU**.
3. Run the normal Omarchy installer.
4. Point the installer at the internal disk, **not** the USB stick.
5. Reboot.

On the old GPU, the first boot should automatically write the software
rendering overrides before SDDM starts.

---

## Published build checksum

```text
7f808bde21ddecaba9933ca6c8f1426bcf72d92e29c3690949fa5f209703f61e  omarchy-lite.iso
```

This hash is for the build described in `docs/HOW-WE-MADE-IT.md`. Any rebuild
from source will produce a different hash because squashfs/zstd timestamps and
metadata are not byte-reproducible here.

---

## Limitations / non-goals

- No official Omarchy Lite upstream exists; this is a local remaster.
- XFCE + LightDM is **not bundled**. It is not in the offline package mirror and
  would add roughly 1 GB plus version-matched packages. Safe Graphics Mode is
  the offline fallback instead.
- `opencode` can run offline, but `/auth` or provider API calls need internet.
- The tuned boot entry uses `mitigations=off`; use the stock entry if you prefer
  normal CPU security mitigations.
- Deep changes to `/usr/share/omarchy/` are intentionally avoided in this
  source tree; user configuration is injected through `/etc/skel` and systemd.

---

## Credits

Built on [Omarchy](https://omarchy.org/), Arch Linux, Hyprland, Mesa, SDDM,
Limine, and [OpenCode](https://opencode.ai/). This repository only contains the
remaster scripts, configuration, and documentation.
