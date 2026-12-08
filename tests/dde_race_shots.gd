extends SceneTree
## Gara di prova in pista col motore a dadi: la apre dal Dice Lab, gioca alcuni giri guidando la
## console come una persona (tocchi veri sulla finestra) e salva gli screenshot.
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tests/dde_race_shots.gd -- <prefisso> [giri]
var main
var pre := "gara"
var rounds := 3

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0: pre = a[0]
	if a.size() > 1: rounds = int(a[1])
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_run()

func wait(t: float) -> void:
	await create_timer(t).timeout

func shot(n: String) -> void:
	await process_frame
	await process_frame
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	root.get_texture().get_image().save_png("/tmp/shots/%s_%s.png" % [pre, n])

func press(p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = p
	e.global_position = p
	root.push_input(e)

func tap(p: Vector2) -> void:
	press(p, true)
	await process_frame
	press(p, false)
	await process_frame
	await process_frame

func until(ph: Array, secs := 40.0) -> bool:
	var t := 0.0
	while t < secs:
		if main.phase in ph:
			return true
		await wait(0.2)
		t += 0.2
	return false

func _run() -> void:
	await wait(1.5)
	main._home_chosen("dicelab")
	await wait(1.0)
	var lab: DiceLab = main.modal_root.find_children("*", "DiceLab", true, false)[0]
	await shot("0_lab")
	var rb: Button = lab._btn["race"]
	await tap(rb.global_position + rb.size * 0.5)
	await wait(1.5)
	print("gara DDE avviata: ", main.dde != null, " fase ", main.phase)
	if not await until(["slots"]):
		print("STTEST dde_race FALLITO: niente scelta della partenza (fase %s)" % main.phase); quit(1); return
	await shot("1_partenza")
	main._do_act({"k": "slot", "v": main.game.free_slots()[0]})
	var ok := true
	for r in rounds:
		var me1 = main._dde_me()
		if not await until(["dde", "over"], 60.0 if main.game.racing(me1) else 600.0):
			print("STTEST dde_race FALLITO: la console non si apre (fase %s)" % main.phase); quit(1); return
		if main.phase == "over":
			break
		print("giro %d: console aperta dopo %.0f s" % [main.game.round_n, Time.get_ticks_msec() / 1000.0])
		await wait(0.9)
		var c: DiceConsole = main.dde_console
		if r == 0:
			await shot("2_lancio")
		# la guida che sceglierebbe la CPU, ma messa con tocchi veri: dado, poi slot
		var me0 = main._dde_me()
		var vals := []
		for d in c.eng.zone("pool"):
			vals.append(mini(int(d["v"]), 5))
		var ch: Dictionary = main.dde.drive_plan(main.game, me0, vals, c.eng.motor(), c.eng.distribution())
		var first := true
		for x in ch.get("pend", []):
			for id in c.eng.preview(c.plan)["free"]:
				if DiceEngine.drive_value(int(c.eng.die(id)["v"])) == int(x["v"]):
					var v: DieView = c._views[id]
					await tap(v.global_position + v.size * 0.5)
					if r == 0 and first:
						await wait(0.3)
						await shot("3_dado_scelto")
					first = false
					await tap(c.global_position + (c._anch["drv:" + String(x["slot"])] as Rect2).get_center())
					break
		for k in c.eng.cfg()["g"]:
			for id in c.eng.preview(c.plan)["free"]:
				if c.why_not(id, {"t": "gad", "k": k}) == "":
					var v2: DieView = c._views[id]
					await tap(v2.global_position + v2.size * 0.5)
					await tap(c.global_position + (c._cards[k] as Rect2).get_center())
					break
		await wait(0.4)
		if r == 0 or r == 4:
			await shot("4_programmato" if r == 0 else "8_giro5_programmato")
		await tap(c._b_go.global_position + c._b_go.size * 0.5)
		if not await until(["dest", "anim", "ai", "energyAI", "over"], 30.0):
			print("STTEST dde_race FALLITO: dopo la conferma resta in fase %s" % main.phase); quit(1); return
		# quando tocca muovere: se c'è da scegliere l'arrivo, il primo senza danni
		var moved := false
		var t := 0.0
		while t < 90.0 and not moved:
			if main.phase == "dest":
				if r == 0:
					await wait(0.6)
					await shot("5_arrivo")
				var pick = main.outs[0]
				var bs := -INF
				for o in main.outs:
					var sc: float = main.game.ai_score(main.cur, main.game.mat_after(main.cur, main.pending), o, main.pending.size())
					if sc > bs:
						bs = sc
						pick = o
				main._submit_move(main.pending, pick)
				moved = true
			elif main.phase in ["dde", "over"] and t > 1.0:
				moved = true
			await wait(0.2)
			t += 0.2
		if r == 0:
			await wait(1.2)
			await shot("6_in_corsa")
			# dal secondo giro il tempo corre più svelto: la prova deve arrivare in fondo alla gara
			Engine.time_scale = 6.0
	await until(["dde", "over"], 600.0)
	Engine.time_scale = 1.0
	await wait(1.5)
	await shot("7_fine" if main.phase == "over" else "7_giro_%d" % main.game.round_n)
	var me = main._dde_me()
	var bad := ""
	for p in main.game.players:
		if main.dde.engine(p).check() != "":
			bad = main.dde.engine(p).check()
	print("giro %d, fase %s, casella %d, danni %d, guida %d/%d/%d, arrivata al giro %d, contabilità: '%s'" % [main.game.round_n, main.phase, me.cell, me.dents, me.L, me.R, me.B, me.finish_round, bad])
	print("STTEST dde_race %s" % ("OK" if ok and bad == "" and main.game.round_n > 1 else "FALLITO"))
	quit()
