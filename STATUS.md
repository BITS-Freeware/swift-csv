# Status

- **Current milestone:** none open. M0 to M8 are done, and 0.2.0 is released.
- **Last done:** a full review for 0.2.0 (see 0.2.0 in `CHANGELOG.md`). The
  lenient reader agrees with Python's `csv` module on 60,000 random inputs.
- **Next step:** none open.
- **Blocked on:** nothing.

## Notes

- `CSV.parse` is strict by default; errors carry line, column (scalars), and byte offset.
- Vendored suite is flattened (NAME.csv next to NAME.json) because SwiftPM flattens nested resource dirs.
- `location_coordinates.json` is a single object, not an array; the harness handles both shapes.
- Decision 0001: bare CR and a leading BOM are strict errors. Decision 0002: `location_coordinates.csv` is a lenient-mode case. Decision 0003: lenient reuses the strict parser with a flag; the upstream CSV/JSON phone-number mismatch is documented, not edited.
- The vendored `location_coordinates.csv` phone number (`2095257564`) disagrees with its own JSON (`1234567890`) — an upstream data inconsistency, verified against max-mapper/csv-spectrum.
- README examples are guarded by `READMEExampleTests` so the docs cannot drift from the API.

## Needs the Maintainer

- Changes left for a decision: an option to allow duplicate header names,
  support for lists in a field, and Swift 6 language mode.

## Log

- 2026-12-23: review for 0.2.0: columns from coding keys, single-value types,
  one reader over bytes, and CI with a pinned action (194 tests). Older entries
  are in `docs/LOG.md`.
- 2026-12-23: version 0.2.0.
- 2026-12-24: releases come from a workflow once CI passes on `main`.
- 2026-12-25: the README lists the web pages to keep current with each release.
- 2026-12-29: the working guide says which cryptography may be added.
