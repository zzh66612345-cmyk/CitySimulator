extends RefCounted
## Service capacity is allocated to connected neighbourhoods, never to disconnected roads.
## Garbage is in abstract game units/day; burial space and landfill space are finite.
const DATA=preload("res://scripts/civic_catalog.gd")
var facilities:Dictionary={}
var summary:Dictionary={}
var home_service:Dictionary={}
var storage:Dictionary={}
var garbage_waiting:Dictionary={}
var death_waiting:Dictionary={}
var last_day:=1
var garbage_processed:=0
var deaths_processed:=0
var garbage_backlog:=0
var death_backlog:=0
var security_risk:=0
var fire_risk:=0
var orders:Array=[]
var dispatches:Array=[]

func _storage_key(b:Dictionary)->String:return "%s:%.2f:%.2f"%[b.kind,float(b.x),float(b.z)]
func remove_building(b:Dictionary)->void:storage.erase(_storage_key(b))
func snapshot()->Dictionary:
	return {"storage":storage.duplicate(),"garbage":garbage_waiting.duplicate(),"death":death_waiting.duplicate(),"last_day":last_day,"garbage_processed":garbage_processed,"deaths_processed":deaths_processed,"orders":orders.duplicate(true)}
func restore(data:Dictionary,day:int)->void:
	storage=data.get("storage",{}).duplicate();garbage_waiting=data.get("garbage",{}).duplicate();death_waiting=data.get("death",{}).duplicate()
	orders=data.get("orders",[]).duplicate(true);dispatches.clear()
	last_day=clampi(int(data.get("last_day",day)),1,day);garbage_processed=int(data.get("garbage_processed",0));deaths_processed=int(data.get("deaths_processed",0))

func _select(city,home:Dictionary,ids:Array,amount:int,advance:bool)->int:
	if amount<=0:return 0
	var position:=Vector2(float(home.x),float(home.z))
	var remaining:=amount
	var candidates:Array=[]
	for id in ids:
		var f:Dictionary=facilities[id]
		if not f.active or int(f.remaining)<=0 or int(f.component)!=int(home.component):continue
		var dist:=position.distance_to(f.point)
		if dist<=float(f.reach):candidates.append({"id":id,"distance":dist})
	candidates.sort_custom(func(a,b):return float(a.distance)<float(b.distance))
	for item in candidates:
		var f:Dictionary=facilities[item.id]
		var n:=mini(remaining,int(f.remaining))
		if advance and f.service in ["garbage","death"]:
			var route:Dictionary=city.network.commute_route(int(f.road),f.point,int(home.road),position)
			var back:Dictionary=city.network.commute_route(int(home.road),position,int(f.road),f.point)
			if route.is_empty() or back.is_empty():continue
			if orders.size()>=6000:break
			var slot:int=city.demography.day*24+int(city.demography.hour)
			var duration:=maxi(1,ceili((float(route.get("length",0))+float(back.get("length",0)))/14000.0))
			orders.append({"home":str(home.id),"facility":str(f.key),"kind":f.service,"amount":n,"due":slot+duration})
			if dispatches.size()<24:dispatches.append({"source":"m:%d"%int(item.id),"target":str(home.id),"kind":f.service})
		f.remaining=int(f.remaining)-n;f.used=int(f.used)+n;remaining-=n
		if advance and int(f.storage_limit)>0 and not f.service in ["garbage","death"]:
			storage[f.key]=int(storage.get(f.key,0))+n
			f.stored=int(storage[f.key])
		if remaining<=0:break
	return amount-remaining

func rebuild(city,advance:bool=false)->void:
	var demo=city.demography
	facilities.clear();summary.clear();home_service.clear()
	var by_service:Dictionary={}
	for service in DATA.SERVICE_NAMES:
		by_service[service]=[]
		summary[service]={"capacity":0,"need":0,"served":0}
	var reserved:Dictionary={}
	for order in orders:reserved[order.facility]=int(reserved.get(order.facility,0))+int(order.amount)
	for index in range(city.buildings.size()):
		var b:Dictionary=city.buildings[index]
		if not DATA.has(b.kind):continue
		var spec:Dictionary=DATA.TYPES[b.kind]
		var p:=Vector2(float(b.x),float(b.z))
		var road:int=city.network.nearest(p,float(b.radius)+55.0,true)
		var utility:Array=city.utilities.manual_service[index] if index<city.utilities.manual_service.size() else [false,false,false]
		var reason:="运行中"
		if road<0:reason="未接入道路"
		elif not utility[0]:reason="缺水"
		elif not utility[1]:reason="缺污水处理"
		elif not utility[2]:reason="缺电"
		var key:=_storage_key(b)
		var stored:=maxi(0,int(storage.get(key,0)))
		var space:=int(spec.storage)
		if space>0 and stored>=space:reason="容量已满"
		var active:=reason=="运行中"
		var cap:=int(spec.capacity)
		if space>0:cap=mini(cap,maxi(0,space-stored-int(reserved.get(key,0))))
		var state:={"kind":b.kind,"service":spec.service,"point":p,"road":road,"component":city.network.component(road),"reach":spec.reach,"active":active,"reason":reason,"capacity":cap,"remaining":cap if active else 0,"used":0,"key":key,"storage_limit":space,"stored":stored}
		facilities[index]=state
		by_service[spec.service].append(index)
		if active:summary[spec.service].capacity=int(summary[spec.service].capacity)+cap
	# Allocate real age-group demand, counting every resident, not the display agents.
	var age_demand:Dictionary={}
	for household in demo.households.values():
		var id:String=str(household.home)
		if not age_demand.has(id):age_demand[id]=Vector4i.ZERO
		var counts:Vector4i=age_demand[id]
		for person in household.members:
			counts.x+=1
			var age:float=person.age
			if age>=6 and age<12:counts.y+=1
			elif age>=12 and age<18:counts.z+=1
			elif age>=18 and age<25:counts.w+=1
		age_demand[id]=counts
	if advance:
		for id in demo.death_events:
			death_waiting[id]=int(death_waiting.get(id,0))+int(demo.death_events[id])
		demo.death_events.clear()
	for id in garbage_waiting.keys():
		if not demo.homes.has(id):garbage_waiting.erase(id)
	# Existing bereavement requests remain recorded if the house disappears; assign
	# them to another occupied property if possible, rather than deleting the count.
	if not demo.homes.is_empty():
		for id in death_waiting.keys():
			if not demo.homes.has(id):
				var replacement:String=str(demo.homes.keys()[0])
				death_waiting[replacement]=int(death_waiting.get(replacement,0))+int(death_waiting[id]);death_waiting.erase(id)
	for id in demo.homes:
		var home:Dictionary=demo.homes[id]
		var ages:Vector4i=age_demand.get(id,Vector4i.ZERO)
		var n:=ages.x
		var garbage:=n+int(garbage_waiting.get(id,0))
		var deaths:=int(death_waiting.get(id,0))
		var req:={"security":n,"health":n,"administration":n,"fire":n,"detention":n,"primary":ages.y,"secondary":ages.z,"higher":ages.w,"library":n,"garbage":garbage,"death":deaths}
		var coverage:Dictionary={}
		for service in req:
			var amount:int=req[service]
			var handled:=_select(city,home,by_service[service],amount,advance)
			summary[service].need=int(summary[service].need)+amount;summary[service].served=int(summary[service].served)+handled
			coverage[service]=float(handled)/float(amount) if amount>0 else 1.0
			if advance and service=="garbage":
				if amount>handled:garbage_waiting[id]=mini(amount-handled,100000000)
				else:garbage_waiting.erase(id)
			if advance and service=="death":
				if amount>handled:death_waiting[id]=amount-handled
				else:death_waiting.erase(id)
		home_service[id]=coverage
	demo.civic_coverage=home_service
	garbage_backlog=0;death_backlog=0
	for n in garbage_waiting.values():garbage_backlog+=int(n)
	for n in death_waiting.values():death_backlog+=int(n)
	for order in orders:
		if order.kind=="garbage":garbage_backlog+=int(order.amount)
		else:death_backlog+=int(order.amount)
	security_risk=roundi(100.0*(0.85*(1.0-ratio("security"))+0.15*(1.0-ratio("detention")))) if demo.total>0 else 0
	fire_risk=roundi(100.0*(1.0-ratio("fire"))) if demo.total>0 else 0

func settle_orders(city,slot:int)->void:
	var changed:=false
	for i in range(orders.size()-1,-1,-1):
		var order:Dictionary=orders[i]
		if int(order.due)>slot:continue
		var f:Dictionary={}
		for state in facilities.values():
			if state.key==order.facility:f=state;break
		var n:=int(order.amount);var delivered:=0
		if not f.is_empty() and f.active and city.demography.homes.has(order.home):
			var home:Dictionary=city.demography.homes[order.home]
			if int(home.component)==int(f.component) and not city.network.commute_route(int(home.road),Vector2(home.x,home.z),int(f.road),f.point).is_empty():
				delivered=n if int(f.storage_limit)==0 else mini(n,maxi(0,int(f.storage_limit)-int(storage.get(f.key,0))))
				if int(f.storage_limit)>0:storage[f.key]=int(storage.get(f.key,0))+delivered
		if order.kind=="garbage":
			garbage_processed+=delivered
			if n>delivered:garbage_waiting[order.home]=int(garbage_waiting.get(order.home,0))+n-delivered
		else:
			deaths_processed+=delivered
			if n>delivered:death_waiting[order.home]=int(death_waiting.get(order.home,0))+n-delivered
		orders.remove_at(i);changed=true
	if changed:rebuild(city,false)

func day_tick(city)->void:
	settle_orders(city,city.demography.day*24+int(city.demography.hour))
	if city.demography.day<=last_day:return
	last_day=city.demography.day
	rebuild(city,true)
	rebuild(city,false)

func ratio(service:String)->float:
	var s:Dictionary=summary.get(service,{})
	return float(s.get("served",0))/float(maxi(1,int(s.get("need",0)))) if int(s.get("need",0))>0 else 1.0

func description(index:int)->String:
	var f:Dictionary=facilities.get(index,{})
	if f.is_empty():return ""
	var label:="%s · %s %d/%d"%[f.reason,DATA.SERVICE_NAMES[f.service],int(f.used),int(f.capacity)]
	if int(f.storage_limit)>0:label+=" · 库存 %d/%d"%[int(f.stored),int(f.storage_limit)]
	return label
