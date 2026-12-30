extends RefCounted
## Persistent households, age and employment. Visual characters are a bounded nearby sample.
const CIVIC_DATA=preload("res://scripts/civic_catalog.gd")
const MAX_RESIDENTS:=16000
const MAX_ARRIVALS:=10
const DAY_SECONDS:=240.0
var rng:=RandomNumberGenerator.new()
var households:Dictionary={}
var civic_coverage:Dictionary={}
var death_events:Dictionary={}
var pending:Array=[]
var homes:Dictionary={}
var blocked_access:Dictionary={}
var workplaces:Dictionary={}
var serial:=0
var person_serial:=0
var day:=1
var hour:=8.0
var tick_clock:=0.0
var moved_in:=0
var moved_out:=0
var births:=0
var deaths:=0
var total:=0
var working:=0
var employed:=0
var jobs:int=0
var capacity:int=0
var accessible_capacity:=0
var ages:=Vector4i.ZERO
var demand:=Vector3i(90,30,25)
var zone_demand:Dictionary={"res_low":90,"res_high":30,"com_low":30,"com_high":15,"ind_low":25,"office":8}
var home_happiness:Dictionary={}
var lifecycle:Dictionary={"marriages":0,"independent":0,"retirements":0,"graduates":0,"widowed":0}
var life_events:Array=[]
var satisfaction:=75
var gateway_count:=0
var vacancy:Dictionary={}
var resident_count:Dictionary={}
var arrivals_changed:=false
var family_count:Dictionary={}
var reserved_families:Dictionary={}
var reserved_people:Dictionary={}
var arrival_cooldown:Dictionary={}
var housing:Dictionary={}
var queued_arrivals:=0
var traveling_arrivals:=0
var pending_people:=0
var sexes:=Vector2i.ZERO
var average_health:=100
var planned_capacity:=0
var service_budget:Dictionary={}
var initialized:=false
var closed_jobs:Dictionary={}
var market_pressure:=0
var market_signals:Dictionary={}
var demand_factors:Dictionary={}
var staff_counts:Dictionary={}
var educated_home:Dictionary={}
var educated_job:Dictionary={}
var employment_by_component:Dictionary={}
var operational_jobs:=0
var migration_factor:=1.0
var transit_links:Dictionary={}
var urban_ref:RefCounted
var district_bonuses:Dictionary={}
var district_rent:Dictionary={}

func _init()->void:rng.seed=965214

func _person(age:float,sex:int)->Dictionary:
	person_serial+=1
	var person:Dictionary={"id":person_serial,"age":age,"sex":sex,"education":0 if age<6 else (1 if age<18 else rng.randi_range(1,3)),"health":rng.randi_range(82,100),"happy":75,"job":"","skin":rng.randi_range(0,3),"style":rng.randi_range(0,5)}

	ensure_person(person)
	return person

func ensure_person(p:Dictionary)->void:
	var id:=int(p.get("id",1))
	if not p.has("name"):
		var surnames:=["王","李","张","刘","陈","杨","赵","黄","周","吴","徐","孙","胡","林","郑","何"]
		var given:=["明","宇","浩","轩","远","杰","安","泽","宁","文","晨","嘉","欣","悦","月","静","慧","琳","婷","雪"]
		p.name=surnames[posmod(id, surnames.size())]+given[posmod(id*7+int(p.get("sex",0))*10,given.size())]+given[posmod(id*13+5,given.size())]
	for key in {"school":"","school_days":0,"sick":0,"activity":"在家","destination":"","income":0,"wallet":90,"partner":0,"parents":[]}:
		if not p.has(key):p[key]={"school":"","school_days":0,"sick":0,"activity":"在家","destination":"","income":0,"wallet":90,"partner":0,"parents":[]}[key]
	if not p.has("born_day"):p.born_day=day-roundi(float(p.age)*50.0)
	if not p.has("marital"):p.marital="已婚" if int(p.partner)>0 else "未婚"
	p.life_stage=_stage(float(p.age))

func _stage(age:float)->String:
	return "幼儿" if age<6 else "儿童" if age<12 else "青少年" if age<18 else "成年" if age<65 else "退休"

func _life_event(kind:String,p:Dictionary)->void:
	life_events.append({"day":day,"kind":kind,"name":p.name,"id":p.id})
	if life_events.size()>100:life_events.pop_front()

func _repair_relations()->void:
	var people:Dictionary={}
	for h in households.values():
		for p in h.members:people[int(p.id)]=p
	for p in people.values():
		var partner:int=int(p.partner)
		if partner>0 and (not people.has(partner) or int(people[partner].partner)!=int(p.id)):
			p.partner=0;p.marital="独居";lifecycle.widowed+=1;_life_event("伴侣离开",p)

func _family(max_people:int)->Array:
	var n:=mini(max_people,rng.randi_range(1,4))
	var adult_age:=rng.randf_range(20.0,57.0)
	var members:Array=[_person(adult_age,rng.randi_range(0,1))]
	if n>=2:members.append(_person(clampf(adult_age+rng.randf_range(-6,6),18,70),1-int(members[0].sex)))
	for i in range(2,n):members.append(_person(rng.randf_range(2,17),rng.randi_range(0,1)))
	if n>=2:
		members[0].partner=members[1].id;members[1].partner=members[0].id
		members[0].marital="已婚";members[1].marital="已婚"
		for i in range(2,n):members[i].parents=[members[0].id,members[1].id]
	return members

func _home_capacity(p:Dictionary)->int:
	if p.kind=="res_low":return roundi(float(maxi(4,roundi(float(p.get("cells",[0]).size())*3.5)))*(1.0+0.12*(int(p.get("level",1))-1)))
	if p.kind=="res_high":return roundi(float(p.get("cells",[0]).size())*16*(1.0+0.12*(int(p.get("level",1))-1)))
	return 0

func _job_capacity(p:Dictionary)->int:
	if CIVIC_DATA.has(str(p.kind)):return int(CIVIC_DATA.TYPES[p.kind].jobs)
	match str(p.kind):
		"com_low":return maxi(2,roundi(float(p.get("cells",[0]).size())*2.0*(1.0+0.12*(int(p.get("level",1))-1))))
		"com_high":return maxi(4,roundi(float(p.get("cells",[0]).size())*5.0*(1.0+0.12*(int(p.get("level",1))-1))))
		"office":return maxi(3,roundi(float(p.get("cells",[0]).size())*4.0*(1.0+0.12*(int(p.get("level",1))-1))))
		"ind_low":return maxi(4,roundi(float(p.get("cells",[0]).size())*3.0*(1.0+0.12*(int(p.get("level",1))-1))))
		"shop":return 8
		"factory":return 18
	return 0

func reconcile(plots:Dictionary,buildings:Array,network,utilities,active_plots:Dictionary)->void:
	homes.clear();workplaces.clear();gateway_count=network.gateways.size()
	service_budget=utilities.remaining.duplicate()
	var loads:Dictionary={}
	for family in households.values():loads[family.home]=int(loads.get(family.home,0))+family.members.size()
	for id in plots:
		var p:Dictionary=plots[id]
		var hc:=_home_capacity(p);var jc:=_job_capacity(p)
		var service:Array=utilities.zone_service.get(id,[false,false,false])
		if hc>0:_add_home(id,p,hc,network,service,utilities.polluted_road(int(p.road)),utilities.air_pollution_at(Vector2(p.x,p.z)))
		if jc>0 and not bool(p.get("abandoned",false)):_add_job(id,p,jc,network,service)
		if hc>0 and bool(p.get("abandoned",false)):homes[id].eligible=false
	for i in range(buildings.size()):
		var p:Dictionary=buildings[i].duplicate();p.road=network.nearest(Vector2(p.x,p.z),float(p.radius)+55,true)
		var id:="m:%d"%i
		if p.kind=="house":_add_home(id,p,12,network,utilities.manual_service[i],utilities.polluted_manual(i),utilities.air_pollution_at(Vector2(p.x,p.z)))
		var jc:=_job_capacity(p)
		if jc>0 and (not CIVIC_DATA.has(str(p.kind)) or (utilities.manual_service[i][0] and utilities.manual_service[i][1] and utilities.manual_service[i][2])):_add_job(id,p,jc,network,utilities.manual_service[i])
	for id in homes:
		var h:Dictionary=homes[id]
		h.load_people=int(loads.get(id,0))
		var road:int=h.road
		h.water_group=utilities.manual_water_group[int(str(id).substr(2))] if str(id).begins_with("m:") else (utilities.road_water_group[road] if road>=0 else -1)
	# First preserve valid residents, then relocate displaced households to a
	# genuinely vacant connected unit. Only households that cannot fit leave.
	var occupied:Dictionary={};var units_used:Dictionary={};var displaced:Array=[]
	for id in households:
		var h:Dictionary=households[id]
		if not homes.has(h.home) or int(occupied.get(h.home,0))+h.members.size()>int(homes[h.home].capacity):
			displaced.append(id);continue
		occupied[h.home]=int(occupied.get(h.home,0))+h.members.size()
		units_used[h.home]=int(units_used.get(h.home,0))+1
	for id in displaced:
		var h:Dictionary=households[id];var chosen:=""
		for target in homes:
			var site:Dictionary=homes[target]
			if not site.eligible or int(units_used.get(target,0))>=int(site.units) or int(occupied.get(target,0))+h.members.size()>int(site.capacity):continue
			chosen=target;break
		if chosen.is_empty():moved_out+=h.members.size();households.erase(id)
		else:
			h.home=chosen;occupied[chosen]=int(occupied.get(chosen,0))+h.members.size();units_used[chosen]=int(units_used.get(chosen,0))+1
			lifecycle["relocated"]=int(lifecycle.get("relocated",0))+1;_life_event("市内搬家",h.members[0])
	for i in range(pending.size()-1,-1,-1):
		var trip:Dictionary=pending[i]
		if not homes.has(trip.home) or homes[trip.home].route.size()<2 or int(occupied.get(trip.home,0))+trip.members.size()>int(homes[trip.home].capacity):
			pending.remove_at(i);continue
		occupied[trip.home]=int(occupied.get(trip.home,0))+trip.members.size()
		trip.route=homes[trip.home].route
		trip.length=network.route_length(trip.route)
	_assign_jobs()
	_stats(active_plots)
	initialized=true

func _add_home(id:String,p:Dictionary,cap:int,network,service:Array,polluted:bool=false,air_pollution:float=0.0)->void:
	var road:=int(p.road)
	var route:Array[Vector2]=network.arrival_route(road,Vector2(p.x,p.z))
	homes[id]={"id":id,"kind":p.kind,"capacity":cap,"units":maxi(1,ceili(float(cap)/4.0)),"x":p.x,"z":p.z,"road":road,"rotation":p.get("rotation",0.0),"width":p.get("width",22.0),"depth":p.get("depth",22.0),"service":service,"component":network.component(road),"commute":network.commute_component(road,Vector2(p.x,p.z)),"route":route,"polluted":polluted,"air_pollution":air_pollution,"eligible":route.size()>1 and service[0] and service[1] and service[2] and not blocked_access.has(id)}

func _add_job(id:String,p:Dictionary,cap:int,network,service:Array=[true,true,true])->void:
	workplaces[id]={"id":id,"capacity":cap,"kind":p.kind,"x":p.x,"z":p.z,"component":network.component(int(p.road)),"commute":network.commute_component(int(p.road),Vector2(p.x,p.z)),"road":p.road,"operational":service.size()>=3 and service[0] and service[1] and service[2]}

func _commute_ok(home:Dictionary,job:Dictionary)->bool:
	var a:=int(home.get("commute",-1));var b:=int(job.get("commute",-2))
	return a>=0 and b>=0 and (a==b or (transit_links.has("%d:%d"%[a,b]) and urban_ref!=null and not urban_ref.line_for(Vector2(home.x,home.z),Vector2(job.x,job.z)).is_empty()))

func _assign_jobs()->void:
	var free:Dictionary={};var by_component:Dictionary={};var searching:Array=[]
	for id in workplaces:
		var job:Dictionary=workplaces[id]
		free[id]=0 if closed_jobs.has(id) or not job.get("operational",true) else int(job.capacity)
		if int(free[id])<=0 or int(job.commute)<0:continue
		if not by_component.has(job.commute):by_component[job.commute]=[]
		by_component[job.commute].append(id)
	# Keep existing eligible jobs before distributing vacancies to new arrivals.
	for h in households.values():
		var home:Dictionary=homes.get(h.home,{})
		if home.is_empty():continue
		for person in h.members:
			var age:float=person.age
			var selected:String=person.get("job","")
			if age<18 or age>=65:person.job=""
			elif workplaces.has(selected) and int(free.get(selected,0))>0 and _commute_ok(home,workplaces[selected]) and (workplaces[selected].kind!="office" or int(person.education)>=2):
				free[selected]=int(free[selected])-1
			else:
				person.job="";searching.append({"person":person,"home":home})
			if not workplaces.has(str(person.get("school",""))):person.school=""
			if not workplaces.has(str(person.get("destination",""))):person.destination=""
	for entry in searching:
		var person:Dictionary=entry.person;var home:Dictionary=entry.home
		var selected:="";var best:=INF
		# Jobs on other disconnected road networks cannot consume search time.
		var groups:Array=[home.commute]
		if urban_ref!=null and not transit_links.is_empty():
			for group in by_component:
				if group!=home.commute and transit_links.has("%d:%d"%[int(home.commute),int(group)]):groups.append(group)
		for group in groups:
			for id in by_component.get(group,[]):
				if int(free[id])<=0 or not _commute_ok(home,workplaces[id]):continue
				var job:Dictionary=workplaces[id]
				if job.kind=="office" and int(person.education)<2:continue
				var dist:=Vector2(home.x,home.z).distance_squared_to(Vector2(job.x,job.z))
				if int(person.education)>=2 and (CIVIC_DATA.has(job.kind) or job.kind in ["com_high","office"]):dist*=0.65
				elif int(person.education)<2 and CIVIC_DATA.has(job.kind):dist*=1.8
				if dist<best:best=dist;selected=id
		person.job=selected
		if not selected.is_empty():free[selected]=int(free[selected])-1

# Original balanced-economy model (not imported game formulas). Inputs are
# real supply/occupancy, productive jobs and observed purchasing shortfalls.
static func estimate_demand(m:Dictionary)->Dictionary:
	var population:=float(m.get("population",0));var labor:=float(m.get("labor",0))
	var workers:=float(m.get("employed",0));var pending_workers:=float(m.get("pending_workers",0))
	var unemployment:=maxf(0.0,labor-workers)/maxf(1.0,labor)
	var job_slots:=float(m.get("operational_jobs",0));var future_jobs:=float(m.get("future_jobs",0))
	var job_open:=maxf(0.0,job_slots-workers-pending_workers)
	var urbanity:=clampf(population/1500.0,0,1)
	var happiness:=clampf(float(m.get("happiness",75))/100.0,0,1)
	var attraction:=clampf(0.38+happiness*0.50+minf(0.5,job_open/maxf(8.0,labor*0.25))-unemployment*0.75,0.18,1.45)
	if population<40:attraction=maxf(attraction,0.85)
	var residential_need:=maxf(12.0,population*0.12+job_open*1.7)
	var empty:=float(m.get("free_homes",0))+float(m.get("future_homes",0))
	var r:=clampi(roundi(24.0+66.0*(residential_need-empty)/residential_need+22.0*(attraction-0.8)),0,100)
	if population==0:r=clampi(roundi(88.0-empty*2.5),0,100)
	var high_share:=lerpf(0.15,0.64,urbanity)
	var low_r:=clampi(r+roundi((0.5-high_share)*28),0,100)
	var high_r:=clampi(r+roundi((high_share-0.5)*28),0,100)
	if float(m.get("free_low",0))>residential_need*(1.0-high_share):low_r=mini(low_r,12)
	if float(m.get("free_high",0))>residential_need*high_share:high_r=mini(high_r,12)
	var commercial:=float(m.get("commercial",0))+float(m.get("future_com",0))
	var commerce_target:=maxf(3.0,population*0.13)
	var access_gap:=clampf(float(m.get("access_gap",0.0)),0,1)
	var stock_gap:=clampf(float(m.get("stock_gap",0.0)),0,1)
	var affordability:=clampf(float(m.get("affordability",1.0)),0,1)
	var c:=clampi(roundi(12.0+76.0*(commerce_target-commercial)/commerce_target+access_gap*22.0-stock_gap*10.0-(1.0-affordability)*18.0),0,100)
	if population==0:c=clampi(roundi(28.0-commercial*5.0),0,100)
	var vacancy_pressure:=float(m.get("commercial_vacancies",0))/maxf(1.0,commercial)
	if commercial>=commerce_target*0.7 and vacancy_pressure>0.35:c=mini(c,12)
	var skill:=float(m.get("educated",0))/maxf(1.0,labor)
	var available_unskilled:=float(m.get("unemployed_basic",0))
	var available_skilled:=float(m.get("unemployed_skilled",0))
	var job_shortage:=maxf(0.0,labor+pending_workers+maxf(2.0,labor*0.07)-job_slots-future_jobs)
	var vacant_basic:=float(m.get("basic_vacancies",0))+float(m.get("future_ind",0))+float(m.get("future_com",0))*0.7
	var vacant_office:=float(m.get("office_vacancies",0))+float(m.get("future_office",0))
	var basic_gap:=maxf(0.0,available_unskilled+available_skilled*0.30-vacant_basic)
	var skilled_gap:=maxf(0.0,available_skilled+pending_workers*skill*0.5-vacant_office-float(m.get("commercial_vacancies",0))*0.45)
	var i:=clampi(roundi(8.0+74.0*basic_gap/maxf(5.0,labor*0.25)+30.0*job_shortage/maxf(6.0,labor*0.20)+stock_gap*16.0*minf(1.0,basic_gap/5.0)),0,100)
	var office:=clampi(roundi(4.0+82.0*skilled_gap/maxf(5.0,labor*0.20)+24.0*job_shortage/maxf(6.0,labor*0.20)*skill),0,100)
	if population<40:
		i=maxi(i,clampi(roundi(30.0-(job_slots+future_jobs)*1.5),0,30))
		office=maxi(office,clampi(roundi(16.0-(job_slots+future_jobs)*1.5),0,16))
	if basic_gap<=0 and job_shortage<=0 and population>=40:i=mini(i,12)
	if skilled_gap<=0 and population>=40:office=mini(office,12)
	var com_high:=clampi(c-12+roundi(urbanity*20+skill*10),0,100)
	var com_low:=clampi(c+roundi((1.0-urbanity)*5),0,100)
	return {"scores":{"res_low":low_r,"res_high":high_r,"com_low":com_low,"com_high":com_high,"ind_low":i,"office":office},"migration":attraction,"jobs_open":roundi(job_open),"job_gap":roundi(job_shortage),"unemployment":unemployment,"housing_need":roundi(residential_need),"commercial_need":roundi(commerce_target),"basic_gap":roundi(basic_gap),"skilled_gap":roundi(skilled_gap),"access_gap":access_gap,"stock_gap":stock_gap,"affordability":affordability}

func _stats(active_plots:Dictionary)->void:
	total=0;working=0;employed=0;capacity=0;accessible_capacity=0;jobs=0;ages=Vector4i.ZERO
	resident_count.clear();vacancy.clear();home_happiness.clear()
	family_count.clear();reserved_families.clear();reserved_people.clear();housing.clear()
	queued_arrivals=0;traveling_arrivals=0;pending_people=0;sexes=Vector2i.ZERO;planned_capacity=0
	var health:=0.0
	var happiness:=0.0
	staff_counts.clear();educated_home.clear();educated_job.clear();employment_by_component.clear()
	var educated:=0;var unemployed_basic:=0;var unemployed_skilled:=0;var pending_workers:=0
	for id in homes:
		var h:Dictionary=homes[id]
		capacity+=int(h.capacity)
		if h.eligible:accessible_capacity+=int(h.capacity)
		vacancy[id]=int(h.capacity);resident_count[id]=0;family_count[id]=0
		if not housing.has(h.kind):housing[h.kind]={"homes":0,"capacity":0,"population":0,"families":0,"units":0,"available":0}
		var bucket:Dictionary=housing[h.kind]
		bucket.homes+=1;bucket.capacity+=int(h.capacity);bucket.units+=int(h.units)
	for h in households.values():
		var n:int=h.members.size()
		if not homes.has(h.home):continue
		family_count[h.home]=int(family_count.get(h.home,0))+1
		var bucket:Dictionary=housing[homes[h.home].kind]
		bucket.population+=n;bucket.families+=1
		total+=n;resident_count[h.home]=int(resident_count.get(h.home,0))+n;vacancy[h.home]=int(vacancy[h.home])-n
		for p in h.members:
			var a:float=p.age
			var group:=0 if a<12 else (1 if a<18 else (2 if a<65 else 3))
			ages[group]+=1
			if group==2:
				working+=1
				var trained:=int(p.get("education",0))>=2
				if trained:educated+=1;educated_home[h.home]=int(educated_home.get(h.home,0))+1
				var job_id:=str(p.get("job",""))
				if workplaces.has(job_id) and not closed_jobs.has(job_id) and workplaces[job_id].get("operational",true):
					employed+=1;staff_counts[job_id]=int(staff_counts.get(job_id,0))+1
					if trained:educated_job[job_id]=int(educated_job.get(job_id,0))+1
				elif trained:unemployed_skilled+=1
				else:unemployed_basic+=1
			home_happiness[h.home]=float(home_happiness.get(h.home,0))+float(p.happy)
			happiness+=float(p.happy);health+=float(p.health);sexes[clampi(int(p.sex),0,1)]+=1
	for t in pending:
		if vacancy.has(t.home):
			var n:int=t.members.size()
			vacancy[t.home]=int(vacancy[t.home])-n
			reserved_families[t.home]=int(reserved_families.get(t.home,0))+1
			reserved_people[t.home]=int(reserved_people.get(t.home,0))+n
			pending_people+=n
			for person in t.members:
				if float(person.get("age",30))>=18 and float(person.get("age",30))<65:pending_workers+=1
			if bool(t.get("dispatched",false)):traveling_arrivals+=1
			else:queued_arrivals+=1
	for id in homes:
		var h:Dictionary=homes[id]
		if h.eligible and _available_units(id)>0:housing[h.kind].available+=mini(maxi(0,int(vacancy[id])),_available_units(id)*4)
	var commercial_jobs:=0;var commercial_vacancies:=0;var basic_vacancies:=0;var office_vacancies:=0
	operational_jobs=0
	for p in workplaces.values():
		var cap:=int(p.capacity)
		var open:bool=not closed_jobs.has(p.id) and p.get("operational",true) and int(p.commute)>=0
		var vacant:=maxi(0,cap-int(staff_counts.get(p.id,0))) if open else 0
		jobs+=cap if not closed_jobs.has(p.id) else 0
		if open:
			operational_jobs+=cap
			employment_by_component[p.commute]=int(employment_by_component.get(p.commute,0))+vacant
		if str(p.kind).begins_with("com") or p.kind=="shop":
			commercial_jobs+=cap;commercial_vacancies+=vacant;basic_vacancies+=vacant
		elif p.kind=="office":office_vacancies+=vacant
		else:basic_vacancies+=vacant
	var future_homes:=0;var future_com:=0;var future_ind:=0;var future_office:=0
	for p in active_plots.values():
		if float(p.progress)>=1.0:continue
		planned_capacity+=_home_capacity(p)
		if not p.started:continue
		future_homes+=_home_capacity(p)
		if str(p.kind).begins_with("com"):future_com+=_job_capacity(p)
		if p.kind=="ind_low":future_ind+=_job_capacity(p)
		if p.kind=="office":future_office+=_job_capacity(p)
	for id in home_happiness:home_happiness[id]=roundi(float(home_happiness[id])/maxi(1,int(resident_count[id])))
	satisfaction=roundi(happiness/total) if total>0 else 75
	average_health=roundi(health/total) if total>0 else 100
	demand_factors=estimate_demand({"population":total,"labor":working,"employed":employed,"educated":educated,"pending_workers":pending_workers,"operational_jobs":operational_jobs,"happiness":satisfaction,"free_homes":housing_available(),"free_low":int(housing.get("res_low",{}).get("available",0))+int(housing.get("house",{}).get("available",0)),"free_high":int(housing.get("res_high",{}).get("available",0)),"future_homes":future_homes,"commercial":commercial_jobs,"future_com":future_com,"future_ind":future_ind,"future_office":future_office,"future_jobs":future_com+future_ind+future_office,"commercial_vacancies":commercial_vacancies,"basic_vacancies":basic_vacancies,"office_vacancies":office_vacancies,"unemployed_basic":unemployed_basic,"unemployed_skilled":unemployed_skilled,"access_gap":market_signals.get("access_gap",0.0),"stock_gap":market_signals.get("stock_gap",0.0),"affordability":market_signals.get("affordability",1.0)})
	zone_demand=demand_factors.scores
	migration_factor=float(demand_factors.migration)
	if total+pending_people>=MAX_RESIDENTS:zone_demand.res_low=0;zone_demand.res_high=0
	demand=Vector3i(maxi(zone_demand.res_low,zone_demand.res_high),maxi(zone_demand.com_low,zone_demand.com_high),maxi(zone_demand.ind_low,zone_demand.office))

func _available_units(id:String)->int:
	# Existing saves may contain more families than the new unit estimate. Keep
	# those families, but don't admit another until a unit is free.
	return maxi(0,int(homes[id].units)-int(family_count.get(id,0))-int(reserved_families.get(id,0)))

func housing_available()->int:
	var result:=0
	for bucket in housing.values():result+=int(bucket.available)
	return result

func home_status(id:String)->String:
	var h:Dictionary=homes.get(id,{})
	if h.is_empty():return ""
	if h.route.size()<2 or blocked_access.has(id):return "道路未连通"
	if not h.service[0]:return "缺水"
	if not h.service[1]:return "缺污水处理"
	if not h.service[2]:return "缺电"
	if int(vacancy.get(id,0))<=0 or _available_units(id)<=0:return "已满"
	if int(reserved_families.get(id,0))>0:return "有家庭迁入"
	return "可入住"

func _load(people:int)->Vector3i:
	return Vector3i(maxi(1,people),maxi(1,people),maxi(1,ceili(people*0.5)))

func _budget_keys(h:Dictionary)->Array:
	return ["w%d"%int(h.water_group),"s%d"%int(h.component),"e%d"%int(h.component)]

func _migration_budget()->Dictionary:
	var budget:=service_budget.duplicate()
	for id in homes:
		var h:Dictionary=homes[id]
		var projected:=int(resident_count.get(id,0))+int(reserved_people.get(id,0))
		var delta:=_load(projected)-_load(int(h.load_people))
		var keys:=_budget_keys(h)
		for k in range(3):budget[keys[k]]=int(budget.get(keys[k],0))-maxi(0,delta[k])
	return budget

func _entry_people(id:String,budget:Dictionary)->int:
	var h:Dictionary=homes[id]
	var present:=int(resident_count.get(id,0))+int(reserved_people.get(id,0))
	var keys:=_budget_keys(h)
	for n in range(mini(4,int(vacancy.get(id,0))),0,-1):
		var extra:=_load(present+n)-_load(present)
		var fits:=true
		for k in range(3):
			if extra[k]>maxi(0,int(budget.get(keys[k],0))):fits=false
		if fits:return n
	return 0

func can_start(kind:String)->bool:
	if zone_demand.has(kind):
		# Starter plots are allowed even before households have arrived.
		if total==0 and kind.begins_with("res") and capacity<40:return true
		return int(zone_demand[kind])>12
	return true

func _day_tick()->void:
	for id in households.keys():
		var h:Dictionary=households[id]
		var home:Dictionary=homes.get(h.home,{})
		if home.is_empty():continue
		var service:Array=home.service
		var polluted:bool=home.get("polluted",false)
		var air:float=home.get("air_pollution",0.0)
		var happy_target:=80+int(district_bonuses.get(h.home,0))-(16 if polluted else 0)-roundi(air*13)+(7 if service[1] else -15)+(6 if service[0] else -22)+(5 if service[2] else -20)
		var access:Dictionary=civic_coverage.get(h.home,{})
		if total>=50:
			happy_target+=roundi(5.0*float(access.get("security",0.0))+4.0*float(access.get("fire",0.0))+3.0*float(access.get("administration",0.0))+2.0*float(access.get("library",0.0))-6.0*(1.0-float(access.get("garbage",0.0)))-5.0)
		var adults:=0
		var rent:=maxi(1,int(district_rent.get(h.home,2)))
		var household_wallet:=0
		for member in h.members:household_wallet+=int(member.wallet)
		var housing_paid:=mini(rent,household_wallet)
		var left:=housing_paid
		for member in h.members:
			var paid:=mini(left,int(member.wallet));member.wallet-=paid;left-=paid
			member.housing_cost=housing_paid;member.days_in_city=int(member.get("days_in_city",0))+1
		if housing_paid<rent:happy_target-=8
		for idx in range(h.members.size()-1,-1,-1):
			var p:Dictionary=h.members[idx]
			var old_stage:=_stage(float(p.age))
			p.age=float(p.age)+0.02 # 50 simulated days per year.
			p.life_stage=_stage(float(p.age))
			if p.life_stage!=old_stage:
				_life_event(str(p.life_stage),p)
				if p.life_stage=="退休":p.job="";p.activity="退休";lifecycle.retirements+=1
			p.happy=clampi(roundi(lerpf(float(p.happy),happy_target-(12 if float(p.age)>=18 and float(p.age)<65 and str(p.job).is_empty() else 0),0.2)),0,100)
			p.health=clampi(int(p.health)+(-2 if polluted else (-1 if air>0.6 else (1 if service[0] and service[1] else -1))),15,100)
			if float(access.get("health",0.0))>0.4:p.health=mini(100,int(p.health)+1)
			if int(p.get("sick",0))>0:p.health=maxi(15,int(p.health)-1)
			if (float(p.age)>75 and rng.randf()<0.0015+maxf(0.0,float(p.age)-80)*0.001) or (int(p.health)<25 and rng.randf()<0.004):
				_life_event("死亡",p)
				for partner in h.members:
					if int(partner.id)==int(p.partner):partner.partner=0;partner.marital="丧偶";lifecycle.widowed+=1
				h.members.remove_at(idx);deaths+=1;death_events[h.home]=int(death_events.get(h.home,0))+1
			elif float(p.age)>=20 and float(p.age)<45:adults+=1
		if h.members.is_empty():households.erase(id);continue
		var parents:Array=[]
		for a in h.members:
			if float(a.age)<20 or float(a.age)>=45 or int(a.partner)<=0:continue
			for b in h.members:
				if int(b.id)==int(a.partner) and int(b.partner)==int(a.id) and a.sex!=b.sex and float(b.age)>=20 and float(b.age)<45:
					parents=[a.id,b.id];break
			if not parents.is_empty():break
		if not parents.is_empty() and h.members.size()<5 and int(vacancy.get(h.home,0))>0 and total<MAX_RESIDENTS and rng.randf()<0.004:
			var child:=_person(0.0,rng.randi_range(0,1));child.parents=parents
			h.members.append(child);births+=1;_life_event("出生",child)
			vacancy[h.home]=int(vacancy[h.home])-1;total+=1
		var unhappy:=0
		for p in h.members:
			if int(p.happy)<40:unhappy+=1
		if unhappy==h.members.size() and rng.randf()<0.08:
			moved_out+=h.members.size();households.erase(id)
	_repair_relations()
	_form_households()
	_assign_jobs()

func _form_households()->void:
	# Adult children may move out into a free housing unit. The resident is moved,
	# not duplicated or counted as a new external arrival.
	var candidates:Dictionary={}
	for id in homes:
		var home:Dictionary=homes[id]
		if home.eligible and int(vacancy.get(id,0))>=1 and _available_units(id)>0:
			if not candidates.has(home.commute):candidates[home.commute]=[]
			candidates[home.commute].append(id)
	var moved:=0
	for id in households.keys():
		if moved>=8:break
		var family:Dictionary=households[id]
		if family.members.size()<2 or not homes.has(family.home):continue
		var home:Dictionary=homes[family.home]
		for i in range(family.members.size()-1,-1,-1):
			var p:Dictionary=family.members[i]
			if float(p.age)<20 or float(p.age)>35 or p.get("parents",[]).is_empty() or int(p.get("partner",0))!=0 or rng.randf()>0.035:continue
			var available:Array=candidates.get(home.commute,[])
			if available.is_empty():break
			var target:String=available.pop_front()
			if target==family.home:continue
			family.members.remove_at(i);serial+=1;households[str(serial)]={"home":target,"members":[p]}
			vacancy[target]=int(vacancy.get(target,0))-1
			vacancy[family.home]=int(vacancy.get(family.home,0))+1
			family_count[target]=int(family_count.get(target,0))+1;moved+=1;lifecycle.independent+=1;_life_event("独立成家",p)
			break
	# Singles in the same connected district occasionally form a household.
	var singles:Dictionary={}
	for id in households.keys():
		var family:Dictionary=households[id]
		if family.members.size()!=1 or not homes.has(family.home):continue
		var p:Dictionary=family.members[0]
		if float(p.age)<20 or float(p.age)>45 or int(p.get("partner",0))!=0:continue
		var group:=int(homes[family.home].commute)
		if group<0:continue
		var other:String=str(singles.get(group,""))
		if other.is_empty():singles[group]=id;continue
		if not households.has(other):continue
		var target:Dictionary=households[other];var q:Dictionary=target.members[0]
		if p.sex==q.sex or int(vacancy.get(target.home,0))<1 or rng.randf()>0.015:continue
		p.partner=q.id;q.partner=p.id;p.marital="已婚";q.marital="已婚";lifecycle.marriages+=1;_life_event("结婚",p);target.members.append(p);households.erase(id)
		vacancy[target.home]=int(vacancy.get(target.home,0))-1
		vacancy[family.home]=int(vacancy.get(family.home,0))+1
		singles.erase(group)

func tick(seconds:float,active_plots:Dictionary,advance_pending:bool=true)->void:
	arrivals_changed=false
	hour+=seconds*24.0/DAY_SECONDS
	while hour>=24.0:
		hour-=24.0;day+=1;_day_tick()
	for id in arrival_cooldown.keys():
		arrival_cooldown[id]=float(arrival_cooldown[id])-seconds
		if float(arrival_cooldown[id])<=0:arrival_cooldown.erase(id)
	for i in range(pending.size()-1,-1,-1):
		var t:Dictionary=pending[i]
		if not advance_pending and bool(t.get("dispatched",false)) and float(t.progress)<1.0:
			if float(t.progress)>float(t.get("last_progress",-1.0))+0.00001:t.stalled=0.0;t.last_progress=t.progress
			else:t.stalled=float(t.get("stalled",0.0))+seconds
		if not advance_pending and not bool(t.get("dispatched",false)) and float(t.progress)<1.0:
			t.wait=float(t.get("wait",0.0))+seconds
			# A closed road/utility or occupied arrival bay must never consume a
			# reservation indefinitely. Other homes can then receive visitors.
			if not homes.has(t.home) or not homes[t.home].eligible or float(t.wait)>45.0:
				arrival_cooldown[t.home]=25.0
				pending.remove_at(i);arrivals_changed=true;continue
		if advance_pending:t.progress=minf(1.0,float(t.progress)+seconds/maxf(12.0,float(t.duration)))
		if float(t.progress)>=1:
			if homes.has(t.home) and total+t.members.size()<=MAX_RESIDENTS:
				serial+=1
				households[str(serial)]={"home":t.home,"members":t.members};moved_in+=t.members.size()
			pending.remove_at(i);arrivals_changed=true
	if arrivals_changed:_assign_jobs()
	_stats(active_plots)
	tick_clock+=seconds
	var free:=0
	for id in homes:
		if homes[id].eligible:free+=maxi(0,int(vacancy.get(id,0)))
	var limit:=clampi(roundi((6.0+ceilf(float(free)/65.0))*migration_factor),4,36)
	var interval:=lerpf(2.2,0.55,clampf(float(free)/320.0,0.0,1.0))/maxf(0.18,migration_factor)
	if tick_clock>=interval and pending.size()<limit and total+pending_people<MAX_RESIDENTS:
		tick_clock=0.0
		var best:=""
		var score:=-INF
		var budget:=_migration_budget()
		for id in homes:
			if homes[id].eligible and int(vacancy.get(id,0))>0 and _available_units(id)>0 and not arrival_cooldown.has(id) and int(reserved_families.get(id,0))<clampi(ceili(float(homes[id].units)/14.0),1,3) and _entry_people(id,budget)>0:
				var rank:=float(vacancy[id])/maxf(1.0,float(homes[id].capacity))*100.0-float(homes[id].route.size())*0.15
				rank+=minf(35.0,float(employment_by_component.get(homes[id].commute,0))*2.2)+float(home_happiness.get(id,75))*0.15
				if rank>score:best=id;score=rank
		if not best.is_empty():
			var h:Dictionary=homes[best]
			var route:Array=h.route
			var length:=0.0
			for j in range(route.size()-1):length+=Vector2(route[j]).distance_to(Vector2(route[j+1]))
			var members:=_family(mini(_entry_people(best,budget),MAX_RESIDENTS-total-pending_people))
			pending.append({"home":best,"members":members,"route":route,"length":length,"duration":clampf(length/44.0,12.0,100.0),"progress":0.0,"dispatched":false,"wait":0.0})
			arrivals_changed=true
			_stats(active_plots)

func snapshot()->Dictionary:
	var trips:Array=[]
	for t in pending:trips.append({"home":t.home,"members":t.members.duplicate(true),"duration":t.duration,"progress":t.progress})
	return {"households":households.duplicate(true),"pending":trips,"serial":serial,"person_serial":person_serial,"day":day,"hour":hour,"moved_in":moved_in,"moved_out":moved_out,"births":births,"deaths":deaths,"death_events":death_events.duplicate(),"lifecycle":lifecycle.duplicate(),"life_events":life_events.duplicate(true),"rng_state":str(rng.state)}

func restore(data:Dictionary)->void:
	households=data.get("households",{}) if data.get("households",{}) is Dictionary else {}
	pending=data.get("pending",[]) if data.get("pending",[]) is Array else []
	for t in pending:
		t.dispatched=false;t.wait=0.0
		if float(t.get("progress",0.0))<1.0:t.progress=0.0
	arrival_cooldown.clear();closed_jobs.clear();market_pressure=0
	for h in households.values():
		for p in h.members:ensure_person(p)
	for t in pending:
		for p in t.members:ensure_person(p)
	serial=int(data.get("serial",0));person_serial=int(data.get("person_serial",0))
	day=int(data.get("day",1));hour=float(data.get("hour",8.0))
	moved_in=int(data.get("moved_in",0));moved_out=int(data.get("moved_out",0));births=int(data.get("births",0));deaths=int(data.get("deaths",0))
	death_events=data.get("death_events",{}).duplicate()
	lifecycle.merge(data.get("lifecycle",{}),true);life_events=data.get("life_events",[]).duplicate(true)
	if data.has("rng_state"):rng.state=int(str(data.rng_state))
