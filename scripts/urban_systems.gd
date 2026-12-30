extends RefCounted
## City-wide simulation. All values are balancing units. Persistent state is independent
## of the map view; only a bounded sample is rendered by construction.
const CELL:=250.0
const TRANSIT:={ "bus":{"name":"公交","stop":800,"meter":0.0,"capacity":40,"speed":9.0,"reach":190.0,"maintenance":12,"fare":2},
	"metro":{"name":"地铁","stop":6500,"meter":16.0,"capacity":200,"speed":25.0,"reach":360.0,"maintenance":45,"fare":3},
	"rail":{"name":"铁路","stop":8500,"meter":22.0,"capacity":280,"speed":32.0,"reach":470.0,"maintenance":55,"fare":4}}
const POLICIES:=["free_transit","green","low_tax","education"]
const GEO=preload("res://scripts/road_geometry.gd")
var districts:Dictionary={}
var district_cells:Dictionary={}
var district_serial:=0
var selected_district:=""
var district_stats:Dictionary={}
var lines:Dictionary={}
var line_serial:=0
var line_draft:Array=[]
var line_kind:="bus"
var taxi_enabled:=false
var mobility:Dictionary={}
var mode_by_person:Dictionary={}
var trips:Array=[]
var transit_links:Dictionary={}
var income_hour:=0
var cost_hour:=0
var fare_total:=0
var total_rides:=0
var failed_rides:=0
var resource_stock:Dictionary={}
var extraction_total:=0
var city_stats:Dictionary={}
var history:Array=[]
var property:Dictionary={}
var loan_balance:=0
var loan_paid:=0
var loan_interest:=0
var last_hour:=-1
var last_day:=-1
var last_loan_slot:=-1
var line_revision:=0
var selected_layer:="none"
var traffic:Dictionary={}
var weather:="晴朗"
var weather_amount:=0.0
var weather_target:=0.0
var last_weather_slot:=-1

func point(p:Dictionary)->Vector2:return Vector2(float(p.x),float(p.z))
func key(p:Vector2)->String:return "%d:%d"%[floori(p.x/CELL),floori(p.y/CELL)]
func center(k:String)->Vector2:
	var a:=k.split(":")
	return Vector2((int(a[0])+0.5)*CELL,(int(a[1])+0.5)*CELL) if a.size()==2 else Vector2.ZERO
func district_at(p:Vector2)->String:return str(district_cells.get(key(p),""))
func policy(p:Vector2,id:String)->bool:
	var d:Dictionary=districts.get(district_at(p),{})
	return bool(d.get("policies",{}).get(id,false))
func create_district()->String:
	district_serial+=1
	var id:=str(district_serial)
	districts[id]={"name":"行政区 "+id,"policies":{}}
	selected_district=id
	return id
func paint_district(p:Vector2,erase:bool=false)->void:
	if erase:district_cells.erase(key(p));return
	if not districts.has(selected_district):create_district()
	district_cells[key(p)]=selected_district
func set_policy(id:String,name:String,active:bool)->void:
	if districts.has(id) and name in POLICIES:districts[id].policies[name]=active

func borrow(city,amount:int)->bool:
	if amount<=0 or loan_balance+amount>120000 or city.funds+amount>100000000:return false
	loan_balance+=amount;city.funds+=amount;return true
func repay(city,amount:int)->int:
	var n:=mini(loan_balance,mini(maxi(0,amount),city.funds))
	loan_balance-=n;city.funds-=n;loan_paid+=n;return n
func loan_charge(city,slot:int)->void:
	if slot<=last_loan_slot:return
	last_loan_slot=slot
	if loan_balance<=0:return
	var interest:=maxi(1,ceili(float(loan_balance)*0.00012))
	loan_balance+=interest;loan_interest+=interest
	repay(city,mini(loan_balance,maxi(interest,ceili(float(loan_balance)*0.001))))

func resource_at(p:Vector2)->Vector3i:
	# Deterministic resource fields. Fertile river plain, mineral hills, forest.
	var fert:=clampi(roundi(65+28*sin(p.x/690.0)+18*cos(p.y/820.0)),0,100)
	var ore:=clampi(roundi(38+45*sin((p.x+p.y)/830.0)-18*cos(p.y/390.0)),0,100)
	var wood:=clampi(roundi(52+36*cos(p.x/460.0)*sin(p.y/850.0)),0,100)
	return Vector3i(fert,ore,wood)
func resource_remaining(p:Vector2)->int:
	return int(resource_stock.get(key(p),resource_at(p).y*80))
func extract(p:Vector2,wanted:int)->int:
	var k:=key(p);var n:=mini(maxi(0,wanted),resource_remaining(p))
	resource_stock[k]=resource_remaining(p)-n;extraction_total+=n
	return n

# Independent resource stocks prevent forestry/mining extraction from sharing one reserve.
func industry_resource(p:Vector2,sector:String)->int:
	var fields:=resource_at(p)
	return fields.x if sector=="farming" else (fields.z if sector=="forestry" else fields.y)

func industry_remaining(p:Vector2,sector:String)->int:
	if sector=="mining":return resource_remaining(p)
	if sector=="farming":return industry_resource(p,sector)*100
	return int(resource_stock.get("forest:"+key(p),industry_resource(p,sector)*70))

func extract_industry(p:Vector2,sector:String,wanted:int)->int:
	var quality:=industry_resource(p,sector)
	if quality<35:return 0
	var amount:=mini(maxi(0,wanted),maxi(1,roundi(float(wanted)*quality/100.0)))
	if sector=="mining":return extract(p,amount)
	if sector=="forestry":
		amount=mini(amount,industry_remaining(p,sector))
		resource_stock["forest:"+key(p)]=industry_remaining(p,sector)-amount
	extraction_total+=amount
	return amount

func stop_plan(city,p:Vector2)->Dictionary:
	var r:int=city.network.nearest(p,34.0,true)
	if r<0:return {}
	var stations:Array=city.network.frontage(r,p)
	if stations.is_empty():return {}
	var s:Dictionary=stations[0];var e:Dictionary=city.network.edges[s.edge]
	var a:Vector2=city.network.nodes[e.a];var b:Vector2=city.network.nodes[e.b];var d:Vector2=(b-a).normalized()
	if float(e.length)<30:return {}
	var at:=clampf(float(s.distance),minf(18.0,float(e.length)*0.35),float(e.length)-minf(18.0,float(e.length)*0.35))
	var q:=a+d*at
	var side:=1.0 if (p-q).dot(Vector2(-d.y,d.x))>=0 else -1.0
	var loc:=q+Vector2(-d.y,d.x)*side*(float(city.roads[r].width)*0.5+2.5)
	if not city._land(loc):return {}
	return {"point":[loc.x,loc.y],"road":r,"road_point":[q.x,q.y],"component":city.network.commute_component(r,q)}
func _sp(v:Array)->Vector2:return Vector2(float(v[0]),float(v[1]))
func add_stop(city,p:Vector2,kind:String)->String:
	if not TRANSIT.has(kind):return "未知线路类型"
	if line_kind!=kind:line_draft.clear();line_kind=kind
	var s:=stop_plan(city,p)
	if s.is_empty():return "站点必须贴近可通行的城市道路"
	if line_draft.size()>=12:return "每条线路最多十二站"
	for old in line_draft:
		if _sp(old.point).distance_to(_sp(s.point))<45:return "两个站点距离太近"
	line_draft.append(s)
	return "%s · 已选 %d 站 · 至少两站后确认"%[TRANSIT[kind].name,line_draft.size()]

func _bus_route(city,stops:Array)->Array:
	# Fix one direction at every station so intermediate legs meet the same
	# directed edge and station. Try both directions of the first station.
	var front:Array=[]
	for s in stops:
		var a:Array=city.network.frontage(int(s.road),_sp(s.road_point))
		if a.is_empty():return []
		front.append(a)
	for first in front[0]:
		var legs:Array=[];var current:Dictionary=first;var valid:=true
		for i in range(1,stops.size()+1):
			var best:Dictionary={};var chosen:Dictionary={}
			var ends:Array=[first] if i==stops.size() else front[i]
			for dest in ends:
				var plan:Dictionary=city.network.station_route(current,dest)
				if not plan.is_empty() and (best.is_empty() or float(plan.length)<float(best.length)):best=plan;chosen=dest
			if best.is_empty():valid=false;break
			legs.append(best);current=chosen
		if valid:return legs
	return []

func _refresh_line(city,line:Dictionary)->void:
	var valid:=true;var updated:Array=[]
	for s in line.stops:
		var v:=stop_plan(city,_sp(s.point))
		if v.is_empty() or _sp(v.point).distance_to(_sp(s.point))>35.0:valid=false;break
		updated.append(v)
	line.active=valid;line.legs=[];line.length=0.0
	if not valid:return
	line.stops=updated
	if line.kind=="bus":
		line.legs=_bus_route(city,updated);line.active=not line.legs.is_empty()
		for l in line.legs:line.length+=float(l.length)
	else:
		for i in range(updated.size()-1):line.length+=_sp(updated[i].point).distance_to(_sp(updated[i+1].point))*2.0
	line.active=line.active and float(line.length)>30.0

func confirm_line(city)->String:
	if line_draft.size()<2:return "至少选择两个有效站点"
	if lines.size()>=24:return "已达到移动端线路上限"
	var line:Dictionary={"kind":line_kind,"stops":line_draft.duplicate(true),"riders":0,"total":0,"active":true,"legs":[],"length":0.0,"frequency":1}
	_refresh_line(city,line)
	if not line.active:return "道路方向不连通，无法形成可往返线路"
	var spec:Dictionary=TRANSIT[line_kind]
	var cost:=int(spec.stop)*line_draft.size()+ceili(float(line.length)*float(spec.meter)*0.5)
	if city.funds<cost:return "资金不足 · 建设费用 %d"%cost
	city.funds-=cost;line_serial+=1;line.name=spec.name+" "+str(line_serial);line.cost=cost
	lines[str(line_serial)]=line;line_draft.clear();line_revision+=1
	_refresh_links(city)
	return "%s 建设成功 · 费用 %d"%[line.name,cost]
func remove_line(city,id:String)->void:
	if not lines.has(id):return
	lines.erase(id);line_revision+=1;_refresh_links(city)
func rebuild_lines(city)->void:
	for line in lines.values():_refresh_line(city,line)
	line_revision+=1;_refresh_links(city)
func _refresh_links(city)->void:
	transit_links.clear()
	for line in lines.values():
		if not line.active:continue
		for a in line.stops:
			for b in line.stops:
				if int(a.component)>=0 and int(b.component)>=0 and a.component!=b.component:
					transit_links["%d:%d"%[a.component,b.component]]=true
	city.demography.transit_links=transit_links.duplicate()
	city.demography.urban_ref=self
func line_for(a:Vector2,b:Vector2)->String:
	var best:="";var cost:=INF
	for id in lines:
		var l:Dictionary=lines[id]
		if not l.active:continue
		var reach:float=TRANSIT[l.kind].reach
		var from:=-1;var to:=-1;var da:=reach;var db:=reach
		for i in range(l.stops.size()):
			var p:=_sp(l.stops[i].point)
			if p.distance_to(a)<da:from=i;da=p.distance_to(a)
			if p.distance_to(b)<db:to=i;db=p.distance_to(b)
		if from<0 or to<0 or from==to:continue
		var ride:=0.0
		for i in range(mini(from,to),maxi(from,to)):ride+=_sp(l.stops[i].point).distance_to(_sp(l.stops[i+1].point))
		var t:float=(da+db)/1.4+ride/float(TRANSIT[l.kind].speed)+40.0
		if t<cost:cost=t;best=id
	return best

func _mobility_hour(city,slot:int)->void:
	var d=city.demography;var hour:=slot%24
	income_hour=0;cost_hour=0
	for i in range(trips.size()-1,-1,-1):
		var t:Dictionary=trips[i]
		if int(t.due)>slot:continue
		if lines.has(t.line) and lines[t.line].active:total_rides+=1;lines[t.line].total+=1
		else:failed_rides+=1
		trips.remove_at(i)
	for line in lines.values():
		if line.active:cost_hour+=int(TRANSIT[line.kind].maintenance)*int(line.frequency)
	if taxi_enabled:cost_hour+=9
	# Morning work/school and evening return.
	var city_trip_hour:bool=hour==7 or hour==17
	if not city_trip_hour:return
	for line in lines.values():line.riders=0
	mobility={"walk":0,"car":0,"bus":0,"metro":0,"rail":0,"taxi":0,"unserved":0,"trips":0}
	mode_by_person.clear()
	for family in d.households.values():
		var home:Dictionary=d.homes.get(family.home,{})
		if home.is_empty():continue
		for person in family.members:
			var target:String=str(person.get("school",""))
			if target.is_empty():target=str(person.get("job",""))
			if target.is_empty():target=str(person.get("destination",""))
			var dest:Dictionary=d.workplaces.get(target,{})
			if dest.is_empty():continue
			var a:=point(home);var b:=point(dest)
			var distance:=a.distance_to(b)
			var mode:="unserved"
			var id:=line_for(a,b)
			var road_access:bool=int(home.commute)>=0 and int(home.commute)==int(dest.commute)
			if distance<180.0 and road_access:mode="walk"
			elif not id.is_empty():
				var l:Dictionary=lines[id];var spec:Dictionary=TRANSIT[l.kind]
				if int(l.riders)<int(spec.capacity)*int(l.frequency) and trips.size()<6000:
					var fare:=0 if policy(a,"free_transit") else int(spec.fare)
					if int(person.wallet)>=fare:
						person.wallet-=fare;income_hour+=fare;fare_total+=fare;l.riders+=1;mode=l.kind
						trips.append({"person":int(person.id),"line":id,"due":slot+maxi(1,ceili(distance/float(spec.speed*3600)))})
			if mode=="unserved" and road_access:
				if taxi_enabled and distance>350.0 and int(person.wallet)>=5 and int(mobility.taxi)<24 and posmod(int(person.id),4)==0:
					mode="taxi";person.wallet-=5;income_hour+=5;fare_total+=5
				else:mode="car"
			mobility[mode]+=1;mobility.trips+=1;mode_by_person[int(person.id)]=mode
			person.travel_mode=mode

func _property_day(city)->bool:
	var changed:=false;var d=city.demography
	var live:Dictionary={}
	for id in city.development.completed_plots():
		var z:Dictionary=city.development.plots[id];var position:=point(z)
		var state:Dictionary=property.get(id,{"level":int(z.get("level",1)),"bad_days":0,"good_days":0,"abandoned":false,"value":40})
		var service:Array=city.utilities.zone_service.get(id,[false,false,false])
		var available:bool=service[0] and service[1] and service[2]
		var resident:bool=str(z.kind).begins_with("res")
		var cap:=int(d.homes.get(id,{}).get("capacity",0)) if resident else int(d.workplaces.get(id,{}).get("capacity",0))
		var people:=int(d.resident_count.get(id,0)) if resident else int(d.staff_counts.get(id,0))
		var coverage:Dictionary=city.civic.home_service.get(id,{})
		var pollution:float=city.utilities.air_pollution_at(position)
		var value:=36.0+(20.0 if available else -16.0)+float(coverage.get("health",0))*9+float(coverage.get("security",0))*7-22.0*pollution
		var near_transit:=false
		for line in lines.values():
			if line.active:
				for stop in line.stops:
					if position.distance_to(_sp(stop.point))<float(TRANSIT[line.kind].reach):near_transit=true;break
		if near_transit:value+=12
		if policy(position,"green"):value+=6
		var tax:float=city.economy.rates.res if resident else city.economy.rates.com if str(z.kind).begins_with("com") else (city.economy.rates.office if z.kind=="office" else city.economy.rates.ind)
		value-=maxf(0.0,tax-10.0)*1.6
		state.value=clampi(roundi(value),0,100)
		var occupancy:=float(people)/maxi(1,cap)
		var educated:=int(d.educated_home.get(id,0)) if resident else int(d.educated_job.get(id,0))
		var skilled_share:=float(educated)/maxi(1,people)
		var happy:=int(d.home_happiness.get(id,75)) if resident else 75
		var firm:Dictionary=city.society.companies.get(city.society._key(z),{})
		var failed_firm:=not firm.is_empty() and int(firm.get("closed_until",0))>_now(city)
		state.vacancy_days=int(state.get("vacancy_days",0))+1 if people==0 else 0
		var demanded:int=d.zone_demand.get(z.kind,0)
		var vacant_too_long:bool=int(state.vacancy_days)>=8 and (demanded<20 or not available or failed_firm)
		if (not available or failed_firm or vacant_too_long) and people==0:
			state.bad_days+=1;state.good_days=0
		elif available and (occupancy>=0.60 or (state.abandoned and demanded>=20 and not failed_firm)):
			state.good_days+=1;state.bad_days=0
		else:state.good_days=0;state.bad_days=maxi(0,int(state.bad_days)-1)
		if not state.abandoned and int(state.bad_days)>=5 and people==0:state.abandoned=true;changed=true
		if state.abandoned and available and demanded>=20 and not failed_firm and int(state.good_days)>=3:state.abandoned=false;state.good_days=0;changed=true
		var healthy_business:=resident or (not failed_firm and not firm.is_empty() and int(firm.get("cash",0))>=maxi(20,people*3))
		var upgrade_quality:=available and int(state.value)>=64 and occupancy>=0.60 and happy>=60 and healthy_business
		# Higher levels require at least some skilled occupants/workers. Keep
		# the existing three-level progression and artwork compatible.
		if int(state.level)>=2 and skilled_share<0.22:upgrade_quality=false
		state.quality_days=int(state.get("quality_days",0))+1 if upgrade_quality else 0
		var distressed:=not available or failed_firm or happy<45 or (occupancy<0.35 and demanded<20)
		state.distress_days=int(state.get("distress_days",0))+1 if distressed else maxi(0,int(state.get("distress_days",0))-1)
		if not state.abandoned and int(state.quality_days)>=4 and int(state.level)<3:
			state.level+=1;state.quality_days=0;changed=true
		if not state.abandoned and int(state.level)>1 and int(state.distress_days)>=6:
			var lower:Dictionary=z.duplicate();lower.level=int(state.level)-1
			var safe:bool=not resident or (people<=d._home_capacity(lower) and int(d.family_count.get(id,0))<=maxi(1,ceili(float(d._home_capacity(lower))/4.0)))
			if safe:state.level-=1;state.distress_days=0;changed=true
		z.level=int(state.level);z.abandoned=bool(state.abandoned)
		live[id]=state
	property=live
	return changed
func _now(city)->int:return city.demography.day*24+int(city.demography.hour)
func collect_stats(city)->void:
	var d=city.demography
	district_stats.clear()
	for id in districts:district_stats[id]={"population":0,"jobs":0,"homes":0,"value":0,"lots":0,"happy":0,"garbage":0}
	for id in d.homes:
		var h:Dictionary=d.homes[id];var district:=district_at(point(h))
		if not district_stats.has(district):continue
		var stat:Dictionary=district_stats[district];stat.population+=int(d.resident_count.get(id,0));stat.homes+=int(h.capacity);stat.garbage+=int(city.civic.garbage_waiting.get(id,0))
	for w in d.workplaces.values():
		var district:=district_at(point(w))
		if district_stats.has(district):district_stats[district].jobs+=int(w.capacity)
	for id in property:
		if not city.development.plots.has(id):continue
		var district:=district_at(point(city.development.plots[id]))
		if district_stats.has(district):district_stats[district].value+=int(property[id].value);district_stats[district].lots+=1
	for f in d.households.values():
		if not d.homes.has(f.home):continue
		var district:=district_at(point(d.homes[f.home]))
		if district_stats.has(district):
			for p in f.members:district_stats[district].happy+=int(p.happy)
	traffic.clear()
	for car in city.cars:
		if car.has("parked") or car.has("access") or int(car.get("edge",-1))<0 or int(car.edge)>=city.network.edges.size():continue
		var road:int=city.network.edges[int(car.edge)].road
		if not traffic.has(road):traffic[road]={"count":0,"slow":0}
		traffic[road].count+=1
		if float(car.velocity)<3.0:traffic[road].slow+=1
	var jam:=0
	for r in traffic:
		var t:Dictionary=traffic[r]
		t.ratio=clampf(float(t.slow)/maxi(1,int(t.count)),0,1);jam+=int(t.slow)
		city.network.road_load[r]=float(t.ratio)
	for r in city.network.road_load.keys():
		if not traffic.has(r):city.network.road_load.erase(r)
	var abandoned:=0;var upgraded:=0;var value:=0
	for p in property.values():
		if p.abandoned:abandoned+=1
		if int(p.level)>1:upgraded+=1
		value+=int(p.value)
	city_stats={"population":d.total,"employed":d.employed,"jobs":d.jobs,"housing":d.capacity,"happiness":d.satisfaction,"average_value":roundi(float(value)/maxi(1,property.size())),"abandoned":abandoned,"upgraded":upgraded,"traffic_stopped":jam,"vehicles":city.cars.size(),"cash":city.funds,"net":int(city.economy.last.get("net",0)),"garbage":city.civic.garbage_backlog,"transit":total_rides,"debt":loan_balance}
func tick(city)->bool:
	var slot:=_now(city)
	if last_hour<0:last_hour=slot-1
	var changed:=false
	if last_day<0:last_day=city.demography.day
	if slot>last_hour:
		for h in range(maxi(last_hour+1,slot-23),slot+1):
			_mobility_hour(city,h);loan_charge(city,h)
			if last_weather_slot<0 or h-last_weather_slot>=6:
				last_weather_slot=h
				var v:=posmod(hash(h*73+19),10)
				weather="晴朗" if v<5 else ("多云" if v<8 else "降雨")
				weather_target=0.0 if v<5 else (0.36 if v<8 else 0.75)
		last_hour=slot
		if city.demography.day>last_day:
			last_day=city.demography.day;changed=_property_day(city)
			collect_stats(city)
			history.append({"day":last_day,"population":city.demography.total,"funds":city.funds,"jobs":city.demography.employed,"happiness":city.demography.satisfaction})
			if history.size()>90:history.pop_front()
	collect_stats(city)
	return changed
func snapshot()->Dictionary:
	return {"districts":districts.duplicate(true),"cells":district_cells.duplicate(),"district_serial":district_serial,"selected_district":selected_district,"lines":lines.duplicate(true),"line_serial":line_serial,"taxi":taxi_enabled,"trips":trips.duplicate(true),"total_rides":total_rides,"failed_rides":failed_rides,"fare_total":fare_total,"resource_stock":resource_stock.duplicate(),"extraction":extraction_total,"property":property.duplicate(true),"history":history.duplicate(true),"loan_balance":loan_balance,"loan_paid":loan_paid,"loan_interest":loan_interest,"last_hour":last_hour,"last_day":last_day,"last_loan_slot":last_loan_slot,"weather":weather,"weather_target":weather_target,"last_weather_slot":last_weather_slot}
func restore(s:Dictionary)->void:
	districts=s.get("districts",{}).duplicate(true);district_cells=s.get("cells",{}).duplicate();selected_district=str(s.get("selected_district",""));district_serial=int(s.get("district_serial",0))
	lines=s.get("lines",{}).duplicate(true);line_serial=int(s.get("line_serial",0));line_draft.clear();taxi_enabled=bool(s.get("taxi",false))
	trips=s.get("trips",[]).duplicate(true);total_rides=int(s.get("total_rides",0));failed_rides=int(s.get("failed_rides",0));fare_total=int(s.get("fare_total",0))
	resource_stock=s.get("resource_stock",{}).duplicate();extraction_total=int(s.get("extraction",0));property=s.get("property",{}).duplicate(true);history=s.get("history",[]).duplicate(true)
	loan_balance=int(s.get("loan_balance",0));loan_paid=int(s.get("loan_paid",0));loan_interest=int(s.get("loan_interest",0));last_hour=int(s.get("last_hour",-1));last_day=int(s.get("last_day",-1));last_loan_slot=int(s.get("last_loan_slot",-1))
	weather=str(s.get("weather","晴朗"));weather_target=float(s.get("weather_target",0));weather_amount=weather_target;last_weather_slot=int(s.get("last_weather_slot",-1));mode_by_person.clear();mobility.clear();income_hour=0;cost_hour=0
	traffic.clear();city_stats.clear();selected_layer="none"
