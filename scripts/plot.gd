extends Node2D

@export var coordinate_x: int
@export var coordinate_y: int
@export var has_seed: bool = false

var seed_type: String = "sunflower"

# Behavior flags (set per seed)
var weed_immune: bool = false        # Cactus
var risky_wither: bool = false       # Ghost Lily
var risky_wither_chance: float = 0.2 # 20% chance per growth step (tune)
var extra_stage_on_burn: bool = false # Example of special behavior if you want later

# Ash config per plot (injected by garden on plant)
var ash_table := {1:0, 2:1, 3:2}  # default fallback
var burn_bonus := 0               # global bonus from garden upgrades

# Nectar config per plot (injected by garden on plant)
var nectar_table := {1:0, 2:0, 3:0}  # default fallback

# === wither system ===
@export var wither_check_interval := 10.0   # how often to roll (seconds)
@export var wither_chance := 0.3          # per-roll chance (0..1)

var _wither_monitor_running := false

const ART := {
	"sunflower": {
		GrowthStage.STAGE1: {"tex": "res://assets/art/sunflower-stage1.png",},
		GrowthStage.STAGE2: {"tex": "res://assets/art/sunflower-stage2.png",},
		GrowthStage.STAGE3: {"tex": "res://assets/art/sunflower-stage3.png",},
	},
	"nightshade": {
		GrowthStage.STAGE1: {"tex": "res://assets/art/nightshade-stage1.png",},
		GrowthStage.STAGE2: {"tex": "res://assets/art/nightshade-stage2.png",},
		GrowthStage.STAGE3: {"tex": "res://assets/art/nightshade-stage3.png",},
	},
	"cactus": {
		GrowthStage.STAGE1: {"tex": "res://assets/art/cactus-stage1.png",},
		GrowthStage.STAGE2: {"tex": "res://assets/art/cactus-stage2.png",},
		GrowthStage.STAGE3: {"tex": "res://assets/art/cactus-stage3.png",},
	},
	"ghost": {
		GrowthStage.STAGE1: {"tex": "res://assets/art/ghost-stage1.png",},
		GrowthStage.STAGE2: {"tex": "res://assets/art/ghost-stage2.png",},
		GrowthStage.STAGE3: {"tex": "res://assets/art/ghost-stage3.png",},
	},
}

# ==== growth system ====
enum GrowthStage { EMPTY, STAGE1, STAGE2, STAGE3 }
var stage = GrowthStage.EMPTY
var growth_time := 10

# ==== weed system ====
@export var weed_check_interval := 10 # how often to roll
@export var weed_chance := 0.15 # 10% chance per roll
var has_weeds := false
var _weed_monitor_running := false
var _rng := RandomNumberGenerator.new()

func _ready():
	_rng.randomize()

func plant():
	if has_seed:
		print("already planted")
		return false
	has_seed = true
	has_weeds = false
	stage = GrowthStage.STAGE1
	_update_visual()
	_growth_cycle()
	_wither_monitor()
	_weed_monitor()
	_play_plant_sound()
	return true

func harvest() -> int:
	if not has_seed:
		return 0
	var earned := collect_nectar()
	has_seed = false
	has_weeds = false
	stage = GrowthStage.EMPTY
	_update_visual()
	return earned

func burn():
	if not has_seed:
		print("No plant to burn")
		return 0
	
	print("Burned plant")
	has_seed = false
	has_weeds = false
	stage = GrowthStage.EMPTY
	_update_visual()
	_play_burn_sound()
	return 1
	
func collect_ashes() -> int:
	if has_weeds:
		return 0

	var stage_idx := 0
	match stage:
		GrowthStage.STAGE1: stage_idx = 1
		GrowthStage.STAGE2: stage_idx = 2
		GrowthStage.STAGE3: stage_idx = 3

	var base = ash_table.get(stage_idx, 0)
	return max(0, base + burn_bonus)

func collect_nectar() -> int:
	if has_weeds:
		return 0

	var stage_idx := 0
	match stage:
		GrowthStage.STAGE1: stage_idx = 1
		GrowthStage.STAGE2: stage_idx = 2
		GrowthStage.STAGE3: stage_idx = 3

	return max(0, nectar_table.get(stage_idx, 0))


# ==== Internal Functions ====		
func _growth_cycle():
	# go to stage 2
	await get_tree().create_timer(growth_time).timeout
	if has_seed and stage == GrowthStage.STAGE1:
		# Ghost-like risk: can wither instead of progressing
		if risky_wither and _rng.randf() < risky_wither_chance:
			# wither: kill the plant with no ashes
			has_seed = false
			has_weeds = false
			stage = GrowthStage.EMPTY
			_update_visual()
			return
		stage = GrowthStage.STAGE2
		_update_visual()
	
	# go to stage 3
	await get_tree().create_timer(growth_time).timeout
	if has_seed and stage == GrowthStage.STAGE2:
		if risky_wither and _rng.randf() < risky_wither_chance:
			has_seed = false
			has_weeds = false
			stage = GrowthStage.EMPTY
			_update_visual()
			return
		stage = GrowthStage.STAGE3
		_update_visual()


func _weed_monitor():
	if _weed_monitor_running:
		return
	_weed_monitor_running = true
	_weed_loop()

func _weed_loop() -> void:
	while has_seed and not has_weeds:
		await get_tree().create_timer(weed_check_interval).timeout
		if not has_seed or has_weeds:
			break

		# Seed rule: cactus (weed_immune) -> never spawn weeds
		if weed_immune:
			continue

		if _rng.randf() < weed_chance:
			has_weeds = true
			_update_visual()
			break
	_weed_monitor_running = false
	
func _wither_monitor():
	if _wither_monitor_running:
		return
	_wither_monitor_running = true
	call_deferred("_wither_loop")  # start next frame

func _wither_loop() -> void:
	while has_seed:
		# wait some time between rolls
		await get_tree().create_timer(wither_check_interval).timeout
		if not has_seed:
			break

		# Only risky seeds should roll for wither
		if risky_wither:
			# use per-seed chance if provided, else fallback
			var chance = risky_wither_chance if  (risky_wither_chance > 0.0) else wither_chance
			var roll := _rng.randf()
			# print("[WITHER] roll=", roll, " < chance=", chance, "?")  # debug
			if roll < chance:
				# Wither: kill the plant immediately, no weeds/ashes
				has_seed = false
				has_weeds = false
				stage = GrowthStage.EMPTY
				_update_visual()
				break
	# loop exits when plant gone
	_wither_monitor_running = false


func _apply_stage_art(plant_node: Node, entry: Dictionary) -> void:
	var tex_path: String = entry.get("tex", "")

	var tex = load(tex_path) if (tex_path != "") else null
	plant_node.texture = tex

func _play_plant_sound():
	if has_node("audioPlant"):
		$audioPlant.play()

func _play_burn_sound():
	if has_node("audioBurn"):
		$audioBurn.play()

func _reset_plot():
	has_seed = false
	has_weeds = false
	stage = GrowthStage.EMPTY
	_update_visual()

func _update_visual():
	# Weed overlay visibility
	if !has_weeds:
		$weeds.visible = false
		print("WEEDS ARE GONE")
	else:
		$weeds.visible = true
		print("WEEDS ARE HERE")

	# Empty plot
	if stage == GrowthStage.EMPTY or seed_type == "":
		$plant.texture = null
		return

	# Find the seed set; if missing, fallback to sunflower
	var seed_set = ART.get(seed_type, ART.get("sunflower"))
	var entry = seed_set.get(stage, null)
	if entry == null:
		# Fallback if stage not defined (e.g., only 2 stages exist for that seed)
		$plant.texture = null
		return

	_apply_stage_art($plant, entry)
