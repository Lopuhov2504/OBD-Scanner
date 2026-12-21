# Stage 4 acceptance

Software gates: source safety, DiagnosticCore tests, device build, unsigned IPA verification. Check latest commit workflow. Simulator disabled by user.

Physical acceptance (all pending):

| Test | Required evidence |
|---|---|
| ELM327 BLE / Wi-Fi where supported | exact device model, firmware, protocol, sanitized 0100 capture, restoration of ATH0/ATS0 |
| Vgate BLE / Wi-Fi where supported | same evidence, no inferred capability from ATI |
| OBDLink supported transport | same evidence, verified address width and flow control |
| CAN 11 and 29 bit | actual responder addresses, valid bitmap, repeat and disconnect behavior |
| ISO9141 / KWP | headerless standard replies, no inferred ECU count |
| Session replacement | no old scan or report presented as current |
| Nine brand groups | independently documented variant, market, transmission, network, ECU family, route and identification encoding per supported vehicle |
| Factory identification | verified read-only request/response, no gateway bypass, exact part/software/hardware values |
| iPhone | signed install, UI progress, report share, history persistence/deletion |

No factory route or additional network is enabled by this increment. Zero verified production route records is an unresolved coverage blocker. Hardware validation must be done on authorized vehicles while stationary. Hero HD resource still requires repository replacement.
