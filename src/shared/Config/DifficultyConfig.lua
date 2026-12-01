local DifficultyConfig = {}

-- Keys match LobbyConfig.Difficulties ids. Zombies per wave = ZombieBase + ZombiePerWave * (wave - 1).
DifficultyConfig.Easy = {
	Waves = 15,
	ZombieBase = 5,
	ZombiePerWave = 1.8,
	HealthMult = 0.8,
	SpeedMult = 0.85,
	GateHealth = 1800,
	GateDamageMult = 0.6,
	MaxAlive = 40,
	MaxDirections = 2,
	PrepTime = 30,
	WaveBreak = 14,
}

DifficultyConfig.Normal = {
	Waves = 20,
	ZombieBase = 6,
	ZombiePerWave = 2.3,
	HealthMult = 1,
	SpeedMult = 1,
	GateHealth = 1500,
	GateDamageMult = 1,
	MaxAlive = 50,
	MaxDirections = 3,
	PrepTime = 25,
	WaveBreak = 12,
}

DifficultyConfig.Hard = {
	Waves = 25,
	ZombieBase = 8,
	ZombiePerWave = 2.6,
	HealthMult = 1.3,
	SpeedMult = 1.1,
	GateHealth = 1300,
	GateDamageMult = 1.3,
	MaxAlive = 55,
	MaxDirections = 4,
	PrepTime = 20,
	WaveBreak = 10,
}

DifficultyConfig.Nightmare = {
	Waves = 30,
	ZombieBase = 10,
	ZombiePerWave = 2.9,
	HealthMult = 1.7,
	SpeedMult = 1.2,
	GateHealth = 1100,
	GateDamageMult = 1.7,
	MaxAlive = 60,
	MaxDirections = 5,
	PrepTime = 15,
	WaveBreak = 8,
}

function DifficultyConfig.Get(id)
	return DifficultyConfig[id] or DifficultyConfig.Normal
end

return DifficultyConfig
