extends SceneTree

const PairQR = preload("res://scripts/pair_qr.gd")
# Independent known answers from qrcode-terminal, version 3-M, byte mode,
# mask 0. Digests cover 841 row-major ASCII digits (1 for black).
const CASES := {
	"http://192.168.100.125:17889/#A9814BC9D0": "06d2e4b92219f1ea1aebfb9a76fdc6204a006217573e0a4d235c071524d7a333",
	"http://10.0.0.1:8080/#1234567890": "26b261a4fd72ffb5f6acfee8d595a7e84dbc3c656fb18172f1fdc618a359689a",
	"http://192.168.111.111:65535/#ABCDEF0123": "db5e010c21e3d448716b2a1d922288f62db5d96ac41894717a4ccf175f97d781",
	"XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX": "d55a339b261184984c88098e4ac90ca9c1204d53166ddb2879c7d7934051e8a5"
}

func _initialize():
	for value in CASES:
		var image := PairQR.raster(value)
		assert(image.get_size() == Vector2i(296, 296))
		var digits := ""
		for y in range(-4, 33):
			for x in range(-4, 33):
				var pixel := image.get_pixel((x + 4) * 8 + 4, (y + 4) * 8 + 4)
				if x < 0 or x >= 29 or y < 0 or y >= 29:
					assert(pixel == Color.WHITE)
				else:
					digits += "1" if pixel == Color.BLACK else "0"
		assert(digits.sha256_text() == CASES[value])
		assert(read_payload(digits) == value)
	assert(PairQR.make("http://10.0.0.1:8080/#1234567890") != null)
	assert(PairQR.make("X".repeat(43)) == null)
	assert(PairQR.make("配对") == null)
	assert(PairQR.make("") == null)
	print("PASS pairing QR, 4 independent matrix matches, payload readback, quiet zone and length limits")
	print("NOVA_TEST_DONE pair_qr")
	quit()

# Read a clean, upright 3-M sample without using any encoder internals.
func read_payload(digits:String) -> String:
	var bits := ""
	for pair in 14:
		for step in 29:
			var y := 28 - step if pair % 2 == 0 else step
			for side in 2:
				var x := 28 - pair * 2 - side - int(pair >= 11)
				if x == 6 or y == 6 or (x <= 8 and (y <= 8 or y >= 21)) or (x >= 21 and y <= 8):
					continue
				if x >= 20 and x <= 24 and y >= 20 and y <= 24:
					continue
				var black := digits[y * 29 + x] == "1"
				bits += "1" if black != ((x + y) % 2 == 0) else "0"
	assert(bits.length() == 567 and bits.begins_with("0100"))
	var count := bits.substr(4, 8).bin_to_int()
	var text := ""
	for i in count:
		text += String.chr(bits.substr(12 + i * 8, 8).bin_to_int())
	return text
