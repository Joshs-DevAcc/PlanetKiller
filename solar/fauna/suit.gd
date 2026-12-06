extends RefCounted
## The pilot's suit integrity. Cave fauna wear it down; armor research absorbs a
## share of every hit, and the suit repairs itself once the pilot has gone
## suit_regen_delay seconds without harm. At zero integrity the suit fails and
## the frontier sends the recovery drone.

## Integrity is stored as INF until the first tick() so a save without suit
## data, or with a broken value, loads at whatever maximum research allows.
var integrity: float = INF
var _since_hurt := 999.0

func max_integrity(eco) -> float:
	if eco == null:
		return 100.0
	return maxf(1.0, float(eco.stat("suit_integrity")))

## Applies armor and returns the damage the suit actually took.
func hurt(amount: float, eco) -> float:
	if amount <= 0.0 or not is_finite(amount):
		return 0.0
	_settle(eco)
	var armor := clampf(float(eco.stat("suit_armor")) if eco != null else 0.0, 0.0, 0.9)
	var taken := amount * (1.0 - armor)
	integrity = maxf(0.0, integrity - taken)
	_since_hurt = 0.0
	return taken

func tick(delta: float, eco) -> void:
	_settle(eco)
	_since_hurt += maxf(0.0, delta)
	if is_down():
		return
	var wait := maxf(0.0, float(eco.stat("suit_regen_delay")) if eco != null else 5.0)
	if _since_hurt >= wait:
		# Only the time past the delay counts toward repair.
		var repairing := minf(maxf(0.0, delta), _since_hurt - wait)
		var rate := maxf(0.0, float(eco.stat("suit_regen")) if eco != null else 6.0)
		integrity = minf(max_integrity(eco), integrity + rate * repairing)

func is_down() -> bool:
	return integrity <= 0.0

## Full integrity, as after a recovery.
func repair(eco) -> void:
	integrity = max_integrity(eco)
	_since_hurt = 999.0

func _settle(eco) -> void:
	integrity = minf(integrity, max_integrity(eco))

func serialize() -> Dictionary:
	return {"integrity": integrity if is_finite(integrity) else -1.0}

func restore(d: Dictionary) -> void:
	var saved: Variant = d.get("integrity", -1.0)
	integrity = INF
	if (saved is float or saved is int) and float(saved) > 0.0 and is_finite(float(saved)):
		integrity = float(saved)
	_since_hurt = 999.0
