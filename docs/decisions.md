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

- The protocol domain is pure Swift with no I/O and is covered by Swift Testing
  golden-frame, checksum, command-building and frame-assembly tests.
- `DomyosBridgeKit` contains the CoreBluetooth adapters, the incline policy,
  heart-rate/cadence parsing and the control state. Its tests run on macOS.
- `compose.yaml` runs the pure protocol tests in a Linux Swift container.
  CoreBluetooth and the iOS UI cannot build there; they are covered by
  `scripts/test.sh` on macOS (including an iOS UI typecheck) and by the
  hardware checklist.
- Hardware tests (real treadmill, watch, Zwift) are manual and kept out of CI.

Consequences:

- The fast protocol gate is reproducible in Docker.
- The full macOS/iOS gate requires a Mac; hardware regressions require a
  manual checklist until a HIL bench exists.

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

## ADR-0007: The iPhone is the primary bridge

Context: the macOS bridge proves the protocol and FTMS path, but the product
needs a portable bridge with a UI, watch/strap heart rate, watch cadence and
manual treadmill controls. An iPhone can be BLE central (treadmill, watch or
strap) and BLE peripheral (FTMS, RSC, HR to Zwift) at the same time.

Decision: build a SwiftUI iOS app on top of the shared `DomyosBridgeKit`. The
iPhone becomes the primary bridge; the macOS CLI remains a fallback and a
reference implementation.

The app provides:

- treadmill discovery, init, polling and command write queue;
- FTMS `0x1826`, RSC `0x1814` and HR `0x180D` to Zwift;
- heart rate and cadence from a Garmin watch in Virtual Run, or heart rate
  from a BLE chest strap;
- start/stop, speed +/-, incline +/-, emergency stop;
- auto-incline from Zwift terrain, clamped and quantised to the treadmill
  range, with console/manual override;
- console button/status synchronisation: the treadmill remains authoritative.

Consequences:

- Xcode is required to build and sign the app. Free provisioning expires after
  seven days; a paid developer account is needed for long-term installs.
- The iPhone must stay in the foreground during a workout. The app disables the
  idle timer and declares the BLE background modes, but iOS may suspend
  advertising in the background.
- The iPhone must be charged or on a stand for long sessions.
- The Mac is only needed for Zwift.

## ADR-0008: Zwift incline control needs a KICKR RUN identity

Context: Zwift Run does not expose its native incline/Controllable tile to
generic FTMS treadmills. It does so for a Wahoo KICKR RUN (or a device that
presents itself as one). QZ works around this by renaming its virtual device
to `KICKR RUN` on Android, or by reading the gradient from the Zwift API on
other platforms.

Decision: add an optional **KICKR RUN mode** to the bridge. When enabled, the
BLE peripheral advertises as `KICKR RUN`; the existing FTMS Control Point
forwards `Set Target Inclination` to the Domyos. The normal `DomyosBridge`
identity remains the default for speed/HR/cadence.

Consequences:

- The user must forget and re-pair the device in Zwift after changing the mode.
- Zwift may show the KICKR RUN kit and gradient HUD; this is expected.
- If Zwift still refuses to send incline, the fallback is the QZ-style API
  gradient polling (requires Zwift credentials) or a DIRCON/KICKR RUN-style
  bridge. Those are out of scope for the current iOS app.
- Cadence is sent with the RSC profile, flags `0x02` (total distance only),
  as QZ's virtual treadmill does. The stride length field is deliberately not
  sent: some clients derive cadence from stride instead of the mandatory
  cadence field.

## ADR-0009: Live scope is treadmill speed and heart rate

Context: the RSC cadence packet is accepted by Zwift (the characteristic is
discovered and subscribed) but Zwift keeps displaying 0 SPM whatever flags we
send. Incline from Zwift also needs the KICKR RUN identity and re-pairing, and
was not reliable in practice.

Decision: for the current milestone the iPhone bridge broadcasts only FTMS
treadmill speed and heart rate. The RSC cadence service is not advertised by
default (`BridgeSettings.broadcastCadence = false`), Zwift-driven incline is off
by default (`autoIncline = false`) and the KICKR RUN identity is not used.
Incline stays under manual control from the app dashboard.

Consequences:

- Zwift pairs `DomyosBridge` for Run Speed and HR only; no Cadence or
  Controllable tile is offered.
- The RSC/`KICKR RUN` code and the packet format variants are kept in the kit
  and can be re-enabled later through the settings.
- The settings screen exposes only treadmill limits, status and sensor pairing.
