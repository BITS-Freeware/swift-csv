# 0007 — Encode header from stored properties via Mirror

Superseded by [decision 0010](0010-one-byte-reader-and-coding-key-columns.md).

## Context

M6 requires `CSVEncoder` to emit a header for a `Codable` type. The ROADMAP
says "columns by header name or `CodingKeys`". The natural source is the
type's `CodingKeys`, but two Swift limitations block that:

- `CodingKeys` is not a protocol requirement of `Encodable`, so a generic
  `encode<T: Encodable>` cannot name `T.CodingKeys` at all.
- Even where it can be named, the compiler-synthesized `CodingKeys` enum does
  not conform to `CaseIterable`, so `allCases` is unavailable.

A further constraint: the public API must stay `encode<T: Encodable>` (the
tests use plain `Codable` types), so a `CSVRow` protocol with a `CodingKeys`
requirement is not an option.

There is also a correctness requirement: a `nil` optional must still produce
its column as an empty field. But the compiler-synthesized `encode(to:)`
omits `nil` optional keys entirely (it calls neither `encodeIfPresent` nor
`encodeNil` for them), so the encoder can never learn of a column from the
container callbacks alone. The header must be derived up front.

## Decision

Derive the header from the value's stored properties via `Mirror`, in
declaration order:

```swift
Mirror(reflecting: value).children.compactMap { $0.label }
```

`Mirror` reflects every stored property in declaration order and includes
`nil` optionals, so every column is present even when the value omits it. For
standard structs this matches the type's `CodingKeys` order and names. The
encoder pre-seeds every column as an empty field before calling
`value.encode(to:)`, so a `nil` optional lands as an empty field.

## Consequences

- Works with plain `Codable` types; no protocol conformance required.
- The header is fixed by the first value's property set; all rows use it.
- A type whose stored properties do not match its `CodingKeys` (custom
  `encode(to:)` with different keys, computed properties, or `@objc`/
  underscored names) will encode columns named by the stored property, which
  may differ from what a hand-written `encode(to:)` would emit. This is an
  accepted limitation for M6; the common case (synthesized `Codable` structs)
  is exact.
- `Mirror` is a Foundation API, so this is portable to Linux.
