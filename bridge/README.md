# DomyosBridge

Swift package for the Domyos treadmill bridge.

## Targets

- `DomyosProtocol`: pure protocol codec (checksum, status frames, commands,
  stream reassembly). No I/O.
- `DomyosBridgeKit`: CoreBluetooth adapters and control logic:
  - central to the Domyos treadmill;
  - FTMS `0x1826`, RSC `0x1814` and HR `0x180D` peripheral for Zwift;
  - HR/cadence sensor central (watch Virtual Run or chest strap);
  - incline policy, console override and control state.
- `DomyosBridge`: macOS CLI fallback (`DomyosBridge` executable).

The iPhone app lives in `../ios`.

## Test

```bash
cd bridge
swift test
```

The protocol tests are hardware-free and can run in Linux:
`docker compose --profile test run --build --rm test` from the repository root.
The CoreBluetooth kit requires macOS; `scripts/test.sh` also typechecks the iOS
UI on macOS.

## macOS CLI

```bash
swift build -c release
.build/release/DomyosBridge --start --speed 4 --incline 3
```

The macOS bridge must run on a machine separate from Zwift (ADR-0006). See the
repository `README.md` for the durable launcher and the iPhone app.
