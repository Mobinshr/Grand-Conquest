extends RefCounted

signal date_changed(day: int, month: int, year: int)

var day: int = 1
var month: int = 9
var year: int = 1939
var speed: int = 0
var _elapsed: float = 0.0

const SECONDS_PER_GAME_DAY: float = 2.0
const DAYS_PER_MONTH: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]


func set_speed(new_speed: int) -> void:
	speed = clampi(new_speed, 0, 8)
	_elapsed = 0.0


func tick(delta: float) -> void:
	if speed <= 0:
		return

	_elapsed += delta
	var interval := SECONDS_PER_GAME_DAY / float(speed)
	while _elapsed >= interval:
		_elapsed -= interval
		_advance_one_day()


func _advance_one_day() -> void:
	day += 1
	var month_length: int = DAYS_PER_MONTH[month - 1]
	if month == 2 and _is_leap_year(year):
		month_length = 29

	if day > month_length:
		day = 1
		month += 1
		if month > 12:
			month = 1
			year += 1

	date_changed.emit(day, month, year)


func _is_leap_year(value: int) -> bool:
	return (value % 4 == 0 and value % 100 != 0) or value % 400 == 0
