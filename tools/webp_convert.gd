extends SceneTree
## Shrinks every PNG under <EG_STAGE>/assets to lossy WebP, in place, keeping the .png file name.
## The game's loader (Sprites._load_img) sniffs the real format from the bytes, so no path changes are needed.
## Run from a tiny throwaway project: godot --headless --path <tmp project> -s res://webp_convert.gd   (env EG_STAGE=<absolute stage dir>)
const QUALITY := 0.85
const SKIP_DIRS := ["touch"]  ## loaded by extension elsewhere
var n := 0
var before := 0
var after := 0
var big := 0


func _init() -> void:
	var stage := OS.get_environment("EG_STAGE")
	if stage == "":
		push_error("EG_STAGE not set")
		quit(1)
		return
	_walk(stage.path_join("assets"))
	print("WEBP files=%d before=%.1fMB after=%.1fMB over1024px=%d" % [n, before / 1048576.0, after / 1048576.0, big])
	quit()


func _walk(dir: String) -> void:
	for d in DirAccess.get_directories_at(dir):
		if d in SKIP_DIRS:
			continue
		_walk(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		if not f.to_lower().ends_with(".png"):
			continue
		var p := dir.path_join(f)
		var img := Image.load_from_file(p)
		if img == null or img.is_empty():
			continue
		var fa := FileAccess.open(p, FileAccess.READ)
		var sz := fa.get_length()
		fa.close()
		if maxi(img.get_width(), img.get_height()) > 1024:
			big += 1
		if img.get_format() != Image.FORMAT_RGBA8 and img.get_format() != Image.FORMAT_RGB8:
			img.convert(Image.FORMAT_RGBA8)
		if img.save_webp(p, true, QUALITY) == OK:
			var fb := FileAccess.open(p, FileAccess.READ)
			var nsz := fb.get_length()
			fb.close()
			n += 1
			before += sz
			after += nsz
