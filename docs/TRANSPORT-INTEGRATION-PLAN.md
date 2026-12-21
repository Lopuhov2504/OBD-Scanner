# Professional diagnostics — next-stage integration contract

## Current implementation
- `OBDService` owns the existing BLE / Wi-Fi connection and serializes ELM commands.
- `DiagnosticCore` contains a strict CAN text frame parser, ISO-TP reassembler,
  UDS decoder, read-only request coordinator, evidence-based ECU routes and
  adapter capability gates.
- The parser handles **only** headered, space-separated CAN frames from a
  previously configured adapter. It does not configure adapters, send flow-control,
  interpret mixed-format transcripts, or discover vehicles automatically.
- Neither the professional UI nor this module currently performs real ECU scans.

## Next transport integration milestones (must be independently validated)
1. Record a sanitized, permissioned ELM327 transcript from a known test adapter.
   Remove VIN, serial number and personal identifiers from fixtures.
2. Implement adapter negotiation: determine whether CAN headers, flow control,
   11/29-bit addressing and request header selection are actually supported.
3. Build a transport bridge that exclusively uses `OBDService`'s serialized
   command channel; avoid racing standard OBD-II polling.
4. Bind verified routes to independently documented brand/model/ECU variants;
   never infer an ECU address solely from a brand or generic ECU family.
5. Process replies with strict frame parsing, ISO-TP reassembly, request
   correlation, timeouts and cancellation.
6. Only expose a read-only scan button when both the adapter and ECU route
   pass verification; otherwise show a clear unavailable state.
7. Test on a simulator with synthetic frames, then on a real vehicle with
   explicit user approval. No coding, active tests or write operations.

## Build and verification
Every push to `develop/professional` runs:
`diagnostic-core-tests` → `build-device` → `capture-simulator`.
These are sequential jobs **within one workflow run**. GitHub does not
guarantee FIFO ordering across independent runs; new commits create new runs.
The last known stable version remains on `main`.

## Coverage and provenance
The nine brand groups were observed as columns in the supplied reference APK.
They are **not** a verified list of all supported vehicles. Do not copy
proprietary database contents into the app. Add independent evidence for
every vehicle profile, route and command before claiming support.
