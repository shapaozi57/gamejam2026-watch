extends RefCounted

const BUILDINGS := {
	"resin_mine": preload("res://assets/art/buildings/mine.png"),
	"chem": preload("res://assets/art/buildings/furnace.png"),
	"mg_tower": preload("res://assets/art/buildings/turret.png"),
	"flame_tower": preload("res://assets/art/buildings/turret.png"),
	"grenade_tower": preload("res://assets/art/buildings/turret.png"),
	"lance_tower": preload("res://assets/art/buildings/turret.png"),

	"mine": preload("res://assets/art/buildings/mine.png"),
	"furnace": preload("res://assets/art/buildings/furnace.png"),
	"advanced_furnace": preload("res://assets/art/buildings/advanced_furnace.png"),
	"forge": preload("res://assets/art/buildings/forge.png"),
	"warehouse": preload("res://assets/art/buildings/warehouse.png"),
	"generator": preload("res://assets/art/buildings/generator.png"),
	"tower": preload("res://assets/art/buildings/tower.png"),
	"battery": preload("res://assets/art/buildings/battery.png"),
	"wall": preload("res://assets/art/buildings/wall.png"),
	"turret": preload("res://assets/art/buildings/turret.png"),
	"lab": preload("res://assets/art/buildings/lab.png"),
	"greenhouse": preload("res://assets/art/buildings/greenhouse.png"),
	"wire": preload("res://assets/art/buildings/wire.png"),
	"belt": preload("res://assets/art/buildings/belt.png"),
	"turn": preload("res://assets/art/buildings/turn.png"),
	"split": preload("res://assets/art/buildings/split.png"),
	"merge": preload("res://assets/art/buildings/merge.png"),
}

const TERRAIN := {
	"land": preload("res://assets/art/terrain/land.png"),
	"land_2": preload("res://assets/art/terrain/land_2.png"),
	"water": preload("res://assets/art/terrain/water.png"),
	"water_2": preload("res://assets/art/terrain/water_2.png"),
	"ruin": preload("res://assets/art/terrain/ruin.png"),
	"ruin_2": preload("res://assets/art/terrain/ruin_2.png"),
	"scrap": preload("res://assets/art/terrain/scrap.png"),
	"scrap_2": preload("res://assets/art/terrain/scrap_2.png"),
	"scorch": preload("res://assets/art/terrain/scorch.png"),
	"gravel": preload("res://assets/art/terrain/gravel.png"),
	"ground_scuffs": preload("res://assets/art/terrain/ground_scuffs.png"),
}

const ITEMS := {
	"resin": preload("res://assets/art/items/ore.png"),
	"fuel": preload("res://assets/art/items/repair.png"),
	"bullet": preload("res://assets/art/items/bolt.png"),
	"grenade": preload("res://assets/art/items/turret_kit.png"),
	"lance_cell": preload("res://assets/art/items/science.png"),
	"mg": preload("res://assets/art/items/crossbow.png"),
	"flame": preload("res://assets/art/items/crossbow.png"),
	"grenade_weapon": preload("res://assets/art/items/crossbow.png"),
	"lance": preload("res://assets/art/items/crossbow.png"),

	"ore": preload("res://assets/art/items/ore.png"),
	"ingot": preload("res://assets/art/items/ingot.png"),
	"blade": preload("res://assets/art/items/blade.png"),
	"armor": preload("res://assets/art/items/armor.png"),
	"crossbow": preload("res://assets/art/items/crossbow.png"),
	"bolt": preload("res://assets/art/items/bolt.png"),
	"repair": preload("res://assets/art/items/repair.png"),
	"science": preload("res://assets/art/items/science.png"),
	"greenhouse_kit": preload("res://assets/art/items/greenhouse_kit.png"),
	"furnace_kit": preload("res://assets/art/items/furnace_kit.png"),
	"turret_kit": preload("res://assets/art/items/turret_kit.png"),
	"storage_mod": preload("res://assets/art/items/storage_mod.png"),
	"engineer_mod": preload("res://assets/art/items/engineer_mod.png"),
	"gather_mod": preload("res://assets/art/items/gather_mod.png"),
	"speed_mod": preload("res://assets/art/items/speed_mod.png"),
	"health_mod": preload("res://assets/art/items/health_mod.png"),
}

const UNITS := {
	"player": preload("res://assets/art/units/player.png"),
	"player_action": preload("res://assets/art/units/player_action.png"),
	"monster": preload("res://assets/art/units/monster.png"),
	"monster_action": preload("res://assets/art/units/monster_action.png"),
	"robot": preload("res://assets/art/units/robot.png"),
	"robot_action": preload("res://assets/art/units/robot_action.png"),
}

const UI := {
	"target": preload("res://assets/art/ui/target.png"),
	"system": preload("res://assets/art/ui/system.png"),
	"port": preload("res://assets/art/ui/port.png"),
}

const EFFECTS := {
	"bolt": preload("res://assets/art/effects/bolt.png"),
	"hit": preload("res://assets/art/effects/hit.png"),
	"power": preload("res://assets/art/effects/power.png"),
	"slash": preload("res://assets/art/effects/slash.png"),
	"smoke": preload("res://assets/art/effects/smoke.png"),
	"work_sparks": preload("res://assets/art/effects/work_sparks.png"),
	"soft_shadow": preload("res://assets/art/effects/soft_shadow.png"),
	"unit_ring": preload("res://assets/art/effects/unit_ring.png"),
	"chevron": preload("res://assets/art/effects/chevron.png"),
	"radar": preload("res://assets/art/effects/radar.png"),
	"power_link": preload("res://assets/art/effects/power_link.png"),
}
