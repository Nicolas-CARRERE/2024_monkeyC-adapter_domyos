# Domyos Bridge iOS

iPhone app that acts as the bridge:

- BLE central to the Domyos treadmill (proprietary protocol);
- BLE central to the Garmin watch / chest strap for heart rate and, when the
  watch is in Virtual Run, cadence;
- BLE peripheral to Zwift: FTMS `0x1826`, RSC `0x1814`, HR `0x180D`;
- start/stop, speed +/-, incline +/-, emergency stop and auto-incline.

## Requirements

- macOS with Xcode 16 or newer and the iOS platform installed;
- an iPhone on iOS 17 or newer;
- XcodeGen: `brew install xcodegen` (install Xcode first).

## Generate and run

```bash
cd ios
xcodegen generate
open DomyosBridge.xcodeproj
```

In Xcode:

1. select the **`DomyosBridgeApp`** scheme in the top bar (the `DomyosBridge`
   scheme belongs to the macOS CLI product);
2. select the `DomyosBridge` target for signing and choose your team;
3. connect the iPhone and run.

The app must stay in the foreground during a workout. It disables the idle
timer, but iOS may suspend BLE advertising in the background. Keep the iPhone
on a charger or stand.

## First run

1. Start the treadmill; leave the belt stopped.
2. Launch the app and grant Bluetooth access.
3. The app scans for `Domyos-...`, connects, runs the init sequence (which sets
   speed and incline to zero) and starts advertising `DomyosBridge`.
4. Start **Virtual Run** on the Garmin watch (HR + cadence), or use a BLE chest
   strap for HR only.
5. On the Zwift Mac, pair `DomyosBridge` for **Run Speed**, **Cadence**,
   **Heart Rate** and, for auto-incline, **Controllable**.
6. In the app, press **Start**; adjust speed/incline manually or let Zwift
   drive the incline.

If the treadmill console is used, the app follows its speed/incline. An
incline change from the console turns auto-incline off.

## Current status

The Swift package `../bridge` provides `DomyosProtocol` and
`DomyosBridgeKit`. The app is functional on paper and typechecks on macOS; it
still needs a real build and hardware validation.

Not implemented yet: FIT recording, a Connect IQ watch app, and a hardware
calibration/checklist. Watch cadence requires the watch to advertise the RSC
service (`1814`); otherwise the bridge falls back to a speed-based estimate.

## Safety

- Connecting or relaunching the bridge runs the init sequence and stops the
  belt. Start the bridge before the workout, not during a run.
- A dropped BLE link must be treated as a fault: the app stops commanding the
  treadmill. Keep the console/safety key accessible.
- Free Apple provisioning expires after seven days; a paid developer account is
  needed for long-term installs.
