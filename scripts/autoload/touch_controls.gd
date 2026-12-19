extends CanvasLayer
## On-screen touch buttons for phones/tablets. They press the same input actions as the keyboard, so no gameplay code changes.
## Shown only on touch devices (browser reports touch points, or the OS has a touchscreen). `--touchui` forces it for desktop testing.
## Multi-touch: every finger is tracked on its own, so you can hold a direction and tap attacks at the same time.

const R := 23.0
## id -> [action, centre in the 640x360 game canvas, label, radius, colour]
const BUTTONS := {
	"up": ["up", Vector2(80, 255), "^", R, Color(0.2, 0.55, 0.9)],
	"left": ["left", Vector2(34, 298), "<", R, Color(0.2, 0.55, 0.9)],
	"right": ["right", Vector2(126, 298), ">", R, Color(0.2, 0.55, 0.9)],
	"down": ["down", Vector2(80, 332), "v", R - 3.0, Color(0.2, 0.55, 0.9)],
	"tag": ["tag", Vector2(470, 255), "TAG", R, Color(0.6, 0.4, 0.85)],
	"assist": ["assist", Vector2(530, 255), "AST", R, Color(0.6, 0.4, 0.85)],
	"super": ["super", Vector2(590, 255), "SUP", R, Color(0.95, 0.65, 0.15)],
	"light": ["light", Vector2(480, 305), "J", R + 3.0, Color(0.9, 0.3, 0.3)],
	"heavy": ["heavy", Vector2(538, 305), "K", R + 3.0, Color(0.9, 0.3, 0.3)],
	"special": ["special", Vector2(596, 305), "L", R + 3.0, Color(0.9, 0.3, 0.3)],
	"pause": ["pause", Vector2(618, 112), "II", 15.0, Color(0.5, 0.5, 0.5)],
}

var active := false
var _canvas: Control
var _rotate: Label
var _touch := {}  ## finger index -> button id (mouse uses index -1, only until a real touch is seen)
var _down := {}   ## button id -> fingers holding it
var _saw_touch := false


func _ready() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	active = Game.cli.has("touchui") or DisplayServer.is_touchscreen_available() or _web_touch()
	if not active:
		set_process_input(false)
		set_process(false)
		return
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_paint)
	add_child(_canvas)
	_rotate = Label.new()
	_rotate.text = "Please rotate your phone sideways to play"
	_rotate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rotate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_rotate.add_theme_font_size_override("font_size", 14)
	_rotate.size = Vector2(640, 360)
	_rotate.visible = false
	add_child(_rotate)


func _web_touch() -> bool:
	if not OS.has_feature("web"):
		return false
	var v: Variant = JavaScriptBridge.eval("navigator.maxTouchPoints > 0 && window.matchMedia('(pointer: coarse)').matches")
	return bool(v)


func _process(_d: float) -> void:
	var s := DisplayServer.window_get_size()
	_rotate.visible = s.y > s.x
	_canvas.queue_redraw()


func _paint() -> void:
	var font := ThemeDB.fallback_font
	for id in BUTTONS:
		var b: Array = BUTTONS[id]
		var held: bool = _down.has(id)
		var col: Color = b[4]
		_canvas.draw_circle(b[1], b[3], Color(col.r, col.g, col.b, 0.62 if held else 0.28))
		_canvas.draw_arc(b[1], b[3], 0.0, TAU, 28, Color(1, 1, 1, 0.75), 1.5)
		var fs := 11 if str(b[2]).length() > 1 else 14
		var w := font.get_string_size(str(b[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_canvas.draw_string(font, b[1] + Vector2(-w / 2.0, fs * 0.36), str(b[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.95))


func _hit(p: Vector2) -> String:
	var best := ""
	var best_d := 1e9
	for id in BUTTONS:
		var b: Array = BUTTONS[id]
		var d := p.distance_to(b[1])
		if d <= float(b[3]) + 9.0 and d < best_d:  # a little slack makes thumbs forgiving
			best = id
			best_d = d
	return best


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		_saw_touch = true
		if e.pressed:
			_hold(e.index, _hit(e.position))
		else:
			_hold(e.index, "")
	elif e is InputEventScreenDrag:
		_saw_touch = true
		_hold(e.index, _hit(e.position))
	elif not _saw_touch and e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_hold(-1, _hit(e.position) if e.pressed else "")
	elif not _saw_touch and e is InputEventMouseMotion and _touch.has(-1):
		_hold(-1, _hit(e.position))


func _hold(finger: int, id: String) -> void:
	var old: String = _touch.get(finger, "")
	if old == id:
		return
	if old != "":
		_release(old, finger)
	if id != "":
		_touch[finger] = id
		_down[id] = int(_down.get(id, 0)) + 1
		Input.action_press(BUTTONS[id][0])
	else:
		_touch.erase(finger)


func _release(id: String, _finger: int) -> void:
	var n := int(_down.get(id, 0)) - 1
	if n <= 0:
		_down.erase(id)
		Input.action_release(BUTTONS[id][0])
	else:
		_down[id] = n
