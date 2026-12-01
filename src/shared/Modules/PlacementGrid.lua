local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArenaConfig = require(ReplicatedStorage.Config.ArenaConfig)

--[[
	Turret placement grid shared by the client (live preview) and the server (authoritative
	check). Cells are addressed as (col, row), zero based, with (0, 0) at the compound's
	-X / -Z corner. A turret is addressed by the cell at its min corner plus its size in
	cells. Positions are arena-local studs.
]]
local PlacementGrid = {}

local CELL = ArenaConfig.CELL
local HALF_X = ArenaConfig.COMPOUND_HALF_X
local HALF_Z = ArenaConfig.COMPOUND_HALF_Z

PlacementGrid.COLUMNS = math.floor(HALF_X * 2 / CELL)
PlacementGrid.ROWS = math.floor(HALF_Z * 2 / CELL)

local COLUMNS, ROWS = PlacementGrid.COLUMNS, PlacementGrid.ROWS

local function key(col, row)
	return row * COLUMNS + col
end

local reserved = {}
for _, area in ipairs(ArenaConfig.RESERVED) do
	for col = 0, COLUMNS - 1 do
		for row = 0, ROWS - 1 do
			local x0, z0 = -HALF_X + col * CELL, -HALF_Z + row * CELL
			local overlaps = x0 < area.MaxX and x0 + CELL > area.MinX and z0 < area.MaxZ and z0 + CELL > area.MinZ
			if overlaps then
				reserved[key(col, row)] = true
			end
		end
	end
end

-- Local position of the middle of a footprint that is `cells` wide with its min corner at (col, row)
function PlacementGrid.FootprintCenter(col, row, cells)
	return Vector3.new(-HALF_X + (col + cells / 2) * CELL, 0, -HALF_Z + (row + cells / 2) * CELL)
end

-- Min-corner cell whose footprint is centered closest to the local point
function PlacementGrid.Snap(localPoint, cells)
	local col = math.round((localPoint.X + HALF_X) / CELL - cells / 2)
	local row = math.round((localPoint.Z + HALF_Z) / CELL - cells / 2)
	return col, row
end

function PlacementGrid.IsReserved(col, row)
	return reserved[key(col, row)] == true
end

-- Cells taken by turrets already in the folder (they carry CellCol / CellRow / Cells attributes)
function PlacementGrid.CollectOccupancy(turretFolder)
	local occupied = {}
	for _, turret in ipairs(turretFolder:GetChildren()) do
		local col, row, cells = turret:GetAttribute("CellCol"), turret:GetAttribute("CellRow"), turret:GetAttribute("Cells")
		if col and row and cells then
			for dc = 0, cells - 1 do
				for dr = 0, cells - 1 do
					occupied[key(col + dc, row + dr)] = true
				end
			end
		end
	end
	return occupied
end

function PlacementGrid.Validate(col, row, cells, occupied)
	if col < 0 or row < 0 or col + cells > COLUMNS or row + cells > ROWS then
		return false, "Build inside the fence"
	end
	for dc = 0, cells - 1 do
		for dr = 0, cells - 1 do
			if reserved[key(col + dc, row + dr)] then
				return false, "Keep the house and walkways clear"
			end
			if occupied[key(col + dc, row + dr)] then
				return false, "Another turret is in the way"
			end
		end
	end
	return true
end

return PlacementGrid
