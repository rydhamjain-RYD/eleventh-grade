extends Node
## Opt-in play telemetry. Sends anonymous-by-default play events to a Supabase table (insert-only).
## Off unless scripts/autoload/telemetry.cfg exists (see telemetry.example.cfg and docs/TELEMETRY.md).
## Never runs in dev/test runs (--nosave, --quit, --e2e, headless), and only after the player says yes.
## Sent: random player id, optional nickname, session id, event name, fight id, win/lose, fight seconds,
## damage dealt/taken, campaign step/act, total seconds played, game build, OS. Nothing else.

const CFG_RES := "res://scripts/autoload/telemetry.cfg"
const CFG_USER := "user://telemetry.cfg"  ## optional override next to the save
const PREFS := "user://telemetry_prefs.cfg"
const HEARTBEAT_SECS := 30.0

var url := ""
var key := ""
var enabled := false
var player_id := ""
var player_name := ""
var session_id := ""
var _t0 := 0.0
var _ask_layer: CanvasLayer
var _fb_layer: CanvasLayer
var _fights_done := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var c: Dictionary = Game.cli
	var dev_run: bool = DisplayServer.get_name() == "headless" or c.has("nosave") or c.has("quit") or c.has("e2e") or c.has("e2eui") or c.has("shot")
	if dev_run and not c.has("telemetrytest"):  ## --telemetrytest forces it on for testing
		return
	if not _load_cfg():
		return
	var p := ConfigFile.new()
	var has_prefs := p.load(PREFS) == OK
	player_id = str(p.get_value("t", "player_id", "")) if has_prefs else ""
	if player_id == "":
		player_id = _new_id()
	player_name = str(p.get_value("t", "name", "")) if has_prefs else ""
	if has_prefs and p.has_section_key("t", "consent"):
		if bool(p.get_value("t", "consent")):
			_start()
	else:
		_ask()


func _load_cfg() -> bool:
	var f := ConfigFile.new()
	var err := f.load(CFG_USER)
	if err != OK:
		err = f.load(CFG_RES)
	if err != OK:
		return false
	url = str(f.get_value("supabase", "url", "")).strip_edges().rstrip("/")
	key = str(f.get_value("supabase", "anon_key", "")).strip_edges()
	return url.begins_with("https://") and key != ""


func _new_id() -> String:
	var b := Crypto.new().generate_random_bytes(8)
	return b.hex_encode()


func _save_prefs(consent: bool) -> void:
	var p := ConfigFile.new()
	p.set_value("t", "consent", consent)
	p.set_value("t", "player_id", player_id)
	p.set_value("t", "name", player_name)
	p.save(PREFS)


func _start() -> void:
	enabled = true
	session_id = _new_id()
	_t0 = Time.get_ticks_msec() / 1000.0
	get_tree().node_added.connect(_on_node_added)
	var t := Timer.new()
	t.wait_time = HEARTBEAT_SECS
	t.autostart = true
	t.timeout.connect(func(): send("heartbeat"))
	add_child(t)
	send("session_start")
	if Game.cli.has("feedbacktest"):  ## dev flag: pop the feedback form after 3 s
		get_tree().create_timer(3.0, true, false, true).timeout.connect(_ask_feedback.bind("test"))


func _on_node_added(n: Node) -> void:
	var s: Script = n.get_script()
	if s != null and s.resource_path == "res://scripts/fight/arena.gd" and not n.finished_stats.is_connected(_on_fight):
		var fight_id := "custom"
		var pr: Variant = n.get("params")
		if pr is Dictionary and pr.has("fight"):
			fight_id = str(pr["fight"])
		n.finished_stats.connect(_on_fight.bind(fight_id))


func _on_fight(won: bool, stats: Dictionary, fight_id: String) -> void:
	send("fight_end", {
		"fight": fight_id, "won": won,
		"fight_seconds": float(stats.get("time", 0.0)),
		"dmg_dealt": int(stats.get("dmg_dealt", 0)), "dmg_taken": int(stats.get("dmg_taken", 0)),
	})
	_fights_done += 1
	if _fights_done == 1 or _fights_done % 4 == 0:  # after the first fight, then every 4th
		get_tree().create_timer(2.0, true, false, true).timeout.connect(_ask_feedback.bind(fight_id))


func _ask_feedback(fight_id: String) -> void:
	if _fb_layer != null and is_instance_valid(_fb_layer):
		return
	var was_paused := get_tree().paused
	get_tree().paused = true
	_fb_layer = CanvasLayer.new()
	_fb_layer.layer = 101
	add_child(_fb_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.85)
	dim.size = Vector2(640, 360)
	_fb_layer.add_child(dim)
	var title := Label.new()
	title.text = "HOW WAS THE GAME?"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 16)
	title.size = Vector2(600, 24)
	title.position = Vector2(20, 22)
	_fb_layer.add_child(title)
	var rating := {"v": 0}
	var stars: Array = []
	for i in 5:
		var b := Button.new()
		b.text = str(i + 1)
		b.toggle_mode = true
		b.size = Vector2(44, 40)
		b.position = Vector2(160 + i * 56, 62)
		b.add_theme_font_size_override("font_size", 18)
		_fb_layer.add_child(b)
		stars.append(b)
		b.pressed.connect(func():
			rating["v"] = i + 1
			for j in stars.size():
				stars[j].button_pressed = j <= i)
	var hint := Label.new()
	hint.text = "1 = poor    5 = great"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 11)
	hint.size = Vector2(600, 16)
	hint.position = Vector2(20, 106)
	_fb_layer.add_child(hint)
	var name_edit := LineEdit.new()
	name_edit.text = player_name
	name_edit.placeholder_text = "Your name (optional)"
	name_edit.max_length = 20
	name_edit.size = Vector2(300, 30)
	name_edit.position = Vector2(170, 132)
	_fb_layer.add_child(name_edit)
	var edit := LineEdit.new()
	edit.placeholder_text = "Feedback: fun, confusing, broken?"
	edit.max_length = 400
	edit.size = Vector2(300, 30)
	edit.position = Vector2(170, 172)
	_fb_layer.add_child(edit)
	var send_b := Button.new()
	send_b.text = "Send feedback"
	send_b.size = Vector2(140, 34)
	send_b.position = Vector2(170, 222)
	_fb_layer.add_child(send_b)
	var skip := Button.new()
	skip.text = "Skip"
	skip.size = Vector2(140, 34)
	skip.position = Vector2(330, 222)
	_fb_layer.add_child(skip)
	var note := Label.new()
	note.text = "Pick a rating from 1 to 5 first"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 11)
	note.size = Vector2(600, 16)
	note.position = Vector2(20, 266)
	note.visible = false
	_fb_layer.add_child(note)
	var close := func():
		_fb_layer.queue_free()
		get_tree().paused = was_paused
	send_b.pressed.connect(func():
		if int(rating["v"]) == 0:
			note.visible = true
			return
		var nm := name_edit.text.strip_edges()
		if nm != "":
			player_name = nm
			_save_prefs(true)
		send("feedback", {"fight": fight_id, "rating": int(rating["v"]), "comment": edit.text.strip_edges(), "player_name": player_name})
		close.call())
	skip.pressed.connect(close)


func send(event: String, extra := {}) -> void:
	if not enabled:
		return
	var row := {
		"player_id": player_id, "player_name": player_name, "session_id": session_id, "event": event,
		"play_seconds": int(Time.get_ticks_msec() / 1000.0 - _t0),
		"step": int(Game.state.get("step", 0)), "act": int(Game.state.get("act", 0)),
		"build": str(ProjectSettings.get_setting("application/config/version", "dev")), "os": OS.get_name(),
	}
	row.merge(extra, true)
	var h := HTTPRequest.new()
	h.timeout = 10.0
	add_child(h)
	h.request_completed.connect(func(_r, _c, _hd, _b): h.queue_free())
	var headers := ["apikey: " + key, "Authorization: Bearer " + key, "Content-Type: application/json", "Prefer: return=minimal"]
	if h.request(url + "/rest/v1/play_events", headers, HTTPClient.METHOD_POST, JSON.stringify(row)) != OK:
		h.queue_free()


func _ask() -> void:
	_ask_layer = CanvasLayer.new()
	_ask_layer.layer = 100
	add_child(_ask_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.8)
	dim.size = Vector2(640, 360)
	_ask_layer.add_child(dim)
	var msg := Label.new()
	msg.text = "HELP US TEST THE GAME\n\nWe record when you play, which fights you reach and how long you play.\nNo passwords, no personal details. A nickname is optional.\n\nNickname:"
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.add_theme_font_size_override("font_size", 13)
	msg.size = Vector2(600, 150)
	msg.position = Vector2(20, 50)
	_ask_layer.add_child(msg)
	var edit := LineEdit.new()
	edit.max_length = 20
	edit.placeholder_text = "e.g. Rohan"
	edit.size = Vector2(220, 30)
	edit.position = Vector2(210, 205)
	_ask_layer.add_child(edit)
	var yes := Button.new()
	yes.text = "Yes, share my play data"
	yes.size = Vector2(200, 30)
	yes.position = Vector2(110, 255)
	_ask_layer.add_child(yes)
	var no := Button.new()
	no.text = "No thanks"
	no.size = Vector2(200, 30)
	no.position = Vector2(330, 255)
	_ask_layer.add_child(no)
	yes.pressed.connect(func():
		player_name = edit.text.strip_edges()
		_save_prefs(true)
		_ask_layer.queue_free()
		_start())
	no.pressed.connect(func():
		_save_prefs(false)
		_ask_layer.queue_free())
	edit.call_deferred("grab_focus")
