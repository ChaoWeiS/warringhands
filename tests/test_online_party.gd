extends SceneTree
## A room of four over the real relay (WH_SERVER, started by run_tests.sh):
## each picks a team number (two teams of two), the host starts, and four
## games run Big Island in lockstep. Allies don't fight; one player leaves
## mid-game and the other three carry on in step (the one who left is out
## on every device at the same tick). Skipped without Node.
## Run: tests/run_tests.sh

const SimScript := preload("res://scripts/sim/sim.gd")
const NetSession := preload("res://scripts/net/net_session.gd")
const StartMenu := preload("res://scripts/start_menu.gd")
const Field := preload("res://scripts/field.gd")
const MatchSetup := preload("res://scripts/match_setup.gd")

var failures := 0


func _initialize() -> void:
	root.size = Vector2i(1920, 1200)
	create_timer(220.0).timeout.connect(func(): print("FAIL timed out"); quit(1))
	_run()


func check(label: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func until(done: Callable, seconds: float = 6.0) -> bool:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000)
	while not done.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


func _run() -> void:
	var url: String = OS.get_environment("WH_SERVER")
	if url == "":
		print("SKIP no relay server (WH_SERVER not set)")
		print("FAILURES: 0")
		quit(0)
		return
	NetSession.url_override = url
	await process_frame

	# The host's room, on a start menu (to check what it shows).
	var menu: Control = StartMenu.new()
	root.add_child(menu)
	var started := {}
	menu.online_ready.connect(func(session, seat): started[0] = [session, seat])
	MatchSetup.map = "island"
	menu._create()
	await until(func(): return menu._lobby.visible and menu._lobby_code.text.length() == 4)
	var code: String = menu._lobby_code.text
	var host: Node = menu._session
	# Three friends join.
	var guests: Array = []
	for i in 3:
		var g: Node = NetSession.new()
		root.add_child(g)
		g.started.connect(func(seat): started[i + 1] = [g, seat])
		g.connect_to(url)
		g.join_room(code)
		guests.append(g)
	var all_in: bool = await until(func(): return host.lobby_players.size() == 4 and guests.all(func(g): return g.lobby_players.size() == 4))
	check("four in the room, each on their own team to begin with (%s)" % [host.lobby_players.map(func(p): return p.team)],
			all_in and host.lobby_players.map(func(p): return p.team) == [1, 2, 3, 4])
	check("each player knows which one they are", guests.map(func(g): return g.my_index) == [1, 2, 3])
	var rows: Array = menu._lobby_list.get_children().filter(func(r): return not r.is_queued_for_deletion())
	check("the room lists all four, each with their colour", rows.size() == 4
			and rows[2].get_child(0).color == preload("res://scripts/ui_style.gd").player_color(2))
	check("...and says the map: Big Island for four", menu._lobby_note.text.contains("Big Island, for 4 players"))
	# Teams: host + guest 1 on team 1, guests 2 and 3 on team 2.
	guests[0].choose_team(1)
	guests[1].choose_team(2)
	guests[2].choose_team(2)
	var picked: bool = await until(func(): return host.lobby_players.map(func(p): return p.team) == [1, 1, 2, 2])
	check("players pick team numbers and everyone sees them", picked
			and guests[2].lobby_players.map(func(p): return p.team) == [1, 1, 2, 2])
	check("the host can start (two teams)", menu._lobby_start.visible and not menu._lobby_start.disabled)
	menu._lobby_start.pressed.emit()
	var go: bool = await until(func(): return started.size() == 4)
	check("the host starts it: everyone gets the go, seats 0 to 3", go
			and [started[0][1], started[1][1], started[2][1], started[3][1]] == [0, 1, 2, 3])
	if not go:
		print("FAILURES: ", failures)
		quit(1)
		return
	var sessions: Array = [started[0][0], started[1][0], started[2][0], started[3][0]]
	check("...with four players and the teams, on every device",
			sessions.all(func(s): return s.players == 4 and s.teams == [1, 1, 2, 2]))
	menu.queue_free()

	# Four games of Big Island (built for four), in lockstep.
	MatchSetup.players = 4
	MatchSetup.sides = [1, 1, 2, 2]
	MatchSetup.map = "big"
	var field: Node3D = Field.new()
	field.build()
	check("the island is built for four (four-way symmetry, bigger)", field.symmetry == 4 and field.map_size.x > 1000)
	var sims: Array = []
	for i in 4:
		if sessions[i].get_parent() == null:
			root.add_child(sessions[i])
		var s: Node = SimScript.new()
		s.field = field
		root.add_child(s)
		s.set_process(false)
		sessions[i].attach(s)
		sims.append(s)
	check("four HQs and four armies", sims[0].buildings.size() == 4 and sims[0].units.size() == 4 * 12)
	check("...allies and enemies: 0 and 1 together, 2 and 3 together",
			not sims[0].hostile(0, 1) and not sims[0].hostile(2, 3) and sims[0].hostile(1, 2))
	var ready := [0, 0, 0, 0]
	for i in 4:
		sessions[i].both_ready.connect(func(): ready[i] += 1)
		sessions[i].mark_ready()
	var together: bool = await until(func(): return ready == [1, 1, 1, 1])
	check("everyone starts together once all four have loaded", together)
	check("...with the same order delay", sims.all(func(s): return s.net_delay == sims[0].net_delay))
	var flags := {}
	for i in 4:
		sessions[i].desynced.connect(func(): flags.desync = true)
	# Team 1 (players 0 and 1) marches on team 2; allies walk through each other.
	var centre: Vector2 = field.get_center()
	for p in 4:
		var ids: Array = sims[p].units.filter(func(u): return u.team == p).map(func(u): return u.id)
		sims[p].command_attack_move(ids, Vector3(centre.x, 0, centre.y))
	var run_to := func(t: int) -> bool:
		return await until(func():
			for s in sims:
				s._process(SimScript.TICK_TIME)
			return sims.all(func(s): return s.tick >= t or s.out.has(s.local_team)), 90.0)
	var ran: bool = await run_to.call(300)
	check("four games run over the network (ticks %s)" % [sims.map(func(s): return s.tick)], ran)
	var friendly_fire := false
	for u in sims[0].units:
		var target: Dictionary = sims[0].get_entity(u.target)
		if not target.is_empty() and not sims[0].hostile(u.team, target.team):
			friendly_fire = true
	check("nobody targets an ally", not friendly_fire)

	# Player 3 leaves: the others carry on, and player 3 is out everywhere.
	sessions[3].leave()
	sims[3].set_process(false)
	var rest: Array = [sims[0], sims[1], sims[2]]
	var lefts := [0, 0, 0]
	for i in 3:
		sessions[i].player_left.connect(func(_seat): lefts[i] += 1)
	var heard: bool = await until(func(): return lefts == [1, 1, 1])
	check("the others are told someone left", heard)
	var going: bool = await until(func():
		for s in rest:
			s._process(SimScript.TICK_TIME)
		return rest.all(func(s): return s.out.has(3) and s.tick >= 420), 90.0)
	check("...and carry on without them (ticks %s), with them out on every device" % [rest.map(func(s): return s.tick)], going)
	var max_tick: int = rest.map(func(s): return s.tick).max()
	var level: bool = await until(func():
		for s in rest:
			if s.tick < max_tick:
				s._process(SimScript.TICK_TIME)
		return rest.all(func(s): return s.tick == max_tick), 30.0)
	check("the three stay identical", level and rest.all(func(s): return s.state_hash() == rest[0].state_hash()))
	check("...no units or buildings of the one who left", not rest[0].units.any(func(u): return u.team == 3)
			and not rest[0].buildings.any(func(b): return b.team == 3))
	check("fingerprints agreed all along", not flags.has("desync"))
	MatchSetup.players = 2
	MatchSetup.sides = [0, 1]
	MatchSetup.map = "island"
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
