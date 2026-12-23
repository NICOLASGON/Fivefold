extends RefCounted
## Money, as in Counter-Strike 1.6: what things cost, what earns money, and
## what the AI soldiers buy. Everyone starts with the knife and the pistol; the
## rest is bought near the start area, kept while alive and lost on death.
##
## The host keeps one purse per combatant (see main.gd):
## {money, main ("" or the main weapon), side (the pistol in hand), grenades, flash, smoke
## (how many of each), armor (0 to 100), helmet, kit (to defuse), fresh (died, or just
## arrived: only the pistol is left), until (when buying ends)}.

const START := 800
const MAX := 16000
const KILL := 300
const TEAMKILL := -300
## For the one who plants or defuses the bomb, or captures the flag.
const OBJECTIVE := 300
const WIN := 3250
const WIN_EXPLOSION := 3500
## A lost round, plus so much for each one lost in a row before it.
const LOSS := 1400
const LOSS_STEP := 500
const LOSS_MAX := 3400
## Attackers who lose after planting the bomb.
const PLANTED := 800

## How long you can buy after each start (on top of the freeze time), and how
## far from the start area.
const BUY_TIME := 30.0
const BUY_DISTANCE := 3.5

## Grenades: where the purse counts them, and how many you can carry.
const THROWN := {"grenade": "grenades", "flash": "flash", "smoke": "smoke"}
const MAX_THROWN := {"grenade": 2, "flash": 2, "smoke": 1}
const MAX_ARMOR := 100
## The helmet alone, when the vest is still whole.
const HELMET_PRICE := 350
## A shot in the head: deadly, unless a helmet turns it into this many times the damage.
const HEAD_DAMAGE := 4.0
## Where a hit lands. The belly hurts more; the legs less, but the vest doesn't cover them.
enum Zone { CHEST, BELLY, LEGS }
const ZONE_DAMAGE := [1.0, 1.25, 0.75]
## In the order of the shop. "main": only one of these at a time;
## "side": takes the place of the pistol; "gear": on the second page.
const ITEMS := {
	"magnum": {"price": 650, "side": true, "text": "Très puissant, tir lent"},
	"shotgun": {"price": 1700, "main": true, "text": "Dévastateur de près"},
	"smg": {"price": 1500, "main": true, "text": "Rafale très rapide"},
	"ak47": {"price": 2500, "main": true, "text": "Puissant, fort recul"},
	"m4": {"price": 3100, "main": true, "text": "Précis, recul léger"},
	"sniper": {"price": 4750, "main": true, "text": "Lunette, tue en une balle"},
	"scout": {"price": 2750, "main": true, "text": "Lunette, léger et mobile"},
	"machinegun": {"price": 5750, "main": true, "text": "Cent balles, mais très lourde"},
	"vest": {"price": 650, "gear": true, "name": "Gilet", "text": "Encaisse une partie des dégâts"},
	"helmet": {"price": 1000, "gear": true, "name": "Gilet et casque", "text": "Peut sauver d'un tir à la tête"},
	"kit": {"price": 200, "gear": true, "name": "Kit de désamorçage", "text": "Désamorce en 5 s au lieu de 10"},
	"grenade": {"price": 300, "gear": true, "text": "Mortelle à moins de 2 m"},
	"flash": {"price": 200, "gear": true, "text": "Aveugle tous ceux qui la voient"},
	"smoke": {"price": 300, "gear": true, "text": "Cache la vue pendant 15 s"},
	"ammo": {"price": 200, "gear": true, "name": "Munitions", "text": "Remplit tes réserves"},
}


static func new_purse() -> Dictionary:
	return {"money": START, "main": "", "side": "pistol", "grenades": 0, "flash": 0, "smoke": 0,
		"armor": 0, "helmet": false, "kit": false, "fresh": true, "until": 0.0}


## Killed: everything bought is lost, the money stays.
static func lose_gear(purse: Dictionary) -> void:
	purse.main = ""
	purse.side = "pistol"
	for thrown: String in THROWN.values():
		purse[thrown] = 0
	purse.armor = 0
	purse.helmet = false
	purse.kit = false
	purse.fresh = true


static func is_main(kind: String) -> bool:
	return ITEMS.get(kind, {}).has("main")


static func is_side(kind: String) -> bool:
	return ITEMS.get(kind, {}).has("side")


static func price(item: String, armor: int) -> int:
	return HELMET_PRICE if item == "helmet" and armor >= MAX_ARMOR else ITEMS[item].price


## What a hit takes from the health of the one with this purse; their vest
## wears out. `pierce`: share of the damage that goes through a vest; `share`:
## what is left of the shot after some cover (then the head is no longer
## deadly at once).
static func hurt(purse: Dictionary, amount: int, headshot := false, pierce := 0.5, zone := Zone.CHEST, share := 1.0) -> int:
	var armor: int = purse.get("armor", 0)
	if headshot:
		var bare: bool = armor <= 0 or not purse.get("helmet", false)
		if bare and share >= 1.0:
			return 1000
		amount = maxi(roundi(amount * HEAD_DAMAGE * share), 1)
		if bare:
			return amount
	else:
		amount = maxi(roundi(amount * ZONE_DAMAGE[zone] * share), 1)
	if armor <= 0 or (zone == Zone.LEGS and not headshot):
		return amount
	var stopped := amount * (1.0 - pierce)
	# Two points of damage stopped cost one point of the vest.
	stopped = minf(stopped, armor * 2.0)
	purse.armor = maxi(armor - ceili(stopped / 2.0), 0)
	return maxi(roundi(amount - stopped), 1)


static func can_buy(purse: Dictionary, item: String) -> bool:
	if not ITEMS.has(item) or purse.money < price(item, purse.armor):
		return false
	if THROWN.has(item):
		return purse[THROWN[item]] < MAX_THROWN[item]
	match item:
		"vest":
			return purse.armor < MAX_ARMOR
		"helmet":
			return purse.armor < MAX_ARMOR or not purse.helmet
		"kit":
			return not purse.kit
	return purse.main != item and purse.side != item


## Takes the money and gives the thing. Returns false if it can't be bought.
static func buy(purse: Dictionary, item: String) -> bool:
	if not can_buy(purse, item):
		return false
	purse.money -= price(item, purse.armor)
	if THROWN.has(item):
		purse[THROWN[item]] += 1
	elif item == "vest" or item == "helmet":
		purse.armor = MAX_ARMOR
		purse.helmet = purse.helmet or item == "helmet"
	elif item == "kit":
		purse.kit = true
	elif ITEMS[item].has("main"):
		purse.main = item
	elif ITEMS[item].has("side"):
		purse.side = item
	return true


static func earn(purse: Dictionary, amount: int) -> void:
	purse.money = clampi(purse.money + amount, 0, MAX)


static func loss_reward(lost_in_a_row: int) -> int:
	return mini(LOSS + LOSS_STEP * maxi(lost_in_a_row - 1, 0), LOSS_MAX)


## What an AI soldier buys: a main weapon first, one of the best it can pay for
## more often than not, or a better pistol when it can pay for none; then a
## vest, grenades and (defending against the bomb) a kit with what is left.
static func shop_for_soldier(purse: Dictionary, defending := false) -> void:
	if purse.main == "":
		for choice: Array in [["machinegun", 0.15], ["sniper", 0.2], ["m4", 0.5], ["scout", 0.15], ["ak47", 0.7], ["shotgun", 0.35], ["smg", 1.0]]:
			if randf() < choice[1] and buy(purse, choice[0]):
				break
	if purse.main == "" and purse.side == "pistol" and randf() < 0.3:
		buy(purse, "magnum")
	if purse.armor < 50 and randf() < 0.75:
		if randf() < 0.4 or not buy(purse, "helmet"):
			buy(purse, "vest")
	if defending and randf() < 0.4:
		buy(purse, "kit")
	for choice: Array in [["grenade", 0.5], ["flash", 0.4], ["smoke", 0.3]]:
		if purse[THROWN[choice[0]]] == 0 and randf() < choice[1]:
			buy(purse, choice[0])


## "1 500 $", with spaces that don't break.
static func dollars(amount: int, signed := false) -> String:
	var digits := str(absi(amount))
	var grouped := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			grouped += "\u00a0"
		grouped += digits[i]
	var sign := "-" if amount < 0 else ("+" if signed else "")
	return sign + grouped + "\u00a0$"
