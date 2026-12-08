# Domyos Bridge iOS

iPhone app that acts as the bridge:

- BLE central to the Domyos treadmill (proprietary protocol);
- BLE central to the Garmin watch / chest strap for heart rate;
- BLE peripheral to Zwift: FTMS `0x1826`, RSC `0x1814`, HR `0x180D`;
- speed, incline and auto-incline controls.

## Requirements

- macOS with Xcode 16 or newer (App Store), including the iOS platform;
- an iPhone on iOS 17 or newer;
- XcodeGen: `brew install xcodegen`.

## Generate and run

```bash
cd ios
xcodegen generate
open DomyosBridge.xcodeproj
```

In Xcode:

1. select the `DomyosBridge` target;
2. choose your signing team;
3. connect the iPhone and run.

The app must stay in the foreground during a workout. It disables the idle
timer, but iOS may suspend BLE advertising in the background.

## Current status

The Swift package `../bridge` provides `DomyosProtocol` and
`DomyosBridgeKit`. The iOS app is a scaffold: it connects to the treadmill,
advertises FTMS/RSC/HR, reads heart rate from a watch or strap, and exposes
start/stop, speed, incline and auto-incline controls.

Not implemented yet: watch cadence (`1814` from Virtual Run), FIT recording,
and a custom watch app. Those are the next phases.
