extends RefCounted
## All quantities are fictional game balancing units, not real facility specifications.
const TYPES:={
	"police":{"name":"警察局","category":"civic","service":"security","size":Vector2(26,22),"radius":18.0,"cost":4200,"demand":12,"population":0,"jobs":9,"capacity":400,"reach":450.0,"maintenance":8,"storage":0},
	"clinic":{"name":"诊所","category":"civic","service":"health","size":Vector2(19,17),"radius":14.0,"cost":3000,"demand":10,"population":0,"jobs":6,"capacity":200,"reach":320.0,"maintenance":6,"storage":0},
	"hospital":{"name":"医院","category":"civic","service":"health","size":Vector2(46,34),"radius":30.0,"cost":11000,"demand":30,"population":0,"jobs":30,"capacity":1800,"reach":950.0,"maintenance":21,"storage":0},
	"government":{"name":"政府大楼","category":"civic","service":"administration","size":Vector2(40,29),"radius":27.0,"cost":7800,"demand":18,"population":0,"jobs":24,"capacity":2400,"reach":1200.0,"maintenance":12,"storage":0},
	"fire_station":{"name":"消防站","category":"civic","service":"fire","size":Vector2(30,22),"radius":20.0,"cost":4500,"demand":12,"population":0,"jobs":10,"capacity":600,"reach":550.0,"maintenance":9,"storage":0},
	"prison":{"name":"监狱","category":"civic","service":"detention","size":Vector2(55,42),"radius":36.0,"cost":9000,"demand":24,"population":0,"jobs":18,"capacity":1200,"reach":1100.0,"maintenance":16,"storage":0},
	"primary":{"name":"小学","category":"education","service":"primary","size":Vector2(32,28),"radius":23.0,"cost":4800,"demand":12,"population":0,"jobs":12,"capacity":120,"reach":450.0,"maintenance":9,"storage":0},
	"secondary":{"name":"中学","category":"education","service":"secondary","size":Vector2(42,30),"radius":28.0,"cost":7200,"demand":18,"population":0,"jobs":18,"capacity":220,"reach":650.0,"maintenance":13,"storage":0},
	"university":{"name":"大学","category":"education","service":"higher","size":Vector2(66,50),"radius":43.0,"cost":15000,"demand":32,"population":0,"jobs":40,"capacity":450,"reach":1300.0,"maintenance":25,"storage":0},
	"national_library":{"name":"国家图书馆","category":"education","service":"library","size":Vector2(43,33),"radius":29.0,"cost":10000,"demand":18,"population":0,"jobs":18,"capacity":1800,"reach":1400.0,"maintenance":15,"storage":0},
	"landfill":{"name":"垃圾填埋场","category":"sanitation","service":"garbage","size":Vector2(55,40),"radius":36.0,"cost":5000,"demand":8,"population":0,"jobs":8,"capacity":1500,"reach":2400.0,"maintenance":7,"storage":18000,"fleet":4,"truck_capacity":120},
	"incinerator":{"name":"垃圾焚烧厂","category":"sanitation","service":"garbage","size":Vector2(50,35),"radius":33.0,"cost":11000,"demand":25,"population":0,"jobs":16,"capacity":2600,"reach":3000.0,"maintenance":19,"storage":5200,"fleet":5,"truck_capacity":150,"processing":2600},
	"waste_recovery":{"name":"资源回收中心","category":"sanitation","service":"garbage","size":Vector2(42,28),"radius":28.0,"cost":8500,"demand":16,"population":0,"jobs":12,"capacity":1800,"reach":2800.0,"maintenance":13,"storage":3600,"fleet":4,"truck_capacity":120,"processing":1800},
	"waste_transfer":{"name":"垃圾转运站","category":"sanitation","service":"garbage","size":Vector2(36,25),"radius":25.0,"cost":6200,"demand":10,"population":0,"jobs":8,"capacity":2100,"reach":2200.0,"maintenance":9,"storage":4800,"fleet":5,"truck_capacity":120},
	"cemetery":{"name":"公墓","category":"sanitation","service":"death","size":Vector2(45,34),"radius":30.0,"cost":4000,"demand":5,"population":0,"jobs":5,"capacity":30,"reach":1200.0,"maintenance":5,"storage":800},
	"crematorium":{"name":"火葬场","category":"sanitation","service":"death","size":Vector2(30,25),"radius":21.0,"cost":6800,"demand":12,"population":0,"jobs":8,"capacity":50,"reach":1500.0,"maintenance":10,"storage":0},
}
const GROUPS:={"civic":"公共服务","education":"教育","sanitation":"垃圾与殡葬"}
const SERVICE_NAMES:={"security":"治安","health":"医疗","administration":"行政","fire":"消防","detention":"监狱","primary":"小学","secondary":"中学","higher":"大学","library":"图书馆","garbage":"垃圾","death":"殡葬"}
static func has(id:String)->bool:return TYPES.has(id)
static func choices(category:String)->Array:
	var result:Array=[]
	for id in TYPES:
		if TYPES[id].category==category:result.append([id,"%s %d"%[TYPES[id].name,TYPES[id].cost]])
	return result
