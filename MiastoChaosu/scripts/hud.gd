extends CanvasLayer
## Interfejs: pieniądze, gwiazdki, misja, prędkościomierz, podpowiedzi, minimapa,
## pomoc oraz sterowanie dotykowe (telefon / tablet).

const StarsScript := preload("res://scripts/ui/stars.gd")
const MinimapScript := preload("res://scripts/ui/minimap.gd")

var main
var touch_enabled := false

var _root: Control
var _money: Label
var _clock: Label
var _mission: Label
var _speed: Label
var _hint: Label
var _toast: Label
var _big: Label
var _help: PanelContainer
var _bust_bg: ColorRect
var _bust_fill: ColorRect
var _minimap: Control
var _toast_t := 0.0
var _big_t := 0.0
var _shown_money := 0.0

# --- sterowanie dotykowe ---
var _stick_center := Vector2.ZERO
var _stick_idx := -1
var _cam_idx := -1
var _btn_idx := {}
var _stick_vec := Vector2.ZERO
var _touch_draw: Control
var _buttons := {}   # nazwa -> Rect2
var _fade: ColorRect


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_money = _label(34, Color(0.45, 1.0, 0.5))
	_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_money, 1, 0, 1, 0, -340, 12, -20, 56)
	_money.text = "$0"
	_clock = _label(20, Color(0.9, 0.92, 1.0))
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_clock, 1, 0, 1, 0, -340, 104, -22, 132)

	var stars := StarsScript.new()
	_root.add_child(stars)
	_place(stars, 1, 0, 1, 0, -200, 58, -20, 92)

	_mission = _label(24, Color(1, 0.9, 0.45))
	_mission.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_mission, 0, 0, 1, 0, 250, 14, -250, 50)

	_toast = _label(26, Color.WHITE)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_toast, 0, 0, 1, 0, 100, 60, -100, 100)

	_big = _label(64, Color(1, 0.3, 0.25))
	_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_place(_big, 0, 0.5, 1, 0.5, 0, -80, 0, 0)

	_speed = _label(40, Color.WHITE)
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_speed, 1, 1, 1, 1, -300, -70, -24, -20)

	_hint = _label(22, Color(0.9, 0.95, 1.0))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_hint, 0, 1, 1, 1, 200, -60, -200, -24)

	_bust_bg = ColorRect.new()
	_bust_bg.color = Color(0, 0, 0, 0.6)
	_root.add_child(_bust_bg)
	_place(_bust_bg, 0.5, 0, 0.5, 0, -150, 104, 150, 118)
	_bust_fill = ColorRect.new()
	_bust_fill.color = Color(0.3, 0.5, 1.0)
	_bust_bg.add_child(_bust_fill)
	_bust_fill.position = Vector2.ZERO
	_bust_fill.size = Vector2(0, 14)
	_bust_bg.visible = false

	var mm := MinimapScript.new()
	mm.main = main
	mm.clip_contents = true
	_root.add_child(mm)
	_place(mm, 0, 1, 0, 1, 20, -220, 220, -20)
	_minimap = mm

	_build_help()

	Game.money_changed.connect(func(_v: int) -> void: pass)
	Game.notify.connect(toast)
	Game.wanted_changed.connect(_on_wanted)

	touch_enabled = DisplayServer.is_touchscreen_available()
	_touch_draw = Control.new()
	_touch_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_draw.draw.connect(_draw_touch)
	_root.add_child(_touch_draw)
	if touch_enabled:
		_enable_touch_layout()
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_fade)


## Wygaszenie ekranu: ściemnij, wywołaj `cb` (np. przeniesienie gracza), rozjaśnij.
func fade(cb: Callable, hold: float = 0.15) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.25)
	tw.tween_callback(cb)
	tw.tween_interval(hold)
	tw.tween_property(_fade, "color:a", 0.0, 0.35)


func _label(font_size: int, color: Color) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = font_size
	ls.font_color = color
	ls.outline_size = 8
	ls.outline_color = Color(0, 0, 0, 0.85)
	ls.shadow_size = 4
	ls.shadow_color = Color(0, 0, 0, 0.4)
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(l)
	return l


func _place(c: Control, al: float, at: float, ar: float, ab: float, ol: float, ot: float, orr: float, ob: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = orr
	c.offset_bottom = ob


func _build_help() -> void:
	_help = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.65)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(14)
	_help.add_theme_stylebox_override("panel", sb)
	_root.add_child(_help)
	_place(_help, 0, 0, 0, 0, 20, 20, 420, 330)
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 17)
	l.text = """MIASTO CHAOSU – sterowanie
WASD / strzałki – ruch / jazda
Mysz – kamera   Shift – bieg
Spacja – skok / hamulec ręczny (drift)
F – wsiądź / wysiądź, wejdź do budynku (kradzież auta = policja)
R – postaw auto na koła
H – pokaż / ukryj pomoc   Esc – zwolnij mysz

Zbieraj monety, rób misje kurierskie (żółty
znacznik). Potrącenie przechodnia albo
kradzież auta = policja. Uciekaj, aż zgubisz
pościg. Gdy radiowóz cię zablokuje – areszt!"""
	if main != null and main.ZOMBIE_MODE:
		l.text = """BITE CITY – sterowanie
WASD – ruch / jazda   Mysz – kamera   Shift – bieg
LPM / J / Ctrl – atak, strzał   R – przeładuj
Q / Tab / kółko – zmiana broni
F – wsiądź / wysiądź, wejdź, zabierz ocalałego
Spacja – skok   H – pomoc   G – grafika   Esc – mysz

Zaczynasz z nożem. Szukaj skrzynek: zielone –
broń, żółte – amunicja, białe – apteczki.
Prowadź ocalałych do strefy bezpiecznej
(zielony krąg na mapie). Czerwone beczki
wybuchają – strzelaj w nie przy zombie."""
	_help.add_child(l)
	get_tree().create_timer(14.0).timeout.connect(func() -> void: _help.visible = false)


func toggle_help() -> void:
	_help.visible = not _help.visible


func toast(text: String, color: Color = Color.WHITE) -> void:
	_toast.text = text
	_toast.label_settings.font_color = color
	_toast_t = 3.5


func big_message(text: String, color: Color) -> void:
	_big.text = text
	_big.label_settings.font_color = color
	_big_t = 3.0


func set_mission_text(t: String) -> void:
	_mission.text = t


func set_hint(t: String) -> void:
	_hint.text = t


func set_bust_progress(v: float) -> void:
	_bust_bg.visible = v > 0.01
	_bust_fill.size = Vector2(300.0 * clampf(v, 0.0, 1.0), 14.0)


func _on_wanted(level: int) -> void:
	if level > 0:
		_bust_fill.color = Color(0.3, 0.5, 1.0)


func _process(delta: float) -> void:
	_shown_money = lerpf(_shown_money, float(Game.money), 1.0 - exp(-8.0 * delta))
	if absf(_shown_money - Game.money) < 0.5:
		_shown_money = Game.money
	_money.text = "$%d" % roundi(_shown_money)
	_toast_t -= delta
	_toast.modulate.a = clampf(_toast_t, 0.0, 1.0)
	_big_t -= delta
	_big.modulate.a = clampf(_big_t, 0.0, 1.0)
	var hh := int(Game.hour)
	var mm := int((Game.hour - hh) * 60.0)
	_clock.text = "%02d:%02d%s" % [hh, mm, "  deszcz" if Game.rain > 0.3 else ""]
	if main and main.player_car:
		var pc = main.player_car
		var gtxt: String = "R" if pc.forward_speed() < -0.5 else ("N" if absf(pc.forward_speed()) < 0.3 else str(pc.gear))
		_speed.text = "%d km/h  %s" % [roundi(pc.linear_velocity.length() * 3.6), gtxt]
	else:
		_speed.text = ""
	if touch_enabled:
		_touch_draw.queue_redraw()


# ---------- Sterowanie dotykowe ----------

func _enable_touch_layout() -> void:
	touch_enabled = true
	_place(_minimap, 0, 0, 0, 0, 20, 20, 190, 190)
	_help.visible = false


func _layout_buttons() -> void:
	var vs := _root.get_viewport_rect().size
	var r := 52.0
	var y0 := vs.y - 2.0 * r - 36.0
	var x0 := vs.x - 2.0 * r - 30.0
	_buttons = {
		"jump": Rect2(x0, y0, 2.0 * r, 2.0 * r),
		"sprint": Rect2(x0 - 2.0 * r - 24.0, y0, 2.0 * r, 2.0 * r),
		"interact": Rect2(x0, y0 - 2.0 * r - 24.0, 2.0 * r, 2.0 * r),
		"help": Rect2(vs.x - 1.6 * r - 20.0, 132.0, 1.6 * r, 1.0 * r),
		"quality": Rect2(vs.x - 3.6 * r - 36.0, 132.0, 2.0 * r, 1.0 * r),
	}
	if main.zmode and main.player_car == null:
		_buttons["attack"] = Rect2(x0 - 2.0 * r - 24.0, y0 - 2.0 * r - 24.0, 2.0 * r, 2.0 * r)
		_buttons["weapon"] = Rect2(x0 - 4.0 * r - 48.0, y0 + 0.5 * r, 1.5 * r, 1.5 * r)
	if _stick_idx == -1:
		_stick_center = Vector2(370.0, vs.y - 170.0)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if not touch_enabled:
			_enable_touch_layout()
		_layout_buttons()
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		var vs := _root.get_viewport_rect().size
		if st.pressed:
			for btn_name: String in _buttons:
				if (_buttons[btn_name] as Rect2).has_point(st.position):
					_btn_idx[st.index] = btn_name
					_press_button(btn_name, true)
					return
			if st.position.x < vs.x * 0.45 and st.position.y > vs.y * 0.35:
				_stick_idx = st.index
				_stick_center = st.position
				_stick_vec = Vector2.ZERO
			else:
				_cam_idx = st.index
		else:
			if _btn_idx.has(st.index):
				_press_button(_btn_idx[st.index], false)
				_btn_idx.erase(st.index)
			if st.index == _stick_idx:
				_stick_idx = -1
				_stick_vec = Vector2.ZERO
			if st.index == _cam_idx:
				_cam_idx = -1
		main.touch_move = _stick_vec
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _stick_idx:
			var v := (sd.position - _stick_center) / 80.0
			_stick_vec = v.limit_length(1.0)
		elif sd.index == _cam_idx:
			main.cam_rig.rotate_view(sd.relative * 1.4)
		main.touch_move = _stick_vec


func _press_button(btn_name: String, pressed: bool) -> void:
	match btn_name:
		"interact":
			if pressed:
				main.toggle_car()
		"jump":
			main.touch_handbrake = pressed
			if pressed:
				main.touch_jump = true
		"sprint":
			main.touch_sprint = pressed
		"help":
			if pressed:
				toggle_help()
		"quality":
			if pressed:
				Game.cycle_quality()
		"attack":
			main.zmode.touch_fire(pressed)
		"weapon":
			if pressed:
				main.zmode.cycle_weapon()


func _draw_touch() -> void:
	if not touch_enabled:
		return
	if _buttons.is_empty():
		_layout_buttons()
	var font := ThemeDB.fallback_font
	var labels := {"interact": "AUTO", "jump": "SKOK/\nHAMUJ", "sprint": "BIEG", "help": "POMOC", "quality": "GRAFIKA", "attack": "ATAK", "weapon": "BROŃ"}
	for btn_name: String in _buttons:
		var r: Rect2 = _buttons[btn_name]
		var active := _btn_idx.values().has(btn_name)
		var c := r.get_center()
		if btn_name == "help" or btn_name == "quality":
			_touch_draw.draw_rect(r, Color(1, 1, 1, 0.25 if active else 0.15))
		else:
			_touch_draw.draw_circle(c, r.size.x / 2.0, Color(1, 1, 1, 0.35 if active else 0.18))
			_touch_draw.draw_arc(c, r.size.x / 2.0, 0, TAU, 32, Color(1, 1, 1, 0.6), 2.0)
		var txt: String = labels[btn_name]
		var lines := txt.split("\n")
		for i in lines.size():
			var w := font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_CENTER, -1, 18).x
			_touch_draw.draw_string(font, c + Vector2(-w / 2.0, 6 + (i - (lines.size() - 1) / 2.0) * 20.0), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
	_touch_draw.draw_circle(_stick_center, 80.0, Color(1, 1, 1, 0.12))
	_touch_draw.draw_arc(_stick_center, 80.0, 0, TAU, 40, Color(1, 1, 1, 0.5), 2.0)
	_touch_draw.draw_circle(_stick_center + _stick_vec * 80.0, 34.0, Color(1, 1, 1, 0.45))
