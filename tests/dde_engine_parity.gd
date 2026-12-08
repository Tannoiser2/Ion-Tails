extends SceneTree
## Parità fra DiceEngine e il simulatore storico del passaggio di consegne (dde/dde_sim.gd, variante V2).
## È lo stesso banco di gara (piste vere, SledGame per movimento, gadget e CPU), ma i dadi passano
## da DiceEngine e la CPU da DiceRace, cioè dallo stesso codice che usa la gara di prova in pista.
## Con i dadi tirati dallo stesso generatore della gara, il risultato deve essere identico
## carattere per carattere al log storico dello stesso lotto.
##   godot --headless --path . -s res://tests/dde_engine_parity.gd -- <gare> <offset> [file del log storico]
const BUILDS = [
 ["Standard",1,1,0,1,["sn","mi","ms","sh","ho","sa","bo","st","df","nb"]],
 ["Sprinter",0,2,3,1,["bo","st","sa","sh","df","ra","cm"]],
 ["Tecnico",1,1,1,1,["st","df","sa","ho","sh","nb","ra"]],
 ["Predatore",0,1,0,2,["sn","mi","ms","em","sc","rf","ho","bl"]],
 ["Endurance",2,0,4,1,["sh","cm","ec","nb","an","ra","st"]],
 ["Agile",0,1,2,1,["bo","st","sa","df","ec","sc","bl","nb","an"]]
]
const TRACKS = ["nutcracker","bruce","riddler","hobbit","fanmade"]
var stats := {}
var gadgets := {}
var total_rounds := 0
var timeouts := 0
var no_finish := 0

func _init():
	var args := OS.get_cmdline_user_args()
	var ng := int(args[0]) if args.size()>0 else 100
	var offset := int(args[1]) if args.size()>1 else 40000
	var courses := []
	for path in TRACKS:
		var c := Course.new()
		if not c.load_file("res://data/courses/"+path+".json"):
			push_error(c.error); quit(1); return
		courses.append(c)
	for game_i in ng:
		var index := offset+game_i
		seed(index+10001)
		var g := SledGame.new()
		var c = courses[index%courses.size()]
		var ships := {}
		var ids := []
		for seat in 5:
			var id := (seat+index)%BUILDS.size()
			ids.append(id)
			var b=BUILDS[id]
			ships[str(seat)]={"name":b[0],"hull":b[1],"eng":b[2],"mt":b[3],"bat":b[4],"g":b[5]}
		g.setup(c,[true,true,true,true,true],index+10001,ships)
		var race := DiceRace.new()
		for p in g.players:
			var b=BUILDS[ids[p.id]]
			g.take_slot(p,(p.id+int(index/6))%5)
			race.add_player(p,{"hull":b[1],"eng":b[2],"mt":b[3],"bat":b[4],"g":b[5]},index,"V2",func(): return g.rng.randi_range(1,6))
			if not stats.has(b[0]): stats[b[0]]={"races":0,"wins":0,"finish":0,"wreck":0,"turns":0,"gadgets":0,"dry":0,"rolls":0}
			stats[b[0]].races+=1
		while not g.over:
			g.energy_round_start()
			for p in g.race_order():
				if not g.racing(p): continue
				var stat:Dictionary=stats[BUILDS[ids[p.id]][0]]
				stat.turns+=1
				var ev := race.roll(g,p)
				assert(ev["ok"])
				stat.rolls+=int(ev["n"])
				if int(ev["n"])<=1: stat.dry+=1
				var r := race.cpu_program(g,p)
				for k in r["gadgets"]:
					stat.gadgets+=1
					gadgets[k]=gadgets.get(k,0)+1
				assert(race.engine(p).check()=="", race.engine(p).check())
			g.apply_hooks()
			for p in g.race_order():
				if not g.racing(p):continue
				var mv := race.cpu_move(g,p)
				if mv.is_empty():continue
				race.apply_drive(g,p)
				assert(race.engine(p).mat()=={"L":p.L,"R":p.R,"B":p.B})
				for t in mv["o"].path:p.cell=t
				g.after_move(p,mv["o"])
				race.moved(g,p,mv["o"])
			g.apply_round_blasts()
			g.check_round_end()
		total_rounds+=g.round_n
		if g.round_n>=100:timeouts+=1
		var found:=false
		for r in g.results:
			var p=r.p
			var stat:Dictionary=stats[BUILDS[ids[p.id]][0]]
			if p.wrecked:stat.wreck+=1
			elif p.finish_round>0:
				stat.finish+=1
				if not found:stat.wins+=1;found=true
		if not found:no_finish+=1
	var out := JSON.stringify({"games":ng,"offset":offset,"variant":2,"rounds":total_rounds,"timeouts":timeouts,"no_finish":no_finish,"stats":stats,"gadgets":gadgets})
	print(out)
	if args.size()>2:
		var ref := ""
		for line in FileAccess.get_file_as_string(args[2]).split("\n"):
			if line.begins_with("{"): ref=line.strip_edges()
		print("STTEST dde_parity %s" % ("OK: identico al log storico" if ref==out else "DIVERSO dal log storico"))
		quit(0 if ref==out else 1)
		return
	quit()
