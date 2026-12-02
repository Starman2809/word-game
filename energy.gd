extends Node
## Энергия: тратится на запуск уровня, восстанавливается со временем.

signal changed

const SAVE_PATH := "user://progress.cfg"
const MAX_ENERGY := 5
const REFILL_SECONDS := 600

var energy := MAX_ENERGY
var refill_at := 0

var _tick := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load()
	_apply_regen()


func _process(delta: float) -> void:
	_tick += delta
	if _tick < 1.0:
		return
	_tick = 0.0
	_apply_regen()


func can_play() -> bool:
	_apply_regen()
	return energy > 0


func is_full() -> bool:
	_apply_regen()
	return energy >= MAX_ENERGY


func seconds_to_next() -> int:
	_apply_regen()
	if energy >= MAX_ENERGY:
		return 0
	return maxi(0, refill_at - int(Time.get_unix_time_from_system()))


func seconds_to_full() -> int:
	_apply_regen()
	if energy >= MAX_ENERGY:
		return 0
	var now := int(Time.get_unix_time_from_system())
	return maxi(
		0, (MAX_ENERGY - energy - 1) * REFILL_SECONDS + (refill_at - now)
	)


func wait_text() -> String:
	var seconds := seconds_to_next()
	if seconds <= 0:
		return "энергия полная"
	return "%d:%02d" % [seconds / 60, seconds % 60]


func spend(amount := 1) -> bool:
	_apply_regen()
	if energy < amount:
		return false
	var was_full := energy >= MAX_ENERGY
	energy -= amount
	if was_full:
		refill_at = int(Time.get_unix_time_from_system()) + REFILL_SECONDS
	_save()
	changed.emit()
	return true


func add(amount: int) -> void:
	_apply_regen()
	energy = mini(MAX_ENERGY, energy + amount)
	if energy >= MAX_ENERGY:
		refill_at = 0
	elif refill_at <= 0:
		refill_at = int(Time.get_unix_time_from_system()) + REFILL_SECONDS
	_save()
	changed.emit()


func reset() -> void:
	energy = MAX_ENERGY
	refill_at = 0
	_save()
	changed.emit()


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	energy = clampi(int(cfg.get_value("game", "energy", MAX_ENERGY)), 0, MAX_ENERGY)
	refill_at = int(cfg.get_value("game", "energy_refill_at", 0))


func _apply_regen() -> void:
	var now := int(Time.get_unix_time_from_system())
	var changed_local := false

	if energy >= MAX_ENERGY:
		if refill_at != 0:
			refill_at = 0
			changed_local = true
	elif refill_at <= 0:
		refill_at = now + REFILL_SECONDS
		changed_local = true
	else:
		while energy < MAX_ENERGY and now >= refill_at:
			energy += 1
			refill_at += REFILL_SECONDS
			changed_local = true
		if energy >= MAX_ENERGY:
			refill_at = 0

	if changed_local:
		_save()
		changed.emit()


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("game", "energy", energy)
	cfg.set_value("game", "energy_refill_at", refill_at)
	cfg.save(SAVE_PATH)
