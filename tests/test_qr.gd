extends SceneTree
## "Scan to join": the room shows a QR code of a link to the game with the
## room's code (…?join=1234). The QR maker follows the standard: the right
## size for the text, finder squares in three corners, timing lines, level M
## format bits, and the exact pattern checked against a scanner (OpenCV read
## it back when this was written; the fingerprint keeps it that way).
## Run: godot --headless -s res://tests/test_qr.gd

const QrCode := preload("res://scripts/qr_code.gd")
const StartMenu := preload("res://scripts/start_menu.gd")
const LINK := "https://chaoweis.github.io/warringhands/?join=4821"

var failures := 0


func _initialize() -> void:
	root.size = Vector2i(1600, 900)
	create_timer(60.0).timeout.connect(func(): print("FAIL timed out"); quit(1))
	_run()


func check(label: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func fingerprint(m: Array) -> String:
	var s := ""
	for row in m:
		for dark in row:
			s += "1" if dark else "0"
	return s.md5_text()


func _run() -> void:
	var m: Array = QrCode.encode(LINK)
	check("a join link fits a 33x33 code (version 4)", m.size() == 33 and m.all(func(r): return r.size() == 33))
	var finder := func(x0: int, y0: int) -> bool:
		for dy in 7:
			for dx in 7:
				var ring: int = maxi(absi(dx - 3), absi(dy - 3))
				if m[y0 + dy][x0 + dx] != (ring != 2):
					return false
		return true
	check("finder squares in three corners", finder.call(0, 0) and finder.call(26, 0) and finder.call(0, 26))
	var timing := true
	for i in range(8, 25):
		timing = timing and m[6][i] == (i % 2 == 0) and m[i][6] == (i % 2 == 0)
	check("timing lines", timing)
	# Format bits (top left, read back): level M is 00 after unmasking.
	var bits := 0
	for i in 6:
		bits |= int(m[i][8]) << i
	bits |= int(m[7][8]) << 6
	bits |= int(m[8][8]) << 7
	bits |= int(m[8][7]) << 8
	for i in range(9, 15):
		bits |= int(m[8][14 - i]) << i
	bits ^= 0x5412
	check("format says error correction level M", (bits >> 13) & 3 == 0)
	check("the same pattern a scanner read back (%s)" % fingerprint(m), fingerprint(m) == "06c581dc65308e5fc2b9ab4128a977bf")
	check("short text, smallest code (21x21)", QrCode.encode("HELLO").size() == 21)
	check("longer text, a bigger code with version info", QrCode.encode(LINK + "/" + "x".repeat(60)).size() == 45)
	check("too long for version 10: nothing", QrCode.encode("y".repeat(400)).is_empty())
	var tex: ImageTexture = QrCode.texture(m, 8)
	check("a picture with a white margin, 8 px a square", tex.get_width() == (33 + 8) * 8
			and tex.get_image().get_pixel(4, 4) == Color.WHITE and tex.get_image().get_pixel(33, 33) == Color.BLACK)

	check("the join link is the game's address with the room code",
			StartMenu.join_link("4821") == StartMenu.GAME_URL + "?join=4821")
	# The room shows the QR code for its code.
	var menu: Control = StartMenu.new()
	root.add_child(menu)
	await process_frame
	var s: Node = preload("res://scripts/net/net_session.gd").new()
	menu.add_child(s)
	s.code = "4821"
	s.my_index = 0
	s.lobby_players = [{"team": 1}, {"team": 2}]
	menu._session = s
	menu._show_lobby(s)
	await process_frame
	var shown: Texture2D = menu._lobby_qr.texture
	check("the room shows a QR code beside the code", shown != null and menu._lobby_qr.is_visible_in_tree()
			and shown.get_image().get_data() == tex.get_image().get_data())
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
