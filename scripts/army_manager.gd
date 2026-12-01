extends RefCounted

signal armies_changed(armies: Array, selected_id: String)

var armies: Array = []
var selected_id: String = ""


func _init() -> void:
	_load_armies()


func _load_armies() -> void:
	var file := FileAccess.open("res://data/armies.json", FileAccess.READ)
	if file == null:
		push_error("Could not open data/armies.json")
		return

	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_error("Army data JSON is invalid.")
		return

	armies.clear()
	for source in parsed.get("armies", []):
		if not source is Dictionary:
			continue

		var unit: Dictionary = source.duplicate(true)
		var coordinates: Array = unit.get("position", [0, 0])
		if coordinates.size() < 2:
			continue

		unit["position"] = Vector2(float(coordinates[0]), float(coordinates[1]))
		unit["target"] = Vector2.ZERO
		unit["moving"] = false
		unit["speed"] = float(unit.get("speed", 17.0))
		armies.append(unit)

	armies_changed.emit(armies, selected_id)


func select_unit(unit_id: String) -> void:
	for unit in armies:
		if str(unit.get("id", "")) == unit_id:
			selected_id = unit_id
			armies_changed.emit(armies, selected_id)
			return


func clear_selection() -> void:
	if selected_id.is_empty():
		return
	selected_id = ""
	armies_changed.emit(armies, selected_id)


func issue_move(destination: Vector2) -> bool:
	for unit in armies:
		if str(unit.get("id", "")) == selected_id:
			var current: Vector2 = unit.get("position", Vector2.ZERO)
			if current.distance_to(destination) < 2.0:
				return false
			unit["target"] = destination
			unit["moving"] = true
			armies_changed.emit(armies, selected_id)
			return true
	return false


func tick(delta: float) -> void:
	var changed := false

	for unit in armies:
		if not bool(unit.get("moving", false)):
			continue

		var current: Vector2 = unit.get("position", Vector2.ZERO)
		var target: Vector2 = unit.get("target", Vector2.ZERO)
		var step := maxf(float(unit.get("speed", 17.0)), 1.0) * delta

		if current.distance_to(target) <= step:
			unit["position"] = target
			unit["moving"] = false
		else:
			unit["position"] = current.move_toward(target, step)

		changed = true

	if changed:
		armies_changed.emit(armies, selected_id)


func get_selected_unit() -> Dictionary:
	for unit in armies:
		if str(unit.get("id", "")) == selected_id:
			return unit
	return {}
