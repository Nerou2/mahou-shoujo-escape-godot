extends SceneTree

const Catalog := preload("res://items/catalog.gd")
const Terms := preload("res://factory/terms.gd")
const Loot := preload("res://factory_loot.gd")
var failures:=0

func check(ok:bool, why:String)->void:
	if not ok:
		push_error(why)
		failures+=1

const Alert := preload("res://factory/alert_rules.gd")

func check_opening() -> void:
	var rules:=Alert.new()
	var body:=Alert.Body.new()
	var order:={"sleeve":1,"repeat":1,"suit":1,"padlocks":3}
	rules.opening(body,order,12)
	check(body.binding_at(&"suit").suit_locks==3,"lock both zippers as one garment")
	body.binding_at(&"suit").set_locked_at(&"suit",false)
	rules.order=order
	var roll:=RandomNumberGenerator.new()
	roll.seed=122
	rules.finish_order(body,roll)
	check(body.binding_at(&"suit").suit_locks==3,"restore only missing zipper lock")
	rules.value=90
	rules.finish_order(body,roll)
	var sleeve:=body.binding_at(&"armbinder")
	check(sleeve.kind==Alert.Binding.Kind.REINFORCED_ARMBINDER and sleeve.has_lock,"recapture upgrades sleeve")
	body.remove_binding(&"armbinder_upper_band")
	rules.finish_order(body,roll)
	check(body.is_worn(&"armbinder_upper_band") and body.is_worn(&"suit"),"reissue missing band under suit")
	body.free()
	body=Alert.Body.new()
	body.primary_family=Alert.Binding.Family.ROPE
	body.equip_binding(&"mouth",Alert.Binding.Kind.HARNESS_GAG)
	body.equip_binding(Alert.Binding.MUZZLE)
	body.equip_binding(&"neck",Alert.Binding.Kind.BELL_COLLAR)
	body.equip_binding(&"sole")
	var muzzle:=body.binding_at(Alert.Binding.MUZZLE)
	var collar:=body.binding_at(&"neck")
	var sole:=body.binding_at(&"sole")
	rules.order={"heels":1,"repeat":1,"harness":1}
	rules.value=20
	rules.apply_uniform(body,roll,true)
	rules.finish_order(body,roll)
	check(muzzle!=null and body.binding_at(Alert.Binding.MUZZLE)==muzzle,"custody: optional harness keeps its muzzle")
	check(sole!=null and body.binding_at(&"sole")==sole and body.wearing_heels,"custody: low alert shoes keep existing sole layer")
	rules.value=40
	rules.apply_uniform(body,roll,true)
	rules.finish_order(body,roll)
	var shoes:=body.binding_at(&"footwear")
	check(shoes.level==3 and shoes.has_lock and body.binding_at(&"sole")==sole,"custody: reissue upgraded heels without stripping sole rope")
	rules.value=76
	rules.finish_order(body,roll,true)
	check(body.binding_at(&"footwear").level==4 and body.binding_at(&"sole")==sole,"custody: interrupted fitting reissues pending heels")
	rules.order={}
	rules.apply_uniform(body,roll,true)
	check(collar!=null and body.binding_at(&"neck")==collar and body.binding_at(Alert.Binding.MUZZLE)==muzzle,"custody: regular recapture preserves head layers")
	body.free()
	for step in range(0,101,10):
		rules.value=step
		var choice:={"mask":1,"finger":1,"harness":1,"heels":1,"sleeve":2,"extra":3,"suit":2,"shackles":1}
		rules.prune(choice)
		check(not choice.has("shackles") and choice.has("mask")== (step<70) and choice.has("harness")== (step<40) and choice.has("sleeve")== (step<90) and choice.get("suit")==2,"equipment pool gate")
		check(rules.unavailable("suit",1,choice).is_empty()==(step<100),"type I is redundant only at full alert")
		for run_seed in 12:
			body=Alert.Body.new()
			body.primary_family=Alert.Binding.Family.ROPE if run_seed&1 else Alert.Binding.Family.LEATHER
			rules.opening(body,choice,run_seed)
			check(body.sealed_suit,"explicit type II at every alert")
			for pair in [["mask",&"eyes"],["finger",&"fingers"],["sleeve",&"armbinder"],["heels",&"footwear"],["harness",&"mouth"],["suit",&"suit"]]:
				check(not choice.has(pair[0]) or body.is_worn(pair[1]),"issue "+pair[0])
			body.free()

func check_recapture() -> void:
	const Kind := Alert.Binding.Kind
	var rules:=Alert.new()
	var roll:=RandomNumberGenerator.new()
	for points in [10,20,40,70,90,100]:
		rules.value=points
		for i in 12:
			roll.seed=i
			var body:=Alert.Body.new()
			body.primary_family=Alert.Binding.Family.LEATHER
			var kind: int=[Kind.MOUTH_PLUG,Kind.OPENER,Kind.HARNESS_GAG,Kind.BALL_GAG][i%4]
			body.equip_binding(&"mouth",kind,i%4>=2,true)
			var core:=body.binding_at(Alert.Binding.PLUG_CORE)
			if core: core.durability=21
			body.equip_binding(&"ankle",Kind.LEATHER_ANKLE_CUFFS)
			var cuffs:=body.binding_at(&"ankle")
			body.equip_binding(&"wrist",Kind.HANDCUFFS)
			var wrist:=body.binding_at(&"wrist")
			body.equip_binding(&"fingers",Kind.FINGER_CUFFS)
			var finger:=body.binding_at(&"fingers")
			body.equip_binding(&"below_knee",Kind.BELT,false,true)
			body.equip_binding(&"neck",Kind.COLLAR)
			var neck:=body.binding_at(&"neck")
			neck.charm=Alert.Binding.Charm.GUARD
			neck.charm_elapsed=3.0
			body.equip_binding(&"nipples",Kind.BELL_RING)
			var bell:=body.binding_at(&"nipples")
			rules.order={"repeat":1,"harness":1} if i>=8 else {}
			var queue:=rules.uniform_slots(body,roll,true)
			for point in bytes_to_var(var_to_bytes(queue)): rules.fit_uniform_piece(body,point,roll,true)
			rules.finish_order(body,roll)
			var gag:=body.binding_at(&"mouth")
			check(gag.has_lock and body.binding_at(&"below_knee").has_lock,"custody: existing locks survive a refit")
			if kind==Kind.MOUTH_PLUG:
				check(gag.kind==kind and core!=null and body.binding_at(Alert.Binding.PLUG_CORE)==core and core.durability==21,"custody: retain plug and used core")
			elif kind==Kind.OPENER:
				check(gag.kind==kind,"custody: preserve opener")
			else:
				check(gag.dildo_gag and (gag.kind==Kind.HARNESS_GAG or (kind==Kind.BALL_GAG and points<40 and rules.order.is_empty())),"custody: preserve gag variant during upgrade")
			check(cuffs!=null and body.binding_at(&"ankle")==cuffs and cuffs.has_lock,"custody: no random replacement of leather ankle cuffs")
			check(wrist!=null and finger!=null and body.binding_at(&"wrist")==wrist and body.binding_at(&"fingers")==finger,"custody: keep hand and finger cuffs under sleeve")
			if points >= 90:
				check(body.binding_at(&"neck").kind==Kind.SHOCK_COLLAR,"custody: replace even enchanted leather at 90")
			else:
				check(body.binding_at(&"neck")==neck and neck.charm_elapsed==3.0 and neck.charm==Alert.Binding.Charm.GUARD,"custody: keep collar enchantment")
			check(bell!=null and body.binding_at(&"nipples")==bell,"custody: preserve bell ring")
			if points>=70:
				check(body.binding_at(&"armbinder").kind==(Kind.ARMBINDER if points<90 else Kind.REINFORCED_ARMBINDER),"custody: choose a compatible sleeve")
			body.free()

	for points in [70,90]:
		rules.value=points
		for i in 12:
			var body:=Alert.Body.new()
			body.primary_family=Alert.Binding.Family.LEATHER
			roll.seed=i
			rules.order={"repeat":1,"finger":1}
			rules.apply_uniform(body,roll,true)
			rules.finish_order(body,roll)
			var finger:=body.binding_at(&"fingers")
			check(finger!=null and finger.kind==Kind.FINGER_CUFFS,"custody: hand tape and sleeve do not block ordered finger cuffs")
			body.free()

	var retained:=Alert.Body.new()
	retained.primary_family=Alert.Binding.Family.LEATHER
	retained.equip_binding(&"wrist",Kind.HANDCUFFS)
	rules.order={}
	rules.value=90
	rules.fit_uniform_piece(retained,&"armbinder",roll)
	check(retained.is_worn(&"wrist") and retained.unlock(&"armbinder"),"custody: legacy queue keeps inner cuffs")
	check(retained.unlock(&"armbinder_wrist_band"),"custody: unlock just the wrist band")
	rules.value=30
	rules.order={"sleeve":2,"repeat":1}
	rules.finish_order(retained,roll)
	check(retained.binding_at(&"shoulder_left").has_lock and retained.binding_at(&"armbinder_upper_band").has_lock and not retained.binding_at(&"armbinder_wrist_band").has_lock,"custody: preserve independent strap locks")
	retained.free()

	var rope:=Alert.Body.new()
	rope.primary_family=Alert.Binding.Family.ROPE
	rules.order={}
	rules.value=70
	rules.apply_uniform(rope,roll,true)
	check(rope.binding_at(&"armbinder").kind==Kind.ARMBINDER,"custody: ordinary sleeve at 70")
	var shoulder:=rope.binding_at(Alert.Upper.INNER_SHOULDERS[&"shoulder_left"])
	rules.value=90
	rules.apply_uniform(rope,roll,true)
	check(rope.binding_at(&"armbinder").trait_of("sleeve") >= 2 and rope.binding_at(&"armbinder").reinforcements.size()==2,"custody: automatic sleeve upgrade at 90")
	check(shoulder!=null and rope.binding_at(Alert.Upper.INNER_SHOULDERS[&"shoulder_left"])==shoulder,"custody: automatic upgrade keeps inner rope")
	rope.free()

func _initialize()->void:
	preload("res://factory/display_options.gd").shock_collar_enabled = true
	check_opening()
	check_recapture()
	var choice_mark:={"mark":2,"permanent_mark":1}
	Alert.new().prune(choice_mark)
	check(choice_mark=={"permanent_mark":1},"permanent mark replaces trap extension")
	Terms.install(choice_mark)
	var pleasure:=preload("res://player/pleasure.gd").new()
	check(pleasure.marked and Terms.danger==5,"permanent mark at start")
	pleasure.apply_mark(900.0)
	pleasure.gain(10.0)
	check(pleasure.value==15.0 and pleasure.mark_left==0.0,"permanent mark does not stack")
	pleasure.advance(3600.0)
	Terms.install(choice_mark.duplicate())
	pleasure.gain(10.0)
	check(pleasure.marked and pleasure.value==15.0,"permanent mark after elapsed time and terms restore")
	Terms.install()
	check(not pleasure.marked,"permanent mark cleared next run")
	pleasure.apply_mark()
	pleasure.advance(600.0)
	check(not pleasure.marked,"normal mark still expires")
	var selected:={}
	for key in Terms.RULES:
		var rule:Array=Terms.RULES[key]
		for i in rule[3].size():
			var choice:={}
			choice[key]=i+1
			Terms.install(choice)
			check(Terms.valid(choice) and Terms.danger==float(rule[3][i][1]),"points "+key)
			if key!=Terms.K9Terms.KEY:
				var previous := float(rule[3][i-1][1]) if i else 0.0
				check(Terms.danger>previous and fmod(Terms.danger,0.5)==0,"increasing half points "+key)
			check(not Terms.description(key,i+1).contains("%s"),"copy "+key)
			if rule[3][i][0].ends_with("%"):
				check(is_equal_approx(Terms.factor(key),float(rule[3][i][0].trim_suffix("%"))*.01),"factor "+key)
		selected[key]=rule[3].size()
	check(not Terms.valid(selected),"K9 rejects conflicting sleeve and suit")
	var compatible := selected.duplicate()
	for key in Terms.K9Terms.CONFLICTS: compatible.erase(key)
	check(Terms.valid(compatible),"all compatible K9 clauses")
	selected.erase(Terms.K9Terms.KEY)
	check(Terms.valid(selected),"all base clause levels structurally valid")
	check(not Terms.valid({"rest":6}) and not Terms.valid({"unknown":1}),"invalid terms")
	Terms.install(selected)
	check(Terms.danger==Terms.points(selected) and Terms.danger>20,"all danger counts")
	check(Terms.danger==187 and Terms.factor("search")==30,"sum of clause maxima before exclusions")
	var start := Terms.effective(Terms.alert_points(80),true)
	var near := start+Terms.points({"tamper":1})
	var at_cap := near+Terms.points({"retighten":1})
	check(start==99 and Terms.alert_points(69)==37 and Terms.alert_points(70)==54 and Terms.alert_points(90)==70 and Terms.alert_points(100)==81,"opening danger thresholds")
	check(Terms.score_text(near)=="99.5" and Terms.score_text(at_cap)=="100","fractional and whole danger labels")
	check(Terms.quality_step(near)==19 and Terms.quality_step(at_cap)==20,"half points combine before loot steps")
	check(Loot.rates(1,false,0,false,near)!=Loot.rates(1,false,0,false,at_cap),"half step must not unlock maximum odds")
	for pair in [[-1,0],[0,0],[4,0],[5,1],[19,3],[20,4],[49,9],[50,10],[99,19],[100,20],[120,20]]:
		check(Terms.quality_step(pair[0])==pair[1],"danger steps %d"%pair[0])
	for raw in [0,3,39,40,41,100,191]:
		check(Terms.effective(raw,true)==raw+40 and Terms.effective(raw,false)==raw,"flat hardcore danger %d"%raw)
	check(Catalog.ODDS==[[72,19,9],[60,25,15],[50,30,20]],"tier base quality")
	check(Loot.rates(1,false,0,true,3)==Vector2i(2740,1660),"hardcore points before rounding")
	check(Loot.rates(1,false,0,false,50)==Vector2i(2950,1850),"first tier at halfway")
	check(Loot.rates(2,false,0,false,50)==Vector2i(3250,2750),"second tier at halfway")
	check(Loot.rates(3,false,0,false,50)==Vector2i(3500,3500),"third tier at halfway")
	for tier in range(1,4):
		for luck in [false,true]:
			var full := Vector2i(4000,[2800,4000,5000][tier-1])
			if luck: full += Vector2i(-250,500)
			for alert in [0,40,100]:
				var previous := Vector2i.ZERO
				for d in range(101):
					var odds := Loot.rates(tier,luck,alert,false,d)
					if luck:
						check(odds-Loot.rates(tier,false,alert,false,d)==Vector2i(-250,500),"luck transfers half the bonus from each lower grade")
					check(odds.x>=previous.x and odds.y>=previous.y and odds.x+odds.y<=10000,"monotonic quality")
					if d%5!=0: check(odds==previous,"no advance within step")
					if d<100: check(odds.y<full.y,"no early cap")
					previous = odds
				check(previous==full and Loot.rates(tier,luck,alert,true,60)==full and Loot.rates(tier,luck,alert,true,Terms.danger)==full,"tier cap including bonuses")
		for d in [0,4,5,20,40,60,80,99,100,Terms.danger]:
			for hard in [false,true]:
				var counts:=[0,0,0]
				for i in 10000: counts[Loot.roll_rarity(tier,i/100.0,true,100,hard,d)-1]+=1
				var odds := Loot.rates(tier,true,100,hard,d)
				check(counts==[10000-odds.x-odds.y,odds.x,odds.y],"all draws match preview")
	Terms.install({"buildup":1})
	for i in 5: Terms.use("buildup")
	check(Terms.count("buildup")==3 and not Terms.use("alarm"),"limits")
	Terms.install()
	check(Terms.danger==0 and Terms.count("buildup")==0 and Terms.factor("rest")==0,"reset")
	print("TERMS failures ",failures)
	quit(int(failures>0))
