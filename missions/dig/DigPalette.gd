extends RefCounted
## Every colour of the top-down dig map (CB-005 §7, docs/design/13). Owner: C.

const BACKGROUND := Color("0c0709")
const BACKGROUND_CENTRE := Color("1e1214")
## Soft rock: picked per tile.
const ROCK: Array[Color] = [Color("3a1d15"), Color("43231a"), Color("331912"), Color("4b2a1d"), Color("3e2018")]
## Tints over the rock shades for the layers that are not soft rock.
const ROCK_TINT := {"regolith": Color.WHITE, "sandstone": Color(1.08, 1.04, 0.98),
	"crust": Color(0.72, 0.7, 0.82), "magma_margin": Color(1.35, 0.75, 0.6), "gas": Color.WHITE,
	"unstable": Color.WHITE}
const ROCK_HIGHLIGHT := Color(1.0, 0.72, 0.5, 0.1)
const LIT_EDGE := Color(1.0, 0.78, 0.6, 0.1)
const DARK_EDGE := Color(0, 0, 0, 0.35)
const TUNNEL := Color("160e0d")
const CAVE: Array[Color] = [Color("1a1013"), Color("241519")]
const INNER_SHADOW := Color(0, 0, 0, 0.45)
const BASALT := Color("201c24")
const BASALT_HATCH := Color("2b2631")
const BEDROCK := Color("0a0708")
const SHAFT := Color("6fe3e8")
const SHAFT_TILE := Color("12282c")
const ORE := {"lumenite": Color("66e0eb"), "iron": Color("e0a955"), "ice": Color("bfdcea"),
	"vantrium": Color("c9b6ff"), "areite": Color("ff7ad9"), "solite": Color("ffc46b"),
	"echo_shards": Color("8cf5b5")}
const GAS := Color("ff6a5c")
const UNSTABLE := Color("e8843f")
const HAZE := Color("24130f")
const ROVER := Color("d6dbe6")
const ROVER_MARK := Color("14100f")
