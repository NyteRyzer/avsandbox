class_name Wardrobe
extends RefCounted
## Dresses every character in real clothing. Takes a "look" (colours and
## costume features) and works out which garments, hair, build and gear the
## rigged body wears. A look can
## list its garments under "wear"; otherwise they follow from its features.

## Extras still built as solid props on the head and back.
const PROPS := ["bolt_wings", "cat_ears", "bat_ears", "flame_head",
	"glow_head", "glasses", "wings", "chair", "backpack"]
const HIDES_HAIR := ["beanie", "cap", "cowl", "fullmask", "helmet", "hood"]

## The look with "rig" and "outfit" filled in. Looks that have them are kept.
static func fit(src: Dictionary) -> Dictionary:
	if src.has("rig"):
		return src
	var look := src.duplicate(true)
	var ex: Array = look.get("extras", [])
	var build := str(look.get("build", ""))
	look["rig"] = "female" if build == "female" or look.get("female", false) else "male"
	if look.get("hair_style", "") == "" or not look.has("hair_style"):
		look["hair_style"] = "bald" if ex.has("bald") else ("long" if ex.has("hair_long") else "short")
	if not look.has("girth"):
		look["girth"] = {"bulky": 1.1, "heavy": 1.08, "armored": 1.05, "gorilla": 1.22}.get(build, 1.0)
	if look.has("legs") and not look.has("pants"):
		look["pants"] = look["legs"]
	var page := {}
	var out := {}
	if look.has("wear"):
		page = {"wear": look["wear"]}
	if page.has("wear"):
		out = {"wear": _tinted(page["wear"], look)}
		for k in ["hair_style", "facial", "fabric", "clips", "girth", "scale"]:
			if page.has(k):
				look[k] = page[k]
		# An alternate suit can put a hood, mask or cape on or take one off.
		for piece in ["hood", "cape", "cowl", "skirt"]:
			if look.get("altered", false):
				if out["wear"].has(piece) and not ex.has(piece):
					out["wear"].erase(piece)
				elif ex.has(piece) and not out["wear"].has(piece):
					out["wear"][piece] = [_col(look, "cape" if piece == "cape" else "suit")]
	else:
		out = {"wear": _guess(look, ex)}
	if ex.has("leather") or look.has("fabric"):
		out["fabric"] = int(look.get("fabric", 2))
	_emblem(look, ex, out)
	look["outfit"] = out
	return look


static func _col(look: Dictionary, key: String) -> String:
	var fall := {"accent": "#2a2a2a", "coat_color": "suit", "pants": "suit", "boots": "accent", "gloves": "accent", "belt": "accent",
		"trim": "accent", "cape": "accent", "skirt_color": "accent", "suit": "#444444", "hair": "#2a1c12", "skin": "#c99a78"}
	if look.has(key):
		return str(look[key])
	var next: String = fall.get(key, "#333333")
	return next if next.begins_with("#") else _col(look, next)


## Outfits name colours by where they come from ("suit", "accent"...), so
## alternate suits recolour them; plain "#rrggbb" colours stay fixed.
static func _tinted(wear: Dictionary, look: Dictionary) -> Dictionary:
	var out := {}
	for piece in wear:
		var cols := []
		for c in wear[piece]:
			cols.append(str(c) if str(c).begins_with("#") else _col(look, str(c)))
		out[piece] = cols
	return out


static func _emblem(look: Dictionary, ex: Array, out: Dictionary) -> void:
	var e: Dictionary = look.get("emblem", {})
	if e.is_empty():
		if ex.has("emblem_s"):
			e = {"kind": "s_shield", "c1": "#c8102e", "c2": "#f2c21b", "size": 0.17}
		elif ex.has("emblem_bolt"):
			e = {"kind": "bolt", "c1": "#f2efe6", "c2": "#e6b422", "size": 0.15}
		elif ex.has("emblem_bat"):
			e = {"kind": "bat", "c1": _col(look, "accent"), "c2": _col(look, "accent"), "size": 0.22}
		elif ex.has("emblem_star"):
			e = {"kind": "star", "c1": "#f5f5f5", "c2": "#f5f5f5", "size": 0.13}
	if e.is_empty():
		return
	out["badge"] = e
	out["wear"]["badge"] = [str(e.get("c1", "#ffffff"))]


## Everyone without a hand-made outfit.
static func _guess(look: Dictionary, ex: Array) -> Dictionary:
	var w := {}
	var suit := _col(look, "suit")
	var accent := _col(look, "accent")
	var coat := _col(look, "coat_color")
	var pants := _col(look, "pants")
	var clothed: bool = ["coat", "coat_short", "jacket", "hoodie"].any(func(e) -> bool: return ex.has(e))
	# Without a colour of their own, boots and gloves are plain dark leather, not the bright accent.
	var plain := "#1a1614" if clothed or ex.has("armor") else suit
	var boots: String = str(look["boots"]) if look.has("boots") else (accent if look.has("trim") else plain)
	var gloves: String = str(look["gloves"]) if look.has("gloves") else (accent if look.has("trim") else plain)
	var belt := _col(look, "belt")
	var dark := Color(suit).darkened(0.35).to_html(false).insert(0, "#")
	var fighter: bool = float(look.get("boot_height", 0.5)) > 0.2
	var bare: bool = look.has("glove_length") and float(look["glove_length"]) < 0.05
	bare = bare or (clothed and not look.has("gloves")) or gloves == str(look.get("skin", ""))
	var tie := ex.has("tie")
	if ex.has("coat") or ex.has("coat_short") or ex.has("jacket") or ex.has("hoodie"):
		if ex.has("hoodie"):
			w["hoodie"] = [coat]
		elif ex.has("leather") and ex.has("jacket") and fighter:
			w["moto"] = [coat, Color(coat).darkened(0.35).to_html(false).insert(0, "#")]
		else:
			w["shirt" if tie else "under"] = [suit]
			w["coat" if ex.has("coat") else "jacket"] = [coat, Color(coat).darkened(0.3).to_html(false).insert(0, "#")]
			if tie:
				w["tie"] = [str(look.get("tie_color", accent))]
		w["tucked" if fighter else "trousers"] = [pants if look.has("pants") else dark]
	elif not fighter:
		w["shirt" if ex.has("shirt") else "tee"] = [suit]
		w["trousers"] = [pants]
	else:
		w["suit"] = [suit, accent]
		w["tights"] = [pants, dark]
		if ex.has("leather"):
			w["panels"] = [suit, dark]
		if look.has("trim"):
			w["piping"] = [_col(look, "trim")]
	if ex.has("skirt"):
		w["skirt"] = [_col(look, "skirt_color"), belt]
	w["boots" if fighter else "shoes"] = [boots, Color(boots).darkened(0.35).to_html(false).insert(0, "#")]
	if not bare:
		w["gauntlets" if fighter and not ex.has("coat") else "gloves"] = [gloves, accent]
	if not look.get("no_belt", false) and not ex.has("no_belt"):
		w["utility" if ex.has("armor") else "belt"] = [belt]
	if ex.has("armor"):
		var shell := Color(suit).lightened(0.12).to_html(false).insert(0, "#")
		w["plates"] = [shell, accent]
		w["pauldrons"] = [shell, accent]
		w["greaves"] = [shell, accent]
	if ex.has("cape"):
		w["cape"] = [_col(look, "cape"), str(look.get("cape_lining", Color(_col(look, "cape")).darkened(0.3).to_html(false).insert(0, "#")))]
	# Heads.
	if ex.has("hood"):
		w["hood"] = [coat if look.has("coat_color") else suit, dark]
	if ex.has("cowl"):
		w["cowl"] = [suit]
	if ex.has("helmet"):
		w["helmet"] = [Color(suit).lightened(0.12).to_html(false).insert(0, "#"), "#0e1620"]
	if ex.has("mask_dark"):
		w["mask"] = ["#121214"]
	if ex.has("mask_star"):
		w["mask"] = ["#c8ccd4"]
	if ex.has("mask_t") or ex.has("mask_reign"):
		w["mask"] = ["#101012"]
	if ex.has("mask_hockey"):
		w["fullmask"] = ["#d8d4c8", "#8a2020"]
	if ex.has("mask_skull"):
		w["fullmask"] = ["#d8d0bc" if suit != "#e8e8e8" else "#141414", "#1a1410"]
	if ex.has("mask_bandage"):
		w["fullmask"] = ["#c8bca4", "#a89c84"]
	if ex.has("cap"):
		w["cap"] = [str(look.get("hat_color", suit)), "#101012"]
	if ex.has("beanie"):
		w["beanie"] = [str(look.get("hat_color", accent))]
	if ex.has("mask_bandana"):
		w["bandana"] = [accent]
	if ex.has("goggles"):
		w["goggles"] = ["#1a1a1c", str(look.get("goggle_glow", "#1c2830"))]
	if ex.has("glasses_dark"):
		w["shades"] = ["#101012", "#0a0a0c"]
	if ex.has("glow_eyes") or ex.has("glow_eyes_red"):
		w["lenses"] = ["#101010", "#ff2a2a" if ex.has("glow_eyes_red") else str(look.get("eye_glow", look.get("trail", accent)))]
	if look.has("back"):
		w["strap"] = ["#2e2118"]
	return w


## Which props the head and back still need.
static func props(look: Dictionary) -> Array:
	return (look.get("extras", []) as Array).filter(func(e) -> bool: return e in PROPS)
