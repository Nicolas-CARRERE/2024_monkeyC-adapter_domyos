# DomyosBridge

Swift protocol domain for the Domyos-TC treadmill console.

This package currently contains the pure, hardware-free part of the bridge:

- additive checksum;
- `F0 BC` status frame parser (speed, incline, elapsed, heart rate, running);
- init, speed/incline, start and stop command builders;
- stream reassembler for whole or `20 + 6` byte frames.

The CoreBluetooth adapters, the FTMS/RSC peripheral and the Connect IQ custom
service are the next steps. They will live next to this package and depend on
`DomyosProtocol`.

## Layout

```text
bridge/
  Package.swift
  Sources/DomyosProtocol/
    Checksum.swift
    Commands.swift
    DomyosProtocolError.swift
    FrameAssembler.swift
    ProtocolConstants.swift
    TreadmillStatus.swift
  Tests/DomyosProtocolTests/
```

## Test

```bash
cd bridge
swift test
```

The tests use golden frames captured from a real console. They must stay
hardware-free and deterministic.

A containerised run is available from the repository root:

```bash
docker compose --profile test run --build --rm test
```

The Connect IQ build and the CoreBluetooth hardware tests are not part of this
package; see the repository `README.md`.
