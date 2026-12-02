# Troubleshooting

## First boot is black for a few minutes

This is expected on the old Dell. Mesa is building its software shader cache,
and the screen can stay black for **up to 3 minutes** before the mouse pointer
appears and the desktop loads. Do not power off or reflash during this time.
Subsequent boots are faster.

## System has only ~512MB RAM

Boot the USB and choose **Omarchy Lite - 512MB RAM / very old PC**. It boots
to a text console (`systemd.unit=multi-user.target`) instead of starting
Hyprland/SDDM, which keeps RAM use much lower. After login you can run
`omarchy-lite-agent` for guided checks, or start the Omarchy installer
manually when ready.

## Installer says "install medium is corrupt"

This was the original checksum-format bug.

The installer runs:

```bash
cd /run/archiso/bootmnt/arch/$(uname -m)
sha256sum --check --strict omarchy-root.img.zst.sha256
```

The checksum file must look like:

```text
<64-hex-hash>  omarchy-root.img.zst
```

not a bare hash. Verify the ISO:

```bash
./scripts/verify-iso.sh omarchy-lite.iso
```

If it fails, rebuild with `scripts/build-iso.sh`. Do not hand-edit the checksum
files.

---

## Black screen after install on the old Dell

Try, in order:

1. Reboot and choose **Omarchy Lite - Safe Graphics Mode** from the USB boot
   menu.
2. From a TTY: `Ctrl+Alt+F3`, log in, then:
   ```bash
   omarchy-lite-safe-mode
   ```
3. If SDDM does not come back:
   ```bash
   sudo systemctl restart sddm
   ```
   or reboot.

Check the log:

```bash
tail -50 /var/log/omarchy-lite-gpu.log
```

---

## New PC is slow / stuck in software rendering

Run:

```bash
sudo omarchy-lite-gpu-detect --system --force
```

On modern hardware the detector removes the legacy overrides and Limine
drop-in. Then reboot.

---

## Colors look blue/wrong, like a color-blind filter

This means red and blue are being swapped. The old workaround faked a GLES
version on a GPU that only had GLES 2.0, so Hyprland used a channel-swizzle
path the driver could not provide.

The fixed ISO now uses Mesa's real software GLES 3.2 stack instead:

```text
LIBGL_ALWAYS_SOFTWARE=1
GALLIUM_DRIVER=llvmpipe
GBM_ALWAYS_SOFTWARE=1
```

It also disables Hyprland color management and reloads once at startup.

For an already-installed machine, open the guided agent with
`SUPER + ALT + A` and choose **Fix blue/incorrect colors (old GPU)**, then log
out and back in.

If booting the USB still shows blue people, choose
**Omarchy Lite - Correct Colors alternate (softpipe)** from the boot menu. It
is slower but uses a different software driver.

No reboot into a network, package download, or internet connection is needed.

---

## OpenCode / AI agent will not start

The bundled pre-AVX x86-64-v1 AI client is at:

```text
/usr/local/bin/opencode
```

Try it directly:

```bash
/usr/local/bin/opencode --version
/usr/local/bin/opencode --offline
/usr/local/bin/opencode --help
```

If you see `Illegal instruction (core dumped)`, the bundled binary is not truly
pre-AVX. Rebuild with a verified pre-AVX binary at `inject/usr/local/bin/opencode`
(or pass `OPENCODE_BIN=...` to `prepare-workdir.sh`). The build now fails if
`objdump` detects AVX/AVX2/AVX-512 instructions.

If you see mise errors like:

```text
failed to resolve configured install dependency 'node@latest' for 'opencode@latest' while offline
```

then `opencode` is resolving through a mise shim. Omarchy Lite should prevent
this by disabling opencode in system mise config and prepending `/usr/local/bin`
ahead of mise shims. Check:

```bash
command -v opencode
echo "$PATH"
/usr/local/bin/opencode --version
```

The guided agent (`SUPER + ALT + A`) always launches `/usr/local/bin/opencode`
directly.

## How to use the AI agent

- Guided UI: `SUPER + ALT + A` -> **Launch OpenCode AI agent**.
- Terminal: `opencode`
- One-shot: `opencode "summarize this error"`
- Offline self-test: `opencode --offline`

Default endpoint is `http://10.10.10.1:11434/v1` (Ollama/OpenAI-compatible).
Override with:

```bash
opencode --base http://10.10.10.1:11434/v1 --model llama3.2
# or env vars
export OPENCODE_BASE_URL=http://10.10.10.1:11434/v1
export OPENCODE_MODEL=llama3.2
```

AI responses require a reachable endpoint; `--help/--version/--offline` do not.

---

## SUPER + SPACE launcher changed

It should not. Omarchy Lite only adds `SUPER + ALT + A`.

If the launcher is missing, the Hyprland user config may be incomplete. Restore
from stock Omarchy with:

```bash
omarchy refresh hyprland
```

Then reapply the Omarchy Lite low-RAM profile from the guided agent if needed.

---

## USB will not boot on legacy BIOS

Check that the ISO was written with `dd`, not merely copied as a file.

Check the USB partition table:

```bash
sudo fdisk -l /dev/sdX
```

Expected layout:

```text
/dev/sdX1  *          64 13146607 13146544 6.3G  0 Empty
/dev/sdX2       13146608 13195759    49152  24M ef EFI (FAT-12/16/32)
```

If the first partition is not bootable or the EFI partition is missing, reflash:

```bash
USB_DEV=/dev/sdX CONFIRM_USB=YES ./scripts/flash-usb.sh omarchy-lite.iso
```

---

## Build fails because the root image is mounted read-only

`build-iso.sh` needs to mount `omarchy-root.img` read-write. It always unmounts
and remounts the loop fresh because a loop device first mounted read-only cannot
be remounted read-write.

If a stale mount exists:

```bash
sudo umount /mnt/omarchy-root 2>/dev/null || true
```

Then rerun the build.

---

## I do not want `mitigations=off`

Use the **Omarchy - stock settings** boot entry, or remove:

```text
/etc/limine-entry-tool.d/omarchy-lite.conf
```

then run:

```bash
sudo limine-update
```

Note that the GPU detector may recreate that drop-in on detected legacy
hardware. On modern hardware it removes it.
