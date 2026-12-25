extends SceneTree
## Three or more players, with teams: allies never fight each other; a player
## who loses their last HQ (or surrenders) is out and their things go, while
## the rest play on; the last team standing wins, together. The computer
## goes for the nearest enemy HQ, never an ally's.
## Run: godot --headless -s res://tests/test_teams.gd

const SimScript := preload("res://scripts/sim/sim.gd")
const Field := preload("res://scripts/field.gd")
const MatchSetup := preload("res://scripts/match_setup.gd")

var failures := 0


func _initialize() -> void:
	create_timer(150.0).timeout.connect(func(): print("FAIL timed out"); quit(1))
	_run()


func check(label: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _new_sim(players: int, sides: Array) -> Node:
	MatchSetup.players = players
	MatchSetup.sides = sides
	MatchSetup.map = "big"
	var field: Node3D = Field.new()
	field.build()
	var sim: Node = SimScript.new()
	sim.field = field
	root.add_child(sim)
	sim.set_process(false)
	return sim


func _run() -> void:
	await process_frame
	# Three players: 0 and 1 are a team, 2 alone.
	var sim: Node = _new_sim(3, [1, 1, 2])
	check("three players, three HQs and armies", sim.players == 3 and sim.buildings.size() == 3 and sim.units.size() == 36)
	check("each player's army is in their colour slot (team 0, 1, 2)",
			[0, 1, 2].all(func(p): return sim.units.filter(func(u): return u.team == p).size() == 12))
	check("everyone starts with the same resources", sim.resources.size() == 3 and sim.resources.all(func(r): return r == sim.resources[0]))
	# Allies side by side: no fighting.
	var c: Vector2i = sim.centre_point()
	sim.clear_units()
	var a: int = sim.add_unit(0, 0, Vector2(c) / 100.0)
	var b: int = sim.add_unit(1, 1, Vector2(c) / 100.0 + Vector2(4, 0))
	sim.step_ticks(60)
	check("allies next to each other don't fight", sim.get_unit(a).hp == sim.MAX_HP and sim.get_unit(b).hp == sim.MAX_HP
			and sim.get_unit(a).target == 0)
	sim.command_attack([a], b)
	sim.step_ticks(40)
	check("...not even when told to attack", sim.get_unit(b).hp == sim.MAX_HP)
	var e: int = sim.add_unit(2, 2, Vector2(c) / 100.0 + Vector2(0, 5))
	sim.step_ticks(60)
	check("an enemy beside them gets fought", sim.get_unit(e).is_empty() or sim.get_unit(e).hp < sim.MAX_HP)

	# Knocked out: player 1 loses their HQ. The game goes on (team 1 still has player 0).
	var outs: Array = []
	var overs: Array = []
	sim.player_out.connect(func(p): outs.append(p))
	sim.game_over.connect(func(w): overs.append(w))
	sim.add_unit(1, 0, Vector2(c) / 100.0 + Vector2(20, 20))
	sim._remove_building(sim.hq_of(1))
	check("losing your last HQ puts you out", outs == [1] and sim.out.has(1))
	check("...your hands and buildings go", not sim.units.any(func(u): return u.team == 1)
			and not sim.buildings.any(func(x): return x.team == 1))
	check("...but your team plays on (no winner yet)", sim.winner == -1 and overs.is_empty())
	sim.command_surrender(2)
	sim.step_ticks(10)
	check("the last enemy surrenders: your team wins", overs.size() == 1 and sim.winner == 1)
	check("...the one who was out wins too (same team)", sim.has_won(0) and sim.has_won(1) and not sim.has_won(2))
	sim.queue_free()

	# Free for all, four players: one out, three play on.
	var ffa: Node = _new_sim(4, [1, 2, 3, 4])
	var ended := []
	ffa.game_over.connect(func(w): ended.append(w))
	ffa.command_surrender(3)
	ffa.step_ticks(10)
	check("free for all: one gives up, the other three play on", ffa.out.has(3) and ffa.winner == -1 and ended.is_empty())
	ffa._remove_building(ffa.hq_of(0))
	ffa._remove_building(ffa.hq_of(1))
	check("...last one standing wins", ended.size() == 1 and ffa.has_won(2) and not ffa.has_won(0))
	ffa.queue_free()

	# The computer attacks the nearest enemy, not its ally.
	var ai_sim: Node = _new_sim(3, [1, 1, 2])
	ai_sim.enable_ai(1, "hard")
	var ai = ai_sim.ai_of(1)
	ai.next_wave = 0
	ai.wave_size = 1
	var mine: Array = ai_sim.units.filter(func(u): return u.team == 1)
	ai._attack(ai_sim, mine)
	ai_sim.step_ticks(10)
	var goal := Vector2i(mine[0].dest_x, mine[0].dest_z)
	var enemy_hq: Dictionary = ai_sim.hq_of(2)
	check("the computer sends its wave at an enemy HQ (not its ally's)",
			mine[0].attack_move and Vector2(goal).distance_to(Vector2(enemy_hq.x, enemy_hq.z)) < 2500)
	ai_sim.queue_free()

	MatchSetup.players = 2
	MatchSetup.sides = [0, 1]
	MatchSetup.map = "island"
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
