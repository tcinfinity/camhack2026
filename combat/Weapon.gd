class_name Weapon
extends Resource
## One weapon (CB-003 §4.2), filled from data/weapons.json. Owner: WS-2.

@export var id := ""
@export var source := ""            # rover | orbit | earth
@export_enum("link", "relay", "earth", "tachyon", "none") var delay_mode := "link"
@export var flight_time := 0.0
@export var damage := 0.0
@export var aoe := 0.0              # blast radius, m; half width for a beam
@export var reload := 0.0
@export var heat := 0.0             # added per shot, 1.0 = too hot
@export var ammo := -1              # -1 = unlimited
@export var charges := 0            # 0 = does not use charges
var name := ""
var label := ""             # uplink chip text
var beam := false           # hits the whole lane
var cool := 0.0             # heat lost per second
var recharge_s := 0.0       # per charge
var coolant := 0            # units used per shot
var auto_range := INF       # m, auto fire only
var lasts_s := 0.0          # trench shovel
var requires := {}          # building id -> tier


static func from_dict(weapon_id: String, data: Dictionary) -> Weapon:
	var w := Weapon.new()
	w.id = weapon_id
	for key: String in data:
		if key not in w:
			push_warning("weapons.json: unknown key '%s' on %s" % [key, weapon_id])
			continue
		w.set(key, data[key])
	return w
