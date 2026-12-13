extends TestCase


func _draw(rng: RandomNumberGenerator, n: int) -> Array:
	var out := []
	for i in n:
		out.append(rng.randi())
	return out


func test_same_seed_gives_same_numbers() -> void:
	check_eq(_draw(GameRng.new(42).stream(&"city_sim"), 5), _draw(GameRng.new(42).stream(&"city_sim"), 5), "draws")


func test_streams_do_not_depend_on_other_modules() -> void:
	var a := GameRng.new(42)
	var b := GameRng.new(42)
	_draw(b.stream(&"wiretap"), 10)  # another module drawing first must not matter
	check_eq(_draw(a.stream(&"city_sim"), 5), _draw(b.stream(&"city_sim"), 5), "draws")


func test_saved_streams_continue_where_they_left_off() -> void:
	var a := GameRng.new(7)
	_draw(a.stream(&"jobs"), 3)
	var b := GameRng.new()
	b.load_dict(a.to_dict())
	check_eq(_draw(b.stream(&"jobs"), 5), _draw(a.stream(&"jobs"), 5), "draws after load")
