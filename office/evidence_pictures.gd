class_name EvidencePictures
extends RefCounted
## Which picture (assets/evidence/*.png, drawn by tools/art/evidence.py) shows
## a piece of evidence on the cork board and in the case files. Works only from
## what the player knows, and gives nothing extra away: every casing looks the
## same, and a gun's looks come from its id, not from its hidden tags.

const DIR := "res://assets/evidence/%s.png"
const SIZE := Vector2(62, 32)
const GUNS := 5   # gun_1.png to gun_5.png, each with a _drain version
## Evidence kind -> picture. Guns are worked out below. Kinds not listed have
## no picture and stay text.
const BY_KIND := {
	"casing": "casing",
	"prints_on_gun": "prints",
	"prints_on_casing": "prints",
	"buy": "buy",
	"photographed_buy": "sale_photo",
	"stash_traffic": "stash_photo",
	"criminal_meeting": "meet_photo",
	"cash_handover": "cash_photo",
	"camera_footage": "camera",
	"trash_evidence": "trash",
	"drugs_seized": "bricks",
	"arrest": "cuffs",
	"charged": "cuffs",
	"raided": "door",
	"tip": "tip",
	"informant_tip": "tip",
	"witness": "tip",
	"family_word": "tip",
	"ordered_hit": "tip",
	"wire_call": "tip",
}


## The picture for a physical item (knowledge section "items"), or "".
static func for_item(item_id: String, item: Dictionary) -> String:
	var kind := String(item.get("kind", ""))
	if kind != "gun":
		return BY_KIND.get(kind, "")
	var number := item_id.get_slice("_", 1).to_int() % GUNS + 1
	return "gun_%d%s" % [number, "_drain" if from_drain(item) else ""]


## The picture for an evidence entry on a person or place, or "".
static func for_evidence(k: Dictionary, e: Dictionary) -> String:
	var kind := String(e.get("kind", ""))
	if kind != "gun_seized":
		return BY_KIND.get(kind, "")
	# the gun itself is also on file as an item: show that same gun
	var items: Dictionary = k.get("items", {})
	for item_id: String in items:
		var item: Dictionary = items[item_id]
		var holder: Dictionary = k.get("people", {}).get(String(item.get("person", "")), {})
		if item.get("kind", "") == "gun" and item.get("week", 0) == e.get("week", 0) and holder.get("evidence", []).has(e):
			return for_item(item_id, item)
	return ""


## True for something a weapon search pulled out of a drain.
static func from_drain(item: Dictionary) -> bool:
	return String(item.get("source", "")).begins_with("weapon search")


static func texture(picture: String) -> Texture2D:
	return GamePalette.texture(DIR % picture)
