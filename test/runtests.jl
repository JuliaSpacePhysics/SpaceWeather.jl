using SpaceWeather
using SpaceDataModel: localize
using SpaceWeather.GFZ: IndexFile, _stale_archive
using SpaceDataModel.Testing: test_dataset
using Test
using Aqua
using Dates

@testset "Aqua" begin
    Aqua.test_all(SpaceWeather)
end

@testset "GFZ indices" begin
    # May 2024 "Gannon" storm: Kp reached 9 on May 10–11
    k = Kp("2024-05-10", "2024-05-12")
    @test times(k) == DateTime(2024, 5, 10):Hour(3):DateTime(2024, 5, 11, 21) && maximum(k) == 9
    test_dataset(GFZ.KP, "Kp", DateTime(2024, 5, 10), DateTime(2024, 5, 12); empty = (DateTime(1900), DateTime(1901)))
    @test startswith(getmeta(GFZ.KP)["header"], "PURPOSE:")

    # The nowcast file continues the archive on its grid
    t = times(Kp(now(UTC) - Day(40), now(UTC)))
    @test all(==(Hour(3)), diff(t)) && t[end] > now(UTC) - Day(1)
    @test all(==(Minute(30)), diff(times(Hp30(now(UTC) - Day(2), now(UTC)))))
end

@testset "IndexFile splicing and refresh" begin
    mktempdir() do dir
        withenv("SPACE_DATA_DIR" => joinpath(dir, "cache")) do
            row(t, kp; d = 0) = "$(year(t)) $(month(t)) $(day(t)) $(hour(t)) 0 0 0 $kp $(kp == -1 ? -1 : 2) $d"
            archive, recent = joinpath(dir, "archive.txt"), joinpath(dir, "recent.txt")
            start = floor(now(UTC), Day) - Day(1)
            old = DateTime(2020)  # far outside the revision window
            write(recent, join([row(start, 2), row(start + Hour(3), -1)], "\n"))  # -1: unpublished padding
            ds = IndexFile("fixture", "file://$archive", GFZ.KP.parse; recent = "file://$recent", variables = GFZ.KP.variables,
                metadata = (; doi = "10.0/fixture", cadence = "PT3H"))
            kp(t0, t1; kw...) = parent(ds["Kp"](t0, t1; kw...))
            @test kp(start, start + Day(1)) == [2]  # archive never fetched
            meta = getmeta(ds["Kp"](start, start + Day(1)))
            @test meta["doi"] == "10.0/fixture" && !haskey(meta, "cadence")  # provenance only
            write(archive, join([row(old, 1), row(start - Hour(3), 1), row(start, 1)], "\n"))
            @test kp(start - Hour(3), start + Day(1)) == [1, 2]  # recent wins the overlap

            # Old rows refresh only while preliminary, and at most weekly
            stale(age) = _stale_archive(ds, localize(ds.url), old, old + Hour(3), now(UTC) - age)
            @test stale(Day(8)) && !stale(Day(1))
            write(archive, row(old, 5; d = 1))
            @test kp(old, old + Hour(3); update = true) == [5]
            @test !stale(Day(8))
        end
    end
end

# Exact values are of final data; provisional and real-time values are revised.
@testset "Kyoto indices" begin
    # March 1989 storm: minimum −589 nT over 01–02 UT on March 14 (hour 2 of the WDC table)
    t0, t1 = DateTime(1989, 3, 13), DateTime(1989, 3, 15)
    d = getdata(Kyoto.DST, t0, t1)
    x = d["Dst"]
    @test minimum(x) == -589 && times(x)[argmin(parent(x))] == DateTime(1989, 3, 14, 1)
    @test units(x) == "nT" && all(==(2), d["status"])
    test_dataset(Kyoto.DST, "Dst", t0, t1; empty = (DateTime(1900), DateTime(1901)))
    @test minimum(SYMH(t0, t1)) < -500

    # Monthly files join across a month boundary
    ae = getdata(Kyoto.AE_INDICES, "1981-01-31T22:00", "1981-02-01T02:00")
    @test times(ae["AE"]) == DateTime(1981, 1, 31, 22):Minute(1):DateTime(1981, 2, 1, 1, 59)
    @test maximum(abs, ae["AE"] - (ae["AU"] - ae["AL"])) <= 1  # each rounded to 1 nT

    # One hourly series through provisional values up to the latest, real-time hour
    r = getdata(Kyoto.DST, now(UTC) - Day(40), now(UTC))
    t = times(r["Dst"])
    @test all(==(Hour(1)), diff(t)) && t[end] > now(UTC) - Day(1)
    @test last(r["status"]) == 0
end

@testset "Kyoto refresh policy" begin
    mktempdir() do dir
        y = DateTime(2020)
        function stale(rows, age; t1 = y + Day(1))
            path = joinpath(dir, "$(hash(rows)).csv")
            write(path, join(rows, "\n"))
            return Kyoto._stale(Kyoto.DST, path, y, y, t1, now(UTC) - age)
        end
        year(code) = ["2020-01-01T00:29:30Z,-5,$code", "2020-12-31T23:29:30Z,-3,$code"]
        @test !stale(year(20), Day(365))                          # final: never
        @test stale(year(11), Day(8)) && !stale(year(11), Day(1))  # provisional: weekly
        @test stale(year(0), Hour(2)) && !stale(year(0), Minute(30))  # real-time: hourly
        @test stale(year(20)[1:1], Hour(2); t1 = y + Day(2))      # hours not yet in the file: hourly
    end
end

@testset "DONKI" begin
    using SpaceWeather.DONKI
    # The May 2024 G5 storm, traced to its CMEs and their flares
    g = only(GST("2024-05-10", "2024-05-11"))
    @test maximum(g.kp) == 9 && g.kp_time[1] == g.start + Hour(3)
    linked(r, type) = [DONKI.event(id) for id in r.linked if contains(id, "-$type-")]
    cmes = linked(g, "CME")
    @test !isempty(cmes) && all(c -> g.id in c.linked && c.speed > 500, cmes)
    flares = reduce(vcat, linked.(cmes, "FLR"))
    @test any(f -> startswith(f.class, "X") && f.start < f.peak < f.stop && f.active_region == 13664, flares)
    @test_throws ArgumentError DONKI.event("2024-05-11T01:37:00-CME-001")

    # Every catalog, across a month boundary
    for c in values(DONKI.CATALOGS)
        t = [r.start for r in getdata(c, "2024-04-15", "2024-05-16")]
        @test !isempty(t) && issorted(t) && DateTime(2024, 4, 15) <= t[1] && t[end] < DateTime(2024, 5, 16)
    end
    # Older analyses spell absent fields "null"
    @test !any(r -> isequal(r.technique, "null"), CME("2014-03-01", "2014-03-08"))
end
