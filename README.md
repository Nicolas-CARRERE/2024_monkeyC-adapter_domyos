# 2024 Monkey C Adaptor Domyos

## Overview

This repository contains two parts of a Domyos treadmill bridge:

- a Garmin Connect IQ application written in Monkey C, for the Forerunner 955
  and other compatible devices;
- a macOS bridge written in Swift that connects to a Domyos-TC console over
  BLE and exposes the treadmill to Zwift.

The original idea was for the watch to relay treadmill metrics to Zwift. That
is not possible with Connect IQ: a Connect IQ app can be a BLE central, but it
cannot advertise a GATT server or act as an FTMS peripheral. The watch is
therefore the user interface and recorder, while the macOS bridge owns the BLE
link to the treadmill and the FTMS link to Zwift.

```text
[Domyos-TC console] --proprietary BLE--> [macOS bridge] --FTMS/BLE--> [Zwift]
                                               |
                                               +--custom BLE--> [Garmin watch]
```

## Project status

- [x] Reverse-engineer the Domyos-TC BLE protocol (init, status, start/stop,
      checksum).
- [x] Document the protocol in `docs/protocol.md`.
- [x] Add a hardware-free Swift protocol codec with golden-frame tests.
- [ ] Add the macOS CoreBluetooth bridge: central to the treadmill, FTMS/RSC
      peripheral to Zwift.
- [ ] Add the Connect IQ application: live metrics, controls and FIT developer
      fields.
- [ ] Add a hardware-in-the-loop checklist and packaging.

The current Connect IQ source is still the initial UI stub. The bridge domain
is implemented and tested; the CoreBluetooth adapters are next.

## Repository layout

```text
source/                 Connect IQ application (Monkey C)
resources/              Connect IQ resources
bridge/                 Swift package: pure Domyos protocol domain
  Sources/DomyosProtocol/
  Tests/DomyosProtocolTests/
docs/protocol.md        BLE protocol notes and captured frames
docs/decisions.md       Architecture decisions (ADRs)
compose.yaml            Containerised Swift domain tests
scripts/                Test and hook helpers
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

## Bridge

The bridge protocol domain is hardware-free and can be tested on any Mac:

```bash
cd bridge
swift test
```

The CoreBluetooth adapters and the FTMS service are not implemented yet. See
`docs/protocol.md` for the captured protocol and `docs/decisions.md` for the
architecture rationale.

Containerised test run:

```bash
docker compose --profile test run --build --rm test
```

## Testing

- Swift domain tests: `scripts/test.sh` (or `cd bridge && swift test`).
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

- Implement the macOS CoreBluetooth central and FTMS peripheral.
- Validate that Zwift sees a locally advertised FTMS treadmill on the same Mac.
- Implement the Connect IQ custom-service client and FIT developer fields.
- Capture and document the console display frame and button codes.

## License

MIT, see LICENSE file.
