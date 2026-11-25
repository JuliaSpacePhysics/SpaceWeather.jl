module Kyoto
using Dates
using Downloads: Downloads
import HAPIClient
import JSON
using SpaceDataModel: SpaceDataModel, AbstractDataset, DataVariable, localize, times
using ..SpaceWeather: _attrs, _parsed, _provenance, _searchrange, _slice

export DST, ASY_SYM, AE_INDICES

# Each dataset serves an interval's highest processing level: final, else provisional, else real-time.
const HAPI = "https://wdc.kugi.kyoto-u.ac.jp/hapi"

# The HAPI dataset `id`, cached in files spanning `chunk` (a year of hourly values is ~250 kB, a month of 1-minute
# values ~2 MB). `variables` maps HAPI parameters to variable names.
struct Index <: AbstractDataset
    name::String
    id::String
    cadence::Period
    chunk::DatePeriod
    variables::Vector{Pair{String, String}}
    metadata::Dict{String, Any}
end

const _METADATA = (;
    license = "Free for scientific use; no commercial use. Contact wdc-service@kugi.kyoto-u.ac.jp before using real-time (status 0) values in publications. https://wdc.kugi.kyoto-u.ac.jp/wdc/Sec3.html",
    acknowledgment = "Acknowledge the WDC for Geomagnetism, Kyoto and the observatories supplying the data, and cite the dataset DOI.",
)

Index(name, id, cadence, chunk, variables; metadata = (;)) =
    Index(name, id, cadence, chunk, variables, _attrs(merge(_METADATA, metadata)))

const DST = Index("Kyoto Dst", "hour_dst", Hour(1), Year(1), ["dstValue" => "Dst"]; metadata = (; source = "https://wdc.kugi.kyoto-u.ac.jp/dstdir/"))
const ASY_SYM = Index(
    "Kyoto ASY/SYM", "min_asysym", Minute(1), Month(1),
    ["asyDValue" => "ASY-D", "asyHValue" => "ASY-H", "symDValue" => "SYM-D", "symHValue" => "SYM-H"];
    metadata = (; source = "https://wdc.kugi.kyoto-u.ac.jp/aeasy/"),
)
const AE_INDICES = Index(
    "Kyoto AE", "min_ae", Minute(1), Month(1),
    ["aeValue" => "AE", "alValue" => "AL", "auValue" => "AU", "aoValue" => "AO"];
    metadata = (; source = "https://wdc.kugi.kyoto-u.ac.jp/aedir/"),
)

const _STATUS = _attrs((; units = "1", long_name = "Processing status", comment = "0: real-time (quicklook, unverified), 1: provisional, 2: final"))

Base.keys(d::Index) = sort!([last.(d.variables); "status"])
SpaceDataModel.name(d::Index) = d.name
Base.show(io::IO, d::Index) = print(io, d.name, " ", keys(d))

_dir(d) = joinpath("wdc.kugi.kyoto-u.ac.jp", "hapi", d.id)

# Cached indefinitely: only `stopDate` advances, and `_fetch` refreshes it when needed.
# HAPI times parse to `Timestamp{Nanosecond}`, which cannot bound a `DateTime` range, hence the conversion.
function _info(d; update = false)
    path = localize(tmp -> Downloads.download("$HAPI/info?id=$(d.id)", tmp), joinpath(_dir(d), "info.json"); update)
    return _parsed(path) do p
        info = JSON.parsefile(p)
        for k in ("startDate", "stopDate")
            info[k] = DateTime(HAPIClient.parse_hapi_time(info[k]))
        end
        info
    end
end

function SpaceDataModel.getmeta(d::Index)
    info = _info(d)
    meta = copy(d.metadata)
    meta["title"] = info["title"]
    meta["description"] = info["description"]
    meta["references"] = info["datasetCitation"]
    meta["doi"] = chopprefix(info["resourceID"], "doi:")
    meta["cadence"] = info["cadence"]
    return meta
end

_varattrs(param) = _attrs((; units = param["units"], long_name = param["label"]))

# The server rejects a range outside `[startDate, stopDate]`.
function _fetch(d, chunk, tmp)
    info = _info(d)
    stop = chunk + d.chunk
    stop > info["stopDate"] && (info = _info(d; update = true))
    start = max(chunk, info["startDate"])
    stop = min(stop, info["stopDate"])
    stop > start || return touch(tmp)  # nothing published yet
    return Downloads.download(string(HAPIClient.data_url(HAPI, d.id, "", start, stop; format = "csv")), tmp)
end

# Hourly means are stamped at their centers, HH:29:30; flooring gives the hour start.
# `versionCode` is `Mm`: processing level M, recalculation generation m.
function _parse(d, path)
    v = HAPIClient.read_data(path, _info(d))
    t = DateTime[floor(x, d.cadence) for x in times(v)]
    cols = Dict{String, Vector}(name => convert(Vector{Float64}, parent(v[p])) for (p, name) in d.variables)
    cols["status"] = Int8[c ÷ 10 for c in parent(v["versionCode"])]
    return t, cols
end

# Whether the file cached at `path` is due a refresh for `[t0, t1)`, by the README's schedule: Kyoto updates real-time
# values hourly, and replaces provisional ones only after months to years.
function _stale(d, path, chunk, t0, t1, fetched)
    t, cols = _parsed(p -> _parse(d, p), path)
    s = view(cols["status"], _searchrange(t, t0, t1))
    covered = isempty(t) ? chunk : last(t) + d.cadence
    min_age = t1 > covered && covered < chunk + d.chunk || any(==(0), s) ? Hour(1) :
        any(==(1), s) ? Day(7) : return false
    return now(UTC) - fetched > min_age
end

function _chunk(d, chunk, t0, t1; update)
    path = joinpath(_dir(d), Dates.format(chunk, d.chunk isa Year ? "yyyy" : "yyyy-mm") * ".csv")
    policy = update === false ? (p, fetched) -> _stale(d, p, chunk, t0, t1, fetched) : update
    file = localize(tmp -> _fetch(d, chunk, tmp), path; update = policy)
    t, cols = _parsed(p -> _parse(d, p), file)
    return _slice(t, cols, _searchrange(t, t0, t1))
end

function SpaceDataModel.getdata(d::Index, t0::DateTime, t1::DateTime; update = false)
    first_chunk = floor(max(t0, _info(d)["startDate"]), d.chunk)
    chunks = first_chunk:d.chunk:min(t1 - Millisecond(1), now(UTC))
    parts = asyncmap(c -> _chunk(d, c, t0, t1; update), chunks; ntasks = 4)
    t = reduce(vcat, (p[1] for p in parts); init = DateTime[])
    col(k) = reduce(vcat, (p[2][k] for p in parts); init = k == "status" ? Int8[] : Float64[])
    params = Dict(p["name"] => p for p in _info(d)["parameters"])
    provenance = _provenance(SpaceDataModel.getmeta(d))
    vars = Dict{String, DataVariable}(
        name => DataVariable(col(name); time = t, name, metadata = merge(provenance, _varattrs(params[p])))
            for (p, name) in d.variables
    )
    vars["status"] = DataVariable(col("status"); time = t, name = "status", metadata = merge(provenance, _STATUS))
    return vars
end

end
