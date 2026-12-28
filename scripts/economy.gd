extends RefCounted
## Hourly city budget. New and migrated cities start billing at the next hour.
const CIVIC_DATA=preload("res://scripts/civic_catalog.gd")
const RATE_KEYS:=["res","com","ind","office"]
const MAINTENANCE:={"pump":5,"sewage":8,"power":10,"wind":5,"diesel":12,"intake":5,"water_house":7,"outfall":4,"recycling":14,"water_tower":5,"coal":28}
var rates:Dictionary={"res":10,"com":10,"ind":10,"office":10}
var last_slot:=-1
var last:Dictionary={}
var today:Dictionary={}
var yesterday:Dictionary={}
var ledger_day:=-1
var unpaid:=0
var service_funding:=100

func slot(d)->int:return d.day*24+int(d.hour)

func initialize(d)->void:
	last_slot=slot(d);ledger_day=d.day

func budget(city)->Dictionary:
	var d=city.demography
	var commercial:=0;var industrial:=0;var office:=0
	for household in d.households.values():
		for person in household.members:
			var job:Dictionary=d.workplaces.get(str(person.get("job","")),{})
			if job.is_empty():continue
			if str(job.kind).begins_with("com") or job.kind=="shop":commercial+=1
			elif job.kind=="office":office+=1
			elif not CIVIC_DATA.has(str(job.kind)):industrial+=1
	var road_cost:=0.0
	for i in range(city.roads.size()):
		var road:Dictionary=city.roads[i]
		if road.get("starter",false):continue
		road_cost+=city.network.route_length(city.network.road_paths[i])*(0.014 if str(road.kind).begins_with("highway") else 0.008)*float(road.width)/12.0
	for pipe in city.pipes:
		road_cost+=Vector2(float(pipe.a[0]),float(pipe.a[1])).distance_to(Vector2(float(pipe.b[0]),float(pipe.b[1])))*0.004
	for wire in city.power_lines:road_cost+=float(wire.get("length",0))*0.006
	var service:=0;var fuel:=0
	var fossils:Dictionary={};var green:Dictionary={}
	for i in city.utilities.facility_state:
		var f:Dictionary=city.utilities.facility_state[i]
		if int(f.component)<0:continue
		var g:String=city.utilities.e_key(int(f.component))
		if f.kind in ["coal","diesel"]:
			fossils[g]=int(fossils.get(g,0))+int(city.utilities.SOURCE_CAP[f.kind].z)
		elif f.kind in ["wind","power"]:green[g]=int(green.get(g,0))+int(f.output)
	for i in range(city.buildings.size()):
		var kind:String=city.buildings[i].kind
		service+=int(MAINTENANCE.get(kind,0))
		if CIVIC_DATA.has(kind):service+=ceili(float(CIVIC_DATA.TYPES[kind].maintenance)*service_funding/100.0)
		if kind in ["diesel","coal"]:
			var f:Dictionary=city.utilities.facility_state.get(i,{})
			if int(f.get("component",-1))<0:continue
			var g:String=city.utilities.e_key(int(f.component))
			var used:int=int(city.utilities.components.get(g,0))-int(city.utilities.remaining.get(g,0))
			var demand:=maxi(0,used-int(green.get(g,0)))
			var spare:=maxi(0,int(city.utilities.local_supply.get(g,0))-used)
			demand+=mini(spare,int(city.utilities.electric_external.get(g,0)))
			var utilization:=clampf(float(demand)/maxi(1,int(fossils.get(g,1))),0.0,1.0)
			fuel+=ceili((100.0 if kind=="coal" else 35.0)*lerpf(0.12,1.0,utilization))
	var b:Dictionary={"res":roundi(float(d.total)*0.9*float(rates.res)/10.0),"com":roundi(float(commercial)*3.5*float(rates.com)/10.0),"ind":roundi(float(industrial)*4.0*float(rates.ind)/10.0),"office":roundi(float(office)*3.5*float(rates.office)/10.0),"roads":ceili(road_cost),"services":service,"fuel":fuel}
	if not city.society.last.is_empty():
		b.com=roundi(float(city.society.last.get("commercial_sales",0))*float(rates.com)/100.0)
		var office_sales:int=city.society.last.get("office_sales",0)
		b.office=roundi(float(office_sales)*float(rates.office)/100.0)
		b.ind=roundi(float(maxi(0,int(city.society.last.get("industrial_sales",0))-office_sales))*float(rates.ind)/100.0)
	# District tax discount is local; town-wide commercial taxes are on recorded sales.
	var discount:=0
	for h in d.households.values():
		var home:Dictionary=d.homes.get(h.home,{})
		if not home.is_empty() and city.urban.policy(Vector2(home.x,home.z),"low_tax"):discount+=roundi(float(h.members.size())*0.3*float(rates.res)/10.0)
	b.res=maxi(0,int(b.res)-discount)
	b.transit=int(city.urban.income_hour);b.transit_cost=int(city.urban.cost_hour)
	b.policy_cost=0
	for id in city.urban.districts:
		var pol:Dictionary=city.urban.districts[id].policies
		if pol.get("green",false):b.policy_cost+=3
		if pol.get("education",false):b.policy_cost+=4
	b.power_export=roundi(float(city.utilities.export_power)*0.035);b.power_import=roundi(float(city.utilities.import_power)*0.065)
	b.income=int(b.res)+int(b.com)+int(b.ind)+int(b.office)+int(b.transit)+int(b.power_export)
	b.expenses=int(b.roads)+int(b.services)+fuel+int(b.transit_cost)+int(b.policy_cost)+int(b.power_import)
	b.net=int(b.income)-int(b.expenses)
	return b

func settle(city)->bool:
	var now:=slot(city.demography)
	if last_slot<0:initialize(city.demography);return false
	if now<=last_slot:return false
	# Normal play steps less than one hour. Catch up safely if the clock is advanced.
	var b:=budget(city)
	for hour_slot in range(maxi(last_slot+1,now-23),now+1):
		var day:=int(hour_slot/24)
		if ledger_day!=day:yesterday=today.duplicate();today.clear();ledger_day=day
		var available:int=city.funds+int(b.income)
		city.fuel_enabled=available>=int(b.fuel)
		var fuel_paid:int=int(b.fuel) if city.fuel_enabled else 0
		var upkeep:int=int(b.roads)+int(b.services)+int(b.transit_cost)+int(b.policy_cost)+int(b.power_import)
		var upkeep_paid:=mini(upkeep,maxi(0,available-fuel_paid))
		var paid:=fuel_paid+upkeep_paid
		var missed:int=int(b.expenses)-paid
		unpaid+=missed
		city.funds=clampi(available-paid,0,100000000)
		last=b.duplicate();last["paid"]=paid;last["unpaid"]=missed;last["net"]=int(b.income)-paid
		for key in last:today[key]=int(today.get(key,0))+int(last[key])
	last_slot=now
	city.fuel_billed_hour=now
	return true

func set_rate(key:String,rate:int)->void:
	if RATE_KEYS.has(key):rates[key]=clampi(rate,0,20)

func snapshot()->Dictionary:
	return {"rates":rates.duplicate(),"last_slot":last_slot,"last":last.duplicate(),"today":today.duplicate(),"yesterday":yesterday.duplicate(),"ledger_day":ledger_day,"unpaid":unpaid,"service_funding":service_funding}

func restore(data:Dictionary,d)->void:
	initialize(d);last.clear();today.clear();yesterday.clear();unpaid=0
	service_funding=clampi(int(data.get("service_funding",100)),50,150)
	for key in RATE_KEYS:set_rate(key,int(data.get("rates",{}).get(key,data.get("rates",{}).get("ind",10) if key=="office" else 10)))
	if data.is_empty():return
	last_slot=mini(slot(d),int(data.get("last_slot",last_slot)))
	ledger_day=int(data.get("ledger_day",d.day))
	last=data.get("last",{}).duplicate();today=data.get("today",{}).duplicate();yesterday=data.get("yesterday",{}).duplicate()
	unpaid=maxi(0,int(data.get("unpaid",0)))
