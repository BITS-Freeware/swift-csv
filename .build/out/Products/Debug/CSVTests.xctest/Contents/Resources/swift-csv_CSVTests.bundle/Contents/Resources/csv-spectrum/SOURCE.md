# Vendored conformance suite

- Upstream: https://github.com/max-mapper/csv-spectrum
- Commit: `d30e80f8b99d2eecb3778f1d7b9ed1cb425502ec` (2024-07-04)
- License: BSD-2-Clause (upstream `package.json` declares `"license": "BSD-2-Clause"`).
- Vendored files: the 12 `csvs/*.csv` and 12 `json/*.json` files, copied verbatim
  and flattened into this directory (each `NAME.csv` next to its `NAME.json`),
  because SwiftPM flattens nested resource directories.
- To update: re-clone upstream at a new commit, copy the 24 files over, and record the new commit here.
