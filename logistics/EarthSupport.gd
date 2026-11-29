class_name EarthSupport
## The loadout screen's list of what Earth has delivered (CB-005 step 8):
## missiles in stock and the platforms in orbit. Nothing to pick or pay for;
## they are always on call. Owner: WS-6.


## The block to put on the screen, or null with nothing delivered.
static func block(width: float) -> Control:
	var rows: Array[PackedStringArray] = []
	if Shipments.missiles() > 0:
		rows.append(PackedStringArray([Shipments.data()["recipes"][Shipments.MISSILES]["name"],
				"%d in stock" % Shipments.missiles()]))
	for id in EarthArsenal.IDS:
		if EarthArsenal.owned(id) > 0:
			var d := EarthArsenal.data(id)
			rows.append(PackedStringArray([d["name"],
					"In orbit · %d strikes" % int(d["charges"]) if d.has("charges") else "In orbit"]))
	if rows.is_empty():
		return null
	var column := VBoxContainer.new()
	column.name = "EarthSupport"
	column.custom_minimum_size.x = width
	column.add_theme_constant_override("separation", 6)
	column.add_child(HudStyle.text("From Earth · on call", 13, HudStyle.CYAN, "caps_bold"))
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", LoadoutCard.style())
	column.add_child(panel)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	panel.add_child(list)
	for row in rows:
		var line := HBoxContainer.new()
		list.add_child(line)
		var title := HudStyle.label(row[0], 17, HudStyle.TEXT, "bold")
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(title)
		line.add_child(HudStyle.label(row[1], HudStyle.SMALL, HudStyle.GREEN, "mono"))
	return column
