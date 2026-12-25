extends RefCounted
## Water, sewage and energy follow connected roads. New pumping/treatment equipment consumes power.
const GEO=preload("res://scripts/road_geometry.gd")
const SOURCE_CAP:={
	"pump":Vector3i(900,0,0),"sewage":Vector3i(0,1500,0),"power":Vector3i(0,0,1800),
	"wind":Vector3i(0,0,450),"diesel":Vector3i(0,0,2400),"intake":Vector3i(1200,0,0),
	"water_house":Vector3i(600,0,0),"outfall":Vector3i(0,1200,0),"recycling":Vector3i(0,2400,0)
}
const FACILITY_LOAD:={"intake":14,"water_house":18,"outfall":6,"recycling":26}
var capacity:=Vector3i.ZERO
var used:=Vector3i.ZERO
# Requested demand includes unsatisfied load; used includes accepted reservations.
var requested:=Vector3i.ZERO
var shortage:=Vector3i.ZERO
var recycled_water:=0
var wastewater_collected:=0
var wastewater_treated:=0
var manual_demand:Array=[]
var zone_demand:Dictionary={}
var shortage_causes:Dictionary={}
var road_pressure:Array=[]
var road_service:Array=[]
var manual_service:Array=[]
var zone_service:Dictionary={}
var pipe_power:Array[bool]=[]
var components:Dictionary={}
var remaining:Dictionary={}
var road_water_group:Array[int]=[]
var pipe_groups:Array[int]=[]
var parents:Array[int]=[]
var facility_state:Dictionary={}
var pollution_sites:Array=[]
var wind_factor:=0.8
var water_reserve:Dictionary={}
var sewage_treatment:Dictionary={}
var outfall_load:Dictionary={}
var polluted_groups:Dictionary={}
var air_pollution_sites:Array=[]
var manual_water_group:Array[int]=[]

func _root(i:int)->int:
	while parents[i]!=i:
		parents[i]=parents[parents[i]];i=parents[i]
	return i
func _merge(a:int,b:int)->void:
	var x:=_root(a);var y:=_root(b)
	if x!=y:parents[y]=x
func _near_paths(a:Array[Vector2],b:Array[Vector2],d:float)->bool:
	for p in a:
		if GEO.distance(p,b)<=d:return true
	for p in b:
		if GEO.distance(p,a)<=d:return true
	for i in range(a.size()-1):
		for j in range(b.size()-1):
			if Geometry2D.segment_intersects_segment(a[i],a[i+1],b[j],b[j+1]) is Vector2:return true
	return false

func _consume(group:String,need:int)->bool:
	if int(remaining.get(group,0))<need:return false
	remaining[group]=int(remaining.get(group,0))-need
	return true

func _add(group:String,value:int)->void:
	if value<=0:return
	components[group]=int(components.get(group,0))+value
	remaining[group]=int(remaining.get(group,0))+value

func rebuild(network,roads:Array,pipes:Array,buildings:Array,zones:Dictionary,types:Dictionary,day:int=1,hour:float=8.0,fuel_available:bool=true,residents:Dictionary={},workers:Dictionary={})->void:
	capacity=Vector3i.ZERO;used=Vector3i.ZERO;requested=Vector3i.ZERO;shortage=Vector3i.ZERO;recycled_water=0;wastewater_collected=0;wastewater_treated=0;manual_demand.clear();zone_demand.clear();shortage_causes.clear();road_pressure.clear();components.clear();remaining.clear();road_service.clear();manual_service.clear();zone_service.clear();pipe_power.clear();parents.clear();road_water_group.clear();pipe_groups.clear()
	facility_state.clear();pollution_sites.clear();water_reserve.clear();sewage_treatment.clear();outfall_load.clear();polluted_groups.clear();manual_water_group.clear();air_pollution_sites.clear()
	wind_factor=clampf(0.74+0.18*sin((float(day)*24+hour)*0.27)+0.08*sin(hour*0.93),0.48,1.0)
	var count:=roads.size()
	var pipe_paths:Array=[]
	for p in pipes:pipe_paths.append(GEO.points(p))
	for i in range(count+pipes.size()):parents.append(i)
	for i in range(count):_merge(i,network.component(i))
	for i in range(pipes.size()):
		var pp:Array[Vector2]=pipe_paths[i]
		for r in range(count):
			if _near_paths(pp,network.road_paths[r],10.0):_merge(count+i,r)
		for j in range(i):
			if _near_paths(pp,pipe_paths[j],12):_merge(count+i,count+j)
	for i in range(count):road_water_group.append(_root(i))
	for i in range(pipes.size()):pipe_groups.append(_root(count+i))
	var facility_indices:Array[int]=[]
	for i in range(buildings.size()):
		var b:Dictionary=buildings[i];var kind:String=b.kind
		if not SOURCE_CAP.has(kind):continue
		var point:=Vector2(float(b.x),float(b.z))
		var road:int=network.nearest(point,float(b.radius)+55,true)
		# Legacy V0.7 sources were allowed to connect to a highway or separate water pipe.
		if kind in ["pump","sewage","power"]:road=network.nearest(point,float(b.radius)+55)
		var group:=road_water_group[road] if road>=0 else -1
		var best:=minf(22.0, float(b.radius)+5)
		if kind in ["pump","intake"]:
			for j in range(pipes.size()):
				var dist:=GEO.distance(point,pipe_paths[j])
				if dist<best:best=dist;group=pipe_groups[j]
		facility_state[i]={"kind":kind,"road":road,"component":network.component(road),"water_group":group,"active":false,"output":0,"load":0,"reason":"未接入道路"}
		facility_indices.append(i)
	# Build electricity sources first, before utility engines and buildings reserve load.
	for i in facility_indices:
		var s:Dictionary=facility_state[i];var kind:String=s.kind
		if kind not in ["wind","diesel","power"]:continue
		var cap:int=SOURCE_CAP[kind].z
		if kind=="wind":cap=roundi(float(cap)*wind_factor)
		if kind=="diesel" and not fuel_available:s.reason="燃料预算不足";continue
		if int(s.component)<0:continue
		capacity.z+=cap
		_add("e%d"%s.component,cap);s.active=true;s.output=cap;s.reason="运行中"
		if kind=="diesel":air_pollution_sites.append({"x":buildings[i].x,"z":buildings[i].z})
	# Pressure stations unlock finite reserve from the same connected intake.
	# Capacities are balancing units per simulation cycle, not real-world flow units.
	for phase in [0,1]:
		for i in facility_indices:
			var s:Dictionary=facility_state[i];var kind:String=s.kind
			if (phase==0 and kind not in ["pump","sewage","intake","outfall","recycling"]) or (phase==1 and kind!="water_house"):continue
			var c:int=s.component;var w:int=s.water_group
			var cap:Vector3i=SOURCE_CAP[kind]
			if kind=="pump":
				if w>=0:capacity.x+=cap.x;_add("w%d"%w,cap.x);s.active=true;s.output=cap.x;s.reason="运行中"
				continue
			if kind=="sewage":
				if c>=0:
					capacity.y+=cap.y;_add("s%d"%c,cap.y);s.active=true;s.output=cap.y;s.reason="运行中"
					sewage_treatment[c]=int(sewage_treatment.get(c,0))+cap.y
				continue
			if c<0:continue
			if kind in ["intake","water_house"] and w<0:s.reason="未接入供水管网";continue
			var extra:=0
			if kind=="water_house":
				extra=mini(cap.x,int(water_reserve.get(w,0)))
				if extra<=0:s.reason="无可加压的取水水源";continue
			var load:int=FACILITY_LOAD[kind]
			requested.z+=load
			if not _consume("e%d"%c,load):s.reason="缺电";shortage.z+=load;continue
			used.z+=load;s.load=load;s.active=true;s.reason="运行中"
			if kind=="intake":
				_add("w%d"%w,cap.x);capacity.x+=cap.x;s.output=cap.x
				water_reserve[w]=int(water_reserve.get(w,0))+SOURCE_CAP.water_house.x
			elif kind=="water_house":
				water_reserve[w]=int(water_reserve[w])-extra
				_add("w%d"%w,extra);capacity.x+=extra;s.output=extra
			else:
				_add("s%d"%c,cap.y);capacity.y+=cap.y;s.output=cap.y
				if kind=="recycling":sewage_treatment[c]=int(sewage_treatment.get(c,0))+cap.y
	for i in range(pipes.size()):pipe_power.append(int(components.get("w%d"%pipe_groups[i],0))>0)
	var requests:Array=[]
	for i in range(buildings.size()):
		var b:Dictionary=buildings[i]
		if SOURCE_CAP.has(b.kind):
			var s:Dictionary=facility_state[i];var c:int=s.component;var w:int=s.water_group
			manual_water_group.append(w);manual_demand.append(Vector3i.ZERO)
			manual_service.append([false,false,false]);continue
		var p:=Vector2(float(b.x),float(b.z))
		var road:int=network.nearest(p,float(b.radius)+55)
		var water_group:=road_water_group[road] if road>=0 else -1
		var best:=float(b.radius)+42
		for j in range(pipes.size()):
			var dist:=GEO.distance(p,pipe_paths[j])
			if dist<best and (pipe_power[j] or water_group<0):best=dist;water_group=pipe_groups[j]
		manual_water_group.append(water_group)
		var demand:int=types.get(b.kind,{"demand":0}).demand
		var need:=Vector3i(demand,demand,maxi(2,demand/2))
		var population:int=int(residents.get("m:%d"%i,0))
		if b.kind=="house":need=_house_load(population)
		elif b.kind in ["shop","factory"]:need=_business_load(b.kind,demand,int(workers.get("m:%d"%i,0)))
		manual_service.append([false,false,false]);manual_demand.append(need)
		requests.append({"id":i,"water":water_group,"component":network.component(road),"need":need,"priority":0 if b.kind=="house" and population>0 else (2 if b.kind=="house" else 1)})
	for id in zones:
		var z:Dictionary=zones[id]
		var road:int=int(z.road)
		
		var cell_count:int=z.get("cells",[id]).size()
		var demand:=maxi(2,roundi(float(cell_count)*(2.5 if z.kind=="res_low" else (7.0 if z.kind=="res_high" else (3.5 if z.kind=="com_low" else (5.0 if z.kind=="ind_low" else 8.0))))))
		var need:=Vector3i(demand,demand,maxi(3,demand/2))
		var residential:bool=str(z.kind).begins_with("res")
		var population:int=int(residents.get(id,0))
		if residential:need=_house_load(population)
		else:need=_business_load(str(z.kind),demand,int(workers.get(id,0)))
		zone_demand[id]=need
		requests.append({"id":id,"water":road_water_group[road] if road>=0 and road<count else -1,"component":network.component(road),"need":need,"priority":0 if residential and population>0 else (2 if residential else 1)})
	# Protect current residents before non-residential and empty plots.
	requests.sort_custom(func(a,b):return int(a.priority)<int(b.priority) if a.priority!=b.priority else str(a.id)<str(b.id))
	# Pass one reserves potable water, sewer capacity and electricity. Actual
	# collected wastewater can only come from demand that received both services.
	var flow:Dictionary={}
	for request in requests:
		var need:Vector3i=request.need
		requested+=need
		request.supplied=_allocate(request.water,request.component,need)
		if request.supplied[0] and request.supplied[1]:
			flow[request.component]=int(flow.get(request.component,0))+mini(need.x,need.y)
	# Reuse only collected wastewater; never grant a treatment plant its nameplate
	# capacity as fresh water, and never bootstrap an empty isolated water system.
	var base_flow:=flow.duplicate()
	var blocked_groups:Dictionary={}
	for i in facility_indices:
		var s:Dictionary=facility_state[i]
		if not s.active or s.kind not in ["recycling","sewage"]:continue
		var c:int=s.component;var w:int=s.water_group
		var treated:=mini(int(s.output),int(base_flow.get(c,0)))
		base_flow[c]=int(base_flow.get(c,0))-treated
		var recovered:=floori(float(treated)*0.72) if s.kind=="recycling" and w>=0 and int(components.get("e%d"%c,0))>0 else 0
		s.reclaimed=recovered
		if recovered>0:
			_add("w%d"%w,recovered);capacity.x+=recovered;recycled_water+=recovered
	# Only previously unsupplied consumers receive reclaimed water, keeping the
	# base allocations stable. Reuse of this extra flow is deferred: no infinite loop.
	for request in requests:
		var need:Vector3i=request.need
		if not request.supplied[0] and request.water>=0 and _consume("w%d"%request.water,need.x):
			request.supplied[0]=true;used.x+=need.x
			if request.supplied[1]:flow[request.component]=int(flow.get(request.component,0))+mini(need.x,need.y)
		var supplied:Array=request.supplied
		var causes:Array=[]
		var groups:=["w%d"%request.water,"s%d"%request.component,"e%d"%request.component]
		for k in range(3):
			if supplied[k]:causes.append("")
			else:
				shortage[k]+=need[k]
				blocked_groups[groups[k]]=true
				causes.append("管网未接通" if int(components.get(groups[k],0))<=0 else "容量不足")
		shortage_causes[request.id]=causes
		if request.id is int:
			manual_service[request.id]=supplied
			var b:Dictionary=buildings[request.id]
			if b.kind in ["landfill","incinerator"] and supplied[2]:air_pollution_sites.append({"x":b.x,"z":b.z})
		else:zone_service[request.id]=supplied
	for amount in flow.values():wastewater_collected+=int(amount)
	# Actual treated/discharged quantities, with treatment prioritised over outfall.
	for i in facility_indices:
		var s:Dictionary=facility_state[i]
		if not s.active or s.kind not in ["recycling","sewage"]:continue
		var c:int=s.component
		var treated:=mini(int(s.output),int(flow.get(c,0)))
		flow[c]=int(flow.get(c,0))-treated;s.treated=treated;wastewater_treated+=treated
	for i in facility_indices:
		var s:Dictionary=facility_state[i]
		if s.kind!="outfall" or not s.active:continue
		var c:int=s.component
		var actual:=mini(int(s.output),int(flow.get(c,0)))
		flow[c]=int(flow.get(c,0))-actual;outfall_load[c]=int(outfall_load.get(c,0))+actual;s.discharge=actual
		if actual>0:pollution_sites.append({"x":buildings[i].x,"z":buildings[i].z,"amount":actual,"index":i})
	# Road overlays distinguish connection from exhausted service; individual
	# building flags remain authoritative when a shared component is saturated.
	for i in range(count):
		var c:int=network.component(i)
		var groups:=["w%d"%road_water_group[i],"s%d"%c,"e%d"%c]
		var connected:Array=[];var pressure:Array=[]
		for g in groups:
			connected.append(int(components.get(g,0))>0)
			pressure.append(0 if int(components.get(g,0))<=0 else (1 if int(remaining.get(g,0))<=0 or blocked_groups.has(g) else 2))
		road_service.append(connected);road_pressure.append(pressure)
	for i in range(pipes.size()):pipe_power[i]=int(components.get("w%d"%pipe_groups[i],0))>0
	for i in facility_indices:
		var s:Dictionary=facility_state[i];var c:int=s.component;var w:int=s.water_group
		manual_service[i]=[w>=0 and int(components.get("w%d"%w,0))>0,c>=0 and int(components.get("s%d"%c,0))>0,c>=0 and int(components.get("e%d"%c,0))>0]
	# A downstream intake within the visible contamination reach taints its own water network.
	for i in facility_indices:
		var s:Dictionary=facility_state[i]
		if s.kind not in ["intake","pump"] or not s.active:continue
		for source in pollution_sites:
			var delta:float=float(buildings[i].z)-float(source.z)
			if delta>0 and delta<minf(310.0,65.0+float(source.amount)*2.2):
				polluted_groups[int(s.water_group)]=true;s.polluted=true;break

# Simple local pollution exposure, not a fluid-dynamics/dispersion model.
func air_pollution_at(p:Vector2)->float:
	var exposure:=0.0
	for source in air_pollution_sites:
		exposure+=clampf(1.0-p.distance_to(Vector2(source.x,source.z))/200.0,0,1)
	return clampf(exposure,0,1)

func polluted_road(road:int)->bool:
	return road>=0 and road<road_water_group.size() and polluted_groups.has(road_water_group[road])

func polluted_manual(index:int)->bool:
	return index>=0 and index<manual_water_group.size() and polluted_groups.has(manual_water_group[index])

# One water/sewage unit per inhabitant; vacant lots only have a standby load.
# Unstaffed enterprises have standby usage, not full factory production.
func _business_load(kind:String,nameplate:int,workers:int)->Vector3i:
	var industrial:=kind in ["factory","ind_low"]
	var people:=maxi(0,workers)
	var water:=1+ceili(float(people)*(1.35 if industrial else 0.55))
	var power:=1+ceili(float(people)*(1.2 if industrial else 0.6))
	return Vector3i(mini(maxi(1,nameplate),water),mini(maxi(1,nameplate),water),mini(maxi(1,nameplate),power))

func _house_load(people:int)->Vector3i:
	var water:=maxi(1,people)
	return Vector3i(water,water,maxi(1,ceili(people*0.5)))

func _allocate(water:int,component:int,demand:Vector3i)->Array:
	var w:=water>=0 and _consume("w%d"%water,demand.x)
	var s:=component>=0 and _consume("s%d"%component,demand.y)
	var e:=component>=0 and _consume("e%d"%component,demand.z)
	if w:used.x+=demand.x
	if s:used.y+=demand.y
	if e:used.z+=demand.z
	return [w,s,e]
