extends Node

# Controls the height of the wave.
@export var amplitude: float = 5.0
# Controls the speed of the oscillation.
@export var frequency: float = 2.0

# ==== Upgrades (global modifiers) ====
var growth_mult: float = 1.0        # < 1.0 = faster growth
var weed_chance_delta: float = 0.0  # subtract from plot's weed_chance
var burn_bonus: int = 0             # +ashes on successful burn (no weeds)

# Shop catalog (id, name, cost, effect)
var _shop_items := [
	{"id": 1, "name": "Faster Growth", "cost": 15, "desc": "Grows plants faster", "apply": func():
	growth_mult *= 0.9
	},
	{"id": 2, "name": "Weed Resistance", "cost": 30, "desc": "Lower chance of weeds", "apply": func():
	weed_chance_delta += 0.05
	},
	{"id": 3, "name": "Burn Efficiency", "cost": 45, "desc": "More ashes when burning", "apply": func():
	burn_bonus += 1
	},
	{"id": 4, "name": "Unlock Nightshade", "cost": 25, "desc": "Slow growth, more ashes", "apply": func():
	unlocked_seeds["nightshade"] = true
	},
	{"id": 5, "name": "Unlock Cactus", "cost": 50, "desc": "Immune to weeds", "apply": func():
	unlocked_seeds["cactus"] = true
	},
	{"id": 6, "name": "Unlock Ghost", "cost": 75, "desc": "Grows fast, may wither", "apply": func():
	unlocked_seeds["ghost"] = true
	},
]

# ==== Seeds ====
var seeds_catalog := {
	"sunflower": {"desc":"Balanced.",     "grow_mult":1.00, "weed_delta":0.00, "ash":{1:0,2:1,3:2}, "nectar":{1:1,2:2,3:3}, "cost_nectar": 0},
	"nightshade":{"desc":"Slow, +ashes.", "grow_mult":1.20, "weed_delta":0.00, "ash":{1:0,2:1,3:4}, "nectar":{1:0,2:1,3:1}, "cost_nectar": 2},
	"cactus":    {"desc":"Weed-proof.",   "grow_mult":1.10, "weed_delta":1.00, "ash":{1:0,2:0,3:2}, "nectar":{1:0,2:0,3:1}, "cost_nectar": 1},
	"ghost":     {"desc":"Fast, risky.",  "grow_mult":0.75, "weed_delta":0.00, "ash":{1:0,2:2,3:5}, "nectar":{1:1,2:3,3:5}, "cost_nectar": 3},
}

var unlocked_seeds := {"sunflower": true}  # default
@export var active_seed := "sunflower"             # current selection

# ==== Other Variables ====
var total_time: float = 0.0
var ashes: int = 0
var nectar: int = 0
var plots = {}

# Store each child's original Y position to oscillate relative to it.
var original_y_positions: Dictionary = {}

func _ready() -> void:
	# Get all children and store their starting Y position.
	# This prevents the oscillation from moving the node away from its original spot.
	for child in get_children():
		if child is Node2D:
			original_y_positions[child] = child.position.y
			
		# grid logic
		if child.has_method("plant"): #make sure it's a plot
			plots[Vector2i(child.coordinate_x, child.coordinate_y)] = child
			

func _process(delta: float) -> void:
	# Accumulate the total time to drive the sine wave.
	total_time += delta

	# Loop through all children of this node.
	for child in get_children():
		if child is Node2D:
			# Get the starting Y position for this specific child.
			var original_y: float = original_y_positions.get(child, child.position.y)
			
			# Calculate the new Y position using a sine function.
			# The sine function returns a value between -1 and 1.
			var new_y = original_y + (sin(total_time * frequency) * amplitude)
			
			# Update the child's position.
			child.position.y = new_y
			
func plant_at(x:int, y:int, seed_name: String = "") -> String:
	var coord = Vector2i(x,y)
	var row_map = {1:"a", 2:"b", 3:"c"}
	var seed = active_seed if (seed_name == "") else seed_name

	if not unlocked_seeds.has(seed):
		return "Seed '%s' not unlocked." % seed
	if not plots.has(coord):
		return "No plot found"

	var plot = plots[coord]
	# disallow if already planted
	if "has_seed" in plot and plot.has_seed:
		return "Plot %s%d has already been planted" % [row_map[coord.x], y]

	# cost check
	var cost := _seed_cost(seed)
	if nectar < cost:
		return "Need %d nectar to plant %s (you have %d)." % [cost, seed, nectar]

	# set up & plant
	_apply_mods_to_plot(plot, seed)
	plot.seed_type = seed
	var ok = plot.plant()
	if ok:
		nectar -= cost
		return "Planted %s at %s%d (used %d nectar, now %d)" % [seed, row_map[coord.x], y, cost, nectar]
	else:
		return "Plot %s%d has already been planted" % [row_map[coord.x], y]

func harvest_at(x:int, y:int) -> String:
	var coord = Vector2i(x,y)
	var row_map = {1:"a", 2:"b", 3:"c"}

	if not plots.has(coord):
		return "No plot found"

	var p = plots[coord]
	var earned = 0
	if p.has_method("collect_nectar"):
		earned = p.collect_nectar()
	var success = 0
	if p.has_method("harvest"):
		success = p.harvest()

	if success > 0:
		nectar += earned
		return "Harvested %s%d for %d nectar. Total nectar: %d" % [row_map[coord.x], y, earned, nectar]
	else:
		return "No plant to harvest at %s%d" % [row_map[coord.x], y]


func burn_at(x:int, y:int) -> String:
	var coord = Vector2i(x,y)
	var row_map = {1:"a", 2:"b", 3:"c"}
	
	if not plots.has(coord):
		return "No plot found"

	var p = plots[coord]
	var earned = 0
	if p.has_method("collect_ashes"):
		earned = p.collect_ashes()
	var success = 0
	if p.has_method("burn"):
		success = p.burn()

	if success > 0:
		ashes += earned
		return "Burned %s%d for %d ash(es). Total ashes: %d" % [row_map[coord.x], y, earned, ashes]
	else:
		return "No plant to burn at %s%d" % [row_map[coord.x], y]
		
func shop_list() -> String:
	var lines: Array = []
	lines.append("[color=yellow]--- Shop ---[/color]")
	lines.append("Ashes: %d | Nectar: %d" % [ashes, nectar])

	# === Upgrades Section ===
	lines.append("\n[color=orange]Upgrades:[/color]")
	for item in _shop_items:
		lines.append("[%d] %s - %d ashes - %s" % [item.id, item.name, item.cost, item.desc])

	# === Seeds Section ===
	lines.append("\n[color=green]Seeds (Nectar Cost):[/color]")
	for name in seeds_catalog.keys():
		var seed = seeds_catalog[name]
		var cost = int(seed.get("cost_nectar", 0))
		var desc = seed.get("desc", "No description")
		lines.append(" - %s: %d nectar" % [name.capitalize(), cost])

	# === Player State ===
	lines.append("\n[color=gray]--- Status ---[/color]")
	lines.append("Seeds unlocked: " + ", ".join(unlocked_seeds.keys()))
	lines.append("Active seed: " + active_seed)

	return String("\n").join(lines)

func buy_item(arg: String) -> String:
	# Accept number or name
	var item := _find_shop_item(arg)
	if item == null:
		return "No such item."
	if ashes < item.cost:
		return "Not enough ashes. Need %d." % item.cost

	ashes -= item.cost
	item.apply.call()  # apply effect
	return "Purchased %s. Ashes left: %d" % [item.name, ashes]
		
# ==== Internal Functions ====
func _seed_cost(seed_name: String) -> int:
	var s = seeds_catalog.get(seed_name, null)
	return s == 0 if null else int(s.get("cost_nectar", 0))

func _can_afford_seed(seed_name: String) -> bool:
	return nectar >= _seed_cost(seed_name)

func _find_shop_item(arg: String) -> Dictionary:
	# Try ID first
	if arg.is_valid_int():
		var id := int(arg)
		for it in _shop_items:
			if it.id == id:
				return it
	# Try case-insensitive name match
	var lower := arg.strip_edges().to_lower()
	for it in _shop_items:
		if it.name.to_lower() == lower:
			return it
	return {}
func _apply_mods_to_plot(p, seed_name: String):
	# === Global upgrades ===
	if "growth_time" in p:
		p.growth_time = max(0.1, p.growth_time * growth_mult)
	if "weed_chance" in p:
		p.weed_chance = clamp(p.weed_chance - weed_chance_delta, 0.0, 1.0)

	# Global burn bonus (stacks with seed table)
	if "burn_bonus" in p:
		p.burn_bonus = burn_bonus

	# === Seed-specific from catalog ===
	var seed = seeds_catalog.get(seed_name, null)
	if seed:
		if "grow_mult" in seed and "growth_time" in p:
			p.growth_time = max(0.1, p.growth_time * float(seed.grow_mult))
		if "weed_delta" in seed and "weed_chance" in p:
			p.weed_chance = clamp(p.weed_chance - float(seed.weed_delta), 0.0, 1.0)
		if "ash" in seed and "ash_table" in p:
			p.ash_table = seed.ash
		if "nectar" in seed and "nectar_table" in p:
			p.nectar_table = seed.nectar

	# Seed behavior flags (if you use them)
	if "weed_immune" in p:
		p.weed_immune = (seed_name == "cactus")
	if "risky_wither" in p:
		p.risky_wither = (seed_name == "ghost")
	if "risky_wither_chance" in p and seed_name == "ghost":
		p.risky_wither_chance = 0.9  # tune or read from catalog

	# Visuals/use
	if "seed_type" in p:
		p.seed_type = seed_name


	# === Seed-specific behaviors ===
	# Ensure flags exist before writing (your Plot has them from step 1)
	if has_node_for_property(p, "weed_immune"):
		p.weed_immune = (seed_name == "cactus")
	if has_node_for_property(p, "risky_wither"):
		p.risky_wither = (seed_name == "ghost")
	if has_node_for_property(p, "risky_wither_chance"):
		p.risky_wither_chance = 0.2  # tune or read from seeds_catalog if you prefer

	# Store seed type for visuals
	if "seed_type" in p:
		p.seed_type = seed_name

func has_node_for_property(obj, prop: String) -> bool:
	return prop in obj

# ==== DEV FUNCTIONS ====
func plant_all(seed_name: String = "") -> int:
	var seed = active_seed if seed_name == "" else seed_name
	if not unlocked_seeds.has(seed):
		return 0
	var planted := 0
	for p in plots.values():
		if p.has_method("plant"):
			p.seed_type = seed
			_apply_mods_to_plot(p, seed)
			if p.plant():
				planted += 1
	return planted
	
func burn_all() -> int:
	var burned := 0
	var earned_total := 0

	if "plots" in self and typeof(plots) == TYPE_DICTIONARY:
		for p in plots.values():
			# Only touch real plots
			if p.has_method("burn"):
				# Mirror burn_at: collect first, then burn
				var earned := 0
				if p.has_method("collect_ashes"):
					earned = p.collect_ashes()
				var success = p.burn()  # expect bool
				if success:
					burned += 1
					earned_total += earned

	# Update garden total and log
	ashes += earned_total
	print("burn_all -> Burned %d plot(s), earned %d ashes. Total ashes: %d"
		% [burned, earned_total, ashes])

	return burned
