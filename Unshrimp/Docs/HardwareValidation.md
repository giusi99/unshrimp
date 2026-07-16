# Hardware validation

This checklist covers behavior that unit tests cannot fully reproduce without compatible headphones
and macOS system services. Run it against a Release build before distributing a new version.

## Test environment

Record the environment with the release notes:

- unshrimp version and build number
- macOS version and Mac architecture
- headphone model and firmware version
- whether this is a fresh install or an upgrade

The minimum deployment target is macOS 14. Compatibility with the minimum version should be
verified separately from testing on the current development Mac.

## Release checklist

### Motion and permissions

- [ ] Motion access reaches **Authorized** without requiring a manual diagnostics refresh.
- [ ] Compatible headphones report **Connected** and produce a stable, nonzero sample rate.
- [ ] Pitch, roll, and yaw update with head movement.
- [ ] Denying notification access does not stop monitoring or the optional local alert sound.

### Calibration and posture

- [ ] Three-pose calibration accepts stable upright, forward-slouch, and side-lean captures.
- [ ] Brief forward or lateral movement enters a warning state and recovers without an alert.
- [ ] Sustained forward and lateral drift progress from yellow to red and identify the dominant axis.
- [ ] Returning upright clears the warning after the configured recovery duration.
- [ ] Yaw-only movement, such as turning toward another monitor, does not affect classification.

### Lifecycle recovery

- [ ] Removing and reinserting the headphones suspends and then resumes monitoring.
- [ ] Bluetooth disconnect and reconnect recover without a manual pause/resume cycle.
- [ ] Sleep and wake recover the stream without resuming an old warning countdown.
- [ ] A continuous ten-minute stream produces no unexplained stale or disconnected state.

### Menu-bar experience

- [ ] Good, drifting, poor, paused, snoozed, disconnected, uncalibrated, and calibrating states show
      clear text without relying on color alone.
- [ ] Settings opens, scrolls when Advanced is expanded, closes, and reopens with persisted values.
- [ ] Diagnostics opens with current authorization, closes, reopens, and continues updating live.
- [ ] The shrimp icon remains legible under light and dark menu bars at Retina menu-bar size.
- [ ] VoiceOver announces icon-only controls and status information clearly.
- [ ] Reduce Motion removes movement-dependent transitions without hiding state changes.

### Reminders and resources

- [ ] A new red episode plays the enabled local sound once.
- [ ] Disabling the sound suppresses it without changing visual or notification behavior.
- [ ] Notification cooldown prevents repeated notifications while distinct red episodes can still play
      the enabled local sound once each.
- [ ] Representative use does not cause unexpected CPU, memory, Mac battery, or headphone battery
      consumption.

## Established baseline

Developer-hardware testing on 2026-07-10 established that:

- the headphone stream remained stable at approximately 50 samples per second;
- three-pose calibration detected intentional forward and lateral drift in both directions;
- removal, Bluetooth reconnect, and sleep/wake cleared pending warnings and recovered monitoring;
- a ten-minute continuous stream completed without stale samples; and
- yaw-only second-monitor movement remained diagnostic and did not trigger posture warnings.

These observations are a baseline, not a substitute for running the checklist on each supported
hardware and macOS combination.

## Known limitations

- Headphone motion describes head orientation, not spinal alignment or whole-body posture.
- Calibration and useful thresholds vary by person, posture, chair, and headphone fit.
- Supported behavior depends on headphones that provide Spatial Audio dynamic head tracking.
- Do not tune around a single trial. Repeated unstable captures or less than 8 degrees of separation
  between upright and slouched poses should be investigated before relying on alerts.
