using SpaceWeather, Dates, Test
using SpaceDataModel.Testing: test_dataset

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
