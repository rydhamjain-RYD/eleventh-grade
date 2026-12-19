extends Node
## Sound engine. Real samples (assets/audio/manifest.json) with the old procedural recipes as fallback.
##   Sfx.play("hit2", vol_db, pitch)   Sfx.voice("ann_ko")   Sfx.bark("hero")   Sfx.loop("bell_loop") / Sfx.stop_loop("bell_loop")
##   Sfx.register(name, recipe)  Sfx.music(stream)  Sfx.make_stream(recipe)
## Files load at runtime with no editor import: WAV (own RIFF parser), OGG (load_from_file), MP3 (AudioStreamMP3.data).

const RATE := 22050
const AUDIO := "res://assets/audio/"
const MAX_SAME := 3                     ## polyphony per id
const ALIAS := {"explosion": "blast", "talk2": "talk", "ok": "confirm", "back": "cancel", "stamp_slam": "stamp", "round_start": "bell",
	"school_bell": "bell_loop", "footstep": "step", "hit": "hit2", "whoosh_light": "whoosh", "zap2": "zap", "eat": "crunch", "win": "levelup"}
## per-category gain (dB) and pitch jitter
const CAT := {"hit": [0.0, 0.06], "ui": [-6.0, 0.0], "move": [-4.0, 0.04], "amb": [-3.0, 0.03], "fx": [-1.0, 0.04]}
const CAT_OF := {"hit1": "hit", "hit2": "hit", "hit3": "hit", "block": "hit", "clash": "hit", "counter": "hit", "knockdown": "hit",
	"wallsplat": "hit", "ko": "hit", "stamp": "hit", "select": "ui", "confirm": "ui", "cancel": "ui", "talk": "ui", "coin": "ui",
	"pickup": "ui", "levelup": "ui", "quest": "ui", "tag": "ui", "whoosh": "move", "whoosh_heavy": "move", "jump": "move",
	"land": "move", "dash": "move", "throw": "move", "step": "move", "step_heavy": "move", "cheer": "amb", "boo": "amb", "gasp": "amb"}
const BARK_COUNT := {"hero": 5, "rage": 5, "sports": 5, "tech": 5, "tycoon": 5, "pen": 5, "duster": 5}
const VOICE_DB := 2.0

var recipes := {
	"hit1": {"wave": "square", "f0": 520, "f1": 180, "dur": 0.06, "vol": 0.35, "noise": 0.5},
	"hit2": {"wave": "square", "f0": 320, "f1": 90, "dur": 0.10, "vol": 0.45, "noise": 0.6},
	"hit3": {"wave": "saw", "f0": 200, "f1": 40, "dur": 0.20, "vol": 0.55, "noise": 0.7},
	"block": {"wave": "tri", "f0": 900, "f1": 700, "dur": 0.05, "vol": 0.3},
	"whoosh": {"wave": "noise", "f0": 0, "f1": 0, "dur": 0.12, "vol": 0.2},
	"jump": {"wave": "square", "f0": 300, "f1": 600, "dur": 0.07, "vol": 0.2},
	"land": {"wave": "noise", "f0": 0, "f1": 0, "dur": 0.05, "vol": 0.2},
	"tag": {"parts": [{"wave": "square", "f0": 660, "f1": 660, "dur": 0.06, "vol": 0.3}, {"wave": "square", "f0": 990, "f1": 990, "dur": 0.08, "vol": 0.3}]},
	"super": {"wave": "saw", "f0": 120, "f1": 900, "dur": 0.45, "vol": 0.45},
	"ko": {"wave": "saw", "f0": 400, "f1": 60, "dur": 0.6, "vol": 0.5, "noise": 0.3},
	"stamp": {"wave": "noise", "f0": 0, "f1": 0, "dur": 0.18, "vol": 0.6},
	"bell": {"parts": [{"wave": "tri", "f0": 1320, "f1": 1300, "dur": 0.08, "vol": 0.4}, {"wave": "tri", "f0": 1320, "f1": 1280, "dur": 0.5, "vol": 0.3}]},
	"select": {"wave": "square", "f0": 880, "f1": 880, "dur": 0.04, "vol": 0.2},
	"confirm": {"parts": [{"wave": "square", "f0": 660, "f1": 660, "dur": 0.05, "vol": 0.25}, {"wave": "square", "f0": 1320, "f1": 1320, "dur": 0.08, "vol": 0.25}]},
	"coin": {"parts": [{"wave": "square", "f0": 988, "f1": 988, "dur": 0.05, "vol": 0.25}, {"wave": "square", "f0": 1319, "f1": 1319, "dur": 0.12, "vol": 0.25}]},
	"blast": {"wave": "noise", "f0": 0, "f1": 0, "dur": 0.35, "vol": 0.6},
	"talk": {"wave": "square", "f0": 440, "f1": 420, "dur": 0.03, "vol": 0.12},
}
var cache := {}                 ## id -> Array[AudioStream] (variations) or procedural stream
var files := {}                 ## id -> Array[String] from manifest
var voices := {}                ## voice id -> path
var music_files := {}           ## music id -> path
var players: Array[AudioStreamPlayer] = []
var tags := {}                  ## player -> id (polyphony bookkeeping)
var music_player: AudioStreamPlayer
var voice_player: AudioStreamPlayer
var loop_players := {}
var voice_queue: Array = []
var _last := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 20:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	music_player = AudioStreamPlayer.new()
	add_child(music_player)
	voice_player = AudioStreamPlayer.new()
	add_child(voice_player)
	voice_player.finished.connect(_next_voice)
	_load_manifest()
	Game.event.connect(_on_event)


func _load_manifest() -> void:
	var f := FileAccess.open(AUDIO + "manifest.json", FileAccess.READ)
	if f == null:
		return
	var m = JSON.parse_string(f.get_as_text())
	if m is Dictionary:
		files = m.get("sfx", {})
		voices = m.get("voice", {})
		music_files = m.get("music", {})


## Global hooks that need no fight/world code.
func _on_event(name: String, _d: Dictionary) -> void:
	match name:
		"pickup": play("pickup")
		"quest": play("quest")
		"card": play("levelup")
		"gate": play("door")
		"caught": play("gasp")


# ---------- loading ----------
func load_audio(path: String) -> AudioStream:
	if OS.get_environment("EG_ASSETLOG") != "":
		print("ASSET ", path if path.begins_with("res://") else AUDIO + path)
	var full := path if path.begins_with("res://") else AUDIO + path
	match full.get_extension().to_lower():
		"wav": return _wav(full)
		"ogg": return AudioStreamOggVorbis.load_from_file(full)
		"mp3":
			var s := AudioStreamMP3.new()
			s.data = FileAccess.get_file_as_bytes(full)
			return s
	return null


func _wav(path: String) -> AudioStreamWAV:
	var b := FileAccess.get_file_as_bytes(path)
	if b.size() < 44 or b.slice(0, 4).get_string_from_ascii() != "RIFF":
		return null
	var pos := 12
	var ch := 1
	var rate := 44100
	var bits := 16
	while pos + 8 <= b.size():
		var id := b.slice(pos, pos + 4).get_string_from_ascii()
		var sz := b.decode_u32(pos + 4)
		if id == "fmt ":
			ch = b.decode_u16(pos + 10)
			rate = b.decode_u32(pos + 12)
			bits = b.decode_u16(pos + 22)
		elif id == "data":
			var s := AudioStreamWAV.new()
			s.format = AudioStreamWAV.FORMAT_8_BITS if bits == 8 else AudioStreamWAV.FORMAT_16_BITS
			s.mix_rate = rate
			s.stereo = ch == 2
			s.data = b.slice(pos + 8, mini(pos + 8 + sz, b.size()))
			return s
		pos += 8 + sz + (sz & 1)
	return null


func _streams(name: String) -> Array:
	if cache.has(name):
		return cache[name]
	var out: Array = []
	for p in files.get(name, []):
		var s := load_audio(p)
		if s:
			out.append(s)
	if out.is_empty() and recipes.has(name):
		out.append(make_stream(recipes[name]))
	cache[name] = out
	return out


# ---------- API ----------
## Decode the common hit/menu sounds a few frames apart AFTER the title is visible, so the first real SFX never hitches.
func prewarm(names := ["select", "confirm", "hit1", "hit2", "hit3", "block", "whoosh", "dash", "jump", "land", "tag", "ko", "bell", "super"]) -> void:
	for n in names:
		_streams(ALIAS.get(n, n))
		for i in 3:
			await get_tree().process_frame

func register(name: String, recipe: Dictionary) -> void:
	recipes[name] = recipe
	cache.erase(name)


func _sfx_vol() -> float:
	return Game.state.get("settings", {}).get("sfx", 1.0)


func _voice_vol() -> float:
	return Game.state.get("settings", {}).get("voice", 1.0)


func play(name: String, vol_db := 0.0, pitch := 1.0) -> void:
	name = ALIAS.get(name, name)
	var sv := _sfx_vol()
	if sv <= 0.0:
		return
	var ss := _streams(name)
	if ss.is_empty():
		return
	var cat: Array = CAT[CAT_OF.get(name, "fx")]
	var idx := randi() % ss.size()
	if ss.size() > 1 and idx == _last.get(name, -1):
		idx = (idx + 1) % ss.size()
	_last[name] = idx
	var same := 0
	var free: AudioStreamPlayer = null
	for p in players:
		if p.playing:
			if tags.get(p, "") == name:
				same += 1
		elif free == null:
			free = p
	if free == null or same >= MAX_SAME:
		return
	tags[free] = name
	free.stream = ss[idx]
	free.volume_db = vol_db + cat[0] + linear_to_db(sv)
	free.pitch_scale = pitch * (1.0 + randf_range(-cat[1], cat[1]))
	free.play()


func loop(name: String, vol_db := -6.0) -> void:
	name = ALIAS.get(name, name)
	if loop_players.has(name) or _sfx_vol() <= 0.0:
		return
	var ss := _streams(name)
	if ss.is_empty():
		return
	var s: AudioStream = ss[0].duplicate()
	if s is AudioStreamWAV:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = s.data.size() / (4 if s.stereo else 2)
	var p := AudioStreamPlayer.new()
	add_child(p)
	p.stream = s
	p.volume_db = vol_db + linear_to_db(_sfx_vol())
	p.play()
	loop_players[name] = p


func stop_loop(name: String) -> void:
	name = ALIAS.get(name, name)
	if loop_players.has(name):
		loop_players[name].queue_free()
		loop_players.erase(name)


func music(stream: AudioStream, vol_db := -8.0) -> void:
	if music_player.stream == stream and music_player.playing:
		return
	music_player.stream = stream
	if stream:
		var mv: float = Game.state.get("settings", {}).get("music", 0.8)
		music_player.volume_db = vol_db + linear_to_db(maxf(mv, 0.001))
		music_player.play()
	else:
		music_player.stop()


## Voice line (announcer / bark / PA / whisper). Queued, max 4 waiting; ducks music while speaking.
func voice(id: String, priority := false) -> void:
	if _sfx_vol() <= 0.0 or _voice_vol() <= 0.0 or not voices.has(id):
		return
	if priority:
		voice_queue.clear()
		voice_player.stop()
	elif voice_queue.size() >= 4:
		return
	voice_queue.append(id)
	if not voice_player.playing:
		_next_voice()


func _next_voice() -> void:
	if voice_queue.is_empty():
		Music.duck(false)
		return
	var id: String = voice_queue.pop_front()
	var key := "v:" + id
	if not cache.has(key):
		var s := load_audio(voices[id])
		cache[key] = [s] if s else []
	if cache[key].is_empty():
		_next_voice()
		return
	voice_player.stream = cache[key][0]
	voice_player.volume_db = VOICE_DB + linear_to_db(_sfx_vol()) + linear_to_db(maxf(_voice_vol(), 0.001))
	voice_player.play()
	Music.duck(true)


func bark(char_id: String) -> void:
	var n: int = BARK_COUNT.get(char_id, 0)
	if n > 0 and not voice_player.playing:  ## never interrupt/queue barks behind announcer lines
		voice("%s_%d" % [char_id, 1 + randi() % n])


func make_stream(r: Dictionary, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	for part in r.get("parts", [r]):
		data.append_array(_pcm(part))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = data.size() / 2
	return s


func _pcm(r: Dictionary) -> PackedByteArray:
	var n := int(float(r.get("dur", 0.1)) * RATE)
	var out := PackedByteArray()
	out.resize(n * 2)
	var ph := 0.0
	var f0: float = r.get("f0", 440.0)
	var f1: float = r.get("f1", f0)
	var vol: float = r.get("vol", 0.3)
	var nz: float = r.get("noise", 0.0)
	var wave: String = r.get("wave", "square")
	for i in n:
		var k: float = float(i) / maxf(n, 1)
		ph += lerp(f0, f1, k) / RATE
		var x := fmod(ph, 1.0)
		var v := 0.0
		match wave:
			"square": v = 1.0 if x < 0.5 else -1.0
			"sine": v = sin(x * TAU)
			"saw": v = x * 2.0 - 1.0
			"tri": v = 1.0 - 4.0 * abs(x - 0.5)
			"noise": v = randf() * 2.0 - 1.0
		if nz > 0.0:
			v = lerp(v, randf() * 2.0 - 1.0, nz)
		var env: float = minf(1.0, k * 40.0) * (1.0 - k)
		out.encode_s16(i * 2, int(clampf(v * vol * env, -1.0, 1.0) * 32767.0))
	return out
