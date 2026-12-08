# FTMS visibility spike

This diagnostic advertises a virtual treadmill with fixed values:

- FTMS `0x1826`: Feature, Treadmill Data, Supported Speed/Incline Range,
  Control Point;
- RSC `0x1814`: RSC Feature and RSC Measurement;
- local name `DomyosBridge`;
- 4.0 km/h, 3.0 % incline, 160 steps/min.

It does not connect to the real treadmill. It is only used to answer one
question: can the Zwift machine see the bridge's advertisements?

```bash
swift spikes/ftms/main.swift
```

The process auto-exits after five minutes.

Result on 2026-12-08: advertising succeeds, but a `CBCentralManager` on the
same Mac does not see `DomyosBridge`, and no central subscribed during the
window. A BLE controller cannot consume its own advertisements, so the bridge
must run on a separate host. See ADR-0006 in `docs/decisions.md`.
