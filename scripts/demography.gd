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
var satisfaction:=75
var gateway_count:=0
var vacancy:Dictionary={}
var resident_count:Dictionary={}
var arrivals_changed:=false
var initialized:=false

func _init()->void:rng.seed=965214

func _person(age:float,sex:int)->Dictionary:
	person_serial+=1
	return {"id":person_serial,"age":age,"sex":sex,"education":0 if age<6 else (1 if age<18 else rng.randi_range(1,3)),"health":rng.randi_range(82,100),"happy":75,"job":"","skin":rng.randi_range(0,3),"style":rng.randi_range(0,5)}

func _family(max_people:int)->Array:
	var n:=mini(max_people,rng.randi_range(1,4))
	var adult_age:=rng.randf_range(20.0,57.0)
	var members:Array=[_person(adult_age,rng.randi_range(0,1))]
	if n>=2:members.append(_person(clampf(adult_age+rng.randf_range(-6,6),18,70),1-int(members[0].sex)))
	for i in range(2,n):members.append(_person(rng.randf_range(2,17),rng.randi_range(0,1)))
	return members

func _home_capacity(p:Dictionary)->int:
	if p.kind=="res_low":return maxi(4,roundi(float(p.get("cells",[0]).size())*3.5))
	if p.kind=="res_high":return roundi(float(p.get("cells",[0]).size())*16)
	return 0

func _job_capacity(p:Dictionary)->int:
	if CIVIC_DATA.has(str(p.kind)):return int(CIVIC_DATA.TYPES[p.kind].jobs)
	match str(p.kind):
		"com_low":return maxi(2,roundi(float(p.get("cells",[0]).size())*2.0))
		"com_high":return maxi(4,roundi(float(p.get("cells",[0]).size())*5.0))
		"ind_low":return maxi(4,roundi(float(p.get("cells",[0]).size())*3.0))
		"shop":return 8
		"factory":return 18
	return 0

func reconcile(plots:Dictionary,buildings:Array,network,utilities,active_plots:Dictionary)->void:
	homes.clear();workplaces.clear();gateway_count=network.gateways.size()
	for id in plots:
		var p:Dictionary=plots[id]
		var hc:=_home_capacity(p);var jc:=_job_capacity(p)
		var service:Array=utilities.zone_service.get(id,[false,false,false])
		if hc>0:_add_home(id,p,hc,network,service,utilities.polluted_road(int(p.road)),utilities.air_pollution_at(Vector2(p.x,p.z)))
		if jc>0:_add_job(id,p,jc,network)
	for i in range(buildings.size()):
		var p:Dictionary=buildings[i].duplicate();p.road=network.nearest(Vector2(p.x,p.z),float(p.radius)+55,true)
		var id:="m:%d"%i
		if p.kind=="house":_add_home(id,p,12,network,utilities.manual_service[i],utilities.polluted_manual(i),utilities.air_pollution_at(Vector2(p.x,p.z)))
		var jc:=_job_capacity(p)
		if jc>0 and (not CIVIC_DATA.has(str(p.kind)) or (utilities.manual_service[i][0] and utilities.manual_service[i][1] and utilities.manual_service[i][2])):_add_job(id,p,jc,network)
	# A demolished home is not a ghost resident: move the household, or leave the city.
	for id in households.keys():
		if not homes.has(households[id].home):
			moved_out+=households[id].members.size();households.erase(id)
	# Capacity can shrink when a dense zone is replaced by a smaller one.
	var occupied:Dictionary={}
	for id in households.keys():
		var h:Dictionary=households[id]
		var occupied_now:int=int(occupied.get(h.home,0))+h.members.size()
		if occupied_now>int(homes[h.home].capacity):
			moved_out+=h.members.size();households.erase(id)
		else:occupied[h.home]=occupied_now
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
	homes[id]={"id":id,"kind":p.kind,"capacity":cap,"x":p.x,"z":p.z,"road":road,"rotation":p.get("rotation",0.0),"width":p.get("width",22.0),"depth":p.get("depth",22.0),"service":service,"component":network.component(road),"commute":network.commute_component(road,Vector2(p.x,p.z)),"route":route,"polluted":polluted,"air_pollution":air_pollution,"eligible":route.size()>1 and service[0] and service[2] and not blocked_access.has(id)}

func _add_job(id:String,p:Dictionary,cap:int,network)->void:
	workplaces[id]={"id":id,"capacity":cap,"kind":p.kind,"x":p.x,"z":p.z,"component":network.component(int(p.road)),"commute":network.commute_component(int(p.road),Vector2(p.x,p.z)),"road":p.road}

func _assign_jobs()->void:
	var free:Dictionary={}
	for id in workplaces:free[id]=workplaces[id].capacity
	for h in households.values():
		var home:Dictionary=homes.get(h.home,{})
		if home.is_empty():continue
		for person in h.members:
			var age:float=person.age
			var selected:String=person.get("job","")
			if age<18 or age>=65:selected=""
			elif not workplaces.has(selected) or int(free.get(selected,0))<=0 or int(home.commute)<0 or workplaces[selected].commute!=home.commute:
				selected=""
				var best:=INF
				for id in workplaces:
					if int(free[id])<=0 or int(home.commute)<0 or workplaces[id].commute!=home.commute:continue
					var job:Dictionary=workplaces[id]
					var dist:=Vector2(home.x,home.z).distance_squared_to(Vector2(job.x,job.z))
					if dist<best:best=dist;selected=id
			person.job=selected
			if not selected.is_empty():free[selected]=int(free[selected])-1

func _stats(active_plots:Dictionary)->void:
	total=0;working=0;employed=0;capacity=0;accessible_capacity=0;jobs=0;ages=Vector4i.ZERO
	resident_count.clear();vacancy.clear()
	var happiness:=0.0
	for id in homes:
		var h:Dictionary=homes[id]
		capacity+=int(h.capacity)
		if h.eligible:accessible_capacity+=int(h.capacity)
		vacancy[id]=int(h.capacity);resident_count[id]=0
	for h in households.values():
		var n:int=h.members.size()
		if not homes.has(h.home):continue
		total+=n;resident_count[h.home]=int(resident_count.get(h.home,0))+n;vacancy[h.home]=int(vacancy[h.home])-n
		for p in h.members:
			var a:float=p.age
			var group:=0 if a<12 else (1 if a<18 else (2 if a<65 else 3))
			ages[group]+=1
			if group==2:
				working+=1
				if not str(p.job).is_empty():employed+=1
			happiness+=float(p.happy)
	for t in pending:
		if vacancy.has(t.home):vacancy[t.home]=int(vacancy[t.home])-t.members.size()
	var commercial_jobs:=0;var industry_jobs:=0
	for p in workplaces.values():
		jobs+=int(p.capacity)
		if str(p.kind).begins_with("com") or p.kind=="shop":commercial_jobs+=int(p.capacity)
		elif not CIVIC_DATA.has(str(p.kind)):industry_jobs+=int(p.capacity)
	var future_homes:=0;var future_com:=0;var future_ind:=0
	for p in active_plots.values():
		if not p.started or float(p.progress)>=1.0:continue
		future_homes+=_home_capacity(p)
		if str(p.kind).begins_with("com"):future_com+=_job_capacity(p)
		if p.kind=="ind_low":future_ind+=_job_capacity(p)
	var free_home:=maxi(0,capacity-total+future_homes)
	var r:=clampi(roundi(92.0-float(free_home)*0.9+float(total)*0.11),0,100)
	var c:=clampi(roundi(32.0+float(total)*0.65-float(commercial_jobs+future_com)*2.1),0,100)
	var i:=clampi(roundi(28.0+float(working)*0.8-float(industry_jobs+future_ind)*2.0),0,100)
	if total>=MAX_RESIDENTS:r=0
	demand=Vector3i(r,c,i)
	satisfaction=roundi(happiness/total) if total>0 else 75

func can_start(kind:String)->bool:
	if kind.begins_with("res"):return demand.x>15
	if kind.begins_with("com"):return demand.y>12
	if kind=="ind_low":return demand.z>12
	return true

func _day_tick()->void:
	for id in households.keys():
		var h:Dictionary=households[id]
		var home:Dictionary=homes.get(h.home,{})
		if home.is_empty():continue
		var service:Array=home.service
		var polluted:bool=home.get("polluted",false)
		var air:float=home.get("air_pollution",0.0)
		var happy_target:=80-(16 if polluted else 0)-roundi(air*13)+(7 if service[1] else -15)+(6 if service[0] else -22)+(5 if service[2] else -20)
		var access:Dictionary=civic_coverage.get(h.home,{})
		if total>=50:
			happy_target+=roundi(5.0*float(access.get("security",0.0))+4.0*float(access.get("fire",0.0))+3.0*float(access.get("administration",0.0))+2.0*float(access.get("library",0.0))-6.0*(1.0-float(access.get("garbage",0.0)))-5.0)
		var adults:=0
		for idx in range(h.members.size()-1,-1,-1):
			var p:Dictionary=h.members[idx]
			p.age=float(p.age)+0.02 # 50 simulated days per year.
			p.happy=clampi(roundi(lerpf(float(p.happy),happy_target-(12 if float(p.age)>=18 and float(p.age)<65 and str(p.job).is_empty() else 0),0.2)),0,100)
			p.health=clampi(int(p.health)+(-2 if polluted else (-1 if air>0.6 else (1 if service[0] and service[1] else -1))),15,100)
			if float(access.get("health",0.0))>0.4:p.health=mini(100,int(p.health)+1)
			var age:float=p.age
			if age>=6 and age<12 and float(access.get("primary",0.0))>0.5:p.education=maxi(1,int(p.education))
			elif age>=12 and age<18 and float(access.get("secondary",0.0))>0.5 and age>=15:p.education=maxi(2,int(p.education))
			elif age>=18 and age<25 and float(access.get("higher",0.0))>0.5 and age>=22:p.education=maxi(3,int(p.education))
			if float(p.age)>75 and rng.randf()<0.0015+maxf(0.0,float(p.age)-80)*0.001:
				h.members.remove_at(idx);deaths+=1;death_events[h.home]=int(death_events.get(h.home,0))+1
			elif float(p.age)>=20 and float(p.age)<45:adults+=1
		if h.members.is_empty():households.erase(id);continue
		if adults>=2 and int(vacancy.get(h.home,0))>0 and total<MAX_RESIDENTS and rng.randf()<0.004:
			h.members.append(_person(0.0,rng.randi_range(0,1)));births+=1
			vacancy[h.home]=int(vacancy[h.home])-1;total+=1
		var unhappy:=0
		for p in h.members:
			if int(p.happy)<40:unhappy+=1
		if unhappy==h.members.size() and rng.randf()<0.08:
			moved_out+=h.members.size();households.erase(id)
	_assign_jobs()

func tick(seconds:float,active_plots:Dictionary,advance_pending:bool=true)->void:
	arrivals_changed=false
	hour+=seconds*24.0/DAY_SECONDS
	while hour>=24.0:
		hour-=24.0;day+=1;_day_tick()
	for i in range(pending.size()-1,-1,-1):
		var t:Dictionary=pending[i]
		if advance_pending:t.progress=minf(1.0,float(t.progress)+seconds/maxf(12.0,float(t.duration)))
		if float(t.progress)>=1:
			if homes.has(t.home) and not homes[t.home].eligible:continue
			if homes.has(t.home) and homes[t.home].eligible and total+t.members.size()<=MAX_RESIDENTS:
				serial+=1
				households[str(serial)]={"home":t.home,"members":t.members};moved_in+=t.members.size()
			pending.remove_at(i);arrivals_changed=true
	if arrivals_changed:_assign_jobs()
	_stats(active_plots)
	tick_clock+=seconds
	if tick_clock>=2.2 and pending.size()<MAX_ARRIVALS and total<MAX_RESIDENTS:
		tick_clock=0.0
		var best:=""
		var score:=-INF
		for id in homes:
			if homes[id].eligible and int(vacancy.get(id,0))>0:
				var rank:=float(vacancy[id])/maxf(1.0,float(homes[id].capacity))*100.0-float(homes[id].route.size())*0.15
				if rank>score:best=id;score=rank
		if not best.is_empty():
			var h:Dictionary=homes[best]
			var route:Array=h.route
			var length:=0.0
			for j in range(route.size()-1):length+=Vector2(route[j]).distance_to(Vector2(route[j+1]))
			var members:=_family(mini(int(vacancy[best]),MAX_RESIDENTS-total))
			pending.append({"home":best,"members":members,"route":route,"length":length,"duration":clampf(length/44.0,12.0,100.0),"progress":0.0})
			arrivals_changed=true
			_stats(active_plots)

func snapshot()->Dictionary:
	var trips:Array=[]
	for t in pending:trips.append({"home":t.home,"members":t.members.duplicate(true),"duration":t.duration,"progress":t.progress})
	return {"households":households.duplicate(true),"pending":trips,"serial":serial,"person_serial":person_serial,"day":day,"hour":hour,"moved_in":moved_in,"moved_out":moved_out,"births":births,"deaths":deaths,"death_events":death_events.duplicate(),"rng_state":str(rng.state)}

func restore(data:Dictionary)->void:
	households=data.get("households",{}) if data.get("households",{}) is Dictionary else {}
	pending=data.get("pending",[]) if data.get("pending",[]) is Array else []
	serial=int(data.get("serial",0));person_serial=int(data.get("person_serial",0))
	day=int(data.get("day",1));hour=float(data.get("hour",8.0))
	moved_in=int(data.get("moved_in",0));moved_out=int(data.get("moved_out",0));births=int(data.get("births",0));deaths=int(data.get("deaths",0))
	death_events=data.get("death_events",{}).duplicate()
	if data.has("rng_state"):rng.state=int(str(data.rng_state))
