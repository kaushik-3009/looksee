<div align="center">
  <img src="Looksee/Resources/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="112" alt="Looksee app icon" />
  <h1>Looksee</h1>
  <p><strong>A quick, private camera check from your Mac’s menu bar.</strong></p>
  <p>Look your best before a call, recording, or stream. Open a live mirror, adjust your setup, and close it when you’re ready.</p>
</div>

---

Looksee is a native macOS camera companion built with SwiftUI and AppKit. It lives in the menu bar, opens instantly, and keeps camera frames and audio analysis on your Mac. No account, ads, analytics, or network connection.

## At a glance

- **Live mirror:** open a compact popover or detach it into a resizable floating window.
- **Camera setup:** switch cameras, mirror the preview, and rotate it in 90° steps.
- **Quick Snaps:** freeze a frame, annotate it, then copy, save as a PNG card, or add it to Photos.
- **Mic check:** see a live input level meter; audio is analyzed in memory and never recorded.
- **A window that fits your setup:** choose rounded, square, or circular masks, display, placement, and floating behavior.
- **Optional macOS Reactions:** trigger built-in video reactions from the toolbar (macOS 14+).
- **Notch Trigger:** open the mirror from the empty menu bar area behind a MacBook notch.
- **Menu bar icons:** pick from 18 camera, camcorder, portrait, and eye symbols.
- **Lightweight by design:** the live feed goes straight to the preview layer, Snaps are captured on demand, and mic levels redraw only the small meter.

## Requirements

- macOS 14 Sonoma or later
- Xcode 16 or later to build from source
- A built-in or connected camera for the live mirror

## Build and launch

Clone the repository, open `Looksee.xcodeproj` in Xcode, select the **Looksee** scheme and **My Mac**, then press **⌘R**. Or build from Terminal:

```bash
./scripts/build.sh
open build/Build/Products/Release/Looksee.app
```

The local build uses ad-hoc signing and does not require a developer account. The app has no Dock icon; find its camera icon in the menu bar. macOS asks for camera permission on first use. Microphone and Photos permissions are requested only when you enable the mic check or save to Photos.

Run the smoke checks and, if you want to inspect the interface offscreen, save UI snapshots:

```bash
./scripts/test.sh
./scripts/test.sh --snapshots build/screenshots
```

Package a Release build as a compressed DMG at `build/Looksee-1.0.0.dmg`:

```bash
./scripts/package.sh
```

## First use

1. Click the camera icon in the menu bar and allow camera access.
2. Hover over the preview to reveal the controls.
3. Switch cameras or enable the mic meter if you need them.
4. Click the shutter to capture a Snap. Draw with a marker, undo, clear, copy, or save.
5. Drag the preview to detach it into a floating window. Open **Settings** for window shape, placement, and behavior.

Left-click the menu bar icon to toggle the mirror. Press **Escape** or click outside to close it. Right-click the icon for camera selection, window mode, Settings, and Quit.

## Privacy

Looksee has no network code, account, analytics, or advertising. Live video is displayed locally. The mic check computes an input level in memory and does not record audio. Snaps are saved only when you choose a destination.

## Development

There are no third-party dependencies. The app uses Apple frameworks including AVFoundation, AppKit, SwiftUI, Photos, Core Image, and Core Text. The project targets macOS 14 and uses the Xcode project format supported by Xcode 14+.

After adding, renaming, or removing Swift source files, regenerate the project references:

```bash
python3 scripts/generate_xcodeproj.py
```

Then build with `./scripts/build.sh`. For a Debug build, use `./scripts/build.sh Debug`. The build output is written to `build/` (ignored by Git).

The smoke checks in `Tests/main.swift` compile the app sources directly and cover settings migration and persistence, menu bar icon symbols, window anchor placement, Snap card rendering, snapshot orientation, mirroring, and bounded photo decoding, the panel shell, Notch Trigger geometry, and optional offscreen screenshots of every Settings tab, the mirror surface, and the Snap editor in light and dark appearances. They are not a replacement for exercising camera, microphone, Photos, and permissions on a Mac with hardware.

The app requires the macOS SDK and camera hardware for full validation. On Linux, Xcode builds, permission prompts, camera behavior, and visual review are unavailable; portable project metadata checks are not a substitute for a macOS build.

## Project map

```text
Looksee/       App entry point, camera and mic services, models, and SwiftUI views
Looksee.xcodeproj/  Xcode project and shared Looksee scheme
Tests/         Menu-bar smoke checks and offscreen UI snapshot harness
scripts/       Build, test, packaging, and project generator scripts
docs/          App icon source artwork
promo/         Launch video and its notes
```

## Contributing

Bug reports and focused improvements are welcome. Please include your macOS version, steps to reproduce, expected behavior, and any relevant screenshots. Avoid attaching camera images or other private media. Build and exercise changes on macOS when they touch camera, microphone, Photos, window, or permission behavior.

## License

MIT. See [LICENSE](LICENSE).

## Launch video

A silent 10-second, 30-scene launch hook is available at [`promo/looksee-hook.mp4`](promo/looksee-hook.mp4). It follows the Viral Hook Launch format, with varied Mac and Snap scenes and cuts that slow toward the final name card. The format has rapid, high-contrast cuts in its first second; see [promo/README.md](promo/README.md) for details.
