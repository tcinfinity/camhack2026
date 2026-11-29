class_name ChaseShake
extends RefCounted
## Camera shake through h_offset / v_offset, so it never fights the code that
## places the camera. `blast.shake.connect(shaker.add)`, then every frame
## `shaker.apply(feed.camera(), delta, feed.glitch.can_glitch())`: false stops
## the shake at once (GlitchFX's fairness guards).

const MAX_OFFSET := 0.35        # metres at full strength
const DECAY := 1.6              # strength lost per second

var strength := 0.0
var _time := 0.0


func add(amount: float) -> void:
	strength = clampf(strength + amount, 0.0, 1.0)


func apply(camera: Camera3D, delta: float, fair := true) -> void:
	_time += delta
	strength = maxf(strength - DECAY * delta, 0.0) if fair else 0.0
	var amp := MAX_OFFSET * strength * strength
	camera.h_offset = amp * sin(_time * 71.0)
	camera.v_offset = amp * sin(_time * 53.0 + 1.3)
