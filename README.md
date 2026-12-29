<img src="Looksee/Resources/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="132" align="right" alt="Looksee app icon: a wooden hand mirror in front of red curtains" />

# Looksee

**A quick look before you go on camera, right from the menu bar.** Looksee is an original macOS app written in Swift with SwiftUI and AppKit. Click the camera icon in the menu bar and a small bubble opens under it with a live, mirrored view from your Mac camera. Click again, press Escape, or click outside to close it. The camera turns off when the panel closes.

<br clear="right" />

## What it does

| Feature | How it works |
| --- | --- |
| Menu bar mirror | Left-click the icon to toggle the panel. Right-click for a menu with cameras, mode switch, Settings, and Quit. |
| Camera switching | Pick any connected camera from the hover toolbar, the right-click menu, or Settings. |
| Snap | Hover over the camera and click the white camera button, or press Space while the mirror is focused. Draw with eight marker colors, undo, clear, copy, save to Photos, or save a PNG to a folder. |
| Polaroid Snap card | Exports a 1000 × 1220 PNG card with a paper border, the date in a handwritten font, a small footer, and your marker strokes on top. |
| Mic check | Shows a live input-level meter in the top-left corner. Audio is analyzed in memory only. It is never recorded or sent. |
| Reactions | Optional menu in the hover toolbar that triggers macOS Reactions such as hearts, balloons, and fireworks. Requires macOS 14 or later and Reactions enabled in Control Center → Video Effects. |
| Smart Window | Drag the popover away from the menu bar to detach it into a resizable, draggable floating window. It can stay in front of other apps, close when unfocused, and lock to a 3:2 shape. |
| Window masks | Rounded bubble, square, or circle. The circle is a clean camera bubble for screen recordings and streams. |
| Window placement | Pick one of nine starting positions and the display to use. |
| Notch Trigger | Click the empty menu bar strip behind a MacBook notch to open or close the mirror. Only available on Macs with a notch. |
| Menu bar icons | Choose from eight symbols. |
| Camera controls | Mirror, rotation by 90°, 180°, or 270°, and camera or microphone selection. |
| Privacy | No accounts, no analytics, no ads, and no network code. Camera frames, Snaps, and mic levels stay on the Mac. |

## Requirements

- macOS 14 Sonoma or later
- Xcode 16 or later (the project uses the Xcode 14+ project format)

## Build and run

1. Open `Looksee.xcodeproj` in Xcode.
2. Select the **Looksee** scheme and a **My Mac** destination.
3. Press **⌘R**.

Or build from Terminal on a Mac:

```bash
./scripts/build.sh
open build/Build/Products/Release/Looksee.app
```

Looksee has no Dock icon (`LSUIElement`). Look for the camera symbol in the menu bar. On first use, macOS asks for camera access. Allow it to see the live view. Microphone and Photos access are requested only when you turn on the mic check or save a Snap to Photos.

The project signs locally with an ad-hoc identity (`-`), so it runs without a developer account. To distribute it, set your team in Xcode under Signing & Capabilities.

## Using Looksee

- **Open or close:** left-click the menu bar icon. Click the icon again, press Escape, or click outside the popover.
- **Show the controls:** move the pointer over the camera feed. The controls fade out when the pointer leaves, so the feed stays clean for recordings.
- **Take a Snap:** click the white camera button. Space also works while the mirror panel is focused.
- **Detach the popover:** drag anywhere on the camera feed. It becomes a Smart Window. Drag its background to move it and drag its edges to resize it.
- **Close a Snap:** press Escape or click the X to discard it.
- **Right-click the menu bar icon:** choose a camera, switch between Popover and Smart Window, open Settings, or quit.
- **Settings:** open from the gear button in the mirror, the right-click menu, or the menu bar menu.

## Project layout

```text
Looksee/
  App/
    LookseeMain.swift            AppKit entry point, accessory app policy
    AppDelegate.swift            Status item, menu, bindings, window coordination
    PanelController.swift        Camera panel, popover/smart window, dragging, masks, snaps
    SettingsWindowController.swift
  Models/
    AppModels.swift              Window options, markers, devices, reactions
    AppSettings.swift            UserDefaults-backed preferences
    AppModel.swift               Shared Snap draft and toast state
  Services/
    CameraController.swift       AVCaptureSession, preview, snapshots, reactions
    MicrophoneMonitor.swift      Audio input level meter
    SnapRenderer.swift           Polaroid card composition and PNG export
    NotchTriggerController.swift Invisible click area behind the notch
  Views/
    MirrorRootView.swift         Camera stage, states, hover toolbar, dragging
    CameraPreviewView.swift      AVCaptureVideoPreviewLayer host
    SnapEditorView.swift         Marker drawing and saving
    SettingsView.swift           Sidebar settings window
    Components.swift             Buttons, bubble shape, mic meter
  Resources/
    Assets.xcassets/AppIcon.appiconset
    Info.plist                   Usage descriptions, LSUIElement, bundle metadata
scripts/
  build.sh                       One-command xcodebuild wrapper
  generate_xcodeproj.py          Regenerates the .xcodeproj when files change
docs/
  icon.svg                       Vector source for the app icon
```

The Xcode project has no third-party dependencies. System frameworks used: AVFoundation, AppKit, Combine, CoreGraphics, CoreImage, CoreText, Photos, QuartzCore, SwiftUI, and UniformTypeIdentifiers.

## Regenerating the Xcode project

If you add, rename, or remove Swift files, run:

```bash
python3 scripts/generate_xcodeproj.py
```

The script discovers files under `Looksee/App`, `Models`, `Services`, `Views`, and `Resources`, then rewrites `project.pbxproj` and the shared scheme.

## Verification notes

This project was authored in a Linux environment without the macOS SDK or Xcode. Every Swift source file passes `swiftc -frontend -parse` with Swift 6.2.3, and the Xcode project file was opened with an Xcode project parser. **The app has not been compiled, run, or visually reviewed on macOS yet.** Open it in Xcode on a Mac to build it and test camera, microphone, Photos, and notch behavior with real hardware.

## About the design

Looksee is an original project. All code, artwork, and copy in this repository are original.

The app icon was drawn as a vector illustration (`docs/icon.svg`). It shows a wooden hand mirror in front of red theater curtains. The PNG set in `AppIcon.appiconset` is rendered from that SVG.

## License

MIT. See [LICENSE](LICENSE).
