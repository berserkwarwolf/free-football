extends SceneTree

var failed:=0
var count:=0

func _initialize() -> void:
	call_deferred("_run")

func check(condition:bool, description:String) -> void:
	count+=1
	if condition:
		print("PASS: "+description)
	else:
		failed+=1
		printerr("FAIL: "+description)

func _button(parent:Node, value:String) -> Button:
	for child in parent.get_children():
		if child is Button and child.text==value:
			return child
		var match_button:=_button(child,value)
		if match_button!=null: return match_button
	return null

func _run() -> void:
	root.size=Vector2i(1280,720)
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	check(game.menu_mode=="home" and game.panel.visible,"menu displayed")
	check(game.match_data.players.size()==22,"initial 22-player formation")
	var play:=_button(game,"Jugar partido")
	check(play!=null,"play button exists")
	if play!=null:
		var rect:=play.get_global_rect()
		var viewport_size:Vector2=game.ui.size
		print("Play rect=",rect," viewport=",viewport_size," center ratio=",rect.get_center()/viewport_size)
		check(rect.has_point(Vector2(viewport_size.x*0.5,viewport_size.y*0.68)),"emulator Play target hits button")
		game.team_inputs[0].text="Mi club"
		var begin:=InputEventScreenTouch.new()
		begin.index=0
		begin.pressed=true
		begin.position=rect.get_center()
		Input.parse_input_event(begin)
		await process_frame
		var release:=InputEventScreenTouch.new()
		release.index=0
		release.position=rect.get_center()
		release.pressed=false
		Input.parse_input_event(release)
	await process_frame
	await process_frame
	check(game.menu_mode=="" and game.team_names[0]=="Mi club","custom name and match start")
	check(game.match_data.can_aim() and game.match_data.phase=="kickoff","user kickoff ready")
	check(game.board.visible and game.buttons.visible and not game.panel.visible,"game HUD shown")
	var camera:Camera3D=game.world.camera
	var dest:=camera.unproject_position(Vector3(3,0,-18))
	print("Projected destination=",dest," viewport=",game.ui.size)
	check(dest.x>0 and dest.x<game.ui.size.x and dest.y>0 and dest.y<game.ui.size.y,"pass target on camera screen")
	var start:=camera.unproject_position(Vector3(0,0.3,0))
	var touch:=InputEventScreenTouch.new()
	touch.index=0
	touch.pressed=true
	touch.position=start
	Input.parse_input_event(touch)
	await process_frame
	var drag:=InputEventScreenDrag.new()
	drag.index=0
	drag.position=start.lerp(dest,0.5)+Vector2(30,0)
	Input.parse_input_event(drag)
	await process_frame
	touch=InputEventScreenTouch.new()
	touch.index=0
	touch.pressed=false
	touch.position=dest
	Input.parse_input_event(touch)
	await process_frame
	check(game.match_data.owner == -1 and game.match_data.phase=="playing","touch trajectory releases live ball")
	check(game.match_data.ball_velocity.length()>1.0,"gesture gives ball speed")
	check(not game.drawing and game.overlay.points.is_empty(),"stroke cleared")
	var before:float=game.match_data.clock
	game.pause_button.pressed.emit()
	await process_frame
	await process_frame
	check(game.menu_mode=="pause" and game.match_data.clock==before,"pause freezes clock")
	var resume:=_button(game,"Continuar")
	if resume: resume.pressed.emit()
	check(game.menu_mode=="","resume")
	game.match_data.clock=2699.99
	game.match_data.owner=-1
	game.match_data.phase="playing"
	game.match_data.tick(0.1)
	await process_frame
	check(game.menu_mode=="halftime","halftime screen")
	var second:=_button(game,"Jugar segundo tiempo")
	if second: second.pressed.emit()
	check(game.menu_mode=="" and game.match_data.half==2,"start second half")
	game.match_data.clock=5399.99
	game.match_data.owner=-1
	game.match_data.phase="playing"
	game.match_data.tick(0.1)
	await process_frame
	check(game.menu_mode=="fulltime","fulltime result screen")
	var again:=_button(game,"Jugar de nuevo")
	if again: again.pressed.emit()
	check(game.match_data.score==[0,0] and game.match_data.half==1 and game.menu_mode=="","play again clears match")
	game.queue_free()
	await process_frame
	print("Integration: %d/%d passed" % [count-failed,count])
	call_deferred("quit",1 if failed>0 else 0)
