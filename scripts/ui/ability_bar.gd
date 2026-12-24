class_name AbilityBar
extends Control
## The powers along the bottom of the screen: five round buttons (LMB, RMB,
## Q, E, R) and up to three small extras (1-3). Each has a picture of what it
## does, its key, and a ring that fills as it recharges.

const BIG := 30.0
const SMALL := 19.0
const GAP := 16.0

var names := 1.0         # how clearly the names show, fading once learned
var slots: Array = []   # {key, name, kind, cd, cd_max, ready, color, small, fill, extra}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_slots(s: Array) -> void:
	slots = s
	var w := 0.0
	for x in slots:
		w += _step(x)
	custom_minimum_size = Vector2(w, 96)
	queue_redraw()


func _step(s: Dictionary) -> float:
	return (SMALL if s.get("small", false) else BIG) * 2.0 + GAP


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var x := 0.0
	for s in slots:
		var r := SMALL if s.get("small", false) else BIG
		var c := Vector2(x + _step(s) * 0.5, 64.0 - r)
		var col: Color = s.get("color", UITheme.ACCENT)
		var cd: float = s.get("cd", 0.0)
		var fill: float = s.get("fill", 1.0 - clampf(cd / maxf(0.01, s.get("cd_max", 1.0)), 0.0, 1.0))
		var on: bool = s.get("ready", true) and cd <= 0.05
		draw_circle(c, r, Color(0.03, 0.04, 0.07, 0.72))
		draw_arc(c, r - 1.5, 0, TAU, 40, Color(1, 1, 1, 0.14), 2.5, true)
		if fill > 0.01:
			draw_arc(c, r - 1.5, -PI * 0.5, -PI * 0.5 + TAU * fill, 40, Color(col, 1.0 if on else 0.55), 3.0, true)
		_icon(str(s.get("kind", "")), c, r * 0.5, Color(1, 1, 1, 0.95 if on else 0.35))
		if s.get("key", "") == "R" and on:
			draw_arc(c, r + 4.0, 0, TAU, 40, Color(col, 0.35 + 0.3 * sin(Time.get_ticks_msec() * 0.006)), 3.0, true)
		if cd > 0.95:
			draw_string_outline(font, c + Vector2(-r, 7), str(ceili(cd)), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 19, 6, Color(0, 0, 0, 0.9))
			draw_string(font, c + Vector2(-r, 7), str(ceili(cd)), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 19, Color.WHITE)
		var key := str(s.get("key", ""))
		if str(s.get("extra", "")) != "":
			key += " " + str(s["extra"])
		draw_string_outline(font, Vector2(x, 82), key, HORIZONTAL_ALIGNMENT_CENTER, _step(s), 13, 5, Color(0, 0, 0, 0.85))
		draw_string(font, Vector2(x, 82), key, HORIZONTAL_ALIGNMENT_CENTER, _step(s), 13, Color(1, 1, 1, 0.9 if on else 0.5))
		if names > 0.01 and not s.get("small", false):
			var word := str(s.get("name", "")).split(" ")[0] if font.get_string_size(str(s.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x > _step(s) + 4.0 else str(s.get("name", ""))
			draw_string_outline(font, Vector2(x - 4, 94), word, HORIZONTAL_ALIGNMENT_CENTER, _step(s) + 8.0, 10, 4, Color(0, 0, 0, 0.85 * names))
			draw_string(font, Vector2(x - 4, 94), word, HORIZONTAL_ALIGNMENT_CENTER, _step(s) + 8.0, 10, Color(1, 1, 1, 0.8 * names))
		x += _step(s)


## What the picture should be for an ability kind.
static func picture(kind: String) -> String:
	if kind in ["melee", "blitz", "slam", "ground_slam", "charge", "rage", "grab", "grow"]:
		return "fist"
	if kind in ["gun", "bolt", "missile", "missiles", "barrage", "missile_barrage"]:
		return "shot"
	if kind in ["arrow", "throw", "grapple", "volley", "boomerang", "arrow_storm", "explosive_arrow", "frag_grenade", "boomerang_storm"]:
		return "arrow"
	if kind in ["lightning", "chain_lightning", "storm", "emp", "ultimate"]:
		return "bolt"
	if kind in ["beam", "flame", "breath", "sonic", "sonic_scream", "drain"]:
		return "beam"
	if kind in ["dash", "teleport", "dodge_flip", "phase", "sonic_boom", "speed_clones"]:
		return "dash"
	if kind in ["shield", "invulnerable", "ice_wall", "force_field", "shield_wall", "suit"]:
		return "shield"
	if kind in ["whirlwind", "tornado", "telekinesis", "gravity_well", "time_slow"]:
		return "swirl"
	return "burst"


func _icon(kind: String, c: Vector2, r: float, col: Color) -> void:
	var w := maxf(2.0, r * 0.2)
	match picture(kind):
		"fist":
			for k in 4:
				draw_line(c + Vector2(-r * 0.75 + k * r * 0.5, -r * 0.7), c + Vector2(-r * 0.75 + k * r * 0.5, -r * 0.05), col, r * 0.36, true)
			draw_rect(Rect2(c + Vector2(-r * 0.92, 0), Vector2(r * 1.84, r * 0.8)), col)
		"shot":
			draw_circle(c + Vector2(r * 0.5, 0), r * 0.42, col)
			for y in [-0.35, 0.0, 0.35]:
				draw_line(c + Vector2(-r, y * r), c + Vector2(-r * 0.05 - absf(y) * r * 0.4, y * r), col, w, true)
		"arrow":
			draw_line(c + Vector2(-r, r), c + Vector2(r * 0.8, -r * 0.8), col, w, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(r, -r), c + Vector2(r * 0.1, -r * 0.75), c + Vector2(r * 0.75, -r * 0.1)]), col)
			draw_line(c + Vector2(-r, r * 0.4), c + Vector2(-r * 0.5, r * 0.5), col, w, true)
			draw_line(c + Vector2(-r * 0.4, r), c + Vector2(-r * 0.5, r * 0.5), col, w, true)
		"bolt":
			draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.25, -r), c + Vector2(-r * 0.65, r * 0.15), c + Vector2(-r * 0.05, r * 0.15)]), col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.25, r), c + Vector2(r * 0.65, -r * 0.15), c + Vector2(r * 0.05, -r * 0.15)]), col)
		"beam":
			draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), col, w * 1.8, true)
			draw_line(c + Vector2(-r, -r * 0.15), c + Vector2(r, -r * 0.7), Color(col, col.a * 0.6), w, true)
			draw_line(c + Vector2(-r, r * 0.15), c + Vector2(r, r * 0.7), Color(col, col.a * 0.6), w, true)
		"dash":
			for k in 2:
				var o := c + Vector2(-r * 0.55 + k * r * 0.8, 0)
				draw_polyline(PackedVector2Array([o + Vector2(-r * 0.3, -r * 0.75), o + Vector2(r * 0.4, 0), o + Vector2(-r * 0.3, r * 0.75)]), col, w * 1.4, true)
		"shield":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.85, -r * 0.6), c + Vector2(r * 0.7, r * 0.35), c + Vector2(0, r), c + Vector2(-r * 0.7, r * 0.35), c + Vector2(-r * 0.85, -r * 0.6)]), col)
		"swirl":
			for k in 3:
				draw_arc(c, r * (0.35 + 0.32 * k), k * 1.9, k * 1.9 + 4.2, 20, col, w, true)
		_:
			draw_circle(c, r * 0.36, col)
			for k in 8:
				var d := Vector2.from_angle(k * TAU / 8.0)
				draw_line(c + d * r * 0.58, c + d * r, col, w, true)
