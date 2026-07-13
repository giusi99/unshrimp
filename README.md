# 🦐 unshrimp

unshrimp is a lightweight, menu-bar-only macOS app that uses motion data from compatible AirPods or Beats to notice sustained head-orientation drift. It helps catch forward slouching and side leaning while you work, without a camera, account, server, or cloud processing.

The shrimp in the menu bar summarizes your current posture state:

- **Green:** within your calibrated range
- **Yellow:** posture is drifting
- **Red:** poor posture has persisted long enough to trigger a reminder
- **Gray:** paused, calibrating, disconnected, or waiting for valid data

> unshrimp is a personal awareness tool, not a medical device. Headphone motion describes head orientation, not spinal alignment or whole-body posture.

## Requirements

- macOS 14 or later
- Xcode 16 or later
- AirPods or Beats that support Spatial Audio with dynamic head tracking

The app is written in Swift and SwiftUI and stores calibration and preferences locally.

## Build and run

The easiest route is to open [PostureCompanion.xcodeproj](PostureCompanion/PostureCompanion.xcodeproj) in Xcode, select the **PostureCompanion** scheme, and press Run. The app has no Dock icon; look for the shrimp in the menu bar.

From the repository root, build with:

```sh
xcodebuild \
  -project PostureCompanion/PostureCompanion.xcodeproj \
  -scheme PostureCompanion \
  -configuration Debug \
  -derivedDataPath PostureCompanion/.build \
  build
```

Launch the resulting development build:

```sh
open PostureCompanion/.build/Build/Products/Debug/PostureCompanion.app
```

Run the complete test suite:

```sh
xcodebuild \
  -project PostureCompanion/PostureCompanion.xcodeproj \
  -scheme PostureCompanion \
  -configuration Debug \
  -derivedDataPath PostureCompanion/.build \
  test
```

Clean generated build output:

```sh
xcodebuild \
  -project PostureCompanion/PostureCompanion.xcodeproj \
  -scheme PostureCompanion \
  -derivedDataPath PostureCompanion/.build \
  clean
```

## First-time setup

1. Connect and wear compatible headphones.
2. Launch unshrimp and allow Motion & Fitness access.
3. Open the menu-bar app and start calibration.
4. Capture your comfortable upright, forward-slouched, and side-leaning poses.
5. Adjust sensitivity, alert delay, recovery timing, and sound under **Settings** if needed.

Calibration is only replaced after all three captures validate successfully. Monitoring, reminders, and the optional alert sound continue to work locally; notification permission is only needed for macOS notification banners.

## Controls

- The popover adapts to the current state and keeps **Pause / Resume** and **Snooze / Resume now** visible only when they are useful.
- The **gear** opens a dedicated Settings window with Responsive, Balanced, and Relaxed sensitivity presets plus reminder and advanced recovery controls.
- The **More** menu contains **Recalibrate…**, **Diagnostics**, and **Quit** when applicable.
- **Diagnostics** opens a separate live window with headphone connection, sample cadence, pitch, roll, and yaw.
- Calibration temporarily replaces the normal status card with the focused three-pose workflow.

## Privacy and resource use

unshrimp has no network client, account, analytics, telemetry, or cloud sync. Raw motion samples are processed in memory and discarded. Only calibration summaries and preferences are persisted in `UserDefaults`.

Headphone samples are processed with lightweight angle math, while menu-bar UI updates are throttled to avoid publishing every motion sample to SwiftUI.

## Project layout

```text
PostureCompanion/
├── PostureCompanion.xcodeproj/  Xcode project
├── PostureCompanion/            Application source and bundled resources
├── PostureCompanionTests/       Unit and coordination tests
└── Docs/                        Hardware validation notes
```

See [HardwareValidation.md](PostureCompanion/Docs/HardwareValidation.md) for the repeatable real-device QA checklist and known hardware limitations.

## Troubleshooting

- **Gray or disconnected:** confirm the headphones are connected, in your ears, and support dynamic head tracking. Open **More → Diagnostics** for the live connection state.
- **Motion access denied:** enable unshrimp under System Settings → Privacy & Security → Motion & Fitness, then relaunch it.
- **No notification banner:** enable unshrimp under System Settings → Notifications. Menu-bar warnings and the bundled alert sound can still work without notification permission.
- **False alerts:** recalibrate in your normal working position, increase the alert delay, or choose a more relaxed sensitivity.
- **Yellow never turns red:** the drift must remain beyond the sensitivity threshold for the full alert delay. Returning through the recovery threshold resets the countdown.

## Reset local data

Quit unshrimp, then remove its saved calibration and reset motion permission:

```sh
defaults delete app.unshrimp.PostureCompanion
tccutil reset Motion app.unshrimp.PostureCompanion
```
