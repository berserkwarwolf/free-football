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
	# A goal pauses play for its celebration, ignores gestures, then restarts.
	var live=game.match_data
	for i in range(11,22): live.players[i].pos=Vector2(-25+i,-20)
	live.restart("free_kick",0,Vector2(1.5,-47))
	live.strike(Vector2(1.5,-56),0.0,0.05,1.0)
	for i in range(240):
		if game.goal_time>0.0: break
		await process_frame
	check(game.goal_time>0.0 and live.score==[1,0] and game.world.goal_playing(),"goal starts celebration once")
	var frozen:float=live.clock
	await process_frame
	game._begin_stroke(Vector2(600,400)) if game._can_aim() else null
	check(live.clock==frozen and not game.drawing,"simulation and gestures wait during celebration")
	game.goal_time=0.001
	await process_frame
	await process_frame
	check(not game.world.goal_playing() and live.phase=="kickoff" and live.restart_team==1,"kick-off follows celebration")
	game._show_menu("pause")
	var graphics:=_button(game,"Gráficos: Medio")
	if graphics: graphics.pressed.emit()
	check(graphics!=null and game.quality==2 and not game.auto_quality,"graphics level can be chosen")
	game._exit_game()
	var weather:=_button(game,"Clima: Estadio al anochecer")
	if weather: weather.pressed.emit()
	check(weather!=null and game.world.atmosphere.preset==1,"ambience can be chosen")
	# Kick height comes from the finger speed just before release.
	var line:=PackedVector2Array()
	var slow:=PackedFloat64Array()
	var quick:=PackedFloat64Array()
	for i in 11:
		line.append(Vector2(300,600-i*30))
		slow.append(i*0.06)
		quick.append(i*0.012)
	check(game.flick_amount(line,slow,0.61)==0.0,"slow stroke stays on the ground")
	check(game.flick_amount(line,quick,0.125)>0.2,"quick stroke raises the ball")
	check(game.flick_amount(line,quick,0.6)==0.0,"pausing before release keeps it on the ground")
	check(game.flick_amount(PackedVector2Array([Vector2.ZERO,Vector2(20,0)]),PackedFloat64Array([0.0,0.005]),0.006)==0.0,"tap is a ground pass")
	# Upright phone: everything inside the screen, no overlaps, playable by touch.
	root.size=Vector2i(720,1560)
	await process_frame
	await process_frame
	check(game.portrait and game.ui.size.y>game.ui.size.x and game.world.portrait,"portrait layout")
	play=_button(game,"Jugar partido")
	check(play.get_global_rect().has_point(Vector2(game.ui.size.x*0.5,game.ui.size.y*0.5+130)),"portrait emulator Play target hits button")
	play.pressed.emit()
	for i in 4: await process_frame
	var screen:=Rect2(Vector2.ZERO,game.ui.size)
	for item in [game.board,game.pause_button,game.footer]:
		check(screen.encloses(item.get_global_rect()),"portrait HUD inside screen")
	check(not game.board.get_global_rect().intersects(game.pause_button.get_global_rect()),"scoreboard and pause do not overlap")
	dest=game.world.camera.unproject_position(Vector3(3,0,-18))
	check(screen.has_point(dest) and screen.has_point(game.world.camera.unproject_position(Vector3(0,0,-50))),"pass target and goal visible in portrait")
	game._begin_stroke(game.world.camera.unproject_position(Vector3(0,0.3,0)))
	game._end_stroke(dest)
	check(game.match_data.owner==-1,"portrait stroke releases ball")
	check(game.overlay.radar_rect.end.y<game.ui.size.y*0.3 and screen.encloses(game.overlay.radar_rect),"radar at the top in portrait")
	check(not game.overlay.radar_rect.intersects(game.board.get_global_rect()) and not game.overlay.radar_rect.intersects(game.pause_button.get_global_rect()),"radar does not cover the HUD")
	# Rock-paper-scissors duel with the on-screen buttons.
	live=game.match_data
	live._stun.fill(0.0)
	live.phase="playing"
	live.owner=9
	live._start_duel(14)
	await process_frame
	await process_frame
	check(game.duel_box.visible and screen.encloses(game.duel_box.get_global_rect()) and not game._can_aim(),"duel options shown")
	check(game.duel_buttons[0].get_child(0).get_child(0).text=="Amague" and game.duel_buttons[0].get_child(0).get_child(1).text=="Gana a Barrida","duel buttons explain the match-up")
	for pressed in [true,false]:
		var tap:=InputEventScreenTouch.new()
		tap.index=0
		tap.pressed=pressed
		tap.position=game.duel_buttons[1].get_global_rect().get_center()
		Input.parse_input_event(tap)
		await process_frame
	await process_frame
	check(live.duel.is_empty() and not game.duel_box.visible and "Caño" in game.notice.text,"tapping an option resolves the duel")
	live.phase="playing"
	live.owner=-1
	root.size=Vector2i(1280,720)
	await process_frame
	await process_frame
	check(not game.portrait and game.menu_mode=="" and game.match_data.phase=="playing","rotating keeps the match running")
	game.queue_free()
	await process_frame
	print("Integration: %d/%d passed" % [count-failed,count])
	call_deferred("quit",1 if failed>0 else 0)
