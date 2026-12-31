extends SceneTree
## Headless structural and camera checks. No GPU rendering is available headlessly.
const World = preload("res://scripts/world.gd")

class FakeMatch:
	var players: Array = []
	var ball_pos := Vector2.ZERO
	var ball_height := 0.0
	var owner := 0
	var user_team := 0
	var sign_dir := -1.0
	var phase := "playing"
	func direction(_team: int) -> float:
		return sign_dir

func _initialize() -> void:
	var m := FakeMatch.new()
	for i in range(22):
		m.players.append({"pos":Vector2((i%11-5)*3,4*(i%2)),"team":int(i/11.0),"facing":Vector2(0,-1),"number":i%11+1})
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280,720)
	root.add_child.call_deferred(viewport)
	await process_frame
	var w = World.new()
	viewport.add_child.call_deferred(w)
	await process_frame
	assert(w.camera != null)
	assert(w._players.size() == 22)
	for i in range(60):
		m.ball_pos += Vector2(0,-0.1)
		m.players[0]["pos"] = m.ball_pos
		w.sync(m,1.0/60.0)
	assert(w._owner_ring.visible)
	assert(w.camera.position.z > m.ball_pos.y)
	var world_ball := Vector3(m.ball_pos.x,0.115,m.ball_pos.y)
	assert(not w.camera.is_position_behind(world_ball))
	assert(w._ball.position.distance_to(world_ball)<0.001)
	assert(w._players[0]["root"].position.distance_to(Vector3(m.ball_pos.x,0,m.ball_pos.y))<0.001)
	w.set_team_colors([Color.RED,Color.PURPLE])
	assert(w.team_colors[0] == Color.RED)
	assert(w._players[0]["shirt_pieces"][0].material_override.albedo_color == Color.RED)
	# Opposite attack direction after halftime, ownership indication disappears during a free ball.
	m.sign_dir=1.0
	m.owner=-1
	m.ball_pos=Vector2(10,15)
	for i in range(180):
		w.sync(m,1.0/60.0)
	assert(not w._owner_ring.visible)
	assert(w.camera.position.z < m.ball_pos.y)
	assert(not w.camera.is_position_behind(Vector3(10,0.115,15)))
	# At all four corner locations, the taker and central penalty area are in the touchable viewport.
	for end in [-1.0,1.0]:
		for side in [-1.0,1.0]:
			m.phase="playing"
			w.sync(m,1.0/60.0)
			m.phase="corner"
			m.sign_dir=end
			m.owner=0
			m.ball_pos=Vector2(side*34.0,end*52.5)
			m.players[0]["pos"]=m.ball_pos
			w.sync(m,1.0/60.0)
			for target in [Vector3(side*34,0.115,end*52.5),Vector3(0,0,end*43.0),Vector3(-side*8,0,end*41.5),Vector3(0,0,end*52.5)]:
				var screen: Vector2 = w.camera.unproject_position(target)
				print("Corner ",side,",",end," target ",target," => ",screen)
				assert(not w.camera.is_position_behind(target))
				assert(Rect2(Vector2.ZERO,Vector2(viewport.size)).has_point(screen))
	# A lateral restart and subsequent normal pass remain in-frame after returning to the default camera.
	for side in [-1.0,1.0]:
		m.phase="throw_in"
		m.sign_dir=-1.0
		m.ball_pos=Vector2(side*34.0,0)
		m.players[0]["pos"]=m.ball_pos
		for i in range(90):
			w.sync(m,1.0/60.0)
		for target in [Vector3(side*34,1.8,0),Vector3(side*18,0,-8)]:
			assert(Rect2(Vector2.ZERO,Vector2(viewport.size)).has_point(w.camera.unproject_position(target)))
		m.phase="playing"
		m.ball_pos=Vector2(side*27.0,-8)
		m.players[0]["pos"]=m.ball_pos
		for i in range(90):
			w.sync(m,1.0/60.0)
		assert(Rect2(Vector2.ZERO,Vector2(viewport.size)).has_point(w.camera.unproject_position(Vector3(side*14,0,-25))))
	# Procedural outer shirt faces have outward normals rather than disappearing through culling.
	var arrays = w._shirt_mesh.surface_get_arrays(0)
	var n: Vector3 = arrays[Mesh.ARRAY_NORMAL][0]
	var p: Vector3 = arrays[Mesh.ARRAY_VERTEX][0]
	assert(n.dot(Vector3(p.x,0,p.z))>0)
	print("WORLD SMOKE PASS: 22 players, camera behind both halves, moving ball, kits, possession and geometry normals")
	quit()
