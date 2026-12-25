extends RefCounted
## Original minimal construction icons, rendered as small native textures.
static func make(id:String)->ImageTexture:
	var body:=""
	match id:
		"browse":
			body='<circle cx="24" cy="24" r="15" fill="none" stroke="#e0ece6" stroke-width="2.8"/><path d="M29 10L20 21 19 38 28 27Z" fill="#9edbc8" stroke="#e0ece6" stroke-width="1.4"/>'
		"road":
			body='<path d="M16 5H32L42 43H6Z" fill="#6f8b95" stroke="#dce7e8" stroke-width="2"/><path d="M24 6V13M24 19V26M24 32V41" stroke="#ffe6a8" stroke-width="2.5" stroke-linecap="round"/><path d="M16 9L10 41M32 9L38 41" stroke="#e1eae9" stroke-width="1.5"/>'
		"water":
			body='<path d="M24 4C19 13 9 23 9 32a15 15 0 0 0 30 0C39 23 29 13 24 4Z" fill="#62b7df" stroke="#c4edfc" stroke-width="2"/><path d="M16 32c0 5 3 8 8 8" fill="none" stroke="#e6fbff" stroke-width="2.5" stroke-linecap="round"/>'
		"energy":
			body='<path d="M27 3L9 27H23L19 45 39 20H25L27 3Z" fill="#f4cc64" stroke="#fff1c3" stroke-width="2" stroke-linejoin="round"/>'
		"building":
			body='<path d="M6 19L17 9 28 19V42H6Z" fill="#d6c5a4" stroke="#eee6d5" stroke-width="1.8"/><path d="M27 6H40V42H27Z" fill="#88aeb5" stroke="#e3ece8" stroke-width="1.8"/><path d="M12 25H16M20 25H24M12 32H16M20 32H24M32 13H36M32 20H36M32 27H36M32 34H36" stroke="#354e58" stroke-width="3" stroke-linecap="square"/>'
		"civic":
			body='<path d="M6 16L24 6 42 16V20H6ZM9 40H39V44H9Z" fill="#d8ded7"/><path d="M12 21V38M24 21V38M36 21V38" stroke="#c8dfdb" stroke-width="5"/>'
		"education":
			body='<path d="M3 16L24 6 45 16 24 27Z" fill="#e5d8b4" stroke="#f2e8cf" stroke-width="1.5"/><path d="M11 22V33Q24 41 37 33V22L24 29Z" fill="#92b6c5"/><path d="M44 17V35" stroke="#efcf7a" stroke-width="2.5"/>'
		"sanitation":
			body='<path d="M11 15H37L34 43H14Z" fill="#88b8a1" stroke="#dbe8d8" stroke-width="2"/><path d="M7 12H41M18 7H30M19 20V36M29 20V36" stroke="#e0eadf" stroke-width="2.2" stroke-linecap="round"/>'
		"transit":
			body='<rect x="9" y="6" width="30" height="35" rx="7" fill="#86bdcd" stroke="#eff4ed" stroke-width="2"/><rect x="13" y="11" width="22" height="16" rx="2" fill="#29485b"/><circle cx="16" cy="34" r="3" fill="#ffe5a3"/><circle cx="32" cy="34" r="3" fill="#ffe5a3"/>'
		"planning":
			body='<rect x="6" y="6" width="36" height="36" rx="4" fill="#85aeaa" stroke="#e4efdf" stroke-width="2"/><path d="M6 22H42M22 6V42M30 22V42" stroke="#e3ead9" stroke-width="2"/>'
		"terrain":
			body='<path d="M4 38L17 13 26 27 34 8 44 38Z" fill="#8eb48c" stroke="#e2efd8" stroke-width="2"/><path d="M12 23L17 13 22 22M29 20L34 8 38 20" fill="#dee3d7"/>'
		"undo":
			body='<path d="M17 10L5 22l12 12v-9h12c7 0 11 6 11 12 5-14-3-23-14-23H17Z" fill="#dbe6e1" stroke="#dbe6e1" stroke-width="1.2" stroke-linejoin="round"/>'
		"view":
			body='<path d="M6 13H16L20 8H30L34 13H42V37H6Z" fill="none" stroke="#dbeae4" stroke-width="2.8" stroke-linejoin="round"/><circle cx="24" cy="25" r="8" fill="#83b6ad" stroke="#f1f6ed" stroke-width="2"/>'
	var svg:="<svg xmlns='http://www.w3.org/2000/svg' width='48' height='48' viewBox='0 0 48 48'>"+body+"</svg>"
	var img:=Image.new()
	if img.load_svg_from_string(svg,2.0)!=OK:return null
	return ImageTexture.create_from_image(img)
