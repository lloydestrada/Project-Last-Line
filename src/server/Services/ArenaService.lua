local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ArenaBuilder = require(script.Parent.ArenaBuilder)
local ArenaConfig = require(ReplicatedStorage.Config.ArenaConfig)
local DifficultyConfig = require(ReplicatedStorage.Config.DifficultyConfig)

--[[
	Owns the "Last House" arenas: creates and destroys them, moves players in and out, and
	tracks the gate. Arena attributes (State, Wave, WaveLimit, GateHealth, GateMaxHealth,
	Alive, NextWaveAt) are what the client HUD reads.

	State: Preparing -> Active -> Victory | Defeat
]]
local ArenaService = {}

ArenaService.GateDestroyed = Instance.new("BindableEvent") -- (arena)
ArenaService.ArenaDestroyed = Instance.new("BindableEvent") -- (arena)

local DAMAGED_DOOR_COLOR = Color3.fromRGB(74, 34, 28)
local GATE_BAR_GOOD = Color3.fromRGB(96, 214, 118)
local GATE_BAR_BAD = Color3.fromRGB(224, 70, 60)

local arenas = {}
local remote = nil

local function getArenasFolder()
	local folder = Workspace:FindFirstChild("Arenas")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Arenas"
		folder.Parent = Workspace
	end
	return folder
end

local function attachGateBar(arena)
	local gui = Instance.new("BillboardGui")
	gui.Name = "GateHealth"
	gui.Adornee = arena.Gate.Lintel
	gui.Size = UDim2.fromScale(14, 1.2)
	gui.StudsOffset = Vector3.new(0, 3.2, 0)
	gui.MaxDistance = 220
	gui.LightInfluence = 0
	gui.Parent = arena.Gate.Lintel

	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(18, 20, 24)
	back.BorderSizePixel = 0
	back.Parent = gui
	Instance.new("UICorner", back).CornerRadius = UDim.new(0.4, 0)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = GATE_BAR_GOOD
	fill.BorderSizePixel = 0
	fill.Parent = back
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0.4, 0)

	arena.Gate.Bar = fill
end

local function refreshGate(arena)
	local gate = arena.Gate
	local ratio = gate.Health / gate.MaxHealth
	arena.Folder:SetAttribute("GateHealth", math.ceil(gate.Health))

	-- only touch the instances when the visible step changes, to keep replication small
	local step = math.ceil(ratio * 20)
	if step == gate.VisualStep then
		return
	end
	gate.VisualStep = step

	gate.Bar.Size = UDim2.fromScale(ratio, 1)
	gate.Bar.BackgroundColor3 = GATE_BAR_BAD:Lerp(GATE_BAR_GOOD, ratio)
	for _, door in ipairs(gate.Doors) do
		door.Color = DAMAGED_DOOR_COLOR:Lerp(door:GetAttribute("BaseColor"), ratio)
	end
end

local function lobbySpawnCFrame()
	local lobby = Workspace:FindFirstChild("GeneratedLobby")
	local spawn = lobby and lobby:FindFirstChild("LobbySpawn")
	local base = spawn and spawn.Position or Vector3.new(0, 0.6, 46)
	local angle, radius = math.random() * math.pi * 2, math.random() * 4
	return CFrame.new(base + Vector3.new(math.cos(angle) * radius, 3.5, math.sin(angle) * radius))
end

function ArenaService.Create(options)
	options = options or {}

	local id = 1
	while arenas[id] do
		id += 1
	end

	local difficultyId = options.Difficulty or "Normal"
	local difficulty = DifficultyConfig.Get(difficultyId)
	local arena = ArenaBuilder.Build(id, ArenaConfig.GetOrigin(id), options.Seed or (os.time() * 31 + id * 7919))

	arena.DifficultyId = difficultyId
	arena.Difficulty = difficulty
	arena.Players = {}
	arena.Alive = 0
	arena.Gate.MaxHealth = difficulty.GateHealth
	arena.Gate.Health = difficulty.GateHealth

	local folder = arena.Folder
	folder:SetAttribute("Difficulty", difficultyId)
	folder:SetAttribute("State", "Preparing")
	folder:SetAttribute("Wave", 0)
	folder:SetAttribute("WaveLimit", difficulty.Waves)
	folder:SetAttribute("GateHealth", difficulty.GateHealth)
	folder:SetAttribute("GateMaxHealth", difficulty.GateHealth)
	folder:SetAttribute("Alive", 0)

	attachGateBar(arena)
	arenas[id] = arena
	folder.Parent = getArenasFolder()
	return arena
end

function ArenaService.GetArena(id)
	return arenas[id]
end

function ArenaService.GetArenas()
	return arenas
end

function ArenaService.GetPlayerArena(player)
	local id = player:GetAttribute("ArenaId")
	return id and arenas[id] or nil
end

function ArenaService.AddPlayer(arena, player)
	arena.Players[player] = true
	player:SetAttribute("ArenaId", arena.Id)
	player.RespawnLocation = arena.SpawnLocation

	local character = player.Character
	if character then
		local slot = 0
		for _ in pairs(arena.Players) do
			slot += 1
		end
		local offset = Vector3.new((slot - 2.5) * 4, 3.5, 0)
		character:PivotTo(arena.Origin * CFrame.new(ArenaConfig.PLAYER_SPAWN + offset) * CFrame.Angles(0, math.pi, 0))
	end
end

function ArenaService.RemovePlayer(player, skipTeleport)
	local arena = ArenaService.GetPlayerArena(player)
	if not arena then
		return
	end

	arena.Players[player] = nil
	player:SetAttribute("ArenaId", nil)
	if player.RespawnLocation == arena.SpawnLocation then
		player.RespawnLocation = nil
	end
	if not skipTeleport and player.Parent and player.Character then
		player.Character:PivotTo(lobbySpawnCFrame())
	end

	if next(arena.Players) == nil and not arena.Destroyed then
		task.defer(ArenaService.Destroy, arena)
	end
end

function ArenaService.DamageGate(arena, amount)
	local gate = arena.Gate
	if gate.Health <= 0 or arena.Destroyed then
		return
	end

	gate.Health = math.max(0, gate.Health - amount)
	refreshGate(arena)

	if gate.Health <= 0 then
		for _, door in ipairs(gate.Doors) do
			door.CanCollide = false
			door.Transparency = 0.75
		end
		arena.Folder:SetAttribute("State", "Defeat")
		ArenaService.GateDestroyed:Fire(arena)
	end
end

function ArenaService.Destroy(arena)
	if arena.Destroyed then
		return
	end
	arena.Destroyed = true

	for player in pairs(table.clone(arena.Players)) do
		ArenaService.RemovePlayer(player)
	end
	arenas[arena.Id] = nil
	arena.Folder:Destroy()
	ArenaService.ArenaDestroyed:Fire(arena)
end

function ArenaService.Initialize()
	getArenasFolder()

	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	remote = remotes:FindFirstChild("ArenaRemote")
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = "ArenaRemote"
		remote.Parent = remotes
	end
	remote.OnServerEvent:Connect(function(player, action)
		if action == "Leave" then
			ArenaService.RemovePlayer(player)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		ArenaService.RemovePlayer(player, true)
	end)

	print("Arena Service Initialized!")
end

return ArenaService
