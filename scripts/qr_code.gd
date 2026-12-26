extends RefCounted
## Makes QR codes (for "scan to join" in an online room). Text in byte mode,
## error correction level M (about 15% can be damaged), versions 1 to 10,
## the best of the eight masks. Follows the QR standard (ISO 18004), in the
## manner of Project Nayuki's reference generator.
##
##   var modules: Array = QrCode.encode("https://...")  # rows of bools (true = dark)
##   var tex: ImageTexture = QrCode.texture(modules, 8)  # 8 px a module, white border

const MAX_VERSION := 10
const FORMAT_M := 0  # level M's format bits
# Per version (index 0 unused), for level M.
const ECC_PER_BLOCK := [-1, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26]
const BLOCKS := [-1, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5]


## The QR code for `text` as rows of bools (true = dark), or [] if too long.
static func encode(text: String) -> Array:
	var data: PackedByteArray = text.to_utf8_buffer()
	for version in range(1, MAX_VERSION + 1):
		var capacity: int = _data_codewords(version)
		var count_bits: int = 8 if version < 10 else 16
		var needed: int = 4 + count_bits + data.size() * 8
		if needed <= capacity * 8:
			return _build(version, _codewords(data, version, count_bits, capacity))
	return []


## A picture of the code: `scale` pixels a module, with the white margin
## (four modules) scanners need.
static func texture(modules: Array, scale: int = 8) -> ImageTexture:
	var n: int = modules.size()
	var side: int = (n + 8) * scale
	var img := Image.create(side, side, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE)
	for y in n:
		for x in n:
			if modules[y][x]:
				img.fill_rect(Rect2i((x + 4) * scale, (y + 4) * scale, scale, scale), Color.BLACK)
	return ImageTexture.create_from_image(img)


# --- Data -------------------------------------------------------------------

static func _raw_modules(version: int) -> int:
	var result: int = (16 * version + 128) * version + 64
	if version >= 2:
		var align: int = version / 7 + 2
		result -= (25 * align - 10) * align - 55
		if version >= 7:
			result -= 36
	return result


static func _data_codewords(version: int) -> int:
	return _raw_modules(version) / 8 - ECC_PER_BLOCK[version] * BLOCKS[version]


## Mode, length, the bytes, then padding, then error correction, interleaved.
static func _codewords(data: PackedByteArray, version: int, count_bits: int, capacity: int) -> PackedByteArray:
	var bits: Array = []
	_append_bits(bits, 0x4, 4)  # byte mode
	_append_bits(bits, data.size(), count_bits)
	for b in data:
		_append_bits(bits, b, 8)
	_append_bits(bits, 0, mini(4, capacity * 8 - bits.size()))
	_append_bits(bits, 0, (8 - bits.size() % 8) % 8)
	var pad := 0xEC
	while bits.size() < capacity * 8:
		_append_bits(bits, pad, 8)
		pad = 0x11 if pad == 0xEC else 0xEC
	var bytes := PackedByteArray()
	bytes.resize(capacity)
	for i in bits.size():
		bytes[i >> 3] |= bits[i] << (7 - (i & 7))
	return _add_ecc(bytes, version)


static func _append_bits(bits: Array, value: int, length: int) -> void:
	for i in range(length - 1, -1, -1):
		bits.append((value >> i) & 1)


static func _add_ecc(data: PackedByteArray, version: int) -> PackedByteArray:
	var num_blocks: int = BLOCKS[version]
	var ecc_len: int = ECC_PER_BLOCK[version]
	var raw: int = _raw_modules(version) / 8
	var num_short: int = num_blocks - raw % num_blocks
	var short_len: int = raw / num_blocks
	var divisor: Array = _rs_divisor(ecc_len)
	var blocks: Array = []
	var k := 0
	for i in num_blocks:
		var take: int = short_len - ecc_len + (0 if i < num_short else 1)
		var dat: Array = Array(data.slice(k, k + take))
		k += take
		var ecc: Array = _rs_remainder(dat, divisor)
		if i < num_short:
			dat.append(0)  # (a gap so all blocks line up; skipped below)
		blocks.append(dat + ecc)
	var out := PackedByteArray()
	for i in blocks[0].size():
		for j in blocks.size():
			if i != short_len - ecc_len or j >= num_short:
				out.append(blocks[j][i])
	return out


static func _gf_mul(x: int, y: int) -> int:
	var z := 0
	for i in range(7, -1, -1):
		z = (z << 1) ^ ((z >> 7) * 0x11D)
		z ^= ((y >> i) & 1) * x
	return z


static func _rs_divisor(degree: int) -> Array:
	var result: Array = []
	result.resize(degree)
	result.fill(0)
	result[degree - 1] = 1
	var root := 1
	for i in degree:
		for j in degree:
			result[j] = _gf_mul(result[j], root)
			if j + 1 < degree:
				result[j] ^= result[j + 1]
		root = _gf_mul(root, 0x02)
	return result


static func _rs_remainder(data: Array, divisor: Array) -> Array:
	var result: Array = []
	result.resize(divisor.size())
	result.fill(0)
	for b in data:
		var factor: int = b ^ result.pop_front()
		result.append(0)
		for i in divisor.size():
			result[i] ^= _gf_mul(divisor[i], factor)
	return result


# --- The grid ---------------------------------------------------------------

static func _build(version: int, codewords: PackedByteArray) -> Array:
	var size: int = version * 4 + 17
	var g := {"size": size, "dark": [], "fixed": []}
	for y in size:
		var row_d: Array = []
		var row_f: Array = []
		row_d.resize(size)
		row_d.fill(false)
		row_f.resize(size)
		row_f.fill(false)
		g.dark.append(row_d)
		g.fixed.append(row_f)
	_function_patterns(g, version)
	_place_codewords(g, codewords)
	# Try every mask; keep the one scanners like best (lowest penalty).
	var best := -1
	var best_score := 0
	for mask in 8:
		_apply_mask(g, mask)
		_format_bits(g, mask)
		var score: int = _penalty(g)
		if best < 0 or score < best_score:
			best = mask
			best_score = score
		_apply_mask(g, mask)  # (undo: masking twice cancels out)
	_apply_mask(g, best)
	_format_bits(g, best)
	return g.dark


static func _put(g: Dictionary, x: int, y: int, dark: bool) -> void:
	g.dark[y][x] = dark
	g.fixed[y][x] = true


static func _function_patterns(g: Dictionary, version: int) -> void:
	var size: int = g.size
	for i in size:
		_put(g, 6, i, i % 2 == 0)
		_put(g, i, 6, i % 2 == 0)
	for c in [Vector2i(3, 3), Vector2i(size - 4, 3), Vector2i(3, size - 4)]:
		for dy in range(-4, 5):
			for dx in range(-4, 5):
				var x: int = c.x + dx
				var y: int = c.y + dy
				if x >= 0 and y >= 0 and x < size and y < size:
					var dist: int = maxi(absi(dx), absi(dy))
					_put(g, x, y, dist != 2 and dist != 4)
	var pos: Array = _alignment_positions(version, size)
	var last: int = pos.size() - 1
	for i in pos.size():
		for j in pos.size():
			if (i == 0 and j == 0) or (i == 0 and j == last) or (i == last and j == 0):
				continue
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					_put(g, pos[i] + dx, pos[j] + dy, maxi(absi(dx), absi(dy)) != 1)
	_format_bits(g, 0)  # (reserves the spots)
	if version >= 7:
		var rem: int = version
		for i in 12:
			rem = (rem << 1) ^ ((rem >> 11) * 0x1F25)
		var bits: int = version << 12 | rem
		for i in 18:
			var bit: bool = (bits >> i) & 1 == 1
			var a: int = size - 11 + i % 3
			var b: int = i / 3
			_put(g, a, b, bit)
			_put(g, b, a, bit)


static func _alignment_positions(version: int, size: int) -> Array:
	if version == 1:
		return []
	var count: int = version / 7 + 2
	var step: int = (version * 8 + count * 3 + 5) / (count * 4 - 4) * 2
	var result: Array = [6]
	for i in range(count - 2, -1, -1):
		result.append(size - 7 - i * step)
	return result


static func _format_bits(g: Dictionary, mask: int) -> void:
	var size: int = g.size
	var data: int = FORMAT_M << 3 | mask
	var rem: int = data
	for i in 10:
		rem = (rem << 1) ^ ((rem >> 9) * 0x537)
	var bits: int = (data << 10 | rem) ^ 0x5412
	var bit := func(i: int) -> bool: return (bits >> i) & 1 == 1
	for i in 6:
		_put(g, 8, i, bit.call(i))
	_put(g, 8, 7, bit.call(6))
	_put(g, 8, 8, bit.call(7))
	_put(g, 7, 8, bit.call(8))
	for i in range(9, 15):
		_put(g, 14 - i, 8, bit.call(i))
	for i in 8:
		_put(g, size - 1 - i, 8, bit.call(i))
	for i in range(8, 15):
		_put(g, 8, size - 15 + i, bit.call(i))
	_put(g, 8, size - 8, true)  # always dark


static func _place_codewords(g: Dictionary, data: PackedByteArray) -> void:
	var size: int = g.size
	var i := 0
	var right: int = size - 1
	while right >= 1:
		if right == 6:
			right = 5
		for vert in size:
			for j in 2:
				var x: int = right - j
				var upward: bool = ((right + 1) & 2) == 0
				var y: int = size - 1 - vert if upward else vert
				if not g.fixed[y][x] and i < data.size() * 8:
					g.dark[y][x] = (data[i >> 3] >> (7 - (i & 7))) & 1 == 1
					i += 1
		right -= 2


static func _apply_mask(g: Dictionary, mask: int) -> void:
	var size: int = g.size
	for y in size:
		for x in size:
			if g.fixed[y][x]:
				continue
			var flip: bool
			match mask:
				0: flip = (x + y) % 2 == 0
				1: flip = y % 2 == 0
				2: flip = x % 3 == 0
				3: flip = (x + y) % 3 == 0
				4: flip = (x / 3 + y / 2) % 2 == 0
				5: flip = x * y % 2 + x * y % 3 == 0
				6: flip = (x * y % 2 + x * y % 3) % 2 == 0
				_: flip = ((x + y) % 2 + x * y % 3) % 2 == 0
			if flip:
				g.dark[y][x] = not g.dark[y][x]


## How hard the pattern is to scan (the standard's four rules).
static func _penalty(g: Dictionary) -> int:
	var size: int = g.size
	var d: Array = g.dark
	var score := 0
	var finder_a := [true, false, true, true, true, false, true, false, false, false, false]
	var finder_b := [false, false, false, false, true, false, true, true, true, false, true]
	for pass_rows in [true, false]:
		for a in size:
			var run := 1
			var line: Array = []
			for b in size:
				line.append(d[a][b] if pass_rows else d[b][a])
			for b in range(1, size):
				if line[b] == line[b - 1]:
					run += 1
					if run == 5:
						score += 3
					elif run > 5:
						score += 1
				else:
					run = 1
			for b in size - 10:
				var hit_a := true
				var hit_b := true
				for k in 11:
					hit_a = hit_a and line[b + k] == finder_a[k]
					hit_b = hit_b and line[b + k] == finder_b[k]
				if hit_a or hit_b:
					score += 40
	var darks := 0
	for y in size:
		for x in size:
			if d[y][x]:
				darks += 1
			if x < size - 1 and y < size - 1:
				var c: bool = d[y][x]
				if c == d[y][x + 1] and c == d[y + 1][x] and c == d[y + 1][x + 1]:
					score += 3
	var total: int = size * size
	var k: int = (absi(darks * 20 - total * 10) + total - 1) / total - 1
	score += maxi(0, k) * 10
	return score
