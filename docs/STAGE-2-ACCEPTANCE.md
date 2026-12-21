# Stage 2 — software integration and hardware acceptance

- 2.11: raw ISO-TP single-frame DID encoding, 11/29-bit fixtures. Advanced CAN remains disabled pending independently verified routes, padding and flow-control tests.
- 2.12: standard Mode 01 legacy ISO9141/KWP with ELM-managed initialization, strict headerless response validation; manufacturer-specific K-line is not implemented.
- 2.13: standard OBD response evidence bound to connection UUID and observed protocol. ATI branding and standard OBD replies do not certify ELM327/Vgate/OBDLink/STN advanced capabilities.
- 2.14: existing BLE/TCP disconnect invalidates evidence and pending commands; reconnect resets adapter via ATZ and reinitializes. No automatic replay or unsolicited reconnection.
- 2.15: CI core tests and unsigned IPA build, simulator intentionally skipped on develop.

Hardware acceptance remains open: physical BLE/TCP adapters, legacy vehicles (both KWP initialization variants and ISO9141), CAN 11/29-bit receive flow control, padding, disconnect/reconnect, and independently documented ECU routes. No claim of full adapter compatibility or release readiness.

## Stage 2.16 — strict legacy live data

All 13 standard live PIDs in the app now use fixed-width Mode 01 validation on ISO9141/KWP sessions; conflicting headerless responders are not arbitrarily selected. Invalid/no-data replies clear the current displayed value without marking legacy PIDs permanently unsupported. ATDPN must identify a non-automatic selected protocol before session evidence is created. Existing non-legacy PID parsing remains unchanged. Synthetic regression tests cover widths, ambiguous responders and NO DATA. No new manufacturer-specific K-line or advanced CAN capability claims. Physical acceptance remains pending.

## Stage 2.17–2.24 — transport hardening and physical acceptance preparation

- 2.17/2.22: adapter inspection now repeats standard 0100 with session/protocol correlation and strict payload validation. Reported ELM327/Vgate/OBDLink/STN identity never grants advanced capabilities.
- 2.18: classic CAN ISO-TP rejects oversized/interrupted frames, mismatched DID and extra frames after completed response. Existing 11/29-bit fixtures retained.
- 2.19: offline flow-control capture parser validates status, block size and separation time. This does not transmit FC or establish adapter flow-control support.
- 2.20: the fresh standard Mode 01 probe also works with the legacy ISO9141/KWP parser. Manufacturer-specific K-line remains blocked until documented commands and physical tests exist.
- 2.21: queued operations stop if their session is replaced; cancellation checked after exclusive execution. Manual reconnect remains mandatory, with no replay.
- 2.23: regression tests and existing unsigned IPA workflow.
- 2.24: physical acceptance matrix below; no results fabricated.

| Physical test | Required evidence | Status |
| --- | --- | --- |
| ELM327 BLE / Wi-Fi | exact adapter model and firmware, 0100/ATDPN exchange, reconnect log | pending |
| Vgate BLE / Wi-Fi | same, actual supported transport | pending |
| OBDLink BLE / Wi-Fi where supported | same, actual supported transport | pending |
| CAN 11/29-bit | independently documented route, paired capture including FC, padding and timing | pending |
| ISO9141 / KWP slow and fast | supported vehicle/bench, initialization and read-only capture | pending |
| Disconnect/reconnect | interrupted read, stale response rejected, fresh handshake | pending |

Do not test advanced requests on an unverified route. Keep vehicle stationary, use supported interfaces, redact VIN and other identifying details before sharing logs. Software CI is separate from physical acceptance. No simulator or signing changes.

## 2.25–2.28 software increment
Session-scoped standard adapter assessment for reported ELM327/Vgate/OBDLink families; no inferred advanced capabilities. Offline ISO-TP flow-window validation with block size, wait limit and monotonic STmin checks; does not transmit flow-control frames or prove adapter timing. Three WAIT frames allowed as a conservative local capture policy, not a universal vehicle requirement. Hardware acceptance remains pending.

## 2.29–2.32 software increment
- 2.29 configurable offline first-response, inter-frame and total capture deadlines using monotonic timestamps; no claim of real CAN timing enforcement.
- 2.30/2.32 exact variant/network/protocol/session address planning from documented references, no automatic bus switching or command execution; production records remain empty.
- 2.31 offline ISO9141 three-byte header/checksum and addressed KWP frame validation, plus bounded standard legacy reply rows. Not a physical K-line initialization driver.
- Corrected adapter probe session binding so a probe from a replaced connection cannot be relabeled as current. Synthetic regression tests. Physical hardware and exact manufacturer timing/network data remain required. Stage 4 changes preserved.

## 2.33–2.36
Opt-in single reconnect after an established idle transport closes. No replay, no reconnect during live polling or pending diagnostic operations, no retry after initialization failure or command timeout. User disconnect cancels pending recovery. Two-second delay is a conservative local policy; BLE peripheral availability and Wi-Fi reachability require physical tests. Tests cover eligibility. Physical acceptance pending; push CI produces unsigned IPA.

## 2.37–2.40
Combined strict classic-CAN capture validator checks address direction, first/consecutive frame sizing, flow-control permission, block size, separation and configured deadlines. Network observations bind nominal standard CAN rate and identifier width to a session and named network; do not identify HS/MS physical wiring or authorize switching. Synthetic tests only. Physical flow-control transmission, actual bus timing, additional network access and hardware validation remain open.

## 2.41–2.44
Integrated read-only adapter capability inspection in the iOS app: ATI/ATDPN/ATDP/0100/ATDPN, exact session binding, protocol-change invalidation, bounded strict standard Mode 01 parsing, union of observed PID bitmaps, transport family and explicit unverified features. No synthetic legacy observation for CAN; unsupported user CAN/J1939 protocols rejected by this standard check. Fixtures cover ELM327, Vgate, OBDLink and legacy protocol variants. Factory K-line initialization, physical network switching and advanced brand-specific capabilities remain blocked until documented hardware and vehicle tests; no vendor commands guessed.

## 2.45–2.48
Added user-initiated standard connection stability check in the app: ten read-only PID 00 requests, one-second intervals, before/after protocol verification, monotonic prompt latency, no retries after failure, progress and report. Works through the same BLE/Wi-Fi channel; OBDLink identity is not proof of device support. Synthetic tests validate count, latency and early termination. Hardware acceptance remains pending; capture actual adapter model/firmware, iOS version, vehicle variant, observed protocol, results of short and extended idle/load tests, recovery, and CAN/K-line analyzer evidence before enabling advanced capabilities. CI push produces unsigned IPA, not physical acceptance.

## 2.37–2.40 follow-up
Offline capture validation now rejects premature repeated flow-control frames, backwards timestamps across both directions and incomplete end-of-capture. Tests cover each failure. No physical transmission or additional bus support is claimed.

## Closing work within 2.37–2.40 (no new numbered stages)
Receiver-side ISO-TP controller generates a bounded CTS flow-control action after FF and at each block boundary, requires external raw CAN transmission confirmation, checks address, timing, sequence, and completion with existing capture validator. Tests use synthetic frames only. Reference: https://docs.kernel.org/networking/iso15765-2.html. No direct ELM prompt transport integration or physical timing verification. Real raw CAN interface and analyzer evidence remain required. Stage 3 and later development frozen until Stage 2 acceptance.

## Closing work within 2.45–2.48
Added selectable 10/300-request standard OBD stability check, periodic protocol checks every 30 requests, stop control (current prompt must complete or timeout), report sharing, and synthetic regression tests. This measures application-level reply latency only. Physical 300-request runs must be performed on the user's actual adapters. All later stages remain frozen. No physical acceptance result has been recorded.

## Closing work within 2.39–2.45: OBDLink/STN vendor protocol observation
Added documented STN standard K-line, HS-CAN and MS-CAN preset metadata from OBDLink FRPM F section 8.6 (https://www.scantool.net/scantool/downloads/682/obdlink_frpm_f.pdf). Live adapter inspection optionally queries STPR and STPBRR only for reported OBDLink/STN identities. Mismatched known preset or bitrate invalidates the session; no unsupported vendor commands on generic/Vgate identities. Reported speed is not an analyzer measurement. No physical bus switching is enabled. Manual PDF screenshot endpoint unavailable; table text used. Hardware-specific K-line and extra network acceptance remain open. No changes to later stages.

## Closing work within 2.39–2.42: explicit standard connection protocol
Added a user-selectable standard protocol for a fresh connection: automatic, J1850, ISO9141, KWP slow/fast, CAN 11/29 bit at 250/500 kbit/s. Manual mode uses ATM0 and ATTP (ELM327L DSB https://www.elmelectronics.com/wp-content/uploads/2017/04/ELM327L_DSB.pdf), validates acknowledgments and rejects ATDPN fallback or mismatch. Recovery will not reconnect with a changed selected protocol. Automatic setting retains existing ATSP0 behavior. No manual manufacturer initialization or physical MS-CAN switching inferred. PDF screenshot service unavailable; command description text checked. All later stages remain frozen.

## Closing work within 2.37–2.40: adapter-side ISO-TP FC
Existing guarded ELM raw-CAN configuration now builds an explicit receive filter and route-specific flow-control header/data before enabling FC. BS=0; STmin code validated, default 0 only for the existing bench fixture path. Commands follow ELM327L DSB (https://www.elmelectronics.com/wp-content/uploads/2017/04/ELM327L_DSB.pdf), pp. 18–19, 62. No production authorization changed. Tests cover 11/29-bit exact commands and reserved STmin rejection. Adapter must be shown to apply receive filtering before FC on a real isolated bench; physical confirmation is not inferred from OK. STN reported bitrate comparison accepts a 1% local rounding tolerance; this is not physical validation. All later stages remain frozen.

## Closing work within 2.39–2.42: STN channel selection on an isolated bench
Added a serial STN channel configuration executor for an independently documented exact device/firmware/network preset (HS/MS CAN), with standard evidence revoked before STPC/STP, strict acknowledgements, STPR/STPBRR readback, no fallback, and invalidation on errors. Source: OBDLink FRPM F section 8.6. Tests cover no approval, mismatched hardware, successful synthetic switch and wrong readback. Not wired to the car UI: no independently verified physical bench profiles yet exist. STP acknowledgement does not prove physical bus traffic. Vgate/ELM clones do not inherit STN channel selection. Later stages frozen.

## Closing work within 2.41: addressed KWP read transport
Implemented a restricted physical-addressed KWP2000 ReadECUIdentification (1A/5A) raw-frame exchange with explicit identifier/response format, checksum, reverse address validation, monotonic deadline, pending-response invalidation, and a required exact approved isolated-bench route. Service IDs verified against https://www.ime-actia.de/en/vehicle-diagnostics/kwp-2000-on-k-line/ and ISO 14230-3 public catalog text. No manufacturer identifiers or initialisation profiles inferred; no arbitrary commands or writes. Requires an actual raw K-line interface and verified ECU initialization before use. Synthetic tests only; no live app command activation. ISO9141 standard support remains separate. Later stages frozen.
