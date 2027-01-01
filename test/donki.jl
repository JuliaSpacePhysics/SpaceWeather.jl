using SpaceWeather, Dates, Test
using SpaceWeather.DONKI

@testset "DONKI" begin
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
