local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MatchConfig = require(ReplicatedStorage.Config.MatchConfig)

--[[
	Matchmaking bay ownership.

	The first player to walk into an empty bay owns it and a lobby is created for them.
	While owned, eligible guests can walk through the shutter and join. The bay is released
	the moment the owner leaves, resets, dies or disconnects.
]]
local BayService = {}

BayService.LobbyCreated = Instance.new("BindableEvent") -- (bayIndex, lobby)
BayService.LobbyClosed = Instance.new("BindableEvent") -- (bayIndex, lobby)

local HALF_WIDTH = 11.5 -- hangar interior half width
local ENTRY_MARGIN = 0.8 -- the bay counts as entered as soon as a player is past the entrance line
local LEAVE_MARGIN = 1 -- how far past the shutter the owner must be to release the bay
local APPROACH_DISTANCE = 6
local RETRY_DELAY = 3
local OCCUPIED_COLOR = Color3.fromRGB(255, 55, 55)

local ACCENT_SUFFIXES = { _PadRing = true, _PadRingInner = true, _FloorEdge = true, _Threshold = true }

local SIGN_TEXT = {
	_Terminal = function(host)
		return "LOBBY CREATED", "1 / " .. MatchConfig.MAX_PLAYERS .. " SQUAD"
	end,
	_SquadBoard = function(host)
		return "SQUAD 1 / " .. MatchConfig.MAX_PLAYERS, "HOST: " .. host
	end,
	_StatusBoard = function()
		return "STATUS: LOCKED", "BAY IN USE"
	end,
	_PortalSign = function(host)
		return nil, "OCCUPIED - " .. host
	end,
	_OuterSign = function(host)
		return nil, "OCCUPIED - HOST: " .. host
	end,
}

local bays = {}
local playerBay = {}
local stepConnection = nil
local removingConnection = nil
local canClaim = function()
	return true
end
local checkEntry
local enterLobby
local leaveLobby
local access = {}

-- Overridable so the claim logic can be driven by stand-in players in tests.
BayService._getPlayers = function()
	return Players:GetPlayers()
end

local function ownerGroup(index)
	return "BayOwner" .. index
end

local function barrierGroup(index)
	return "BayBarrier" .. index
end

local function ensureGroup(name)
	if not PhysicsService:IsCollisionGroupRegistered(name) then
		PhysicsService:RegisterCollisionGroup(name)
	end
end

local function setSignText(sign, title, subtitle)
	local gui = sign and sign:FindFirstChild("SignDisplay")
	if not gui then
		return
	end
	local titleLabel = gui:FindFirstChild("Title")
	local subtitleLabel = gui:FindFirstChild("Subtitle")
	if titleLabel and title then
		titleLabel.Text = title
	end
	if subtitleLabel and subtitle then
		subtitleLabel.Text = subtitle
	end
end

local function isInsideInterior(bay, position)
	return math.abs(position.X - bay.CenterX) <= HALF_WIDTH
		and position.Z <= bay.MouthZ - ENTRY_MARGIN
		and position.Z >= bay.BackZ
		and position.Y > -5
		and position.Y < 20
end

-- The claim zone is the entire square inside the bay, not just the lobby pad.
local function isInsideClaimZone(bay, position)
	return isInsideInterior(bay, position)
end

local function isInsideOccupiedZone(bay, position)
	return math.abs(position.X - bay.CenterX) <= HALF_WIDTH + 1
		and position.Z <= bay.MouthZ + LEAVE_MARGIN
		and position.Z >= bay.BackZ - 1
		and position.Y > -5
		and position.Y < 20
end

local function isApproaching(bay, position)
	return math.abs(position.X - bay.CenterX) <= HALF_WIDTH
		and position.Z >= bay.MouthZ - ENTRY_MARGIN
		and position.Z <= bay.MouthZ + APPROACH_DISTANCE
		and position.Y > -5
		and position.Y < 20
end

local function grantAccess(bay, player)
	local character = player.Character
	local entry = { Character = character, OriginalGroups = {} }
	access[player] = entry
	local function setGroup(descendant)
		if descendant:IsA("BasePart") then
			if not entry.OriginalGroups[descendant] then
				entry.OriginalGroups[descendant] = descendant.CollisionGroup
			end
			descendant.CollisionGroup = ownerGroup(bay.Index)
		end
	end
	for _, descendant in ipairs(character:GetDescendants()) do
		setGroup(descendant)
	end
	entry.Connection = character.DescendantAdded:Connect(setGroup)
end

local function revokeAccess(player)
	local entry = access[player]
	if not entry then
		return
	end
	access[player] = nil
	entry.Connection:Disconnect()
	for part, group in pairs(entry.OriginalGroups) do
		if part.Parent then
			part.CollisionGroup = group
		end
	end
end

local function evict(root, bay)
	local target = Vector3.new(bay.CenterX, 3.5, bay.MouthZ + APPROACH_DISTANCE + 2)
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = CFrame.lookAt(target, target + Vector3.new(0, 0, 1))
end

local function setBarrier(bay, closed)
	local barrier = bay.Barrier
	barrier.CanCollide = closed
	barrier.Transparency = closed and 0.55 or 1
	if closed then
		barrier.Color = OCCUPIED_COLOR
	end
	for _, child in ipairs(barrier:GetChildren()) do
		if child:IsA("SurfaceGui") then
			child.Enabled = closed
		end
	end
end

local function applyVisuals(bay, hostName)
	local occupied = hostName ~= nil
	bay.Model:SetAttribute("Occupied", occupied)
	bay.Model:SetAttribute("HostName", hostName)
	bay.Model:SetAttribute("HostUserId", occupied and bay.Lobby.HostUserId or nil)

	for _, accent in ipairs(bay.Accents) do
		accent.part.Color = occupied and OCCUPIED_COLOR or accent.color
	end

	for suffix, sign in pairs(bay.Signs) do
		if occupied then
			local title, subtitle = SIGN_TEXT[suffix](hostName)
			setSignText(sign.part, title, subtitle)
		else
			setSignText(sign.part, sign.title, sign.subtitle)
		end
	end

	for _, child in ipairs(bay.Barrier:GetChildren()) do
		local subtitle = child:IsA("SurfaceGui") and child:FindFirstChild("Subtitle")
		if subtitle then
			subtitle.Text = occupied and ("HOST: " .. hostName) or ""
		end
	end
end

local function release(bay)
	local owner = bay.Owner
	if not owner then
		return
	end

	local lobby = bay.Lobby
	bay.Owner = nil
	bay.Lobby = nil
	playerBay[owner] = nil

	revokeAccess(owner)
	for player in pairs(bay.Attempts) do
		revokeAccess(player)
	end
	table.clear(bay.Attempts)
	for player in pairs(bay.Guests) do
		revokeAccess(player)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			evict(root, bay)
		end
	end
	table.clear(bay.Guests)
	if typeof(owner) == "Instance" then
		owner:SetAttribute("BayIndex", nil)
	end

	setBarrier(bay, false)
	applyVisuals(bay, nil)
	BayService.LobbyClosed:Fire(bay.Index, lobby)
end

local function claim(bay, player)
	bay.Owner = player
	playerBay[player] = bay
	bay.Lobby = {
		Id = HttpService:GenerateGUID(false),
		Bay = bay.Index,
		Host = player,
		HostUserId = player.UserId,
		HostName = player.Name,
		Members = { player },
		MaxPlayers = MatchConfig.MAX_PLAYERS,
		State = "OPEN",
		CreatedAt = os.time(),
	}

	-- the owner must stop colliding with the shutter before it closes behind them
	grantAccess(bay, player)
	if typeof(player) == "Instance" then
		player:SetAttribute("BayIndex", bay.Index)
	end

	setBarrier(bay, true)
	applyVisuals(bay, player.Name)
	BayService.LobbyCreated:Fire(bay.Index, bay.Lobby)
end

local function requestEntry(bay, player, attempt)
	attempt.State = "checking"
	local lobby = bay.Lobby
	task.spawn(function()
		local ok, allowed, reason = pcall(checkEntry, player, lobby)
		if not ok then
			warn("BayService: entry check failed for " .. player.Name .. ": " .. tostring(allowed))
			allowed, reason = false, "Couldn't check lobby access. Please try again."
		end
		if bay.Lobby ~= lobby or bay.Attempts[player] ~= attempt then
			return
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not player.Parent or not humanoid or humanoid.Health <= 0 or not root or not isApproaching(bay, root.Position) then
			bay.Attempts[player] = nil
			return
		end
		if allowed then
			attempt.State = "allowed"
			grantAccess(bay, player)
		else
			attempt.State = "denied"
			attempt.RetryAt = os.clock() + RETRY_DELAY
			if reason and attempt.LastReason ~= reason then
				attempt.LastReason = reason
				BayService.EntryDenied:Fire(player, reason)
			end
		end
	end)
end

local function step()
	local roots = {}
	for _, player in ipairs(BayService._getPlayers()) do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and root and humanoid.Health > 0 then
			roots[player] = root
		end
	end

	-- 1. release bays whose owner left, died or disconnected
	for _, bay in ipairs(bays) do
		if bay.Owner then
			local root = roots[bay.Owner]
			if not root or not isInsideOccupiedZone(bay, root.Position) then
				release(bay)
			end
		end
	end

	-- 2. an empty bay goes to the player who walked furthest in
	for _, bay in ipairs(bays) do
		if not bay.Owner then
			local best, bestDepth
			for player, root in pairs(roots) do
				if not playerBay[player] and canClaim(player) and isInsideClaimZone(bay, root.Position) then
					local depth = bay.MouthZ - root.Position.Z
					if not best or depth > bestDepth then
						best, bestDepth = player, depth
					end
				end
			end
			if best then
				claim(bay, best)
			end
		end
	end

	-- 3. authorize at the shutter, then join only after crossing into the bay
	for _, bay in ipairs(bays) do
		if bay.Owner then
			for player in pairs(bay.Guests) do
				local root = roots[player]
				local entry = access[player]
				if not root or not entry or entry.Character ~= player.Character or not isInsideOccupiedZone(bay, root.Position) then
					bay.Guests[player] = nil
					revokeAccess(player)
					leaveLobby(player, bay.Lobby)
					if root and isApproaching(bay, root.Position) then
						bay.Attempts[player] = { State = "left" }
					end
				end
			end
			for player, attempt in pairs(bay.Attempts) do
				local root = roots[player]
				local entry = access[player]
				if not root or (entry and entry.Character ~= player.Character)
					or (not isApproaching(bay, root.Position) and not isInsideInterior(bay, root.Position)) then
					bay.Attempts[player] = nil
					revokeAccess(player)
				elseif attempt.State == "allowed" and isInsideInterior(bay, root.Position) then
					bay.Attempts[player] = nil
					local joined, reason = enterLobby(player, bay.Lobby)
					if joined then
						bay.Guests[player] = true
					else
						revokeAccess(player)
						evict(root, bay)
						if reason then
							BayService.EntryDenied:Fire(player, reason)
						end
					end
				end
			end
			for player, root in pairs(roots) do
				if player ~= bay.Owner and not bay.Guests[player] then
					local attempt = bay.Attempts[player]
					if isInsideInterior(bay, root.Position) and (not attempt or attempt.State ~= "allowed") then
						bay.Attempts[player] = nil
						revokeAccess(player)
						evict(root, bay)
					elseif isApproaching(bay, root.Position) then
						if not attempt then
							attempt = {}
							bay.Attempts[player] = attempt
							requestEntry(bay, player, attempt)
						elseif attempt.State == "denied" and os.clock() >= attempt.RetryAt then
							requestEntry(bay, player, attempt)
						end
					end
				end
			end
		end
	end
end

local function collectBay(model)
	local index = tonumber(string.match(model.Name, "^MatchBay(%d+)$"))
	local barrier = model:FindFirstChild(model.Name .. "_Barrier")
	local centerX = model:GetAttribute("CenterX")
	if not (index and barrier and centerX) then
		warn("BayService: " .. model.Name .. " is missing its barrier or bounds")
		return nil
	end

	local bay = {
		Index = index,
		Model = model,
		Barrier = barrier,
		CenterX = centerX,
		MouthZ = model:GetAttribute("MouthZ"),
		BackZ = model:GetAttribute("BackZ"),
		Accents = {},
		Signs = {},
		Attempts = {},
		Guests = {},
	}

	for _, child in ipairs(model:GetChildren()) do
		local suffix = string.sub(child.Name, #model.Name + 1)
		if child:IsA("BasePart") and ACCENT_SUFFIXES[suffix] then
			table.insert(bay.Accents, { part = child, color = child.Color })
		end
	end

	local lobbyFolder = model.Parent
	for suffix in pairs(SIGN_TEXT) do
		local sign = lobbyFolder:FindFirstChild(model.Name .. suffix, true)
		local gui = sign and sign:FindFirstChild("SignDisplay")
		if gui then
			local title, subtitle = gui:FindFirstChild("Title"), gui:FindFirstChild("Subtitle")
			bay.Signs[suffix] = {
				part = sign,
				title = title and title.Text,
				subtitle = subtitle and subtitle.Text,
			}
		end
	end

	ensureGroup(ownerGroup(index))
	ensureGroup(barrierGroup(index))
	PhysicsService:CollisionGroupSetCollidable(ownerGroup(index), barrierGroup(index), false)
	barrier.CollisionGroup = barrierGroup(index)

	return bay
end

function BayService.Initialize()
	BayService.Shutdown()

	local lobby = Workspace:WaitForChild("GeneratedLobby", 10)
	if not lobby then
		warn("BayService: GeneratedLobby was not found")
		return
	end

	for _, child in ipairs(lobby:GetChildren()) do
		if child:IsA("Model") and string.match(child.Name, "^MatchBay%d+$") then
			local bay = collectBay(child)
			if bay then
				bays[#bays + 1] = bay
			end
		end
	end
	table.sort(bays, function(a, b)
		return a.Index < b.Index
	end)

	stepConnection = RunService.Heartbeat:Connect(step)

	removingConnection = Players.PlayerRemoving:Connect(function(player)
		local bay = playerBay[player]
		if bay then
			release(bay)
		end
	end)

	print("Bay Service Initialized! Bays:", #bays)
end

function BayService.Shutdown()
	if stepConnection then
		stepConnection:Disconnect()
		stepConnection = nil
	end
	if removingConnection then
		removingConnection:Disconnect()
		removingConnection = nil
	end
	for _, bay in ipairs(bays) do
		release(bay)
	end
	table.clear(bays)
	table.clear(playerBay)
end

function BayService.GetLobby(index)
	for _, bay in ipairs(bays) do
		if bay.Index == index then
			return bay.Lobby
		end
	end
	return nil
end

-- Closes the lobby in a bay and moves its host back out of the hangar.
function BayService.CloseLobby(index)
	for _, bay in ipairs(bays) do
		if bay.Index == index and bay.Owner then
			local owner = bay.Owner
			local root = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
			release(bay)
			if root then
				evict(root, bay)
			end
			return true
		end
	end
	return false
end

function BayService.IsOccupied(index)
	return BayService.GetLobby(index) ~= nil
end

function BayService.GetBayIndexForPlayer(player)
	local bay = playerBay[player]
	return bay and bay.Index or nil
end

function BayService.SetCanClaim(callback)
	canClaim = callback
end

BayService.EntryDenied = Instance.new("BindableEvent")

function BayService.SetEntryHandlers(check, enter, leave)
	checkEntry = check
	enterLobby = enter
	leaveLobby = leave
end

function BayService.RemoveGuest(index, player)
	for _, bay in ipairs(bays) do
		if bay.Index == index and bay.Guests[player] then
			bay.Guests[player] = nil
			revokeAccess(player)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root then
				evict(root, bay)
			end
			leaveLobby(player, bay.Lobby)
			return true
		end
	end
	return false
end

return BayService
