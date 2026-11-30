# Security Policy — Kali Tarkin

## Supported versions

| Version | Supported |
|---------|-----------|
| 1.0.x   | ✅ Yes    |
| < 1.0   | ❌ No     |

## Threat model and guarantees

Kali Tarkin is an installer that runs **on the Chromebook itself**, in ChromeOS Developer Mode.
It writes only to a user-selected **external USB/SSD disk** and to a temporary directory under
`/var/tmp`. It never writes to the internal eMMC, never modifies the ChromeOS kernel, and never
disables signature checks.

### What is protected

- **Internal storage is read-only to the installer.** `scripts/lib/chromeos.sh::tarkin_is_safe_usb_disk`
  rejects the eMMC (`*mmcblk*`), non-USB disks, the disk returned by `rootdev`, and any disk that
  hosts a ChromeOS system folder (`/`, `/usr/local`, `/home`, `/var`, `/mnt/stateful_partition`).
- **No private keys leave the device.** ChromeOS developer signing keys are read from
  `/usr/share/vboot/devkeys` on the device at install time. They are never uploaded, never stored
  in this repository, and never printed in logs.
- **Every download is verified.** The Kali rootfs is checked with SHA-256 (`SHA256SUMS`) and, when
  available, a GPG detached signature (`SHA256SUMS.gpg`). The ChromeOS kernel blob is verified with
  `futility vbutil_kernel --verify` after signing and after being written to the stick.
- **APT stays cryptographically honest.** The Kali apt sources use HTTPS and standard keyring
  verification. The install never sets `Acquire::AllowInsecureRepositories` or disables GPG checks.
- **No SSH dependency.** The install runs in VT2; it does not open a network listener or rely on SSH.

### What the user must understand

- **Developer Mode reduces the device's physical security.** Anyone with physical access can boot
  another OS. That is the whole point of `Ctrl+U`; it is also a risk you accept by enabling it.
- **`sudo` on the stick.** The created user can `sudo` (wheel group). The root account is locked by
  default. Do not ship the stick with a known password.
- **GPU/Wayland experimental code.** The Mali-G57 desktop path loads the ChromeOS `libmali`. Treat
  it as untrusted third-party firmware loaded at the user's explicit choice.

## Reporting a vulnerability

Please report security issues **privately** by opening a GitHub Security Advisory (preferred) or by
emailing the maintainers — do **not** open a public issue for vulnerabilities. Include:

- The exact step that triggers the problem.
- Whether it can write to the internal eMMC or disable a verification check.
- A minimal reproduction on a CM1406 (or a mocked test under `tests/mocks/`).

We will acknowledge within 7 days and coordinate a fix and disclosure.
