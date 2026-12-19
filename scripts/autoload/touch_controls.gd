extends CanvasLayer
## On-screen touch controls for phones/tablets. They press the same input actions as the keyboard, so no gameplay code changes.
## Shown only on touch devices (browser reports a coarse pointer, or the OS has a touchscreen). `--touchui` forces it on desktop.
## Left: a movement stick. Right: attack / tag / assist / super buttons. Every finger is tracked separately (multi-touch).
## Art: CC0 "Simple Mobile Joystick Pack" by Romain Melas (assets/ui/touch/CREDITS.txt).

const STICK_C := Vector2(86, 292)
const STICK_R := 50.0
const HANDLE_R := 22.0
## id -> [action, centre in the 640x360 game canvas, label, radius, colour]
const BUTTONS := {
	"tag": ["tag", Vector2(470, 252), "TAG", 21.0, Color(0.62, 0.45, 1.0)],
	"assist": ["assist", Vector2(528, 252), "AST", 21.0, Color(0.62, 0.45, 1.0)],
	"super": ["super", Vector2(586, 252), "SUP", 21.0, Color(1.0, 0.75, 0.2)],
	"light": ["light", Vector2(482, 304), "J", 25.0, Color(1, 1, 1)],
	"heavy": ["heavy", Vector2(540, 304), "K", 25.0, Color(1.0, 0.8, 0.4)],
	"special": ["special", Vector2(598, 304), "L", 25.0, Color(0.5, 0.9, 1.0)],
	"pause": ["pause", Vector2(618, 112), "II", 14.0, Color(0.8, 0.8, 0.8)],
}
const DIRS := ["left", "right", "up", "down"]

var active := false
var _canvas: Control
var _rotate: Label
var _tex := {}
var _touch := {}         ## finger index -> button id (mouse uses index -1, only until a real touch is seen)
var _down := {}          ## button id -> fingers holding it
var _stick_finger := -99
var _stick_vec := Vector2.ZERO
var _dirs_on := {}
var _saw_touch := false


func _ready() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	active = Game.cli.has("touchui") or DisplayServer.is_touchscreen_available() or _web_touch()
	if not active:
		set_process_input(false)
		set_process(false)
		return
	for n in ["stick_bg", "stick_handle", "button"]:
		var p := "res://assets/ui/touch/%s.png" % n
		var img := Image.load_from_file(p if OS.has_feature("web") or OS.has_feature("android") else ProjectSettings.globalize_path(p))
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			_tex[n] = ImageTexture.create_from_image(img)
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
	if OS.has_feature("android"):
		return true
	if not OS.has_feature("web"):
		return false
	return bool(JavaScriptBridge.eval("navigator.maxTouchPoints > 0 && window.matchMedia('(pointer: coarse)').matches"))


func _process(_d: float) -> void:
	var s := DisplayServer.window_get_size()
	_rotate.visible = s.y > s.x
	_canvas.queue_redraw()


func _draw_tex(name: String, centre: Vector2, radius: float, tint: Color) -> void:
	if _tex.has(name):
		_canvas.draw_texture_rect(_tex[name], Rect2(centre - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, tint)
	else:
		_canvas.draw_circle(centre, radius, Color(tint.r, tint.g, tint.b, 0.35))


func _paint() -> void:
	var font := ThemeDB.fallback_font
	_draw_tex("stick_bg", STICK_C, STICK_R, Color(1, 1, 1, 0.85))
	_draw_tex("stick_handle", STICK_C + _stick_vec * (STICK_R - HANDLE_R + 4.0), HANDLE_R + 6.0, Color(1, 1, 1, 1.0))
	for id in BUTTONS:
		var b: Array = BUTTONS[id]
		var held: bool = _down.has(id)
		var col: Color = b[4]
		var rad: float = float(b[3]) * (0.92 if held else 1.0)
		_canvas.draw_circle(b[1], rad - 1.0, Color(col.r, col.g, col.b, 0.62 if held else 0.38))  # the art is red; the disk carries the button's colour
		_draw_tex("button", b[1], rad, Color(1, 1, 1, 0.55))
		_canvas.draw_arc(b[1], rad - 1.0, 0.0, TAU, 28, Color(col.r, col.g, col.b, 0.95), 1.6)
		var fs := 11 if str(b[2]).length() > 1 else 15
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


func _on_stick(p: Vector2) -> bool:
	return p.distance_to(STICK_C) <= STICK_R + 22.0


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		_saw_touch = true
		_point(e.index, e.position, e.pressed)
	elif e is InputEventScreenDrag:
		_saw_touch = true
		_move(e.index, e.position)
	elif not _saw_touch and e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_point(-1, e.position, e.pressed)
	elif not _saw_touch and e is InputEventMouseMotion and (_touch.has(-1) or _stick_finger == -1):
		_move(-1, e.position)


func _point(finger: int, p: Vector2, pressed: bool) -> void:
	if not pressed:
		if finger == _stick_finger:
			_stick_finger = -99
			_stick_vec = Vector2.ZERO
			_apply_dirs()
		_hold(finger, "")
		return
	if _stick_finger == -99 and _on_stick(p):
		_stick_finger = finger
		_move(finger, p)
	else:
		_hold(finger, _hit(p))


func _move(finger: int, p: Vector2) -> void:
	if finger == _stick_finger:
		_stick_vec = ((p - STICK_C) / STICK_R).limit_length(1.0)
		_apply_dirs()
	else:
		_hold(finger, _hit(p))


func _apply_dirs() -> void:
	var v := _stick_vec
	var want := {"left": v.x < -0.35, "right": v.x > 0.35, "up": v.y < -0.45, "down": v.y > 0.45}
	for d in DIRS:
		if want[d] != bool(_dirs_on.get(d, false)):
			_dirs_on[d] = want[d]
			if want[d]:
				Input.action_press(d)
			else:
				Input.action_release(d)


func _hold(finger: int, id: String) -> void:
	var old: String = _touch.get(finger, "")
	if old == id:
		return
	if old != "":
		var n := int(_down.get(old, 0)) - 1
		if n <= 0:
			_down.erase(old)
			Input.action_release(BUTTONS[old][0])
		else:
			_down[old] = n
	if id != "":
		_touch[finger] = id
		_down[id] = int(_down.get(id, 0)) + 1
		Input.action_press(BUTTONS[id][0])
	else:
		_touch.erase(finger)
