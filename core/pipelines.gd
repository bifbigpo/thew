class_name Pipelines
extends RefCounted
## Named filter chains. A later feature changes what an existing system produces
## by adding a filter, without editing that system. For example, encryption can
## hide intercept text, and lying informants can falsify intel facts.
##
## A filter is func(value: Variant, context: Dictionary) -> Variant.
## Lower order runs first; equal orders run in the order they were added.

var _filters: Dictionary = {}  # StringName -> Array of {order, seq, owner, filter}
var _seq: int = 0


func add_filter(pipeline: StringName, owner: StringName, filter: Callable, order: int = 0) -> void:
	var list: Array = _filters.get(pipeline, [])
	list.append({"order": order, "seq": _seq, "owner": owner, "filter": filter})
	_seq += 1
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.order < b.order or (a.order == b.order and a.seq < b.seq))
	_filters[pipeline] = list


## Passes value through every filter of the pipeline, in order.
## With no filters the value comes back unchanged.
func run(pipeline: StringName, value: Variant, context: Dictionary = {}) -> Variant:
	for entry: Dictionary in _filters.get(pipeline, []):
		value = entry.filter.call(value, context)
	return value


## The modules that have a filter on this pipeline, in run order.
func owners(pipeline: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for entry: Dictionary in _filters.get(pipeline, []):
		out.append(entry.owner)
	return out
