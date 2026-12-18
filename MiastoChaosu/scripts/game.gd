extends Node
## Globalny stan gry (autoload "Game"): pieniądze, poziom poszukiwania, sterowanie.

signal money_changed(value: int)
signal wanted_changed(value: int)
signal notify(text: String, color: Color)
signal quality_changed(value: int)

## Jakość grafiki: 0 niska, 1 średnia, 2 wysoka (zapisywana w user://settings.cfg).
const QUALITY_NAMES := ["Niska", "Średnia", "Wysoka"]
const SETTINGS_PATH := "user://settings.cfg"
var quality := 2

const MAX_WANTED := 5
## Ile sekund poza zasięgiem wzroku policji, żeby zgubić jedną gwiazdkę.
const WANTED_DECAY_TIME := 12.0

var money := 0
var wanted := 0
## Pora dnia i pogoda (ustawiane przez atmosphere.gd): 0..1.
var night := 0.0
var rain := 0.0
var wetness := 0.0
var hour := 16.5
var _calm_time := 0.0
var _seen_timer := 0.0


func _ready() -> void:
	_setup_inputs()
	quality = default_quality()
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		quality = clampi(int(cf.get_value("graphics", "quality", quality)), 0, 2)


## Telefony (aplikacja albo przeglądarka na telefonie) startują ze średnią jakością.
func default_quality() -> int:
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return 1
	return 2


func set_quality(value: int) -> void:
	quality = clampi(value, 0, 2)
	var cf := ConfigFile.new()
	cf.set_value("graphics", "quality", quality)
	cf.save(SETTINGS_PATH)
	quality_changed.emit(quality)


func cycle_quality() -> void:
	set_quality((quality + 1) % 3)
	notify.emit("Grafika: %s" % QUALITY_NAMES[quality], Color(0.85, 0.9, 1.0))


## Wybiera wartość zależnie od jakości: q(niska, średnia, wysoka).
func q(low: Variant, mid: Variant, high: Variant) -> Variant:
	return [low, mid, high][quality]


func traffic_count() -> int:
	return q(14, 22, 30)


func ped_count() -> int:
	return q(45, 80, 110)


func _process(delta: float) -> void:
	if wanted <= 0:
		return
	if _seen_timer > 0.0:
		_seen_timer -= delta
		_calm_time = 0.0
	else:
		_calm_time += delta
		if _calm_time >= WANTED_DECAY_TIME:
			_calm_time = 0.0
			set_wanted(wanted - 1)
			if wanted == 0:
				notify.emit("Zgubiłeś policję!", Color(0.5, 1.0, 0.5))


func police_sees_player() -> void:
	_seen_timer = 1.0


func is_seen() -> bool:
	return _seen_timer > 0.0


func calm_progress() -> float:
	return _calm_time / WANTED_DECAY_TIME


func add_money(amount: int) -> void:
	money = maxi(0, money + amount)
	money_changed.emit(money)


func add_wanted(amount: int) -> void:
	_calm_time = 0.0
	set_wanted(mini(MAX_WANTED, wanted + amount))


func set_wanted(value: int) -> void:
	value = clampi(value, 0, MAX_WANTED)
	if value == wanted:
		return
	wanted = value
	wanted_changed.emit(wanted)


# --- Sterowanie (definiowane w kodzie, więc działa bez edytora) ---

func _setup_inputs() -> void:
	_action("move_forward", [KEY_W, KEY_UP], [], [[JOY_AXIS_LEFT_Y, -1.0], [JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_action("move_back", [KEY_S, KEY_DOWN], [], [[JOY_AXIS_LEFT_Y, 1.0], [JOY_AXIS_TRIGGER_LEFT, 1.0]])
	_action("move_left", [KEY_A, KEY_LEFT], [], [[JOY_AXIS_LEFT_X, -1.0]])
	_action("move_right", [KEY_D, KEY_RIGHT], [], [[JOY_AXIS_LEFT_X, 1.0]])
	_action("jump", [KEY_SPACE], [JOY_BUTTON_A])
	_action("sprint", [KEY_SHIFT], [JOY_BUTTON_X])
	_action("interact", [KEY_F, KEY_E], [JOY_BUTTON_Y])
	_action("reset_car", [KEY_R], [JOY_BUTTON_BACK])
	_action("help", [KEY_H, KEY_F1], [JOY_BUTTON_START])
	_action("pause", [KEY_ESCAPE], [])
	_action("attack", [KEY_J, KEY_CTRL], [JOY_BUTTON_RIGHT_SHOULDER])
	_action("next_weapon", [KEY_Q, KEY_TAB], [JOY_BUTTON_LEFT_SHOULDER])
	_action("reload", [KEY_R], [JOY_BUTTON_B])
	_action("quality", [KEY_F2, KEY_G], [])
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("attack", mb)


func _action(action_name: String, keys: Array, buttons: Array = [], axes: Array = []) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, 0.2)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action_name, ev)
	for b in buttons:
		var jb := InputEventJoypadButton.new()
		jb.button_index = b
		InputMap.action_add_event(action_name, jb)
	for a in axes:
		var ja := InputEventJoypadMotion.new()
		ja.axis = a[0]
		ja.axis_value = a[1]
		InputMap.action_add_event(action_name, ja)
