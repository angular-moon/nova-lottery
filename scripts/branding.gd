extends RefCounted

const DEFAULT_NAME := "NOVA"
const DEFAULT_TITLE := "星耀盛典"
const ICON_PATH := "res://art/nova.svg"
const MAX_SIDE := 256

static func defaults() -> Dictionary:
	return {"name":DEFAULT_NAME,"message":"","logo":PackedByteArray()}

static func default_icon() -> Image:
	return load(ICON_PATH).get_image()

static func validate(brand:Variant) -> String:
	if not brand is Dictionary or not brand.get("name") is String or not brand.get("message") is String:
		return "品牌信息格式有误"
	if not brand.name.strip_edges() or brand.name.length()>16 or brand.name.strip_escapes()!=brand.name:
		return "品牌名称请填写 1 至 16 个字"
	if brand.message.length()>48 or brand.message.strip_escapes()!=brand.message:
		return "待场文案最多 48 个字"
	if not brand.get("logo") is PackedByteArray or brand.logo.size()>512*1024:
		return "品牌图标格式有误"
	if brand.logo and not texture(brand):
		return "品牌图标无法读取"
	return ""

static func import_logo(path:String,brand:Dictionary) -> String:
	var file:=FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()>8*1024*1024:
		return "无法打开图标，请选择不超过 8 MB 的图片"
	var image:=Image.new()
	if path.get_extension().to_lower() not in ["png","jpg","jpeg","webp"] or image.load(path)!=OK or image.is_empty():
		return "请使用有效的 PNG、JPG 或 WebP 图片"
	var scale:=minf(1.,float(MAX_SIDE)/maxi(image.get_width(),image.get_height()))
	if scale<1.:
		image.resize(maxi(1,roundi(image.get_width()*scale)),maxi(1,roundi(image.get_height()*scale)),Image.INTERPOLATE_LANCZOS)
	brand.logo=image.save_png_to_buffer()
	return ""

static func texture(brand:Dictionary) -> Texture2D:
	if not brand.get("logo"):
		return null
	var image:=Image.new()
	if image.load_png_from_buffer(brand.logo)!=OK or maxi(image.get_width(),image.get_height())>MAX_SIDE:
		return null
	return ImageTexture.create_from_image(image)

static func paint(canvas:CanvasItem,logo:Texture2D,center:Vector2,side:float):
	var size:=logo.get_size()
	size*=side/maxf(size.x,size.y)
	canvas.draw_texture_rect(logo,Rect2(center-size*.5,size),false)

static func fit(font:Font,text:String,pt:int,width:float) -> int:
	var measured:=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
	return mini(pt,floori(pt*width/maxf(measured,1.)))
