#!/usr/bin/env bash
set -euo pipefail

# Builds a runtime-payload bundle only. It does not build or modify the APK.
# Runtime components are downloaded from their upstream GameNative distribution
# URLs; repository-owned assets are copied from this checkout.

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
OUT_DIR="${1:-$ROOT/dist}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

command -v curl >/dev/null || { echo "Missing dependency: curl" >&2; exit 1; }
command -v zstd >/dev/null || { echo "Missing dependency: zstd" >&2; exit 1; }
command -v xz >/dev/null || { echo "Missing dependency: xz" >&2; exit 1; }
command -v sha256sum >/dev/null || { echo "Missing dependency: sha256sum" >&2; exit 1; }
command -v tar >/dev/null || { echo "Missing dependency: tar" >&2; exit 1; }

BUNDLE="gamenative-runtime-proton11-x86_64-mali"
PAYLOAD="$WORK/$BUNDLE"
mkdir -p "$PAYLOAD/components" "$PAYLOAD/base" "$PAYLOAD/graphics" "$PAYLOAD/audio" "$PAYLOAD/input"

download() {
  local url="$1"
  local dest="$2"
  echo "Downloading $(basename "$dest")"
  curl --fail --location --retry 3 --retry-delay 2 --connect-timeout 30 "$url" -o "$dest"
  test -s "$dest"
  if ! zstd -t "$dest" >/dev/null 2>&1 && ! xz -t "$dest" >/dev/null 2>&1; then
    echo "Archive integrity check failed: $dest" >&2
    exit 1
  fi
}

copy_asset() {
  local src="$1"
  local dest="$2"
  test -s "$ROOT/$src" || { echo "Missing repository asset: $src" >&2; exit 1; }
  cp "$ROOT/$src" "$PAYLOAD/$dest"
}

# Proton x86-64 in GameNative uses native Box64; FEXCore is the ARM64EC path.
download "https://downloads.gamenative.app/proton-11.0-2-x86_64-11.wcp" \
  "$PAYLOAD/components/proton-11.0-2-x86_64-11.wcp"
download "https://downloads.gamenative.app/box64-0.4.4.wcp" \
  "$PAYLOAD/components/box64-0.4.4.wcp"
download "https://downloads.gamenative.app/Wowbox64-0.4.4.wcp" \
  "$PAYLOAD/components/wowbox64-0.4.4.wcp"

# Core GameNative image/container payload. Keep the source archives intact so
# the existing GameNative extraction code can consume them without repacking.
copy_asset "app/src/legacy/assets/extras.tzst" "base/extras.tzst"
copy_asset "app/src/legacy/assets/container_pattern_common.tzst" "base/container_pattern_common.tzst"
copy_asset "app/src/legacy/assets/container_pattern_gamenative.tzst" "base/container_pattern_gamenative.tzst"
copy_asset "app/src/legacy/assets/wincomponents/direct3d.tzst" "base/direct3d.tzst"
copy_asset "app/src/main/assets/x86_64_input_dlls.tzst" "input/x86_64_input_dlls.tzst"

# Mali-compatible GameNative wrapper path; no Adreno/Turnip payloads included.
copy_asset "app/src/legacy/assets/graphics_driver/wrapper-gamenative.tzst" "graphics/wrapper-gamenative.tzst"
copy_asset "app/src/legacy/assets/graphics_driver/libvulkan_wrapper.tar.xz" "graphics/libvulkan_wrapper.tar.xz"
copy_asset "app/src/legacy/assets/dxwrapper/dxvk-2.7.1.tzst" "graphics/dxvk-2.7.1.tzst"
copy_asset "app/src/main/assets/pulseaudio-gamenative-20260919.tzst" "audio/pulseaudio-gamenative-20260919.tzst"
copy_asset "app/src/legacy/assets/wincomponents/openal.tzst" "audio/openal.tzst"
copy_asset "app/src/legacy/assets/wincomponents/xaudio.tzst" "audio/xaudio.tzst"

cat > "$PAYLOAD/runtime-manifest.json" <<'JSON'
{
  "name": "GameNative Runtime Payload",
  "bundle": "gamenative-runtime-proton11-x86_64-mali",
  "format": 1,
  "target": {
    "host": "Android ARM64 / Bionic",
    "gpu": "Mali Vulkan wrapper",
    "compatibility": "Proton 11 x86-64",
    "translator": "Box64 0.4.4 + WOWBox64 0.4.4",
    "excluded": ["FEXCore", "ARM64EC Proton", "Adreno/Turnip drivers", "launcher UI"]
  },
  "components": {
    "proton": "11.0-2 x86-64 (GameNative package revision 11)",
    "box64": "0.4.4",
    "wowbox64": "0.4.4 (32-bit x86 guest support)",
    "dxvk": "2.7.1",
    "graphics": "wrapper-gamenative + Vulkan wrapper"
  },
  "notes": [
    "This archive contains runtime payloads only, not the GameNative Android host engine or APK.",
    "The Proton, Box64, and WOWBox64 .wcp packages remain intact for the existing GameNative Contents Manager.",
    "Repository .tzst/.tar.xz assets are copied unchanged; they are already compressed archives.",
    "This is a component bundle, not a standalone executable runtime."
  ]
}
JSON

mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"
(
  cd "$WORK"
  find "$BUNDLE" -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > "$BUNDLE/SHA256SUMS"
  tar --sort=name --mtime='UTC 2026-01-01' --owner=0 --group=0 --numeric-owner \
    -cf - "$BUNDLE" | zstd -T0 -19 -o "$OUT_DIR/$BUNDLE.tar.zst"
)
sha256sum "$OUT_DIR/$BUNDLE.tar.zst" > "$OUT_DIR/$BUNDLE.tar.zst.sha256"

echo "Created: $OUT_DIR/$BUNDLE.tar.zst"
du -h "$OUT_DIR/$BUNDLE.tar.zst"
