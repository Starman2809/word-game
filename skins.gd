extends RefCounted
## Скины: фоны и шрифты букв. Выбор хранится в сохранении.

const SAVE_PATH := "user://progress.cfg"
const DEFAULT_BG := "sakura"
const DEFAULT_FONT := "default"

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

const FONTS := [
	{"id": "default", "name": "Классика", "path": ""},
	{"id": "rubik", "name": "Рубленый", "path": "res://assets/fonts/Rubik.ttf"},
	{"id": "caveat", "name": "Рукописный", "path": "res://assets/fonts/Caveat.ttf"},
	{"id": "russo", "name": "Плакатный", "path": "res://assets/fonts/RussoOne.ttf"},
	{
		"id": "playfair",
		"name": "Книжный",
		"path": "res://assets/fonts/PlayfairDisplay.ttf",
	},
]


static func load_selection() -> Dictionary:
	var cfg := ConfigFile.new()
	var bg := DEFAULT_BG
	var font_id := DEFAULT_FONT
	if cfg.load(SAVE_PATH) == OK:
		bg = str(cfg.get_value("game", "bg_skin", DEFAULT_BG))
		font_id = str(cfg.get_value("game", "font_skin", DEFAULT_FONT))
	if background(bg).is_empty():
		bg = DEFAULT_BG
	if font_data(font_id).is_empty():
		font_id = DEFAULT_FONT
	return {"bg": bg, "font": font_id}


static func save_selection(bg_id: String, font_id: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("game", "bg_skin", bg_id)
	cfg.set_value("game", "font_skin", font_id)
	cfg.save(SAVE_PATH)


static func background(bg_id: String) -> Dictionary:
	for data in BACKGROUNDS:
		if String(data["id"]) == bg_id:
			return data
	return {}


static func font_data(font_id: String) -> Dictionary:
	for data in FONTS:
		if String(data["id"]) == font_id:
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


static func font_for(font_id: String) -> Font:
	var data := font_data(font_id)
	if data.is_empty() or String(data["path"]) == "":
		return ThemeDB.fallback_font
	var resource: Resource = load(String(data["path"]))
	if resource is Font:
		return resource
	return ThemeDB.fallback_font
