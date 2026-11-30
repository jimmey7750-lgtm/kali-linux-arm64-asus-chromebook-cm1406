# DEVELOPMENT.md — Working on Kali Tarkin

## Repository layout

```
install.sh              entry point → install/go.sh (device selection) → install/install-usb.sh
install/                pipeline modules: go, install-usb, rootfs, kernel, storage,
                        configure-kali, finalize
scripts/                standalone tools (preflight, verify, repair, diagnostics)
scripts/lib/            shared libraries (chromeos = reference port, storage, boot,
                        hardware, security, logging, config)
config/                 YAML profiles (cm1406, hardware, storage, packages, desktop)
rootfs/                 systemd units + tarkin-* tools copied onto the stick
hardware/               per-component adapters (wifi, audio, gpu, display, keyboard,
                        touchpad) — copied to the stick at install time
desktop/                XFCE / Hyprland / terminal installers
docs/                   user + technical documentation
tests/                  bats tests + mocks (never touch real disks)
```

## Relationship to the reference project

`scripts/lib/chromeos.sh` is a faithful port of the reference `lib-chromeos.sh`
(MIT, v1.60, commit `f2dbc48`). Keep its logic intact; when you change behaviour,
update the header comment and `LICENSE`. Boot/signing/storage logic changes must be
justified in the PR — boot compatibility outranks genericity.

## Development workflow

```sh
# syntax + static checks
for f in $(find . -name '*.sh' -not -path './.git/*'); do bash -n "$f"; done
shellcheck -x install.sh install/*.sh scripts/*.sh scripts/lib/*.sh

# tests (mocked; no hardware, no root required for unit tests)
bash tests/run.sh
```

### Adding a hardware quirk

1. Put the logic in `hardware/<component>/`.
2. Reference it from `config/hardware.yaml` with an honest status value.
3. Add a mocked test under `tests/hardware/`.
4. Update the matrix in `docs/HARDWARE.md`.

### Changing the install pipeline

- One step = one `mark_done` in `install/install-usb.sh`; resume correctness depends on
  the `STICK_STEPS`/`FS_STEPS` lists — update them when adding steps.
- Never make a step destructive before its confirmation/safety checks.

## Test conventions

- Tests use `tests/mocks/` fake `/sys`, `/proc`, `crossystem`, `rootdev`, `cgpt`,
  `futility` — see `tests/run.sh`.
- **No test may write to a real block device.** Destructive operations are tested
  against mocks only.
- CI (`.github/workflows/`) runs shellcheck, shfmt and bats on every push.

## Status vocabulary (use it in docs and PRs)

`verified` · `works-on-reference` · `adapted-untested` · `experimental` · `non-functional`
