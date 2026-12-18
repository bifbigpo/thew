extends GameModule
## The player's cork board. The people on it come from the knowledge section
## (only what the player knows); this module keeps only what the player did
## with them: where each card is pinned and which strings they tied.
## Change it through BoardCommands.
##
## State section "board":
##   positions  person id -> [x, y], top-left of the card on the board
##   links      [[person id, person id]], each pair sorted, no repeats


func new_game(ctx: GameContext) -> void:
	var s := state(ctx)
	s.positions = {}
	s.links = []
