print("Zombie Tower Defense Client Started!")

local Controllers = script.Parent.Controllers
local LobbyController = require(Controllers.LobbyController)
local LobbyUIController = require(Controllers.LobbyUIController)
local PlacementController = require(Controllers.PlacementController)
local ArenaAtmosphereController = require(Controllers.ArenaAtmosphereController)
local ZombieAnimator = require(Controllers.ZombieAnimator)

LobbyUIController.Initialize()
LobbyController.Initialize()
PlacementController.Initialize()
ArenaAtmosphereController.Initialize()
ZombieAnimator.Initialize()