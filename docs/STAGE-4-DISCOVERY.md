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
