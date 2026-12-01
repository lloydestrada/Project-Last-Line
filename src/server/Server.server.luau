print("Zombie Tower Defense Server Started!")

local Services = script.Parent.Services

local LobbyBuilder = require(Services.LobbyBuilder)
local WaveService = require(Services.WaveService)
local MatchService = require(Services.MatchService)
local BayService = require(Services.BayService)
local LobbyService = require(Services.LobbyService)
local TurretService = require(Services.TurretService)

LobbyBuilder.Build()
MatchService.Initialize()
LobbyService.Initialize()
BayService.Initialize()
WaveService.Initialize()
TurretService.Initialize()