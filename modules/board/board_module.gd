extends GameModule
## The player's cork board. The people and evidence on it come from the
## knowledge section (only what the player knows); this module keeps only what
## the player did with them: who they put in which org-chart slot, where loose
## cards sit, and which strings tie a person to evidence. Change it through
## BoardCommands; the chart's slots are laid out by BoardChart. The one thing
## that moves by itself: when an officer confirms someone's role
## (role_confirmed {person, role}), they go into a slot for it.
##
## State section "board":
##   slots      slot id -> person id
##   positions  card id -> [x, y], top-left on the board canvas, for cards
##              not in a slot (people and items alike)
##   links      [[a, b]] sorted pairs: a person and an item (evidence, place
##              or crime card id)


func register(ctx: GameContext) -> void:
	ctx.bus.subscribe(&"role_confirmed", func(p: Dictionary): BoardCommands.place_role(ctx, p.person, p.role))


func new_game(ctx: GameContext) -> void:
	var s := state(ctx)
	s.slots = {}
	s.positions = {}
	s.links = []
