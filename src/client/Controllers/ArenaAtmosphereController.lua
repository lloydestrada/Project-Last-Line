local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

--[[
	Dark, slightly creepy forest mood - only on the client of a player who is inside an arena,
	so the lobby (and players still in it) keep their own look. Lighting changes made on a
	client stay on that client. Brightness and exposure are left alone because GraphicsClient
	manages them per graphics quality.
]]
local ArenaAtmosphereController = {}

local player = Players.LocalPlayer
local TWEEN = TweenInfo.new(2.5, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)

local FOREST = {
	Lighting = {
		ClockTime = 23,
		Ambient = Color3.fromRGB(60, 76, 92),
		OutdoorAmbient = Color3.fromRGB(88, 108, 126),
		FogColor = Color3.fromRGB(20, 30, 36),
		FogStart = 70,
		FogEnd = 360,
	},
	Atmosphere = {
		Density = 0.42,
		Offset = 0.1,
		Color = Color3.fromRGB(92, 114, 122),
		Decay = Color3.fromRGB(30, 44, 50),
		Haze = 2.6,
	},
	Tint = Color3.fromRGB(200, 224, 214),
}

local saved = nil
local inArena = false

local function atmospheres()
	local list = {}
	for _, child in ipairs(Lighting:GetChildren()) do
		if child:IsA("Atmosphere") then
			table.insert(list, child)
		end
	end
	return list
end

local function tint()
	return Lighting:FindFirstChild("LobbyFX_Color")
end

local function remember()
	if saved then
		return
	end
	saved = { Lighting = {}, Atmosphere = {}, Tint = nil }
	for property in pairs(FOREST.Lighting) do
		saved.Lighting[property] = Lighting[property]
	end
	for _, atmosphere in ipairs(atmospheres()) do
		local values = {}
		for property in pairs(FOREST.Atmosphere) do
			values[property] = atmosphere[property]
		end
		saved.Atmosphere[atmosphere] = values
	end
	local color = tint()
	saved.Tint = color and color.TintColor
end

local function apply(lightingValues, atmosphereValues, tintColor)
	TweenService:Create(Lighting, TWEEN, lightingValues):Play()
	for _, atmosphere in ipairs(atmospheres()) do
		local values = atmosphereValues[atmosphere] or atmosphereValues
		local filtered = {}
		for property in pairs(FOREST.Atmosphere) do
			filtered[property] = values[property]
		end
		TweenService:Create(atmosphere, TWEEN, filtered):Play()
	end
	local color = tint()
	if color and tintColor then
		TweenService:Create(color, TWEEN, { TintColor = tintColor }):Play()
	end
end

local function update()
	local entering = player:GetAttribute("ArenaId") ~= nil
	if entering == inArena then
		return
	end
	inArena = entering

	if entering then
		remember()
		apply(FOREST.Lighting, FOREST.Atmosphere, FOREST.Tint)
	elseif saved then
		apply(saved.Lighting, saved.Atmosphere, saved.Tint)
	end
end

function ArenaAtmosphereController.Initialize()
	player:GetAttributeChangedSignal("ArenaId"):Connect(update)
	update()
end

return ArenaAtmosphereController
