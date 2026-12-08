# Domyos-TC BLE protocol

Status: reverse-engineered on 2026-12-08 from a Domyos-TC console.
The console advertises as `Domyos-TC-XXXX`; the exact suffix is intentionally
redacted in this document.

This note covers the subset needed by a bridge:

- read live speed, incline, elapsed time, heart rate and running state;
- set speed and incline;
- start and stop the belt.

It is a clean-room description based on observed traffic. The reference
implementation in `qdomyos-zwift` (GPL-3.0) was used as behavioural
documentation only; no code was copied.

## 1. Hardware and GATT

The console uses an ISSC/Microchip BM70 transparent-UART BLE module.

Device Information:

| Field | Value |
| --- | --- |
| Manufacturer | `ISSC` |
| Model | `BM70` |
| Firmware | `009500` |
| Hardware | `5505 102_BLDK3` |

The advertising packet contains only the local name. It has no service UUID,
no manufacturer data and no service data. A central therefore has to scan
without a service filter and match the device name.

GATT:

| Role | UUID |
| --- | --- |
| Service | `49535343-FE7D-4AE5-8FA9-9FAFD205E455` |
| Write characteristic | `49535343-8841-43F4-A8D4-ECBE34729BB3` |
| Notify characteristic | `49535343-1E4D-4BD9-BA61-23C647249616` |

The write characteristic supports write with and without response. The notify
characteristic must be subscribed before the init sequence.

There is no FTMS service (`0x1826`) and no authentication or encryption
observed. The device does not send notifications until the init sequence has
been written.

## 2. Framing and checksum

Frames are byte streams. The last byte of a frame is an 8-bit additive
checksum:

```text
checksum = sum(frame bytes except the checksum) mod 256
```

Verified on every captured frame.

The BM70 forwards UART bytes over BLE. With a large ATT MTU, macOS delivers a
26-byte status frame in one notification. With a 20-byte payload limit, the
same frame arrives as `20 + 6` bytes and must be reassembled. Any bridge must
handle both.

Command frames are echoed by the console with the command byte increased by
`0x10`:

| Command | Echo |
| --- | --- |
| `F0 C8 ...` | `F0 D8 ...` |
| `F0 AD ...` | `F0 BD ...` |
| `F0 CB ...` | `F0 DB ...` |

Echoes are acknowledgements, not status reports. Ignore them when parsing
metrics.

## 3. Init sequence

Connect while the belt is stopped, subscribe to the notify characteristic,
then write:

| TX | RX | Meaning |
| --- | --- | --- |
| `F0 C8 01 B9` | `F0 D8 01 C9` | set speed and incline to zero |
| `F0 C9 B9` | `F0 D9 00 05 40 00 01 0F` | query |
| `F0 A3 93` | `F0 B3 01 06 00 00 AA` | query |
| `F0 A4 94` | `F0 B4 13 29 00 1A 91 00 00 00 00 00 8B` | query |
| `F0 A5 95` | `F0 B5 00 DB 00 00 80` | query |
| `F0 AB 9B` | `F0 BB 05 6D 00 00 00 1D` | query |
| `F0 C4 03 B7` | `F0 D4 03 C7` | query |

Safety note: the first init frame sets speed and incline to zero. Connecting
to a running treadmill stops the belt. A bridge must connect before the
workout, not in the middle of a run.

After init, the console answered each write with one status frame in our
captures. No unsolicited stream was observed; a 2 Hz poll was sufficient.

## 4. Status frame (`F0 BC`, 26 bytes)

Captured frames:

```text
Stopped:
F0 BC 00 00 00 64 00 00 00 3C 00 00 00 00 0A 00 00 00 00 00 00 01 00 00 01 58

Running at 4.0 km/h, 3.0 % incline:
F0 BC 04 06 00 64 00 28 00 3C 00 00 00 00 0A 00 00 00 00 00 1C 01 00 00 01 A6
```

Layout for this console:

| Offset | Size | Field | Encoding |
| --- | --- | --- | --- |
| 0 | 2 | header | `F0 BC` |
| 2 | 2 | incline | big-endian; `1000` = 0.0 %, so `1030` = 3.0 % |
| 4 | 2 | unknown | constant `0x0064` (100) in captures |
| 6 | 1 | unknown | `0x00` |
| 7 | 1 | speed | `value / 10` km/h, so `0x28` = 4.0 km/h |
| 8 | 1 | unknown | `0x00` |
| 9 | 1 | unknown | constant `0x3C` (60) in captures |
| 10 | 2 | calories raw | not validated |
| 12 | 2 | distance raw | not validated |
| 14 | 2 | unknown | constant `0x0A00` in captures |
| 16-17 | 2 | unknown | zero in captures |
| 18 | 1 | heart rate | bpm, `0` = no strap |
| 19 | 1 | unknown | zero in captures |
| 20 | 1 | elapsed | seconds since start; observed `0x1C` = 28 s |
| 21 | 1 | unknown | `0x01` in captures |
| 22 | 1 | button event | `0x06` start, `0x07` stop, other codes for console keys |
| 23 | 1 | unknown | zero in captures |
| 24 | 1 | session flag | `1` while a session is active, `0` after an explicit stop; not a running indicator |
| 25 | 1 | checksum | additive checksum of bytes 0-24 |

Running state must be derived from speed (`p[7] != 0`), not from `p[24]`.

Incline decoding:

```text
raw = (frame[2] << 8) | frame[3]
if raw == 0:        incline = 0.0          # no data while stopped
elif raw > 10000:   incline = (raw - 65512) / 10.0
else:               incline = (raw - 1000) / 10.0
clamp to >= 0
```

The `raw == 0` case is a sentinel observed while the belt is stopped. A live
0.0 % incline is expected to be `1000` (`0x03E8`); this still needs a capture
at 0 % while running.

Distance and calories are not yet validated: both stayed at zero during a
10-second capture. Do not expose them as reliable metrics until a longer
capture confirms their offsets and scaling.

## 5. Commands

### No-op / poll

`F0 AC 9C`

The console answers with one `F0 BC` status frame. Polling at 2 Hz is enough
for a bridge. The status frame is also sent after other writes.

### Set speed and incline

23 bytes, checksum at the end:

```text
F0 AD FF FF [speed_hi] [speed_lo] FF FF FF FF FF FF FF [incline_hi] [incline_lo] FF FF FF FF FF FF FF [checksum]
```

Speed and incline are `value * 10` encoded big-endian. Example for 4.0 km/h
and 3.0 %:

```text
F0 AD FF FF 00 28 FF FF FF FF FF FF FF 00 1E FF FF FF FF FF FF FF D3
```

### Start sequence

The official app uses the init sequence, then:

1. set speed/incline (above);
2. `F0 CB 02 00 08 FF FF FF FF FF FF FF FF FF FF FF FF FF 01 00` +
   `00 01 FF FF FF FF B6` (27 bytes total);
3. `F0 AD FF FF 00 05 FF FF FF FF FF FF FF 00 00 FF FF FF 01 FF` +
   `FF FF 94` (23 bytes total);
4. `F0 CB FF FF FF FF FF FF FF FF FF FF FF FF 01 00 14 01 FF FF` +
   `FF FF FF FF FF FF BD` (27 bytes total);
5. set speed/incline again.

The sequence ramps from 0.5 km/h to the requested speed. Validated at
4.0 km/h / 3.0 %: the belt started, the status frame reported `p[7] = 0x28`
and `p[2..3] = 0x0406`.

Packet boundaries above follow the official app. A BLE bridge may split each
full packet at 20 bytes; the console treats the writes as a byte stream.

### Stop

`F0 C8 00 B8`

The console echoes `F0 D8 00 C8`, then reports speed `0.0` and session flag `0`.

### Display update (not implemented yet)

The official app sends a 27-byte `F0 CB` frame once per second to mirror
elapsed time, speed, incline, heart rate, calories and distance on the
console display. It is not required to read metrics, but it may be required
to keep the console display in sync. To be captured and documented before
implementing.

## 6. Safety rules for a bridge

- Connect and run the init sequence only when the belt is stopped.
- Never reconnect silently during a workout: init sets speed to zero and
  stops the belt. A dropped link must be surfaced to the user; a watchdog
  should fail safe (stop), not race.
- Clamp speed and incline to the console limits before writing.
- Require an explicit user action to start the belt. Never auto-start on
  connection.
- Send a stop command on normal shutdown and on unrecoverable errors.
- Bound the control loop: if status frames stop arriving, do not keep
  commanding speed.

## 7. Open points

- Calibrate distance and calories with a longer capture.
- Capture a running 0.0 % incline to confirm `1000` = 0 %.
- Confirm console limits (`0x0064`, `0x003C`, `0x0A00`) and model variants
  (T540C, T900C, T900A, Intense Run).
- Capture the `F0 CB` display frame and button codes for console keys.
- Confirm whether a negative incline exists on this model (currently clamped
  to zero).

## 8. References

- `qdomyos-zwift`, `src/devices/domyostreadmill/` (GPL-3.0): behavioural
  reference for the Domyos treadmill protocol.
- `Palantir555/domyos-el500-hack` (CC BY-NC-SA 4.0): BLE GATT methodology.
- Existing Connect IQ app "Domyos Treadmill" by IgnasBagdonas: prior art for
  connecting a Garmin watch to a `Domyos-...` console.

These references are not copied into this repository. See
`docs/decisions.md` for the licensing rationale.
