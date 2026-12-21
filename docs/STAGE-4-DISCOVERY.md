# Stage 4 — ECU discovery and identification

## First implemented increment (4.1–4.4)

- Session-bound, user-initiated standard Mode 01 PID 00 inventory on initialized BLE/Wi-Fi ELM sessions. No address sweep and no write operations.
- CAN 11/29-bit standard response parsing, exact service/PID/length/address checks, PID bitmap decoding, duplicate collapse and conflicting-reply rejection.
- Temporary ATS1/ATH1 and acknowledged restoration ATH0/ATS0, protocol recheck, disconnect on failure, no stale report after disconnect. Legacy ISO9141/KWP reports headerless line count, not inferred ECU addresses.
- Professional workspace displays actual observed addresses and PID support, without assigning ECU names. Synthetic unit tests cover both widths, malformed frames, restore failure, replacement session and legacy fallback.

Reference: Elm Electronics ELM327DSI, Setting the Headers, pp. 39–40 (https://www.mouser.com/datasheet/2/813/ELM327DS-2489024.pdf). The parser supports the specified normal-addressing format, not every clone or DLC setting.

## Remaining
4.5: documented exact vehicle/ECU route registry and independently verified adapter capabilities.
4.6: factory ECU read-only identification and part/software identifiers with per-ECU verified requests.
4.7: correlation of observed ECU identity to vehicle profile; no inferred identity.
4.8: complete discovery report and regression/device acceptance.

The advanced production route registry remains empty. No claim of full ECU scan, manufacturer K-line support, active tests, coding, or physical validation. Previous stage 2/3 open hardware/data work remains open. Hero image source binary has not been replaced by this commit; the rendering changes from 3efb6838 are retained.

## 4.5–4.8 implementation increment

- 4.5: scope/protocol-specific identification specification catalog, route validation, duplicate checks. Production catalog deliberately empty; provenance strings are not independent verification.
- 4.6: injected read-only identification reader for documented ASCII part/software/hardware identifiers, session and protocol checks, negative/timeout distinction. Synthetic fixture only; no production ECU bus integration or arbitrary DID entry.
- 4.7: correlate observed response address to exact selected profile and protocol references, as candidates only. No inferred identity and no automatic route creation.
- 4.8: shareable local standard discovery report, no VIN or serial, regression tests and existing CI/IPA workflow. Physical validation and complete factory coverage remain open. No hero binary replacement or simulator changes.

## 4.9–4.14 increments
- 4.9 exact variant route evidence registry and nine-brand coverage counters; zero production records.
- 4.10 one retry only for explicit NO DATA in the standard CAN discovery pass.
- 4.11 manufacturer and model field definitions; no inferred identity.
- 4.12 specification-specific ASCII, documented trailing padding and hexadecimal decoders for identification values.
- 4.13 scoped result snapshot preserving missing, positive, negative and timeout states independently.
- 4.14 separate hardware version, manufacturer and model accessors and synthetic multi-field regression tests.
These are software foundations; real factory identification requires independently verified routes, DIDs, encoding and adapter hardware. No production factory commands enabled. CI and physical acceptance not claimed here.

## 4.15–4.18 increments
- 4.15 standard observed CAN transport label per responding address, distinct from unknown factory application protocol.
- 4.16 offline exact-scope network/gateway reference model; production references empty, no switching or gateway bypass.
- 4.17 actual standard scan phase events and indeterminate progress UI (not invented percentages).
- 4.18 one bounded retry with 250 ms delay for explicit NO DATA only, including optional command echo. No retry on malformed data or transport timeout. This is a functional broadcast retry, not a targeted retry of unverified factory blocks.
CI and physical acceptance remain pending for this increment.

## 4.19–4.22 increments
- 4.19 explicit local history, bounded to 20 results, versioned storage, validation and deletion. Historical reports are not session evidence.
- 4.20 expanded scope and history labels in exported text, with catalog coverage and limitations.
- 4.21 compatibility assessment of observed standard exchange; no adapter family is automatically trusted for factory discovery.
- 4.22 integrated regression tests and physical acceptance checklist. Existing push CI builds and verifies unsigned IPA; simulator remains disabled. No physical tests or completed CI claimed by this commit.
