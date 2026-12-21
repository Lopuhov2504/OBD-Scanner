# Stage 2 — software integration and hardware acceptance

- 2.11: raw ISO-TP single-frame DID encoding, 11/29-bit fixtures. Advanced CAN remains disabled pending independently verified routes, padding and flow-control tests.
- 2.12: standard Mode 01 legacy ISO9141/KWP with ELM-managed initialization, strict headerless response validation; manufacturer-specific K-line is not implemented.
- 2.13: standard OBD response evidence bound to connection UUID and observed protocol. ATI branding and standard OBD replies do not certify ELM327/Vgate/OBDLink/STN advanced capabilities.
- 2.14: existing BLE/TCP disconnect invalidates evidence and pending commands; reconnect resets adapter via ATZ and reinitializes. No automatic replay or unsolicited reconnection.
- 2.15: CI core tests and unsigned IPA build, simulator intentionally skipped on develop.

Hardware acceptance remains open: physical BLE/TCP adapters, legacy vehicles (both KWP initialization variants and ISO9141), CAN 11/29-bit receive flow control, padding, disconnect/reconnect, and independently documented ECU routes. No claim of full adapter compatibility or release readiness.

## Stage 2.16 — strict legacy live data

All 13 standard live PIDs in the app now use fixed-width Mode 01 validation on ISO9141/KWP sessions; conflicting headerless responders are not arbitrarily selected. Invalid/no-data replies clear the current displayed value without marking legacy PIDs permanently unsupported. ATDPN must identify a non-automatic selected protocol before session evidence is created. Existing non-legacy PID parsing remains unchanged. Synthetic regression tests cover widths, ambiguous responders and NO DATA. No new manufacturer-specific K-line or advanced CAN capability claims. Physical acceptance remains pending.
