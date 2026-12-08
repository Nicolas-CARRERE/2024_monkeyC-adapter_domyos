# 2024 Monkey C Adaptor Domyos

## Overview

This repository contains:

- a Garmin Connect IQ application written in Monkey C (still the initial UI
  stub);
- a shared Swift package with the protocol codec and `DomyosBridgeKit`
  (CoreBluetooth adapters and control policies);
- a SwiftUI iPhone app that is the primary bridge;
- a macOS CLI bridge kept as a fallback and reference.

The original idea was for the watch to relay treadmill metrics to Zwift. That
is not possible with Connect IQ: a Connect IQ app can be a BLE central, but it
cannot advertise a GATT server or act as an FTMS peripheral. The iPhone is
therefore the bridge: it is central to the treadmill and the watch/strap, and
peripheral to Zwift.

The bridge must run on a BLE host separate from Zwift (ADR-0006). The iPhone
is separate from the Zwift Mac, so this constraint is satisfied.

```text
[Tapis Domyos] --BLE propriétaire--> [iPhone] --FTMS/HR--> [Zwift Mac]
[Montre / ceinture] --BLE HR--------------^
```

## Project status

- [x] Reverse-engineer the Domyos-TC BLE protocol (init, status, start/stop,
      checksum, live speed/incline capture).
- [x] Document the protocol in `docs/protocol.md`.
- [x] Add the pure Swift protocol codec with golden-frame tests.
- [x] Validate the macOS FTMS bridge with Zwift on a second Mac.
- [x] Extract `DomyosBridgeKit`: treadmill central, FTMS/RSC/HR peripheral,
      HR/cadence sensor central, incline policy.
- [x] Add the SwiftUI iPhone app scaffold: dashboard, controls, settings,
      heart rate, cadence, auto-incline and manual override.
- [x] Add a KICKR RUN identity mode for Zwift incline control and align the
      RSC cadence packet with known-good treadmill bridges.
- [x] Narrow the live scope to treadmill speed (FTMS) and heart rate (HR).
      Cadence broadcast and Zwift-driven incline are paused; incline stays
      manual from the app.
- [ ] Validate the iPhone app speed/HR broadcast on hardware.
- [ ] Add the Connect IQ app display/recording and FIT developer fields.
- [ ] Add the hardware-in-the-loop checklist and packaging.

The iOS source typechecks against the macOS SDK in `scripts/test.sh`; a real
iOS build still requires Xcode and an iPhone.

## Repository layout

```text
source/                 Connect IQ application (Monkey C)
resources/              Connect IQ resources
bridge/                 Swift package
  Sources/DomyosProtocol/    pure protocol codec
  Sources/DomyosBridgeKit/   CoreBluetooth bridge and control policies
  Sources/DomyosBridge/      macOS CLI fallback
  Tests/
ios/                    SwiftUI iPhone app (XcodeGen project)
docs/protocol.md        BLE protocol notes and captured frames
docs/decisions.md       Architecture decisions (ADRs)
compose.yaml            Containerised Swift domain tests
scripts/                Test, hook and bridge launcher helpers
```

## Building the Connect IQ application

Prerequisites:

- Garmin Connect IQ SDK (v9.1.0 or newer);
- Garmin Monkey C extension for VS Code (optional);
- `iqc` compiler available in the SDK manager.

```bash
# from repository root
./sdkmanager --download-sdks
iqc -c source/adapter_domyosApp.mc
```

This produces `bin/adapter_domyos.prg`. Flash it with the Connect IQ SDK
manager or directly on the device.

Running on the device:

1. Plug the Forerunner 955 into the PC.
2. Open the Garmin Connect IQ SDK manager.
3. Load the project folder and click **Build & Flash**.

## Swift package

The shared package contains the pure protocol codec and `DomyosBridgeKit`
(CoreBluetooth central/peripheral adapters, control policies and tests):

```bash
cd bridge
swift test
```

See `docs/protocol.md` for the captured protocol and `docs/decisions.md` for
the architecture rationale.

Containerised pure-protocol test run (Linux image, protocol target only):

```bash
docker compose --profile test run --build --rm test
```

The CoreBluetooth kit and the iOS UI need macOS/Xcode and are checked by
`scripts/test.sh` on a Mac.

## iPhone bridge

Requirements:

- macOS with Xcode 16 or newer and the iOS platform installed;
- an iPhone on iOS 17 or newer;
- XcodeGen: `brew install xcodegen`.

```bash
brew install xcodegen
cd ios
xcodegen generate
open DomyosBridge.xcodeproj
```

In Xcode, select the **`DomyosBridgeApp`** scheme (the `DomyosBridge` scheme is
the macOS CLI), then the `DomyosBridge` target for signing. Choose your team,
connect the iPhone and run. Keep the app in the foreground during the workout
and keep the iPhone charged.

The app connects to a `Domyos-...` console, advertises `DomyosBridge` to
Zwift (FTMS speed and heart rate only), reads heart rate from a Garmin watch in
Virtual Run or a BLE chest strap, and provides start/stop, speed and manual
incline controls. Cadence broadcast and Zwift-driven incline are paused for now.

### macOS fallback bridge

The macOS CLI is kept as a fallback and a test bench.

The bridge connects to the treadmill and advertises `DomyosBridge` to Zwift.
It must be running before the workout: the init sequence sets speed and incline
to zero.

```bash
# start at 4 km/h and 3 % incline
scripts/run-bridge.sh --start --speed 4 --incline 3

# stop the belt and the bridge
scripts/stop-bridge.sh
```

`run-bridge.sh` builds the release binary if needed, detaches it with
`nohup`, and writes a PID file. The log is
`~/Library/Logs/DomyosBridge.log`. Use two machines: one for the bridge, one
for Zwift (ADR-0006).

## Testing

- Swift domain/kit tests: `scripts/test.sh` (or `cd bridge && swift test`).
- iOS UI typecheck: included in `scripts/test.sh` on macOS. A real iOS build
  requires Xcode.
- Connect IQ build: manual, with the Garmin SDK.
- Hardware tests (real treadmill, watch, Zwift): manual checklist, kept out of
  CI. See ADR-0005 in `docs/decisions.md`.

Install the local pre-commit hook once:

```bash
scripts/install-hooks.sh
```

The hook refuses unstaged or untracked files and runs the Swift test gate.

## Safety notes

- Connecting to the treadmill runs an init sequence that sets speed and
  incline to zero. Never connect the bridge in the middle of a run.
- The start sequence starts the belt. It must be triggered by an explicit user
  action, with speed and incline clamped to safe limits.
- A dropped BLE link must fail safe: stop commanding speed and surface the
  error to the user.

## Next steps

- Install Xcode and build/run the iPhone app on a real device.
- Validate watch cadence, console override, emergency stop and auto-incline on
  hardware.
- Capture the console display frame and the remaining button codes.
- Add the Connect IQ app display/control and FIT developer fields.
- Add the hardware-in-the-loop checklist and packaging.

## License

MIT, see LICENSE file.
