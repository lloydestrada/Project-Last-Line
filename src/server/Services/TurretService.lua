local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TurretConfig = require(ReplicatedStorage.Config.TurretConfig)
local TurretModels = require(ReplicatedStorage.Modules.TurretModels)

--[[
	Turrets. Each one turns toward the nearest zombie in range and fires hitscan shots that
	damage the zombie's Humanoid. The model comes from TurretModels (shared with the client's
	placement ghost). Zombies are found by the "Zombie" CollectionService tag.
]]
local TurretService = {}

local ZOMBIE_TAG = "Zombie"
local MUZZLE_DISTANCE = 4.5
local AIM_TOLERANCE = 0.98 -- dot product that counts as on target
local TRACER_LIFETIME = 0.05

local turrets = {}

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
	local muzzle = (aimed * CFrame.new(0, 0, -MUZZLE_DISTANCE * turret.Scale)).Position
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

-- Places a turret standing on the ground at `position`. Returns the turret's model.
function TurretService.Deploy(position, config, parent)
	config = config or TurretConfig.Odin
	local scale = config.Scale or 1

	local model, head = TurretModels.Build(config)
	model:PivotTo(CFrame.new(position + Vector3.new(0, 0.5 * scale, 0)))
	model.Parent = parent or Workspace
	table.insert(turrets, {
		Model = model,
		Head = head,
		Config = config,
		Scale = scale,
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
