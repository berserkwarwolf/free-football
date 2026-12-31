extends RefCounted
class_name FootballMatch
## Original, deterministic, lightweight 11-a-side football simulator.
## World x = touchline axis, y = pitch length, metres.
## Rendering and input are entirely independent of simulation.

signal changed
signal event_message(text: String)
signal finished
## Emitted when the line is crossed, before players return to formation.
signal goal_scored(info: Dictionary)

const PITCH_HALF_WIDTH := 34.0
const PITCH_HALF_LENGTH := 52.5
const GOAL_HALF_WIDTH := 3.66
const GOAL_HEIGHT := 2.44
const PENALTY_WIDTH := 20.16
const PENALTY_DEPTH := 16.5
const PLAYER_SPEED := 6.2
const KEEPER_SPEED := 5.8
const CLOCK_RATE := 15.0
const AIM_SPEED := 0.08
## Speed of play while the user holds the ball unpressed and is not drawing:
## slow enough to think, fast enough for team-mates to make their runs.
const FREE_SPEED := 0.30
## How much of the attacking shape the CPU team commits (difficulty balance).
const CPU_SUPPORT := 0.4
const PRESSURE_NEAR := 3.5
const PRESSURE_FAR := 8.0
const TEAM_SIZE := 11

# Formation is defined for a team defending positive Y. The other team mirrors it.
const FORMATION := [
	Vector2(0, 47.0),
	Vector2(-25, 27), Vector2(-9, 33), Vector2(9, 33), Vector2(25, 27),
	Vector2(-19, 9), Vector2(0, 15), Vector2(19, 9),
	Vector2(-21, -8), Vector2(0, -14), Vector2(21, -8),
]
# Attacking shape: x is the lane, y the distance ahead of the ball (negative = cover).
const ATTACK_SHAPE := [
	Vector2(0, 0),
	Vector2(-25, -7), Vector2(-8, -20), Vector2(8, -20), Vector2(25, -7),
	Vector2(-13, 5), Vector2(0, -8), Vector2(13, 5),
	Vector2(-22, 13), Vector2(0, 16), Vector2(22, 13),
]
# Furthest advance allowed per role, measured from the halfway line.
const ATTACK_LIMIT := [0.0, 30.0, 8.0, 8.0, 30.0, 40.0, 30.0, 40.0, 46.0, 46.0, 46.0]
const ROLES := ["GK", "LB", "CB", "CB", "RB", "LM", "CM", "RM", "LW", "ST", "RW"]
const NUMBERS := [1, 3, 4, 5, 2, 8, 6, 10, 11, 9, 7]

var players: Array[Dictionary] = []
var ball_pos := Vector2.ZERO
var ball_height := 0.0
var ball_velocity := Vector2.ZERO
var ball_vertical_velocity := 0.0
var owner := -1
var score: Array[int] = [0, 0]
var clock := 0.0
var half := 1
var phase := "kickoff"
var user_team := 0
var restart_team := 0
var restart_index := 9
var last_touch_team := 0
var last_touch_player := -1
var aim_slowdown := true
## Set by the input layer while a stroke is being drawn.
var drawing := false
var _rng := RandomNumberGenerator.new()
var _restart_elapsed := 0.0
var _owner_elapsed := 0.0
var _tackle_cooldown := 0.0
var _kick_grace := 0.0
var _curve := 0.0
var _receiver := -1
var _receiver_target := Vector2.ZERO
var _offside_candidates: Array[int] = []
var _last_message := ""
var _first_kickoff_team := 0

func _ready() -> void:
	if players.is_empty():
		reset()

## Reset match and create a clean formation, optionally selecting the initial RNG seed.
func reset(seed_value: int = 42042) -> void:
	_rng.seed = seed_value
	players.clear()
	score = [0, 0]
	clock = 0.0
	half = 1
	_first_kickoff_team = user_team
	last_touch_team = user_team
	last_touch_player = -1
	_tackle_cooldown = 0.0
	_kick_grace = 0.0
	for team in range(2):
		for index in range(TEAM_SIZE):
			players.append({
				"team": team,
				"number": NUMBERS[index],
				"role": ROLES[index],
				"pos": FORMATION[index] * -direction(team),
				"facing": Vector2(0, direction(team)),
			})
	_reset_formation(_first_kickoff_team)
	restart("kickoff", _first_kickoff_team, Vector2.ZERO)

func start(seed_value: int = 42042) -> void:
	reset(seed_value)

func direction(team: int) -> float:
	return -1.0 if (team == 0) == (half == 1) else 1.0

func can_aim() -> bool:
	return owner >= 0 and owner < players.size() and players[owner].team == user_team and phase != "halftime" and phase != "fulltime"

func get_clock_text() -> String:
	var seconds: int = int(clock)
	return "%02d:%02d" % [seconds / 60, seconds % 60]

func _announce(message: String) -> void:
	_last_message = message
	event_message.emit(message)

func _reset_formation(kicking_team: int) -> void:
	for i in range(players.size()):
		var team: int = players[i].team
		var own_x_y: Vector2 = FORMATION[i % TEAM_SIZE] * -direction(team)
		# Both teams must start in their own half, except the kicker.
		own_x_y.y = -direction(team) * maxf(2.0, absf(own_x_y.y))
		players[i].pos = own_x_y
		players[i].facing = Vector2(0, direction(team))
	var kicker: int = kicking_team * TEAM_SIZE + 9
	players[kicker].pos = Vector2(0, -direction(kicking_team) * 0.6)
	players[kicking_team * TEAM_SIZE + 8].pos = Vector2(-5, -direction(kicking_team) * 2.0)
	players[kicking_team * TEAM_SIZE + 10].pos = Vector2(5, -direction(kicking_team) * 3.0)

func _clear_flight() -> void:
	ball_velocity = Vector2.ZERO
	ball_vertical_velocity = 0.0
	ball_height = 0.0
	_curve = 0.0
	_kick_grace = 0.0
	_offside_candidates.clear()
	_receiver = -1

func _nearest_player(team: int, point: Vector2, include_keeper: bool = true) -> int:
	var result := -1
	var dist := INF
	for i in range(players.size()):
		if players[i].team != team or (not include_keeper and players[i].role == "GK"):
			continue
		var p: Vector2 = players[i].pos
		var d: float = p.distance_squared_to(point)
		if d < dist:
			dist = d
			result = i
	return result

## Public restart method used by rules and deterministic tests.
func restart(kind: String, team: int, point: Vector2) -> void:
	phase = kind
	restart_team = team
	_restart_elapsed = 0.0
	_owner_elapsed = 0.0
	_clear_flight()
	var spot := point.clamp(Vector2(-PITCH_HALF_WIDTH, -PITCH_HALF_LENGTH), Vector2(PITCH_HALF_WIDTH, PITCH_HALF_LENGTH))
	match kind:
		"kickoff":
			spot = Vector2.ZERO
			restart_index = team * TEAM_SIZE + 9
		"goal_kick":
			spot = Vector2(clampf(spot.x, -9.0, 9.0), -direction(team) * (PITCH_HALF_LENGTH - 5.5))
			restart_index = team * TEAM_SIZE
		"penalty":
			spot = Vector2(0, direction(team) * (PITCH_HALF_LENGTH - 11.0))
			restart_index = team * TEAM_SIZE + 9
		"corner":
			spot = Vector2(signf(spot.x) * PITCH_HALF_WIDTH, direction(team) * PITCH_HALF_LENGTH)
			restart_index = _nearest_player(team, spot, false)
		_:
			restart_index = _nearest_player(team, spot, false)
	ball_pos = spot
	owner = restart_index
	var facing := Vector2(0, direction(team))
	if kind == "throw_in":
		facing = Vector2(-signf(spot.x), 0)
		players[owner].pos = spot - facing * 0.55
		ball_height = 1.8
	else:
		if kind == "corner":
			facing = (Vector2(0, direction(team) * 42.0) - spot).normalized()
		players[owner].pos = spot - facing * 0.55
	players[owner].facing = facing
	# Reposition opponents to satisfy the minimum distance, placing a wall for free kicks.
	var radius := 9.15
	if kind == "throw_in":
		radius = 2.0
	for i in range(players.size()):
		if players[i].team == team:
			continue
		var p: Vector2 = players[i].pos
		var offset := p - spot
		if offset.length() < radius:
			if offset.length() < 0.01:
				offset = Vector2(0, direction(team))
			players[i].pos = _clamp_field(spot + offset.normalized() * radius)
	if kind == "penalty":
		for i in range(players.size()):
			if i == owner:
				continue
			if players[i].team != team and players[i].role == "GK":
				players[i].pos = Vector2(0, direction(team) * PITCH_HALF_LENGTH)
			else:
				var p: Vector2 = players[i].pos
				p.y = minf(p.y * direction(team), 35.2) * direction(team)
				players[i].pos = p
	match kind:
		"kickoff": _announce("Saques de centro")
		"throw_in": _announce("Saque de banda")
		"corner": _announce("Córner")
		"goal_kick": _announce("Saque de arco")
		"free_kick": _announce("Tiro libre")
		"penalty": _announce("Penal")
	changed.emit()

func start_second_half() -> void:
	if phase != "halftime":
		return
	half = 2
	clock = 45.0 * 60.0
	_reset_formation(1 - _first_kickoff_team)
	restart("kickoff", 1 - _first_kickoff_team, Vector2.ZERO)
	_announce("Segundo tiempo")

func _end_half() -> void:
	owner = -1
	_clear_flight()
	if half == 1:
		clock = 2700.0
		phase = "halftime"
		_announce("Entretiempo")
	else:
		clock = 5400.0
		phase = "fulltime"
		_announce("Final del partido")
		finished.emit()
	changed.emit()

func _clamp_field(p: Vector2) -> Vector2:
	return p.clamp(Vector2(-PITCH_HALF_WIDTH + 0.5, -PITCH_HALF_LENGTH + 0.3), Vector2(PITCH_HALF_WIDTH - 0.5, PITCH_HALF_LENGTH - 0.3))

## Compute potential offside position at the instant of a deliberate pass.
## Offside is called only when the player becomes involved by taking possession.
func _mark_offside(kicker: int, original_phase: String) -> void:
	_offside_candidates.clear()
	if original_phase in ["goal_kick", "throw_in", "corner"]:
		return
	var team: int = players[kicker].team
	var dir := direction(team)
	var defenders: Array[float] = []
	for p in players:
		if p.team != team:
			defenders.append(p.pos.y * dir)
	defenders.sort()
	var line: float = maxf(ball_pos.y * dir, defenders[defenders.size() - 2])
	for i in range(players.size()):
		if i != kicker and players[i].team == team and players[i].pos.y * dir > maxf(0.0, line) + 0.25:
			_offside_candidates.append(i)

## Tap/drawn shot endpoint in pitch-space; signed curve, loft, power normalized.
## Target is allowed beyond a goal line to permit direct shots crossing it.
func strike(target: Vector2, curve: float = 0.0, loft: float = 0.0, power: float = 0.6) -> void:
	if not can_aim():
		return
	_do_strike(target, curve, loft, power)

## Launch angle that makes a raised kick useful: a pass drops around its target
## and a shot reaches the goal line under the bar. amount 0..1 sets how high.
func raised_loft(target: Vector2, power: float, amount: float) -> float:
	var distance := minf(target.distance_to(ball_pos), 100.0)
	amount = clampf(amount, 0.0, 1.0)
	var base := sqrt(2.0 * 4.4 * (distance + 1.5)) * lerpf(0.88, 1.22, power)
	var goal_line := direction(user_team) * PITCH_HALF_LENGTH
	if absf(target.x) < GOAL_HALF_WIDTH + 2.0 and (target.y - goal_line) * signf(goal_line) > -0.5 and power >= 0.60:
		var speed := minf(32.0, maxf(maxf(base, lerpf(19.0, 30.0, power)) * 0.87, 8.0 + distance * 0.42))
		var line_time := maxf(0.15, absf(goal_line - ball_pos.y) / maxf(0.2, absf((target - ball_pos).normalized().y)) / speed)
		var height := lerpf(0.5, 2.1, amount)
		return clampf((height - 0.12 + 4.905 * line_time * line_time) / line_time / 8.2, 0.12, 1.0)
	var pass_speed := minf(32.0, maxf(base * 0.87, 8.0 + distance * 0.42))
	return clampf(0.85 * distance / (pass_speed * 1.67) * lerpf(0.6, 1.0, amount), 0.12, 1.0)

func _do_strike(target: Vector2, curve: float, loft: float, power: float) -> void:
	if owner < 0 or phase in ["halftime", "fulltime"]:
		return
	var original_phase := phase
	var k := owner
	var to_target := target - ball_pos
	if to_target.length() < 0.3:
		to_target = Vector2(0, direction(players[k].team)) * 5.0
	var dir := to_target.normalized()
	var distance := minf(to_target.length(), 100.0)
	power = clampf(power, 0.0, 1.0)
	loft = clampf(loft, 0.0, 1.0)
	if original_phase == "throw_in":
		loft = maxf(0.30, loft)
		distance = minf(distance, 24.0)
	_mark_offside(k, original_phase)
	last_touch_team = players[k].team
	last_touch_player = k
	players[k].facing = dir
	# The intended distance sets baseline kick strength; the gesture power adds pace.
	# Ground deceleration 4.4m/s² yields reproducible pass distances.
	var speed := clampf(sqrt(2.0 * 4.4 * (distance + 1.5)) * lerpf(0.88, 1.22, power), 5.0, 32.0)
	_receiver = _nearest_player(last_touch_team, target)
	if _receiver == k or (_receiver >= 0 and players[_receiver].pos.distance_to(target) > 4.5):
		_receiver = -1
	if _receiver >= 0:
		_receiver_target = _clamp_field(target)
		speed = clampf(sqrt(2.0 * 4.4 * (distance + 3.5)) * lerpf(0.96, 1.08, power), 5.0, 32.0)
	if absf(target.x) < GOAL_HALF_WIDTH + 2.0 and target.y * direction(players[k].team) > PITCH_HALF_LENGTH - 0.5 and power >= 0.60:
		_receiver = -1
		# Shots on target are struck harder than ordinary passes.
		speed = maxf(speed, lerpf(19.0, 30.0, power))
	if loft > 0.1:
		speed = minf(32.0, maxf(speed * 0.87, 8.0 + distance * 0.42))
	ball_velocity = dir * speed
	ball_vertical_velocity = loft * 8.2
	if original_phase == "throw_in":
		ball_height = 1.8
		ball_vertical_velocity = maxf(2.0, loft * 5.5)
	else:
		ball_height = 0.12
	_curve = clampf(curve, -1.0, 1.0)
	owner = -1
	_kick_grace = 0.30
	_owner_elapsed = 0.0
	phase = "playing"
	changed.emit()

func _take_possession(index: int) -> void:
	if index in _offside_candidates:
		var p: Vector2 = players[index].pos
		restart("free_kick", 1 - int(players[index].team), p)
		_announce("Fuera de juego")
		return
	owner = index
	last_touch_team = players[index].team
	last_touch_player = index
	_owner_elapsed = 0.0
	_tackle_cooldown = 0.65
	_clear_flight()
	_attach_ball()

func _attach_ball() -> void:
	if owner < 0:
		return
	var p: Vector2 = players[owner].pos
	var facing: Vector2 = players[owner].facing
	ball_pos = p + facing * 0.55
	ball_height = 0.0

func _ai_pass(team: int, from: Vector2, restart_kind: String = "") -> Vector2:
	var dir := direction(team)
	var best := -INF
	var target := Vector2(0, dir * PITCH_HALF_LENGTH)
	for i in range(players.size()):
		var p = players[i]
		if p.team != team or i == owner or p.role == "GK":
			continue
		var position: Vector2 = p.pos
		var distance := from.distance_to(position)
		var progress := (position.y - from.y) * dir
		if distance < 4.0 or distance > 36.0:
			continue
		var opponent := _nearest_player(1 - team, position)
		var space := 10.0
		if opponent >= 0:
			space = minf(10.0, position.distance_to(players[opponent].pos))
		var interception_risk := 0.0
		var midway := from.lerp(position, 0.5)
		for defender in players:
			if defender.team != team and defender.pos.distance_to(midway) < 3.0:
				interception_risk += 3.0
		var value := progress * 0.65 + space * 1.5 - absf(distance - 16.0) * 0.22 - interception_risk + _rng.randf_range(-1.0, 1.0)
		if restart_kind == "throw_in" and distance > 19.0:
			value -= 30.0
		if value > best:
			best = value
			target = position + p.facing * 1.0
	if best == -INF:
		target = _clamp_field(from + Vector2(0, dir * 12.0))
	return target

func _ai_restart() -> void:
	var team := restart_team
	var target := _ai_pass(team, ball_pos, phase)
	var loft := 0.0
	match phase:
		"penalty":
			target = Vector2(_rng.randf_range(-3, 3), direction(team) * (PITCH_HALF_LENGTH + 3.0))
		"corner":
			target = Vector2(_rng.randf_range(-7.0, 7.0), direction(team) * 43.0)
			loft = 0.8
		"goal_kick":
			target = Vector2(_rng.randf_range(-20, 20), ball_pos.y + direction(team) * 26.0)
			loft = 0.60
		"throw_in":
			loft = 0.35
		"free_kick":
			if absf(ball_pos.y - direction(team) * PITCH_HALF_LENGTH) < 27.0:
				target = Vector2(1.0, direction(team) * (PITCH_HALF_LENGTH + 2.0))
				loft = 0.12
	_do_strike(target, _rng.randf_range(-0.15, 0.15), loft, 0.70)

## Rate of play while the user has the ball: full slow motion when drawing or
## under pressure, faster when there is room so the attack can develop.
func aim_rate() -> float:
	if drawing or owner < 0:
		return AIM_SPEED
	var p: Vector2 = players[owner].pos
	var rival := _nearest_player(1 - int(players[owner].team), p)
	if rival < 0:
		return FREE_SPEED
	var room := clampf((p.distance_to(players[rival].pos) - PRESSURE_NEAR) / (PRESSURE_FAR - PRESSURE_NEAR), 0.0, 1.0)
	return lerpf(AIM_SPEED, FREE_SPEED, room)

## Most advanced onside position for a team, as progress towards the rival goal.
func _onside_line(team: int, reference: Vector2) -> float:
	var dir := direction(team)
	var last := -INF
	var second := -INF
	for p in players:
		if p.team == team:
			continue
		var y: float = p.pos.y * dir
		if y > last:
			second = last
			last = y
		elif y > second:
			second = y
	return maxf(0.0, maxf(reference.y * dir, second))

## Where an outfielder supports an attack: ahead of the ball, onside, and
## arriving in the box when the ball reaches the last third.
func _support_target(i: int, reference: Vector2, line: float) -> Vector2:
	var slot := i % TEAM_SIZE
	var dir := direction(int(players[i].team))
	var ball_progress := reference.y * dir
	var progress: float = minf(ball_progress + ATTACK_SHAPE[slot].y, ATTACK_LIMIT[slot])
	var lane: float = ATTACK_SHAPE[slot].x * -dir
	if slot >= 8:
		var closing := clampf((ball_progress - 15.0) / 20.0, 0.0, 1.0)
		lane = lerpf(lane, lane * 0.38, closing)
		if slot == 9:
			lane = -signf(reference.x) * minf(5.0, absf(reference.x) * 0.4)
	if ATTACK_SHAPE[slot].y > 0.0:
		progress = minf(progress, line - 0.6)
	return Vector2(clampf(lane + reference.x * 0.15, -31.0, 31.0), clampf(progress, -49.5, 49.5) * dir)

func _step_players(dt: float) -> void:
	var possessing_team := -1
	if owner >= 0:
		possessing_team = players[owner].team
	var ball_reference := ball_pos
	if owner < 0:
		ball_reference += ball_velocity * 0.3
	ball_reference = _clamp_field(ball_reference)
	# A pass in flight still belongs to the attack: nobody drops back meanwhile.
	var attacking_team := possessing_team if owner >= 0 else last_touch_team
	var onside_line := _onside_line(attacking_team, ball_pos)
	var chasers := [_nearest_player(0, ball_reference, false), _nearest_player(1, ball_reference, false)]
	for i in range(players.size()):
		var p = players[i]
		var team: int = p.team
		var dir := direction(team)
		var position: Vector2 = p.pos
		var target: Vector2 = FORMATION[i % TEAM_SIZE] * -dir
		if p.role == "GK":
			var goal_y: float = -dir * PITCH_HALF_LENGTH
			target = Vector2(clampf(ball_reference.x * 0.18, -3.2, 3.2), goal_y + dir * 2.2)
			if absf(ball_reference.y - goal_y) < 13.0 and absf(ball_reference.x) < 14.0 and possessing_team != team:
				target = Vector2(clampf(ball_reference.x, -12.5, 12.5), goal_y + dir * clampf(absf(ball_reference.y - goal_y) * 0.70, 1.0, 10.0))
		else:
			target.x = clampf(target.x + ball_reference.x * 0.22, -31.0, 31.0)
			target.y = clampf(target.y + ball_reference.y * 0.40 - dir * 3.5, -49.5, 49.5)
			if team == attacking_team:
				var support := _support_target(i, ball_reference, onside_line)
				target = support if team == user_team else target.lerp(support, CPU_SUPPORT)
			if i == chasers[team] and possessing_team != team:
				target = ball_reference
		if owner < 0 and i == _receiver:
			# Intended receivers anticipate the endpoint until the pass comes
			# close; then they actively control it instead of running away.
			target = _receiver_target
			if position.distance_to(ball_pos) < 7.5:
				target = ball_reference
		if i == owner:
			var goal_target := Vector2(clampf(position.x * 0.35, -10.0, 10.0), dir * (PITCH_HALF_LENGTH - 2.5))
			target = goal_target
			if p.role == "GK":
				target = position + Vector2(0, dir * 2.0)
		# Separation against every other player to avoid overlapping silhouettes.
		var repulsion := Vector2.ZERO
		for j in range(players.size()):
			if i == j:
				continue
			var offset: Vector2 = position - players[j].pos
			var dist_sq := offset.length_squared()
			if dist_sq > 0.0001 and dist_sq < 2.0:
				repulsion += offset * (1.0 / maxf(0.45, dist_sq))
		var desired := (target - position)
		if desired.length() > 0.2:
			var movement := (desired.normalized() + repulsion * 0.75).normalized()
			var speed := KEEPER_SPEED if p.role == "GK" else PLAYER_SPEED
			if i == owner:
				speed *= 0.89
			p.pos = _clamp_field(position + movement * minf(speed * dt, desired.length()))
			p.facing = p.facing.lerp(movement, clampf(dt * 8.0, 0.0, 1.0)).normalized()
		else:
			var look := ball_pos - position
			if look.length() > 0.1:
				p.facing = p.facing.lerp(look.normalized(), clampf(dt * 5.0, 0.0, 1.0)).normalized()

func _step_possession(dt: float) -> void:
	if owner < 0:
		return
	var team: int = players[owner].team
	var p: Vector2 = players[owner].pos
	_owner_elapsed += dt
	_attach_ball()
	if _tackle_cooldown <= 0.0 and (_owner_elapsed > 0.6):
		var opponent := _nearest_player(1 - team, p)
		if opponent >= 0 and p.distance_to(players[opponent].pos) < 1.15:
			# Occasional fouls and fair challenges increase variety without arbitrary
			# possession flips when players are far away.
			var trial := _rng.randf()
			if trial < 0.07:
				var penalty := absf(p.x) < PENALTY_WIDTH and p.y * direction(team) > PITCH_HALF_LENGTH - PENALTY_DEPTH
				restart("penalty" if penalty else "free_kick", team, p)
				_announce("Falta — penal" if penalty else "Falta — tiro libre")
				return
			elif trial < 0.39:
				_take_possession(opponent)
				return
			_tackle_cooldown = 1.45
	if team == user_team:
		return
	var dir := direction(team)
	var goal_dist := p.distance_to(Vector2(0, dir * PITCH_HALF_LENGTH))
	if _owner_elapsed > 0.8 and goal_dist < 23.0 and absf(p.x) < 15.0:
		_do_strike(Vector2(_rng.randf_range(-2.8, 2.8), dir * (PITCH_HALF_LENGTH + 3.5)), _rng.randf_range(-0.2, 0.2), 0.08, 1.0)
	elif _owner_elapsed > 2.8 or (players[owner].role == "GK" and _owner_elapsed > 1.0):
		_do_strike(_ai_pass(team, p), _rng.randf_range(-0.2, 0.2), 0.0, 0.66)

func _goal(scoring_team: int) -> void:
	score[scoring_team] += 1
	goal_scored.emit({"team": scoring_team, "scorer": last_touch_player, "pos": ball_pos, "height": ball_height,
		"velocity": ball_velocity, "vertical": ball_vertical_velocity})
	_reset_formation(1 - scoring_team)
	restart("kickoff", 1 - scoring_team, Vector2.ZERO)
	_announce("¡Gol!  %d – %d" % [score[0], score[1]])

func _check_boundary(previous: Vector2, previous_height: float) -> bool:
	# Determine the first line crossed (important close to the corners).
	var t_x := INF
	var t_y := INF
	if absf(ball_pos.x) > PITCH_HALF_WIDTH and not is_equal_approx(ball_pos.x, previous.x):
		t_x = clampf((signf(ball_pos.x) * PITCH_HALF_WIDTH - previous.x) / (ball_pos.x - previous.x), 0.0, 1.0)
	if absf(ball_pos.y) > PITCH_HALF_LENGTH and not is_equal_approx(ball_pos.y, previous.y):
		t_y = clampf((signf(ball_pos.y) * PITCH_HALF_LENGTH - previous.y) / (ball_pos.y - previous.y), 0.0, 1.0)
	if t_x == INF and t_y == INF:
		return false
	if t_x < t_y:
		var out := previous.lerp(ball_pos, t_x)
		restart("throw_in", 1 - last_touch_team, out)
		return true
	var crossing := previous.lerp(ball_pos, t_y)
	var crossing_height := lerpf(previous_height, ball_height, t_y)
	var attacking_team := 0 if signf(crossing.y) == direction(0) else 1
	if absf(crossing.x) < GOAL_HALF_WIDTH and crossing_height < GOAL_HEIGHT:
		_goal(attacking_team)
	elif last_touch_team == attacking_team:
		restart("goal_kick", 1 - attacking_team, crossing)
	else:
		restart("corner", attacking_team, crossing)
	return true

func _step_ball(dt: float) -> void:
	var previous := ball_pos
	var previous_height := ball_height
	var speed := ball_velocity.length()
	if speed > 0.01 and absf(_curve) > 0.01:
		ball_velocity = ball_velocity.rotated(_curve * dt * 0.72)
		_curve = move_toward(_curve, 0.0, dt * 0.20)
	if ball_height > 0.0 or ball_vertical_velocity > 0.0:
		ball_height += ball_vertical_velocity * dt
		ball_vertical_velocity -= 9.81 * dt
		if ball_height <= 0.0:
			ball_height = 0.0
			if ball_vertical_velocity < -2.1:
				ball_vertical_velocity *= -0.35
				ball_velocity *= 0.84
			else:
				ball_vertical_velocity = 0.0
		ball_velocity = ball_velocity.move_toward(Vector2.ZERO, 0.65 * dt)
	else:
		ball_velocity = ball_velocity.move_toward(Vector2.ZERO, 4.4 * dt)
	ball_pos += ball_velocity * dt
	if _check_boundary(previous, previous_height):
		return
	# Capture the ball by a nearby player, including goalkeepers, but allow fast
	# shots to travel past an outfielder rather than sticking to every player.
	var best_index := -1
	var best_distance := INF
	for i in range(players.size()):
		if _kick_grace > 0.0 and i == last_touch_player:
			continue
		var keeper: bool = players[i].role == "GK"
		var p: Vector2 = players[i].pos
		var own_goal_y := -direction(players[i].team) * PITCH_HALF_LENGTH
		var legal_keeper := keeper and absf(p.y - own_goal_y) < PENALTY_DEPTH and absf(p.x) < PENALTY_WIDTH
		if ball_height > (2.25 if legal_keeper else 0.75):
			continue
		var radius := (1.20 if speed < 17.0 else 0.78) if legal_keeper else (0.82 if speed < 17.0 else 0.47)
		var distance := p.distance_to(ball_pos)
		if distance <= radius and distance < best_distance:
			best_distance = distance
			best_index = i
	if best_index >= 0:
		_take_possession(best_index)

func tick(delta: float) -> void:
	if players.is_empty():
		reset()
	if phase == "halftime" or phase == "fulltime":
		return
	# Bound an extreme application pause to a sane amount of simulation time.
	var elapsed := minf(maxf(delta, 0.0), 0.25)
	if phase != "playing":
		_restart_elapsed += elapsed
		if restart_team != user_team and _restart_elapsed > 1.05:
			_ai_restart()
		return
	if can_aim() and aim_slowdown:
		elapsed *= aim_rate()
	# Substeps preserve interception and line crossing even at low framerates.
	while elapsed > 0.0:
		var dt := minf(elapsed, 1.0 / 60.0)
		elapsed -= dt
		if phase != "playing":
			break
		clock += dt * CLOCK_RATE
		if (half == 1 and clock >= 2700.0) or (half == 2 and clock >= 5400.0):
			_end_half()
			break
		_kick_grace = maxf(0.0, _kick_grace - dt)
		_tackle_cooldown = maxf(0.0, _tackle_cooldown - dt)
		_step_players(dt)
		if owner >= 0:
			_step_possession(dt)
		else:
			_step_ball(dt)
	changed.emit()
