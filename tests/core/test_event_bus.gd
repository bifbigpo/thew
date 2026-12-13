extends TestCase

var _heard: Array = []


func _listen(payload: Dictionary) -> void:
	_heard.append(payload)


func test_listener_hears_published_event() -> void:
	var bus := EventBus.new()
	bus.subscribe(&"arrest_made", _listen)
	bus.publish(&"arrest_made", {"who": "x"})
	check_eq(_heard, [{"who": "x"}], "payloads heard")


func test_unsubscribed_listener_hears_nothing() -> void:
	var bus := EventBus.new()
	bus.subscribe(&"arrest_made", _listen)
	bus.unsubscribe(&"arrest_made", _listen)
	bus.publish(&"arrest_made")
	check_eq(_heard.size(), 0, "events heard")


func test_event_with_no_listeners_is_harmless() -> void:
	EventBus.new().publish(&"nobody_listens", {"a": 1})
	check(true, "")
