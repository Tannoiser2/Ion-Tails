extends SceneTree
## Parità fra DiceEngine e il simulatore storico del passaggio di consegne (dde/dde_sim.gd, variante V2).
## È lo stesso banco di gara (piste vere, SledGame per movimento, gadget e CPU), ma tutta la
## contabilità dei dadi passa da DiceEngine: lancio, ricarica, accumulo, limiti, conferma.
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

## Scelta della guida della CPU: copiata dal simulatore storico.
func plan(g: SledGame, p, dice: Array, motor: int, limit: int) -> Dictionary:
	var best := {}
	var score := -INF
	var seen := {}
	var candidates := [[]]
	for i in dice.size():
		for s in ["L","R","B"]:
			candidates.append([{"slot":s,"v":dice[i]}])
		if limit < 2: continue
		for j in range(i+1,dice.size()):
			if dice[i] == dice[j] or (motor == 1 and abs(dice[i]-dice[j])==1):
				for pair in [["L","R"],["L","B"],["R","B"]]:
					if dice[i] != dice[j] and pair != ["L","R"]: continue
					candidates.append([{"slot":pair[0],"v":dice[i]},{"slot":pair[1],"v":dice[j]}])
					if dice[i]!=dice[j]: candidates.append([{"slot":pair[1],"v":dice[i]},{"slot":pair[0],"v":dice[j]}])
			if limit>=3 and dice[i]==dice[j] and dice.count(dice[i])>=3:
				candidates.append([{"slot":"L","v":dice[i]},{"slot":"R","v":dice[i]},{"slot":"B","v":dice[i]}])
	for pend in candidates:
		var key := str(pend)
		if seen.has(key): continue
		seen[key]=true
		var m := g.mat_after(p,pend)
		for o in g.compute_outs(p,m):
			var sc := g.ai_score(p,m,o,pend.size())
			if sc>score:
				score=sc
				best={"pend":pend,"m":m,"o":o}
	return best

## Primo dado libero del lancio con quel valore (-1 se non c'è).
func free_die(e: DiceEngine, pl: Dictionary, v: int) -> int:
	for id in e.preview(pl)["free"]:
		if int(e.die(id)["v"]) == v:
			return id
	return -1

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
		var engines := {}
		var skip := {}
		for p in g.players:
			var b=BUILDS[ids[p.id]]
			p.mounted=b[5]
			p.motor=0
			p.smart=false
			g.take_slot(p,(p.id+int(index/6))%5)
			var e := DiceEngine.new({"hull":b[1],"eng":b[2],"mt":b[3],"bat":b[4],"g":b[5]}, index, "V2")
			e.roller = func(): return g.rng.randi_range(1,6)
			engines[p.id]=e
			skip[p.id]=false
			if not stats.has(b[0]): stats[b[0]]={"races":0,"wins":0,"finish":0,"wreck":0,"turns":0,"gadgets":0,"dry":0,"rolls":0}
			stats[b[0]].races+=1
		while not g.over:
			g.energy_round_start()
			var plans := {}
			for p in g.race_order():
				if not g.racing(p): continue
				var b=BUILDS[ids[p.id]]
				var stat:Dictionary=stats[b[0]]
				stat.turns+=1
				var e:DiceEngine=engines[p.id]
				e.set_damage_half(p.dents*2)
				e.set_penalty(skip[p.id])
				skip[p.id]=false
				var ev := e.begin_turn(g.round_n)
				assert(ev["ok"])
				stat.rolls+=int(ev["n"])
				if int(ev["n"])<=1: stat.dry+=1
				var drive := []
				for d in e.zone("pool"): drive.append(mini(int(d["v"]),5))
				var ch=plan(g,p,drive,b[3],e.distribution())
				var pl := DiceEngine.empty_plan()
				if ch.is_empty():
					assert(e.commit(pl)["ok"]); e.end_turn()
					continue
				plans[p.id]=ch.pend
				for x in ch.pend:
					var id := free_die(e,pl,int(x.v))
					if id<0 and int(x.v)==5: id=free_die(e,pl,6)
					var r := e.plan_add(pl,id,{"t":"drv","s":x.slot})
					assert(r["ok"], r["error"])
					pl=r["plan"]
				var slots:int=e.distribution()-ch.pend.size()
				p.energy=3
				var request:Dictionary=g.ai_alloc(p)
				var a:Dictionary={}
				for k in request:
					if not DiceCatalog.GADGETS.has(k):continue
					var gate:Array=DiceCatalog.GADGETS[k]["f"]
					var lv:int=min(int(request[k]),slots)
					lv=min(lv,int(DiceCatalog.GADGETS[k]["max"]))
					var selected:Array=[]
					for id in e.preview(pl)["free"]:
						if gate.has(int(e.die(id)["v"])):selected.append(id)
					lv=min(lv,selected.size())
					if lv<=0:continue
					a[k]=lv
					if k=="sn":a.snt=request.get("snt",-1)
					for j in lv:
						var r := e.plan_add(pl,selected[j],{"t":"gad","k":k})
						assert(r["ok"], r["error"])
						pl=r["plan"]
					slots-=lv
					stat.gadgets+=1
					gadgets[k]=gadgets.get(k,0)+1
				p.energy=99
				g.apply_alloc(p,a)
				# conserva il dado più alto rimasto (due con la batteria grande)
				for n in e.store_limit():
					var top := -1
					for id in e.preview(pl)["free"]:
						if top<0 or int(e.die(id)["v"])>int(e.die(top)["v"]): top=id
					if top<0: break
					var r := e.plan_add(pl,top,{"t":"sto"})
					assert(r["ok"], r["error"])
					pl=r["plan"]
				var cm := e.commit(pl)
				assert(cm["ok"], str(cm.get("errors",[])))
				e.end_turn()
				assert(e.check()=="", e.check())
			g.apply_hooks()
			for p in g.race_order():
				if not g.racing(p):continue
				var pend:Array=plans.get(p.id,[])
				var m:=g.mat_after(p,pend)
				var best:Dictionary={}
				var score := -INF
				for o in g.compute_outs(p,m):
					var sc:=g.ai_score(p,m,o,pend.size())
					if sc>score:score=sc;best=o
				if best.is_empty():continue
				p.L=m.L;p.R=m.R;p.B=m.B
				# la guida della gara e quella del motore devono coincidere
				assert(engines[p.id].mat()=={"L":p.L,"R":p.R,"B":p.B})
				p.hand=[];p.deck=[];p.discard=[];p.used=[]
				for t in best.path:p.cell=t
				g.after_move(p,best)
				skip[p.id]=best.crash=="sled" or c.crevasse.has(best.end) or c.huts.has(best.end)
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
