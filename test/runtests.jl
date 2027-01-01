using SpaceWeather, Aqua, Test

# One outer set, so an unreachable provider does not stop the others' tests.
@testset "SpaceWeather" begin
    @testset "Aqua" begin
        Aqua.test_all(SpaceWeather)
    end
    include("gfz.jl")
    include("kyoto.jl")
    include("donki.jl")
end
