local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local PathfindingService = game:GetService("PathfindingService")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ArenaConfig = require(ReplicatedStorage.Config.ArenaConfig)
local ArenaService = require(script.Parent.ArenaService)

--[[
	Zombies. They ignore players and only care about the gate: each zombie picks its own
	spot in front of the gate and walks there through the forest using PathfindingService.
	Nothing steers them along fixed lanes - they leave the forest wherever the wave spawned
	them and route around trees, rocks, wrecks and the fence on their own.

	A zombie walks straight at its spot when the line is clear (cheap), otherwise it follows
	a computed path. Path requests are capped so a big wave does not stall the server.
	Zombies carry the "Zombie" tag, which the turrets use to find targets.
]]
local ZombieService = {}

ZombieService.ZombieDied = Instance.new("BindableEvent") -- (arena)

local ZOMBIE_TAG = "Zombie"
local COLLISION_GROUP = "Zombies"
local GATE_HALF = ArenaConfig.GATE_HALF
local GATE_Z = ArenaConfig.GATE_Z

local THINK_INTERVAL = 0.2
local MAX_CONCURRENT_PATHS = 4
local PATH_PARAMS = {
	AgentRadius = 2,
	AgentHeight = 5.5,
	AgentCanJump = false,
	AgentCanClimb = false,
	WaypointSpacing = 10,
}
local WAYPOINT_REACHED = 3.2
local DIRECT_DISTANCE = 14
local STUCK_INTERVAL = 1.5
local STUCK_LIMIT = 5

local SKIN = {
	Color3.fromRGB(112, 150, 98),
	Color3.fromRGB(128, 160, 104),
	Color3.fromRGB(98, 134, 96),
	Color3.fromRGB(140, 150, 112),
}
local SHIRT = {
	Color3.fromRGB(84, 62, 58),
	Color3.fromRGB(58, 70, 84),
	Color3.fromRGB(92, 84, 62),
	Color3.fromRGB(70, 54, 74),
}
local PANTS = {
	Color3.fromRGB(44, 50, 62),
	Color3.fromRGB(60, 56, 48),
	Color3.fromRGB(38, 44, 40),
}

-- Standard R6 joint frames
local ROOT_C = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
local NECK_C0 = CFrame.new(0, 1, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
local NECK_C1 = CFrame.new(0, -0.5, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
local R_SHOULDER_C0 = CFrame.new(1, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
local R_SHOULDER_C1 = CFrame.new(-0.5, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
local L_SHOULDER_C0 = CFrame.new(-1, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)
local L_SHOULDER_C1 = CFrame.new(0.5, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)
local R_HIP_C0 = CFrame.new(1, -1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
local R_HIP_C1 = CFrame.new(0.5, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
local L_HIP_C0 = CFrame.new(-1, -1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)
local L_HIP_C1 = CFrame.new(-0.5, 1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)

local rng = Random.new()
local zombies = {}
local pathsRunning = 0
local rayParams = setmetatable({}, { __mode = "k" })

local function flatDistance(a, b)
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function limb(model, name, size, offset, color, collide)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = CFrame.new(offset)
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = collide
	part.Parent = model
	return part
end

local function joint(name, part0, part1, c0, c1)
	local motor = Instance.new("Motor6D")
	motor.Name = name
	motor.Part0 = part0
	motor.Part1 = part1
	motor.C0 = c0
	motor.C1 = c1
	motor.Parent = part0
end

-- A cartoon R6 zombie built from parts, so no avatar loading is needed. The client animates
-- the joints (see ZombieAnimator); the server never touches them.
local function buildRig()
	local skin = SKIN[rng:NextInteger(1, #SKIN)]
	local model = Instance.new("Model")
	model.Name = "Zombie"

	local root = limb(model, "HumanoidRootPart", Vector3.new(2, 2, 1), Vector3.zero, skin, true)
	root.Transparency = 1
	local torso = limb(model, "Torso", Vector3.new(2, 2, 1), Vector3.zero, SHIRT[rng:NextInteger(1, #SHIRT)], true)
	local head = limb(model, "Head", Vector3.new(2, 1, 1), Vector3.new(0, 1.5, 0), skin, true)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	mesh.Parent = head
	local rightArm = limb(model, "Right Arm", Vector3.new(1, 2, 1), Vector3.new(1.5, 0, 0), skin, false)
	local leftArm = limb(model, "Left Arm", Vector3.new(1, 2, 1), Vector3.new(-1.5, 0, 0), skin, false)
	local pants = PANTS[rng:NextInteger(1, #PANTS)]
	local rightLeg = limb(model, "Right Leg", Vector3.new(1, 2, 1), Vector3.new(0.5, -2, 0), pants, false)
	local leftLeg = limb(model, "Left Leg", Vector3.new(1, 2, 1), Vector3.new(-0.5, -2, 0), pants, false)

	joint("RootJoint", root, torso, ROOT_C, ROOT_C)
	joint("Neck", torso, head, NECK_C0, NECK_C1)
	joint("Right Shoulder", torso, rightArm, R_SHOULDER_C0, R_SHOULDER_C1)
	joint("Left Shoulder", torso, leftArm, L_SHOULDER_C0, L_SHOULDER_C1)
	joint("Right Hip", torso, rightLeg, R_HIP_C0, R_HIP_C1)
	joint("Left Hip", torso, leftLeg, L_HIP_C0, L_HIP_C1)

	-- glowing eyes
	for _, side in ipairs({ -1, 1 }) do
		local eye = Instance.new("Part")
		eye.Name = "Eye"
		eye.Size = Vector3.new(0.3, 0.2, 0.1)
		eye.CFrame = head.CFrame * CFrame.new(side * 0.38, 0.1, -0.56)
		eye.Color = Color3.fromRGB(255, 70, 60)
		eye.Material = Enum.Material.Neon
		eye.CanCollide = false
		eye.CanQuery = false
		eye.CanTouch = false
		eye.Massless = true
		eye.CastShadow = false
		eye.Parent = model
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = head
		weld.Part1 = eye
		weld.Parent = eye
	end

	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R6
	humanoid.NameDisplayDistance = 0
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.JumpPower = 0
	humanoid.Parent = model

	model.PrimaryPart = root
	return model, humanoid, root
end

local function hasClearLine(arena, from, to)
	local params = rayParams[arena]
	if not params then
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = arena.Obstacles
		rayParams[arena] = params
	end
	local origin = from + Vector3.new(0, 1.5, 0)
	local goal = to + Vector3.new(0, 1.5, 0)
	return Workspace:Raycast(origin, goal - origin, params) == nil
end

local function requestPath(record)
	if record.Computing or pathsRunning >= MAX_CONCURRENT_PATHS then
		return
	end
	record.Computing = true
	pathsRunning += 1

	local start = record.Root.Position - Vector3.new(0, 2.8 * record.Scale, 0)
	local goal = record.AttackPoint
	task.spawn(function()
		local path = PathfindingService:CreatePath(PATH_PARAMS)
		local ok = pcall(function()
			path:ComputeAsync(start, goal)
		end)
		pathsRunning -= 1
		record.Computing = false
		if not record.Alive then
			return
		end

		if ok and path.Status == Enum.PathStatus.Success then
			record.Waypoints = path:GetWaypoints()
			record.Index = 2
			record.PathFailures = 0
		else
			record.PathFailures += 1
			record.NextRepath = os.clock() + 1.2 + record.PathFailures * 0.4
		end
	end)
end

local function followPath(record, position)
	local waypoints = record.Waypoints
	local index = record.Index
	while index <= #waypoints and flatDistance(position, waypoints[index].Position) < WAYPOINT_REACHED do
		index += 1
	end
	record.Index = index
	record.Moving = true

	if index > #waypoints then
		-- end of the path: head for the spot, or ask for a fresh path if still far away
		record.Waypoints = nil
		record.NextRepath = 0
		record.Humanoid:MoveTo(record.AttackPoint)
	else
		local offset = index < #waypoints and record.Jitter or Vector3.zero
		record.Humanoid:MoveTo(waypoints[index].Position + offset)
	end
end

-- Last resort for a zombie that cannot make progress: put it in the open ground in front of the gate.
local function unstick(record)
	local arena = record.Arena
	record.StuckCount = 0
	local localPosition = Vector3.new(rng:NextNumber(-16, 16), 3 * record.Scale + 0.2, GATE_Z + rng:NextNumber(26, 40))
	local position = arena.Origin:PointToWorldSpace(localPosition)
	record.Model:PivotTo(CFrame.lookAt(position, Vector3.new(arena.Gate.Center.X, position.Y, arena.Gate.Center.Z)))
	record.Waypoints = nil
	record.NextRepath = 0
	record.LastPosition = position
end

local function think(record, now)
	local model, humanoid, root, arena = record.Model, record.Humanoid, record.Root, record.Arena
	if humanoid.Health <= 0 or now < record.StartAt then
		return
	end

	local position = root.Position
	local localPosition = arena.Origin:PointToObjectSpace(position)

	if arena.Gate.Health <= 0 then
		humanoid:MoveTo(position)
		if record.Attacking then
			record.Attacking = false
			model:SetAttribute("Attacking", false)
		end
		return
	end

	-- at the gate: lean on it and hit it
	if math.abs(localPosition.X) <= GATE_HALF + 1.5 and localPosition.Z >= GATE_Z and localPosition.Z <= GATE_Z + 8 then
		if not record.Attacking then
			record.Attacking = true
			model:SetAttribute("Attacking", true)
		end
		local lean = Vector3.new(math.clamp(localPosition.X, -GATE_HALF + 1, GATE_HALF - 1), 0, GATE_Z + 1.2)
		humanoid:MoveTo(arena.Origin:PointToWorldSpace(lean))
		if now >= record.NextAttack then
			record.NextAttack = now + 1
			ArenaService.DamageGate(arena, record.Stats.GateDamage)
		end
		return
	end
	if record.Attacking then
		record.Attacking = false
		model:SetAttribute("Attacking", false)
	end

	local target = record.AttackPoint
	local distance = flatDistance(position, target)
	local direct = distance < DIRECT_DISTANCE or hasClearLine(arena, position, target)

	if direct then
		record.Waypoints = nil
		record.Moving = true
		humanoid:MoveTo(target)
	else
		if record.Waypoints then
			followPath(record, position)
		elseif record.PathFailures >= 2 then
			record.Moving = true
			humanoid:MoveTo(target)
		else
			record.Moving = false
		end
		if not record.Waypoints and now >= record.NextRepath then
			requestPath(record)
		end
	end

	if record.Moving and now >= record.NextStuckCheck then
		record.NextStuckCheck = now + STUCK_INTERVAL
		if flatDistance(position, record.LastPosition) < 1 and distance > 6 then
			record.StuckCount += 1
			record.Waypoints = nil
			record.NextRepath = 0
			if record.StuckCount >= STUCK_LIMIT then
				unstick(record)
			end
		else
			record.StuckCount = 0
		end
		record.LastPosition = position
	end
end

local function step()
	local now = os.clock()
	for index = #zombies, 1, -1 do
		local record = zombies[index]
		if not record.Model.Parent then
			record.Alive = false
			table.remove(zombies, index)
		elseif now >= record.NextThink then
			record.NextThink = now + THINK_INTERVAL + rng:NextNumber(0, 0.05)
			local ok, err = pcall(think, record, now)
			if not ok then
				warn("ZombieService: " .. tostring(err))
			end
		end
	end
end

-- stats: { Health, Speed, GateDamage, Scale }. `groundPosition` is a world point on the ground.
function ZombieService.Spawn(arena, groundPosition, stats)
	if arena.Destroyed then
		return nil
	end

	local model, humanoid, root = buildRig()
	local scale = stats.Scale or 1
	model:ScaleTo(scale)
	humanoid.MaxHealth = stats.Health
	humanoid.Health = stats.Health
	humanoid.WalkSpeed = stats.Speed

	local position = groundPosition + Vector3.new(0, 3 * scale + 0.2, 0)
	local gate = arena.Gate.Center
	model:PivotTo(CFrame.lookAt(position, Vector3.new(gate.X, position.Y, gate.Z)))
	model:SetAttribute("ArenaId", arena.Id)
	model.Parent = arena.Zombies

	pcall(function()
		root:SetNetworkOwner(nil)
	end)
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = COLLISION_GROUP
		end
	end
	CollectionService:AddTag(model, ZOMBIE_TAG)

	-- every zombie picks its own spot in front of the gate, so they spread out instead of piling up
	local attackPoint = arena.Origin:PointToWorldSpace(
		Vector3.new(rng:NextNumber(-(GATE_HALF - 1.8), GATE_HALF - 1.8), 0, GATE_Z + rng:NextNumber(3.6, 6.2))
	)

	local now = os.clock()
	local record = {
		Model = model,
		Humanoid = humanoid,
		Root = root,
		Arena = arena,
		Stats = stats,
		Scale = scale,
		Alive = true,
		AttackPoint = attackPoint,
		StartAt = now + rng:NextNumber(0.2, 0.9),
		NextThink = now,
		NextAttack = 0,
		NextRepath = 0,
		NextStuckCheck = now + 2,
		LastPosition = position,
		StuckCount = 0,
		PathFailures = 0,
		Jitter = Vector3.new(rng:NextNumber(-1.4, 1.4), 0, rng:NextNumber(-1.4, 1.4)),
		Moving = false,
		Computing = false,
		Attacking = false,
	}
	table.insert(zombies, record)

	arena.Alive += 1
	arena.Folder:SetAttribute("Alive", arena.Alive)

	humanoid.Died:Connect(function()
		if not record.Alive then
			return
		end
		record.Alive = false
		CollectionService:RemoveTag(model, ZOMBIE_TAG)
		if not arena.Destroyed then
			arena.Alive -= 1
			arena.Folder:SetAttribute("Alive", arena.Alive)
		end
		ZombieService.ZombieDied:Fire(arena)
		Debris:AddItem(model, 2.5)
	end)

	return model
end

function ZombieService.GetCount()
	return #zombies
end

function ZombieService.Initialize()
	if not PhysicsService:IsCollisionGroupRegistered(COLLISION_GROUP) then
		PhysicsService:RegisterCollisionGroup(COLLISION_GROUP)
	end
	PhysicsService:CollisionGroupSetCollidable(COLLISION_GROUP, COLLISION_GROUP, false)

	RunService.Heartbeat:Connect(step)
	print("Zombie Service Initialized!")
end

return ZombieService
