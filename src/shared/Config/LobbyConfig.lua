local LobbyConfig = {}

LobbyConfig.COUNTDOWN = 5

LobbyConfig.Maps = {
	{ Id = "LastHouse", Name = "Last House", Desc = "Map selection placeholder." },
	{ Id = "RuinedHighway", Name = "Ruined Highway", Desc = "Map selection placeholder." },
	{ Id = "BlackSite", Name = "Black Site", Desc = "Map selection placeholder." },
}

LobbyConfig.Difficulties = {
	{ Id = "Easy", Name = "Easy", Desc = "Difficulty setting (gameplay not connected yet)." },
	{ Id = "Normal", Name = "Normal", Desc = "Difficulty setting (gameplay not connected yet)." },
	{ Id = "Hard", Name = "Hard", Desc = "Difficulty setting (gameplay not connected yet)." },
	{ Id = "Nightmare", Name = "Nightmare", Desc = "Difficulty setting (gameplay not connected yet)." },
}

LobbyConfig.Privacies = {
	{ Id = "Public", Name = "Public", Desc = "Anyone can join your lobby." },
	{ Id = "Friends", Name = "Friends", Desc = "Only your Roblox friends can join." },
}

function LobbyConfig.Find(list, id)
	for _, entry in ipairs(list) do
		if entry.Id == id then
			return entry
		end
	end
	return nil
end

return LobbyConfig
