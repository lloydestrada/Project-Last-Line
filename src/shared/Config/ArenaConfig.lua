local ArenaConfig = {}

-- Arenas are built far away from the lobby. Arena N sits at ORIGIN + (N - 1) * SPACING along X.
ArenaConfig.ORIGIN = Vector3.new(2000, 0, 0)
ArenaConfig.SPACING = 800

-- All coordinates below are arena-local studs (X right, Z toward the gate, ground top at Y = 0).
ArenaConfig.MAP_HALF = 150 -- the playable map is a 300 x 300 square
ArenaConfig.OUTER_SIZE = 560 -- visual ground beyond the border so the void never shows

-- Fenced compound: the only area where turrets can be built.
ArenaConfig.CELL = 4 -- grid cell size in studs
ArenaConfig.COMPOUND_HALF_X = 40 -- 20 columns
ArenaConfig.COMPOUND_HALF_Z = 36 -- 18 rows
ArenaConfig.GATE_HALF = 8
ArenaConfig.GATE_Z = 36 -- the gate sits in the +Z fence line

ArenaConfig.HOUSE_Z = -20
ArenaConfig.HOUSE_SIZE = Vector3.new(34, 13, 22)

-- Areas inside the compound that cannot be built on: the house, the walkway from the gate
-- to the front door and the gate itself. Edges are aligned to the grid.
ArenaConfig.RESERVED = {
	{ Name = "House", MinX = -20, MaxX = 20, MinZ = -36, MaxZ = -4 },
	{ Name = "EntrancePath", MinX = -4, MaxX = 4, MinZ = -4, MaxZ = 36 },
	{ Name = "GatePlaza", MinX = -8, MaxX = 8, MinZ = 28, MaxZ = 36 },
}

ArenaConfig.PLAYER_SPAWN = Vector3.new(0, 0, 18)
ArenaConfig.MAX_TURRETS = 60

-- How many of each environment object the forest gets. Placement is seeded per match.
ArenaConfig.FOREST = {
	Pines = 150,
	BorderPineSpacing = 13,
	DeadTrees = 14,
	Logs = 16,
	Bushes = 120,
	Rocks = 70,
	Debris = 40,
	Vehicles = 7,
	BrokenFences = 9,
	Patches = 40,
	Camps = 2,
}

ArenaConfig.SPAWN = {
	ZONE_COUNT = 36,
	ZONE_SPACING = 18, -- minimum distance between two zones
	ZONE_LIMIT = 124, -- zones stay inside the border trees
	MIN_FROM_COMPOUND = 75, -- never closer to the fence than this
	MIN_FROM_PLAYERS = 70,
	FRONT_DISTANCE = 150, -- zones this close in front of a player are skipped...
	FRONT_DOT = 0.35, -- ...when the player faces them (dot of look vector and direction)
	DIRECTION_SEPARATION = math.rad(55), -- spread between simultaneous spawn directions
	SECTOR = math.rad(32), -- zones of one direction stay within this angle
}

function ArenaConfig.GetOrigin(index)
	return CFrame.new(ArenaConfig.ORIGIN + Vector3.new((index - 1) * ArenaConfig.SPACING, 0, 0))
end

return ArenaConfig
