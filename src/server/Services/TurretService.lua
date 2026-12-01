local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TurretConfig = require(ReplicatedStorage.Config.TurretConfig)

--[[
	Example turret. Builds a placeholder model, turns toward the nearest zombie in range,
	and fires hitscan shots that damage the zombie's Humanoid.
	Zombies are found by the "Zombie" CollectionService tag.
]]
local TurretService = {}

local ZOMBIE_TAG = "Zombie"
local GUNMETAL = Color3.fromRGB(31, 33, 38)
local DARK = Color3.fromRGB(12, 12, 14)
local BARREL_COUNT = 6
local BARREL_LENGTH = 3
local MUZZLE_DISTANCE = 4.5
local HEAD_HEIGHT = 3.5
local AIM_TOLERANCE = 0.98 -- dot product that counts as on target
local TRACER_LIFETIME = 0.05

local turrets = {}

local function createPart(parent, name, size, cframe, color)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.Metal
	part.Anchored = true
	part.Parent = parent
	return part
end

local function buildTurret(position)
	local model = Instance.new("Model")
	model.Name = "OdinTurret"

	createPart(model, "Base", Vector3.new(4, 1, 4), CFrame.new(position + Vector3.new(0, 0.5, 0)), GUNMETAL)
	createPart(model, "Pedestal", Vector3.new(2, 2, 2), CFrame.new(position + Vector3.new(0, 2, 0)), DARK)

	local head = Instance.new("Model")
	head.Name = "Head"
	head.Parent = model
	local housing = createPart(head, "Housing", Vector3.new(2, 1.6, 3), CFrame.new(position + Vector3.new(0, HEAD_HEIGHT, 0)), GUNMETAL)
	head.PrimaryPart = housing

	for i = 0, BARREL_COUNT - 1 do
		local angle = 2 * math.pi * i / BARREL_COUNT
		local barrel = createPart(
			head,
			"Barrel" .. i,
			Vector3.new(BARREL_LENGTH, 0.36, 0.36),
			housing.CFrame * CFrame.new(0.35 * math.cos(angle), 0.35 * math.sin(angle), -BARREL_LENGTH / 2 - 1.5) * CFrame.Angles(0, math.pi / 2, 0),
			DARK
		)
		barrel.Shape = Enum.PartType.Cylinder
	end

	return model, head
end

local function isAlive(zombie)
	local humanoid = zombie.Parent and zombie:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function isInRange(zombie, origin, range)
	local root = zombie:FindFirstChild("HumanoidRootPart")
	return root ~= nil and (root.Position - origin).Magnitude <= range
end

local function findTarget(origin, range)
	local best, bestDistance = nil, range
	for _, zombie in ipairs(CollectionService:GetTagged(ZOMBIE_TAG)) do
		if isAlive(zombie) and isInRange(zombie, origin, range) then
			local distance = (zombie.HumanoidRootPart.Position - origin).Magnitude
			if distance < bestDistance then
				best, bestDistance = zombie, distance
			end
		end
	end
	return best
end

local function spawnTracer(from, to)
	local distance = (to - from).Magnitude
	local tracer = Instance.new("Part")
	tracer.Anchored = true
	tracer.CanCollide = false
	tracer.CanQuery = false
	tracer.CanTouch = false
	tracer.Material = Enum.Material.Neon
	tracer.Color = Color3.fromRGB(255, 220, 120)
	tracer.Size = Vector3.new(0.1, 0.1, distance)
	tracer.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -distance / 2)
	tracer.Parent = Workspace
	Debris:AddItem(tracer, TRACER_LIFETIME)
end

local function updateTurret(turret, dt)
	local config = turret.Config
	local pivot = turret.Head:GetPivot()
	local origin = pivot.Position

	if not turret.Target or not isAlive(turret.Target) or not isInRange(turret.Target, origin, config.Range) then
		turret.Target = findTarget(origin, config.Range)
	end
	local target = turret.Target
	if not target then
		return
	end

	-- yaw only, so the turret turns on the ground plane
	local aimPoint = Vector3.new(target.HumanoidRootPart.Position.X, origin.Y, target.HumanoidRootPart.Position.Z)
	local goal = CFrame.lookAt(origin, aimPoint)
	turret.Head:PivotTo(pivot:Lerp(goal, math.min(1, dt * config.TurnSpeed)))

	turret.Cooldown -= dt
	if turret.Cooldown > 0 then
		return
	end

	local aimed = turret.Head:GetPivot()
	if aimed.LookVector:Dot((aimPoint - aimed.Position).Unit) < AIM_TOLERANCE then
		return
	end

	turret.Cooldown = 1 / config.FireRate
	local muzzle = (aimed * CFrame.new(0, 0, -MUZZLE_DISTANCE)).Position
	target:FindFirstChildOfClass("Humanoid"):TakeDamage(config.Damage)
	spawnTracer(muzzle, target.HumanoidRootPart.Position)
end

local function step(dt)
	for i = #turrets, 1, -1 do
		local turret = turrets[i]
		if not turret.Model.Parent then
			table.remove(turrets, i)
		else
			updateTurret(turret, dt)
		end
	end
end

-- Places a turret on the ground at `position`. Returns the turret's model.
function TurretService.Deploy(position, config)
	local model, head = buildTurret(position)
	model.Parent = Workspace
	table.insert(turrets, {
		Model = model,
		Head = head,
		Config = config or TurretConfig.Odin,
		Target = nil,
		Cooldown = 0,
	})
	return model
end

function TurretService.Initialize()
	RunService.Heartbeat:Connect(step)
	print("Turret Service Initialized!")
end

return TurretService
