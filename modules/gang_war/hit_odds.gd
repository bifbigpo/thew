class_name HitOdds
extends RefCounted
## The chance a gang at war orders a hit this week (Liam, 2026-12-20).
## rules: setup.json "hits". gang: the city_sim gang (aggression, recklessness).
## pressure: {shot_at, own_murders, arrests, cautious} from GangWar.


static func chance(rules: Dictionary, gang: Dictionary, pressure: Dictionary) -> float:
	var p := float(rules.get("base_chance", 0.1))
	p *= 1.0 + float(gang.get("aggression", 0.0)) + float(gang.get("recklessness", 0.0)) * 0.5
	if pressure.get("shot_at", false):
		p += float(rules.get("retaliation_bonus", 0.0))
	p *= pow(float(rules.get("murder_lay_low", 1.0)), int(pressure.get("own_murders", 0)))
	p *= pow(float(rules.get("arrest_lay_low", 1.0)), int(pressure.get("arrests", 0)))
	if pressure.get("cautious", false):
		p *= float(rules.get("raid_lay_low", 1.0))
	return clampf(p, 0.0, 1.0)
