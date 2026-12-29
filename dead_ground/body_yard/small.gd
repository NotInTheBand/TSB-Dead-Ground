extends RefCounted
## Pictures as the graphics card reads them, made by dev/pictures.gd: an eighth of the memory, and nothing to unpack while loading.
## The model still holds its picture, for whoever makes them anew. dev/lean.py takes that one out of what players download.

const HEAD := "DGS1"
const START := 20		# head, sign, wide, high, what it is


static func name_of(model: String, bumps := false) -> String:
	return model.trim_suffix(".gz").trim_suffix(".glb").trim_suffix(".jpg") + ("_bumps" if bumps else "") + ".dxt.gz"


## So that a new model never wears its old picture.
static func sign_of(model: PackedByteArray) -> int:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(model)
	return h.finish().decode_u32(0)


static func pack(picture: Image, sign: int, bumps := false) -> PackedByteArray:
	picture = picture.duplicate()
	if picture.is_compressed():
		picture.decompress()
	picture.convert(Image.FORMAT_RGB8)
	if bumps and picture.get_width() > 512:		# from above nobody sees finer ones
		picture.resize(picture.get_width() / 2, picture.get_height() / 2, Image.INTERPOLATE_LANCZOS)
	picture.generate_mipmaps(bumps)
	var want := Image.FORMAT_RGTC_RG if bumps else Image.FORMAT_DXT1		# of a bump the shader only needs two sides
	if picture.compress_from_channels(Image.COMPRESS_S3TC, Image.USED_CHANNELS_RG if bumps else Image.USED_CHANNELS_RGB) != OK or picture.get_format() != want:
		return PackedByteArray()
	var out := HEAD.to_ascii_buffer()
	out.resize(START)
	out.encode_u32(4, sign)
	out.encode_u32(8, picture.get_width())
	out.encode_u32(12, picture.get_height())
	out.encode_u32(16, 1 if bumps else 0)
	out.append_array(picture.get_data())
	return out.compress(FileAccess.COMPRESSION_GZIP)


static func sign_in(path: String) -> int:
	var b := _bytes(path)
	return b.decode_u32(4) if b.size() > START else -1


static func _bytes(path: String) -> PackedByteArray:
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	var b := FileAccess.get_file_as_bytes(path).decompress_dynamic(8 << 20, FileAccess.COMPRESSION_GZIP)
	return b if b.size() > START and b.slice(0, 4).get_string_from_ascii() == HEAD else PackedByteArray()


## The small picture that belongs to a model, or null: then the one in the model counts. `model`: its bytes, unpacked.
static func of(path: String, model: PackedByteArray) -> Texture2D:
	var image := image_of(path, model)
	return ImageTexture.create_from_image(image) if image != null else null


## The same without the card, so that another core can do it.
static func image_of(path: String, model: PackedByteArray) -> Image:
	var b := _bytes(path)
	if b.is_empty() or b.decode_u32(4) != sign_of(model):
		return null
	var w := b.decode_u32(8)
	var h := b.decode_u32(12)
	if w < 4 or h < 4 or w > 4096 or h > 4096:
		return null
	var bumps := b.decode_u32(16) == 1
	var long := 0		# as much as a picture of that size has to have, with all its smaller copies
	var x := w
	var y := h
	while true:
		long += ((x + 3) / 4) * ((y + 3) / 4) * (16 if bumps else 8)
		if x == 1 and y == 1:
			break
		x = maxi(x / 2, 1)
		y = maxi(y / 2, 1)
	if b.size() != START + long:
		return null
	var image := Image.create_from_data(w, h, true, Image.FORMAT_RGTC_RG if bumps else Image.FORMAT_DXT1, b.slice(START))
	if image == null or image.is_empty():
		return null
	if not RenderingServer.has_os_feature("rgtc" if bumps else "s3tc") and image.decompress() != OK:		# a card that can't read it
		return null
	return image
