extends SceneTree
## Headless simulation tests; no display or assets required.
const Match = preload("res://scripts/match.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)
	else:
		print("PASS: " + label)

func run_seconds(game, seconds: float) -> void:
	for i in range(int(seconds * 60.0)):
		game.tick(1.0 / 60.0)

func fresh():
	var game = Match.new()
	game.reset(12345)
	return game

func spread_players(game) -> void:
	for i in range(game.players.size()):
		var player = game.players[i]
		player.pos = Vector2(24.0 if i % 2 == 0 else -24.0, float(i % 9) * 3.0 + 14.0)

func _run() -> void:
	var game = fresh()
	expect(game.players.size() == 22, "22 players")
	var teams := [0, 0]
	for p in game.players:
		teams[p.team] += 1
	expect(teams == [11, 11], "11 per team")
	expect(game.phase == "kickoff" and game.can_aim() and game.ball_pos == Vector2.ZERO, "user kickoff ready")
	expect(game.direction(0) == -1.0 and game.direction(1) == 1.0, "opposite first-half directions")
	run_seconds(game, 1.0)
	expect(game.clock == 0.0 and game.phase == "kickoff", "restart waits for user")

	game.strike(Vector2(-10, -8), 0.0, 0.0, 0.65)
	expect(game.owner == -1 and game.phase == "playing" and game.ball_velocity.length() > 2.0, "gesture releases ball")
	run_seconds(game, 0.15)
	expect(game.ball_pos.length() > 0.5 and game.clock > 0.0, "ball and clock advance")
	game = fresh()
	game.restart("free_kick", 0, Vector2.ZERO)
	spread_players(game)
	game.strike(Vector2(0, -35), 0.9, 0.8, 0.7)
	run_seconds(game, 0.45)
	expect(absf(game.ball_pos.x) > 0.3 and game.ball_height > 0.4, "curve and loft affect physical trajectory")

	game = fresh()
	spread_players(game)
	game.restart("free_kick", 0, Vector2(2.7, -45.5))
	game.strike(Vector2(2.7, -56.0), 0.0, 0.0, 1.0)
	run_seconds(game, 0.65)
	expect(game.score == [1, 0], "goal crosses line inside posts")
	expect(game.phase == "kickoff" and game.restart_team == 1, "opposition kick-off after goal")
	run_seconds(game, 1.25)
	expect(game.phase == "playing", "CPU automatically takes its kick-off")

	game = fresh()
	spread_players(game)
	game.restart("free_kick", 0, Vector2(30, 0))
	game.strike(Vector2(40, 0), 0.0, 0.0, 1.0)
	run_seconds(game, 0.65)
	expect(game.phase == "throw_in" and game.restart_team == 1 and is_equal_approx(game.ball_pos.x, 34.0), "touchline triggers opposing throw-in")

	game = fresh()
	spread_players(game)
	game.restart("free_kick", 0, Vector2(16, -45))
	game.strike(Vector2(16, -55), 0.0, 0.0, 0.9)
	run_seconds(game, 0.90)
	expect(game.phase == "goal_kick" and game.restart_team == 1 and game.score == [0, 0], "missed shot triggers goal kick")

	game = fresh()
	spread_players(game)
	game.restart("free_kick", 0, Vector2(15, 45))
	game.strike(Vector2(15, 55), 0.0, 0.0, 0.9)
	run_seconds(game, 0.90)
	expect(game.phase == "corner" and game.restart_team == 1, "defender last touch triggers corner")
	game.restart("penalty", 0, Vector2(3, -48))
	expect(game.phase == "penalty" and game.can_aim() and game.ball_pos == Vector2(0, -41.5), "penalty mark and user control")

	game = fresh()
	spread_players(game)
	game.restart("free_kick", 0, Vector2(0, -15))
	var passer: int = game.owner
	var advanced_player: int = 10 if passer != 10 else 8
	game.players[advanced_player].pos = Vector2(0, -29)
	for i in range(11, 22):
		game.players[i].pos = Vector2(float(i % 5) * 7 - 14, -17)
	game.strike(Vector2(0, -29), 0.0, 0.0, 0.65)
	expect(advanced_player in game._offside_candidates, "offside recorded at pass instant")
	game._take_possession(advanced_player)
	expect(game.phase == "free_kick" and game.restart_team == 1, "offside involvement awards indirect restart")
	game = fresh()
	spread_players(game)
	game.restart("throw_in", 0, Vector2(34, -15))
	passer = game.owner
	advanced_player = 10 if passer != 10 else 8
	game.players[advanced_player].pos = Vector2(21, -29)
	for i in range(11, 22):
		game.players[i].pos = Vector2(float(i % 5) * 7 - 14, -17)
	game.strike(Vector2(21, -29), 0.0, 0.0, 0.65)
	expect(game._offside_candidates.is_empty(), "throw-ins are exempt from offside")
	expect(game.ball_height > 1.5, "throw-in releases from above shoulder height")

	game = fresh()
	game.phase = "playing"
	spread_players(game)
	game.players[9].pos = Vector2(0, 0)
	game.owner = 9
	game.clock = 100.0
	run_seconds(game, 1.0)
	expect(game.clock > 102.0 and game.clock < 106.0, "play is slowed but flows while the user is unmarked")
	game.owner = 9
	game.clock = 100.0
	game.drawing = true
	run_seconds(game, 1.0)
	expect(game.clock > 100.0 and game.clock < 102.0, "full slow-time while drawing")
	game.drawing = false
	game.owner = 9
	game.players[12].pos = game.players[9].pos + Vector2(2.5, 0)
	expect(is_equal_approx(game.aim_rate(), Match.AIM_SPEED), "full slow-time under pressure")

	game.clock = 2699.9
	run_seconds(game, 1.0)
	expect(game.phase == "halftime" and is_equal_approx(game.clock, 2700.0), "halftime stops play at 45 minutes")
	game.start_second_half()
	expect(game.half == 2 and game.direction(0) == 1.0 and game.restart_team == 1, "second half swaps sides and kickoff")
	game.phase = "playing"
	game.owner = -1
	game.clock = 5399.9
	run_seconds(game, 0.5)
	expect(game.phase == "fulltime" and is_equal_approx(game.clock, 5400.0), "match terminates on 90 minutes")

	# Team-mates must support the attack instead of falling back during a pass.
	for half_number in [1, 2]:
		game = fresh()
		game.half = half_number
		game._reset_formation(0)
		var up: float = game.direction(0)
		game.phase = "playing"
		game.owner = 6
		game.players[6].pos = Vector2(0, 0)
		game._attach_ball()
		var before := 0.0
		for i in [8, 9, 10]:
			before += game.players[i].pos.y * up / 3.0
		game.strike(Vector2(-20, up * 6.0), 0.0, 0.0, 0.5)
		for i in range(40):
			game._step_players(1.0 / 60.0)
		var after := 0.0
		for i in [8, 9, 10]:
			after += game.players[i].pos.y * up / 3.0
		expect(after > before + 1.5, "forwards advance during a pass, half %d" % half_number)
		game.owner = 7
		game.last_touch_team = 0
		game.players[7].pos = Vector2(14, up * 34.0)
		for i in range(420):
			game.players[7].pos = Vector2(14, up * 34.0)
			game._attach_ball()
			game._step_players(1.0 / 60.0)
		var in_box := 0
		for i in [5, 8, 9, 10]:
			if game.players[i].pos.y * up > 34.0 and absf(game.players[i].pos.x) < 20.2:
				in_box += 1
		expect(in_box >= 2, "team-mates arrive in the box, half %d" % half_number)
		game.ball_pos = Vector2(14, up * 34.0)
		game._mark_offside(7, "playing")
		expect(game._offside_candidates.is_empty(), "supporting forwards stay onside, half %d" % half_number)

	# One-on-one duels: a balanced rock-paper-scissors.
	for i in range(3):
		var row: Array = Match.DUEL_TABLE[i].duplicate()
		var column := [Match.DUEL_TABLE[0][i], Match.DUEL_TABLE[1][i], Match.DUEL_TABLE[2][i]]
		row.sort()
		column.sort()
		expect(row == [-1, 0, 1] and column == [-1, 0, 1], "duel action %d wins, ties and loses once" % i)
	for attacks in [true, false]:
		for outcome in [1, 0, -1]:
			game = fresh()
			spread_players(game)
			game.phase = "playing"
			var carrier: int = 9 if attacks else 20
			var rival: int = 14 if attacks else 5
			game.owner = carrier
			game.last_touch_team = game.players[carrier].team
			game.players[carrier].pos = Vector2(0, 0)
			game.players[rival].pos = Vector2(0.8, 0.4)
			game._owner_elapsed = 5.0
			game.tick(0.045)
			game.tick(0.045)
			expect(not game.duel.is_empty() and game.duel.user_attacks == attacks and not game.can_aim(), "contact starts a duel")
			var frozen_clock: float = game.clock
			run_seconds(game, 1.0)
			expect(game.clock == frozen_clock and not game.duel.is_empty(), "play waits for the choice")
			# Attack 2 (knock and run) against defence 1, 2, 0: win, tie, loss.
			var defence: int = {1: 1, 0: 2, -1: 0}[outcome]
			game.choose_duel(2 if attacks else defence, defence if attacks else 2)
			if outcome == 1:
				expect(game.owner == carrier and game._stun[rival] > 1.0, "winning attacker keeps the ball and leaves the rival behind")
				var gap: float = game.players[carrier].pos.y * game.direction(game.players[carrier].team)
				for step in range(50):
					game._step_players(1.0 / 60.0)
				expect(game.players[carrier].pos.y * game.direction(game.players[carrier].team) > gap + 3.0, "winner runs past")
			elif outcome == -1:
				expect(game.owner == rival and game._stun[carrier] > 1.0, "winning defender takes the ball")
			else:
				expect(game.owner == -1 and game.ball_velocity.length() > 4.0, "tie leaves a loose ball")
	game = fresh()
	game.phase = "playing"
	game.owner = 9
	game._start_duel(20)
	run_seconds(game, 5.5)
	expect(game.duel.is_empty(), "an unanswered duel resolves itself")

	# First-time finishes from a cross.
	for case in [["header", 1.9, 1.0], ["volley", 0.9, 1.0], ["bicycle", 1.2, -1.0]]:
		game = fresh()
		spread_players(game)
		game.phase = "playing"
		game.owner = -1
		game.last_touch_team = 0
		game.last_touch_player = 8
		game._kick_grace = 0.0
		game.players[9].pos = Vector2(1, -43)
		game.players[9].facing = Vector2(0, -case[2])
		game.ball_pos = Vector2(1.4, -43)
		game.ball_height = case[1]
		game.ball_velocity = Vector2(-6, 0)
		expect(game._try_aerial() and game.aerial == case[0] and game.can_aim(), "cross allows a " + case[0])
		game.strike(Vector2(2.0, -56), 0.0, 0.5, 0.9)
		expect(game.last_kick == case[0] and game.owner == -1, case[0] + " releases the ball")
		for i in range(120):
			if game.phase != "playing":
				break
			game._step_ball(1.0 / 60.0)
		expect(game.score == [1, 0], case[0] + " on target scores past an absent keeper")

	# Set pieces: wall at the legal distance, runners onside, box filled at corners.
	game = fresh()
	game.restart("free_kick", 0, Vector2(3, -30))
	var wall := 0
	for i in range(12, 22):
		var separation: float = game.players[i].pos.distance_to(Vector2(3, -30))
		expect(separation > 9.1, "rival respects the free-kick distance")
		if separation < 9.7:
			wall += 1
	game._mark_offside(game.owner, "free_kick")
	expect(wall >= 4 and game._offside_candidates.is_empty(), "free kick near goal has a wall and onside runners")
	game.restart("corner", 0, Vector2(34, -52.5))
	var box := [0, 0]
	for i in range(22):
		if game.players[i].pos.y < -36.0 and absf(game.players[i].pos.x) < 20.2:
			box[game.players[i].team] += 1
	expect(box[0] >= 4 and box[1] >= 5, "corner fills the box with marked runners")

	# Raised kicks chosen by gesture: passes drop near the target, shots stay under the bar.
	for reach in [12.0, 25.0, 40.0]:
		game = fresh()
		game.restart("free_kick", 0, Vector2(0, 30))
		for player in game.players:
			player.pos = Vector2(32, 45)
		var goal_target := Vector2(6, 30.0 - reach)
		game.strike(goal_target, 0.0, game.raised_loft(goal_target, 0.6, 1.0), 0.6)
		var peak := 0.0
		for i in range(240):
			game._step_ball(1.0 / 60.0)
			peak = maxf(peak, game.ball_height)
			if game.ball_height <= 0.0:
				break
		print("Raised pass %.0f m: peak %.1f m, lands %.1f m from target" % [reach, peak, game.ball_pos.distance_to(goal_target)])
		expect(peak > 1.0 and game.ball_pos.distance_to(goal_target) < reach * 0.35, "raised pass of %.0f m clears rivals and drops near its target" % reach)
	for from in [Vector2(3, -41), Vector2(-10, -34), Vector2(0, -27)]:
		for amount in [0.1, 1.0]:
			game = fresh()
			game.restart("free_kick", 0, from)
			for player in game.players:
				player.pos = Vector2(32, 45)
			var corner := Vector2(2.0, -56.0)
			game.strike(corner, 0.0, game.raised_loft(corner, 0.85, amount), 0.85)
			for i in range(240):
				if game.phase != "playing":
					break
				game._step_ball(1.0 / 60.0)
			expect(game.score == [1, 0], "raised shot from %s at %.1f stays under the bar" % [from, amount])

	# Automated user acts as a CPU during a complete match: smoke test movement,
	# rule paths, possession transitions, restarts, goals and clock.
	game = fresh()
	game.aim_slowdown = false
	var ticks := 0
	var saw_free := false
	var saw_opponent := false
	while game.phase != "fulltime" and ticks < 32000:
		if game.phase == "halftime":
			game.start_second_half()
		if game.can_aim():
			if game.phase != "playing":
				game._ai_restart()
			else:
				var p: Vector2 = game.players[game.owner].pos
				if p.distance_to(Vector2(0, game.direction(0) * 52.5)) < 23.0:
					game.strike(Vector2(1.0, game.direction(0) * 55.0), 0.0, 0.08, 1.0)
				else:
					game.strike(game._ai_pass(0, p), 0.0, 0.0, 0.65)
		if game.owner == -1:
			saw_free = true
		elif game.players[game.owner].team == 1:
			saw_opponent = true
		game.tick(1.0 / 30.0)
		ticks += 1
	expect(game.phase == "fulltime" and game.score[0] >= 0 and game.score[1] >= 0, "autoplay reaches full-time with valid score")
	expect(saw_free and saw_opponent, "autoplay exchanges possession")
	print("Autoplay: %s, ticks %d, score %s" % [game.phase, ticks, game.score])
	print("Simulation: %d/%d passed" % [checks - failures, checks])
	quit(1 if failures else 0)
