extends GameModule
## The unit's money. Any module spends by publishing
##   money_spent {amount, reason}
## and the budget records it. Weekly funds arrive at the end of each week,
## passed through the "weekly_funds" pipeline (value: the amount) so other
## modules, such as command, can raise or cut them.
## Switched off, nothing costs money.
##
## State section "budget":
##   balance  current money
##   ledger   [{week, amount, reason}], spending negative, funds positive

const BUDGET_PATH := "res://content/budget/budget.json"

var _config: Dictionary = {}


func register(ctx: GameContext) -> void:
	_config = Content.load_json(BUDGET_PATH)
	ctx.bus.subscribe(&"money_spent", func(p: Dictionary): _record(ctx, -int(p.amount), p.reason))
	ctx.turns.add_handler(TurnRunner.WEEK_REPORT, id, func(c: GameContext):
		_record(c, int(c.pipelines.run(&"weekly_funds", int(_config.weekly_funds), {})), "weekly funds"))


func new_game(ctx: GameContext) -> void:
	var s := state(ctx)
	s.balance = int(_config.starting_balance)
	s.ledger = []


func _record(ctx: GameContext, amount: int, reason: String) -> void:
	var s := state(ctx)
	s.balance += amount
	s.ledger.append({"week": ctx.state.week, "amount": amount, "reason": reason})
	ctx.bus.publish(&"budget_changed", {"balance": s.balance})
