extends RefCounted

# The pairing URL is ASCII and bounded. QR version 3-M fits 42 bytes in one
# block, with 26 parity bytes and no interleaving. Mask 0 has format 0x5412.
const SIDE := 29
const QUIET := 4
const SCALE := 8
const DATA_BYTES := 44
const FORMAT := 0x5412
const FREE := 2
# Coefficients after the leading 1 of (x + a^0)...(x + a^25), a = 2.
const GENERATOR := [
	246, 51, 183, 4, 136, 98, 199, 152, 77, 56, 206, 24, 145,
	40, 209, 117, 233, 42, 135, 68, 70, 144, 146, 77, 43, 94
]

static func make(value:String) -> Texture2D:
	var image := raster(value)
	return ImageTexture.create_from_image(image) if image else null

static func raster(value:String) -> Image:
	var bytes := value.to_utf8_buffer()
	if bytes.is_empty() or bytes.size() > DATA_BYTES - 2 or bytes.size() != value.length():
		return null
	var modules := _matrix(_codewords(bytes))
	var width := (SIDE + 2 * QUIET) * SCALE
	var image := Image.create_empty(width, width, false, Image.FORMAT_RGB8)
	image.fill(Color.WHITE)
	for y in SIDE:
		for x in SIDE:
			if modules[y * SIDE + x] == 1:
				image.fill_rect(Rect2i((x + QUIET) * SCALE, (y + QUIET) * SCALE, SCALE, SCALE), Color.BLACK)
	return image

static func _multiply(a:int, b:int) -> int:
	var result := 0
	while b:
		if b & 1:
			result ^= a
		b >>= 1
		a <<= 1
		if a & 0x100:
			a ^= 0x11d
	return result

static func _codewords(bytes:PackedByteArray) -> PackedByteArray:
	# Byte mode (0100), 8-bit count, message, four zero terminator bits.
	var words := PackedByteArray([0x40 | (bytes.size() >> 4)])
	var high := (bytes.size() & 15) << 4
	for byte in bytes:
		words.append(high | (byte >> 4))
		high = (byte & 15) << 4
	words.append(high)
	for i in DATA_BYTES - words.size():
		words.append(0xec if i % 2 == 0 else 0x11)

	var parity := PackedByteArray()
	parity.resize(GENERATOR.size())
	for byte in words:
		var factor := byte ^ parity[0]
		for i in parity.size():
			var shifted := parity[i + 1] if i + 1 < parity.size() else 0
			parity[i] = shifted ^ _multiply(factor, GENERATOR[i])
	words.append_array(parity)
	return words

static func _matrix(words:PackedByteArray) -> PackedByteArray:
	var grid := PackedByteArray()
	grid.resize(SIDE * SIDE)
	grid.fill(FREE)
	# Three finder patterns with white separators, and the alignment target.
	for center in [Vector2i(3, 3), Vector2i(25, 3), Vector2i(3, 25)]:
		for dy in range(-4, 5):
			for dx in range(-4, 5):
				var point:Vector2i = center + Vector2i(dx, dy)
				if point.x >= 0 and point.x < SIDE and point.y >= 0 and point.y < SIDE:
					var ring := maxi(absi(dx), absi(dy))
					grid[point.y * SIDE + point.x] = int(ring != 2 and ring != 4)
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			grid[(22 + dy) * SIDE + 22 + dx] = int(maxi(absi(dx), absi(dy)) != 1)
	for i in range(8, SIDE - 8):
		grid[6 * SIDE + i] = 1 - i % 2
		grid[i * SIDE + 6] = 1 - i % 2

	# Mirror format bits beside the finders, skipping the timing lines.
	var offsets := [0, 1, 2, 3, 4, 5, 7, 8]
	for i in 8:
		grid[offsets[i] * SIDE + 8] = (FORMAT >> i) & 1
		grid[8 * SIDE + SIDE - 1 - i] = (FORMAT >> i) & 1
	for i in 7:
		grid[8 * SIDE + offsets[i]] = (FORMAT >> (14 - i)) & 1
		grid[(SIDE - 1 - i) * SIDE + 8] = (FORMAT >> (14 - i)) & 1
	grid[(SIDE - 8) * SIDE + 8] = 1

	# Data travels in pairs of columns. The final seven bits are padding.
	var index := 0
	var upwards := true
	var right := SIDE - 1
	while right > 0:
		if right == 6:
			right -= 1
		for row in SIDE:
			var y := SIDE - 1 - row if upwards else row
			for x in [right, right - 1]:
				var slot:int = y * SIDE + x
				if grid[slot] != FREE:
					continue
				var bit := 0
				if index < words.size() * 8:
					bit = (words[index >> 3] >> (7 - (index & 7))) & 1
				grid[slot] = bit ^ int((x + y) % 2 == 0)
				index += 1
		upwards = not upwards
		right -= 2
	assert(index == words.size() * 8 + 7)
	return grid
