local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArenaConfig = require(ReplicatedStorage.Config.ArenaConfig)
local ArenaService = require(script.Parent.ArenaService)
local PlacementGrid = require(ReplicatedStorage.Modules.PlacementGrid)
local TurretConfig = require(ReplicatedStorage.Config.TurretConfig)
local TurretModels = require(ReplicatedStorage.Modules.TurretModels)
local TurretService = require(script.Parent.TurretService)

--[[
	Server side of free turret placement. The client previews with the same PlacementGrid
	rules, but only this check decides: inside the fence, off the house and walkways, and not
	overlapping another turret. The footprint comes from the model (TurretModels.GetFootprint),
	never from the client.
]]
local PlacementService = {}

local COOLDOWN = 0.15 -- seconds between placements per player

local lastPlaced = {}

local function isCell(value)
	return type(value) == "number" and value == math.floor(value) and math.abs(value) < 1000
end

local function place(player, turretId, col, row)
	local arena = ArenaService.GetPlayerArena(player)
	if not arena then
		return false, "Join a match first"
	end
	local state = arena.Folder:GetAttribute("State")
	if state ~= "Preparing" and state ~= "Active" then
		return false, "The match is over"
	end

	local config = TurretConfig.Get(turretId)
	if not config then
		return false, "Unknown turret"
	end
	if not (isCell(col) and isCell(row)) then
		return false, "Invalid position"
	end

	local now = os.clock()
	if lastPlaced[player] and now - lastPlaced[player] < COOLDOWN then
		return false, "Slow down"
	end
	lastPlaced[player] = now

	if #arena.Turrets:GetChildren() >= ArenaConfig.MAX_TURRETS then
		return false, "Turret limit reached"
	end

	local cells = TurretModels.GetFootprint(config)
	local ok, reason = PlacementGrid.Validate(col, row, cells, PlacementGrid.CollectOccupancy(arena.Turrets))
	if not ok then
		return false, reason
	end

	local center = arena.Origin:PointToWorldSpace(PlacementGrid.FootprintCenter(col, row, cells))
	local model = TurretService.Deploy(center, config, arena.Turrets)
	model:SetAttribute("TurretId", config.Id)
	model:SetAttribute("CellCol", col)
	model:SetAttribute("CellRow", row)
	model:SetAttribute("Cells", cells)
	model:SetAttribute("OwnerUserId", player.UserId)
	return true
end

function PlacementService.Initialize()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	local remote = remotes:FindFirstChild("PlacementRemote")
	if not remote then
		remote = Instance.new("RemoteFunction")
		remote.Name = "PlacementRemote"
		remote.Parent = remotes
	end

	remote.OnServerInvoke = function(player, turretId, col, row)
		local ok, placed, reason = pcall(place, player, turretId, col, row)
		if not ok then
			warn("PlacementService: " .. tostring(placed))
			return false, "Could not place that turret"
		end
		return placed, reason
	end

	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastPlaced[player] = nil
	end)

	print("Placement Service Initialized!")
end

-- Exposed so tests and tools can drive the same validation path as a client
PlacementService.Place = place

return PlacementService
