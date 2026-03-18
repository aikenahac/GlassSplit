# GlassSplit

`GlassSplit` is a native macOS SwiftUI app for splitting large audio and video files into smaller standalone, playable clips.

You choose a source file, a target maximum size per part, and an output format, and the app writes numbered clips plus a manifest file to disk.

## Why it exists

GlassSplit is useful when you need to break media into smaller pieces for:

- upload size limits
- easier sharing
- transcription workflows
- archiving or review
- sending only part of a long recording
- splitting longer recordings for AI voice training on cloud platforms

## Features

- Native macOS desktop app built with SwiftUI
- Compact glass-style interface using macOS liquid glass APIs
- Works with audio and video files
- User-selectable target size in MB
- User-selectable export format
- Exports playable clips, not unreadable binary chunks
- Writes a manifest text file with output details
- Reveals the output folder in Finder after export
- Uses AVFoundation first, with `ffmpeg` fallback when needed

## Supported media

### Input formats

Common recognized source formats include:

- `aac`
- `aif`
- `aiff`
- `avi`
- `bwf`
- `caf`
- `flac`
- `m4a`
- `m4v`
- `mkv`
- `mov`
- `mp3`
- `mp4`
- `mpeg`
- `mpg`
- `qt`
- `wav`
- `wave`
- `webm`

### Output formats

| Source type | Output choices |
| --- | --- |
| Audio | `Automatic`, `M4A`, `MP3`, `WAV`, `AIFF`, `CAF` |
| Video | `Automatic`, `MP4`, `MOV`, `M4V` |

## How export works

GlassSplit uses this export strategy:

1. It validates the source media and determines whether it is audio or video.
2. It estimates segment duration from the requested maximum part size.
3. It exports playable clips with `AVAssetExportSession` whenever possible.
4. If the requested format is not directly available from AVFoundation, it exports an intermediate native file and converts it with `ffmpeg`.
5. It retries with shorter durations if a part comes out larger than the requested target.
6. It writes a manifest file alongside the exported clips.

## Important behavior and limitations

- The maximum size is a target, not a byte-exact guarantee.
- The final clip is often smaller than the requested size. This is expected.
- Some exports may be re-encoded depending on the format you choose.
- `ffmpeg` is only required for fallback conversion paths, not every export.
- Exact clip size control is limited by codecs, containers, and media boundaries.

## Requirements

You will need:

- macOS `26.0` or newer
- Xcode with macOS 26 SDK support
- Swift `6.0`
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) `2.42.0` or newer if you want to regenerate the project from `project.yml`
- Optional: [`ffmpeg`](https://ffmpeg.org/) for conversions that AVFoundation cannot produce directly

## Quick start

### 1. Clone the repository

```bash
git clone <your-repo-url>
cd GlassSplit
```

### 2. Install optional tooling

Install XcodeGen if you want to regenerate `GlassSplit.xcodeproj` from `project.yml`:

```bash
brew install xcodegen
```

Install `ffmpeg` if you want the widest output-format support:

```bash
brew install ffmpeg
```

### 3. Open the project

The repository already includes `GlassSplit.xcodeproj`, so the fastest path is:

```bash
open GlassSplit.xcodeproj
```

If you want to regenerate the Xcode project first:

```bash
xcodegen generate
open GlassSplit.xcodeproj
```

### 4. Run the app

In Xcode:

1. Select the `GlassSplit` scheme.
2. Choose a macOS run destination.
3. Press `Run`.

When the app launches:

1. Click `Choose File` and select an audio or video file.
2. Enter the target `Max part size` in MB.
3. Choose an `Output format`.
4. Optionally choose a custom output folder.
5. Click `Split File`.

GlassSplit creates a new output folder, writes numbered parts, and saves a manifest text file with the results.

## Build from the command line

```bash
xcodebuild build \
  -project GlassSplit.xcodeproj \
  -scheme GlassSplit \
  -destination 'platform=macOS' \
  -derivedDataPath ./DerivedData \
  CODE_SIGNING_ALLOWED=NO
```

## Run tests

```bash
xcodebuild test \
  -project GlassSplit.xcodeproj \
  -scheme GlassSplit \
  -destination 'platform=macOS' \
  -derivedDataPath ./DerivedData \
  CODE_SIGNING_ALLOWED=NO
```

Note: depending on your local environment, macOS UI and media-export tests may be limited by sandboxing or runner permissions.

## Build a distributable DMG

This repo includes a polished DMG builder with a custom background and Finder layout:

```bash
scripts/build_dmg.sh
```

By default it expects a signed app archive at:

```text
build/GlassSplit.xcarchive/Products/Applications/GlassSplit.app
```

Useful options:

```bash
APP_PATH="/path/to/GlassSplit.app" \
VERSION="1.0" \
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="glasssplit-notary" \
scripts/build_dmg.sh
```

What it does:

- generates a custom DMG background
- creates a drag-to-install Finder layout
- builds a compressed DMG in `build/`
- optionally signs the DMG
- optionally notarizes and staples the DMG

## Project structure

| Path | Purpose |
| --- | --- |
| `GlassSplit/App/GlassSplitApp.swift` | App entry point and window setup |
| `GlassSplit/Features/ContentView.swift` | Main SwiftUI interface |
| `GlassSplit/Features/SplitterViewModel.swift` | UI state and split workflow |
| `GlassSplit/Services/FileChunker.swift` | Core media splitting and export logic |
| `GlassSplit/Services/PanelPicker.swift` | File and folder picker helpers |
| `GlassSplit/Models/SplitModels.swift` | Models, format definitions, and errors |
| `GlassSplit/Utilities/FileFormatting.swift` | File-size formatting helpers |
| `GlassSplitTests/FileChunkerTests.swift` | Unit tests for splitting behavior |
| `scripts/build_dmg.sh` | DMG packaging, layout, signing, and notarization helper |
| `scripts/render_dmg_background.swift` | Generates the custom DMG background artwork |
| `project.yml` | XcodeGen project definition |

## Troubleshooting

### `ffmpeg` not found

If you choose a format that needs fallback conversion and GlassSplit cannot find `ffmpeg`, install it with Homebrew:

```bash
brew install ffmpeg
```

### Output files are not exactly the requested size

This is expected. GlassSplit targets approximate size while still producing valid, playable media clips.

### Final part is smaller

This is normal. The last exported clip only contains the remaining duration of the source file.

### A format is unavailable for a file

Some sources cannot be exported into every container or codec combination. Try `Automatic` first, then switch to a more common format like `M4A`, `MP4`, or `MOV`.

## Current UI

The current interface is intentionally compact and designed to fit in a normal desktop window without requiring scrolling in typical use.

- default window size: `980 x 640`
- compact header with status pills
- source card
- export/settings card
- run/results card
- abbreviated in-window results preview

## Summary

GlassSplit is a focused macOS utility for turning one large audio or video file into smaller playable clips with a native, polished desktop UI. If you want a simple way to split media for upload, review, or sharing without producing unusable raw chunks, this is what the app is built for.
