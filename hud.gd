extends Control
# Кнопки с мультитачем, скорость и FPS

signal camera_pressed
signal reset_pressed

var speed := 0.0
var fingers := {}
const KEYS := {"left": KEY_LEFT, "right": KEY_RIGHT, "gas": KEY_UP, "brake": KEY_DOWN, "hand": KEY_SPACE}
const LABELS := {"left": "◀", "right": "▶", "gas": "ГАЗ", "brake": "ТОРМ", "hand": "РУЧ", "camera": "КАМ", "reset": "↺"}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _rects() -> Dictionary:
	var w := size.x
	var h := size.y
	return {
		"left": Rect2(20, h - 130, 110, 110), "right": Rect2(146, h - 130, 110, 110),
		"gas": Rect2(w - 130, h - 180, 110, 160), "brake": Rect2(w - 256, h - 130, 110, 110),
		"hand": Rect2(w - 340, h - 90, 70, 70),
		"camera": Rect2(20, 14, 56, 44), "reset": Rect2(86, 14, 56, 44),
	}

func held(name: String) -> bool:
	if Input.is_physical_key_pressed(KEYS[name]):
		return true
	var r: Rect2 = _rects()[name].grow(6)
	for p in fingers.values():
		if r.has_point(p):
			return true
	return false

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var p: Vector2 = make_input_local(event).position
		if event.pressed:
			fingers[event.index] = p
			if _rects()["camera"].has_point(p):
				camera_pressed.emit()
			if _rects()["reset"].has_point(p):
				reset_pressed.emit()
		else:
			fingers.erase(event.index)
	elif event is InputEventScreenDrag:
		fingers[event.index] = make_input_local(event).position

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		fingers.clear()

func _process(_dt: float) -> void:
	queue_redraw()

func _draw() -> void:
	var font := ThemeDB.fallback_font
	var rects := _rects()
	for name in rects:
		var r: Rect2 = rects[name]
		var on: bool = KEYS.has(name) and held(name)
		draw_rect(r, Color(1, 1, 1, 0.35) if on else Color(0.04, 0.07, 0.1, 0.45))
		draw_rect(r, Color(1, 1, 1, 0.35), false, 2.0)
		draw_string(font, r.position + Vector2(0, r.size.y / 2 + 7), LABELS[name], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 20)
	draw_string(font, Vector2(0, 26), "%d FPS" % Engine.get_frames_per_second(), HORIZONTAL_ALIGNMENT_CENTER, size.x, 18)
	draw_string(font, Vector2(size.x - 180, 44), "%d км/ч" % speed, HORIZONTAL_ALIGNMENT_RIGHT, 160, 32)
