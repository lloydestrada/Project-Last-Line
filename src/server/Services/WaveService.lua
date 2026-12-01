local Workspace = game:GetService("Workspace")

local SpawnService = require(script.Parent.SpawnService)
local ZombieService = require(script.Parent.ZombieService)

--[[
	Runs the waves of one arena: a preparation countdown, then each wave in turn until the
	difficulty's wave limit is cleared (Victory) or the gate falls (Defeat).

	Arena attributes drive the HUD: State ("Preparing" / "Active" / "Victory" / "Defeat"),
	Wave, WaveLimit and NextWaveAt (server time) while preparing.
]]
local WaveService = {}

local rng = Random.new()

local function zombieStats(difficulty, wave)
	return {
		Health = 60 * (1 + 0.1 * (wave - 1)) * difficulty.HealthMult,
		Speed = (9 + math.min(wave * 0.12, 3.5)) * difficulty.SpeedMult * rng:NextNumber(0.92, 1.08),
		GateDamage = 6 * (1 + 0.04 * (wave - 1)) * difficulty.GateDamageMult,
		Scale = rng:NextNumber(0.92, 1.15),
	}
end

local function isOver(arena)
	return arena.Destroyed or arena.Folder:GetAttribute("State") == "Defeat"
end

-- Waits `seconds`, ending early when the arena is gone or lost. Returns false in that case.
local function pause(arena, seconds)
	local finish = os.clock() + seconds
	while os.clock() < finish do
		if isOver(arena) then
			return false
		end
		task.wait(0.25)
	end
	return not isOver(arena)
end

local function spawnGroup(arena, group, state, wave)
	task.wait(group.Delay)
	local positions = SpawnService.GroupPositions(arena, group.Zone, group.Count, rng)
	for _, position in ipairs(positions) do
		while arena.Alive >= arena.Difficulty.MaxAlive do
			if isOver(arena) then
				return
			end
			task.wait(0.5)
		end
		if isOver(arena) then
			return
		end
		ZombieService.Spawn(arena, position, zombieStats(arena.Difficulty, wave))
		state.Remaining -= 1
		task.wait(rng:NextNumber(0.12, 0.4))
	end
end

local function runWave(arena, wave)
	local difficulty = arena.Difficulty
	local total = math.floor(difficulty.ZombieBase + difficulty.ZombiePerWave * (wave - 1) + 0.5)
	local state = { Remaining = total }

	for _, group in ipairs(SpawnService.Plan(arena, wave, total, rng)) do
		task.spawn(spawnGroup, arena, group, state, wave)
	end

	while not isOver(arena) and (state.Remaining > 0 or arena.Alive > 0) do
		task.wait(0.5)
	end
end

local function run(arena)
	local difficulty = arena.Difficulty
	local folder = arena.Folder

	for wave = 1, difficulty.Waves do
		local preparation = wave == 1 and difficulty.PrepTime or difficulty.WaveBreak
		folder:SetAttribute("State", "Preparing")
		folder:SetAttribute("Wave", wave - 1)
		folder:SetAttribute("NextWaveAt", Workspace:GetServerTimeNow() + preparation)
		if not pause(arena, preparation) then
			return
		end

		folder:SetAttribute("Wave", wave)
		folder:SetAttribute("State", "Active")
		runWave(arena, wave)
		if isOver(arena) then
			return
		end
	end

	folder:SetAttribute("State", "Victory")
end

function WaveService.Start(arena)
	task.spawn(run, arena)
end

function WaveService.Initialize()
	print("Wave Service Initialized!")
end

return WaveService