extends RefCounted
## Rounds in the arc pistol. An empty magazine reloads by itself; R reloads early.
## rounds is -1 until the first look at the pilot's stats, then fills.

var rounds := -1
var reload_left := 0.0

func capacity(eco) -> int:
	return maxi(1, int(eco.stat("pistol_capacity")))

func _fill(eco) -> void:
	if rounds < 0:
		rounds = capacity(eco)
	rounds = mini(rounds, capacity(eco))

func reloading() -> bool:
	return reload_left > 0.0

## Spends one round. False (and nothing spent) when empty or reloading.
func fire(eco) -> bool:
	_fill(eco)
	if reloading() or rounds <= 0:
		return false
	rounds -= 1
	if rounds == 0:
		reload(eco)
	return true

## Starts a reload. False when already full or already reloading.
func reload(eco) -> bool:
	_fill(eco)
	if reloading() or rounds >= capacity(eco):
		return false
	reload_left = maxf(0.2, eco.stat("pistol_reload"))
	return true

func tick(delta: float, eco) -> void:
	_fill(eco)
	if not reloading():
		return
	reload_left = maxf(0.0, reload_left - delta)
	if reload_left <= 0.0:
		rounds = capacity(eco)
