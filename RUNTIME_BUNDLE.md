# GameNative runtime-only bundle

This folder contains a local packager for a **runtime payload bundle**, not an APK or launcher.

## Target profile

- Host: Android ARM64 / Bionic
- Compatibility layer: Proton 11.0-2 x86-64 (GameNative package revision 11)
- CPU translators: Box64 0.4.4 (x86-64) + WOWBox64 0.4.4 (32-bit x86 guest)
- Graphics: DXVK 2.7.1 and GameNative's Mali wrapper path
- Excluded: FEXCore, ARM64EC Proton, Adreno/Turnip drivers, XR payloads, launcher/UI assets

The GameNative source selects native Box64 for non-ARM64EC Proton versions. FEXCore is not included because it is the alternate ARM64EC route, not the translator selected for this x86-64 Proton profile.

## Build locally

Run from the GameNative checkout on Linux (or Termux with compatible GNU tar, curl, xz, and zstd):

```sh
bash tools/build-runtime-bundle.sh
```

Optional output directory:

```sh
bash tools/build-runtime-bundle.sh /path/to/output
```

The script downloads the official Proton, Box64, and WOWBox64 component packages, copies only the selected base/Mali/audio/input payload archives from this repository, verifies archive readability, writes a component manifest and SHA-256 checksums, and creates:

`dist/gamenative-runtime-proton11-x86_64-mali.tar.zst`

## Important limitations

- This is not a standalone runtime executable. It deliberately excludes GameNative's Android host engine/native bridge and launcher code. A compatible host/loader is still required to execute the payload.
- Proton, Box64, and WOWBox64 remain as original `.wcp` component packages so GameNative's existing Contents Manager can import them. The outer archive is a transport bundle, not a new WCP format.
- The included component archives are already compressed. The outer Zstandard layer mainly combines them into one file; it will not dramatically recompress the inner payloads.
- No APK source, UI, game files, or Adreno/Turnip drivers are included.
- The script does not upload or publish third-party binaries. Check each upstream component's license before redistributing a generated bundle.
