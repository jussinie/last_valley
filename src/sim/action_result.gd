class_name ActionResult
extends RefCounted

var ok: bool = false
var reason: String = ""
var events: Array[Dictionary] = []


func _init(p_ok: bool = false, p_reason: String = "", p_events: Array[Dictionary] = []) -> void:
	ok = p_ok
	reason = p_reason
	events = p_events


static func succeed(p_events: Array[Dictionary] = []) -> ActionResult:
	return ActionResult.new(true, "", p_events)


static func fail(p_reason: String) -> ActionResult:
	return ActionResult.new(false, p_reason, [])
