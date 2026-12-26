extends "res://scripts/app_base.gd"

# No TCP remote, projector preview or separate audience window in a browser.
func _process(_dt):
	if desk and desk.visible and is_instance_valid(desk.output_button):
		assets.library.warm_up()
		desk.output_button.text="舞台设置    ·    "+output.label_for(output.mode)
