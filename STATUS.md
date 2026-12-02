# Status

- **Current milestone:** M0 (skeleton and CI) — done locally, CI pending.
- **Last done:** M0: package `CSV`, `scripts/check.sh`, CI on ubuntu+macOS, vendored csv-spectrum (12 cases, flat, with SOURCE.md), harness that runs every case; all 12 listed as expected failures (notImplemented) and tests pass.
- **Next step:** push M0, verify CI green on both OSes, then start M1 (strict reader).
- **Blocked on:** nothing.

## Notes

- `CSV.parse` throws `CSVError(kind: .notImplemented)` until M1; the harness requires every case in `expectedFailuresM0` to fail with exactly that, and any case not listed to pass — remove names from the set as M1 lands.
- Vendored suite is flattened (NAME.csv next to NAME.json) because SwiftPM flattens nested resource dirs.
- `location_coordinates.json` is a single object, not an array; the harness handles both shapes. Its CSV contains invalid UTF-8 (expected JSON uses U+FFFD).

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-02: M0 skeleton built; check.sh passes locally; pushing now.
- 2026-12-02: repository set up with README, AGENTS, ROADMAP and STATUS.
