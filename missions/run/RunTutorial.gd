class_name RunTutorial
extends RefCounted
## CB-005 §2: the first surface run is an authored tutorial.


## True for a game that has not driven a surface run yet. Saves from before
## surface_runs was counted have a deposit under the site they drove.
static func wanted(story: Dictionary) -> bool:
	return int(story.get("surface_runs", 0)) == 0 \
		and (story.get("deposits", []) as Array).is_empty()
