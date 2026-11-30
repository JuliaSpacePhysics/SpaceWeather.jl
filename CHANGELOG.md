# Changelog

## Unreleased

### Changed

- **Breaking**: GFZ replaces Celestrak. Use `ap` for the former three-hourly `Ap`. Uppercase `Ap` now gives daily means. Index times mark interval starts and the end date is exclusive.
- **Breaking**: GOES data (`GOES`, `xrsa`, `xrsb`) and the `nomissing` re-export are removed; use [GOESData.jl](https://github.com/JuliaSpacePhysics/GOESData.jl), e.g. `getdata(XRS[satellite = 16]["xrsb_flux"], t0, t1)`.

## [0.2.1]

### Changed

- GOES instruments are `SpaceDataModel.Registry` objects. Select datasets with `XRS[id = 16]`
  and materialize them with `getdata(dataset, t0, t1)`.
- GOES archive versions are resolved from remote listings instead of being hard-coded.

## [0.2.0] - 2026-01-11

### Changed

- **Breaking**: Replace `goesr_xrs` with `GOES.XRS`
