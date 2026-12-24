class_name SettingsPanel
extends VBoxContainer
## Settings controls shared by the title screen and the pause menu.

signal closed

const CONTROLS_TEXT := """MOVE     W A S D  +  mouse             left stick
JUMP     Space   (twice to fly)        A
RUN      Shift                         L3
DODGE    Ctrl                          X
BLOCK    F   (tap just in time to parry)   D-pad right

ATTACK   Left mouse                    RT
SECOND   Right mouse                   LT
SPECIAL  Q                             Y
USE      E   doors, people, cars, lifting; otherwise your utility power    RB
ULTIMATE R   when its ring is full      R3

MAP  M          MENU  Tab          PAUSE  Esc          SUIT UP  T"""
const MORE_TEXT := """Extra powers 1 2 3  ·  Power wheel hold H  ·  Lock on Z or middle mouse  ·  Scan hold X
Switch to ally Y  ·  Photo P  ·  Emotes 5-8  ·  Timeship U  ·  Hide HUD F1
Capes: hold Space while falling to glide  ·  Flying: Space up, Ctrl down"""


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	add_child(UITheme.label("SETTINGS", 28, UITheme.ACCENT))
	_slider("Mouse sensitivity", "mouse_sensitivity", 0.05, 1.0, 0.01)
	_slider("Field of view", "fov", 55.0, 100.0, 1.0)
	_slider("Master volume", "volume", 0.0, 1.0, 0.05)
	_slider("Music volume", "music", 0.0, 1.0, 0.05)
	_slider("View distance", "view_distance", 300.0, 2000.0, 50.0)
	_slider("Difficulty (0 easy, 1 normal, 2 hard)", "difficulty", 0.0, 2.0, 1.0)
	_check("Invert look Y", "invert_y")
	_slider("Graphics (0 low, 1 medium, 2 high, 3 ultra)", "graphics", 0.0, 3.0, 1.0)
	_check("Shadows", "shadows")
	_check("Fullscreen", "fullscreen")
	_check("Mission cutscenes", "cutscenes")
	_check("Quick-time events in boss fights", "qte")
	_check("Damage numbers", "damage_numbers")
	_check("News ticker", "news_ticker")
	add_child(HSeparator.new())
	add_child(UITheme.label("CONTROLS", 22, UITheme.ACCENT))
	var c := UITheme.label(CONTROLS_TEXT, 15, UITheme.TEXT)
	add_child(c)
	add_child(UITheme.label(MORE_TEXT, 12, UITheme.DIM))
	add_child(UITheme.button("Back", func() -> void:
		Game.save_settings()
		closed.emit(), 200))


func _slider(text: String, key: String, lo: float, hi: float, step: float) -> void:
	var row := HBoxContainer.new()
	var l := UITheme.label(text, 17)
	l.custom_minimum_size = Vector2(220, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = Game.settings[key]
	s.custom_minimum_size = Vector2(260, 24)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var value_label := UITheme.label(_fmt(s.value), 16, UITheme.DIM)
	value_label.custom_minimum_size = Vector2(70, 0)
	s.value_changed.connect(func(v: float) -> void:
		Game.settings[key] = v
		value_label.text = _fmt(v)
		Game.apply_settings())
	row.add_child(s)
	row.add_child(value_label)
	add_child(row)


func _fmt(v: float) -> String:
	return str(int(v)) if v >= 10.0 else "%.2f" % v


func _check(text: String, key: String) -> void:
	var cb := CheckBox.new()
	cb.text = text
	cb.button_pressed = Game.settings[key]
	cb.toggled.connect(func(on: bool) -> void:
		Game.settings[key] = on
		Game.apply_settings())
	add_child(cb)
