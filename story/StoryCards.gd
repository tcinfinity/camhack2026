class_name StoryCards
extends RefCounted
## Reads story/cards.json once:
## {card_id: {"lines": [String], "spoken": String, "image": String}}.
## Owner: A.

const PATH := "res://story/cards.json"
static var _cards := {}
static var _loaded := false


static func lines(card_id: String) -> Array[String]:
	var out: Array[String] = []
	for l: Variant in _entry(card_id).get("lines", []):
		out.append(str(l))
	return out


## What the narrator says over the card: its own short line, so the page is not
## read back word for word. A card without one has its lines read.
static func spoken(card_id: String) -> Array[String]:
	var line := str(_entry(card_id).get("spoken", ""))
	if line == "":
		return lines(card_id)
	return [line]


## The voice-over ids of spoken(card_id), in the same order.
static func spoken_ids(card_id: String) -> Array[String]:
	if str(_entry(card_id).get("spoken", "")) != "":
		return ["card:%s:spoken" % card_id]
	var out: Array[String] = []
	for i in lines(card_id).size():
		out.append("card:%s:%d" % [card_id, i])
	return out


## res:// path of the card's image, or "" when there is none.
static func image(card_id: String) -> String:
	return str(_entry(card_id).get("image", ""))


static func has(card_id: String) -> bool:
	return not _entry(card_id).is_empty()


static func _entry(card_id: String) -> Dictionary:
	if not _loaded:
		_loaded = true
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_cards = parsed
		else:
			push_error("StoryCards: %s is not a JSON object" % PATH)
	var e: Variant = _cards.get(card_id, {})
	return e if e is Dictionary else {}
