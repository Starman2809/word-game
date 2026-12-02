extends RefCounted
## Скины: фоны и оформление букв. Выбор хранится в сохранении.

const SAVE_PATH := "user://progress.cfg"
const DEFAULT_BG := "sakura"
const DEFAULT_LETTERS := "classic"

const BACKGROUNDS := [
	{"id": "sakura", "name": "Сакура", "kind": "photo"},
	{
		"id": "night",
		"name": "Ночь",
		"kind": "gradient",
		"colors": [Color("050912"), Color("12233f"), Color("0a1426")],
	},
	{
		"id": "sunset",
		"name": "Закат",
		"kind": "gradient",
		"colors": [Color("1a0f26"), Color("5c2440"), Color("c96a45")],
	},
	{
		"id": "forest",
		"name": "Изумруд",
		"kind": "gradient",
		"colors": [Color("04100c"), Color("0f2f24"), Color("2c6b4a")],
	},
	{
		"id": "cosmos",
		"name": "Космос",
		"kind": "gradient",
		"colors": [Color("06030f"), Color("1d1140"), Color("090616")],
	},
]

const LETTER_SKINS := [
	{
		"id": "classic",
		"name": "Классика",
		"circle_bg": Color("1b2438"),
		"circle_edge": Color("31405e"),
		"circle_text": Color("f2f5ff"),
		"cell_bg": Color("151b29"),
		"cell_edge": Color("2c3750"),
		"cell_text": Color("eef2ff"),
		"accent": Color("4d8dff"),
		"solved_bg": Color("1d2942"),
		"solved_edge": Color("3f5f9e"),
	},
	{
		"id": "gold",
		"name": "Золото",
		"circle_bg": Color("2a2113"),
		"circle_edge": Color("8a6a2a"),
		"circle_text": Color("fff1c4"),
		"cell_bg": Color("231c10"),
		"cell_edge": Color("7a5a1e"),
		"cell_text": Color("ffedb0"),
		"accent": Color("f0b429"),
		"solved_bg": Color("3a2c12"),
		"solved_edge": Color("b8860b"),
	},
	{
		"id": "neon",
		"name": "Неон",
		"circle_bg": Color("101a2e"),
		"circle_edge": Color("2de2ff"),
		"circle_text": Color("e8feff"),
		"cell_bg": Color("0c1526"),
		"cell_edge": Color("1f7f9e"),
		"cell_text": Color("d8fbff"),
		"accent": Color("2de2ff"),
		"solved_bg": Color("123348"),
		"solved_edge": Color("2de2ff"),
	},
	{
		"id": "ice",
		"name": "Лёд",
		"circle_bg": Color("16283a"),
		"circle_edge": Color("8fd8ff"),
		"circle_text": Color("f0fbff"),
		"cell_bg": Color("101d2b"),
		"cell_edge": Color("5aa7cc"),
		"cell_text": Color("eaf9ff"),
		"accent": Color("8fd8ff"),
		"solved_bg": Color("1b3a4f"),
		"solved_edge": Color("8fd8ff"),
	},
	{
		"id": "rose",
		"name": "Роза",
		"circle_bg": Color("2a1622"),
		"circle_edge": Color("d96a9a"),
		"circle_text": Color("ffeaf2"),
		"cell_bg": Color("22121c"),
		"cell_edge": Color("a94d74"),
		"cell_text": Color("ffdfe9"),
		"accent": Color("ff7aa8"),
		"solved_bg": Color("3a1c2a"),
		"solved_edge": Color("ff7aa8"),
	},
]


static func load_selection() -> Dictionary:
	var cfg := ConfigFile.new()
	var bg := DEFAULT_BG
	var letters := DEFAULT_LETTERS
	if cfg.load(SAVE_PATH) == OK:
		bg = str(cfg.get_value("game", "bg_skin", DEFAULT_BG))
		letters = str(cfg.get_value("game", "letter_skin", DEFAULT_LETTERS))
	if background(bg).is_empty():
		bg = DEFAULT_BG
	if letter_skin(letters).is_empty():
		letters = DEFAULT_LETTERS
	return {"bg": bg, "letters": letters}


static func save_selection(bg_id: String, letter_id: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("game", "bg_skin", bg_id)
	cfg.set_value("game", "letter_skin", letter_id)
	if cfg.has_section_key("game", "font_skin"):
		cfg.erase_section_key("game", "font_skin")
	cfg.save(SAVE_PATH)


static func background(bg_id: String) -> Dictionary:
	for data in BACKGROUNDS:
		if String(data["id"]) == bg_id:
			return data
	return {}


static func letter_skin(letter_id: String) -> Dictionary:
	for data in LETTER_SKINS:
		if String(data["id"]) == letter_id:
			return data
	return {}


static func is_gradient(bg_id: String) -> bool:
	var data := background(bg_id)
	return not data.is_empty() and String(data.get("kind", "")) == "gradient"


static func make_background(bg_id: String) -> Texture2D:
	var data := background(bg_id)
	if data.is_empty():
		data = background(DEFAULT_BG)

	if String(data.get("kind", "")) == "photo":
		for file_name in ["bg.png", "bg.jpg", "bg.jpeg", "bg.webp"]:
			var path: String = "res://assets/" + file_name
			if ResourceLoader.exists(path):
				return load(path)
		return make_background("night")

	var colors: Array = data["colors"]
	var gradient := Gradient.new()
	gradient.set_color(0, colors[0])
	gradient.set_color(1, colors[-1])
	for i in range(1, colors.size() - 1):
		gradient.add_point(float(i) / float(colors.size() - 1), colors[i])

	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(0.0, 1.0)
	texture.width = 16
	texture.height = 512
	return texture
