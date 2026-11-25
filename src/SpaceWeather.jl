module SpaceWeather

using Dates
using SpaceDataModel: getdata, getmeta, times, coords, units

include("utils.jl")
include("gfz.jl"); using .GFZ: GFZ
include("kyoto.jl"); using .Kyoto: Kyoto
include("donki.jl"); using .DONKI: DONKI

export getdata, getmeta, times, coords, units
export GFZ, Kyoto, DONKI
export Kp, ap, Ap, SN, F107, F107adj, Hp30, ap30, Hp60, ap60
export Dst, SYMH, ASYH, AE, AL, AU

const Kp = GFZ.KP["Kp"]
const ap = GFZ.KP["ap"]
const Ap = GFZ.DAILY["Ap"]
const SN = GFZ.DAILY["SN"]
const F107 = GFZ.DAILY["F10.7obs"]
const F107adj = GFZ.DAILY["F10.7adj"]
const Hp30 = GFZ.HP30["Hp30"]
const ap30 = GFZ.HP30["ap30"]
const Hp60 = GFZ.HP60["Hp60"]
const ap60 = GFZ.HP60["ap60"]
const Dst = Kyoto.DST["Dst"]
const SYMH = Kyoto.ASY_SYM["SYM-H"]
const ASYH = Kyoto.ASY_SYM["ASY-H"]
const AE = Kyoto.AE_INDICES["AE"]
const AL = Kyoto.AE_INDICES["AL"]
const AU = Kyoto.AE_INDICES["AU"]

end
