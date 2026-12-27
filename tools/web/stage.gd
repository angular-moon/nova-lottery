extends "res://scripts/stage_base.gd"

# Each theme has its own set of card, sky and reveal shaders.
static var _primed:={}

# WebGL compiles programs on their first draw. Render the gallery card and
# particle materials behind a curtain before any round can be started.
func _ready():
	super()
	if _primed.has(library.fanren):
		return
	set_process(false)
	set_process_input(false)
	var curtain:=CanvasLayer.new()
	curtain.layer=30
	add_child(curtain)
	var cover:=ColorRect.new()
	cover.color=Color("080e22")
	curtain.add_child(cover)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label:=Label.new()
	label.text="NOVA     ·     正在准备舞台特效"
	label.add_theme_font_size_override("font_size",32)
	label.add_theme_color_override("font_color",Color("ffdf9d"))
	cover.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	await RenderingServer.frame_post_draw
	var card:=collection.cards[0]
	card.engrave(0,"NOVA","")
	card.variant_art(library,1,library.first)
	card.update_surface(0.,true)
	card.show()
	galaxy.rank=0
	galaxy.sparks(2.,.5,1.)
	crystals.advance(2.,.5,1.)
	regalia.animate(0.,0,2.,1.,card,0.,Vector3(0.,0.,-11.))
	await RenderingServer.frame_post_draw
	card.hide()
	regalia.hide()
	crystals.hide()
	galaxy.rank=pool.tier
	galaxy.sparks(-1.,-1.,0.)
	_primed[library.fanren]=true
	curtain.queue_free()
	set_process_input(true)
	set_process(true)

# Use the session's synchronous transaction in a single-threaded WASM build.
# It selects only once and applies the result only if the store accepts it.
func _commit_round(return_to_desk:=false):
	var issue:=session.draw() if state==Mode.SPIN else session.acknowledge()
	if issue:
		leave(issue)
		return
	_return_after_save=return_to_desk
	_finish_commit()
