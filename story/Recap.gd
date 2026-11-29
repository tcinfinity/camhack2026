extends RefCounted
## The "previously" card over a continued game (story/cutscenes/recap.json):
## where the story had got to, from story/chapters.json, and the next goal.


## Puts this save's words on the card and has Houston say them.
static func fill(data: Dictionary) -> void:
	var line := StoryDirector.recap_line()
	var card: Dictionary = data.get("card", {})
	var goal := StoryDirector.next_goal()
	card["lines"] = [RadioLines.text(line)] + ([] if goal == "" else [goal])
	data["card"] = card
	data["radio"] = [{"t": 0.8, "line": line}]
