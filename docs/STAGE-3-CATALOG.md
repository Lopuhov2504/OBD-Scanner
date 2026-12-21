# Stage 3 — reference vehicle catalog

Initial independently authored model-name index: 126 entries in nine brand groups. This is a navigation seed, not a complete historical model catalog or a verified diagnostic compatibility list. Model names are not imported from the APK. Generation/year/engine/transmission and ECU mappings require independent documentation and verification. No ECU addresses or protocol support are inferred. UI permits manual entry and clears stale dependent fields when the brand or model changes.

## Generation and year selection

12 initial reference windows across all nine groups; sources stored per entry. Windows deliberately do not claim complete model-year or production coverage. The generation/year selector is scoped to the current model, with manual fallback. No diagnostic address or capability is inferred.

## Engine and transmission examples

14 examples across nine groups with explicit source URLs and separate model year/reference year. Source power units are retained; missing displacement, trim or transmission are not guessed. The profile supports manual engine/fuel/displacement/power/transmission/trim entry. A reference is only shown as selected when fields match; dependent data clears when the vehicle selection changes. The example catalog is not complete and does not authorize ECU commands. Some generation associations are catalog navigation references rather than VIN-specific manufacturer confirmation.

## ECU / protocol associations

Exact scope (brand, model, generation, year, engine), typed ECU family, ELM protocol code and evidence. Validation rejects incomplete scopes, automatic/unknown protocol codes, missing evidence and duplicate IDs. Production association registry remains empty until independent documentation is obtained; no routes are created from these records. UI explicitly shows unknown status. Synthetic tests only.

## VIN-assisted profile selection

User-initiated vPIC HTTPS lookup of entered or connected vehicle VIN with explicit disclosure and confirmation. Strict VIN character/length checks; exact unambiguous catalog model matching, brand aliases, model year preview. Applying a suggestion clears previous generation and powertrain fields. No ECU/protocol or engine inference. Manual fallback for unsupported markets and unknown models. Parser tests use synthetic responses; live endpoint and device UI not tested here.

## Stage 3.12 — integration acceptance

Cross-catalog integrity tests check unique model, generation and powertrain records, parent links, explicit model years, end-to-end synthetic VIN selection, and closed ECU routes. The workspace reports actual catalog counts, including uncovered models and documented/tested ECU counts. CI builds the unsigned IPA with simulator disabled on the development branch. A passing build is acceptance of this initial software baseline only, not completion of the full manufacturer catalog. Missing source-verified generation/powertrain variants, ECU/protocol associations, source audits and physical validation remain open.

## Stage 3.13–3.20 — extended reference coverage, first batch

Added nine manufacturer reference-year entries (descriptive series labels, not asserted factory chassis codes) and 15 powertrain examples, including hybrid and electric versions. Source-year entries are not production ranges. Added explicit user-initiated vPIC make/year query for all nine groups (US scope, years 1996+, exact make filtering; no VIN sent), separate from the offline index. Added four conditional ECU document references for Alfa Romeo Giulia/Stelvio from FCA W05; these have no documented protocol or transport address and are kept separate from the empty production association registry. Current standard OBD session protocol is displayed separately, not assigned to ECU records. Added cross-source regression tests. Source URLs for this batch were checked against public manufacturer material; existing records still require audit. Full worldwide catalog, verified ECU/protocol mappings, live transport and UI testing remain open. No change to advanced command gates or simulator settings.
