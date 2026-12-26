extends "res://scripts/music_setup_base.gd"

const Upload=preload("res://scripts/web_file.gd")
var _files:=[Upload.new(),Upload.new(),Upload.new()]

func choose_file(index:int):
	toast.hide()
	_files[index].pick(self,".ogg,.wav,.mp3",64*1024*1024,selected_file.bind(index))

func dismiss():
	super()
	for upload in _files:
		upload.clear()
