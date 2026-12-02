extends Node
## Системные локальные уведомления Android.

const SAVE_PATH := "user://progress.cfg"
const CHANNEL_ID := "game_reminders"
const ENERGY_NOTIFICATION_ID := 1001
const WHEEL_NOTIFICATION_ID := 1002

var scheduler: NotificationScheduler = null
var configured := false


func _ready() -> void:
	if OS.get_name() != "Android":
		return

	scheduler = NotificationScheduler.new()
	add_child(scheduler)
	scheduler.initialize()
	scheduler.post_notifications_permission_granted.connect(_on_permission_result)
	scheduler.post_notifications_permission_denied.connect(_on_permission_denied)

	if scheduler.has_post_notifications_permission():
		_setup()
	else:
		scheduler.request_post_notifications_permission()

	Energy.changed.connect(_refresh_energy)


func _on_permission_result(_permission_name: String) -> void:
	_setup()


func _on_permission_denied(_permission_name: String) -> void:
	pass


func _setup() -> void:
	if configured or scheduler == null:
		return
	configured = true

	var channel := NotificationChannel.new()
	channel.set_id(CHANNEL_ID)
	channel.set_name("Напоминания")
	channel.set_description("Энергия и колесо фортуны")
	channel.set_importance(NotificationChannel.Importance.DEFAULT)
	channel.set_badge_enabled(true)
	scheduler.create_notification_channel(channel)

	_refresh_energy()
	refresh_wheel()


func _refresh_energy() -> void:
	if not configured:
		return
	var delay := Energy.seconds_to_full()
	if delay <= 0:
		scheduler.cancel(ENERGY_NOTIFICATION_ID)
		return
	_schedule(
		ENERGY_NOTIFICATION_ID,
		"Энергия восстановлена",
		"Запас энергии снова полон — можно играть!",
		delay
	)


func refresh_wheel() -> void:
	if not configured:
		return

	var cfg := ConfigFile.new()
	var spun_today := false
	if cfg.load(SAVE_PATH) == OK:
		spun_today = (
			str(cfg.get_value("game", "wheel_date", "")) == Time.get_date_string_from_system()
		)

	if not spun_today:
		scheduler.cancel(WHEEL_NOTIFICATION_ID)
		return

	_schedule(
		WHEEL_NOTIFICATION_ID,
		"Колесо фортуны доступно",
		"Новый спин уже ждёт вас!",
		_seconds_until_midnight()
	)


func _schedule(notification_id: int, title: String, content: String, delay: int) -> void:
	var data := NotificationData.new()
	data.set_id(notification_id)
	data.set_channel_id(CHANNEL_ID)
	data.set_title(title)
	data.set_content(content)
	data.set_small_icon_name(NotificationScheduler.DEFAULT_ICON_NAME)
	data.set_delay(delay)
	scheduler.schedule(data)


func _seconds_until_midnight() -> int:
	var now := Time.get_datetime_dict_from_system()
	var seconds := int(now["hour"]) * 3600 + int(now["minute"]) * 60 + int(now["second"])
	return maxi(1, 86400 - seconds)
