class_name SolidBar
extends RefCounted
## The vertical solid thruster bar: filled from the bottom, with an optional
## green zone. Used by the trans-Mars injection burn and the landing throttle.
## Owner: E.


## level and zone are shares of the bar's height (0..1); zone (0, 0) = none.
static func draw(ci: CanvasItem, bar: Rect2, level: float, fill: Color, zone := Vector2.ZERO,
		alpha := 1.0) -> void:
	ci.draw_rect(bar, Color(HudStyle.PANEL_BG, HudStyle.PANEL_BG.a * alpha))
	var top := func(v: float) -> float: return bar.end.y - clampf(v, 0.0, 1.0) * bar.size.y
	if zone.y > zone.x:
		var z0: float = top.call(zone.y)
		var z1: float = top.call(zone.x)
		ci.draw_rect(Rect2(bar.position.x, z0, bar.size.x, z1 - z0), Color(HudStyle.GREEN, 0.3 * alpha))
	var at: float = top.call(level)
	ci.draw_rect(Rect2(bar.position.x + 5.0, at, bar.size.x - 10.0, bar.end.y - at), Color(fill, alpha))
	if zone.y > zone.x:
		for v: float in [zone.x, zone.y]:
			var y: float = top.call(v)
			ci.draw_line(Vector2(bar.position.x - 6.0, y), Vector2(bar.end.x + 6.0, y),
				Color(HudStyle.GREEN, alpha), 1.0)
	ci.draw_rect(bar, Color(HudStyle.BORDER, HudStyle.BORDER.a * alpha), false, 1.0)
