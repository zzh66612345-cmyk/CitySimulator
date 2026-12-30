extends RefCounted
## V0.13. All values are simulation units, not real currency, time or medical data.
## Every resident participates in the economy. Rendered traffic is a bounded sample.
const CIVIC=preload("res://scripts/civic_catalog.gd")
const MAX_SHIPMENTS:=160
const MAX_INCIDENTS:=160
const INDUSTRY_SECTORS:={"auto":"综合工业","farming":"农业原料","forestry":"林业原料","mining":"矿产开采","manufacturing":"加工制造","warehouse":"仓储物流"}
const EXTRACTORS:=["farming","forestry","mining"]
var companies:Dictionary={}
var live:Dictionary={}
var staff:Dictionary={}
var shipments:Array=[]
var incidents:Array=[]
var incident_serial:=0
var last_hour:=-1
var last_day:=-1
var serial:=0
var rng:=RandomNumberGenerator.new()
var last:Dictionary={}
var totals:Dictionary={}
var school_counts:Dictionary={}
var school_waiting:=0
var event_counts:Dictionary={"health":0,"security":0,"fire":0,"failed":0}
var route_cache:Dictionary={}
var delivered_trips:Array=[]
var market_signals:Dictionary={}
var market_samples:=0

func _init()->void:rng.seed=491425
func _key(p:Dictionary)->String:return "%s:%.2f:%.2f"%[p.kind,float(p.x),float(p.z)]
func _industry(kind:String)->bool:return kind in ["factory","ind_low"]
func _trade(kind:String)->bool:return _industry(kind) or kind in ["shop","com_low","com_high","office"]
func _now(city)->int:return city.demography.day*24+int(city.demography.hour)
func _point(p:Dictionary)->Vector2:return Vector2(float(p.x),float(p.z))
func _service(city,id:String)->bool:
	var s:Array=city.utilities.manual_service[int(id.substr(2))] if id.begins_with("m:") else city.utilities.zone_service.get(id,[false,false,false])
	return s.size()==3 and s[0] and s[1] and s[2]
func reconcile(city)->void:
	var d=city.demography
	d.market_pressure=roundi(30.0*float(last.get("unmet",0))/maxf(1.0,float(last.get("demand",0))))
	d.market_signals=market_signals.duplicate()
	live.clear();staff.clear();route_cache.clear()
	for id in d.workplaces:
		var p:Dictionary=d.workplaces[id]
		staff[id]=0
		if not _trade(p.kind):continue
		var key:=_key(p)
		live[key]=str(id)
		if not companies.has(key):
			companies[key]={"kind":p.kind,"cash":500+int(p.capacity)*80,"raw":0,"goods":0,"produced":0,"sold":0,"profit":0,"closed_until":0,"level":1,"sales":0}
	for key in companies.keys():
		if not live.has(key):companies.erase(key)
		elif _industry(str(companies[key].kind)):
			var firm:Dictionary=companies[key]
			if not INDUSTRY_SECTORS.has(str(firm.get("sector",""))):firm.sector="auto"
			if not firm.has("extracted"):firm.extracted=0
			if not firm.has("last_output"):firm.last_output=0
			if not firm.has("dispatched"):firm.dispatched=0
	var closed:Dictionary={}
	for key in live:
		if int(companies[key].closed_until)>_now(city):closed[live[key]]=true
	if d.closed_jobs!=closed:
		d.closed_jobs=closed;d._assign_jobs();d._stats(city.development.plots)
	for h in d.households.values():
		for p in h.members:
			d.ensure_person(p)
			var id:String=str(p.job)
			if staff.has(id):staff[id]=int(staff[id])+1
	if last_hour<0:last_hour=_now(city)
	if last_day<0:last_day=city.demography.day

func _work(city,key:String)->Dictionary:
	return city.demography.workplaces.get(live.get(key,""),{})
func _running(city,key:String,slot:int)->bool:
	return companies.has(key) and live.has(key) and int(companies[key].closed_until)<=slot and int(staff.get(live[key],0))>0 and _service(city,live[key])
func _route(city,a:Dictionary,b:Dictionary,mode:String)->Dictionary:
	var cache_key:="%s/%s/%s"%[mode,_key(a) if not a.is_empty() else "",_key(b) if not b.is_empty() else ""]
	if route_cache.has(cache_key):return route_cache[cache_key]
	var plan:Dictionary={}
	if mode=="import" and not b.is_empty():plan=city.network.parking_arrival(int(b.road),_point(b))
	elif mode=="export" and not a.is_empty():plan=city.network.parking_exit(int(a.road),_point(a))
	elif not a.is_empty() and not b.is_empty():plan=city.network.parking_commute(int(a.road),_point(a),int(b.road),_point(b))
	if route_cache.size()<512:route_cache[cache_key]=plan
	return plan
func _reserved(target:String,product:String)->int:
	var n:=0
	for t in shipments:
		if t.target==target and t.product==product:n+=int(t.amount)
	return n
func _queue(city,source:String,target:String,product:String,amount:int,slot:int)->bool:
	if amount<=0 or shipments.size()>=MAX_SHIPMENTS:return false
	var mode:="import" if source.is_empty() else ("export" if target.is_empty() else "local")
	var a:=_work(city,source);var b:=_work(city,target)
	var plan:=_route(city,a,b,mode)
	if plan.is_empty():return false
	var cost:=amount*(2 if product=="raw" else 4)
	if not target.is_empty():
		if int(companies[target].cash)<cost:return false
		companies[target].cash-=cost;companies[target].profit-=cost
	if not source.is_empty():companies[source][product]-=amount
	serial+=1
	shipments.append({"id":serial,"source":source,"target":target,"product":product,"amount":amount,"cost":cost,"mode":mode,"due":slot+maxi(1,ceili(float(plan.length)/1800.0))})
	# The route is reconstructed from current roads, not saved edge indices.
	if not source.is_empty() and _industry(str(companies[source].kind)):companies[source].dispatched=int(companies[source].get("dispatched",0))+amount
	if delivered_trips.size()<6:delivered_trips.append({"source":source,"target":target,"mode":mode,"product":product,"amount":amount})
	return true
func _record(key:String,n:int)->void:
	last[key]=int(last.get(key,0))+n;totals[key]=int(totals.get(key,0))+n
func _settle_shipments(city,slot:int)->void:
	for i in range(shipments.size()-1,-1,-1):
		var t:Dictionary=shipments[i]
		if int(t.due)>slot:continue
		var valid:bool=(str(t.source).is_empty() or live.has(t.source)) and (str(t.target).is_empty() or live.has(t.target))
		if valid:valid=not _route(city,_work(city,t.source),_work(city,t.target),t.mode).is_empty()
		if valid:
			if not str(t.target).is_empty():companies[t.target][t.product]+=int(t.amount)
			if not str(t.source).is_empty():
				var seller:Dictionary=companies[t.source]
				seller.cash+=int(t.cost);seller.sales+=int(t.cost);seller.profit+=int(t.cost)
				_record("industrial_sales",int(t.cost))
			_record(t.mode,int(t.amount))
		else:
			if companies.has(t.target):companies[t.target].cash+=int(t.cost);companies[t.target].profit+=int(t.cost)
			if companies.has(t.source):companies[t.source][t.product]+=int(t.amount)
			_record("cancelled",int(t.amount))
		shipments.remove_at(i)

func set_industry_sector(key:String,sector:String)->bool:
	if not companies.has(key) or not _industry(str(companies[key].kind)) or not INDUSTRY_SECTORS.has(sector):return false
	companies[key].sector=sector
	return true

func industry_info(city,key:String)->Dictionary:
	if not companies.has(key) or not live.has(key):return {}
	var f:Dictionary=companies[key];var job:=_work(city,key)
	var sector:=str(f.get("sector","auto"));var workers:=int(staff.get(live[key],0))
	var condition:="运行中"
	if not _service(city,live[key]):condition="缺少水电或排污"
	elif workers<=0:condition="缺少工人"
	elif int(f.closed_until)>_now(city):condition="停产"
	elif sector in EXTRACTORS:
		if city.urban.industry_resource(_point(job),sector)<35:condition="资源不足"
		elif city.urban.industry_remaining(_point(job),sector)<=0:condition="资源耗尽"
		elif int(f.raw)>=workers*24:condition="原料库存已满"
	elif sector!="warehouse":
		if int(f.raw)<=0:condition="等待原料"
		elif int(f.goods)>=workers*20:condition="商品库存已满"
	return {"sector":sector,"name":INDUSTRY_SECTORS.get(sector,"综合工业"),"condition":condition,"raw":int(f.raw),"goods":int(f.goods),"workers":workers,"capacity":int(job.get("capacity",0)),"inbound":_reserved(key,"raw")+_reserved(key,"goods"),"outbound":int(f.get("dispatched",0)),"extracted":int(f.get("extracted",0)),"produced":int(f.produced),"output":int(f.get("last_output",0)),"stock":city.urban.industry_remaining(_point(job),sector) if sector in EXTRACTORS else -1}

func _market(city,slot:int)->void:
	var d=city.demography
	var shops:Dictionary={};var factories:Dictionary={};var suppliers:Dictionary={};var processors:Array=[];var warehouses:Array=[]
	for key in live:
		var firm:Dictionary=companies[key]
		var job:=_work(city,key)
		if int(firm.closed_until)>0 and int(firm.closed_until)<=slot:
			firm.closed_until=0;firm.cash=maxi(int(firm.cash),100+int(job.capacity)*30)
		if not _running(city,key,slot):continue
		var workers:=int(staff[live[key]])
		var group:=int(job.commute)
		if firm.kind=="office":
			# Offices export services (not physical goods), only when staffed and connected.
			if int(job.commute)>=0 and city.network.gateways.size()>0:
				var revenue:=workers*(3+int(firm.level));firm.cash+=revenue;firm.profit+=revenue;firm.sales+=revenue
				_record("office_sales",revenue);_record("industrial_sales",revenue)
			continue
		if _industry(firm.kind):
			var sector:=str(firm.get("sector","auto"));firm.last_output=0
			if sector in EXTRACTORS:
				if not suppliers.has(group):suppliers[group]=[]
				suppliers[group].append(key)
				var output:int=city.urban.extract_industry(_point(job),sector,mini(workers*3,maxi(0,workers*24-int(firm.raw))))
				firm.raw+=output;firm.extracted=int(firm.get("extracted",0))+output;firm.last_output=output
				if output>0:_record("extracted",output)
				continue
			if not factories.has(group):factories[group]=[]
			factories[group].append(key)
			if sector=="warehouse":warehouses.append(key);continue
			processors.append(key)
			var n:=mini(int(firm.raw),mini(workers*2,maxi(0,workers*20-int(firm.goods))))
			firm.raw-=n;firm.goods+=n;firm.produced+=n;firm.last_output=n
			_record("produced",n)
		else:
			if not shops.has(group):shops[group]=[]
			shops[group].append(key)
	# Processors obtain domestic materials before importing. Automatic industrial
	# lots preserve the original mixed production mode for existing saves.
	for key in processors:
		var firm:Dictionary=companies[key];var job:=_work(city,key)
		var workers:=int(staff[live[key]])
		var need:=maxi(0,workers*8-int(firm.raw)-_reserved(key,"raw"))
		for source in suppliers.get(int(job.commute),[]):
			if need<=0:break
			var n:=mini(need,mini(int(companies[source].raw),int(firm.cash)/2))
			if _queue(city,source,key,"raw",n,slot):need-=n
		if need>0 and str(firm.get("sector","auto"))=="auto":
			var position:=_point(job)
			if city.urban.resource_at(position).y>=48:
				var raw:int=city.urban.extract(position,mini(need,workers*2))
				firm.raw+=raw;need-=raw;firm.extracted=int(firm.get("extracted",0))+raw
				if raw>0:_record("extracted",raw)
		if need>0:_queue(city,"",key,"raw",mini(need,int(firm.cash)/2),slot)
	# Distribution depots buffer goods from local factories, then supply shops.
	for key in warehouses:
		var firm:Dictionary=companies[key];var job:=_work(city,key)
		var need:=maxi(0,int(staff[live[key]])*30-int(firm.goods)-_reserved(key,"goods"))
		for source in factories.get(int(job.commute),[]):
			if need<=0:break
			if source==key or str(companies[source].get("sector","auto"))=="warehouse":continue
			var n:=mini(need,mini(maxi(0,int(companies[source].goods)-int(staff[live[source]])*4),int(firm.cash)/4))
			if _queue(city,source,key,"goods",n,slot):need-=n
		if need>0:_queue(city,"",key,"goods",mini(need,int(firm.cash)/4),slot)
	for group in suppliers:
		for key in suppliers[group]:
			var n:=maxi(0,int(companies[key].raw)-int(staff[live[key]])*10)
			if n>0:_queue(city,key,"","raw",n,slot)
	# Retailers order from connected domestic suppliers first; imports cover shortages.
	for group in shops:
		for key in shops[group]:
			var firm:Dictionary=companies[key]
			var need:=maxi(0,int(staff[live[key]])*10-int(firm.goods)-_reserved(key,"goods"))
			for source in factories.get(group,[]):
				if need<=0:break
				var n:=mini(need,mini(int(companies[source].goods),int(firm.cash)/4))
				if _queue(city,source,key,"goods",n,slot):need-=n
			if need>0:_queue(city,"",key,"goods",mini(need,int(firm.cash)/4),slot)
	for group in factories:
		for key in factories[group]:
			var reserve:=int(staff[live[key]])*(32 if str(companies[key].get("sector","auto"))=="warehouse" else 10)
			var n:=maxi(0,int(companies[key].goods)-reserve)
			if n>0:_queue(city,key,"","goods",n,slot)
	# One household purchase per person per four hours, staggered by household.
	for h in d.households.values():
		var home:Dictionary=d.homes.get(h.home,{})
		if home.is_empty():continue
		var group:=int(home.commute)
		var nearby:Array=shops.get(group,[])
		for p in h.members:
			p.activity="在家";p.destination=""
			var age:float=p.age
			var job_id:String=str(p.job)
			var hourly_wage:=0
			if not job_id.is_empty():
				var job:Dictionary=d.workplaces.get(job_id,{})
				if not job.is_empty():
					var key:=_key(job)
					if companies.has(key):
						var firm:Dictionary=companies[key]
						if _running(city,key,slot):
							hourly_wage=mini(int(firm.cash),2+int(p.education))
							firm.cash-=hourly_wage;firm.profit-=hourly_wage
					else:hourly_wage=3
			p.income=hourly_wage;p.wallet=mini(10000,int(p.wallet)+hourly_wage)
			if int(p.get("sick",0))>0:p.activity="生病"
			elif int(slot%24)>=7 and int(slot%24)<17:
				if not str(p.school).is_empty() and d.workplaces.has(p.school):p.destination=p.school;p.activity="上学"
				elif not job_id.is_empty():p.destination=job_id;p.activity="工作"
		if (int(h.members[0].id)+slot)%4!=0:continue
		var wallet:=0
		for p in h.members:wallet+=int(p.wallet)
		var need:int=h.members.size()
		_record("demand",need)
		var affordable:=mini(need,wallet/7)
		_record("affordable",affordable)
		var bought:=0
		for key in nearby:
			if bought>=need:break
			var firm:Dictionary=companies[key]
			var n:=mini(need-bought,mini(int(firm.goods),wallet/7))
			if n<=0:continue
			var cost:=n*7;wallet-=cost;firm.goods-=n;firm.cash+=cost;firm.sales+=cost;firm.sold+=n;firm.profit+=cost
			var remaining:=cost
			for p in h.members:
				var paid:=mini(remaining,int(p.wallet));p.wallet-=paid;remaining-=paid
				if remaining<=0:break
			bought+=n;_record("sold",n);_record("commercial_sales",cost)
			for p in h.members:
				if float(p.age)>=18 and int(slot%24)>=17 and int(slot%24)<=21:
					p.activity="购物";p.destination=live[key];break
		if bought<need:_record("unmet",need-bought)
		if need>affordable:_record("unaffordable",need-affordable)
		if affordable>bought:
			_record("access_shortfall" if nearby.is_empty() else "stock_shortfall",affordable-bought)
		for p in h.members:
			p.happy=clampi(int(p.happy)+(1 if bought==need else -1),0,100)
	for key in live:
		var firm:Dictionary=companies[key]
		if int(firm.cash)<2 and int(firm.closed_until)==0:firm.closed_until=slot+24
		firm.level=clampi(1+int(int(firm.sold)+int(firm.produced))/500,1,3)

func _facility(city,home:Dictionary,kind:String,remaining:Dictionary)->String:
	var chosen:="";var best:=INF
	for i in city.civic.facilities:
		var f:Dictionary=city.civic.facilities[i]
		var id:="m:%d"%int(i)
		if f.service!=kind or not f.active or int(remaining.get(id,0))<=0 or int(f.component)!=int(home.component):continue
		var distance:=_point(home).distance_to(f.point)
		if distance>float(f.reach):continue
		if kind in ["health","security","fire"]:
			var route:Dictionary=city.service_plan(id,str(home.id),false)
			if route.is_empty():continue
			distance=float(route.length)
		if distance>=best:continue
		var job:Dictionary=city.demography.workplaces.get(id,{})
		if job.is_empty() or int(job.commute)<0 or int(job.commute)!=int(home.commute):continue
		chosen=id;best=distance
	return chosen
func _capacity(city,schools:bool)->Dictionary:
	var result:Dictionary={}
	for i in city.civic.facilities:
		var f:Dictionary=city.civic.facilities[i];var id:="m:%d"%int(i)
		var workers:=int(staff.get(id,0))
		if not f.active or workers==0:continue
		if schools:result[id]=mini(int(f.capacity),workers*15)
		else:result[id]=mini(int(f.get("fleet",2)),maxi(1,workers/2))
	return result
func _daily(city,slot:int)->void:
	var d=city.demography
	var seats:=_capacity(city,true)
	school_counts.clear();school_waiting=0
	for h in d.households.values():
		var home:Dictionary=d.homes.get(h.home,{})
		if home.is_empty():continue
		for p in h.members:
			var age:float=p.age
			var stage:="primary" if age>=6 and age<12 else ("secondary" if age>=12 and age<18 else ("higher" if age>=18 and age<25 and int(p.education)>=2 and int(p.education)<3 else ""))
			p.school=""
			if str(p.get("school_track",""))!=stage:p.school_days=0;p.school_track=stage
			if not stage.is_empty():
				var id:=_facility(city,home,stage,seats)
				if id.is_empty():school_waiting+=1
				else:
					p.school=id;seats[id]-=1;school_counts[stage]=int(school_counts.get(stage,0))+1
					p.school_days=int(p.school_days)+1
					if int(p.school_days)>=(24 if city.urban.policy(_point(home),"education") else 30):
						var degree:int={"primary":1,"secondary":2,"higher":3}[stage]
						if degree>int(p.education):d.lifecycle.graduates+=1;d._life_event("毕业",p)
						p.education=maxi(int(p.education),degree);p.school_days=0
			if incidents.size()<MAX_INCIDENTS and int(p.sick)==0 and rng.randf()<0.006+maxf(0.0,85.0-float(p.health))*0.0005:
				p.sick=1;incidents.append({"kind":"health","person":int(p.id),"household":str(h.get("id","")),"point":[home.x,home.z],"due":slot+24,"arrival":-1,"facility":""})
		if incidents.size()<MAX_INCIDENTS and rng.randf()<0.008:
			var kind:="fire" if rng.randf()<0.45 else "security"
			var duplicate:=false
			for event in incidents:
				if event.kind==kind and str(event.get("home_key",""))==_key(home):duplicate=true;break
			if not duplicate:incidents.append({"kind":kind,"home_key":_key(home),"point":[home.x,home.z],"due":slot+12,"arrival":-1,"facility":""})
	# Workplace fires are independent of residential events.
	for key in live:
		if incidents.size()>=MAX_INCIDENTS:break
		if not _industry(str(companies[key].kind)) or int(staff.get(live[key],0))<=0:continue
		var job:=_work(city,key)
		if job.is_empty() or rng.randf()>0.012:continue
		var exists:=false
		for incident in incidents:
			if incident.kind=="fire" and incident.get("home_key","")==key:exists=true;break
		if not exists:incidents.append({"kind":"fire","home_key":key,"point":[job.x,job.z],"due":slot+12,"arrival":-1,"facility":""})

func _incidents(city,slot:int)->void:
	if incidents.is_empty():return
	var d=city.demography
	var homes:Dictionary={};var persons:Dictionary={}
	for id in d.homes:homes[_key(d.homes[id])]=id
	for id in d.workplaces:homes[_key(d.workplaces[id])]=id
	for h in d.households.values():
		for p in h.members:persons[int(p.id)]={"p":p,"home":str(h.home)}
	var capacity:=_capacity(city,false)
	var assigned:Dictionary={}
	for car in city.cars:
		if str(car.get("vehicle_type","")) in ["health","fire","security"]:
			var depot:String=str(car.get("service_origin",""))
			if not depot.is_empty():capacity[depot]=maxi(0,int(capacity.get(depot,0))-1)
			if car.has("incident_id"):assigned[int(car.incident_id)]=str(car.get("trip_target",""))
	# Earliest deadlines first; remove backwards without invalidating indexes.
	incidents.sort_custom(func(a,b):return int(a.get("due",0))>int(b.get("due",0)))
	for i in range(incidents.size()-1,-1,-1):
		var t:Dictionary=incidents[i]
		var member:Dictionary=persons.get(int(t.get("person",-1)),{})
		var id:String=str(member.get("home",homes.get(t.get("home_key",""),"")))
		if not d.homes.has(id) and not d.workplaces.has(id):incidents.remove_at(i);continue
		var home:Dictionary=d.homes.get(id,d.workplaces.get(id,{}))
		if not t.has("id"):incident_serial+=1;t.id=incident_serial;t.dispatched=false
		t.home=id
		if int(t.due)<=slot and not bool(t.get("overdue",false)):
			if not member.is_empty():member.p.sick=0;member.p.health=maxi(15,int(member.p.health)-12);member.p.happy=maxi(0,int(member.p.happy)-10)
			else:
				for h in d.households.values():
					if h.home==id:
						for p in h.members:p.happy=maxi(0,int(p.happy)-10)
			event_counts.failed+=1;t.overdue=true
		# A live assignment prevents duplicate dispatch. If a patient moved,
		# the original car returns after reaching its old address without clearing the event.
		if assigned.has(int(t.id)):
			t.dispatched=str(assigned[int(t.id)])==id
			continue
		t.dispatched=false
		var available:=capacity.duplicate()
		for attempt in range(3):
			var facility:=_facility(city,home,t.kind,available)
			if facility.is_empty():break
			if city._dispatch_sample_trip(facility,id,str(t.kind),-1,int(t.id)):
				t.facility=facility;t.dispatched=true;capacity[facility]-=1
				if not member.is_empty():member.p.activity="等待救援";member.p.destination=facility
				break
			available.erase(facility)

func vehicle_arrived(city,id:int,lot:String)->bool:
	for i in range(incidents.size()):
		var t:Dictionary=incidents[i]
		if int(t.get("id",-1))!=id:continue
		if str(t.get("home",""))!=lot:
			t.dispatched=false;return false
		for h in city.demography.households.values():
			for p in h.members:
				if int(p.id)==int(t.get("person",-1)):
					if str(h.home)!=lot:t.dispatched=false;return false
					p.sick=0;p.health=mini(100,int(p.health)+12);p.activity="在家"
		event_counts[t.kind]=int(event_counts.get(t.kind,0))+1;incidents.remove_at(i)
		return true
	return false

func vehicle_lost(id:int)->void:
	for t in incidents:
		if int(t.get("id",-1))==id:t.dispatched=false

func reset_fleet()->void:
	for t in incidents:t.dispatched=false;t.arrival=-1

func _observe_market()->void:
	var need:=int(last.get("demand",0))
	if need<=0:return
	var affordable:=int(last.get("affordable",0))
	var measurements:Dictionary={"affordability":float(affordable)/need,"access_gap":float(last.get("access_shortfall",0))/maxi(1,affordable),"stock_gap":float(last.get("stock_shortfall",0))/maxi(1,affordable)}
	for key in measurements:
		market_signals[key]=measurements[key] if market_samples==0 else lerpf(float(market_signals.get(key,measurements[key])),float(measurements[key]),0.24)
	market_samples+=1

func tick(city)->void:
	var now:=_now(city)
	if last_hour<0:reconcile(city)
	if now<=last_hour:return
	reconcile(city)
	delivered_trips.clear()
	for slot in range(maxi(last_hour+1,now-23),now+1):
		for firm in companies.values():firm.sales=0
		last={"demand":0,"sold":0,"unmet":0,"produced":0,"import":0,"export":0,"local":0,"commercial_sales":0,"industrial_sales":0,"cancelled":0}
		_settle_shipments(city,slot)
		_market(city,slot)
		_observe_market()
		city.demography.market_signals=market_signals.duplicate()
		if int(slot/24)>last_day:
			last_day=int(slot/24);_daily(city,slot)
		_incidents(city,slot)
	last_hour=now
	reconcile(city)

func snapshot()->Dictionary:
	return {"companies":companies.duplicate(true),"shipments":shipments.duplicate(true),"incidents":incidents.duplicate(true),"incident_serial":incident_serial,"last_hour":last_hour,"last_day":last_day,"last":last.duplicate(),"totals":totals.duplicate(),"school_counts":school_counts.duplicate(),"school_waiting":school_waiting,"event_counts":event_counts.duplicate(),"market_signals":market_signals.duplicate(),"market_samples":market_samples,"serial":serial,"rng":str(rng.state)}
func restore(data:Dictionary)->void:
	companies=data.get("companies",{}).duplicate(true);shipments=data.get("shipments",[]).duplicate(true);incidents=data.get("incidents",[]).duplicate(true);incident_serial=int(data.get("incident_serial",0));reset_fleet()
	last_hour=int(data.get("last_hour",-1));last_day=int(data.get("last_day",-1));last=data.get("last",{}).duplicate();totals=data.get("totals",{}).duplicate()
	school_counts=data.get("school_counts",{}).duplicate();school_waiting=int(data.get("school_waiting",0));event_counts=data.get("event_counts",{"health":0,"security":0,"fire":0,"failed":0}).duplicate();serial=int(data.get("serial",0))
	market_signals=data.get("market_signals",{}).duplicate();market_samples=int(data.get("market_samples",0))
	rng.seed=491425
	if data.has("rng"):rng.state=int(str(data.rng))
	delivered_trips.clear()
