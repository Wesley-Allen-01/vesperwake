extends RefCounted

# Every on-screen input prompt, built from the live bindings (controls.gd) and the menu mapping
# (menu_nav.gd). Nothing here spells out a default key. The HUD draws what these functions return.
# Prompt items are [keycap labels, text]; a keycap token that is an action id becomes that action's label.
const Controls = preload("res://gameplay/controls.gd")
const MenuNav = preload("res://gameplay/menu_nav.gd")

const AIM_TOKEN = "MOUSE"   # mouse aim is not a binding, so it stays a literal keycap
const FLIGHT_PAGES = [
	[[[Controls.AHEAD, Controls.LEFT, Controls.BACK, Controls.RIGHT], "THRUST / STRAFE"], [[AIM_TOKEN], "AIM"], [[Controls.UP, Controls.DOWN], "CLIMB / DESCEND"]],
	[[[Controls.ROLL_L, Controls.ROLL_R], "ROLL"], [[Controls.BOOST], "BOOST"], [[Controls.DODGE], "DODGE"]],
	[[[Controls.DRIFT], "DRIFT"], [[Controls.VIEW], "CAMERA"], [[Controls.POWER], "POWER"]],
]
const COMBAT_PAGES = [
	[[[Controls.FIRE], "FIRE"], [[Controls.TARGET], "LOCK TARGET"], [[Controls.DODGE], "DODGE"]],
	[[[Controls.POWER], "CYCLE POWER"], [[Controls.BOOST], "BOOST"], [[Controls.DRIFT], "DRIFT"]],
]
const BOSS_PAGES = [
	[[[Controls.FIRE], "FIRE"], [[Controls.DODGE], "DODGE"], [[Controls.POWER], "CYCLE POWER"]],
]
const CARD_ENTRIES = [
	[[Controls.AHEAD, Controls.LEFT, Controls.BACK, Controls.RIGHT], "THRUST / STRAFE"], [[Controls.UP, Controls.DOWN], "CLIMB / DESCEND"], [[Controls.ROLL_L, Controls.ROLL_R], "ROLL"],
	[[AIM_TOKEN], "AIM"], [[Controls.FIRE], "FIRE"], [[Controls.BOOST], "BOOST"],
	[[Controls.DODGE], "DODGE"], [[Controls.DRIFT], "TOGGLE DRIFT"], [[Controls.VIEW], "CAMERA"],
	[[Controls.POWER], "CYCLE POWER"], [[Controls.TARGET], "LOCK TARGET"],
]

# Snapshot for the HUD: keyboard/mouse label per action id, the aim-key text and the menu prompts.
static func labels(controls) -> Dictionary:
	var keys := {}
	for entry in controls.actions:
		keys[entry.id] = controls.label_for(entry.key_event).to_upper()
	var aim := []
	for id in Controls.AIM:
		aim.append(keys[id])
	return {"keys":keys, "aim_keys":aim, "menu":menu_labels()}

# Labels for the menu mapping, uppercase. Keyboard prompts use the first key of each command.
static func menu_labels() -> Dictionary:
	var up := _key(MenuNav.keys["up"][0])
	var down := _key(MenuNav.keys["down"][0])
	return {
		"select": [_arrow(up, "^"), _arrow(down, "v")],
		"accept": _key(MenuNav.keys["accept"][0]),
		"back": _key(MenuNav.keys["pause"][0]),
		"pad_accept": _pad(MenuNav.pad["accept"]),
		"pad_back": _pad(MenuNav.pad["cancel"]),
		"pad_pause": _pad(MenuNav.pad["pause"]),
		"cancel_capture": _key(MenuNav.keys["pause"][0]),
		"pad_cancel_capture": _pad(MenuNav.pad["pause"]),
	}

# Footer prompts: [keys, text] items for the keyboard, or [keys, text, tint index] for the controller.
static func nav_items(menu: Dictionary, pad: bool) -> Array:
	if pad:
		return [[["LS", "D-PAD"], "SELECT", 0], [[menu["pad_accept"]], "ACCEPT", 1],
			[[menu["pad_back"]], "BACK", 2], [[menu["pad_pause"]], "PAUSE", 0]]
	return [[menu["select"], "SELECT"], [[menu["accept"]], "ACCEPT"], [[menu["back"]], "BACK"]]

static func nav_note(menu: Dictionary, pad: bool) -> String:
	if pad:
		return "KEYBOARD  %s  %s    MOUSE  CLICK" % [menu["accept"], menu["back"]]
	return "MOUSE  CLICK    PAD  D-PAD  %s  %s" % [menu["pad_accept"], menu["pad_back"]]

static func rebind_prompt(menu: Dictionary, pad: bool) -> String:
	return "AWAITING INPUT  //  PRESS ANY KEY OR BUTTON  //  %s CANCELS" % (menu["pad_cancel_capture"] if pad else menu["cancel_capture"])

static func settings_prompt(menu: Dictionary, pad: bool) -> String:
	return "SELECT A ROW  //  " + ("%s TO CHANGE  //  %s BACK" % [menu["pad_accept"], menu["pad_back"]] if pad else "%s TO CHANGE" % menu["accept"])

static func pause_prompt(menu: Dictionary) -> String:
	return "%s  CONTROLS" % menu["back"]

# Pages of flight hints for a mission phase, with action ids replaced by the live labels.
static func flight_pages(phase: String, hints: Dictionary) -> Array:
	var source: Array = []
	match phase:
		"flight": source = FLIGHT_PAGES
		"combat": source = COMBAT_PAGES
		"boss": source = BOSS_PAGES
	var pages := []
	for page in source:
		var items := []
		for item in page:
			items.append(resolve(item, hints))
		pages.append(items)
	return pages

# The keyboard controls card, in reading order. The last entry is the pause key from the menu mapping.
static func card_entries(hints: Dictionary) -> Array:
	var entries := []
	for item in CARD_ENTRIES:
		var entry := resolve(item, hints)
		if item[0] == [AIM_TOKEN]:
			entry[1] = "AIM  (OR %s)" % aim_alternate(hints["aim_keys"])
		entries.append(entry)
	entries.append([[hints["menu"]["back"]], "PAUSE / BACK"])
	return entries

# Controller card: labels come from each action's controller binding. The last entry is Start.
static func pad_entries(controls) -> Array:
	var rows := []
	for pair in [[Controls.AHEAD, Controls.BACK, "THRUST"], [Controls.LEFT, Controls.RIGHT, "STRAFE"], [Controls.UP, Controls.DOWN, "CLIMB / DESCEND"],
			[Controls.ROLL_L, Controls.ROLL_R, "ROLL"], [Controls.AIM_L, Controls.AIM_R, "TURN"], [Controls.AIM_U, Controls.AIM_D, "PITCH"],
			[Controls.FIRE, &"", "FIRE"], [Controls.BOOST, &"", "BOOST"], [Controls.DODGE, &"", "DODGE"],
			[Controls.DRIFT, &"", "TOGGLE DRIFT"], [Controls.VIEW, &"", "CAMERA"], [Controls.POWER, &"", "CYCLE POWER"],
			[Controls.TARGET, &"", "LOCK TARGET"]]:
		var labels := []
		for id in pair.slice(0, 2):
			if id == &"": continue
			var text: String = controls.label_for(controls.action(id).pad_event).trim_suffix("+").trim_suffix("−")
			if not labels.has(text): labels.append(text)
		rows.append([labels, pair[2]])
	rows.append([[_pad(MenuNav.pad["pause"])], "PAUSE / BACK"])
	return rows

static func resolve(item: Array, hints: Dictionary) -> Array:
	var caps := []
	for token in item[0]:
		caps.append(token if token == AIM_TOKEN else hints["keys"][token])
	return [caps, item[1]]

# The alternate aim keys as text: "ARROWS" when they are the four arrow keys, otherwise the labels.
static func aim_alternate(aim_keys: Array) -> String:
	if aim_keys == ["LEFT", "RIGHT", "UP", "DOWN"]:
		return "ARROWS"
	return "/".join(aim_keys)

static func _key(code: int) -> String:
	return OS.get_keycode_string(code).to_upper()

static func _pad(button: int) -> String:
	return Controls.pad_label(button).to_upper()

static func _arrow(label: String, glyph: String) -> String:
	return glyph if label in ["UP", "DOWN"] else label
