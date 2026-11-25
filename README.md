# SpaceWeather

Geomagnetic and solar indices from GFZ and Kyoto. For GOES data, see [GOESData.jl](https://github.com/JuliaSpacePhysics/GOESData.jl).

```julia
using SpaceWeather, Dates

k = Kp("2024-05-10", "2024-05-13")
times(k), parent(k)
```

Index timestamps are UTC interval starts. The end date is exclusive.
Variables carry the dataset's provenance (`source`, `doi`, `license`, …); `getmeta(dataset)` has the rest, e.g. cadence.

| Cadence | GFZ indices |
|---|---|
| 3 hours | `Kp`, `ap` (equivalent planetary amplitude) |
| Daily | `Ap` (mean of the eight `ap` values), `SN` (sunspot number), `F107` and `F107adj` (observed and adjusted solar radio flux) |
| 30 or 60 minutes | `Hp30`, `ap30` and `Hp60`, `ap60` |

[GFZ index files and format examples](https://www-app3.gfz-potsdam.de/data.php) ⋅ [GFZ Kp index](https://kp.gfz.de) ⋅ [Hpo index](https://kp.gfz.de/en/hp30-hp60)

- `print(getmeta(GFZ.KP)["header"])` shows GFZ's file description and citations; likewise for `GFZ.DAILY`, `GFZ.HP30` and `GFZ.HP60`.
- In `GFZ.KP` and `GFZ.DAILY`, `definitive` applies to the geomagnetic indices; sunspot number has its own `SN_definitive`. Definitive daily sunspot observations:

```julia
d = getdata(GFZ.DAILY, "2024-01-01", "2025-01-01")
sn = d["SN"]
keep = d["SN_definitive"] .& isfinite.(sn)
times(sn)[keep], parent(sn)[keep]
```

- GFZ revises preliminary values in place. Save the input file or the extracted series with the retrieval date for reproduction. `update = true` forces a fresh copy.

### Kyoto indices: Dst, ASY/SYM, AE

From the [WDC for Geomagnetism, Kyoto](https://wdc.kugi.kyoto-u.ac.jp/), via its HAPI server:

| Source | Variables (nT) | Cadence | Since |
|---|---|---|---|
| `Kyoto.DST` | `Dst` | 1 h | 1957 |
| `Kyoto.ASY_SYM` | `SYM-H`, `ASY-H`, `SYM-D`, `ASY-D` | 1 min | 1981 |
| `Kyoto.AE_INDICES` | `AE`, `AL`, `AU`, `AO` | 1 min | 1975 |

Each also has `status`. Exported shorthands: `Dst`, `SYMH`, `ASYH`, `AE`, `AL`, `AU` (e.g. `SYMH == Kyoto.ASY_SYM["SYM-H"]`).
1-minute values are centered on their timestamp, unlike the interval starts of the other indices.

```julia
d = getdata(Kyoto.DST, "2024-05-10", "2024-05-13")
d["Dst"][parent(d["status"]) .>= 1]   # drop real-time values
```

- One continuous series holding each interval's best version; `status` (`Int8`) is 2 final, 1 provisional, 0 real-time (quicklook). Real-time values are unverified.
- Real-time Dst reaches the last hour; AE and ASY/SYM lag by weeks (Kyoto's real-time SYM-H plots are not served as data). ASY/SYM is provisional throughout.
- AE is real-time from 2021 on, so the filter above drops those years.
- Cached per year (Dst) or month (1-minute indices). A file is re-downloaded when a request reaches its real-time values or intervals not yet published (at most hourly, Kyoto's update rate), or its provisional values (at most weekly); final values are kept, so a recalculation is read only with `getdata(...; update = true)`, which forces a download.

## References

- [NOAA / NWS Space Weather Prediction Center](https://www.swpc.noaa.gov/)
- [SWx TREC Space Weather Data Portal](https://lasp.colorado.edu/space-weather-portal/) for viewing observations from the Sun to Earth
- [pyspaceweather](https://github.com/st-bender/pyspaceweather) and [pysatSpaceWeather](https://github.com/pysat/pysatSpaceWeather) for space weather indices in Python
- [SpaceIndices.jl](https://github.com/JuliaSpace/SpaceIndices.jl) for Celestrak, JB2008 and Hpo indices
