local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ArenaConfig = require(ReplicatedStorage.Config.ArenaConfig)
local PlacementGrid = require(ReplicatedStorage.Modules.PlacementGrid)
local TurretConfig = require(ReplicatedStorage.Config.TurretConfig)
local TurretModels = require(ReplicatedStorage.Modules.TurretModels)

--[[
	In-match HUD and free turret placement.

	Pick a turret in the build bar (or press 1-3), move the mouse (or drag a finger) over the
	compound and click (or press PLACE) to build. The ghost snaps to the grid and is green when
	the server will accept the spot and red when it will not - the same PlacementGrid rules
	the server enforces. The grid and the reserved house / walkway cells are drawn while
	placing.
]]
local PlacementController = {}

local player = Players.LocalPlayer

local CELL = ArenaConfig.CELL
local HALF_X = ArenaConfig.COMPOUND_HALF_X
local HALF_Z = ArenaConfig.COMPOUND_HALF_Z

local COLORS = {
	Panel = Color3.fromRGB(22, 23, 27),
	Card = Color3.fromRGB(38, 39, 45),
	Stroke = Color3.fromRGB(63, 64, 71),
	Text = Color3.fromRGB(245, 245, 247),
	Muted = Color3.fromRGB(170, 172, 181),
	Select = Color3.fromRGB(112, 28, 38),
	Accent = Color3.fromRGB(184, 28, 48),
	Valid = Color3.fromRGB(80, 230, 120),
	Invalid = Color3.fromRGB(240, 70, 70),
}

local KEYS = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three }

local placementRemote
local arenaRemote

local gui, statusCard, titleLabel, subtitleLabel, buildBar, cancelButton, placeButton, toastLabel
local turretButtons = {}

local selected = nil
local arena = nil
local origin = nil
local ghosts = {}
local guides = nil
local touchPoint = nil
local busy = false
local current = { Col = 0, Row = 0, Valid = false, Reason = nil, Visible = false }

local function make(class, props, parent)
	local instance = Instance.new(class)
	for key, value in pairs(props) do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function round(parent, radius)
	return make("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function outline(parent)
	return make("UIStroke", { Color = COLORS.Stroke, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, parent)
end

local function findArena()
	local id = player:GetAttribute("ArenaId")
	local folder = Workspace:FindFirstChild("Arenas")
	return id and folder and folder:FindFirstChild("Arena_" .. id) or nil
end

local function toast(text)
	toastLabel.Text = text
	toastLabel.Visible = true
	local mine = (toastLabel:GetAttribute("Token") or 0) + 1
	toastLabel:SetAttribute("Token", mine)
	task.delay(2.2, function()
		if toastLabel:GetAttribute("Token") == mine then
			toastLabel.Visible = false
		end
	end)
end

---------------------------------------------------------------- ghost and guides
local function getGhost(id)
	local ghost = ghosts[id]
	if ghost then
		return ghost
	end

	local config = TurretConfig.Get(id)
	local cells = TurretModels.GetFootprint(config)
	local model = TurretModels.Build(config)
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.CastShadow = false
			descendant.Transparency = 0.35
		end
	end
	model.Name = "PlacementGhost"

	local highlight = make("Highlight", {
		Adornee = model,
		FillTransparency = 0.65,
		OutlineTransparency = 0.1,
	}, model)

	local size = cells * CELL - 0.5
	local footprint = make("Part", {
		Name = "Footprint",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Material = Enum.Material.Neon,
		Transparency = 0.5,
		Size = Vector3.new(size, 0.2, size),
	}, model)

	ghost = { Config = config, Cells = cells, Model = model, Highlight = highlight, Footprint = footprint }
	ghosts[id] = ghost
	return ghost
end

local function buildGuides()
	if guides then
		guides:Destroy()
	end
	guides = make("Folder", { Name = "PlacementGuides" }, nil)

	local function strip(size, position, color, transparency)
		make("Part", {
			Name = "Guide",
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Material = Enum.Material.Neon,
			Color = color,
			Transparency = transparency,
			Size = size,
			CFrame = origin * CFrame.new(position),
		}, guides)
	end

	local lineColor = Color3.fromRGB(190, 225, 255)
	for col = 0, PlacementGrid.COLUMNS do
		strip(Vector3.new(0.14, 0.06, PlacementGrid.ROWS * CELL), Vector3.new(-HALF_X + col * CELL, 0.22, 0), lineColor, 0.78)
	end
	for row = 0, PlacementGrid.ROWS do
		strip(Vector3.new(PlacementGrid.COLUMNS * CELL, 0.06, 0.14), Vector3.new(0, 0.22, -HALF_Z + row * CELL), lineColor, 0.78)
	end
	for _, area in ipairs(ArenaConfig.RESERVED) do
		strip(
			Vector3.new(area.MaxX - area.MinX, 0.08, area.MaxZ - area.MinZ),
			Vector3.new((area.MinX + area.MaxX) / 2, 0.26, (area.MinZ + area.MaxZ) / 2),
			COLORS.Invalid,
			0.82
		)
	end
	guides.Parent = Workspace
end

local function hideGhosts()
	for _, ghost in pairs(ghosts) do
		ghost.Model.Parent = nil
	end
end

---------------------------------------------------------------- selection
local function refreshButtons()
	for id, button in pairs(turretButtons) do
		local active = id == selected
		button.BackgroundColor3 = active and COLORS.Select or COLORS.Card
		button.UIStroke.Color = active and Color3.fromRGB(249, 62, 78) or COLORS.Stroke
		button.UIStroke.Thickness = active and 2 or 1
	end
	cancelButton.Visible = selected ~= nil
	placeButton.Visible = selected ~= nil and UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

local function stopPlacing()
	selected = nil
	current.Visible = false
	hideGhosts()
	if guides then
		guides.Parent = nil
	end
	refreshButtons()
end

local function startPlacing(id)
	if not arena then
		return
	end
	if selected == id then
		stopPlacing()
		return
	end
	selected = id
	hideGhosts()
	if not guides or guides.Parent == nil then
		buildGuides()
	end
	refreshButtons()
end

local function pointerPosition()
	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		return touchPoint or Workspace.CurrentCamera.ViewportSize / 2
	end
	return UserInputService:GetMouseLocation()
end

-- Where the pointer's ray meets the arena ground plane
local function groundPoint(screenPosition)
	local ray = Workspace.CurrentCamera:ViewportPointToRay(screenPosition.X, screenPosition.Y)
	if math.abs(ray.Direction.Y) < 1e-4 then
		return nil
	end
	local distance = (origin.Position.Y - ray.Origin.Y) / ray.Direction.Y
	if distance <= 0 then
		return nil
	end
	return ray.Origin + ray.Direction * distance
end

local function updateGhost()
	if not selected or not arena or not origin then
		return
	end

	local ghost = getGhost(selected)
	local hit = groundPoint(pointerPosition())
	if not hit then
		ghost.Model.Parent = nil
		current.Visible = false
		return
	end

	local col, row = PlacementGrid.Snap(origin:PointToObjectSpace(hit), ghost.Cells)
	local occupied = PlacementGrid.CollectOccupancy(arena.Turrets)
	local valid, reason = PlacementGrid.Validate(col, row, ghost.Cells, occupied)
	current.Col, current.Row, current.Valid, current.Reason, current.Visible = col, row, valid, reason, true

	local center = origin:PointToWorldSpace(PlacementGrid.FootprintCenter(col, row, ghost.Cells))
	ghost.Model:PivotTo(CFrame.new(center + Vector3.new(0, 0.5 * (ghost.Config.Scale or 1), 0)))
	ghost.Footprint.CFrame = CFrame.new(center.X, origin.Position.Y + 0.3, center.Z)

	local color = valid and COLORS.Valid or COLORS.Invalid
	ghost.Highlight.FillColor = color
	ghost.Highlight.OutlineColor = color
	ghost.Footprint.Color = color
	if ghost.Model.Parent ~= Workspace then
		ghost.Model.Parent = Workspace
	end
end

local function tryPlace()
	if busy or not selected or not current.Visible then
		return
	end
	if not current.Valid then
		toast(current.Reason or "Can't build here")
		return
	end

	busy = true
	local ok, placed, reason = pcall(function()
		return placementRemote:InvokeServer(selected, current.Col, current.Row)
	end)
	busy = false
	if not ok then
		toast("Could not place that turret")
	elseif not placed then
		toast(reason or "Can't build here")
	end
end

---------------------------------------------------------------- HUD
local function buildGui()
	gui = make("ScreenGui", {
		Name = "ArenaHUD",
		ResetOnSpawn = false,
		DisplayOrder = 20,
		Enabled = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))

	statusCard = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(330, 60),
		BackgroundColor3 = COLORS.Panel,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
	}, gui)
	round(statusCard, 10)
	outline(statusCard)
	titleLabel = make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 6),
		Size = UDim2.new(1, 0, 0, 28),
		Font = Enum.Font.GothamBlack,
		TextSize = 20,
		TextColor3 = COLORS.Text,
	}, statusCard)
	subtitleLabel = make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 33),
		Size = UDim2.new(1, 0, 0, 20),
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = COLORS.Muted,
	}, statusCard)

	local leave = make("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(84, 40),
		BackgroundColor3 = COLORS.Card,
		BorderSizePixel = 0,
		AutoButtonColor = true,
		Font = Enum.Font.GothamBold,
		Text = "Leave",
		TextSize = 14,
		TextColor3 = COLORS.Text,
	}, gui)
	round(leave, 8)
	outline(leave)
	leave.Activated:Connect(function()
		arenaRemote:FireServer("Leave")
	end)

	buildBar = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -20),
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
	}, gui)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, buildBar)

	for index, id in ipairs(TurretConfig.Order) do
		local config = TurretConfig[id]
		local cells = TurretModels.GetFootprint(config)
		local button = make("TextButton", {
			Name = id,
			LayoutOrder = index,
			Size = UDim2.fromOffset(116, 56),
			BackgroundColor3 = COLORS.Card,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Font = Enum.Font.GothamBold,
			RichText = true,
			Text = string.format("%s\n<font size='12' color='#AAACB5'>%d x %d  [%d]</font>", config.Name, cells, cells, index),
			TextSize = 14,
			TextColor3 = COLORS.Text,
		}, buildBar)
		round(button, 8)
		outline(button)
		button.Activated:Connect(function()
			startPlacing(id)
		end)
		turretButtons[id] = button
	end

	cancelButton = make("TextButton", {
		Name = "Cancel",
		LayoutOrder = 10,
		Size = UDim2.fromOffset(84, 56),
		BackgroundColor3 = COLORS.Card,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		Text = "Cancel [Q]",
		TextSize = 13,
		TextColor3 = COLORS.Text,
		Visible = false,
	}, buildBar)
	round(cancelButton, 8)
	outline(cancelButton)
	cancelButton.Activated:Connect(stopPlacing)

	placeButton = make("TextButton", {
		Name = "Place",
		LayoutOrder = 11,
		Size = UDim2.fromOffset(96, 56),
		BackgroundColor3 = COLORS.Accent,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBlack,
		Text = "PLACE",
		TextSize = 16,
		TextColor3 = COLORS.Text,
		Visible = false,
	}, buildBar)
	round(placeButton, 8)
	placeButton.Activated:Connect(tryPlace)

	toastLabel = make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -88),
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = COLORS.Panel,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = COLORS.Text,
		Visible = false,
	}, gui)
	round(toastLabel, 8)
	outline(toastLabel)
	make("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, toastLabel)
end

local function updateStatus()
	if not arena then
		return
	end
	local state = arena:GetAttribute("State")
	local wave = arena:GetAttribute("Wave") or 0
	local limit = arena:GetAttribute("WaveLimit") or 0

	if state == "Preparing" then
		local remaining = math.max(0, (arena:GetAttribute("NextWaveAt") or 0) - Workspace:GetServerTimeNow())
		titleLabel.Text = string.format("WAVE %d IN %d", wave + 1, math.ceil(remaining))
	elseif state == "Victory" then
		titleLabel.Text = "VICTORY!"
	elseif state == "Defeat" then
		titleLabel.Text = "THE GATE HAS FALLEN"
	else
		titleLabel.Text = string.format("WAVE %d / %d", wave, limit)
	end

	subtitleLabel.Text = string.format(
		"GATE %d / %d   •   ZOMBIES %d",
		arena:GetAttribute("GateHealth") or 0,
		arena:GetAttribute("GateMaxHealth") or 0,
		arena:GetAttribute("Alive") or 0
	)
end

local function onArenaChanged()
	local found = findArena()
	if found == arena then
		return
	end
	stopPlacing()
	arena = found
	origin = arena and arena:GetAttribute("Origin") or nil
	if arena and not origin then
		arena = nil
	end
	gui.Enabled = arena ~= nil
	if guides then
		guides:Destroy()
		guides = nil
	end
end

function PlacementController.Initialize()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	placementRemote = remotes:WaitForChild("PlacementRemote")
	arenaRemote = remotes:WaitForChild("ArenaRemote")
	buildGui()

	player:GetAttributeChangedSignal("ArenaId"):Connect(function()
		task.defer(onArenaChanged)
	end)
	task.spawn(function()
		-- the arena folder can replicate after the attribute, so keep checking
		while true do
			onArenaChanged()
			updateStatus()
			task.wait(0.25)
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not arena then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			tryPlace()
		elseif input.KeyCode == Enum.KeyCode.Q then
			stopPlacing()
		else
			local index = table.find(KEYS, input.KeyCode)
			if index and TurretConfig.Order[index] then
				startPlacing(TurretConfig.Order[index])
			end
		end
	end)

	local function onTouch(touch, processed)
		if not processed then
			touchPoint = Vector2.new(touch.Position.X, touch.Position.Y)
		end
	end
	UserInputService.TouchStarted:Connect(onTouch)
	UserInputService.TouchMoved:Connect(onTouch)

	RunService.RenderStepped:Connect(updateGhost)
end

return PlacementController
