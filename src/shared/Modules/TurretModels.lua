local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArenaConfig = require(ReplicatedStorage.Config.ArenaConfig)

--[[
	Placeholder turret model shared by the server (real turrets) and the client (placement
	ghost), so both measure the same footprint. The model stands on the ground at the origin
	(Y = 0). Barrels and housing live in the "Head" model, which rotates to aim.
]]
local TurretModels = {}

local GUNMETAL = Color3.fromRGB(31, 33, 38)
local DARK = Color3.fromRGB(12, 12, 14)
local BARREL_COUNT = 6
local BARREL_LENGTH = 3
local HEAD_HEIGHT = 3.5

local footprints = {}

local function createPart(parent, name, size, cframe, color)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.Metal
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Returns the model and its rotating head. The primary part is the base.
function TurretModels.Build(config)
	local scale = config.Scale or 1
	local model = Instance.new("Model")
	model.Name = config.Id or "Turret"

	local base = createPart(model, "Base", Vector3.new(4, 1, 4) * scale, CFrame.new(0, 0.5 * scale, 0), GUNMETAL)
	model.PrimaryPart = base
	createPart(model, "Pedestal", Vector3.new(2, 2, 2) * scale, CFrame.new(0, 2 * scale, 0), DARK)

	local head = Instance.new("Model")
	head.Name = "Head"
	head.Parent = model
	local housing = createPart(
		head,
		"Housing",
		Vector3.new(2, 1.6, 3) * scale,
		CFrame.new(0, HEAD_HEIGHT * scale, 0),
		GUNMETAL
	)
	head.PrimaryPart = housing

	for i = 0, BARREL_COUNT - 1 do
		local angle = 2 * math.pi * i / BARREL_COUNT
		local barrel = createPart(
			head,
			"Barrel" .. i,
			Vector3.new(BARREL_LENGTH, 0.36, 0.36) * scale,
			housing.CFrame
				* CFrame.new(0.35 * math.cos(angle) * scale, 0.35 * math.sin(angle) * scale, (-BARREL_LENGTH / 2 - 1.5) * scale)
				* CFrame.Angles(0, math.pi / 2, 0),
			DARK
		)
		barrel.Shape = Enum.PartType.Cylinder
	end

	-- a glowing sight on top keeps the dark turret readable at night
	local sight = createPart(head, "Sight", Vector3.new(0.5, 0.25, 1.2) * scale, housing.CFrame * CFrame.new(0, 0.9 * scale, -0.2 * scale), Color3.fromRGB(70, 220, 255))
	sight.Material = Enum.Material.Neon

	return model, head
end

-- Grid cells (per side) the turret occupies: the configured size class, raised when the
-- static part of the real model (everything outside the rotating head) is wider than it.
function TurretModels.GetFootprint(config)
	local cached = footprints[config.Id]
	if cached then
		return cached
	end

	local model, head = TurretModels.Build(config)
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") and not descendant:IsDescendantOf(head) then
			local position, half = descendant.Position, descendant.Size / 2
			minX = math.min(minX, position.X - half.X)
			maxX = math.max(maxX, position.X + half.X)
			minZ = math.min(minZ, position.Z - half.Z)
			maxZ = math.max(maxZ, position.Z + half.Z)
		end
	end
	model:Destroy()

	local extent = math.max(maxX - minX, maxZ - minZ)
	local cells = math.max(config.Footprint or 1, math.ceil(extent / ArenaConfig.CELL - 0.001))
	if cells > 3 then
		warn(("TurretModels: %s needs %d cells, capped at 3"):format(tostring(config.Id), cells))
		cells = 3
	end

	footprints[config.Id] = cells
	return cells
end

return TurretModels
