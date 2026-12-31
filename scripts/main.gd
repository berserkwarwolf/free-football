extends Node3D

const PALE := Color("#e8f5e9")
const MINT := Color("#a1f5b5")
const MUTED := Color("#bacfc9")
const DARK := Color("#0b2327")
const TEAMS := [
	[Color("#2677d5"), Color("#e46a32")],
	[Color("#31a86b"), Color("#b22f63")],
	[Color("#e2c252"), Color("#5d52bb")],
	[Color("#e8e9ed"), Color("#bf3035")]
]
const PHASE_NAMES := {
	"kickoff":"Saque inicial", "playing":"", "throw_in":"Lateral",
	"corner":"Córner", "goal_kick":"Saque de arco", "free_kick":"Tiro libre",
	"penalty":"Penal", "halftime":"Entretiempo", "fulltime":"Final del partido"
}

var match_data: FootballMatch
var world: FootballWorld
var sfx: MatchSounds
var canvas: CanvasLayer
var ui: Control
var overlay: GestureOverlay
var board: PanelContainer
var score_label: Label
var time_label: Label
var phase_label: Label
var possession_label: Label
var notice: Label
var help_label: Label
var panel: ColorRect
var menu_box: PanelContainer
var menu_content: VBoxContainer
var buttons: Control
var pause_button: Button
var footer: PanelContainer
var duel_box: PanelContainer
var duel_title: Label
var duel_bar: ProgressBar
var duel_buttons: Array[Button] = []
var menu_mode := "home"
var played := false
var portrait := false
## Finger speed just before release (interface units/s) that separates a ground
## kick from a raised one, and the speed that gives the highest kick.
const FLICK_MIN := 1300.0
const FLICK_MAX := 3600.0
const FLICK_WINDOW := 0.12
const FLICK_LENGTH := 70.0
var sound_on := true
var scheme := 0
var team_names: Array[String] = ["Azules","Naranjas"]
var team_inputs: Array[LineEdit] = []
var drawing := false
var active_touch := -1
var stroke := PackedVector2Array()
var stroke_times := PackedFloat64Array()
var notice_time := 0.0
var prev_phase := ""
var previous_score := ""
var home := true
const GOAL_SECONDS := 2.8
const QUALITY_NAMES := ["Bajo","Medio","Alto"]
const SETTINGS_FILE := "user://ajustes.cfg"
var ambience := 0
var quality := 1
var auto_quality := true
var goal_time := 0.0
var slow_time := 0.0

func _ready() -> void:
	_load_settings()
	match_data = FootballMatch.new()
	match_data.reset()
	world = FootballWorld.new()
	var colors: Array[Color] = [TEAMS[scheme][0],TEAMS[scheme][1]]
	world.team_colors = colors
	world.quality = quality
	add_child(world)
	world.set_ambience(ambience)
	sfx = MatchSounds.new()
	add_child(sfx)
	match_data.event_message.connect(_on_event)
	match_data.goal_scored.connect(_on_goal)
	match_data.duel_started.connect(_on_duel)
	match_data.duel_resolved.connect(_on_duel_resolved)
	_create_ui()
	_layout()
	get_window().size_changed.connect(_layout)
	_show_menu("home")
	world.sync(match_data,0.016)
	if DisplayServer.get_name()!="headless":
		RenderingServer.frame_post_draw.connect(_menu_frame_ready, CONNECT_ONE_SHOT)

func _menu_frame_ready() -> void:
	print("FF_MENU_READY")

func _process(delta: float) -> void:
	if world == null or match_data == null:
		return
	if goal_time > 0.0 and menu_mode == "":
		goal_time -= delta
		if goal_time <= 0.0:
			world.end_goal()
	elif not home and menu_mode == "":
		match_data.drawing=drawing
		match_data.tick(minf(delta,0.045))
		_watch_speed(delta)
	# Pausing also freezes a goal celebration.
	if not (world.goal_playing() and menu_mode != ""):
		world.sync(match_data,delta)
	if not home:
		_update_hud(delta)
		if menu_mode == "" and match_data.phase == "halftime":
			_cancel_stroke()
			_show_menu("halftime")
		elif menu_mode == "" and match_data.phase == "fulltime":
			_cancel_stroke()
			_show_menu("fulltime")
	if panel.visible:
		overlay.radar_enabled = false
		overlay.show_cursor = false
	else:
		overlay.radar_enabled = true
		overlay.radar_players = match_data.players
		overlay.radar_ball = match_data.ball_pos
		var ball3 := Vector3(match_data.ball_pos.x,0.25+match_data.ball_height,match_data.ball_pos.y)
		overlay.show_cursor = _can_aim() and not world.camera.is_position_behind(ball3) and not drawing
		if overlay.show_cursor:
			overlay.cursor = world.camera.unproject_position(ball3)
	var duelling: bool = not match_data.duel.is_empty() and menu_mode == "" and not home
	duel_box.visible = duelling
	footer.visible = not duelling
	if duelling:
		duel_bar.value = match_data.duel.time
	overlay.radar_colors.assign(TEAMS[scheme])
	overlay.attack_dir = match_data.direction(match_data.user_team)
	overlay.raised = drawing and _flick() > 0.0
	overlay.queue_redraw()

func _can_aim() -> bool:
	return goal_time <= 0.0 and match_data.can_aim()

func _on_goal(info: Dictionary) -> void:
	# Tests drive the simulation directly; the pause exists only in the live game.
	_cancel_stroke()
	goal_time = GOAL_SECONDS
	world.start_goal(info)

func _on_duel(info: Dictionary) -> void:
	_cancel_stroke()
	var mine: Array = FootballMatch.ATTACK_ACTIONS if info.user_attacks else FootballMatch.DEFENCE_ACTIONS
	var theirs: Array = FootballMatch.DEFENCE_ACTIONS if info.user_attacks else FootballMatch.ATTACK_ACTIONS
	duel_title.text = "MANO A MANO  •  ¿Cómo lo pasás?" if info.user_attacks else "MANO A MANO  •  ¿Cómo la quitás?"
	for i in 3:
		var beats := ""
		var loses := ""
		for j in 3:
			var value: int = FootballMatch.DUEL_TABLE[i][j] if info.user_attacks else -FootballMatch.DUEL_TABLE[j][i]
			if value == 1: beats = theirs[j]
			elif value == -1: loses = theirs[j]
		var texts := duel_buttons[i].get_child(0)
		texts.get_child(0).text = mine[i]
		texts.get_child(1).text = "Gana a "+beats
		texts.get_child(2).text = "Pierde con "+loses

func _pick_duel(option: int) -> void:
	if menu_mode == "":
		match_data.choose_duel(option)

func _on_duel_resolved(info: Dictionary) -> void:
	world.play_duel(info)
	var won: bool = info.outcome != 0 and (info.outcome == 1) == info.user_attacks
	var attack: String = FootballMatch.ATTACK_ACTIONS[info.attack]
	var defence: String = FootballMatch.DEFENCE_ACTIONS[info.defence]
	var result := "¡Pelota suelta!"
	if info.outcome != 0:
		result = ("¡Lo pasaste!" if won else "Te la quitó") if info.user_attacks else ("¡Se la quitaste!" if won else "Te pasó")
	notice.text = "%s\n%s contra %s" % [result,attack,defence]
	notice_time = 2.4
	if sound_on: sfx.play_effect("kick")

func _finish_goal() -> void:
	goal_time = 0.0
	world.end_goal()

## Drop one graphics level if the device cannot hold about 40 frames per second.
func _watch_speed(delta: float) -> void:
	if not auto_quality or quality == 0:
		return
	slow_time = maxf(0.0,slow_time+(delta if delta > 0.026 else -delta*1.5))
	if slow_time > 4.0:
		slow_time = 0.0
		quality -= 1
		world.set_quality(quality)
		notice.text = "Gráficos: "+QUALITY_NAMES[quality]
		notice_time = 2.0

func _load_settings() -> void:
	var file := ConfigFile.new()
	if DisplayServer.get_name() == "headless" or file.load(SETTINGS_FILE) != OK:
		return
	ambience = clampi(int(file.get_value("graficos","ambiente",0)),0,Atmosphere.NAMES.size()-1)
	quality = clampi(int(file.get_value("graficos","calidad",1)),0,2)
	auto_quality = bool(file.get_value("graficos","automatico",true))

func _save_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var file := ConfigFile.new()
	file.set_value("graficos","ambiente",ambience)
	file.set_value("graficos","calidad",quality)
	file.set_value("graficos","automatico",auto_quality)
	file.save(SETTINGS_FILE)

func _next_ambience() -> void:
	_store_names()
	ambience = (ambience+1)%Atmosphere.NAMES.size()
	world.set_ambience(ambience)
	_save_settings()
	_show_menu("home")

func _next_quality() -> void:
	# An explicit choice wins over the automatic adjustment.
	quality = (quality+1)%QUALITY_NAMES.size()
	auto_quality = false
	world.set_quality(quality)
	_save_settings()
	_show_menu("pause")

func _update_hud(delta: float) -> void:
	var t := int(match_data.clock)
	time_label.text = "%02d:%02d" % [t/60,t%60]
	score_label.text = "%s   %d : %d   %s" % [team_names[0],match_data.score[0],match_data.score[1],team_names[1]]
	var phase: String = match_data.phase
	phase_label.text = "Gol" if goal_time > 0.0 else PHASE_NAMES.get(phase,"")
	phase_label.visible = phase_label.text != ""
	if _can_aim():
		possession_label.text = "¡DEFINÍ DE PRIMERA!" if match_data.aerial != "" else "TU JUGADA  •  TIEMPO LENTO"
		possession_label.modulate = MINT
		help_label.text = "Tocá un compañero o arrastrá hacia el destino. Trazo lento: raso. Trazo rápido: elevado."
	else:
		possession_label.text = "EN JUEGO"
		possession_label.modulate = MUTED
		help_label.text = "Tus jugadores buscan la pelota automáticamente."
	if notice_time > 0.0:
		notice_time -= delta
		if notice_time <= 0.0:
			notice.text = ""
	if not _can_aim() and drawing:
		_cancel_stroke()
	if phase != prev_phase and goal_time <= 0.0:
		if phase not in ["playing",""] and sound_on:
			sfx.play_effect("whistle")
		prev_phase = phase

func _on_event(message: String) -> void:
	notice.text = message
	notice_time = 2.8

func _create_ui() -> void:
	canvas=CanvasLayer.new()
	add_child(canvas)
	ui=Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter=Control.MOUSE_FILTER_IGNORE
	canvas.add_child(ui)
	var theme := Theme.new()
	theme.default_font_size=20
	theme.set_color("font_color","Label",PALE)
	theme.set_color("font_color","Button",PALE)
	theme.set_color("font_hover_color","Button",MINT)
	theme.set_color("font_pressed_color","Button",DARK)
	theme.set_color("font_disabled_color","Button",Color("#687d77"))
	theme.set_stylebox("normal","Button",_style(Color("#1c4145"),Color("#41666a"),12,1))
	theme.set_stylebox("hover","Button",_style(Color("#27595b"),MINT,12,1))
	theme.set_stylebox("pressed","Button",_style(MINT,MINT,12,1))
	theme.set_stylebox("disabled","Button",_style(Color("#132b2d"),Color("#233b3b"),12,1))
	theme.set_stylebox("focus","Button",_style(Color(0,0,0,0),MINT,12,2))
	theme.set_stylebox("normal","LineEdit",_style(Color("#102d30"),Color("#4c7170"),9,1))
	theme.set_color("font_color","LineEdit",PALE)
	ui.theme=theme

	overlay=GestureOverlay.new()
	ui.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE

	board=PanelContainer.new()
	board.add_theme_stylebox_override("panel",_style(Color(0.02,0.10,0.12,0.92),Color("#467371"),12,1,14))
	ui.add_child(board)
	_pin(board,0.5,0.0,Vector4(-250,12,250,110))
	board.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var stack := VBoxContainer.new()
	stack.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation",2)
	board.add_child(stack)
	time_label=_label("00:00",20,MINT)
	time_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	score_label=_label("Azules  0 : 0  Naranjas",26,PALE)
	score_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	phase_label=_label("Saque inicial",17,MUTED)
	phase_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for item in [time_label,score_label,phase_label]:
		stack.add_child(item)
	pause_button=_button("Pausa",_pause,Vector2(100,50))
	ui.add_child(pause_button)
	_pin(pause_button,1.0,0.0,Vector4(-126,16,-16,66))
	notice=_label("",30,MINT)
	notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	notice.add_theme_color_override("font_shadow_color",Color(0.01,0.04,0.05))
	notice.add_theme_constant_override("shadow_offset_x",2)
	notice.add_theme_constant_override("shadow_offset_y",2)
	ui.add_child(notice)
	_pin(notice,0.5,0.0,Vector4(-330,126,330,170))

	buttons=Control.new()
	ui.add_child(buttons)
	buttons.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	buttons.mouse_filter=Control.MOUSE_FILTER_IGNORE
	footer = PanelContainer.new()
	footer.add_theme_stylebox_override("panel",_style(Color(0.02,0.10,0.12,0.86),Color("#355855"),12,1,12))
	footer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	buttons.add_child(footer)
	_pin(footer,0.0,1.0,Vector4(16,-112,460,-14))
	var foot := VBoxContainer.new()
	foot.mouse_filter=Control.MOUSE_FILTER_IGNORE
	footer.add_child(foot)
	possession_label=_label("TU JUGADA",16,MINT)
	help_label=_label("Dibujá el pase o el tiro.",16,PALE)
	help_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(possession_label)
	foot.add_child(help_label)

	duel_box=PanelContainer.new()
	duel_box.add_theme_stylebox_override("panel",_style(Color(0.02,0.10,0.12,0.94),MINT,16,2,14))
	ui.add_child(duel_box)
	duel_box.visible=false
	var duel_stack:=VBoxContainer.new()
	duel_stack.add_theme_constant_override("separation",10)
	duel_box.add_child(duel_stack)
	duel_title=_label("",22,MINT)
	duel_title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	duel_stack.add_child(duel_title)
	duel_bar=ProgressBar.new()
	duel_bar.show_percentage=false
	duel_bar.max_value=FootballMatch.DUEL_SECONDS
	duel_bar.custom_minimum_size=Vector2(0,8)
	duel_bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	duel_bar.add_theme_stylebox_override("background",_style(Color("#1c4145"),Color("#1c4145"),4,0,0))
	duel_bar.add_theme_stylebox_override("fill",_style(MINT,MINT,4,0,0))
	duel_stack.add_child(duel_bar)
	var duel_row:=HBoxContainer.new()
	duel_row.add_theme_constant_override("separation",10)
	duel_row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	duel_stack.add_child(duel_row)
	for i in 3:
		var option:=_button("",_pick_duel.bind(i),Vector2(0,120))
		option.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		option.size_flags_vertical=Control.SIZE_EXPAND_FILL
		option.clip_text=true
		var texts:=VBoxContainer.new()
		texts.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		texts.alignment=BoxContainer.ALIGNMENT_CENTER
		texts.mouse_filter=Control.MOUSE_FILTER_IGNORE
		for line in [[24,PALE],[15,MINT],[15,Color("#ffb199")]]:
			var part:=_label("",line[0],line[1])
			part.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			texts.add_child(part)
		option.add_child(texts)
		duel_row.add_child(option)
		duel_buttons.append(option)

	panel=ColorRect.new()
	panel.color=Color(0.02,0.08,0.10,0.75)
	ui.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter=Control.MOUSE_FILTER_STOP
	var center:=CenterContainer.new()
	panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_box=PanelContainer.new()
	menu_box.custom_minimum_size=Vector2(510,0)
	menu_box.add_theme_stylebox_override("panel",_style(Color("#0c282b"),Color("#365b57"),20,1,30))
	center.add_child(menu_box)
	menu_content=VBoxContainer.new()
	menu_content.add_theme_constant_override("separation",12)
	menu_box.add_child(menu_content)

## Fit the interface to the current orientation. The reference canvas is
## swapped so that text and buttons keep the same physical size.
func _layout() -> void:
	var window := get_window()
	var upright := window.size.y > window.size.x
	var reference := Vector2i(720,1280) if upright else Vector2i(1280,720)
	if window.content_scale_size != reference:
		window.content_scale_size = reference
	if upright != portrait:
		_cancel_stroke()
	portrait = upright
	world.set_portrait(portrait)
	var inset := _safe_insets(window,reference)
	overlay.portrait = portrait
	var top := inset.y
	if portrait:
		_pin(board,0.0,0.0,Vector4(16,12+top,0,110+top))
		board.anchor_right=1.0
		board.offset_right=-138
		_pin(pause_button,1.0,0.0,Vector4(-122,16+top,-16,72+top))
		overlay.radar_rect = Rect2(720-122,84+top,106,156)
		_pin(footer,0.0,1.0,Vector4(16,-104-inset.w,0,-16-inset.w))
		footer.anchor_right=1.0
		footer.offset_right=-16
		_pin(duel_box,0.0,1.0,Vector4(16,-252-inset.w,0,-24-inset.w))
		duel_box.anchor_right=1.0
		duel_box.offset_right=-16
	else:
		_pin(board,0.5,0.0,Vector4(-250,12+top,250,110+top))
		_pin(pause_button,1.0,0.0,Vector4(-126-inset.z,16+top,-16-inset.z,66+top))
		overlay.radar_rect = Rect2(16+inset.x,12+top,168,96)
		_pin(duel_box,0.5,1.0,Vector4(-380,-222-inset.w,380,-16-inset.w))
		_pin(footer,0.0,1.0,Vector4(16+inset.x,-112-inset.w,460+inset.x,-14-inset.w))
	_pin(notice,0.5,0.0,Vector4(-330,126+top,330,170+top))

## Notches and rounded corners as left, top, right, bottom interface units.
func _safe_insets(window: Window, reference: Vector2i) -> Vector4:
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var safe := DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		return Vector4.ZERO
	var unit := maxf(0.01,minf(float(window.size.x)/reference.x,float(window.size.y)/reference.y))
	var insets := Vector4(safe.position.x,safe.position.y,window.size.x-safe.end.x,window.size.y-safe.end.y)/unit
	return insets.clamp(Vector4.ZERO,Vector4(120,120,120,120))

func _style(bg: Color, border: Color, radius: int, width: int, margin: int=8) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color=bg
	box.border_color=border
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	box.content_margin_left=margin
	box.content_margin_right=margin
	box.content_margin_top=margin
	box.content_margin_bottom=margin
	return box

func _pin(node: Control, x: float, y: float, offsets: Vector4) -> void:
	node.anchor_left=x
	node.anchor_right=x
	node.anchor_top=y
	node.anchor_bottom=y
	node.offset_left=offsets.x
	node.offset_top=offsets.y
	node.offset_right=offsets.z
	node.offset_bottom=offsets.w

func _label(value: String, font_size: int, color: Color) -> Label:
	var label:=Label.new()
	label.text=value
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return label

func _button(value: String, action: Callable, min_size: Vector2=Vector2(0,48)) -> Button:
	var b:=Button.new()
	b.text=value
	b.custom_minimum_size=min_size
	b.add_theme_font_size_override("font_size",20)
	b.pressed.connect(action)
	return b

func _show_menu(mode: String) -> void:
	_cancel_stroke()
	menu_mode=mode
	panel.visible=true
	board.visible=mode!="home"
	buttons.visible=false
	pause_button.visible=false
	notice.visible=false
	for child in menu_content.get_children():
		menu_content.remove_child(child)
		child.queue_free()
	if mode=="home":
		_menu_heading("FREE FOOTBALL","Fútbol libre  •  11 contra 11")
		var text := _label("Elegí tus equipos y jugá un partido completo.",19,MUTED)
		menu_content.add_child(text)
		team_inputs.clear()
		for i in 2:
			var row:=HBoxContainer.new()
			var label:=_label("Tu equipo" if i==0 else "Rival",18,PALE)
			label.custom_minimum_size.x=110
			row.add_child(label)
			var entry:=LineEdit.new()
			entry.text=team_names[i]
			entry.max_length=13
			entry.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			entry.custom_minimum_size.y=48
			row.add_child(entry)
			team_inputs.append(entry)
			menu_content.add_child(row)
		var look:=HBoxContainer.new()
		look.add_theme_constant_override("separation",10)
		for choice in [[_scheme_label(),_next_scheme],["Clima: "+Atmosphere.NAMES[ambience],_next_ambience]]:
			var option:=_button(choice[0],choice[1])
			option.add_theme_font_size_override("font_size",16)
			option.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			look.add_child(option)
		menu_content.add_child(look)
		menu_content.add_child(_button("Jugar partido",_start_game,Vector2(0,58)))
		menu_content.add_child(_button("Cómo jugar",func(): _store_names(); _show_menu("guide")))
	elif mode=="guide":
		_menu_heading("Cómo jugar","Controlá la pelota, no los corredores.")
		for instruction in ["1. Cuando tu equipo tenga la pelota, el tiempo se ralentiza.","2. Tocá un destino o dibujá un trazo en la dirección del pase o tiro.","3. Trazo lento: la pelota va al ras. Trazo rápido, como un latigazo: se eleva. Un trazo curvo añade efecto.","4. En cada mano a mano elegí una jugada: cada una gana a una, pierde con otra y empata con la tercera.","5. Con un centro elevado al área podés definir de primera: cabezazo, volea o chilena."]:
			var item:=_label(instruction,18,PALE)
			item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			item.custom_minimum_size.x=450
			menu_content.add_child(item)
		menu_content.add_child(_button("Volver",func(): _show_menu("home")))
	elif mode=="pause":
		_menu_heading("Partido en pausa","%s  %d : %d  %s" % [team_names[0],match_data.score[0],match_data.score[1],team_names[1]])
		menu_content.add_child(_button("Continuar",_resume_game))
		menu_content.add_child(_button("Sonido: "+("activado" if sound_on else "silenciado"),func(): sound_on=not sound_on; _show_menu("pause")))
		menu_content.add_child(_button("Gráficos: "+QUALITY_NAMES[quality],_next_quality))
		menu_content.add_child(_button("Reiniciar partido",_start_game))
		menu_content.add_child(_button("Salir al menú",_exit_game))
	elif mode=="halftime":
		_menu_heading("Entretiempo","%s  %d : %d  %s" % [team_names[0],match_data.score[0],match_data.score[1],team_names[1]])
		menu_content.add_child(_button("Jugar segundo tiempo",func(): match_data.start_second_half(); _resume_game()))
		menu_content.add_child(_button("Salir al menú",_exit_game))
	elif mode=="fulltime":
		var result := "Empate" if match_data.score[0]==match_data.score[1] else ("¡Ganaste!" if match_data.score[0]>match_data.score[1] else "Ganó el rival")
		_menu_heading(result,"%s  %d : %d  %s" % [team_names[0],match_data.score[0],match_data.score[1],team_names[1]])
		menu_content.add_child(_button("Jugar de nuevo",_start_game))
		menu_content.add_child(_button("Volver al menú",_exit_game))

func _menu_heading(title: String, subtitle: String) -> void:
	menu_content.add_child(_label(title,38,MINT))
	menu_content.add_child(_label(subtitle,21,PALE))

func _scheme_label() -> String:
	return ["Camisetas: azul / naranja","Camisetas: verde / rosa","Camisetas: amarillo / violeta","Camisetas: blanco / rojo"][scheme]

func _next_scheme() -> void:
	_store_names()
	scheme=(scheme+1)%TEAMS.size()
	var colors: Array[Color] = [TEAMS[scheme][0],TEAMS[scheme][1]]
	world.set_team_colors(colors)
	_show_menu("home")

func _store_names() -> void:
	for i in team_inputs.size():
		if is_instance_valid(team_inputs[i]):
			var n := team_inputs[i].text.strip_edges()
			team_names[i] = n if n!="" else ("Local" if i==0 else "Rival")

func _start_game() -> void:
	if menu_mode=="home":
		_store_names()
	team_inputs.clear()
	_finish_goal()
	match_data.reset()
	home=false
	played=true
	print("FF_MATCH_STARTED")
	notice.text=""
	prev_phase=""
	_resume_game()

func _resume_game() -> void:
	menu_mode=""
	panel.visible=false
	board.visible=true
	buttons.visible=true
	pause_button.visible=true
	notice.visible=true

func _pause() -> void:
	if menu_mode=="" and not home:
		_show_menu("pause")

func _exit_game() -> void:
	home=true
	notice.text=""
	_finish_goal()
	match_data.reset()
	_show_menu("home")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		if menu_mode=="pause":
			_resume_game()
		elif menu_mode=="":
			_pause()
		return
	if goal_time > 0.0 and menu_mode == "":
		# A tap skips the celebration once the ball has settled in the net.
		if goal_time < GOAL_SECONDS-1.0 and ((event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed)):
			_finish_goal()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode >= KEY_1 and event.keycode <= KEY_3:
		_pick_duel(event.keycode-KEY_1)
		return
	if home or menu_mode!="" or not match_data.can_aim():
		return
	if event is InputEventScreenTouch:
		if event.pressed and not drawing and not _hud_hit(event.position):
			active_touch=event.index
			_begin_stroke(event.position)
		elif drawing and event.index==active_touch and not event.pressed:
			_end_stroke(event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and drawing and event.index==active_touch:
		_extend_stroke(event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.pressed and not _hud_hit(event.position):
			active_touch=-1
			_begin_stroke(event.position)
		elif drawing and active_touch==-1:
			_end_stroke(event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and drawing and active_touch==-1 and event.device != InputEvent.DEVICE_ID_EMULATION:
		_extend_stroke(event.position)
		get_viewport().set_input_as_handled()

func _hud_hit(pos: Vector2) -> bool:
	return pause_button.get_global_rect().has_point(pos) or board.get_global_rect().has_point(pos)

func _begin_stroke(pos: Vector2) -> void:
	if not match_data.can_aim(): return
	drawing=true
	stroke=PackedVector2Array([pos])
	stroke_times=PackedFloat64Array([_now()])
	overlay.points=stroke

func _extend_stroke(pos: Vector2) -> void:
	if not drawing: return
	if stroke.size()<160 and stroke[stroke.size()-1].distance_to(pos)>3.0:
		stroke.append(pos)
		stroke_times.append(_now())
		overlay.points=stroke

func _now() -> float:
	return Time.get_ticks_usec()/1000000.0

## 0 for a ground kick, up to 1 for the fastest flick. Only the final instant
## counts: pausing before release always gives a ground kick.
func _flick() -> float:
	return flick_amount(stroke,stroke_times,_now())

static func flick_amount(points: PackedVector2Array, times: PackedFloat64Array, now: float) -> float:
	if points.size() < 2 or points[0].distance_to(points[points.size()-1]) < FLICK_LENGTH:
		return 0.0
	var travelled := 0.0
	var since := now
	for i in range(points.size()-1,0,-1):
		if now-times[i] > FLICK_WINDOW:
			break
		travelled += points[i].distance_to(points[i-1])
		since = times[i-1]
	# Sparse samples may start before the window; average over their real span.
	var speed := travelled/maxf(0.05,now-since)
	return clampf((speed-FLICK_MIN)/(FLICK_MAX-FLICK_MIN),0.0,1.0)

func _cancel_stroke() -> void:
	drawing=false
	active_touch=-1
	stroke=PackedVector2Array()
	stroke_times=PackedFloat64Array()
	if overlay: overlay.points=stroke

func _end_stroke(pos: Vector2) -> void:
	if not drawing: return
	_extend_stroke(pos)
	var first:=stroke[0]
	var target:=_screen_to_pitch(pos)
	var delta:=pos-first
	var curve:=0.0
	if delta.length()>25.0 and stroke.size()>2:
		var perpendicular:=delta.normalized().orthogonal()
		var signed_bend:=0.0
		for p in stroke:
			var bend: float=(p-first).dot(perpendicular)
			if absf(bend)>absf(signed_bend): signed_bend=bend
		curve=clampf(signed_bend/maxf(delta.length()*0.4,24),-1,1)
	var distance:=target.distance_to(match_data.ball_pos)
	var power:=clampf(0.20+distance/42.0,0.22,1.0)
	if absf(target.x)<3.8 and target.y*match_data.direction(0)>51.0:
		power=maxf(power,0.82)
	var flick:=_flick()
	# Aiming assist for short passes; do not redirect deliberate long shots.
	if distance<35:
		for p in match_data.players:
			if p.team==0 and p.pos.distance_to(target)<2.5 and p.pos.distance_to(match_data.ball_pos)>2.0:
				target=p.pos
				break
	_cancel_stroke()
	if distance<0.65:
		return
	var loft:=match_data.raised_loft(target,power,flick) if flick>0.0 else 0.05
	match_data.strike(target,curve,loft,power)
	print("FF_STRIKE")
	if sound_on: sfx.play_effect("kick")

func _screen_to_pitch(pos: Vector2) -> Vector2:
	var origin:=world.camera.project_ray_origin(pos)
	var direction:=world.camera.project_ray_normal(pos)
	var distance:=90.0 if direction.y>=-0.015 else -origin.y/direction.y
	var point:=origin+direction*clampf(distance,0.0,145.0)
	return Vector2(clampf(point.x,-40,40),clampf(point.z,-58,58))
