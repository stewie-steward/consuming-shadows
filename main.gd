extends Node
## The play hub opens a match with ?mp=<id> (program: --mp=<id>); --mp-robot=<seconds> lets it play itself.
## Start. Without options the game opens. For tests: --selftest=N, --coop=N, --play=input|demo, --shots=folder, --touch, --demo (asset sheet), --demo=scene, --theme=samurai|retro|retro2
const App := preload("res://view/app.gd")
const Net := preload("res://net/net.gd")
const Robot := preload("res://tests/robot.gd")
const Selftest := preload("res://tests/selftest.gd")
const Coop := preload("res://tests/coop.gd")


func _ready() -> void:
	var o := {}
	for a in OS.get_cmdline_user_args():
		o[a.get_slice("=", 0)] = a.get_slice("=", 1) if "=" in a else "1"
	if OS.has_feature("web"):                # the same options behind the address: ?selftest=1
		for a in str(JavaScriptBridge.eval("location.search")).trim_prefix("?").split("&", false):
			o["--" + a.get_slice("=", 0)] = a.get_slice("=", 1) if "=" in a else "1"
	if o.has("--selftest"):
		var ok := Selftest.run(maxi(1, int(o["--selftest"])))
		if not OS.has_feature("web"):
			get_tree().quit(0 if ok else 1)
		return
	if o.has("--coop"):
		get_tree().quit(0 if Coop.run(maxi(1, int(o["--coop"]))) else 1)
		return
	var app := App.new()
	app.demo = str(o.get("--demo", ""))
	app.demo_theme = str(o.get("--theme", ""))
	app.keep = not o.has("--play") and app.demo == ""
	app.match_id = Net.match_id()
	app.robot = float(o.get("--mp-robot", "0"))
	if app.robot > 0.0:
		app.keep = false
		Engine.max_fps = 60
	app.touch.enabled = o.has("--touch")
	app.touch.forced = app.touch.enabled
	add_child(app)
	if o.has("--play"):
		var r := Robot.new()
		r.app = app
		r.mode = o["--play"]
		r.shots = o.get("--shots", "")
		add_child(r)
	elif app.demo != "" and o.has("--shots"):   # a picture of the sheet or the scene, then end
		await get_tree().create_timer(1.5).timeout
		var name_ := "demo_%s_%s.png" % ["scene" if app.demo == "scene" else "sheet", app.cfg.v.theme]
		get_viewport().get_texture().get_image().save_png(str(o["--shots"]).path_join(name_))
		get_tree().quit()
