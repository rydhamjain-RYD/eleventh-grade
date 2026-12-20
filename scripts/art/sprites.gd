extends RefCounted
## Static texture/meta cache for illustrated sprites. `const Sprites = preload("res://scripts/art/sprites.gd")`.
## PNGs are loaded at runtime (no editor import) with Image.load_from_file, edge-bled, mipmapped.
## Headless: frames get a shared 1x1 dummy texture (meta/anchors still real) so nothing is decoded.

const ROOT := "res://assets/chars/"
const FALLBACK := {
	"walk3": "walk1", "walk4": "walk2", "run": "walk1", "backdash": "jump", "block_low": "crouch", "hit_low": "hit_high",
	"dizzy": "hit_high", "launched": "hit_high", "getup": "crouch", "jab2": "jab", "sweep": "low", "heavy_wind": "crouch",
	"air_heavy": "air_light", "grab": "jab", "toss": "heavy", "super_wind": "sp1_wind", "super": "sp1", "super2": "super",
	"tagin": "air_heavy", "taunt": "idle", "win": "taunt", "lose": "crouch", "intro": "idle",
	"sp1_wind": "heavy_wind", "sp2_wind": "heavy_wind", "sp3_wind": "heavy_wind", "sp4_wind": "heavy_wind",
	"sp1": "heavy", "sp2": "heavy", "sp3": "heavy", "sp4": "heavy",
}
const BUST_MAP := {"angry": "shout", "shout": "shout", "hurt": "hurt", "ko": "hurt", "smug": "smug", "happy": "smug", "neutral": "neutral"}

static var _meta := {}      # id -> {"href","frames":{}}
static var _miss := {}      # id -> msec of last failed lookup (retry after 3 s so new art is picked up live)
static var _frames := {}    # "id/name" -> frame Dictionary
static var _sil := {}       # "id/name" -> Texture2D
static var _busts := {}     # "id/expr" -> Texture2D or null
static var _imgs := {}      # path -> Texture2D or null
static var _dummy: Texture2D = null
static var _pre := {}       # path -> {"id": task id, "r": decode result}: background decodes started by prefetch()
static var _use := {}       # image path -> msec of last use; character id -> msec of last use (for trim())


## Web builds read res:// straight out of the pack; desktop reads the loose file next to the project.
static func _abs(p: String) -> String:
	return p if OS.has_feature("web") or OS.has_feature("android") else ProjectSettings.globalize_path(p)


## Desktop: decode the loose file by extension. Web/Android: read the packed bytes and sniff the real format, so
## files can be shrunk to WebP (tools/webp_convert.gd) while keeping their .png name.
static func _load_img(p: String) -> Image:
	if not (OS.has_feature("web") or OS.has_feature("android")):
		return Image.load_from_file(ProjectSettings.globalize_path(p))
	var b := FileAccess.get_file_as_bytes(p)
	if b.size() < 12:
		return null
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if b[0] == 0x52 and b[1] == 0x49 and b[8] == 0x57:  # "RIFF....WEBP"
		err = img.load_webp_from_buffer(b)
	elif b[0] == 0x89:  # PNG signature
		err = img.load_png_from_buffer(b)
	elif b[0] == 0xFF:  # JPEG
		err = img.load_jpg_from_buffer(b)
	return img if err == OK else null


static func headless() -> bool:
	return DisplayServer.get_name() == "headless"


static func _dummy_tex() -> Texture2D:
	if _dummy == null:
		_dummy = ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	return _dummy


## Baked manifest (tools/bake_sprites.py): <group dir>/baked.json {"v":1,"files":{rel: mtime}}. A file counts as baked
## only while its mtime still matches, so freshly sliced art falls back to the (slow) runtime edge bleed.
static var _bk := {}        # group dir -> files Dictionary
static var _mu := Mutex.new()
static var _st := {}        # step -> usec summed over threads (perf probe)
static var _silq := {}      # key -> silhouette Image built off-thread, awaiting upload
static var _silk := {}      # id -> true once its background silhouette build was started
static var _silg: Array[int] = []  # running background silhouette group task ids
static var _jobs := {}      # async: key -> {"slot": Array, "gid": int, "items": Array, "next": int}


static func _tick(k: String, t0: int) -> void:
	_mu.lock()
	_st[k] = int(_st.get(k, 0)) + Time.get_ticks_usec() - t0
	_mu.unlock()


static func stats_ms() -> String:
	var o := []
	for k in _st:
		o.append("%s=%.1f" % [k, _st[k] / 1000.0])
	return " ".join(o)


static func is_baked(path: String) -> bool:
	var g := path.get_base_dir()
	if g.ends_with("/frames") or g.ends_with("/busts"):
		g = g.get_base_dir()
	if not _bk.has(g):
		var j = null
		if FileAccess.file_exists(g + "/baked.json"):
			j = JSON.parse_string(FileAccess.get_file_as_string(g + "/baked.json"))
		_bk[g] = j["files"] if j is Dictionary and j.get("files") is Dictionary else {}
	return int(_bk[g].get(path.substr(g.length() + 1), -1)) == int(FileAccess.get_modified_time(path))


## Opaque stages/rooms: tools/bake_sprites.py writes a sibling .jpg (decodes ~2x faster than PNG).
static func _src_path(path: String) -> String:
	if path.ends_with(".png"):
		var j := path.trim_suffix(".png") + ".jpg"
		if FileAccess.file_exists(j) and FileAccess.get_modified_time(j) >= FileAccess.get_modified_time(path):
			return j
	return path


## Thread-safe: decode + (edge bleed unless baked) + mipmaps. Returns {} on failure, else
## {"img","sil"(optional white-RGB copy, same alpha),"rect","front"(optional)}.
static func _prep(path: String, baked: bool, want_sil := false, want_front := false, sil_only := false) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var img := _load_img(_src_path(path))
	if OS.get_environment("EG_ASSETLOG") != "":
		print("ASSET ", _src_path(path))
	_tick("decode", t0)
	if img == null or img.is_empty():
		return {}
	var out := {}
	var opaque := img.get_format() == Image.FORMAT_RGB8
	if not opaque and img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	if not opaque and not baked:
		t0 = Time.get_ticks_usec()
		img.fix_alpha_edges()  # bleed edge colour into transparent texels: no dark/green halos under linear filtering
		_tick("alphafix", t0)
	if want_front:
		t0 = Time.get_ticks_usec()
		out["rect"] = img.get_used_rect()
		var best := 0.0
		var y0 := int(img.get_height() * 0.37)
		var y1 := int(img.get_height() * 0.43)
		for y in range(y0, y1 + 1):
			for x in range(img.get_width() - 1, -1, -2):
				if img.get_pixel(x, y).a > 0.5:
					best = maxf(best, x)
					break
		out["front"] = best
		_tick("front", t0)
	if want_sil:
		t0 = Time.get_ticks_usec()
		var w := img.get_width()
		var h := img.get_height()
		var white := Image.create(w, h, false, Image.FORMAT_RGBA8)
		white.fill(Color.WHITE)
		var sil := Image.create(w, h, false, Image.FORMAT_RGBA8)
		sil.blend_rect_mask(white, img, Rect2i(0, 0, w, h), Vector2i.ZERO)
		sil.convert(Image.FORMAT_LA8)  # L=255 + alpha: samples as white RGB, half the VRAM
		sil.generate_mipmaps()
		out["sil"] = sil
		_tick("sil", t0)
	if sil_only:
		return out
	t0 = Time.get_ticks_usec()
	img.generate_mipmaps()
	_tick("mips", t0)
	out["img"] = img
	return out


static func _tex(img: Image) -> Texture2D:
	var t0 := Time.get_ticks_usec()
	var t := ImageTexture.create_from_image(img)
	_tick("upload", t0)
	return t


static func _tex_from(path: String) -> Texture2D:
	if headless():
		return _dummy_tex() if FileAccess.file_exists(path) else null
	if not FileAccess.file_exists(path):
		return null
	var r := _prep(path, is_baked(path))
	return _tex(r["img"]) if not r.is_empty() else null


static func _meta_of(id: String) -> Dictionary:
	if _meta.has(id):
		return _meta[id]
	var now := Time.get_ticks_msec()
	if _miss.has(id) and now - int(_miss[id]) < 3000:
		return {}
	var p: String = ROOT + id + "/meta.json"
	if FileAccess.file_exists(p):
		var j = JSON.parse_string(FileAccess.get_file_as_string(p))
		if j is Dictionary and j.get("frames") is Dictionary and not j["frames"].is_empty():
			_meta[id] = j
			return j
	_miss[id] = now
	return {}


static func has_char(id: String) -> bool:
	return not _meta_of(id).is_empty()


static func frame_names(id: String) -> Array:
	return _meta_of(id).get("frames", {}).keys()


static func href(id: String) -> float:
	return float(_meta_of(id).get("href", 440))


## True when the character really has this frame (no fallback).
static func has_frame(id: String, name: String) -> bool:
	return _meta_of(id).get("frames", {}).has(name)


static func resolve(id: String, name: String) -> String:
	var fr: Dictionary = _meta_of(id).get("frames", {})
	var n := name
	for i in 8:
		if fr.has(n):
			return n
		if not FALLBACK.has(n):
			break
		n = FALLBACK[n]
	if fr.has("idle"):
		return "idle"
	return fr.keys()[0] if not fr.is_empty() else ""


## {"tex","w","h","ax","ay","hand","name","rect": Rect2i (opaque px), "front": Vector2 (forward-most px at 60% height)} or {}.
static func frame(id: String, name: String) -> Dictionary:
	var actual := resolve(id, name)
	if actual == "":
		return {}
	var key := id + "/" + actual
	_use[id] = Time.get_ticks_msec()
	if _frames.has(key):
		return _frames[key]
	var m: Dictionary = _meta_of(id)["frames"][actual]
	var path: String = ROOT + id + "/frames/" + actual + ".png"
	var w := int(m.get("w", 64))
	var h := int(m.get("h", 64))
	var d := {"w": w, "h": h, "ax": float(m.get("ax", w / 2.0)), "ay": float(m.get("ay", h)), "name": actual, "hand": null,
		"rect": Rect2i(0, 0, w, h), "front": Vector2(w, h * 0.4), "tex": null}
	var hd = m.get("hand")
	if hd is Array and hd.size() >= 2:
		d["hand"] = Vector2(float(hd[0]), float(hd[1]))
	if headless():
		d["tex"] = _dummy_tex()
	elif _wq.has(key):  # warm() already decoded it on a worker (waits only if that is still running)
		var wj: Dictionary = _wq[key]
		WorkerThreadPool.wait_for_task_completion(int(wj["task"]))
		_wq.erase(key)
		_install(d, wj["r"])
	else:
		_install(d, _prep(path, is_baked(path), false, true))
	_frames[key] = d
	return d


static var _wq := {}  # "id/frame" -> {"task", "r", "id", "name"}: single-frame background decodes started by warm()


## Decode one frame off the main thread (a main-thread decode is 4-10 ms = a dropped frame). frame() collects it.
static func warm(id: String, name: String) -> void:
	var actual := resolve(id, name)
	var key := id + "/" + actual
	if headless() or actual == "" or _frames.has(key) or _wq.has(key) or _jobs.has(id):
		return
	var path: String = ROOT + id + "/frames/" + actual + ".png"
	var w := {"r": {}, "id": id, "name": name}
	w["task"] = WorkerThreadPool.add_task(_job_warm.bind(w, path, is_baked(path)))
	_wq[key] = w
	_hook_drain()


static func _job_warm(w: Dictionary, path: String, baked: bool) -> void:
	var r := _prep(path, baked, false, true)
	_mu.lock()
	w["r"] = r
	_mu.unlock()


## Call once per frame: uploads ONE finished warm() decode, so the uploads are spread out too.
static func warm_pump() -> void:
	for key in _wq:
		if WorkerThreadPool.is_task_completed(int(_wq[key]["task"])):
			frame(str(_wq[key]["id"]), str(_wq[key]["name"]))
			return


static func _install(d: Dictionary, r: Dictionary) -> void:
	if r.is_empty():
		d["tex"] = _dummy_tex()
		return
	var img: Image = r["img"]
	d["w"] = img.get_width()
	d["h"] = img.get_height()
	d["rect"] = r["rect"]
	if float(r["front"]) > 0.0:
		d["front"] = Vector2(float(r["front"]), img.get_height() * 0.4)
	d["tex"] = _tex(img)


static func _frame_todo(id: String) -> Array:
	var todo := []
	for n in frame_names(id):
		if not _frames.has(id + "/" + n):
			todo.append(n)
	return todo


## Worker body: decode one frame (+silhouette) into slot[i].
static func _job(i: int, items: Array, slot: Array) -> void:
	var it: Array = items[i]
	var r := _prep(it[0], it[1], false, true)
	_mu.lock()
	slot[i] = r
	_mu.unlock()


## Background worker: build one silhouette Image into _silq (uploaded lazily by silhouette()).
static func _job_sil(i: int, items: Array) -> void:
	var it: Array = items[i]
	var r := _prep(it[1], it[2], true, false, true)
	if r.has("sil"):
		_mu.lock()
		_silq[it[0]] = r["sil"]
		_mu.unlock()


## Fire-and-forget: build every missing silhouette of `id` on low-priority workers.
static func _kick_sil(id: String) -> void:
	if _silk.has(id):
		return
	_silk[id] = true
	var items := []
	for n in frame_names(id):
		var p: String = ROOT + id + "/frames/" + n + ".png"
		if not _sil.has(id + "/" + n):
			items.append([id + "/" + n, p, is_baked(p)])
	if items.is_empty():
		return
	_silg.append(WorkerThreadPool.add_group_task(_job_sil.bind(items), items.size(), -1, false, "silhouettes " + id))
	var tr := Engine.get_main_loop() as SceneTree
	if tr != null and not tr.process_frame.is_connected(_reap):  # group tasks must be waited on to be freed
		tr.process_frame.connect(_reap)
	_hook_drain()


static func _reap() -> void:
	for g in _silg.duplicate():
		if WorkerThreadPool.is_group_task_completed(g):
			WorkerThreadPool.wait_for_group_task_completion(g)
			_silg.erase(g)


static func _drain() -> void:  # on quit: every worker task must finish before the process tears down
	for g in _silg:
		WorkerThreadPool.wait_for_group_task_completion(g)
	_silg.clear()
	for k in _jobs:
		var gid := int(_jobs[k].get("gid", -1))
		if gid >= 0:
			WorkerThreadPool.wait_for_group_task_completion(gid)
	_jobs.clear()
	for k in _pre:
		WorkerThreadPool.wait_for_task_completion(int(_pre[k]["id"]))
	_pre.clear()
	for k in _wq:
		WorkerThreadPool.wait_for_task_completion(int(_wq[k]["task"]))
	_wq.clear()


static var _drain_hooked := false


static func _hook_drain() -> void:
	if _drain_hooked:
		return
	var tr := Engine.get_main_loop() as SceneTree
	if tr != null:
		_drain_hooked = true
		tr.root.tree_exiting.connect(_drain)


## Decode every frame of `id` in parallel on the worker pool, upload on this thread. Blocks; use preload_async to stay responsive.
static func preload_char(id: String) -> void:
	var t0 := Time.get_ticks_msec()
	if not headless():
		var gid := _start(id)
		if gid >= 0:
			WorkerThreadPool.wait_for_group_task_completion(gid)
			_jobs[id]["gid"] = -1
		_pump(id, 1e9)
	else:
		for n in frame_names(id):
			frame(id, n)
	for e in ["neutral", "shout", "hurt", "smug"]:
		bust(id, e)
	if not headless():
		_kick_sil(id)
	if "--spritelog" in OS.get_cmdline_user_args():
		print("SPRITES preload_char(%s) t=%d ms took %d ms" % [id, Time.get_ticks_msec(), Time.get_ticks_msec() - t0])


static func _start(id: String) -> int:
	if _jobs.has(id):
		return int(_jobs[id]["gid"])
	var items := []
	var names := []
	for n in _frame_todo(id):
		var p: String = ROOT + id + "/frames/" + n + ".png"
		names.append(n)
		items.append([p, is_baked(p)])
	if items.is_empty():
		return -1
	var slot := []
	slot.resize(items.size())
	_hook_drain()
	var gid := WorkerThreadPool.add_group_task(_job.bind(items, slot), items.size(), -1, true, "sprites " + id)
	_jobs[id] = {"slot": slot, "gid": gid, "names": names, "next": 0}
	return gid


static func _gdone(j: Dictionary) -> bool:
	return int(j["gid"]) < 0 or WorkerThreadPool.is_group_task_completed(int(j["gid"]))


## Upload finished decodes for `id` (frames then silhouettes) within budget_ms. Returns true when nothing is left.
static func _pump(id: String, budget_ms: float) -> bool:
	if not _jobs.has(id):
		return true
	var j: Dictionary = _jobs[id]
	var t0 := Time.get_ticks_usec()
	while int(j["next"]) < (j["names"] as Array).size():
		if (Time.get_ticks_usec() - t0) / 1000.0 > budget_ms:
			return false
		var i: int = j["next"]
		var r = j["slot"][i]
		if r == null:
			if not _gdone(j):
				return false
			r = {}
		var n: String = j["names"][i]
		var key := id + "/" + n
		if not _frames.has(key):
			var m: Dictionary = _meta_of(id)["frames"][n]
			var w := int(m.get("w", 64))
			var h := int(m.get("h", 64))
			var d := {"w": w, "h": h, "ax": float(m.get("ax", w / 2.0)), "ay": float(m.get("ay", h)), "name": n, "hand": null,
				"rect": Rect2i(0, 0, w, h), "front": Vector2(w, h * 0.4), "tex": null}
			var hd = m.get("hand")
			if hd is Array and hd.size() >= 2:
				d["hand"] = Vector2(float(hd[0]), float(hd[1]))
			_install(d, r)
			_frames[key] = d
		j["slot"][i] = {}
		j["next"] = i + 1
	if int(j["gid"]) >= 0:
		WorkerThreadPool.wait_for_group_task_completion(int(j["gid"]))
	_jobs.erase(id)
	_kick_sil(id)
	return true


## Non-blocking preload of several characters. Call every frame (or from a loading screen); returns progress 0..1.
## Decoding runs on worker threads; texture uploads are spread over calls (<= ~4 ms each). 1.0 = all frames + busts ready.
static func preload_async(ids: Array) -> float:
	if headless():
		return 1.0
	var done := 0.0
	for id in ids:
		var sid := str(id)
		_start(sid)
		var bp: Array = ["neutral", "shout", "hurt", "smug"].map(func(e): return ROOT + sid + "/busts/" + e + ".png")
		for i in 4:  # 900 px portraits decode on workers too: four main-thread decodes were a 100-150 ms frame
			if not _busts.has(sid + "/" + ["neutral", "shout", "hurt", "smug"][i]):
				prefetch(bp[i])
		var fin := _pump(sid, 4.0)
		if fin and bp.any(pending):
			done += 0.95
		elif fin:
			for e in ["neutral", "shout", "hurt", "smug"]:
				bust(sid, e)
			done += 1.0
		else:
			var j: Dictionary = _jobs[sid]
			done += float(j["next"]) / maxf(1.0, (j["names"] as Array).size())
	return done / maxf(1.0, ids.size())


## White RGB, original alpha. Tint with the draw colour.
static func silhouette(id: String, name: String) -> Texture2D:
	var fr := frame(id, name)
	if fr.is_empty():
		return null
	var key := id + "/" + str(fr["name"])
	if _sil.has(key):
		return _sil[key]
	var t: Texture2D = _dummy_tex()
	if not headless():
		_mu.lock()
		var q = _silq.get(key)
		_silq.erase(key)
		_mu.unlock()
		if q == null:  # not built yet (never preloaded, or worker still busy): build now
			var p: String = ROOT + id + "/frames/" + str(fr["name"]) + ".png"
			q = _prep(p, is_baked(p), true, false, true).get("sil")
		if q != null:
			t = _tex(q)
	_sil[key] = t
	return t


static func bust(id: String, expr: String) -> Texture2D:
	var e: String = BUST_MAP.get(expr, "neutral") if expr != "" else "neutral"
	_use[id] = Time.get_ticks_msec()
	for cand in [e, "neutral"]:
		var key: String = id + "/" + cand
		if not _busts.has(key):
			_busts[key] = _tex_pre(ROOT + id + "/busts/" + cand + ".png")
		if _busts[key] != null:
			return _busts[key]
	return null


## Texture for `path`: from a finished prefetch(path) when there is one (upload only), else decoded here.
static func _tex_pre(path: String) -> Texture2D:
	var pf = _pre.get(path)
	if pf != null and not headless() and WorkerThreadPool.is_task_completed(pf["id"]):
		WorkerThreadPool.wait_for_task_completion(pf["id"])
		_pre.erase(path)
		return _tex(pf["r"]["img"]) if not pf["r"].is_empty() else null
	return _tex_from(path)


## Generic cached loader (stages, rooms, props, fx, ui). path may be res://... ; null when missing.
static func image(path: String) -> Texture2D:
	_use[path] = Time.get_ticks_msec()
	if _imgs.has(path):
		return _imgs[path]
	var t0 := Time.get_ticks_msec()
	var t: Texture2D = _tex_pre(path)
	if "--spritelog" in OS.get_cmdline_user_args():
		print("SPRITES image(%s) t=%d ms took %d ms" % [path.get_file(), Time.get_ticks_msec(), Time.get_ticks_msec() - t0])
	if t != null or not _imgs.has(path):
		_imgs[path] = t
	return t


## Cache for textures built elsewhere (paint.gd room panels) so trim() covers them. has_cached() first: null is a valid entry.
static func has_cached(key: String) -> bool:
	_use[key] = Time.get_ticks_msec()
	return _imgs.has(key)


static func cached(key: String) -> Texture2D:
	return _imgs.get(key)


static func put(key: String, t: Texture2D) -> Texture2D:
	_use[key] = Time.get_ticks_msec()
	_imgs[key] = t
	return t


static func _tex_mb(t: Texture2D, mul: float) -> float:
	return 0.0 if t == null else t.get_width() * t.get_height() * 4.0 * 1.33 * mul / 1048576.0


## Drop least-recently-used textures until the estimated VRAM is under budget_mb. Never touches anything used in the
## last 10 s, nor a character that is still decoding. Call between screens, never during a fight.
static func trim(budget_mb := 700.0) -> void:
	if headless():
		return
	var now := Time.get_ticks_msec()
	var chars := {}   # id -> MB
	var total := 0.0
	for k in _frames:
		var id: String = k.get_slice("/", 0)
		var mb := _tex_mb(_frames[k].get("tex"), 1.0)
		chars[id] = float(chars.get(id, 0.0)) + mb
	for k in _sil:
		var id: String = k.get_slice("/", 0)
		chars[id] = float(chars.get(id, 0.0)) + _tex_mb(_sil[k], 0.5)
	for k in _busts:
		var id: String = k.get_slice("/", 0)
		chars[id] = float(chars.get(id, 0.0)) + _tex_mb(_busts[k], 1.0)
	for id in chars:
		total += chars[id]
	for k in _imgs:
		total += _tex_mb(_imgs[k], 1.0)
	if total <= budget_mb:
		return
	var cands := []   # [last_use, key, is_char]
	for k in _imgs:
		cands.append([int(_use.get(k, 0)), k, false])
	if _silg.is_empty():
		for id in chars:
			if not _jobs.has(id):
				cands.append([int(_use.get(id, 0)), id, true])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	for c in cands:
		if total <= budget_mb or now - int(c[0]) < 10000:
			break
		if c[2]:
			var id: String = c[1]
			var pre := id + "/"
			for d in [_frames, _sil, _busts]:
				for k in d.keys():
					if k.begins_with(pre):
						d.erase(k)
			_mu.lock()
			for k in _silq.keys():
				if k.begins_with(pre):
					_silq.erase(k)
			_mu.unlock()
			_silk.erase(id)
			total -= float(chars[id])
		else:
			total -= _tex_mb(_imgs[c[1]], 1.0)
			_imgs.erase(c[1])


## True while a prefetch(path) decode is still running (image(path) would decode it again on the main thread).
static func pending(path: String) -> bool:
	return _pre.has(path) and not WorkerThreadPool.is_task_completed(_pre[path]["id"])


## Start decoding `path` on a worker so a later image(path) only uploads. No-op if cached/pending/headless.
static func prefetch(path: String) -> void:
	if headless() or _imgs.has(path) or _pre.has(path) or not FileAccess.file_exists(path):
		return
	var d := {"r": {}}
	var bk := is_baked(path)  # touches the static manifest cache: main thread only
	_hook_drain()
	d["id"] = WorkerThreadPool.add_task(func(): d["r"] = _prep(path, bk), false, "prefetch")
	_pre[path] = d

