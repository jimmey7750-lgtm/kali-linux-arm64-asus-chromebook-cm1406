# Contributing to Kali Tarkin

Thank you for your interest in improving Kali Tarkin. This document explains how to work on the
project and the rules you must respect.

## Principles (non-negotiable)

1. **Never write to the internal eMMC.** Any destructive operation must re-verify, at every step,
   that the target is a USB/external disk that passed `tarkin_is_safe_usb_disk`. The reference
   helper `scripts/lib/chromeos.sh` already enforces this; do not weaken it.
2. **Do not replace the ChromeOS kernel or bootloader.** The boot mechanism is the one from the
   reference project (ChromeOS external boot + signed ChromeOS kernel on `/dev/sdX1`). A new
   bootloader or an arbitrary Kali kernel may only be introduced with concrete technical proof it
   is required *and* that ChromeOS stays intact.
3. **Keep Kali a real Kali ARM64.** Do not present Arch Linux as Kali. Use `apt`/`dpkg`, not
   `pacman`, in the final system.
4. **Never disable cryptographic verification.** APT signature checks, rootfs SHA-256/GPG checks
   and kernel signature checks must stay on. Do not add `ALLOW_*` escape hatches to the default
   path; when such a flag exists it must be opt-in and loudly logged.
5. **Never commit private keys.** The ChromeOS developer signing keys are fetched from the device
   at install time. Do not store any private key in the repository.

## Attribution

This project adapts the MIT-licensed reference
[boot-arch-linux-on-CM1406-asus-without-using-ssh](https://github.com/codebutnotnerd/boot-arch-linux-on-CM1406-asus-without-using-ssh)
(v1.60). When you modify a file derived from that project, keep its logic, add a header comment
explaining the Kali-specific change, and update `LICENSE` if you add newly adapted files.

## Development setup

You need ShellCheck, shfmt and Bats to run the test suite:

```sh
sudo apt install shellcheck shfmt bats        # or: brew install shellcheck shfmt bats-core
```

Run the checks locally before opening a pull request:

```sh
bash tests/run.sh            # shellcheck + shfmt + bats (mocked, no hardware writes)
```

The tests use a mock `/sys`/`/proc` environment under `tests/mocks/` and never touch real disks.

## Coding style

- `#!/bin/bash` with `set -euo pipefail` where it will not break resume logic; the install
  pipeline keeps `set -e` plus an `ERR`/`EXIT` trap for clean resume state.
- Use `tarkin_*`, `kali_*`, `kt_*` prefixes for functions to avoid collisions.
- Prefer the helpers in `scripts/lib/` over re-implementing device/USB/boot logic.
- Log to `STDOUT` for user progress and to `$LOG` for the machine-readable trace.
- Keep messages in plain language; the user may not be a Linux expert.

## Pull requests

- State which CM1406 hardware you tested on (or mark the change as untested).
- Update `CHANGELOG.md` and `docs/` as needed.
- Keep the two-command install working: `preflight-cm1406.sh` must never write, `install.sh` must
  remain resumable.
