class_name EventBus
extends RefCounted
## Modules talk to each other only through events.
## Publishing an event that nobody listens to is harmless, so a module can be
## switched off without breaking the modules that used to hear from it.

var _listeners: Dictionary = {}  # StringName -> Array[Callable]


func subscribe(event: StringName, listener: Callable) -> void:
	if not _listeners.has(event):
		_listeners[event] = []
	_listeners[event].append(listener)


func unsubscribe(event: StringName, listener: Callable) -> void:
	if _listeners.has(event):
		_listeners[event].erase(listener)


## Calls every listener with the payload. Listeners take one Dictionary argument.
func publish(event: StringName, payload: Dictionary = {}) -> void:
	for listener: Callable in _listeners.get(event, []).duplicate():
		listener.call(payload)
