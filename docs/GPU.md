# GPU.md — Mali-G57 MC2 under Kali (EXPERIMENTAL)

> **Status: experimental.** GPU acceleration on the CM1406 under Kali is *not* claimed to
> work. Everything in this document has a software-rendering fallback, and the desktop
> must start without acceleration.

## What the hardware is

- GPU: **ARM Mali-G57 MC2** (MediaTek MT8189 SoC).
- Kernel driver: `panthor` (bundled in the ChromeOS kernel — we reuse it untouched).
- Userspace: the ChromeOS `libmali` blob (Bifrost/Valhall userspace driver + EGL/GLES).

## Why it is experimental

Under Arch (reference project) the GPU desktop worked via ChromeOS `libmali`. Under Kali
the ABI expectations differ (glibc vs musl is not the issue — both are glibc — but the
Mesa/EGL loader, XDG portals and Wayland compositor versions are). We therefore:

1. **Stage, never ship**: at install time `hardware/gpu/libmali-stage.sh` copies the
   `libmali` blob **from the ChromeOS installation already on the device** into
   `/usr/lib/kali-tarkin/libmali/` on the stick. Nothing is downloaded; nothing is
   committed to the repository.
2. **Opt-in at first boot**: `gpu-setup` links the blob in **only** when the Hyprland
   profile was chosen. XFCE never depends on it.
3. **Verify, don't assume**: `tarkin-gpu-check` reports only what it can actually
   observe (DRM device, bound driver, EGL evidence). It never says "GPU works" without
   evidence.

## Verifying yourself

```sh
tarkin-gpu-check            # full report
tarkin-gpu-check --quiet    # one line
```

Interpretation:

- `[OK] DRM device` + `panthor` bound → KMS/display pipeline is there.
- `[OK] EGL acceleration detected` → userspace acceleration usable (still experimental).
- `[WARN] GPU acceleration NOT verified` → you are on software rendering; that is the
  supported fallback, not a failure.

## Enabling the experimental path

```sh
sudo kali-tarkin-desktop hyprland
```

This installs Hyprland, runs `gpu-setup`, and disables the console session. Start it
with `tarkin-session hyprland`. If it fails to start, fall back:

```sh
sudo kali-tarkin-desktop xfce       # stable desktop
# or
sudo kali-tarkin-desktop terminal   # lightest
```

## Licensing note

The `libmali` blob is proprietary ARM/ChromeOS firmware. It is copied from the user's own
device at install time under the terms already governing that ChromeOS installation; it
is **not redistributed** by this repository.
