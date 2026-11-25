module DONKI
using Dates
using JSON: JSON
using SpaceDataModel: SpaceDataModel, DataSource, getdata, localize
using ..SpaceWeather: _attrs, _parsed

export CME, FLR, SEP, GST, IPS, HSS, MPC, RBE

const BASE_URL = "https://ccmc.gsfc.nasa.gov/DONKI-API/get"
const METADATA = (;
    source = "https://ccmc.gsfc.nasa.gov/tools/DONKI/",
    license = "DONKI Rules of the Road: https://ccmc.gsfc.nasa.gov/tools/DONKI/#donki-rules-of-the-road",
)
# Most entries get their last edit within weeks of the event; some CMEs are re-reviewed a year later.
const REVISION = Day(60)

# `fields` maps each row field to `source => type`, where `source` is a key of the DONKI record or a function of it.
struct Catalog{F <: NamedTuple} <: DataSource
    type::String
    long_name::String
    fields::F
end

SpaceDataModel.getmeta(c::Catalog) = _attrs((; METADATA..., c.long_name))
SpaceDataModel.name(c::Catalog) = "DONKI $(c.type)"
Base.show(io::IO, c::Catalog) = print(io, "DONKI ", c.type)

_value(T, x) = convert(T, x)
_value(T, ::Nothing) = missing
# Older CME analyses spell absent fields as the string "null".
_value(T, x::AbstractString) = x in ("", "null") ? missing : DateTime <: T ? DateTime(x, dateformat"yyyy-mm-ddTHH:MMZ") : String(x)
_value(::Type{Vector{T}}, xs::AbstractVector) where {T} = T[_value(T, x) for x in xs]

_rowtype(c) = NamedTuple{keys(c.fields), Tuple{last.(values(c.fields))...}}
_row(c, r) = map(((source, T),) -> _value(T, source isa String ? r[source] : source(r)), values(c.fields))

function _rows(c, path)
    R = _rowtype(c)
    return R[R(_row(c, r)) for r in JSON.parse(read(path, String))]
end

# By calendar month, as the API caps a request at 60 days. The server selects by start time.
function _chunk(c, m::Date; update)
    e = lastdayofmonth(m)
    policy = update === false ? (_, fetched) -> e + Day(1) > fetched - REVISION && now(UTC) - fetched > Hour(1) : update
    path = localize("$BASE_URL/$(c.type)?startDate=$m&endDate=$e"; update = policy)
    return _parsed(p -> _rows(c, p), path)
end

function SpaceDataModel.getdata(c::Catalog, t0::DateTime, t1::DateTime; update = false)
    months = firstdayofmonth(Date(t0)):Month(1):Date(min(t1 - Millisecond(1), now(UTC)))
    chunks = asyncmap(m -> _chunk(c, m; update), months; ntasks = 4)
    rows = _rowtype(c)[r for chunk in chunks for r in chunk if t0 <= r.start < t1]
    return sort!(rows; by = r -> r.start)
end

const Maybe{T} = Union{Missing, T}

_each(list, key) = r -> [x[key] for x in something(r[list], ())]

# DONKI marks one analysis most accurate per measured feature; the leading edge is preferred.
_analysis(key) = function (r)
    best = filter(a -> a["isMostAccurate"] === true, something(r["cmeAnalyses"], []))
    isempty(best) && return nothing
    return best[something(findfirst(a -> a["featureCode"] == "LE", best), 1)][key]
end

const REGION = (; source_location = "sourceLocation" => Maybe{String}, active_region = "activeRegionNum" => Maybe{Int})
const INSTRUMENTS = (; instruments = _each("instruments", "displayName") => Vector{String})
const LINKS = (; linked = _each("linkedEvents", "activityID") => Vector{String}, url = "link" => String)

const FLR = Catalog("FLR", "Solar flares", (;
    id = "flrID" => String,
    start = "beginTime" => DateTime,
    peak = "peakTime" => Maybe{DateTime},
    stop = "endTime" => Maybe{DateTime},
    class = "classType" => Maybe{String},
    REGION..., INSTRUMENTS..., LINKS...,
))

const CME = Catalog("CME", "Coronal mass ejections", (;
    id = "activityID" => String,
    start = "startTime" => DateTime,
    speed = _analysis("speed") => Maybe{Float64},
    latitude = _analysis("latitude") => Maybe{Float64},
    longitude = _analysis("longitude") => Maybe{Float64},
    half_angle = _analysis("halfAngle") => Maybe{Float64},
    time21_5 = _analysis("time21_5") => Maybe{DateTime},
    technique = _analysis("measurementTechnique") => Maybe{String},
    REGION..., INSTRUMENTS..., LINKS...,
))

const GST = Catalog("GST", "Geomagnetic storms", (;
    id = "gstID" => String,
    start = "startTime" => DateTime,
    kp = _each("allKpIndex", "kpIndex") => Vector{Float64},
    kp_time = _each("allKpIndex", "observedTime") => Vector{DateTime},
    LINKS...,
))

const IPS = Catalog("IPS", "Interplanetary shocks", (;
    id = "activityID" => String,
    start = "eventTime" => DateTime,
    location = "location" => Maybe{String},
    INSTRUMENTS..., LINKS...,
))

_point(type, long_name) = Catalog(type, long_name, (;
    id = "$(lowercase(type))ID" => String,
    start = "eventTime" => DateTime,
    INSTRUMENTS..., LINKS...,
))

const SEP = _point("SEP", "Solar energetic particle events")
const HSS = _point("HSS", "High speed streams")
const MPC = _point("MPC", "Magnetopause crossings")
const RBE = _point("RBE", "Radiation belt enhancements")

const CATALOGS = Dict(c.type => c for c in (FLR, CME, GST, IPS, SEP, HSS, MPC, RBE))

function event(id::AbstractString; update = false)
    m = match(r"^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)-([A-Z]+)-\d+$", id)
    c = isnothing(m) ? nothing : get(CATALOGS, m[2], nothing)
    isnothing(c) && throw(ArgumentError("$(repr(id)) is not an event id of $(join(sort!(collect(keys(CATALOGS))), ", "))"))
    # An id keeps the time first entered; revisions move the start (2023-12-31T21:40:00-FLR-001 starts 21:37).
    t = DateTime(m[1])
    rows = getdata(c, t - Day(1), t + Day(1); update)
    i = findfirst(r -> r.id == id, rows)
    isnothing(i) && throw(ArgumentError("no DONKI event $(repr(id))"))
    return rows[i]
end

end
