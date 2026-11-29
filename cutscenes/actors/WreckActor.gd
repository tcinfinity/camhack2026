class_name WreckActor
extends Node3D
## The pursuer after the last missile (CB-004 §3): its model thrown on its side,
## in a scorch of broken rock, embers and smoke. Seeded, so it always lies the
## same way.

const SCORCH := Color("1b1210")
const EMBER := Color("ff7a33")
const SMOKE := Color(0.09, 0.07, 0.07, 0.17)
const PUFFS := 22
const PURSUER_M := 2.4         # CB-004: the boss model's height
const RISE_S := 5.0

var _puffs: Array[Node3D] = []
var _age := 0.0


func _init(model := "", height := EchoActor.HEIGHT, turn := 0.0) -> void:
	var body := MartianModel.make(model, height, turn)
	body.rotation = Vector3(0.12, 0.5, PI * 0.47)  # on its side
	body.position = Vector3(1.4, 0.55, 0.0)
	if body is EchoActor:
		body.scale = Vector3.ONE * 1.25  # bulked up to read as the pursuer
		body.set_gesture(0.7)
	else:
		body.scale = Vector3.ONE * (PURSUER_M / EchoActor.HEIGHT)
	add_child(body)
	add_child(ArtKit.part(ArtKit.cylinder(2.6, 0.04, 24), ArtKit.material(SCORCH, 1.0), Vector3(0, 0.03, 0)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var rock := ArtKit.material(SCORCH.lightened(0.12), 1.0)
	var hot := ArtKit.material(EMBER, 0.6, 0.0, 3.0)
	for i in 26:
		var box := BoxMesh.new()
		box.size = Vector3(rng.randf_range(0.1, 0.5), rng.randf_range(0.06, 0.3), rng.randf_range(0.1, 0.5))
		if i % 4 == 0:
			box.size *= 0.35
		var at := Vector3(rng.randf_range(-2.8, 2.8), box.size.y * 0.5, rng.randf_range(-2.4, 2.4))
		var piece := ArtKit.part(LowPoly.flat(box), hot if i % 4 == 0 else rock, at)
		piece.rotation = Vector3(rng.randf(), rng.randf() * TAU, rng.randf())
		add_child(piece)
	var glow := OmniLight3D.new()
	glow.light_color = EMBER
	glow.light_energy = 2.0
	glow.omni_range = 5.0
	glow.position = Vector3(0.3, 0.8, 0.4)
	add_child(glow)
	var smoke := ArtKit.material(SMOKE, 1.0)
	smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in PUFFS:
		var puff := ArtKit.part(ArtKit.sphere(0.45, 0.75, 12), smoke)
		add_child(puff)
		_puffs.append(puff)
	_drift()


func _process(delta: float) -> void:
	_age += delta
	_drift()


func _drift() -> void:
	for i in _puffs.size():
		var k := fposmod(_age / RISE_S + float(i) / _puffs.size(), 1.0)
		_puffs[i].position = Vector3(0.3 + k * 1.4 + sin(i * 2.4) * 0.45, 0.6 + k * 5.0, cos(i * 1.7) * 0.5)
		_puffs[i].scale = Vector3.ONE * (0.25 + k)
