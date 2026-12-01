local ArenaService = require(script.Parent.ArenaService)
local WaveService = require(script.Parent.WaveService)

--[[
	Turns a started lobby into a match: builds a Last House arena for the lobby's difficulty,
	moves the squad in and starts the waves. When the match ends the arena sends everyone
	back to the lobby after a short delay.
]]
local MatchLauncher = {}

local PLAYABLE_MAPS = { LastHouse = true }
local RESULT_DELAY = 12 -- seconds the result stays up before returning to the lobby

function MatchLauncher.CanStart(lobby)
	local settings = lobby.Settings
	if not settings then
		return false, "Set up the lobby first."
	end
	if not PLAYABLE_MAPS[settings.MapId] then
		return false, settings.MapName .. " is not playable yet. Choose Last House."
	end
	return true
end

function MatchLauncher.Start(lobby, members)
	local arena = ArenaService.Create({ Difficulty = lobby.Settings.DifficultyId })

	for _, member in ipairs(members) do
		if member.Parent then
			ArenaService.AddPlayer(arena, member)
		end
	end
	WaveService.Start(arena)

	arena.Folder:GetAttributeChangedSignal("State"):Connect(function()
		local state = arena.Folder:GetAttribute("State")
		if state == "Victory" or state == "Defeat" then
			task.delay(RESULT_DELAY, ArenaService.Destroy, arena)
		end
	end)
end

return MatchLauncher
