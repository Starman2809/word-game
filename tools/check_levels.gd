extends SceneTree
## Проверка целостности уровней: буквы, пересечения, дубли, бонусные слова.
## Запуск: godot --headless --path . --script res://tools/check_levels.gd


func _initialize() -> void:
	_run()


func _char_counts(text: String) -> Dictionary:
	var counts := {}
	for ch in text:
		counts[ch] = int(counts.get(ch, 0)) + 1
	return counts


func _run() -> void:
	var levels: Array = load("res://levels.gd").LEVELS
	var bonus: Dictionary = {}
	if ResourceLoader.exists("res://bonus_words.gd"):
		bonus = load("res://bonus_words.gd").BONUS

	var problems := 0
	var info := 0
	print("Уровней: ", levels.size())

	for index in levels.size():
		var data: Dictionary = levels[index]
		var level_no := index + 1
		var letters: Array = data["letters"]
		var wheel := {}
		for letter in letters:
			wheel[String(letter)] = int(wheel.get(String(letter), 0)) + 1

		var lines: Array[String] = []
		var grid := {}
		var words := {}
		var used_letters := {}

		for word_data in data["words"]:
			var word := String(word_data["w"]).to_lower()
			if words.has(word):
				lines.append("дубль слова «%s»" % word)
				problems += 1
			words[word] = true

			var word_counts := _char_counts(word)
			var missing: Array[String] = []
			for ch in word_counts:
				if int(word_counts[ch]) > int(wheel.get(ch, 0)):
					missing.append(String(ch))
			if not missing.is_empty():
				lines.append("слово «%s»: не хватает букв %s" % [word, ", ".join(missing)])
				problems += 1

			for ch in word:
				used_letters[ch] = true

			var r := int(word_data["r"])
			var c := int(word_data["c"])
			var d := int(word_data["d"])
			if r < 0 or c < 0:
				lines.append("слово «%s» начинается вне сетки (%d,%d)" % [word, r, c])
				problems += 1

			for i in word.length():
				var cell := Vector2i(r + (i if d == 1 else 0), c + (i if d == 0 else 0))
				var letter := word.substr(i, 1)
				if grid.has(cell):
					var prev: Dictionary = grid[cell]
					if prev["letter"] != letter:
						lines.append(
							"конфликт в %s: «%s»/«%s» ставят «%s»/«%s»"
							% [cell, prev["word"], word, prev["letter"], letter]
						)
						problems += 1
				else:
					grid[cell] = {"letter": letter, "word": word}

		for letter in letters:
			if not used_letters.has(String(letter)):
				lines.append("буква «%s» не используется ни в одном слове" % String(letter))
				info += 1

		var level_bonus: Array = bonus.get(level_no, [])
		for raw in level_bonus:
			var bw := String(raw).to_lower()
			if words.has(bw):
				lines.append("бонусное «%s» уже есть в сетке" % bw)
				info += 1
			var bcounts := _char_counts(bw)
			var bmissing: Array[String] = []
			for ch in bcounts:
				if int(bcounts[ch]) > int(wheel.get(ch, 0)):
					bmissing.append(String(ch))
			if not bmissing.is_empty():
				lines.append("бонус «%s»: не хватает букв %s" % [bw, ", ".join(bmissing)])
				problems += 1

		if not lines.is_empty():
			print("Уровень %d (%s):" % [level_no, "".join(letters)])
			for line in lines:
				print("  - ", line)

	print("Готово. Ошибок: ", problems, ", предупреждений: ", info)
	quit()
