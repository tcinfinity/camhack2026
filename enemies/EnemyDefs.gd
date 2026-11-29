class_name EnemyDefs
extends RefCounted
## Echo minibosses (CB-003 §5): the Hurler's attacks as HazardDirector hazard
## defs. "lead" is the wanted warning; the director raises it to the fair
## minimum for the delay at the time. Owner: WS-5.


static func hazard_defs() -> Array[Dictionary]:
	return [
		{"type": "boulder", "lead": Tuning.ECHO_BOULDER_LEAD_S},
		{"type": "thrown_rock", "lead": Tuning.ECHO_ROCK_LEAD_S},
	]
