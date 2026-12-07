extends SceneTree
# Independent headless harness. Copy into tests/ of a disposable checkout.
const BUILDS = [
 ["Standard",1,1,0,1,["sn","mi","ms","sh","ra","cm","bo","st","df"]],
 ["Sprinter",0,2,3,1,["bo","st","sa","sh","df","ra","cm"]],
 ["Tecnico",1,1,1,1,["st","df","sa","ho","sh","nb","ra"]],
 ["Predatore",0,1,0,2,["sn","mi","ms","em","sc","rf","ho","bl"]],
 ["Endurance",2,0,4,1,["sh","cm","ec","nb","an","ra","st"]],
 ["Agile",0,1,2,1,["bo","st","sa","df","ec","sc","bl","nb","an"]]
]
const TRACKS = ["nutcracker","bruce","riddler","hobbit","fanmade"]
# Low tier: one die satisfying gate; level 2: two qualifying dice; level 3: three.
const GATES = {"sn":[4,5,6],"mi":[1,2,3],"ms":[4,5,6],"em":[2,4,6],"sc":[1,2,3],"rf":[3,4,5,6],"sh":[1,2,3,4,5,6],"ra":[2,4,6],"cm":[1,3,5],"ec":[1,6],"nb":[1,2,3],"an":[2,4,6],"bo":[5,6],"ho":[3,4,5,6],"bl":[2,3,4],"st":[1,2,3],"sa":[4,5,6],"df":[1,2,3]}
const CDS = {"sn":2,"mi":1,"ms":2,"em":2,"sc":1,"rf":2,"sh":1,"ra":0,"cm":1,"ec":1,"nb":2,"an":1,"bo":1,"ho":2,"bl":2,"st":0,"sa":1,"df":0}
var stats := {}
var gadgets := {}
var total_rounds := 0
var timeouts := 0
var no_finish := 0
var profiles := {}
func plan(g:SledGame,p, dice:Array, motor:int, limit:int) -> Dictionary:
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
func _init():
 var args := OS.get_cmdline_user_args()
 var ng := int(args[0]) if args.size()>0 else 100
 var offset := int(args[1]) if args.size()>1 else 0
 var variant := int(args[2]) if args.size()>2 else 0
 var builds=BUILDS.duplicate(true)
 if variant>=2: builds[0][5]=["sn","mi","ms","sh","ho","sa","bo","st","df","nb"]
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
   var id := (seat+index)%builds.size()
   ids.append(id)
   var b=builds[id]
   ships[str(seat)]={"name":b[0],"hull":b[1],"eng":b[2],"mt":b[3],"bat":b[4],"g":b[5]}
  g.setup(c,[true,true,true,true,true],index+10001,ships)
  var states := {}
  for p in g.players:
   var id:int=ids[p.id]
   var b=builds[id]
   p.mounted=b[5]
   # DDE changes motor rules, no legacy speed bonus, stable or agile effect.
   p.motor=0
   p.smart=false
   g.take_slot(p,(p.id+int(index/6))%5)
   states[p.id]={"cool":[],"stored":[],"skip":false}
   if not stats.has(b[0]): stats[b[0]]={"races":0,"wins":0,"finish":0,"wreck":0,"turns":0,"gadgets":0,"dry":0,"rolls":0}
   stats[b[0]].races+=1
  while not g.over:
   g.energy_round_start()
   var plans := {}
   for p in g.race_order():
    if not g.racing(p): continue
    var b=builds[ids[p.id]]
    var stat:Dictionary=stats[b[0]]
    stat.turns+=1
    var st:Dictionary=states[p.id]
    var cool:Array=st.cool
    for i in range(cool.size()-1,-1,-1):
     if cool[i]<=g.round_n: cool.remove_at(i)
    if b[3]==4 and not cool.is_empty(): cool.pop_front()
    var capacity:int=[8,9,11][b[4]]
    var gen:int=[4,5,6][b[2]]
    var limit:int=[3,4,5][b[2]]
    if variant>=1 and b[2]==2: gen=6
    if variant>=1 and b[3]==3: gen+=1
    if variant==0 and b[3]==3: gen+=1
    var dice:Array=st.stored.duplicate()
    st.stored=[]
    var n:int=max(0,min(gen-p.dents-int(st.skip),capacity-3-cool.size()-dice.size()))
    for j in n: dice.append(g.rng.randi_range(1,6))
    stat.rolls+=n
    if n<=1: stat.dry+=1
    st.skip=false
    # Six is a pulse: may power gadget or convert to five for drive.
    if b[3]==2 and not dice.is_empty():
     var min_i=dice.find(dice.min())
     dice[min_i]=min(6,dice[min_i]+1)
    var drive=dice.map(func(v):return mini(v,5))
    var ch=plan(g,p,drive,b[3],limit)
    if ch.is_empty(): continue
    plans[p.id]=ch.pend
    for x in ch.pend:
     var i=dice.find(x.v)
     if i<0 and x.v==5:i=dice.find(6)
     assert(i>=0)
     dice.remove_at(i)
    var slots:int=limit-ch.pend.size()
    p.energy=3
    var request:Dictionary=g.ai_alloc(p)
    var a:Dictionary={}
    for k in request:
     if not GATES.has(k):continue
     var lv:int=min(int(request[k]),slots)
     if variant>=1 and k in ["ho","bl"]:lv=min(lv,1)
     var selected:Array=[]
     for v in dice:
      if GATES[k].has(v) and (variant==0 or k!="ho" or v>=5) and (variant==0 or k!="bl" or v==2):selected.append(v)
     lv=min(lv,selected.size())
     if lv<=0:continue
     a[k]=lv
     if k=="sn":a.snt=request.get("snt",-1)
     for j in lv:
      dice.erase(selected[j])
      if CDS[k]>0:cool.append(g.round_n+CDS[k]+1+(1 if variant>=1 and k in ["ho","bl"] else 0))
     slots-=lv
     stat.gadgets+=1
     gadgets[k]=gadgets.get(k,0)+1
    p.energy=99
    g.apply_alloc(p,a)
    # Keep a useful high die, capacity 1 or 2. Not an assignment.
    if not dice.is_empty():st.stored=[dice.max()]
    if b[4]==2 and dice.size()>1:
     dice.erase(dice.max());st.stored.append(dice.max())
    assert(cool.size()+st.stored.size()+3<=capacity)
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
    p.hand=[];p.deck=[];p.discard=[];p.used=[]
    for t in best.path:p.cell=t
    g.after_move(p,best)
    states[p.id].skip=best.crash=="sled" or c.crevasse.has(best.end) or c.huts.has(best.end)
   g.apply_round_blasts()
   g.check_round_end()
  total_rounds+=g.round_n
  if g.round_n>=100:timeouts+=1
  var found:=false
  for r in g.results:
   var p=r.p
   var stat:Dictionary=stats[builds[ids[p.id]][0]]
   if p.wrecked:stat.wreck+=1
   elif p.finish_round>0:
    stat.finish+=1
    if not found:stat.wins+=1;found=true
  if not found:no_finish+=1
 print(JSON.stringify({"games":ng,"offset":offset,"variant":variant,"rounds":total_rounds,"timeouts":timeouts,"no_finish":no_finish,"stats":stats,"gadgets":gadgets}))
 quit()
