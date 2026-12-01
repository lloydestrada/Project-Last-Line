local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArenaConfig = require(ReplicatedStorage.Config.ArenaConfig)

--[[
	Decides where each wave's zombies come out of the forest.

	The arena has many invisible spawn zones (see ArenaBuilder), each tucked behind a tree,
	rock, log, wreck or bush. A wave picks a random number of groups and a random number of
	directions, then a random zone for every group, using only zones that:
	  - are far from the fence and from every player,
	  - are not in front of a player who is facing them,
	  - were not used by the previous wave.
	If too few zones qualify the rules are relaxed step by step instead of failing.
]]
local SpawnService = {}

local SPAWN = ArenaConfig.SPAWN

local RELAXATIONS = {
	{ noReuse = true, front = true, distance = 1 },
	{ noReuse = false, front = true, distance = 1 },
	{ noReuse = false, front = false, distance = 1 },
	{ noReuse = false, front = false, distance = 0.5 },
	{ noReuse = false, front = false, distance = 0 },
}

local MIN_ZONES = 3
local MEMBER_SPACING = 2.4

local function playerRoots(arena)
	local roots = {}
	for player in pairs(arena.Players) do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and root and humanoid.Health > 0 then
			table.insert(roots, root)
		end
	end
	return roots
end

local function angleDifference(a, b)
	local difference = (a - b) % (math.pi * 2)
	return difference > math.pi and math.pi * 2 - difference or difference
end

local function zoneAllowed(zone, wave, roots, rule)
	if rule.noReuse and wave - zone.LastWave <= 1 then
		return false
	end
	for _, root in ipairs(roots) do
		local flat = Vector3.new(zone.Position.X - root.Position.X, 0, zone.Position.Z - root.Position.Z)
		local distance = flat.Magnitude
		if distance < SPAWN.MIN_FROM_PLAYERS * rule.distance then
			return false
		end
		if rule.front and distance < SPAWN.FRONT_DISTANCE and distance > 0.1 then
			local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
			if look.Magnitude > 0.1 and look.Unit:Dot(flat.Unit) > SPAWN.FRONT_DOT then
				return false
			end
		end
	end
	return true
end

local function eligibleZones(arena, wave)
	local roots = playerRoots(arena)
	for _, rule in ipairs(RELAXATIONS) do
		local zones = {}
		for _, zone in ipairs(arena.SpawnZones) do
			if zoneAllowed(zone, wave, roots, rule) then
				table.insert(zones, zone)
			end
		end
		if #zones >= MIN_ZONES then
			return zones
		end
	end
	return arena.SpawnZones
end

local function splitCount(total, groups, rng)
	local sizes = table.create(groups, 1)
	for _ = 1, total - groups do
		local index = rng:NextInteger(1, groups)
		sizes[index] += 1
	end
	return sizes
end

-- Returns a list of { Zone, Count, Delay } whose counts add up to `total`.
function SpawnService.Plan(arena, wave, total, rng)
	local zones = eligibleZones(arena, wave)
	local groupCount = math.clamp(math.ceil(total / rng:NextInteger(6, 11)), 1, 8)
	groupCount = math.min(groupCount, total)

	local maxDirections = arena.Difficulty.MaxDirections
	local directionCount = math.clamp(1 + math.floor((wave - 1) / 5), 1, maxDirections)
	if wave > 3 and rng:NextNumber() < 0.35 then
		directionCount = math.min(directionCount + 1, maxDirections)
	end
	directionCount = math.min(directionCount, groupCount)

	local directions = { zones[rng:NextInteger(1, #zones)].Angle }
	while #directions < directionCount do
		local candidates = {}
		for _, zone in ipairs(zones) do
			local separated = true
			for _, angle in ipairs(directions) do
				if angleDifference(zone.Angle, angle) < SPAWN.DIRECTION_SEPARATION then
					separated = false
					break
				end
			end
			if separated then
				table.insert(candidates, zone)
			end
		end
		if #candidates == 0 then
			break
		end
		table.insert(directions, candidates[rng:NextInteger(1, #candidates)].Angle)
	end
	arena.Folder:SetAttribute("SpawnDirections", #directions)

	local used = {}
	local sizes = splitCount(total, groupCount, rng)
	local groups = {}
	for index = 1, groupCount do
		local direction = directions[(index - 1) % #directions + 1]

		local options = {}
		for _, zone in ipairs(zones) do
			if not used[zone] and angleDifference(zone.Angle, direction) <= SPAWN.SECTOR then
				table.insert(options, zone)
			end
		end
		if #options == 0 then
			local best, bestDifference = nil, math.huge
			for _, zone in ipairs(zones) do
				local difference = angleDifference(zone.Angle, direction)
				if not used[zone] and difference < bestDifference then
					best, bestDifference = zone, difference
				end
			end
			options = { best or zones[rng:NextInteger(1, #zones)] }
		end

		local zone = options[rng:NextInteger(1, #options)]
		used[zone] = true
		zone.LastWave = wave
		table.insert(groups, { Zone = zone, Count = sizes[index], Delay = (index - 1) * rng:NextNumber(2.5, 6) })
	end

	return groups
end

-- World positions for the members of one group, clustered around the zone and kept off solid objects.
function SpawnService.GroupPositions(arena, zone, count, rng)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = arena.Obstacles

	local radius = math.min(3 + math.sqrt(count) * 1.4, 6)
	local positions = {}
	for _ = 1, count do
		local chosen
		for _ = 1, 10 do
			local angle = rng:NextNumber(0, math.pi * 2)
			local distance = radius * math.sqrt(rng:NextNumber())
			local candidate = zone.Position + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
			local clear = #workspace:GetPartBoundsInRadius(candidate + Vector3.new(0, 2, 0), 1.6, params) == 0
			for _, other in ipairs(positions) do
				if (other - candidate).Magnitude < MEMBER_SPACING then
					clear = false
					break
				end
			end
			if clear then
				chosen = candidate
				break
			end
		end
		table.insert(positions, chosen or zone.Position)
	end
	return positions
end

return SpawnService
