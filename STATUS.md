# Status

- **Current milestone:** M2 (dialects and lenient mode).
- **Last done:** M1: strict RFC 4180 reader over `Data` and `String` (UTF-8). 11/12 csv-spectrum cases pass; `location_coordinates.csv` is listed as a strict-mode failure (decision 0002) and must pass in lenient mode in M2. RFC 4180 §2 rules each have a passing and a failing test. 23 tests green.
- **Next step:** M2: `CSV.Dialect` (delimiter, quote, record end, BOM, trimming, lenient mode with warnings), `docs/DIALECTS.md`, and make `location_coordinates.csv` pass in lenient mode.
- **Blocked on:** nothing.

## Notes

- `CSV.parse` is strict by default; errors carry line, column (scalars) and byte offset.
- Vendored suite is flattened (NAME.csv next to NAME.json) because SwiftPM flattens nested resource dirs.
- `location_coordinates.json` is a single object, not an array; the harness handles both shapes.
- Decision 0001: bare CR and a leading BOM are strict errors. Decision 0002: `location_coordinates.csv` is a lenient-mode case.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-02: M1 pushed; strict reader + RFC 4180 §2 tests, 23 tests green locally.
- 2026-12-02: M0 pushed (4af57fc); CI green on ubuntu-latest and macos-latest. M0 done.
- 2026-12-02: repository set up with README, AGENTS, ROADMAP and STATUS.
