class_name PortraitGenerator
extends RefCounted
## Builds 48x48 pixel-art portraits from a seed, for staff and for everyone on
## the cork board. Every face is mixed from hand-placed pixel parts (heads,
## eyes, noses, mouths, hair, clothes) kept as little letter pictures in
## content/portraits/parts.json, coloured from content/portraits/colours.json.
## There is no lighting: the shading is drawn into the parts.
##
##   PortraitGenerator.generate(seed, "staff", {"mood": "tired"})
##
## role: "staff" (navy backdrop) or "suspect" (mugshot height chart).
## Traits, all optional (missing ones are picked from the seed):
##   sex "m"/"f", age "young"/"adult"/"old",
##   skin, hair_color, cloth, tie (names from colours.json), eyes (hex iris),
##   hair (short, messy, slick, buzz, bald, afro, cornrows; bob, long, bun,
##   ponytail, braids, afro), facial (none, stubble, beard, goatee, moustache),
##   outfit (shirt_tie, shirt, jacket, hoodie, tee, tracktop, vest),
##   hat (none, beanie, cap), glasses, scar, chain, earring, hoops (bools),
##   initial (a letter A-Z that hangs from the chain, if they wear one),
##   mood (normal, tired, angry, smug), flaws (Array, e.g. ["alcoholic"]),
##   palette (bool, default true: snap to the shared 128-colour palette).
## The same seed and traits always give the same picture.

const S := 48

const PARTS_PATH := "res://content/portraits/parts.json"
const COLOURS_PATH := "res://content/portraits/colours.json"
const NAMES_PATH := "res://content/portraits/names.json"

## Which parts suit whom. Repeat a part to make it more common.
const HEADS := {"m": ["square", "long", "round", "angular", "wide", "narrow"], "f": ["soft", "heart", "narrow"]}
const NOSES := {"m": ["straight", "broad", "hook", "bent", "round"], "f": ["small", "button", "round", "straight"]}
const EYES := {
	"m": {"normal": ["heavy", "narrow", "open", "wide"], "tired": ["tired"], "angry": ["angry"], "smug": ["smug", "narrow"]},
	"f": {"normal": ["lash", "lash", "narrow_f"], "tired": ["tired_f"], "angry": ["angry_f"], "smug": ["narrow_f"]},
}
const MOUTHS := {
	"m": {"normal": ["flat", "thin", "full", "flat"], "tired": ["down", "flat"], "angry": ["down"], "smug": ["smirk"]},
	"f": {"normal": ["lips", "full", "thin_f", "thin_f"], "tired": ["down_f", "thin_f"], "angry": ["down_f", "thin_f"], "smug": ["smirk_f"]},
}
## Hair trait -> the drawn styles it can be.
const HAIR := {
	"short": ["crop", "sweep"], "messy": ["shag"], "slick": ["slick"], "buzz": ["fade"], "bald": [],
	"receding": ["recede"], "afro": ["afro"], "cornrows": ["cornrows"], "bob": ["bob"], "long": ["long"],
	"bun": ["bunback"], "ponytail": ["ponytail"], "braids": ["braids"],
}
const HAIR_POOLS := {
	"m": ["short", "short", "short", "messy", "slick", "buzz", "bald"],
	"m_dark": ["buzz", "buzz", "short", "afro", "cornrows", "bald"],
	"m_old": ["short", "receding", "receding", "slick", "bald"],
	"f": ["bob", "long", "long", "bun", "ponytail"],
	"f_dark": ["braids", "braids", "afro", "bun", "ponytail", "bob"],
}
const BEARDS := {"stubble": "stubble", "beard": "full", "goatee": "goatee", "moustache": "tache"}
## How a witness would put hair and beards into words; the rest isn't worth a mention.
const HAIR_WORDS := {
	"messy": "messy {colour} hair", "slick": "slicked-back {colour} hair", "bald": "a bald head", "receding": "a receding hairline",
	"afro": "an afro", "cornrows": "cornrows", "bob": "a {colour} bob", "long": "long {colour} hair",
	"bun": "{colour} hair in a bun", "ponytail": "a {colour} ponytail", "braids": "braids",
}
const BEARD_WORDS := {"beard": "a full beard", "goatee": "a goatee", "moustache": "a moustache"}
## Hair that hangs behind the neck, and the row it reaches.
const HANGS_TO := {"bob": 28, "long": 36, "braids": 36}
## Hair that covers an ear or both, so hoops and studs are left off.
const COVERS_EARS := ["bob", "long", "braids", "ponytail"]
## Nose and cheek pixels reddened by drink.
const FLUSH: Array[Vector2i] = [Vector2i(23, 24), Vector2i(24, 24), Vector2i(22, 25), Vector2i(23, 25), Vector2i(24, 25),
	Vector2i(25, 25), Vector2i(16, 23), Vector2i(17, 23), Vector2i(18, 23), Vector2i(17, 24), Vector2i(18, 24),
	Vector2i(29, 23), Vector2i(30, 23), Vector2i(29, 24)]

## How often a suspect wears a chain, and a woman suspect whose ears show, hoops. Shirts hide
## chains, so the chain roll is a little over the 20% that ends up wearing one.
const CHAIN_CHANCE := 0.23
const HOOPS_CHANCE := 0.2

const BACKDROPS := {"staff": ["0e142c", "152239"], "suspect": ["2c3241", "333b4d", "4b5263", "848893"]}

static var _parts: Dictionary = {}
static var _colours: Dictionary = {}
static var _names: Dictionary = {}
static var _cache: Dictionary = {}

var _rng := RandomNumberGenerator.new()
var _img: Image
var _traits: Dictionary
var _look: Dictionary             # set by _build, see suspect_look
var _letters: Dictionary = {}     # part letter -> Color


static func generate(seed: int, role: String = "suspect", traits: Dictionary = {}) -> Image:
	return PortraitGenerator.new()._build(seed, role, traits)


## Picture as a texture, cached by seed, role and traits.
static func texture(seed: int, role: String = "suspect", traits: Dictionary = {}) -> ImageTexture:
	var key := "%d|%s|%s" % [seed, role, var_to_str(traits)]
	if not _cache.has(key):
		_cache[key] = ImageTexture.create_from_image(generate(seed, role, traits))
	return _cache[key]


## The traits a person's name settles: their sex, unless the name is unisex or
## empty. Titles are skipped ("Det. Priya Shah"). See names.json.
static func traits_for_name(full_name: String) -> Dictionary:
	var words := Array(full_name.split(" ", false)).filter(func(w: String) -> bool: return not w.ends_with("."))
	if words.is_empty():
		return {}
	if _names.is_empty():
		_names = Content.load_json(NAMES_PATH)
	if words[0] in _names.unisex:
		return {}
	return {"sex": "f" if words[0] in _names.women else "m"}


## Portrait seed for a suspect: stable for the same id.
static func suspect_seed(person_id: String) -> int:
	return abs(hash(person_id)) % 1000000


## What someone would remember of a suspect's face, matching their photo:
## {sex, features [text such as "a red cap", "a scar"]}. Skin is left out.
static func suspect_look(person_id: String, full_name: String) -> Dictionary:
	var maker := PortraitGenerator.new()
	maker._build(suspect_seed(person_id), "suspect", traits_for_name(full_name))
	return maker._look


## The middle of a portrait, for slots smaller than the whole picture.
static func crop(size: int) -> Rect2:
	var spare := float(S - size)
	return Rect2(floorf(spare / 2.0), floorf(minf(spare, spare * 0.4)), size, size)


# ---------------------------------------------------------------- helpers

func _pick(from: Array) -> Variant:
	return from[_rng.randi_range(0, from.size() - 1)]


## The given trait, or `rolled`. Rolling happens either way, so fixing one
## trait leaves the rest of the face alone.
func _trait(key: String, rolled: Variant) -> Variant:
	return _traits.get(key, rolled)


## A named colour set. An unknown name falls back to the first set.
static func _ramp(group: String, name: String) -> Array:
	var sets: Dictionary = _colours[group]
	if not sets.has(name):
		push_warning("Portraits: no %s colour called '%s'" % [group, name])
		name = sets.keys()[0]
	return (sets[name] as Array).map(func(h: String) -> Color: return Color(h))


func _use(letters: String, colours: Array) -> void:
	for i in letters.length():
		_letters[letters[i]] = colours[i]


## Stamps a part on the portrait in the current letter colours.
func _put(kind: String, name: String) -> void:
	var part: Dictionary = _parts[kind][name]
	var rows: Array = part.rows
	for j in rows.size():
		var row: String = rows[j]
		var y := int(part.y) + j
		for i in row.length():
			var x := int(part.x) + i
			if row[i] != "." and _letters.has(row[i]) and x >= 0 and x < S and y >= 0 and y < S:
				_img.set_pixel(x, y, _letters[row[i]])


# ---------------------------------------------------------------- build

func _build(seed: int, role: String, traits: Dictionary) -> Image:
	if _parts.is_empty():
		_parts = Content.load_json(PARTS_PATH)
		_colours = Content.load_json(COLOURS_PATH)
	_traits = traits
	_rng.seed = seed
	_img = Image.create(S, S, false, Image.FORMAT_RGB8)
	var staff := role == "staff"

	# ---------------- who they are
	var sex: String = _trait("sex", _pick(["m", "m", "m", "f"]))
	var woman := sex == "f"
	var age: String = _trait("age", _pick(["young", "adult", "adult", "adult", "old"] if staff else ["young", "young", "young", "adult", "adult", "old"]))
	var mood: String = _trait("mood", "normal")
	var skin_name: String = _trait("skin", _pick(_colours.skin.keys()))
	var dark_skin := skin_name in ["brown", "dark", "deep"]
	var light_skin := skin_name in ["pale", "fair"]
	var hair_name: String = _trait("hair_color", _pick(["grey", "white"] if age == "old" else _colours.hair_for_skin.get(skin_name, ["black"])))
	var pool := sex + ("_dark" if dark_skin else ("_old" if age == "old" and not woman else ""))
	var hair: String = _trait("hair", _pick(HAIR_POOLS[pool]))
	var styles: Array = HAIR.get(hair, [])
	var style: String = "" if styles.is_empty() else _pick(styles)
	var facial: String = _pick(["none", "none", "none", "stubble", "stubble", "beard", "goatee", "moustache"])
	if age == "young" and facial in ["beard", "moustache"]:
		facial = "stubble"
	facial = _trait("facial", "none" if woman else facial)

	# ---------------- what they wear
	var outfit: String = _trait("outfit", _pick(["shirt_tie", "shirt_tie", "jacket", "shirt"] if staff
		else ["hoodie", "hoodie", "tee", "tee", "jacket", "tracktop", "shirt"] + ([] if woman else ["vest", "vest"])))
	var cloth_name: String = _pick(_colours.cloth.keys())
	var suit_name: String = _pick(_colours.suit)
	cloth_name = _trait("cloth", suit_name if outfit == "shirt_tie" else cloth_name)
	var tie_name: String = _trait("tie", _pick(_colours.tie.keys()))
	var hat: String = _pick(["none", "none", "none", "none", "beanie", "cap"])
	hat = _trait("hat", "none" if staff or style in ["afro", "bunback", "shag"] else hat)
	var hat_name: String = _pick(_colours.cloth.keys())
	var glasses: bool = _trait("glasses", _rng.randf() < (0.22 if staff else 0.08))
	var frame: String = _pick(["1a1f28", "969ba8", "60472c"])
	if dark_skin and frame != "969ba8":
		frame = "969ba8"
	var scar: bool = _trait("scar", _rng.randf() < 0.2 and not staff)
	var chain: bool = _trait("chain", _rng.randf() < CHAIN_CHANCE and not staff and outfit != "shirt")
	var earring: bool = _trait("earring", _rng.randf() < (0.4 if woman else 0.1))
	var hoops: bool = _trait("hoops", _rng.randf() < HOOPS_CHANCE and woman and not staff)

	var features := []
	if hat != "none":
		features.append("a %s %s" % [hat_name, hat])
	elif HAIR_WORDS.has(hair):
		features.append(HAIR_WORDS[hair].format({"colour": hair_name}))
	if BEARD_WORDS.has(facial):
		features.append(BEARD_WORDS[facial])
	if glasses:
		features.append("glasses")
	if scar:
		features.append("a scar on the face")
	if chain:
		features.append("a gold chain")
	_look = {"sex": sex, "features": features}

	# ---------------- the face
	var head: String = _pick(HEADS[sex])
	var nose: String = _pick(NOSES[sex])
	var eyes: String = _pick(EYES[sex].get(mood, EYES[sex].normal))
	var mouth: String = _pick(MOUTHS[sex].get(mood, MOUTHS[sex].normal))
	var iris_dark: String = _pick(_colours.eyes.dark)
	var iris_light: String = _pick(_colours.eyes.light)
	var light_eyes := _rng.randf() < (0.6 if light_skin else 0.15) and not dark_skin

	# ---------------- colours
	var skin := _ramp("skin", skin_name)
	var hair_cols := _ramp("hair", hair_name)
	var cloth := _ramp("cloth", cloth_name)
	var red := Color("a02c3c")
	_use("123456", skin)
	_use("cde", cloth)
	_use("wx", [Color("dadce2"), Color("848893")])
	_use("ut", _ramp("tie", tie_name))
	_use("K", [Color("0a0814")])
	_use("W", [Color("d3cbbf")])
	_use("I", [Color(String(_trait("eyes", iris_light if light_eyes else iris_dark)))])
	_use("r", [Color("a76151") if light_skin else Color("6b312c")])
	_use("B", [hair_cols[1] if hair_name in ["grey", "white"] else hair_cols[0]])
	_use("M", [skin[0] if dark_skin else (skin[0] as Color).darkened(0.28)])
	_use("L", [(skin[1] as Color).lerp(red, 0.15)])
	_use("l", [(skin[2] as Color).lerp(red, 0.15)])

	# ---------------- back to front
	_backdrop(role)
	if HANGS_TO.has(style):
		_img.fill_rect(Rect2i(14, 11, 20, HANGS_TO[style] - 11), hair_cols[0])
	_put("neck", sex)
	_put("wear", outfit)
	if chain:
		_use("gh", [Color("c48a1a"), Color("ffcf4a")])
		var initial: String = _trait("initial", "")
		if _parts.letter.has(initial):
			_pendant(initial)
		else:
			_put("acc", "chain")
	if not HANGS_TO.has(style):
		_put("ears", sex)
	_put("head", head)
	_put("nose", nose)
	if facial == "stubble":
		_stubble(skin, hair_cols[1])
	_use("h", [(skin[4] as Color).lerp(red, 0.4)])
	_put("mouth", mouth)
	_use("kmh", hair_cols)
	if BEARDS.has(facial) and facial != "stubble":
		_put("beard", BEARDS[facial])
	_put("eyes", eyes)
	if age == "old":
		_put("acc", "lines")
	if "alcoholic" in _trait("flaws", []):
		for p in FLUSH:
			_img.set_pixelv(p, _img.get_pixelv(p).lerp(Color("c83c3c"), 0.45))
	if scar:
		_put("acc", "scar")
	# earrings go on before the hair, so hair in front of an ear covers them
	var shown_hair := style if hat == "none" or HANGS_TO.has(style) else ""
	if hoops and not shown_hair in COVERS_EARS:
		_use("gh", [Color("c48a1a"), Color("ffcf4a")])
		_put("acc", "hoops")
	elif earring and not shown_hair in COVERS_EARS:
		_use("h", [Color("ffcf4a")])
		_put("acc", "earring")
	_use("kmh", hair_cols)
	if shown_hair != "":
		_put("hair", shown_hair)
	if hat != "none":
		_use("cde", _ramp("cloth", hat_name))
		_put("hat", hat)
	if glasses:
		_use("g", [Color(frame)])
		_put("acc", "glasses")

	if _trait("palette", true):
		GamePalette.snap_image(_img)
	return _img


func _backdrop(role: String) -> void:
	var c: Array = BACKDROPS["staff" if role == "staff" else "suspect"].map(func(h: String) -> Color: return Color(h))
	_img.fill(c[0])
	if role == "staff":
		# a pool of light behind the head
		for y in S:
			for x in S:
				if Vector2((x - 20) / 23.0, (y - 18) / 20.0).length_squared() < 1.0:
					_img.set_pixel(x, y, c[1])
		return
	# the height chart, with a shadowed right and bottom edge
	_img.fill_rect(Rect2i(0, 0, 44, 44), c[1])
	for y in range(3, 44, 8):
		_img.fill_rect(Rect2i(0, y, 44, 1), c[2])
		_img.fill_rect(Rect2i(0, y, 5, 1), c[3])


## Hangs a gold letter from the chain, edged dark so it reads on any cloth.
func _pendant(initial: String) -> void:
	var part: Dictionary = _parts.letter[initial]
	for j in part.rows.size():
		var row: String = part.rows[j]
		for i in row.length():
			if row[i] != ".":
				_img.fill_rect(Rect2i(int(part.x) + i - 1, int(part.y) + j - 1, 3, 3), Color("21120e"))
	_put("acc", "chain_letter")
	_put("letter", initial)


## Takes the jaw one skin tone darker, with a hint of the hair colour.
func _stubble(skin: Array, hair: Color) -> void:
	var part: Dictionary = _parts.beard.stubble
	for j in part.rows.size():
		var row: String = part.rows[j]
		for i in row.length():
			if row[i] != "2":
				continue
			var p := Vector2i(int(part.x) + i, int(part.y) + j)
			var was := _img.get_pixelv(p)
			for tone in range(1, skin.size()):
				if was.is_equal_approx(skin[tone]):
					_img.set_pixelv(p, (skin[maxi(1, tone - 1)] as Color).lerp(hair, 0.18))
					break
