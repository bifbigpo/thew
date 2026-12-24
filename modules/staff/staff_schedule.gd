class_name StaffSchedule
extends RefCounted
## The weekly schedule, from content/staff/schedule.json. The week is a diary
## of 168 hours, midnight Monday (hour 0) to midnight Sunday. Each officer
## works a shift (officer.shift, "day" or "night") on the work days; every
## action sits on the diary at {day, start} for {hours}. Hours outside the
## shift are overtime, paid at the overtime rate. A job that ends after too
## little sleep in the 24 hours before it is done tired.

const SCHEDULE_PATH := "res://content/staff/schedule.json"
const WEEK_HOURS := 168
const DAY_NAMES: Array[String] = ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Content.load_json(SCHEDULE_PATH)
	return _data


static func shift_id(officer: Dictionary) -> String:
	var id := String(officer.get("shift", data().default_shift))
	return id if data().shifts.has(id) else String(data().default_shift)


static func shift(officer: Dictionary) -> Dictionary:
	return data().shifts[shift_id(officer)]


## Which of the week's 168 hours are on shift. A shift that ends before it
## starts (the night shift) runs past midnight into the next day.
static func shift_hours(officer: Dictionary) -> Array[bool]:
	var out: Array[bool] = []
	out.resize(WEEK_HOURS)
	out.fill(false)
	var s := shift(officer)
	var start := int(s.start)
	var length := (int(s.end) - start + 24) % 24
	for day in data().work_days:
		for h in length:
			var at := int(day) * 24 + start + h
			if at < WEEK_HOURS:
				out[at] = true
	return out


## Hours on shift in a week, the base for the hourly rate.
static func shift_length(officer: Dictionary) -> int:
	return shift_hours(officer).count(true)


## The most hours in a row the officer is on shift.
static func longest_shift(officer: Dictionary) -> int:
	var best := 0
	var run := 0
	for on in shift_hours(officer):
		run = run + 1 if on else 0
		best = maxi(best, run)
	return best


static func start_of(action: Dictionary) -> int:
	return int(action.get("day", 0)) * 24 + int(action.get("start", 0))


static func end_of(action: Dictionary) -> int:
	return start_of(action) + int(action.get("hours", 1))


## Which hours the officer's actions fill, optionally leaving one out.
static func busy_hours(actions: Array, skip: int = -1) -> Array[bool]:
	var out: Array[bool] = []
	out.resize(WEEK_HOURS)
	out.fill(false)
	for i in actions.size():
		if i == skip:
			continue
		for h in range(start_of(actions[i]), mini(end_of(actions[i]), WEEK_HOURS)):
			out[h] = true
	return out


## Why a job of this length can't start here, or "". skip leaves out one of
## the officer's own actions (the one being moved).
static func fits(actions: Array, day: int, start: int, hours: int, skip: int = -1) -> String:
	var at := day * 24 + start
	if day < 0 or day > 6 or start < 0 or start > 23:
		return "That's not in this week."
	if at + hours > WEEK_HOURS:
		return "It would run past the end of the week."
	var busy := busy_hours(actions, skip)
	for h in range(at, at + hours):
		if busy[h]:
			return "The officer is busy then."
	return ""


## The first place a job fits: wholly on shift if it can be, otherwise where
## it overlaps the shift most, earliest first.
static func first_free(officer: Dictionary, actions: Array, hours: int) -> Vector2i:
	var on := shift_hours(officer)
	var busy := busy_hours(actions)
	var best := -1
	var best_on := -1
	for at in range(0, WEEK_HOURS - hours + 1):
		var free := true
		var n := 0
		for h in range(at, at + hours):
			if busy[h]:
				free = false
				break
			if on[h]:
				n += 1
		if not free:
			continue
		if n == hours:
			return Vector2i(at / 24, at % 24)
		if n > best_on:
			best = at
			best_on = n
	return Vector2i(-1, -1) if best < 0 else Vector2i(best / 24, best % 24)


## Overtime hours an action itself takes (hours of it off shift).
static func action_overtime(officer: Dictionary, action: Dictionary) -> int:
	var on := shift_hours(officer)
	var n := 0
	for h in range(start_of(action), mini(end_of(action), WEEK_HOURS)):
		if not on[h]:
			n += 1
	return n


## Free overtime hours a day from personality and flaw (driven: one).
static func free_overtime_per_day(officer: Dictionary) -> int:
	var n := 0
	for t in StaffRules.traits_of(officer):
		n += int(t.get("free_overtime_per_day", 0))
	return n


## Paid overtime hours this week, after any free hours each day.
static func overtime_hours(officer: Dictionary, actions: Array) -> int:
	var on := shift_hours(officer)
	var busy := busy_hours(actions)
	var free := free_overtime_per_day(officer)
	var total := 0
	for day in 7:
		var n := 0
		for h in range(day * 24, day * 24 + 24):
			if busy[h] and not on[h]:
				n += 1
		total += maxi(n - free, 0)
	return total


## Pay for an hour on shift: weekly wage over the hours of the shift.
static func hourly_rate(officer: Dictionary) -> float:
	return float(officer.get("wage", 0)) / maxf(1.0, float(shift_length(officer)))


static func overtime_pay(officer: Dictionary, actions: Array) -> int:
	return roundi(overtime_hours(officer, actions) * hourly_rate(officer) * float(data().overtime_rate))


## The night shift's extra pay for the week.
static func shift_premium(officer: Dictionary) -> int:
	return roundi(float(officer.get("wage", 0)) * float(shift(officer).get("premium", 0.0)))


## Hours worked, on shift or on a job, in the 24 hours before the action ends.
## Shift hours count as work even with nothing planned (paperwork, briefings).
static func hours_awake_before(officer: Dictionary, actions: Array, action: Dictionary) -> int:
	var on := shift_hours(officer)
	var busy := busy_hours(actions)
	var n := 0
	for h in range(maxi(end_of(action) - 24, 0), mini(end_of(action), WEEK_HOURS)):
		if on[h] or busy[h]:
			n += 1
	return n


static func is_tired(officer: Dictionary, actions: Array, action: Dictionary) -> bool:
	return hours_awake_before(officer, actions, action) > 24 - int(data().sleep_hours)


## How well a tired officer works: 1.0, or the tired effect (better with coffee).
static func effectiveness(officer: Dictionary, actions: Array, action: Dictionary, coffee: bool) -> float:
	if not is_tired(officer, actions, action):
		return 1.0
	return float(data().tired_effect_coffee if coffee else data().tired_effect)


## "TUE 20:00-06:00" for an action.
static func when_label(action: Dictionary) -> String:
	var s := start_of(action)
	var e := end_of(action)
	return "%s %02d:00-%02d:00" % [DAY_NAMES[s / 24], s % 24, e % 24]
