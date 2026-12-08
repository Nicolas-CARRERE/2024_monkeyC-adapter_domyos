---
title: "Agent Guidelines"
category: "devops"
description: "Guidelines for developers working on this Connect IQ project."
---

# Agent Guidelines

## Branching

* Use feature branches (`feat/…`), fix branches (`fix/…`), chore (`chore/…`) and refactor (`refactor/…`).
* Never commit to `main` directly.

## Commit messages

* Conventional commits: `feat(ui): add menu item` or `fix(app): handle key input`.

## Build verification

* Before committing, run:

```bash
./sdkmanager --download-sdks
./iqc -c source/adapter_domyosApp.mc
```

* Verify the binary `bin/adapter_domyos.prg` runs on the device.

## Bridge (Swift)

* Run `cd bridge && swift test` before committing; all tests must pass.
* Keep `bridge/Sources/DomyosProtocol` free of CoreBluetooth and I/O.
* Add a golden-frame test for every new frame, offset or command.
* Update `docs/protocol.md` when the protocol changes.
* Run `docker compose --profile test run --build --rm test` before delivery.
* Long workouts: `scripts/run-bridge.sh --start --speed 4 --incline 3`, then
  `scripts/stop-bridge.sh`. The bridge must run on a machine separate from
  Zwift (ADR-0006).

## iOS app

* Requires Xcode; generate the project with `cd ios && xcodegen generate`.
* The generated `ios/DomyosBridge.xcodeproj` is gitignored.
* `scripts/test.sh` typechecks the SwiftUI sources on macOS; a real build and
  signing must be done on the iPhone with Xcode.
* Keep the app in the foreground during a workout; iOS limits background BLE.

## Code style

* Monkey C syntax as per Garmin docs.
* Keep functions short and self‑contained.
* Document public functions.

## Testing

* Use the SDK manager to flash and test the Connect IQ app.
* Log key events and menu selections.
* Swift domain tests: `scripts/test.sh` (hardware-free, deterministic).
* Hardware tests (treadmill, watch, Zwift): manual checklist, out of CI.

## Documentation

* Maintain README.md with build instructions.
* Update AGENT.md when workflow changes.

---

*End of guidelines.*
