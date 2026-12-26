extends RefCounted

# 32-unit view box, with room for round caps and antialiasing at every edge.
const ICONS := {
	"cycle": '<path d="M4.5 13A12 12 0 0 1 24.5 7.5L28 11 M28 4V11H21 M27.5 19A12 12 0 0 1 7.5 24.5L4 21 M4 28V21H11"/>',
	"back": '<path d="M14 6L4 16L14 26 M4 16H28"/>',
	"compare": '<path d="M4 4H13V13H4Z M19 4H28V13H19Z M4 19H13V28H4Z M19 19H28V28H19Z"/>',
	"gallery": '<path d="M8 25L2.8 7.5Q2.3 5.5 4.4 5L10 3.5"/><g transform="rotate(10 19 16)"><rect x="10" y="4" width="18" height="24" rx="2"/><path fill="white" stroke="none" d="M19 9L20.6 14.5 25 16 20.6 17.5 19 23 17.4 17.5 13 16 17.4 14.5Z"/></g>',
	"screen": '<path d="M4 12V4H12 M20 4H28V12 M28 20V28H20 M12 28H4V20"/>',
	"restore": '<path d="M3 11H11V3 M21 3V11H29 M29 21H21V29 M11 29V21H3"/>',
	"audio": '<path d="M3 11H8L15 5V27L8 21H3Z M20 11Q25 16 20 21 M24 7Q33 16 24 25"/>',
	"mute": '<path d="M3 11H8L15 5V27L8 21H3Z M20 12L28 20 M20 20L28 12"/>',
	"mix": '<path d="M5 8H10 M16 8H27 M5 16H18 M24 16H27 M5 24H8 M14 24H27"/><circle cx="13" cy="8" r="3"/><circle cx="21" cy="16" r="3"/><circle cx="11" cy="24" r="3"/>',
	"history": '<path d="M4 12A12.5 12.5 0 1 1 4 21 M4 5V12H11 M16 9V16L21 19"/>',
	"monitor": '<rect x="3" y="5" width="26" height="18" rx="3"/><path d="M16 23V28 M10 28H22"/>',
	"brand": '<rect x="4" y="4" width="24" height="24" rx="4"/><circle cx="11" cy="11" r="2.5"/><path d="M5 24L12 17L16 21L22 14L28 20"/>',
	"upload": '<path d="M16 21V4 M8 12L16 4L24 12 M4 19V25Q4 28 7 28H25Q28 28 28 25V19"/>',
	"download": '<path d="M16 4V21 M9 14L16 21L23 14 M4 21V25Q4 28 7 28H25Q28 28 28 25V21"/>',
	"trash": '<path d="M4 8H28 M12 8V4H20V8 M7 8L8.5 26Q9 28 11 28H21Q23 28 23.5 26L25 8 M13 13V23 M19 13V23"/>',
	"lock": '<rect x="6" y="14" width="20" height="14" rx="3"/><path d="M10 14V10A6 6 0 0 1 22 10V14 M16 20V23"/>',
	"plus": '<path d="M5 16H27 M16 5V27"/>',
	"check": '<path d="M4 16L12 24L28 7"/>',
	"down": '<path d="M6 11L16 21L26 11"/>',
	"people": '<circle cx="12" cy="10" r="5"/><path d="M2 27C2 15 22 15 22 27 M21 5A5 5 0 0 1 21 15 M24 19Q30 20 30 26"/>',
	"prev": '<path d="M21 6L11 16 21 26"/>',
	"next": '<path d="M11 6L21 16 11 26"/>',
	"play": '<path fill="white" stroke="white" stroke-linejoin="round" d="M7 4L27 16 7 28Z"/>',
	"star": '<path fill="white" stroke="none" d="M16 0L19 13 32 16 19 19 16 32 13 19 0 16 13 13Z"/>',
	"logo": '<path fill="#ffdd9d" stroke="none" d="M16 2L18.2 13.5 26.5 16 18.2 18.5 16 30 13.8 18.5 5.5 16 13.8 13.5Z"/><ellipse cx="16" cy="16" rx="15" ry="4" transform="rotate(-33 16 16)" stroke="#fff3ce" stroke-width=".9"/><path fill="#fff3ce" stroke="none" d="M25 4L25.5 6 27.5 6.5 25.5 7 25 9 24.5 7 22.5 6.5 24.5 6Z"/>',
}

const BUTTON := '<defs><linearGradient id="gold" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff5cb"/><stop offset=".48" stop-color="#ffde97"/><stop offset="1" stop-color="#f3b75e"/></linearGradient></defs><rect x="2" y="2" width="334" height="86" rx="43" fill="url(#gold)" stroke="#fff3ce" stroke-width="2"/>'

static var textures := {}

static func backdrop() -> ColorRect:
	var background := ColorRect.new()
	var shader := ShaderMaterial.new()
	shader.shader = preload("res://shaders/desk.gdshader")
	background.material = shader
	return background

static func texture(key:String,trim:=false) -> Texture2D:
	var id:=key+":trim" if trim else key
	if not textures.has(id):
		var shape:String=BUTTON if key=="primary" else ICONS[key]
		var size:=Vector2i(338,90) if key=="primary" else Vector2i(32,32)
		var svg:='<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" fill="none" stroke="white" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round">%s</svg>'%[size.x,size.y,shape]
		# Rasterize each path only once. Mipmaps keep thin curves smooth when scaled down.
		var image:=Image.new()
		image.load_svg_from_string(svg,4.)
		if trim:
			# Half a design pixel above the glyph aligns it with the CJK text.
			image=image.get_region(image.get_used_rect().grow_individual(0,2,0,0))
		image.fix_alpha_edges()
		image.generate_mipmaps()
		textures[id]=ImageTexture.create_from_image(image)
	return textures[id]
