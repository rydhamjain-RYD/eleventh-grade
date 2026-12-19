extends Node
## Boot router. CLI (after `--`): --fight=<id> | --vs=a,b:c,d [--stage=x] | --scene=res://... | --step=N
## --e2e [--e2efrom=N --e2eto=M --e2esave --e2eshots=a,b:secs --e2etitle --e2ewatch=S]: unattended full campaign run.
## plus --ai (CPU plays team 0), --quit=SECONDS, --shot=SECONDS (saves shots/shot.png), --fresh, --allchem.

func _ready() -> void:
	var c: Dictionary = Game.cli
	if c.has("e2e") or c.has("e2eui"):  # unattended NEW GAME -> credits run, see scripts/story/e2e.gd
		add_child(load("res://scripts/story/e2e.gd").new())
	elif c.has("fight"):
		Game.mode = "free"
		Game.goto(Game.ARENA, {"fight": c["fight"]})
	elif c.has("vs"):
		Game.mode = "free"
		var sides: PackedStringArray = String(c["vs"]).split(":")
		var cfg := {"team0": Array(sides[0].split(",")), "team1": Array(sides[1].split(",")) if sides.size() > 1 else ["dummy", "dummy"]}
		if c.has("stage"):
			cfg["stage"] = c["stage"]
		if c.has("mob"):
			cfg["max_active1"] = int(c["mob"])
		Game.goto(Game.ARENA, {"config": cfg})
	elif c.has("scene"):
		Game.mode = "free"
		Game.goto(c["scene"], {})
	elif c.has("step"):
		Game.mode = "story"
		Game.state["step"] = int(c["step"])
		Game.run_step()
	elif OS.has_feature("web") or OS.has_feature("android"):  # browser / phone demo: only the tutorial + first story fight are packed, so loop those
		Game.mode = "free"
		_web_demo(0)
	elif ResourceLoader.exists(Game.TITLE):
		Game.goto(Game.TITLE)
	else:
		Game.mode = "free"
		Game.goto(Game.ARENA, {"config": {"team0": ["dummy", "dummy"], "team1": ["dummy", "dummy"]}})


func _web_demo(i: int) -> void:
	var order := ["tutorial", "act1_bunty"]
	Game.goto(Game.ARENA, {"fight": order[i % order.size()], "on_done": func(_won): _web_demo(i + 1)})
