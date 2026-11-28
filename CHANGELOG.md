# Changelog

Notable changes to TDAmapper are recorded here.

## Unreleased

- Build intersection nerves from point memberships and eliminate concurrent writes to packed adjacency bits.
- Store point-to-cover memberships contiguously when point IDs index the input,
  reducing allocation in the simple and weighted graph nerves.
- Find pullback memberships by binary search in ordered interval covers.
  For near-regular floating-point intervals, verify estimated positions
  against the exact bounds.
  Construct two-dimensional covers from each point's matching axis intervals.
- Stream Euclidean DBSCAN neighborhood queries and collect each group's
  members once. Certify isolated cliques with a bounding box and a wider
  radius query. For one-dimensional inputs with minimum sizes of one,
  find exact components by sorting coordinates and checking consecutive gaps.
- Assemble integer-labeled refined cover groups in first-occurrence order.

- Add `ada_mapper` through a TDARipserer extension. Refine the lens cover using
  persistent H₁ loops and expose the critical intervals for inspection.

## v0.1.1 — 5 November 2026

- Allow up to five minutes for Aqua's isolated precompile process to finish on
  Julia 1.12 when optional neural dependencies are present; keep the persistent
  task check enabled.

- Add native MLP filter parameter trees and optional explicit Flux/Lux adapters.
- Generalize optimize_filter to parameter trees and an optional regularizer;
  preserve caller parameters through out-of-place optimization, reject nonfinite
  objectives and omit empty cover elements from the loss graph.

- Prepare the package for its first General registry release.
- Add complete dependency compatibility bounds, an MIT license, and Aqua
  quality checks.
- Remove redundant `Base.convert` methods on vector types that caused type
  piracy; Julia's standard array conversion already provides this behavior.
- Add classical Mapper, Ball Mapper, cover/refiner/nerve implementations,
  Tables integration, soft Mapper, and loop-aware extended persistence.
