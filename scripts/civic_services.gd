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
var order_serial:=0
var waiting_totals:Dictionary={}
var fleet_clock:=0
var retry_index:=0
var generation_slot:=-1
var waste_treated:=0
var waste_fraction:Dictionary={}
var waste_since:Dictionary={}
var emptying:Dictionary={}
var targets:Dictionary={}
var processing_fraction:Dictionary={}
var priority_targets:Dictionary={}
var dispatch_cursor:=0
var failed_dispatch:Dictionary={}
var last_completed:Array=[]
const PICKUP_LIMIT:=120
const GARBAGE_ALERT_THRESHOLD:=8

func _storage_key(b:Dictionary)->String:return "%s:%.2f:%.2f"%[b.kind,float(b.x),float(b.z)]
func remove_building(b:Dictionary)->void:
	var key:=_storage_key(b)
	storage.erase(key);emptying.erase(key);processing_fraction.erase(key)

# Old manual IDs are array positions. They must be remapped when a road removes
# a building, including pending pickups, fractional waste, and transfer origins.
func remap_manual(mapping:Dictionary)->void:
	for bucket in [garbage_waiting,death_waiting,waste_fraction,waste_since,priority_targets]:
		var remapped:Dictionary={}
		for id in bucket:
			var key:String=str(id)
			if key.begins_with("m:"):key=str(mapping.get(key,""))
			if not key.is_empty():remapped[key]=bucket[id]
		bucket.clear();bucket.merge(remapped)
	for i in range(orders.size()-1,-1,-1):
		var o:Dictionary=orders[i]
		var id:String=str(o.home)
		if id.begins_with("m:"):
			if not mapping.has(id):orders.remove_at(i)
			else:o.home=mapping[id]

func mark_priority(id:String,active:bool)->void:
	if active:priority_targets[id]=true
	else:priority_targets.erase(id)

func facility_index(key:String)->int:
	for i in facilities:
		if facilities[i].key==key:return int(i)
	return -1

func order_status(o:Dictionary)->String:
	match str(o.get("phase","queued")):
		"returning":return "已装载 · 返回设施"
		"outbound":return "车辆正在前往"
	if o.kind=="garbage" and not o.get("transfer",false) and not needs_collection(str(o.home)):return "积攒中 · 未达清运阈值"
	return str(failed_dispatch.get(int(o.id),"等待可用车辆"))

func _compare_orders(a:Dictionary,b:Dictionary)->bool:
	var ap:=int(priority_targets.get(str(a.home),false));var bp:=int(priority_targets.get(str(b.home),false))
	if a.kind=="death":ap+=2
	if b.kind=="death":bp+=2
	if ap!=bp:return ap>bp
	if a.kind=="garbage" and b.kind=="garbage":
		var av:=waiting_at(str(a.home),"garbage");var bv:=waiting_at(str(b.home),"garbage")
		if av!=bv:return av>bv
	if int(a.get("created",0))!=int(b.get("created",0)):return int(a.get("created",0))<int(b.get("created",0))
	return int(a.amount)>int(b.amount)

func snapshot()->Dictionary:
	return {"storage":storage.duplicate(),"garbage":garbage_waiting.duplicate(),"death":death_waiting.duplicate(),"last_day":last_day,"garbage_processed":garbage_processed,"deaths_processed":deaths_processed,"orders":orders.duplicate(true),"order_serial":order_serial,"generation_slot":generation_slot,"waste_treated":waste_treated,"waste_fraction":waste_fraction.duplicate(),"waste_since":waste_since.duplicate(),"emptying":emptying.duplicate(),"processing_fraction":processing_fraction.duplicate(),"priority_targets":priority_targets.duplicate(),"last_completed":last_completed.duplicate(true)}
func restore(data:Dictionary,day:int)->void:
	storage=data.get("storage",{}).duplicate();garbage_waiting=data.get("garbage",{}).duplicate();death_waiting=data.get("death",{}).duplicate()
	orders=data.get("orders",[]).duplicate(true);dispatches.clear()
	order_serial=int(data.get("order_serial",0))
	for order in orders:
		if not order.has("id"):order_serial+=1;order.id=order_serial
		order_serial=maxi(order_serial,int(order.id))
		order.phase="queued";order.erase("fleet_id")
	generation_slot=int(data.get("generation_slot",-1));waste_treated=int(data.get("waste_treated",0));waste_fraction=data.get("waste_fraction",{}).duplicate();waste_since=data.get("waste_since",{}).duplicate();emptying=data.get("emptying",{}).duplicate()
	processing_fraction=data.get("processing_fraction",{}).duplicate();priority_targets=data.get("priority_targets",{}).duplicate();last_completed=data.get("last_completed",[]).duplicate(true);failed_dispatch.clear();dispatch_cursor=0
	last_day=clampi(int(data.get("last_day",day)),1,day);garbage_processed=int(data.get("garbage_processed",0));deaths_processed=int(data.get("deaths_processed",0))

func _select(city,home:Dictionary,ids:Array,amount:int,advance:bool)->int:
	if amount<=0:return 0
	# Do not reserve landfill space for tiny unmarked piles. New raw waste
	# may join a previously queued pile once their shared total reaches the marker.
	if advance and not ids.is_empty() and facilities[ids[0]].service=="garbage" and amount<GARBAGE_ALERT_THRESHOLD:
		var total:=amount
		for o in orders:
			if o.kind=="garbage" and o.phase!="returning" and not o.get("transfer",false) and str(o.home)==str(home.id):total+=int(o.amount)
			if total>=GARBAGE_ALERT_THRESHOLD:break
		if total<GARBAGE_ALERT_THRESHOLD:return 0
	var position:=Vector2(float(home.x),float(home.z))
	var remaining:=amount
	var candidates:Array=[]
	for id in ids:
		var f:Dictionary=facilities[id]
		if not f.active or int(f.remaining)<=0 or int(f.component)!=int(home.component) or bool(emptying.get(f.key,false)):continue
		var dist:=position.distance_to(f.point)
		if dist<=float(f.reach):
			if advance and f.service in ["garbage","death"]:
				var plan:Dictionary=city.service_plan("m:%d"%int(id),str(home.id),false)
				if plan.is_empty():continue
				dist=float(plan.length)
			candidates.append({"id":id,"distance":dist})
	candidates.sort_custom(func(a,b):return float(a.distance)<float(b.distance))
	for item in candidates:
		var f:Dictionary=facilities[item.id]
		var n:=mini(remaining,int(f.remaining))
		if advance and f.service in ["garbage","death"]:
			if orders.size()>=6000:break
			if f.service=="garbage":
				# A large pile may need several trucks, but fill existing unassigned
				# orders first. Never reserve more than the receiving facility can hold.
				var cap:=maxi(1,int(f.truck_capacity))
				var allocated:=0
				for o in orders:
					if o.phase!="queued" or o.kind!="garbage" or o.home!=str(home.id) or o.facility!=f.key or o.get("transfer",false):continue
					var add:=mini(n-allocated,maxi(0,cap-int(o.amount)))
					o.amount=int(o.amount)+add;allocated+=add
					if allocated>=n:break
				while allocated<n and orders.size()<6000:
					var batch:=mini(cap,n-allocated)
					order_serial+=1
					orders.append({"id":order_serial,"home":str(home.id),"facility":str(f.key),"kind":f.service,"amount":batch,"phase":"queued","created":generation_slot})
					allocated+=batch
				n=allocated
			else:
				n=mini(n,4)
				order_serial+=1
				orders.append({"id":order_serial,"home":str(home.id),"facility":str(f.key),"kind":f.service,"amount":n,"phase":"queued","created":generation_slot})
		f.remaining=int(f.remaining)-n;f.used=int(f.used)+n;remaining-=n
		if advance and int(f.storage_limit)>0 and not f.service in ["garbage","death"]:
			storage[f.key]=int(storage.get(f.key,0))+n
			f.stored=int(storage[f.key])
		if remaining<=0:break
	return amount-remaining

func rebuild(city,advance:bool=false)->void:
	var demo=city.demography
	facilities.clear();summary.clear();home_service.clear()
	targets=demo.homes.duplicate()
	for id in demo.workplaces:targets[id]=demo.workplaces[id] if not targets.has(id) else targets[id]
	var by_service:Dictionary={}
	for service in DATA.SERVICE_NAMES:
		by_service[service]=[]
		summary[service]={"capacity":0,"need":0,"served":0}
	# Upgrade old saves without discarding any garbage: tiny queued orders
	# become raw waiting quantities, releasing unnecessary storage reservations.
	refresh_waiting()
	for i in range(orders.size()-1,-1,-1):
		var o:Dictionary=orders[i]
		if o.phase=="queued" and o.kind=="garbage" and not o.get("transfer",false) and not needs_collection(str(o.home)):
			garbage_waiting[o.home]=int(garbage_waiting.get(o.home,0))+int(o.amount)
			failed_dispatch.erase(int(o.id));orders.remove_at(i)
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
		if space>0 and stored>=space and int(spec.get("processing",0))==0:reason="容量已满"
		var active:=reason=="运行中"
		var cap:=roundi(float(spec.capacity)*city.economy.service_funding/100.0)
		if space>0:cap=mini(cap,maxi(0,space-stored-int(reserved.get(key,0))))
		var state:={"kind":b.kind,"service":spec.service,"point":p,"road":road,"component":city.network.component(road),"reach":spec.reach,"active":active,"reason":reason,"capacity":cap,"remaining":cap if active else 0,"used":0,"key":key,"storage_limit":space,"stored":stored,"fleet":maxi(1,roundi(float(spec.get("fleet",2))*city.economy.service_funding/100.0)),"truck_capacity":spec.get("truck_capacity",4),"processing":roundi(float(spec.get("processing",0))*city.economy.service_funding/100.0)}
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
	for bucket in [garbage_waiting,waste_fraction,waste_since,priority_targets]:
		for id in bucket.keys():
			if not targets.has(id):bucket.erase(id)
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
		var garbage:=int(garbage_waiting.get(id,0))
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
	# Businesses and public buildings produce waste only when staffed.
	for id in targets:
		if demo.homes.has(id):continue
		var amount:int=garbage_waiting.get(id,0)
		if amount<=0:continue
		var handled:=_select(city,targets[id],by_service["garbage"],amount,advance)
		summary.garbage.need+=amount;summary.garbage.served+=handled
		if advance:
			if handled>=amount:garbage_waiting.erase(id)
			else:garbage_waiting[id]=amount-handled
	var outstanding:Dictionary=garbage_waiting.duplicate()
	for o in orders:
		if o.kind=="garbage" and o.phase!="returning" and not o.get("transfer",false):outstanding[o.home]=int(outstanding.get(o.home,0))+int(o.amount)
	for id in home_service:
		var residents:int=demo.resident_count.get(id,0)
		var backlog:int=int(outstanding.get(id,0))
		home_service[id].garbage=1.0-clampf(float(backlog-residents)/maxi(4,residents*4),0.0,1.0)
	demo.civic_coverage=home_service
	refresh_waiting()
	security_risk=roundi(100.0*(0.85*(1.0-ratio("security"))+0.15*(1.0-ratio("detention")))) if demo.total>0 else 0
	fire_risk=roundi(100.0*(1.0-ratio("fire"))) if demo.total>0 else 0

func refresh_waiting()->void:
	garbage_backlog=0;death_backlog=0
	for n in garbage_waiting.values():garbage_backlog+=int(n)
	for n in death_waiting.values():death_backlog+=int(n)
	waiting_totals.clear()
	for id in garbage_waiting:waiting_totals["garbage:"+str(id)]=int(garbage_waiting[id])
	for id in death_waiting:waiting_totals["death:"+str(id)]=int(death_waiting[id])
	for order in orders:
		if str(order.get("phase","queued"))=="returning" or order.get("transfer",false):continue
		var key:String=str(order.kind)+":"+str(order.home)
		waiting_totals[key]=int(waiting_totals.get(key,0))+int(order.amount)
		if order.kind=="garbage":garbage_backlog+=int(order.amount)
		else:death_backlog+=int(order.amount)

func _return_waiting(order:Dictionary)->void:
	var waiting:Dictionary=garbage_waiting if order.kind=="garbage" else death_waiting
	waiting[order.home]=int(waiting.get(order.home,0))+int(order.amount)

func settle_orders(city,_slot:int)->void:
	# Requeue invalid destinations, never complete a task by elapsed time.
	var changed:=false
	for i in range(orders.size()-1,-1,-1):
		var order:Dictionary=orders[i]
		var valid:=false
		for f in facilities.values():
			if f.key==order.facility and f.active:valid=true;break
		if order.get("transfer",false):
			var origin:=facility_index(str(order.get("source_key","")))
			if origin<0:valid=false
			else:order.home="m:%d"%origin
		if not valid or (not targets.has(order.home) and not bool(order.get("transfer",false))):
			if not order.get("transfer",false):_return_waiting(order)
			orders.remove_at(i);changed=true
	if changed:rebuild(city,false)

# Dispatch and warning visibility share exactly the same uncollected quantity.
func needs_collection(id:String)->bool:
	return waiting_at(id,"garbage")>=GARBAGE_ALERT_THRESHOLD

func pickup_eligible(o:Dictionary)->bool:
	return o.phase=="queued" and (o.kind!="garbage" or o.get("transfer",false) or needs_collection(str(o.home)))

func waste_dispatch_budget(_city)->Dictionary:
	refresh_waiting()
	var demand:Dictionary={}
	for o in orders:
		if o.kind=="garbage" and not o.get("transfer",false) and pickup_eligible(o):
			demand[o.facility]=int(demand.get(o.facility,0))+int(o.amount)
	var budget:Dictionary={}
	for f in facilities.values():
		if f.service!="garbage":continue
		# Uncommitted spare capacity may be far away or stuck in traffic. Only
		# assigned orders are excluded; never make a visible incident wait for it.
		budget[f.key]=ceili(float(demand.get(f.key,0))/maxi(1,int(f.truck_capacity)))
	return budget

func fleet_tick(city)->void:
	fleet_clock+=1
	# A newly connected road or newly built facility may serve yesterday's backlog.
	# Retry a bounded number of waiting lots without generating new daily rubbish.
	if fleet_clock%12==0 and (not garbage_waiting.is_empty() or not death_waiting.is_empty()):
		var candidates:Array=[]
		for id in garbage_waiting:candidates.append(["garbage",id])
		for id in death_waiting:candidates.append(["death",id])
		for j in range(mini(5,candidates.size())):
			var item:Array=candidates[(retry_index+j)%candidates.size()]
			var waiting:Dictionary=garbage_waiting if item[0]=="garbage" else death_waiting
			var home:Dictionary=targets.get(item[1],{})
			if home.is_empty():continue
			var ids:Array=[]
			for i in facilities:
				if facilities[i].service==item[0] and facilities[i].active:ids.append(i)
			var amount:int=waiting.get(item[1],0)
			var handled:=_select(city,home,ids,amount,true)
			if handled>0:
				if handled>=amount:waiting.erase(item[1])
				else:waiting[item[1]]=amount-handled
		retry_index+=5
		rebuild(city,false)
	refresh_waiting()
	var active:Dictionary={};var seen:Dictionary={};var claimed:Dictionary={}
	for o in orders:
		if o.phase!="queued":
			if o.phase=="outbound":claimed[str(o.kind)+":"+str(o.home)]=true
			var run:int=int(o.get("fleet_id",o.id))
			if not seen.has(run):active[o.facility]=int(active.get(o.facility,0))+1;seen[run]=true
	# Oldest and largest requests get the first available truck.
	orders.sort_custom(_compare_orders)
	var sent:=0;var attempts:=0
	var waste_budget:=waste_dispatch_budget(city)
	# Reserve the first half for highest priority. Scan a rotating window with
	# the remaining attempts, so unreachable orders cannot starve the city.
	var queued_orders:Array=[]
	for o in orders:
		if pickup_eligible(o):queued_orders.append(o)
	var scan:Array=queued_orders.slice(0,8)
	if queued_orders.size()>8:
		for j in range(mini(24,queued_orders.size()-8)):
			scan.append(queued_orders[8+posmod(dispatch_cursor+j,queued_orders.size()-8)])
		dispatch_cursor+=24
	for o in scan:
		if sent>=2 or attempts>=16 or city.cars.size()>=54:break
		failed_dispatch[int(o.id)]="等待可用车辆"
		var local_waste:bool=o.kind=="garbage" and not o.get("transfer",false)
		var address:=str(o.kind)+":"+str(o.home)
		if claimed.has(address):continue
		if local_waste and int(waste_budget.get(o.facility,0))<=0:
			failed_dispatch[int(o.id)]="等待沿途清运车辆"
			continue
		for index in facilities:
			var f:Dictionary=facilities[index]
			if f.key!=o.facility or not f.active or int(active.get(o.facility,0))>=int(f.fleet):continue
			attempts+=1
			if city._dispatch_sample_trip("m:%d"%int(index),str(o.home),str(o.kind),int(o.id)):
				o.phase="outbound";o.fleet_id=int(o.id);active[o.facility]=int(active.get(o.facility,0))+1;sent+=1;failed_dispatch.erase(int(o.id))
				claimed[address]=true
				if local_waste:waste_budget[o.facility]=maxi(0,int(waste_budget.get(o.facility,0))-1)
			else:failed_dispatch[int(o.id)]="道路不可达或装卸车位占用"
			break

func arrived(city,id:int,refresh:bool=true)->void:
	for i in range(orders.size()):
		var o:Dictionary=orders[i]
		if int(o.id)!=id:continue
		if o.phase=="outbound":o.phase="returning"
		elif o.phase=="returning":
			var delivered:=0
			for f in facilities.values():
				if f.key!=o.facility or not f.active:continue
				var amount:=int(o.amount)
				if o.get("transfer",false):amount=mini(amount,int(storage.get(str(o.get("source_key","")),0)))
				delivered=amount if int(f.storage_limit)==0 else mini(amount,maxi(0,int(f.storage_limit)-int(storage.get(f.key,0))))
				if int(f.storage_limit)>0:storage[f.key]=int(storage.get(f.key,0))+delivered
				break
			if o.kind=="garbage":
				if not o.get("transfer",false):garbage_processed+=delivered
				else:
					var origin:String=str(o.get("source_key",""))
					storage[origin]=maxi(0,int(storage.get(origin,0))-delivered)
			else:deaths_processed+=delivered
			if delivered>0:
				last_completed.append({"kind":o.kind,"home":str(o.home),"facility":str(o.facility),"amount":delivered,"slot":generation_slot,"transfer":bool(o.get("transfer",false))})
				if last_completed.size()>80:last_completed.pop_front()
			failed_dispatch.erase(id)
			o.amount=int(o.amount)-delivered
			if int(o.amount)>0 and not o.get("transfer",false):_return_waiting(o)
			orders.remove_at(i)
		if refresh:refresh_after_service(city)
		return

func refresh_after_service(city)->void:
	rebuild(city,false)
	city._refresh_city_alerts()

func pickup_at(city,id:int,lot:String)->bool:
	for o in orders:
		if int(o.id)!=id:continue
		if o.phase!="outbound" or str(o.home)!=lot:return false
		arrived(city,id,false)
		return true
	return false

func lost_vehicle(id:int)->void:
	for o in orders:
		if int(o.id)==id:o.phase="queued";o.erase("fleet_id");return

func reset_fleet()->void:
	for o in orders:o.phase="queued";o.erase("fleet_id")

func waiting_at(id:String,kind:String)->int:
	return int(waiting_totals.get(kind+":"+id,0))

# A run owns multiple pickup orders but carries at most the actual depot truck capacity.
func truck_load(car:Dictionary)->Dictionary:
	var loaded:=0;var requested:=0;var depot:="";var limit:=PICKUP_LIMIT
	var stops:=0;var transfer:=false
	for order in orders:
		if int(order.id) not in car.get("service_orders",[]):continue
		requested+=int(order.amount);depot=str(order.facility)
		transfer=transfer or bool(order.get("transfer",false))
		if order.phase=="returning":loaded+=int(order.amount);stops+=1
	for f in facilities.values():
		if f.key==depot:limit=int(f.truck_capacity);break
	return {"loaded":loaded,"requested":requested,"capacity":limit,"depot":depot,"stops":stops,"transfer":transfer}

# Look ahead on the existing directed route, never across the opposite lane.
# Only use spare capacity beyond the original destination's reserved quantity.
func route_pickup(city,car:Dictionary)->Dictionary:
	var load:=truck_load(car)
	var space:=int(load.capacity)-int(load.requested)
	if space<=0 or load.depot=="" or load.transfer:return {}
	var primary:=str(car.get("target_slot",""))
	if not city.parking_slots.has(primary):return {}
	var primary_lot:String=str(city.parking_slots[primary].lot)
	var route:Array=car.route
	var start:=int(car.route_pos)
	if start<0 or start>=route.size():return {}
	var legs:Dictionary={}
	# One current and two upcoming legs cap per-scan work on mobile.
	for j in range(start,mini(route.size(),start+3)):
		var edge_id:=int(route[j])
		if not legs.has(edge_id):legs[edge_id]=j
	var best:Dictionary={};var claimed:Dictionary={}
	for o in orders:
		if o.phase=="outbound" and o.kind=="garbage":claimed[str(o.home)]=true
	for o in orders:
		if claimed.has(str(o.home)):continue
		if not pickup_eligible(o) or o.kind!="garbage" or o.facility!=load.depot or o.get("transfer",false) or int(o.amount)<=0 or str(o.home)==primary_lot:continue
		var bays:Array=city.service_slots_by_lot.get(str(o.home),[])
		if bays.is_empty():bays=city.slots_by_lot.get(str(o.home),[])
		for bay in bays:
			if not city._slot_available(bay) or not bool(city.parking_slots[bay].legal):continue
			var slot:Dictionary=city.parking_slots[bay]
			for st in city.network.parking_frontage(int(slot.road),slot.point,false):
				if not legs.has(int(st.edge)):continue
				var j:=int(legs[int(st.edge)]);var at:=float(st.distance)
				# Allow room to move into the roadside bay without overshooting or
				# reversing a moving truck. On subsequent legs the existing turn handles entry.
				if j==start and at-float(car.distance)<maxf(8.0,float(car.velocity)*float(car.velocity)/12.0+4.0):continue
				if j==route.size()-1 and at>=float(car.destination)-1.0:continue
				if not best.is_empty() and (j>int(best.leg) or (j==int(best.leg) and at>=float(best.at))):continue
				var target:Dictionary=city.parking_slots[primary]
				var onward:Dictionary=city.network.parking_commute(int(slot.road),slot.point,int(target.road),target.point)
				if onward.is_empty():continue
				best={"id":int(o.id),"amount":mini(space,int(o.amount)),"bay":str(bay),"leg":j,"at":at}
	return best

# Combine all already queued piles at the same address during one loading stop.
func collect_same_lot(city,car:Dictionary)->void:
	var load:=truck_load(car)
	var space:=int(load.capacity)-int(load.requested)
	var source:Dictionary=city.parking_slots.get(str(car.get("current_slot","")),{})
	if space<=0 or load.transfer or source.is_empty():return
	var run:=int(car.service_orders[0])
	var ids:Array=[]
	for o in orders:
		if o.phase=="queued" and o.kind=="garbage" and o.facility==load.depot and not o.get("transfer",false) and str(o.home)==str(source.lot):ids.append(int(o.id))
	for id in ids:
		if space<=0:break
		var amount:=0
		for o in orders:
			if int(o.id)==id:amount=mini(space,int(o.amount));break
		if amount<=0:continue
		var oid:=assign_pickup(int(id),run,amount)
		if oid<0:continue
		car.service_orders.append(oid);arrived(city,oid,false);space-=amount

func next_pickup(city,car:Dictionary)->Dictionary:
	var load:=truck_load(car)
	var space:=int(load.capacity)-int(load.requested)
	if space<=0 or load.depot=="" or load.transfer:return {}
	var source:Dictionary=city.parking_slots.get(str(car.current_slot),{})
	if source.is_empty():return {}
	var best:Dictionary={};var nearby:Array=[];var claimed:Dictionary={}
	for o in orders:
		if o.phase=="outbound" and o.kind=="garbage":claimed[str(o.home)]=true
	for o in orders:
		if claimed.has(str(o.home)):continue
		if not pickup_eligible(o) or o.kind!="garbage" or o.facility!=load.depot or o.get("transfer",false) or int(o.amount)<=0:continue
		var point:Dictionary=targets.get(str(o.home),{})
		if not point.is_empty():nearby.append({"order":o,"distance":Vector2(source.point).distance_squared_to(Vector2(point.x,point.z))})
	nearby.sort_custom(func(a,b):return float(a.distance)<float(b.distance))
	for candidate in nearby.slice(0,24):
		var o:Dictionary=candidate.order
		if str(o.home)==str(source.lot):
			return {"id":o.id,"amount":mini(space,int(o.amount)),"same_lot":true}
		var bays:Array=city.service_slots_by_lot.get(str(o.home),[])
		if bays.is_empty():bays=city.slots_by_lot.get(str(o.home),[])
		for bay in bays:
			if not city._slot_available(bay) or not bool(city.parking_slots[bay].legal):continue
			var dest:Dictionary=city.parking_slots[bay]
			var plan:Dictionary=city.network.parking_commute(int(source.road),source.point,int(dest.road),dest.point)
			if plan.is_empty():continue
			var back:Dictionary=city.service_plan(str(o.home),str(car.return_lot),false)
			if back.is_empty():continue
			if best.is_empty() or float(plan.length)<float(best.plan.length):best={"id":o.id,"dest":bay,"plan":plan,"amount":mini(space,int(o.amount))}
	return best

# Keep the remaining part queued at the original building, so no waste vanishes.
func assign_pickup(id:int,run:int,amount:int=-1)->int:
	for o in orders:
		if int(o.id)!=id or o.phase!="queued":continue
		if amount>0 and amount<int(o.amount):
			o.amount=int(o.amount)-amount
			var split:Dictionary=o.duplicate(true);order_serial+=1
			split.id=order_serial;split.amount=amount;split.phase="outbound";split.fleet_id=run
			orders.append(split);return order_serial
		o.phase="outbound";o.fleet_id=run;return id
	return -1

func _generate(city,hours:int)->void:
	var staff:Dictionary={}
	for family in city.demography.households.values():
		for person in family.members:
			var id:String=str(person.get("job",""))
			if not id.is_empty():staff[id]=int(staff.get(id,0))+1
	for id in targets:
		var residents:int=city.demography.resident_count.get(id,0)
		var workers:int=staff.get(id,0)
		var amount:=float(waste_fraction.get(id,0.0))+(residents+workers*0.6)*float(hours)/24.0
		var units:=floori(amount);waste_fraction[id]=amount-units
		if units>0:
			if int(garbage_waiting.get(id,0))<=0:waste_since[id]=generation_slot-hours
			garbage_waiting[id]=int(garbage_waiting.get(id,0))+units

func _transfer_requests(city)->void:
	for source_index in facilities:
		var source:Dictionary=facilities[source_index]
		if source.kind!="waste_transfer" and not emptying.get(source.key,false):continue
		var amount:int=int(storage.get(source.key,0))
		for o in orders:
			if o.get("source_key","")==source.key:amount-=int(o.amount)
		if amount<=0 or (amount<15 and not emptying.get(source.key,false)):continue
		var best:Dictionary={};var target_id:="m:%d"%int(source_index)
		for i in facilities:
			var dest:Dictionary=facilities[i]
			if dest.key==source.key or not dest.active or dest.service!="garbage" or dest.kind=="waste_transfer" or emptying.get(dest.key,false) or int(dest.remaining)<=0:continue
			var plan:Dictionary=city.service_plan("m:%d"%int(i),target_id,false)
			if plan.is_empty():continue
			if best.is_empty() or float(plan.length)<float(best.length):best={"f":dest,"length":plan.length}
		if best.is_empty():continue
		var dest:Dictionary=best.f
		order_serial+=1
		var units:=mini(amount,mini(int(dest.remaining),int(dest.truck_capacity)))
		orders.append({"id":order_serial,"home":target_id,"facility":dest.key,"kind":"garbage","amount":units,"phase":"queued","transfer":true,"source_key":source.key,"created":generation_slot})
		dest.remaining=int(dest.remaining)-units

func day_tick(city)->void:
	var slot:int=city.demography.day*24+int(city.demography.hour)
	settle_orders(city,slot)
	var hours:=clampi(slot-generation_slot,0,24) if generation_slot>=0 else 1
	if city.demography.day>last_day and generation_slot<0:hours=24
	if hours<=0 and city.demography.day<=last_day:return
	generation_slot=slot;last_day=city.demography.day
	rebuild(city,false)
	_generate(city,hours)
	for f in facilities.values():
		if f.active and int(f.processing)>0:
			var available:=float(processing_fraction.get(f.key,0.0))+float(f.processing)*hours/24.0
			var whole:=floori(available+0.000001)
			processing_fraction[f.key]=maxf(0.0,available-whole)
			var treated:=mini(int(storage.get(f.key,0)),whole)
			if treated>0:storage[f.key]=int(storage.get(f.key,0))-treated;waste_treated+=treated
	rebuild(city,true)
	_transfer_requests(city)
	rebuild(city,false)

func ratio(service:String)->float:
	var s:Dictionary=summary.get(service,{})
	return float(s.get("served",0))/float(maxi(1,int(s.get("need",0)))) if int(s.get("need",0))>0 else 1.0

func description(index:int)->String:
	var f:Dictionary=facilities.get(index,{})
	if f.is_empty():return ""
	var label:="%s · %s %d/%d"%[f.reason,DATA.SERVICE_NAMES[f.service],int(f.used),int(f.capacity)]
	if int(f.storage_limit)>0:label+=" · 库存 %d/%d"%[int(f.stored),int(f.storage_limit)]
	if f.service=="garbage":
		var runs:Dictionary={}
		for o in orders:
			if o.facility==f.key and o.phase!="queued":runs[int(o.get("fleet_id",o.id))]=true
		label+=" · 车辆 %d/%d"%[runs.size(),int(f.fleet)]
		if int(f.processing)>0:label+=" · 日处理 %d"%int(f.processing)
		if emptying.get(f.key,false):label+=" · 清运中"
	return label
