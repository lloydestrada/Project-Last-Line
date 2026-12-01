local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local BayService = require(script.Parent.BayService)
local LobbyConfig = require(ReplicatedStorage.Config.LobbyConfig)
local MatchConfig = require(ReplicatedStorage.Config.MatchConfig)

--[[
	Lobby creation and joining for the matchmaking bays.

	BayService decides who owns a bay. When a player claims one, this service asks them for
	the lobby settings (client panel), publishes the lobby on the bay shutter and signs, and
	lets eligible players join by walking into the bay.
]]
local LobbyService = {}

local lobbies = {} -- [bayIndex] = lobby
local playerLobby = {} -- [player] = lobby
local remote = nil
local initialized = false
local launchHandlers = nil -- { CanLaunch = fn(lobby) -> ok, reason, Launch = fn(lobby, members) }

local function getBay(index)
	local folder = Workspace:FindFirstChild("GeneratedLobby")
	return folder and folder:FindFirstChild("MatchBay" .. index)
end

local function toast(player, text)
	remote:FireClient(player, "Toast", text)
end

local function buildPayload(lobby)
	local settings = lobby.Settings
	local members = {}
	for _, member in ipairs(lobby.Members) do
		table.insert(members, { Name = member.Name, UserId = member.UserId, IsHost = member == lobby.Host })
	end

	return {
		Bay = lobby.Bay,
		Host = lobby.HostName,
		State = lobby.State,
		Countdown = lobby.Countdown,
		Map = settings and settings.MapName,
		Difficulty = settings and settings.DifficultyName,
		Privacy = settings and settings.Privacy,
		Size = settings and settings.Size,
		Members = members,
	}
end

local function broadcast(lobby)
	local payload = buildPayload(lobby)
	for _, member in ipairs(lobby.Members) do
		remote:FireClient(member, "State", payload, member == lobby.Host)
	end
end

local function setGuiText(gui, title, subtitle)
	local titleLabel = gui:FindFirstChild("Title")
	local subtitleLabel = gui:FindFirstChild("Subtitle")
	if titleLabel and title then
		titleLabel.Text = title
	end
	if subtitleLabel and subtitle then
		subtitleLabel.Text = subtitle
	end
end

local function setSign(sign, title, subtitle)
	local gui = sign and sign:FindFirstChild("SignDisplay")
	if gui then
		setGuiText(gui, title, subtitle)
	end
end

local function refreshVisuals(lobby)
	local bay = getBay(lobby.Bay)
	if not bay then
		return
	end

	local name = bay.Name
	local settings = lobby.Settings
	local count = #lobby.Members
	local title, info, status

	if lobby.State == "SETUP" or not settings then
		title, info, status = "LOBBY BEING CREATED", "HOST: " .. lobby.HostName, "SETTING UP"
	else
		title = lobby.State == "STARTING" and "MATCH STARTING"
			or count >= settings.Size and "LOBBY FULL"
			or "WALK IN TO JOIN"
		info = string.format(
			"HOST: %s\n%s  |  %s\n%s  |  %d / %d PLAYERS",
			lobby.HostName,
			settings.MapName,
			settings.DifficultyName,
			settings.Privacy,
			count,
			settings.Size
		)
		status = lobby.State == "STARTING" and "STARTING" or count >= settings.Size and "FULL" or "OPEN"
	end

	local barrier = bay:FindFirstChild(name .. "_Barrier")
	if barrier then
		for _, child in ipairs(barrier:GetChildren()) do
			if child:IsA("SurfaceGui") then
				setGuiText(child, title, info)
			end
		end
	end

	local short = settings and string.format("%s | %s | %d/%d", settings.DifficultyName, settings.Privacy, count, settings.Size)
		or "HOST: " .. lobby.HostName
	setSign(bay:FindFirstChild(name .. "_PortalSign"), nil, short)
	setSign(Workspace.GeneratedLobby:FindFirstChild(name .. "_OuterSign", true), nil, short)
	setSign(bay:FindFirstChild(name .. "_SquadBoard"), settings and ("SQUAD " .. count .. " / " .. settings.Size) or "SQUAD", "HOST: " .. lobby.HostName)
	setSign(bay:FindFirstChild(name .. "_StatusBoard"), "STATUS: " .. status, settings and settings.MapName or "")
	setSign(bay:FindFirstChild(name .. "_Terminal"), settings and ("LOBBY " .. status) or "SETTING UP", settings and (count .. " / " .. settings.Size .. " SQUAD") or "")

end

local function removeMember(lobby, player, message)
	local position = table.find(lobby.Members, player)
	if not position or player == lobby.Host then
		return
	end

	table.remove(lobby.Members, position)
	playerLobby[player] = nil
	if player.Parent then
		remote:FireClient(player, "Closed", message or "You left the lobby")
	end
	broadcast(lobby)
	refreshVisuals(lobby)
end

local function checkAvailable(player, lobby)
	if not lobby or lobbies[lobby.Bay] ~= lobby or lobby.State ~= "OPEN" or not lobby.Settings then
		return false, "That lobby is not open right now."
	end
	if not player.Parent then
		return false, "That lobby is no longer available."
	end
	if playerLobby[player] or BayService.GetBayIndexForPlayer(player) then
		return false, "You are already in a lobby."
	end
	if #lobby.Members >= lobby.Settings.Size then
		return false, "That lobby is full."
	end

	return true
end

local function canJoin(player, lobby)
	local allowed, reason = checkAvailable(player, lobby)
	if not allowed then
		return false, reason
	end
	local privacy = lobby.Settings.Privacy
	if privacy == "Friends" then
		local ok, isFriend = pcall(function()
			return player:IsFriendsWith(lobby.HostUserId)
		end)
		if not ok then
			warn("LobbyService: friend check failed for " .. player.Name .. ": " .. tostring(isFriend))
			return false, "Couldn't check your friendship. Please try again."
		end
		if not isFriend then
			return false, "Only friends of " .. lobby.HostName .. " can join."
		end
	end
	return checkAvailable(player, lobby)
end

local function join(player, lobby)
	local allowed, reason = checkAvailable(player, lobby)
	if not allowed then
		return false, reason
	end

	table.insert(lobby.Members, player)
	playerLobby[player] = lobby
	broadcast(lobby)
	refreshVisuals(lobby)
	toast(lobby.Host, player.Name .. " joined your lobby")
	return true
end

-- Hands the squad to the match launcher. The bay is released first so BayService evicts
-- everyone cleanly before they are moved into the arena.
local function launchLobby(lobby)
	local members = table.clone(lobby.Members)
	lobby.Launched = true
	BayService.CloseLobby(lobby.Bay)

	local ok, err = pcall(launchHandlers.Launch, lobby, members)
	if not ok then
		warn("LobbyService: match launch failed: " .. tostring(err))
		for _, member in ipairs(members) do
			if member.Parent then
				toast(member, "Couldn't start the match. Please try again.")
			end
		end
	end
end

local function startCountdown(lobby)
	lobby.State = "STARTING"
	broadcast(lobby)
	refreshVisuals(lobby)

	task.spawn(function()
		for remaining = LobbyConfig.COUNTDOWN, 1, -1 do
			if lobbies[lobby.Bay] ~= lobby or lobby.State ~= "STARTING" then
				return
			end
			lobby.Countdown = remaining
			broadcast(lobby)
			task.wait(1)
		end
		if lobbies[lobby.Bay] ~= lobby or lobby.State ~= "STARTING" then
			return
		end

		if launchHandlers then
			launchLobby(lobby)
			return
		end

		-- placeholder when no match launcher is registered: the squad is not teleported
		lobby.Countdown = nil
		lobby.State = "OPEN"
		for _, member in ipairs(lobby.Members) do
			remote:FireClient(member, "Started", buildPayload(lobby))
		end
		broadcast(lobby)
		refreshVisuals(lobby)
	end)
end

local function createLobby(player, lobby, data)
	local size = data.Size
	local map = LobbyConfig.Find(LobbyConfig.Maps, data.Map)
	local difficulty = LobbyConfig.Find(LobbyConfig.Difficulties, data.Difficulty)
	local privacy = LobbyConfig.Find(LobbyConfig.Privacies, data.Privacy)

	if type(size) ~= "number" or size ~= math.floor(size) or size < 1 or size > MatchConfig.MAX_PLAYERS then
		toast(player, "Choose a valid squad size.")
		return
	end
	if not (map and difficulty and privacy) then
		toast(player, "Choose valid lobby settings.")
		return
	end

	lobby.Settings = {
		Size = size,
		MapId = map.Id,
		MapName = map.Name,
		DifficultyId = difficulty.Id,
		DifficultyName = difficulty.Name,
		Privacy = privacy.Id,
	}
	lobby.State = "OPEN"
	broadcast(lobby)
	refreshVisuals(lobby)
end

local function onAction(player, action, data)
	local lobby = playerLobby[player]
	if action == "Sync" then
		if lobby then
			if lobby.State == "SETUP" then
				remote:FireClient(player, "Setup", { Bay = lobby.Bay, MaxPlayers = MatchConfig.MAX_PLAYERS })
			else
				remote:FireClient(player, "State", buildPayload(lobby), lobby.Host == player)
			end
		end
		return
	end
	if not lobby or type(action) ~= "string" then
		return
	end
	local isHost = lobby.Host == player

	if action == "Create" then
		if isHost and lobby.State == "SETUP" and type(data) == "table" then
			createLobby(player, lobby, data)
		end
	elseif action == "Start" then
		if isHost and lobby.State == "OPEN" then
			if launchHandlers then
				local canLaunch, reason = launchHandlers.CanLaunch(lobby)
				if not canLaunch then
					toast(player, reason)
					return
				end
			end
			startCountdown(lobby)
		end
	elseif action == "Close" or action == "Leave" then
		if isHost then
			BayService.CloseLobby(lobby.Bay)
		else
			if not BayService.RemoveGuest(lobby.Bay, player) then
				warn("LobbyService: could not remove guest " .. player.Name .. " from bay " .. lobby.Bay)
				toast(player, "Couldn't leave the lobby. Please try again.")
			end
		end
	end
end

local function onLobbyCreated(index, lobby)
	local host = lobby.Host
	local previous = playerLobby[host]
	if previous and previous ~= lobby then
		removeMember(previous, host)
	end

	lobby.State = "SETUP"
	lobbies[index] = lobby
	playerLobby[host] = lobby

	refreshVisuals(lobby)
	remote:FireClient(host, "Setup", { Bay = index, MaxPlayers = MatchConfig.MAX_PLAYERS })
end

local function onLobbyClosed(index, lobby)
	if lobbies[index] == lobby then
		lobbies[index] = nil
	end
	lobby.State = "CLOSED"

	for _, member in ipairs(lobby.Members) do
		playerLobby[member] = nil
		if member.Parent then
			if lobby.Launched then
				remote:FireClient(member, "Closed", "Deploying to the Last House...")
			elseif member == lobby.Host then
				remote:FireClient(member, "Closed")
			else
				remote:FireClient(member, "Closed", "The host closed the lobby")
			end
		end
	end

	-- BayService restores the signs; the shutter text is ours to reset
	local bay = getBay(index)
	local barrier = bay and bay:FindFirstChild(bay.Name .. "_Barrier")
	if barrier then
		for _, child in ipairs(barrier:GetChildren()) do
			if child:IsA("SurfaceGui") then
				setGuiText(child, "BAY IN USE", "")
			end
		end
	end
end

function LobbyService.SetLaunchHandlers(canLaunch, launch)
	launchHandlers = { CanLaunch = canLaunch, Launch = launch }
end

function LobbyService.Initialize()
	if initialized then
		return
	end
	initialized = true

	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	remote = remotes:FindFirstChild("LobbyRemote")
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = "LobbyRemote"
		remote.Parent = remotes
	end

	BayService.LobbyCreated.Event:Connect(onLobbyCreated)
	BayService.LobbyClosed.Event:Connect(onLobbyClosed)
	BayService.EntryDenied.Event:Connect(function(player, reason)
		if player.Parent then
			toast(player, reason)
		end
	end)
	BayService.SetCanClaim(function(player)
		return playerLobby[player] == nil
	end)
	BayService.SetEntryHandlers(canJoin, join, function(player, lobby)
		removeMember(lobby, player)
	end)
	remote.OnServerEvent:Connect(onAction)

	Players.PlayerRemoving:Connect(function(player)
		local lobby = playerLobby[player]
		if lobby and lobby.Host ~= player then
			removeMember(lobby, player)
		end
	end)

	print("Lobby Service Initialized!")
end

return LobbyService
