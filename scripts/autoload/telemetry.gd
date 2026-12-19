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
