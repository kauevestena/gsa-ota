extends RefCounted
## Original F18 domain transition. Catalog/UI never calls this.
## A future engine adapter is responsible for authentic pickup eligibility and persistence.

const ENTRIES := {
	"card_mercator":"geopedia_card_mercator",
	"card_robinson":"geopedia_card_robinson",
	"card_gall_peters":"geopedia_card_gall_peters",
	"card_utm":"geopedia_card_utm",
	"card_lambert":"geopedia_card_lambert",
	"card_stereographic":"geopedia_card_stereographic",
}


static func entry_for(card: String) -> String:
	return ENTRIES.get(card, "")


static func pickup(state: Dictionary, card: String, blocked: Variant) -> Dictionary:
	var entry := entry_for(card)
	if entry.is_empty() or not blocked is bool:
		return {}
	var claims: Variant = _ids(state.get("claimed_ids"))
	var book: Variant = _ids(state.get("unlocked_ids"))
	if claims == null or book == null:
		return {}
	for id: String in claims:
		if not ENTRIES.has(id):
			return {}
	var duplicate: bool = not blocked and claims.has(card)
	var reason = null
	var new_entry = null
	if blocked:
		reason = "collectible.area_temporarily_blocked"
	else:
		claims[card] = true
		book[entry] = true
		if duplicate:
			reason = "collectible.already_claimed"
		else:
			new_entry = entry
	var claimed_ids: Array = claims.keys()
	var unlocked_ids: Array = book.keys()
	claimed_ids.sort()
	unlocked_ids.sort()
	return {"claimed_ids":claimed_ids, "unlocked_ids":unlocked_ids, "accepted":not blocked,
		"duplicate":duplicate, "reward_coords":0, "new_entry":new_entry, "reason":reason}


static func _ids(rows: Variant) -> Variant:
	if not rows is Array:
		return null
	var ids: Dictionary[String, bool] = {}
	for id: Variant in rows:
		if not id is String or id.is_empty() or ids.has(id):
			return null
		ids[id] = true
	return ids
