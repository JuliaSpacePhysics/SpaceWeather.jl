# Changelog

## [0.3.0] - 2027-01-01

### Added

- Kyoto indices: `Dst`, `SYMH`, `ASYH`, `AE`, `AL`, `AU`; all variables in `Kyoto.DST`, `Kyoto.ASY_SYM`, `Kyoto.AE_INDICES`.
- GFZ indices: `SN`, `F107`, `F107adj`, `Hp30`, `ap30`, `Hp60`, `ap60`.
- `DONKI`: NASA CCMC event catalogs (flares, CMEs, geomagnetic storms, interplanetary shocks, …), linked cause to effect.

### Changed

- **Breaking**: `Kp` and `Ap` come from GFZ; `celestrak` is removed. The three-hourly `Ap` is now `ap`; `Ap` is the daily mean. Times are interval starts, and the end date is exclusive.

### Removed

- **Breaking**: GOES data (`GOES`, `xrsa`, `xrsb`) moved to [GOESData.jl](https://github.com/JuliaSpacePhysics/GOESData.jl), e.g. `getdata(XRS[satellite = 16]["xrsb_flux"], t0, t1)`. The `nomissing` re-export is gone.

## [0.2.1]

### Changed

- GOES instruments are `SpaceDataModel.Registry` objects. Select datasets with `XRS[id = 16]`
  and materialize them with `getdata(dataset, t0, t1)`.
- GOES archive versions are resolved from remote listings instead of being hard-coded.

## [0.2.0] - 2026-01-11

### Changed

- **Breaking**: Replace `goesr_xrs` with `GOES.XRS`
