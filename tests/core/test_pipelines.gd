extends TestCase


func test_empty_pipeline_returns_value_unchanged() -> void:
	check_eq(Pipelines.new().run(&"intercept_text", "hello"), "hello", "value")


func test_filters_run_by_order_then_insertion() -> void:
	var p := Pipelines.new()
	p.add_filter(&"t", &"late", func(v, _c): return v + "c", 10)
	p.add_filter(&"t", &"first", func(v, _c): return v + "a", 0)
	p.add_filter(&"t", &"second", func(v, _c): return v + "b", 0)
	check_eq(p.run(&"t", ""), "abc", "result")
	check_eq(p.owners(&"t"), [&"first", &"second", &"late"] as Array[StringName], "owners")


func test_filter_receives_context() -> void:
	var p := Pipelines.new()
	p.add_filter(&"t", &"m", func(v, c): return v * c.factor)
	check_eq(p.run(&"t", 3, {"factor": 2}), 6, "result")
