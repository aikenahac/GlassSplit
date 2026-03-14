# GlassSplit

`GlassSplit` is a small macOS 26 SwiftUI app for breaking large audio and video files into standalone playable clips.

## What it does

- Pick an audio or video file.
- Set the target maximum size of each clip in MB.
- Choose the output format for the exported clips.
- Export numbered playable clips plus a manifest text file with a size and format summary.

## Notes

- The exported files are playable clips rather than raw binary chunks.
- The chosen size is a target, not a byte-exact guarantee, because valid media files have to be cut on codec and container boundaries.
- The last clip can be smaller than the chosen target size, which is expected.
- The app uses the new macOS 26 glass effect APIs for a native liquid-glass look.

## Open the project

1. Run `xcodegen generate`.
2. Open `GlassSplit.xcodeproj`.

## Test

Run:

```bash
xcodebuild test -project GlassSplit.xcodeproj -scheme GlassSplit -destination 'platform=macOS' -derivedDataPath ./DerivedData CODE_SIGNING_ALLOWED=NO
```
