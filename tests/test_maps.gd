extends SceneTree
## Every map is playable: both HQs on open ground with room to build, the
## armies start on land, the HQs can reach each other on foot, and every
## resource spot can be reached from home. (Mirrored: fair by construction.)
## Big Island is checked for every room size (2 to 6 players): every HQ
## and army, and each player gets the same resources near home.
## Run: godot --headless -s res://tests/test_maps.gd

const Field := preload("res://scripts/field.gd")
const SimScript := preload("res://scripts/sim/sim.gd")
const Maps := preload("res://scripts/maps.gd")
const MatchSetup := preload("res://scripts/match_setup.gd")

var failures := 0


func _initialize() -> void:
	create_timer(120.0).timeout.connect(func(): print("FAIL timed out"); quit(1))
	_run()


func check(label: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _run() -> void:
	await process_frame
	var dump := {}
	check("there are at least 3 maps", Maps.ORDER.size() >= 3)
	var configs: Array = []
	for id in Maps.ORDER:
		if id != "big":
			configs.append([id, 2])
	for n in range(2, Maps.MAX_PLAYERS + 1):
		configs.append(["big", n])
	for config in configs:
		var id: String = config[0]
		var players: int = config[1]
		MatchSetup.players = players
		var field: Node3D = Field.new()
		field.map_id = id
		field.build()
		var sim: Node = SimScript.new()
		sim.field = field
		var sides: Array = []
		for p in players:
			sides.append(p)
		sim.setup_players(players, sides)
		sim._spawn_armies()
		sim._spawn_bases()
		var name: String = Maps.get_map(id, players).name + (" (%d players)" % players if id == "big" else "")
		var grid = sim.nav()
		var hqs: Array = []
		for p in players:
			hqs.append(sim.hq_of(p))
		check("%s: an HQ for every player" % name, hqs.all(func(h): return not h.is_empty()))
		# Fair: each player has the same resources near home (same counts
		# of each within reach of their HQ).
		var near_counts: Array = []
		for hq in hqs:
			var counts := [0, 0, 0]
			for n in sim.nodes:
				if not n.tree and sim._dist2(n, hq) <= 18000 * 18000:
					counts[n.res] += 1
			near_counts.append(counts)
		check("%s: everyone has the same resources near home %s" % [name, near_counts[0]],
				near_counts.all(func(c): return c == near_counts[0]) and (id != "big" or near_counts[0].all(func(k): return k >= 1)))
		# HQs: on open ground.
		var hq_ok := true
		for hq in hqs:
			var c := Vector2(hq.x, hq.z) / 100.0
			for k in 12:
				hq_ok = hq_ok and field.is_walkable(c + Vector2.from_angle(k * TAU / 12) * 10.0)
		check("%s: both HQs stand on open ground" % name, hq_ok)
		# Armies: on land, not in anything.
		var army_ok := true
		for u in sim.units:
			army_ok = army_ok and grid.is_walkable_cell(grid.cell_of(u.x, u.z))
		check("%s: every hand starts on open ground (%d)" % [name, sim.units.size()], army_ok and sim.units.size() > 0)
		# Every HQ can reach every other.
		var a: Dictionary = hqs[0]
		var b: Dictionary = hqs[1]
		var routes_ok := true
		for i in hqs.size():
			for j in range(i + 1, hqs.size()):
				var from: Vector2i = _door(sim, grid, hqs[i])
				var to: Vector2i = _door(sim, grid, hqs[j])
				routes_ok = routes_ok and not grid.find_route(from.x, from.y, to.x, to.y).is_empty()
		check("%s: there's a way on foot between every two HQs" % name, routes_ok)
		# Every resource spot reachable from the nearest HQ.
		var unreachable: Array = []
		for n in sim.nodes:
			if n.tree:
				continue
			var home: Dictionary = hqs[0]
			for hq in hqs:
				if sim._dist2(n, hq) < sim._dist2(n, home):
					home = hq
			var near: Vector2i = grid.nearest_walkable(grid.cell_of(n.x, n.z))
			var centre: Vector2i = grid.cell_centre(near)
			var door: Vector2i = _door(sim, grid, home)
			var path: Array = grid.find_route(door.x, door.y, centre.x, centre.y)
			if path.is_empty() or Vector2(centre).distance_to(Vector2(n.x, n.z)) > n.radius + 1200:
				unreachable.append(n.res)
		check("%s: every resource spot can be reached (%d spots)" % [name, sim.nodes.filter(func(n): return not n.tree).size()],
				unreachable.is_empty())
		# Each side has every resource.
		var has_all := true
		for res in 3:
			has_all = has_all and sim.nodes.any(func(n): return n.res == res)
		check("%s: stone, wood and metal all on the map" % name, has_all)
		# Room for a factory near each HQ.
		var room := true
		for team in players:
			var hq: Dictionary = hqs[team]
			var found := false
			for ring in [26.0, 36.0, 46.0]:
				for k in 16:
					var p: Vector2 = Vector2(hq.x, hq.z) / 100.0 + Vector2.from_angle(k * TAU / 16) * ring
					found = found or sim.can_place("quarry", p, team)
			room = room and found
		check("%s: room to build next to each HQ" % name, room)
		# Plateaus: walkable on top, reached by ramps, cliff edge blocked.
		var tops_ok := true
		var cliff_ok := true
		var ramps_ok: bool = field.ramps.size() >= 1 and field.climbable.size() >= 1
		for i in field.plateaus.size():
			if not field.climbable.has(i):
				# Scenery: no way up.
				var mid: Vector2 = field._poly_center(field.plateaus[i])
				ramps_ok = ramps_ok and not field.is_walkable(mid)
				continue
			var poly: PackedVector2Array = field.plateaus[i]
			var want: float = field.plateau_info[i].height
			# An open spot on this top (not under a tree or a higher tier).
			var c: Vector2 = field._poly_center(poly)
			var spot := Vector2.INF
			for ring in range(0, 40, 3):
				for k in 12:
					var q: Vector2 = c + Vector2.from_angle(k * TAU / 12) * ring
					if spot == Vector2.INF and field.is_walkable(q) and is_equal_approx(field.height_at(q), want) \
							and not field.is_slope_or_edge(q):
						spot = q
			var home: Dictionary = hqs[0]
			for hq in hqs:
				if Vector2(hq.x, hq.z).distance_to(c * 100) < Vector2(home.x, home.z).distance_to(c * 100):
					home = hq
			var door: Vector2i = _door(sim, grid, home)
			var up: Array = [] if spot == Vector2.INF else grid.find_route(door.x, door.y, roundi(spot.x * 100), roundi(spot.y * 100))
			if up.is_empty():
				print("  no way up: plateau %d (level %d) at %s" % [i, field.plateau_info[i].level, c])
			tops_ok = tops_ok and not up.is_empty()
			# Round the cliff (away from the hillsides): blocked.
			for k in 32:
				var dir: Vector2 = Vector2.from_angle(k * TAU / 32)
				var edge: Vector2 = field._edge_point(poly, dir)
				if field._gentleness(edge + dir) <= 0.0:
					cliff_ok = cliff_ok and not field.is_walkable(edge)
		# Every hillside's foot lands on open ground at its base level, and
		# the middle of every hillside can be walked.
		var feet_ok := true
		for h in field.ramps:
			for arc in h.arcs:
				var foot: Vector2 = field.hillside_foot(h, arc)
				var dir := Vector2.from_angle(arc[0])
				var mid: Vector2 = field._edge_point(h.poly, dir) + dir * h.width * 0.4
				var ok: bool = is_equal_approx(field.height_at(foot), h.base) and not field.is_slope_or_edge(foot) \
						and field.on_slope(mid)
				if not ok:
					print("  hillside foot off its level at %s (height %.1f, wants %.1f; middle walkable %s)" % [foot, field.height_at(foot), h.base, field.on_slope(mid)])
				feet_ok = feet_ok and ok
		check("%s: every hillside reaches open ground at its foot, and can be walked" % name, feet_ok)
		check("%s: the plateaus with ramps (%d of %d) can be walked up to" % [name, field.climbable.size(), field.plateaus.size()], tops_ok)
		check("%s: ...only by their ramps (%d); other cliffs and plateaus are blocked" % [name, field.ramps.size()], ramps_ok and cliff_ok)
		# Building: not on a hillside; fine on a big enough flat top.
		var no_ramp := true
		for h in field.ramps:
			for arc in h.arcs:
				var dir := Vector2.from_angle(arc[0])
				no_ramp = no_ramp and not sim.can_place("quarry", field._edge_point(h.poly, dir) + dir * h.width * 0.5)
		check("%s: nothing can be built on a hillside" % name, no_ramp)
		dump[id + ("" if id != "big" else str(players))] = {
			"coast": Array(field.coastline).map(func(p): return [p.x, p.y]),
			"lakes": field.lakes.map(func(poly): return Array(poly).map(func(p): return [p.x, p.y])),
			"plateaus": field.plateaus.map(func(poly): return Array(poly).map(func(p): return [p.x, p.y])),
			"trees": field.forests.reduce(func(acc, f): return acc + f.trees.map(func(t): return [t.x, t.y]), []),
			"nodes": sim.nodes.filter(func(n): return not n.tree).map(func(n): return [n.res, n.x / 100.0, n.z / 100.0]),
			"hqs": hqs.map(func(h): return [h.x / 100.0, h.z / 100.0]),
			"units": sim.units.map(func(u): return [u.team, u.x / 100.0, u.z / 100.0]),
		}
		sim.free()
		field.free()
	var path: String = OS.get_environment("MAP_DUMP")
	if path != "":
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(dump))
	MatchSetup.players = 2
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)


## Open ground just outside an HQ, on the side facing the island centre.
func _door(sim: Node, grid, hq: Dictionary) -> Vector2i:
	var c: Vector2i = sim.centre_point()
	var dir := Vector2(c.x - hq.x, c.y - hq.z).normalized()
	var p := Vector2(hq.x, hq.z) + dir * 1600.0
	return grid.cell_centre(grid.nearest_walkable(grid.cell_of(roundi(p.x), roundi(p.y))))
