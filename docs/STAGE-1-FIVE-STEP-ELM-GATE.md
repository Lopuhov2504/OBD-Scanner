# Stage 1 — Five-step read-only ELM integration gate

This change series contains five ordered commits on `develop/professional`.

1. Bridge complete ELM327 replies into the existing read-only ECU response pipeline.
2. Test command echo removal and prompt completion.
3. Test multi-frame ISO-TP and wrong ECU rejection.
4. Test adapter errors and malformed prompt rejection.
5. Document acceptance criteria and trigger the existing GitHub Actions validation pipeline.

## Acceptance criteria

- `swift test --package-path DiagnosticCore` succeeds.
- Unsigned iPhone IPA is built by `build-device`.
- Simulator launches and captures the professional workspace.
- Final `verify-ipa-artifact` job succeeds.
- No ECU write, coding, active-test, security-access, or routine-control command is enabled.
- No claim of live ECU support is made until the transport executor, real adapter capabilities, verified CAN routing, flow control, and physical-vehicle testing are complete.

## Important limits

The new normalization and response bridge are pure diagnostic-core components.
They do **not** yet connect the application's BLE/Wi-Fi command transport to a real ECU.
Existing app functions are unchanged by this five-step sequence.
GitHub Actions runs on commits and gates jobs *within each run*; separate commit runs are not guaranteed FIFO.
An unsigned IPA must be signed before installation on an iPhone.
