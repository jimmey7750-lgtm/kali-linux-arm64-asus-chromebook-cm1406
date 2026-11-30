# AUDIO.md — Audio on the CM1406

Status: speakers **adapted-untested**; headphone jack and microphones **experimental**.

## Stack

- Kernel: ChromeOS ALSA driver (reused).
- Server: **PipeWire** + **WirePlumber** (installed with every profile).
- Compatibility: `pipewire-pulse` provides the PulseAudio API (`pactl`, most apps).

## User configuration

Written by `hardware/audio/pipewire-setup.sh`:

- `~/.config/pipewire/pipewire.conf.d/50-kali-tarkin.conf` — 48 kHz, sane quantum.
- `~/.config/wireplumber/main.lua.d/51-kali-tarkin.lua` — simple ALSA rules.

PipeWire user services are enabled for the console session.

## Testing

```sh
tarkin-audio-test
```

It lists cards/sinks, then runs a 3-second left/right tone via `speaker-test`
(`apt install alsa-utils` if missing).

## Headphone jack / microphone — EXPERIMENTAL

ChromeOS uses UCM (ALSA use-case) files that are **not** shipped under Kali, so jack
detection and microphone routing may not behave. Workarounds:

```sh
# force output to headphones (when the sink exists)
pactl set-sink-port @DEFAULT_SINK@ headphones
# list ports
pactl list sinks short
```

Do not report jack/mic as broken *or* working without a real test — update the matrix
in [HARDWARE.md](HARDWARE.md).

## Bluetooth audio — EXPERIMENTAL

```sh
bluetoothctl          # pair your headset
pactl list short sinks | grep bluez
```

## Troubleshooting

```sh
systemctl --user status pipewire pipewire-pulse wireplumber
tarkin-diag           # includes the audio section
```
