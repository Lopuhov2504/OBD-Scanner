# Stage 4.43–4.47 software increment

Exact vehicle/market/transmission/network/protocol route planning now joins documented DID specifications to a single registered route. Bounded five-field identification batch uses the existing read-only executor, validates all specs before I/O, checks session before and after each exchange, preserves negative/timeout outcomes, stops on timeout or pending response, and exposes progress. Synthetic injected-transport test covers manufacturer/model/part/software/hardware fields.

This is not yet a live factory scanner. Production route, network and DID catalogs remain empty; no adapter has independently established raw CAN flow control. The batch is not wired to live app commands until these blockers are resolved. No unverified community address or generic UDS DID is promoted to an executable route. All nine brand groups remain in scope. Physical testing and final IPA acceptance are open.
