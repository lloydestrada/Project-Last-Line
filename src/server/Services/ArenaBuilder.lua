local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArenaConfig = require(ReplicatedStorage.Config.ArenaConfig)

--[[
	Builds one "Last House" arena: the house and its fenced compound inside a dark pine
	forest. Nothing here is a road or a lane - trees, rocks, logs, bushes, wrecks and debris
	are scattered with a seeded random so every match looks a little different.

	All layout maths is arena-local (see ArenaConfig). The returned table is the arena record
	used by the other services; the instances live under arena.Folder.
]]
local ArenaBuilder = {}

local M = Enum.Material

local HALF_X = ArenaConfig.COMPOUND_HALF_X
local HALF_Z = ArenaConfig.COMPOUND_HALF_Z
local GATE_HALF = ArenaConfig.GATE_HALF
local GATE_Z = ArenaConfig.GATE_Z
local MAP_HALF = ArenaConfig.MAP_HALF
local FOREST = ArenaConfig.FOREST
local SPAWN = ArenaConfig.SPAWN

local UP = CFrame.Angles(0, 0, math.pi / 2) -- stands a cylinder (axis X) upright

local PLAIN = { CanTouch = false }
local DECOR = { CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }

local COLORS = {
	Grass = Color3.fromRGB(54, 80, 47),
	Outer = Color3.fromRGB(26, 40, 33),
	CompoundGround = Color3.fromRGB(88, 82, 60),
	Bark = Color3.fromRGB(82, 60, 44),
	BarkDark = Color3.fromRGB(62, 52, 46),
	Moss = Color3.fromRGB(64, 92, 52),
	Pines = {
		Color3.fromRGB(28, 70, 52),
		Color3.fromRGB(34, 82, 58),
		Color3.fromRGB(24, 60, 50),
		Color3.fromRGB(42, 88, 56),
	},
	Bushes = {
		Color3.fromRGB(48, 92, 54),
		Color3.fromRGB(62, 104, 56),
		Color3.fromRGB(38, 76, 52),
		Color3.fromRGB(82, 96, 52),
	},
	BushDead = Color3.fromRGB(104, 84, 54),
	Rocks = {
		Color3.fromRGB(112, 114, 118),
		Color3.fromRGB(94, 96, 102),
		Color3.fromRGB(128, 126, 120),
		Color3.fromRGB(82, 86, 94),
	},
	Patches = {
		{ Color3.fromRGB(42, 64, 40), M.Grass },
		{ Color3.fromRGB(70, 58, 42), M.Mud },
		{ Color3.fromRGB(88, 72, 48), M.Ground },
		{ Color3.fromRGB(64, 86, 50), M.Grass },
		{ Color3.fromRGB(96, 84, 56), M.Sand },
	},
	Wall = Color3.fromRGB(188, 176, 158),
	Trim = Color3.fromRGB(96, 72, 58),
	Stone = Color3.fromRGB(112, 108, 102),
	Roof = Color3.fromRGB(88, 58, 62),
	Brick = Color3.fromRGB(128, 86, 78),
	Door = Color3.fromRGB(112, 66, 44),
	Window = Color3.fromRGB(232, 176, 100),
	Fence = Color3.fromRGB(122, 94, 68),
	FencePost = Color3.fromRGB(88, 66, 50),
	GateDoor = Color3.fromRGB(82, 108, 124),
	Hazard = Color3.fromRGB(236, 184, 44),
	Lamp = Color3.fromRGB(255, 218, 150),
	Barrels = {
		Color3.fromRGB(150, 66, 50),
		Color3.fromRGB(62, 96, 118),
		Color3.fromRGB(86, 108, 70),
		Color3.fromRGB(176, 140, 56),
	},
	Cars = {
		Color3.fromRGB(128, 52, 48),
		Color3.fromRGB(70, 98, 120),
		Color3.fromRGB(168, 142, 70),
		Color3.fromRGB(92, 110, 84),
		Color3.fromRGB(150, 150, 146),
	},
	Glass = Color3.fromRGB(22, 32, 40),
	Tire = Color3.fromRGB(24, 24, 28),
	Plank = Color3.fromRGB(124, 98, 70),
	Cloth = {
		Color3.fromRGB(196, 110, 52),
		Color3.fromRGB(70, 110, 96),
		Color3.fromRGB(150, 70, 70),
	},
}

local VEHICLES = {
	{ Name = "Sedan", L = 9.5, W = 4.4, H = 2.0, CabL = 5.0, CabH = 1.9, WheelR = 1.1 },
	{ Name = "Van", L = 12, W = 5, H = 3.4, CabL = 7.5, CabH = 2.2, WheelR = 1.3 },
	{ Name = "Bus", L = 22, W = 6.4, H = 6.0, CabL = 0, CabH = 0, WheelR = 1.6 },
}

local PINE_TIERS = {
	{ d = 13, t = 3.4, y = 5.4 },
	{ d = 10.4, t = 3.2, y = 8.2 },
	{ d = 7.6, t = 3.0, y = 10.8 },
	{ d = 4.6, t = 2.8, y = 13.1 },
}

local function newPart(parent, name, size, cframe, color, material, props)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	if props then
		for key, value in pairs(props) do
			part[key] = value
		end
	end
	part.Parent = parent
	return part
end

local function newWedge(parent, name, size, cframe, color, material, props)
	local wedge = Instance.new("WedgePart")
	wedge.Name = name
	wedge.Anchored = true
	wedge.Size = size
	wedge.CFrame = cframe
	wedge.Color = color
	wedge.Material = material
	for key, value in pairs(props or {}) do
		wedge[key] = value
	end
	wedge.Parent = parent
	return wedge
end

local function with(base, extra)
	local merged = table.clone(base)
	for key, value in pairs(extra) do
		merged[key] = value
	end
	return merged
end

local function pick(rng, list)
	return list[rng:NextInteger(1, #list)]
end

local function rectDistance(x, z)
	local dx = math.max(math.abs(x) - HALF_X, 0)
	local dz = math.max(math.abs(z) - HALF_Z, 0)
	return math.sqrt(dx * dx + dz * dz)
end

-- The open ground in front of the gate stays free of trees, rocks and wrecks so the
-- zombies can reach it; it is a clearing, not a road.
local function inGateClearing(x, z)
	return math.abs(x) < 24 and z > GATE_Z - 2 and z < GATE_Z + 26
end

function ArenaBuilder.Build(id, origin, seed)
	local rng = Random.new(seed)

	local root = Instance.new("Folder")
	root.Name = "Arena_" .. id
	root:SetAttribute("ArenaId", id)
	root:SetAttribute("Origin", origin)
	root:SetAttribute("Seed", seed)

	local F = {}
	for _, name in ipairs({
		"Terrain", "House", "Compound", "Trees", "Bushes", "Rocks", "Logs", "Debris",
		"Vehicles", "Fences", "Camps", "SpawnZones", "Turrets", "Zombies",
	}) do
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = root
		F[name] = folder
	end

	local function lc(x, y, z, yaw)
		return origin * CFrame.new(x, y, z) * CFrame.Angles(0, yaw or 0, 0)
	end

	local solids = {} -- { x, z, radius } of objects that block movement
	local covers = {} -- { x, z, r } objects a zombie group can emerge from behind

	local function isFree(x, z, radius)
		for index = 1, #solids do
			local solid = solids[index]
			local dx, dz = x - solid[1], z - solid[2]
			local minimum = radius + solid[3]
			if dx * dx + dz * dz < minimum * minimum then
				return false
			end
		end
		return true
	end

	local function findSpot(radius, limit, rectMargin, attempts, allowClearing)
		for _ = 1, attempts do
			local x = rng:NextNumber(-limit, limit)
			local z = rng:NextNumber(-limit, limit)
			if
				rectDistance(x, z) >= rectMargin + radius
				and (allowClearing or not inGateClearing(x, z))
				and isFree(x, z, radius)
			then
				return x, z
			end
		end
		return nil
	end

	local function reserve(x, z, radius)
		solids[#solids + 1] = { x, z, radius }
	end

	local function addCover(x, z, radius)
		covers[#covers + 1] = { x = x, z = z, r = radius }
	end

	local FOREST_LIMIT = MAP_HALF - 18

	---------------------------------------------------------------- ground
	newPart(F.Terrain, "Ground", Vector3.new(MAP_HALF * 2, 4, MAP_HALF * 2), lc(0, -2, 0), COLORS.Grass, M.Grass, PLAIN)
	newPart(
		F.Terrain,
		"OuterGround",
		Vector3.new(ArenaConfig.OUTER_SIZE, 4, ArenaConfig.OUTER_SIZE),
		lc(0, -2.1, 0),
		COLORS.Outer,
		M.Grass,
		with(PLAIN, { CanQuery = false })
	)

	local wallThickness, wallHeight = 6, 60
	for _, side in ipairs({ -1, 1 }) do
		local invisible = { Transparency = 1, CanQuery = false, CanTouch = false, CastShadow = false }
		newPart(F.Terrain, "BorderWallX", Vector3.new(wallThickness, wallHeight, MAP_HALF * 2 + 12), lc(side * (MAP_HALF + wallThickness / 2), wallHeight / 2, 0), COLORS.Grass, M.SmoothPlastic, invisible)
		newPart(F.Terrain, "BorderWallZ", Vector3.new(MAP_HALF * 2 + 12, wallHeight, wallThickness), lc(0, wallHeight / 2, side * (MAP_HALF + wallThickness / 2)), COLORS.Grass, M.SmoothPlastic, invisible)
	end

	-- Irregular patches of moss, mud and leaf litter so the ground never looks like one flat colour
	for index = 1, FOREST.Patches do
		local patch = pick(rng, COLORS.Patches)
		local diameter = rng:NextNumber(10, 30)
		newPart(
			F.Terrain,
			"Patch",
			Vector3.new(0.05, diameter, diameter * rng:NextNumber(0.6, 1)),
			lc(rng:NextNumber(-MAP_HALF + 8, MAP_HALF - 8), 0.03 + index * 0.003, rng:NextNumber(-MAP_HALF + 8, MAP_HALF - 8), rng:NextNumber(0, math.pi)) * UP,
			patch[1],
			patch[2],
			with(DECOR, { Shape = Enum.PartType.Cylinder })
		)
	end

	---------------------------------------------------------------- house
	local W, H, D = ArenaConfig.HOUSE_SIZE.X, ArenaConfig.HOUSE_SIZE.Y, ArenaConfig.HOUSE_SIZE.Z
	local houseZ = ArenaConfig.HOUSE_Z
	local frontZ = houseZ + D / 2
	local floorY = 1.4
	local topY = floorY + H

	newPart(F.House, "Foundation", Vector3.new(W + 2, floorY, D + 2), lc(0, floorY / 2, houseZ), COLORS.Stone, M.Cobblestone, PLAIN)
	newPart(F.House, "Body", Vector3.new(W, H, D), lc(0, floorY + H / 2, houseZ), COLORS.Wall, M.WoodPlanks, PLAIN)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			newPart(F.House, "CornerTrim", Vector3.new(1.3, H + 0.4, 1.3), lc(sx * W / 2, floorY + H / 2, houseZ + sz * D / 2), COLORS.Trim, M.Wood, DECOR)
		end
	end

	-- porch, door and windows face the gate
	newPart(F.House, "Porch", Vector3.new(14, floorY, 5), lc(0, floorY / 2, frontZ + 2.5), COLORS.Stone, M.Cobblestone, PLAIN)
	newPart(F.House, "Door", Vector3.new(5.4, 7.2, 0.5), lc(0, floorY + 3.6, frontZ + 0.15), COLORS.Door, M.Wood, DECOR)
	newPart(F.House, "DoorFrame", Vector3.new(6.4, 0.7, 0.7), lc(0, floorY + 7.4, frontZ + 0.2), COLORS.Trim, M.Wood, DECOR)
	for _, sx in ipairs({ -1, 1 }) do
		newPart(F.House, "PorchPost", Vector3.new(0.8, 7.5, 0.8), lc(sx * 6, floorY + 3.75, frontZ + 4.4), COLORS.Trim, M.Wood, PLAIN)
	end
	newPart(F.House, "PorchRoof", Vector3.new(14.6, 0.5, 6), lc(0, floorY + 7.75, frontZ + 3), COLORS.Roof, M.Slate, DECOR)

	local function boardedWindow(x, y, z, faceZ)
		local size = faceZ and Vector3.new(4.2, 3.2, 0.2) or Vector3.new(0.2, 3.2, 4.2)
		newPart(F.House, "WindowGlow", size, lc(x, y, z), COLORS.Window, M.Neon, DECOR)
		for _, offset in ipairs({ -0.7, 0.7 }) do
			local plankSize = faceZ and Vector3.new(5.2, 0.5, 0.3) or Vector3.new(0.3, 0.5, 5.2)
			local plankPos = faceZ and lc(x, y + offset, z + 0.15, 0) or lc(x + (x > 0 and 0.15 or -0.15), y + offset, z, 0)
			local tilt = faceZ and CFrame.Angles(0, 0, offset * 0.28) or CFrame.Angles(offset * 0.28, 0, 0)
			newPart(F.House, "WindowBoard", plankSize, plankPos * tilt, COLORS.Plank, M.Wood, DECOR)
		end
	end
	for _, sx in ipairs({ -1, 1 }) do
		boardedWindow(sx * 10.5, floorY + 7, frontZ + 0.05, true)
		for _, dz in ipairs({ -5, 5 }) do
			boardedWindow(sx * (W / 2 + 0.05), floorY + 7, houseZ + dz, false)
		end
	end

	-- gable roof, ridge along X
	local rise = 7
	local run = D / 2 + 1.5
	local slope = math.sqrt(run * run + rise * rise)
	local angle = math.atan2(rise, run)
	for _, side in ipairs({ 1, -1 }) do
		newPart(
			F.House,
			"RoofSlab",
			Vector3.new(W + 3, 0.7, slope + 0.6),
			origin * CFrame.new(0, topY + rise / 2, houseZ + side * run / 2) * CFrame.Angles(side * angle, 0, 0),
			COLORS.Roof,
			M.Slate,
			DECOR
		)
	end
	newPart(F.House, "RoofRidge", Vector3.new(W + 3.2, 0.6, 1.4), lc(0, topY + rise + 0.2, houseZ), COLORS.Trim, M.Wood, DECOR)
	for _, sx in ipairs({ -1, 1 }) do
		newWedge(F.House, "GableBack", Vector3.new(0.6, rise, D / 2), lc(sx * (W / 2 - 0.3), topY + rise / 2, houseZ - D / 4), COLORS.Wall, M.WoodPlanks, DECOR)
		newWedge(F.House, "GableFront", Vector3.new(0.6, rise, D / 2), lc(sx * (W / 2 - 0.3), topY + rise / 2, houseZ + D / 4, math.pi), COLORS.Wall, M.WoodPlanks, DECOR)
	end
	newPart(F.House, "Chimney", Vector3.new(3.4, 10, 3.4), lc(10, topY + 3.5, houseZ + 2), COLORS.Brick, M.Brick, DECOR)
	newPart(F.House, "ChimneyCap", Vector3.new(4.4, 0.6, 4.4), lc(10, topY + 8.6, houseZ + 2), COLORS.Stone, M.Cobblestone, DECOR)

	-- warm light spilling out of the house toward the compound
	local houseLight = newPart(F.House, "HouseLight", Vector3.new(0.4, 0.4, 0.4), lc(0, floorY + 9, frontZ + 3), COLORS.Lamp, M.SmoothPlastic, with(DECOR, { Transparency = 1 }))
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 196, 128)
	glow.Brightness = 1.5
	glow.Range = 36
	glow.Shadows = false
	glow.Parent = houseLight

	reserve(0, houseZ, 22)

	---------------------------------------------------------------- compound, fence and gate
	newPart(F.Compound, "CompoundGround", Vector3.new(HALF_X * 2, 0.24, HALF_Z * 2), lc(0, 0.02, 0), COLORS.CompoundGround, M.Ground, PLAIN)

	-- flagstones mark the walkway between the gate and the front door
	for step = 0, 10 do
		local z = GATE_Z - 2 - step * 3.6
		newPart(F.Compound, "Flagstone", Vector3.new(2.8, 0.2, 2.4), lc(rng:NextNumber(-0.6, 0.6), 0.2, z, rng:NextNumber(-0.25, 0.25)), Color3.fromRGB(122, 120, 116), M.Cobblestone, DECOR)
	end

	local function fenceRun(x1, z1, x2, z2)
		local length = math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2)
		local count = math.max(1, math.ceil(length / 5))
		local yaw = -math.atan2(z2 - z1, x2 - x1)
		local midX, midZ = (x1 + x2) / 2, (z1 + z2) / 2
		for index = 0, count do
			local t = index / count
			local height = 6.4 + rng:NextNumber(-0.5, 0.3)
			newPart(F.Compound, "FencePost", Vector3.new(0.9, height, 0.9), lc(x1 + (x2 - x1) * t, height / 2, z1 + (z2 - z1) * t), COLORS.FencePost, M.Wood, PLAIN)
		end
		for _, railY in ipairs({ 2.1, 4.9 }) do
			newPart(F.Compound, "FenceRail", Vector3.new(length, 0.55, 0.4), lc(midX, railY, midZ, yaw), COLORS.Fence, M.WoodPlanks, DECOR)
		end
		-- invisible wall so nobody can jump the fence
		newPart(F.Compound, "FenceCollider", Vector3.new(length + 1, 16, 1.4), lc(midX, 8, midZ, yaw), COLORS.Fence, M.SmoothPlastic, { Transparency = 1, CanTouch = false, CastShadow = false })
	end

	local gateGap = GATE_HALF + 2.4
	fenceRun(-HALF_X, -HALF_Z, HALF_X, -HALF_Z)
	fenceRun(-HALF_X, -HALF_Z, -HALF_X, HALF_Z)
	fenceRun(HALF_X, -HALF_Z, HALF_X, HALF_Z)
	fenceRun(-HALF_X, GATE_Z, -gateGap, GATE_Z)
	fenceRun(gateGap, GATE_Z, HALF_X, GATE_Z)

	for _, sx in ipairs({ -1, 1 }) do
		newPart(F.Compound, "GatePillar", Vector3.new(2.4, 13, 2.4), lc(sx * (GATE_HALF + 1.2), 6.5, GATE_Z), COLORS.Stone, M.Cobblestone, PLAIN)
		newPart(F.Compound, "GatePillarCap", Vector3.new(3.2, 0.8, 3.2), lc(sx * (GATE_HALF + 1.2), 13.4, GATE_Z), COLORS.Trim, M.Wood, DECOR)
	end
	local lintel = newPart(F.Compound, "GateLintel", Vector3.new(GATE_HALF * 2 + 4.8, 1.8, 1.6), lc(0, 12, GATE_Z), COLORS.Trim, M.Wood, PLAIN)
	for _, face in ipairs({ Enum.NormalId.Back, Enum.NormalId.Front }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0.3
		gui.Parent = lintel
		local text = Instance.new("TextLabel")
		text.BackgroundTransparency = 1
		text.Size = UDim2.fromScale(1, 1)
		text.Font = Enum.Font.GothamBlack
		text.Text = "THE LAST HOUSE"
		text.TextColor3 = Color3.fromRGB(236, 224, 196)
		text.TextScaled = true
		text.Parent = gui
	end

	local doors = {}
	for _, sx in ipairs({ -1, 1 }) do
		local door = newPart(F.Compound, "GateDoor", Vector3.new(GATE_HALF - 0.1, 9.6, 0.9), lc(sx * GATE_HALF / 2, 4.9, GATE_Z), COLORS.GateDoor, M.Metal, PLAIN)
		CollectionService:AddTag(door, "GateDoor")
		door:SetAttribute("BaseColor", COLORS.GateDoor)
		doors[#doors + 1] = door
		for _, y in ipairs({ 2, 5, 8 }) do
			newPart(F.Compound, "GateBoard", Vector3.new(GATE_HALF - 0.9, 0.9, 0.3), lc(sx * GATE_HALF / 2, y, GATE_Z + 0.55), COLORS.Plank, M.Wood, DECOR)
		end
		newPart(F.Compound, "GateStripe", Vector3.new(GATE_HALF - 0.9, 0.35, 0.2), lc(sx * GATE_HALF / 2, 9.2, GATE_Z + 0.5), COLORS.Hazard, M.SmoothPlastic, DECOR)
	end

	local function lantern(x, z)
		newPart(F.Compound, "LanternPole", Vector3.new(9, 0.5, 0.5), lc(x, 4.5, z) * UP, Color3.fromRGB(48, 52, 60), M.Metal, with(PLAIN, { Shape = Enum.PartType.Cylinder }))
		local lamp = newPart(F.Compound, "LanternLamp", Vector3.new(1.3, 1.3, 1.3), lc(x, 9.4, z), COLORS.Lamp, M.Neon, DECOR)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 214, 150)
		light.Brightness = 1.3
		light.Range = 38
		light.Shadows = false
		light.Parent = lamp
		reserve(x, z, 1.5)
	end
	lantern(-14, GATE_Z + 8)
	lantern(14, GATE_Z + 8)
	lantern(-HALF_X - 4, GATE_Z + 2)
	lantern(HALF_X + 4, GATE_Z + 2)
	lantern(-HALF_X - 4, -HALF_Z - 2)
	lantern(HALF_X + 4, -HALF_Z - 2)

	---------------------------------------------------------------- forest builders
	local function buildPine(x, z, scale, tint)
		local model = Instance.new("Model")
		model.Name = "Pine"
		local base = lc(x, 0, z, rng:NextNumber(0, math.pi * 2))
		local trunkHeight = 8 * scale
		newPart(model, "Trunk", Vector3.new(trunkHeight, 1.5 * scale, 1.5 * scale), base * CFrame.new(0, trunkHeight / 2, 0) * UP, COLORS.Bark, M.Wood, with(PLAIN, { Shape = Enum.PartType.Cylinder }))
		for index, tier in ipairs(PINE_TIERS) do
			newPart(
				model,
				"Foliage" .. index,
				Vector3.new(tier.t * scale, tier.d * scale, tier.d * scale),
				base * CFrame.new(0, tier.y * scale, 0) * UP,
				tint:Lerp(Color3.new(1, 1, 1), 0.05 * (index - 1)),
				M.Plastic,
				with(DECOR, { Shape = Enum.PartType.Cylinder })
			)
		end
		model.Parent = F.Trees
	end

	local function buildDeadTree(x, z)
		local model = Instance.new("Model")
		model.Name = "DeadTree"
		local base = lc(x, 0, z, rng:NextNumber(0, math.pi * 2))
		local height = rng:NextNumber(9, 14)
		local radius = rng:NextNumber(0.7, 1)
		newPart(model, "Trunk", Vector3.new(height, radius * 2, radius * 2), base * CFrame.new(0, height / 2, 0) * UP, COLORS.BarkDark, M.Wood, with(PLAIN, { Shape = Enum.PartType.Cylinder }))
		for _ = 1, rng:NextInteger(3, 5) do
			local length = rng:NextNumber(2.5, 5)
			newPart(
				model,
				"Branch",
				Vector3.new(length, 0.35, 0.35),
				base * CFrame.new(0, height * rng:NextNumber(0.45, 0.95), 0) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0) * CFrame.Angles(0, 0, rng:NextNumber(0.4, 0.9)) * CFrame.new(length / 2, 0, 0),
				COLORS.BarkDark,
				M.Wood,
				with(DECOR, { Shape = Enum.PartType.Cylinder })
			)
		end
		model.Parent = F.Trees
	end

	local function buildLog(x, z, length, radius, yaw)
		local model = Instance.new("Model")
		model.Name = "FallenLog"
		local base = lc(x, 0, z, yaw)
		newPart(model, "Log", Vector3.new(length, radius * 2, radius * 2), base * CFrame.new(0, radius * 0.9, 0), COLORS.Bark, M.Wood, with(PLAIN, { Shape = Enum.PartType.Cylinder }))
		if rng:NextNumber() < 0.5 then
			newPart(model, "Moss", Vector3.new(length * 0.5, 0.2, radius * 1.3), base * CFrame.new(rng:NextNumber(-length * 0.2, length * 0.2), radius * 1.8, 0), COLORS.Moss, M.Grass, DECOR)
		end
		model.Parent = F.Logs
	end

	local function buildStump(x, z)
		local model = Instance.new("Model")
		model.Name = "Stump"
		local radius = rng:NextNumber(0.9, 1.5)
		newPart(model, "Stump", Vector3.new(rng:NextNumber(1.2, 2), radius * 2, radius * 2), lc(x, 0.8, z) * UP, COLORS.Bark, M.Wood, with(PLAIN, { Shape = Enum.PartType.Cylinder }))
		model.Parent = F.Logs
	end

	local function buildBush(x, z, scale, dead)
		local model = Instance.new("Model")
		model.Name = "Bush"
		local color = dead and COLORS.BushDead or pick(rng, COLORS.Bushes)
		for _ = 1, rng:NextInteger(2, 3) do
			local diameter = rng:NextNumber(2.4, 4.2) * scale
			newPart(
				model,
				"Leaves",
				Vector3.new(diameter, diameter * 0.85, diameter),
				lc(x + rng:NextNumber(-1.4, 1.4) * scale, diameter * 0.32, z + rng:NextNumber(-1.4, 1.4) * scale),
				color:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.18)),
				M.Plastic,
				with(DECOR, { Shape = Enum.PartType.Ball })
			)
		end
		model.Parent = F.Bushes
	end

	local function buildRock(x, z, size)
		local model = Instance.new("Model")
		model.Name = "Rock"
		local color = pick(rng, COLORS.Rocks)
		local base = lc(x, 0, z, rng:NextNumber(0, math.pi * 2))
		local function chunk(offsetX, offsetZ, chunkSize)
			newPart(
				model,
				"Chunk",
				Vector3.new(chunkSize * rng:NextNumber(1, 1.4), chunkSize * rng:NextNumber(0.6, 0.9), chunkSize * rng:NextNumber(0.9, 1.3)),
				base * CFrame.new(offsetX, chunkSize * 0.3, offsetZ) * CFrame.Angles(rng:NextNumber(-0.25, 0.25), rng:NextNumber(0, math.pi), rng:NextNumber(-0.25, 0.25)),
				color:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.15)),
				M.Slate,
				PLAIN
			)
		end
		chunk(0, 0, size)
		for _ = 1, rng:NextInteger(0, 2) do
			chunk(rng:NextNumber(-size, size) * 0.8, rng:NextNumber(-size, size) * 0.8, size * rng:NextNumber(0.35, 0.6))
		end
		model.Parent = F.Rocks
	end

	local function buildVehicle(x, z, yaw, spec)
		local model = Instance.new("Model")
		model.Name = spec.Name
		local base = lc(x, 0, z, yaw)
		local color = pick(rng, COLORS.Cars)
		local clearance = spec.WheelR * 0.65
		newPart(model, "Body", Vector3.new(spec.L, spec.H, spec.W), base * CFrame.new(0, clearance + spec.H / 2, 0), color, M.CorrodedMetal, PLAIN)
		if spec.CabH > 0 then
			local cabinY = clearance + spec.H + spec.CabH / 2
			newPart(model, "Cabin", Vector3.new(spec.CabL, spec.CabH, spec.W - 0.8), base * CFrame.new(-spec.L * 0.08, cabinY, 0), color, M.CorrodedMetal, PLAIN)
			newPart(model, "Windows", Vector3.new(spec.CabL - 0.5, spec.CabH * 0.5, spec.W - 0.6), base * CFrame.new(-spec.L * 0.08, cabinY + spec.CabH * 0.1, 0), COLORS.Glass, M.Glass, DECOR)
		else
			for index = -3, 3 do
				newPart(model, "Windows", Vector3.new(2.2, 1.6, spec.W + 0.1), base * CFrame.new(index * 2.8, clearance + spec.H * 0.62, 0), COLORS.Glass, M.Glass, DECOR)
			end
		end
		for _, wx in ipairs({ -spec.L * 0.32, spec.L * 0.32 }) do
			for _, wz in ipairs({ -(spec.W / 2 - 0.1), spec.W / 2 - 0.1 }) do
				newPart(model, "Wheel", Vector3.new(0.9, spec.WheelR * 2, spec.WheelR * 2), base * CFrame.new(wx, spec.WheelR, wz) * CFrame.Angles(0, math.pi / 2, 0), COLORS.Tire, M.SmoothPlastic, with(DECOR, { Shape = Enum.PartType.Cylinder }))
			end
		end
		model.Parent = F.Vehicles
	end

	local function buildBrokenFence(x, z, yaw)
		local model = Instance.new("Model")
		model.Name = "BrokenFence"
		local count = rng:NextInteger(3, 5)
		local base = lc(x, 0, z, yaw)
		for index = 0, count - 1 do
			local height = rng:NextNumber(0.55, 1) * 6
			local lean = index == count - 1 and rng:NextNumber(0.6, 1.1) or rng:NextNumber(-0.12, 0.12)
			newPart(model, "Post", Vector3.new(0.8, height, 0.8), base * CFrame.new(index * 5, 0, 0) * CFrame.Angles(0, 0, lean) * CFrame.new(0, height / 2, 0), COLORS.FencePost, M.Wood, PLAIN)
			reserve(x + math.cos(yaw) * index * 5, z - math.sin(yaw) * index * 5, 1.2)
			if index < count - 1 and rng:NextNumber() < 0.7 then
				for _, railY in ipairs({ 2.1, 4.6 }) do
					if rng:NextNumber() < 0.7 then
						newPart(model, "Rail", Vector3.new(5, 0.5, 0.35), base * CFrame.new(index * 5 + 2.5, railY, 0) * CFrame.Angles(0, 0, rng:NextNumber(-0.25, 0.1)), COLORS.Fence, M.WoodPlanks, DECOR)
					end
				end
			elseif rng:NextNumber() < 0.6 then
				newPart(model, "FallenRail", Vector3.new(5, 0.5, 0.35), base * CFrame.new(index * 5 + 2.5, 0.25, rng:NextNumber(-1.5, 1.5)) * CFrame.Angles(0, rng:NextNumber(-0.5, 0.5), 0), COLORS.Fence, M.WoodPlanks, DECOR)
			end
		end
		model.Parent = F.Fences
	end

	local debrisBuilders = {
		function(x, z)
			local model = Instance.new("Model")
			model.Name = "Barrel"
			local diameter = rng:NextNumber(2, 2.4)
			local upright = rng:NextNumber() < 0.7
			local cframe = upright and lc(x, 1.6, z) * UP or lc(x, diameter / 2, z, rng:NextNumber(0, math.pi))
			newPart(model, "Barrel", Vector3.new(3.2, diameter, diameter), cframe, pick(rng, COLORS.Barrels), M.CorrodedMetal, with(PLAIN, { Shape = Enum.PartType.Cylinder }))
			model.Parent = F.Debris
			reserve(x, z, 1.6)
		end,
		function(x, z)
			local model = Instance.new("Model")
			model.Name = "Crate"
			newPart(model, "Crate", Vector3.new(3, 3, 3), lc(x, 1.5, z, rng:NextNumber(0, math.pi)), COLORS.Plank, M.WoodPlanks, PLAIN)
			model.Parent = F.Debris
			reserve(x, z, 2.2)
		end,
		function(x, z)
			local model = Instance.new("Model")
			model.Name = "Tire"
			newPart(model, "Tire", Vector3.new(0.9, 2.8, 2.8), lc(x, 0.45, z) * UP, COLORS.Tire, M.SmoothPlastic, with(DECOR, { Shape = Enum.PartType.Cylinder }))
			model.Parent = F.Debris
		end,
		function(x, z)
			local model = Instance.new("Model")
			model.Name = "Planks"
			for _ = 1, rng:NextInteger(2, 4) do
				newPart(model, "Plank", Vector3.new(rng:NextNumber(3.5, 5.5), 0.25, 0.7), lc(x + rng:NextNumber(-1.2, 1.2), 0.15, z + rng:NextNumber(-1.2, 1.2), rng:NextNumber(0, math.pi)), COLORS.Plank, M.Wood, DECOR)
			end
			model.Parent = F.Debris
		end,
		function(x, z)
			local model = Instance.new("Model")
			model.Name = "RoadSign"
			local base = lc(x, 0, z, rng:NextNumber(0, math.pi * 2))
			newPart(model, "Pole", Vector3.new(7, 0.35, 0.35), base * CFrame.new(0, 3.5, 0) * UP, Color3.fromRGB(70, 74, 82), M.Metal, with(DECOR, { Shape = Enum.PartType.Cylinder }))
			newPart(model, "Plate", Vector3.new(3, 2, 0.2), base * CFrame.new(0, 6.2, 0) * CFrame.Angles(0, 0, rng:NextNumber(-0.35, 0.35)), rng:NextNumber() < 0.5 and COLORS.Hazard or Color3.fromRGB(176, 64, 56), M.Metal, DECOR)
			model.Parent = F.Debris
		end,
		function(x, z)
			local model = Instance.new("Model")
			model.Name = "Backpack"
			local base = lc(x, 0, z, rng:NextNumber(0, math.pi * 2))
			newPart(model, "Bag", Vector3.new(2.2, 1.4, 1.1), base * CFrame.new(0, 0.7, 0), pick(rng, COLORS.Cloth), M.Fabric, DECOR)
			newPart(model, "Strap", Vector3.new(0.3, 1.5, 1.2), base * CFrame.new(0.4, 0.75, 0), Color3.fromRGB(36, 36, 40), M.Fabric, DECOR)
			model.Parent = F.Debris
		end,
	}

	local function buildCamp(x, z)
		local model = Instance.new("Model")
		model.Name = "AbandonedCamp"
		local base = lc(x, 0, z, rng:NextNumber(0, math.pi * 2))
		for index = 1, 7 do
			local angle = index / 7 * math.pi * 2
			newPart(model, "FireStone", Vector3.new(0.9, 0.7, 0.8), base * CFrame.new(math.cos(angle) * 1.3, 0.3, math.sin(angle) * 1.3) * CFrame.Angles(0, angle, 0), COLORS.Rocks[2], M.Slate, DECOR)
		end
		local embers = newPart(model, "Embers", Vector3.new(1.4, 0.3, 1.4), base * CFrame.new(0, 0.2, 0), Color3.fromRGB(255, 120, 40), M.Neon, DECOR)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 150, 70)
		light.Brightness = 0.9
		light.Range = 22
		light.Shadows = false
		light.Parent = embers
		for _, side in ipairs({ -1, 1 }) do
			newPart(model, "Seat", Vector3.new(3.4, 0.9, 0.9), base * CFrame.new(side * 3, 0.45, side * 0.5) * CFrame.Angles(0, math.pi / 2 + side * 0.2, 0), COLORS.Bark, M.Wood, with(DECOR, { Shape = Enum.PartType.Cylinder }))
		end
		local cloth = pick(rng, COLORS.Cloth)
		for _, side in ipairs({ -1, 1 }) do
			newPart(model, "TentPanel", Vector3.new(0.2, 4.4, 5.6), base * CFrame.new(-6.5 + side * 1.4, 1.7, 0) * CFrame.Angles(0, 0, side * -0.62), cloth, M.Fabric, DECOR)
		end
		model.Parent = F.Camps
		reserve(x, z, 4)
		addCover(x - 6, z, 3)
	end

	---------------------------------------------------------------- place the forest
	for _ = 1, FOREST.Vehicles do
		local spec = pick(rng, VEHICLES)
		local radius = math.max(spec.L, spec.W) / 2 + 1
		local x, z = findSpot(radius, FOREST_LIMIT - 8, 14, 200, false)
		if x then
			buildVehicle(x, z, rng:NextNumber(0, math.pi * 2), spec)
			reserve(x, z, radius)
			addCover(x, z, radius)
		end
	end

	for _ = 1, FOREST.Camps do
		local x, z = findSpot(8, FOREST_LIMIT - 10, 60, 300, false)
		if x then
			buildCamp(x, z)
		end
	end

	for _ = 1, FOREST.BrokenFences do
		local x, z = findSpot(9, FOREST_LIMIT - 10, 16, 200, false)
		if x then
			buildBrokenFence(x, z, rng:NextNumber(0, math.pi * 2))
		end
	end

	for _ = 1, FOREST.Rocks do
		local size = rng:NextNumber(1.8, 5.5)
		if rng:NextNumber() < 0.08 then
			size = rng:NextNumber(7, 10)
		end
		local x, z = findSpot(size * 0.9, FOREST_LIMIT, 8, 100, false)
		if x then
			buildRock(x, z, size)
			reserve(x, z, size * 0.9)
			addCover(x, z, size * 0.9)
		end
	end

	for _ = 1, FOREST.Logs do
		local length, radius = rng:NextNumber(8, 16), rng:NextNumber(0.8, 1.3)
		local x, z = findSpot(length / 2 + 1, FOREST_LIMIT, 10, 100, false)
		if x then
			buildLog(x, z, length, radius, rng:NextNumber(0, math.pi))
			reserve(x, z, length / 2)
			addCover(x, z, length / 2)
		end
	end
	for _ = 1, 10 do
		local x, z = findSpot(2, FOREST_LIMIT, 8, 60, false)
		if x then
			buildStump(x, z)
			reserve(x, z, 1.6)
		end
	end

	for _ = 1, FOREST.DeadTrees do
		local x, z = findSpot(2.5, FOREST_LIMIT, 10, 100, false)
		if x then
			buildDeadTree(x, z)
			reserve(x, z, 2)
			addCover(x, z, 1.6)
		end
	end

	for _ = 1, FOREST.Pines do
		local scale = 0.8 + rng:NextNumber() ^ 2 * 1.0
		local x, z = findSpot(2.2 * scale + 1, FOREST_LIMIT, 6 + 3 * scale, 60, false)
		if x then
			buildPine(x, z, scale, pick(rng, COLORS.Pines))
			reserve(x, z, 2.2 * scale + 1)
			addCover(x, z, 2.2 * scale)
		end
	end

	for _ = 1, FOREST.Bushes do
		local scale = rng:NextNumber(0.8, 1.5)
		local x, z = findSpot(1.5 * scale, FOREST_LIMIT, 4, 40, true)
		if x then
			buildBush(x, z, scale, rng:NextNumber() < 0.15)
			addCover(x, z, 2 * scale)
		end
	end

	for _ = 1, FOREST.Debris do
		local x, z = findSpot(2.5, FOREST_LIMIT, 8, 60, false)
		if x then
			pick(rng, debrisBuilders)(x, z)
		end
	end

	-- A wall of oversized pines along the border keeps the forest endless without costing much
	for side = 1, 4 do
		local along = -MAP_HALF + 6
		while along < MAP_HALF - 6 do
			local scale = rng:NextNumber(2.1, 2.8)
			local inset = MAP_HALF - rng:NextNumber(5, 10)
			local x, z
			if side == 1 then
				x, z = along, -inset
			elseif side == 2 then
				x, z = along, inset
			elseif side == 3 then
				x, z = -inset, along
			else
				x, z = inset, along
			end
			buildPine(x, z, scale, pick(rng, COLORS.Pines))
			along += FOREST.BorderPineSpacing * rng:NextNumber(0.85, 1.15)
		end
	end

	---------------------------------------------------------------- invisible spawn zones
	-- Each zone sits just behind a piece of cover as seen from the house, so groups appear to
	-- step out from behind trees, rocks, logs, wrecks and bushes.
	local zoneData = {}
	local function zoneAllowed(x, z)
		if math.abs(x) > SPAWN.ZONE_LIMIT or math.abs(z) > SPAWN.ZONE_LIMIT then
			return false
		end
		if rectDistance(x, z) < SPAWN.MIN_FROM_COMPOUND then
			return false
		end
		for _, zone in ipairs(zoneData) do
			local dx, dz = x - zone.Local.X, z - zone.Local.Z
			if dx * dx + dz * dz < SPAWN.ZONE_SPACING * SPAWN.ZONE_SPACING then
				return false
			end
		end
		return isFree(x, z, 3.5)
	end
	local function addZone(x, z)
		zoneData[#zoneData + 1] = { Local = Vector3.new(x, 0, z), Angle = math.atan2(z, x) }
	end

	for index = #covers, 2, -1 do
		local other = rng:NextInteger(1, index)
		covers[index], covers[other] = covers[other], covers[index]
	end
	for _, cover in ipairs(covers) do
		if #zoneData >= SPAWN.ZONE_COUNT then
			break
		end
		local away = math.atan2(cover.z, cover.x)
		for attempt = 1, 5 do
			local angle = away + (attempt == 1 and 0 or rng:NextNumber(-0.5, 0.5))
			local distance = cover.r + rng:NextNumber(3.5, 6)
			local x = cover.x + math.cos(angle) * distance
			local z = cover.z + math.sin(angle) * distance
			if zoneAllowed(x, z) then
				addZone(x, z)
				break
			end
		end
	end
	for _ = 1, 400 do
		if #zoneData >= 12 then
			break
		end
		local x, z = rng:NextNumber(-SPAWN.ZONE_LIMIT, SPAWN.ZONE_LIMIT), rng:NextNumber(-SPAWN.ZONE_LIMIT, SPAWN.ZONE_LIMIT)
		if zoneAllowed(x, z) then
			addZone(x, z)
		end
	end

	local zones = {}
	for index, data in ipairs(zoneData) do
		local part = newPart(
			F.SpawnZones,
			"ZombieSpawnZone" .. index,
			Vector3.new(10, 0.2, 10),
			lc(data.Local.X, 0.1, data.Local.Z),
			Color3.fromRGB(255, 60, 60),
			M.SmoothPlastic,
			{ Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }
		)
		CollectionService:AddTag(part, "ZombieSpawnZone")
		zones[index] = {
			Part = part,
			Position = origin:PointToWorldSpace(data.Local),
			Local = data.Local,
			Angle = data.Angle,
			LastWave = -10,
		}
	end

	---------------------------------------------------------------- player spawn
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "ArenaSpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.CFrame = lc(ArenaConfig.PLAYER_SPAWN.X, 0.5, ArenaConfig.PLAYER_SPAWN.Z, math.pi)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.CanQuery = false
	spawn.CanTouch = false
	spawn.Parent = F.Compound

	return {
		Id = id,
		Folder = root,
		Origin = origin,
		Seed = seed,
		Turrets = F.Turrets,
		Zombies = F.Zombies,
		SpawnLocation = spawn,
		SpawnZones = zones,
		Obstacles = { F.Trees, F.Rocks, F.Logs, F.Vehicles, F.Compound, F.House, F.Fences, F.Debris },
		Gate = {
			Doors = doors,
			Lintel = lintel,
			Center = origin:PointToWorldSpace(Vector3.new(0, 4.5, GATE_Z)),
		},
	}
end

return ArenaBuilder
