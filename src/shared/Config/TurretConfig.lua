local TurretConfig = {}

--[[
	Footprint is the size class in grid cells (1 = small 1x1, 2 = medium 2x2, 3 = large 3x3).
	TurretModels.GetFootprint raises it when the real model is wider than the configured size.
	Scale resizes the placeholder model. OdinHeavy and OdinSiege are placeholders that
	exercise the medium and large footprints until their real models exist.
]]
TurretConfig.Odin = {
	Id = "Odin",
	Name = "Odin Turret",
	Footprint = 1,
	Scale = 1,
	Damage = 8,
	FireRate = 12, -- shots per second
	Range = 60, -- studs
	TurnSpeed = 10, -- higher turns faster
}

TurretConfig.OdinHeavy = {
	Id = "OdinHeavy",
	Name = "Odin Heavy",
	Footprint = 2,
	Scale = 2,
	Damage = 22,
	FireRate = 6,
	Range = 75,
	TurnSpeed = 7,
}

TurretConfig.OdinSiege = {
	Id = "OdinSiege",
	Name = "Odin Siege",
	Footprint = 3,
	Scale = 3,
	Damage = 60,
	FireRate = 2.5,
	Range = 95,
	TurnSpeed = 5,
}

-- Order shown in the build bar
TurretConfig.Order = { "Odin", "OdinHeavy", "OdinSiege" }

function TurretConfig.Get(id)
	if type(id) ~= "string" or not table.find(TurretConfig.Order, id) then
		return nil
	end
	return TurretConfig[id]
end

return TurretConfig
