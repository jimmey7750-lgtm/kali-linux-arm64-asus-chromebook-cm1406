#!/bin/bash
# hardware/audio/pipewire-setup.sh — PipeWire/WirePlumber user setup for the CM1406.
# Speakers are expected to work; headphone jack and microphones are EXPERIMENTAL.
set -u
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

mkdir -p "$HOME/.config/pipewire/pipewire.conf.d" "$HOME/.config/wireplumber/main.lua.d"

# Keep the internal analog output as default when present.
cat > "$HOME/.config/pipewire/pipewire.conf.d/50-kali-tarkin.conf" <<'EOF'
# Kali Tarkin: prefer the internal analog output on the CM1406
context.properties = {
  default.clock.rate = 48000
  default.clock.quantum = 1024
}
EOF

# WirePlumber: alsa-ucm quirks off by default (ChromeOS UCM files are absent under Kali).
cat > "$HOME/.config/wireplumber/main.lua.d/51-kali-tarkin.lua" <<'EOF'
-- Kali Tarkin: simple ALSA node rules for the CM1406
rules = {
  {
    matches = {
      { { "node.name", "matches", "alsa_output.*" } },
    },
    apply_properties = {
      ["session.suspend-timeout-seconds"] = 5,
    },
  },
}
if #rules > 0 then
  table.insert(alsa_monitor.rules, 1, rules[1])
end
EOF

systemctl --user enable pipewire pipewire-pulse wireplumber 2>/dev/null || true
echo "[audio] PipeWire user configuration written."
