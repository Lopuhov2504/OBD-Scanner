# Stage 4.35–4.38 — final software acceptance increment

- 4.35: per-brand component/route/identification coverage shown separately in the app. No implied vehicle compatibility.
- 4.36: exact variant readiness regression tests. Documentary evidence alone never grants permission to transmit.
- 4.37: physical acceptance procedure below; not executed.
- 4.38: existing push workflow builds and verifies unsigned IPA; check CI result after push.

## Physical acceptance procedure
1. Sign and install the verified IPA on an authorized iPhone.
2. Park vehicle safely. Record vehicle model/year/variant, adapter exact model/firmware and connection type. Do not include full VIN in shared reports.
3. Connect supported BLE/Wi-Fi adapter, verify standard OBD session and select “Проверить адаптер”.
4. Run “Обнаружить ECU”. Record observed protocol, responding addresses or headerless reply count, and any errors.
5. Check normal live readings after scan, save/export historical result, disconnect/reconnect, confirm old result is not shown as current.
6. Repeat for independently documented hardware/protocol combinations; record actual pass/fail, not assumed compatibility.
7. Factory identification acceptance is blocked until independently validated routes, identification specifications, network and hardware capabilities exist. No address sweep or gateway bypass.

Production factory route and DID catalogs remain empty. Ten component references are not ten verified routes. Lancia and Citroën documentation gaps remain. No physical tests, signed IPA, or HD hero binary replacement claimed here.
