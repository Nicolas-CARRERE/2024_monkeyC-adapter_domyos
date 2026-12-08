# Architecture decisions

## ADR-0001: macOS bridge in Swift, not a Connect IQ peripheral

Context: the goal is to feed real treadmill speed to Zwift. A Garmin Connect
IQ app can act as a BLE central only; it cannot advertise a GATT server, so it
cannot present itself as an FTMS treadmill to Zwift. CIQ also cannot create an
ANT+ master channel on the ANT+ network, so a watch-only footpod emulation is
not possible.

Decision: implement the bridge as a native macOS app in Swift using
CoreBluetooth. It is a BLE central towards the treadmill and a BLE peripheral
towards Zwift. The Garmin watch remains the user interface and recorder, and
connects to the bridge through a custom GATT service.

Consequences:

- The Mac must stay awake during the workout.
- The bridge and Zwift share the Mac Bluetooth controller. This is validated
  by the existing qdomyos-zwift macOS build; a local FTMS spike is still the
  first integration test.
- If the shared radio proves unreliable, the same domain code can be moved to
  a Linux host or a small ESP32 board.

## ADR-0002: The watch is not the bridge

Context: the original idea was for the watch to relay treadmill metrics to
Zwift. Connect IQ's `Toybox.BluetoothLowEnergy` is central-only, and Garmin's
native Virtual Run mode derives speed from the watch accelerometer and cannot
be fed external speed.

Decision: the watch connects to the bridge, not directly to the treadmill.
The bridge owns the only BLE link to the console and exposes:

- FTMS `0x1826` for Zwift;
- RSC `0x1814` for cadence;
- a custom service for the watch (metrics notifications and control writes).

Consequences:

- The bridge is the single source of truth for treadmill metrics.
- The watch app is still useful for display, control and FIT recording.
- Connecting the watch directly to the treadmill is only a fallback mode and
  excludes Zwift for that session.

## ADR-0003: FIT recording through developer fields

Context: a Connect IQ app cannot replace the native pace/distance fields of a
Garmin activity with an external speed source. Native real speed would require
the bridge to emulate an ANT+ SDM footpod, which needs an ANT+ USB stick or an
nRF52 board.

Decision: record real speed and incline in FIT developer fields from the watch
app. Native pace remains accelerometer-based.

Consequences:

- No extra radio hardware is required.
- The FIT file contains both the native estimate and the real treadmill
  values; consumers that understand developer fields can use the latter.
- ANT+ SDM can be added later without changing the bridge domain.

## ADR-0004: Clean-room protocol implementation

Context: `qdomyos-zwift` is GPL-3.0 and the Domyos EL500 notes are
CC BY-NC-SA 4.0. This repository is MIT.

Decision: do not copy code or prose from those projects. Reimplement the
protocol from captured BLE traffic and from observed behaviour. Cite the
references in `docs/protocol.md`.

Consequences:

- Protocol facts and byte layouts are documented independently.
- The Swift codec and tests are original work.
- If code from a GPL project is ever needed, the licensing decision must be
  revisited explicitly.

## ADR-0005: Test strategy for hardware code

Context: the project has two very different parts: a pure protocol domain and
hardware adapters (CoreBluetooth, the treadmill, the watch, Zwift).

Decision:

- The protocol domain is pure Swift with no I/O and is covered by XCTest
  golden-frame, checksum, command-building and frame-assembly tests.
- CoreBluetooth adapters are thin and tested manually / with hardware-in-the-
  loop scripts.
- `compose.yaml` runs the pure domain tests in a Swift container; hardware
  tests are excluded from CI and documented as an explicit exception in the
  project README.

Consequences:

- The fast gate is reproducible in Docker.
- Hardware regressions require a manual checklist until a HIL bench exists.

## ADR-0006: The bridge must run on a BLE host separate from Zwift

Context: a BLE controller cannot connect to the advertisements it sends
itself. The FTMS spike advertised `DomyosBridge` from the Mac for five
minutes; a local `CBCentralManager` scan did not see it and no central
subscribed. This matches Apple's CoreBluetooth behaviour and the note from
comparable projects that a BLE peripheral cannot be consumed by a fitness app
on the same computer.

Decision: run the bridge on a BLE host separate from the machine running
Zwift. Valid hosts are:

- an old Mac (Swift + CoreBluetooth, closest to the current codec);
- an old PC running Linux (BlueZ);
- a Raspberry Pi (BlueZ);
- an ESP32-S3 (NimBLE);
- a phone used as a Zwift Companion bridge (adds a phone and Wi-Fi).

The "bridge on the same Mac as Zwift" deployment from ADR-0001 is dropped.

Consequences:

- The bridge host must be chosen before implementing the CoreBluetooth /
  BlueZ / NimBLE adapters.
- If the host is not macOS, the Swift protocol domain remains the reference
  implementation and its golden frames must be ported with equivalent tests.
- The watch still connects to the bridge over BLE, and Zwift on the Mac
  connects to the bridge over BLE. Both are separate devices from the bridge,
  so the loopback problem does not apply.
