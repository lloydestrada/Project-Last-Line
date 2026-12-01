local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LobbyConfig = require(ReplicatedStorage.Config.LobbyConfig)
local MatchConfig = require(ReplicatedStorage.Config.MatchConfig)

local LobbyUIController = {}

local player = Players.LocalPlayer

local COLORS = {
	Panel = Color3.fromRGB(22, 23, 27),
	Card = Color3.fromRGB(38, 39, 45),
	Stroke = Color3.fromRGB(63, 64, 71),
	Text = Color3.fromRGB(245, 245, 247),
	Muted = Color3.fromRGB(170, 172, 181),
	Select = Color3.fromRGB(112, 28, 38),
	Good = Color3.fromRGB(184, 28, 48),
	Bad = Color3.fromRGB(107, 38, 45),
	Disabled = Color3.fromRGB(52, 56, 64),
}

local function merge(base, props)
	for key, value in pairs(props or {}) do
		base[key] = value
	end
	return base
end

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

local function label(parent, props)
	return make(
		"TextLabel",
		merge({
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium,
			TextColor3 = COLORS.Text,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextWrapped = true,
			Text = "",
		}, props),
		parent
	)
end

local function setButtonColor(button, color)
	button:SetAttribute("Base", color)
	button.BackgroundColor3 = color
end

local function button(parent, text, color, props)
	local instance = make(
		"TextButton",
		merge({
			AutoButtonColor = false,
			BorderSizePixel = 0,
			Font = Enum.Font.GothamBold,
			Text = text,
			TextColor3 = COLORS.Text,
			TextSize = 14,
			Size = UDim2.new(1, 0, 0, 40),
		}, props),
		parent
	)
	round(instance, 8)
	setButtonColor(instance, color)

	instance.MouseEnter:Connect(function()
		if instance.Active then
			instance.BackgroundColor3 = instance:GetAttribute("Base"):Lerp(Color3.new(1, 1, 1), 0.1)
		end
	end)
	instance.MouseLeave:Connect(function()
		instance.BackgroundColor3 = instance:GetAttribute("Base")
	end)
	return instance
end

local function segmented(parent, title, options, onChange)
	local section = make("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 78),
	}, parent)
	label(section, {
		Text = title,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = COLORS.Muted,
		Size = UDim2.new(1, 0, 0, 22),
	})
	local row = make("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 30),
		Size = UDim2.new(1, 0, 0, 46),
	}, section)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, row)

	local buttons = {}
	local function choose(index)
		for i, item in ipairs(buttons) do
			local selected = i == index
			setButtonColor(item.button, selected and COLORS.Select or COLORS.Card)
			item.stroke.Color = selected and Color3.fromRGB(249, 62, 78) or COLORS.Stroke
			item.stroke.Thickness = selected and 2 or 1
		end
		onChange(options[index])
	end

	local count = #options
	for index, option in ipairs(options) do
		local optionButton = button(row, option.Name, COLORS.Card, {
			Name = tostring(option.Id),
			Size = UDim2.new(1 / count, -8 * (count - 1) / count, 1, 0),
			LayoutOrder = index,
			TextSize = 14,
			TextScaled = true,
		})
		make("UITextSizeConstraint", { MaxTextSize = 16, MinTextSize = 10 }, optionButton)
		local stroke = outline(optionButton)
		optionButton.Activated:Connect(function()
			choose(index)
		end)
		buttons[index] = { button = optionButton, stroke = stroke }
	end
	return section, { Set = choose }
end

local function mapPreview(parent, id)
	local viewport = make("ViewportFrame", {
		BackgroundColor3 = Color3.fromRGB(72, 83, 101),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 1, -36),
		Ambient = Color3.fromRGB(150, 157, 176),
		LightColor = Color3.fromRGB(225, 222, 216),
		LightDirection = Vector3.new(-1, -2, -1),
	}, parent)
	local world = make("WorldModel", {}, viewport)
	local camera = make("Camera", {
		CFrame = CFrame.lookAt(Vector3.new(19, 13, 24), Vector3.new(0, 2, 0)),
		FieldOfView = 42,
	}, viewport)
	viewport.CurrentCamera = camera
	local function part(size, position, color, material)
		return make("Part", {
			Anchored = true,
			CanCollide = false,
			Size = size,
			Position = position,
			Color = color,
			Material = material or Enum.Material.SmoothPlastic,
		}, world)
	end
	local function building(x, z, width, height, depth, color)
		part(Vector3.new(width, height, depth), Vector3.new(x, height / 2, z), color)
		part(Vector3.new(width + 0.7, 0.5, depth + 0.7), Vector3.new(x, height + 0.25, z), Color3.fromRGB(37, 40, 47))
		for offset = -1, 1 do
			part(Vector3.new(1, 1.2, 0.12), Vector3.new(x + offset * width * 0.28, height * 0.58, z + depth / 2 + 0.07), Color3.fromRGB(214, 188, 135), Enum.Material.Neon)
		end
	end
	part(Vector3.new(30, 0.8, 18), Vector3.new(0, -0.5, 0), Color3.fromRGB(59, 66, 65))
	if id == "LastHouse" then
		building(-1, 0, 10, 5, 6, Color3.fromRGB(89, 80, 71))
		for _, x in ipairs({ -11, 9, 13 }) do
			part(Vector3.new(0.7, 4, 0.7), Vector3.new(x, 2, -2), Color3.fromRGB(68, 61, 52))
			part(Vector3.new(3, 4, 3), Vector3.new(x, 5, -2), Color3.fromRGB(48, 69, 61))
		end
	elseif id == "RuinedHighway" then
		part(Vector3.new(30, 0.8, 5), Vector3.new(0, 6, -4), Color3.fromRGB(87, 90, 94))
		for _, x in ipairs({ -9, 0, 9 }) do
			part(Vector3.new(1.3, 6, 1.5), Vector3.new(x, 3, -4), Color3.fromRGB(77, 80, 84))
		end
		building(0, 4, 8, 2.5, 3, Color3.fromRGB(89, 81, 70))
	else
		building(-4, 0, 9, 4, 7, Color3.fromRGB(68, 76, 80))
		building(6, -2, 6, 7, 6, Color3.fromRGB(72, 79, 83))
		part(Vector3.new(0.5, 4, 0.5), Vector3.new(6, 9, -2), Color3.fromRGB(139, 143, 145))
		part(Vector3.new(4, 0.4, 4), Vector3.new(6, 11, -2), Color3.fromRGB(139, 143, 145))
	end
end

local function buildCreatePanel(gui, remote)
	local panel = make("Frame", {
		Name = "CreatePanel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -24, 1, -32),
		BackgroundColor3 = COLORS.Panel,
		BorderSizePixel = 0,
		Visible = false,
	}, gui)
	round(panel, 12)
	outline(panel)
	make("UISizeConstraint", { MaxSize = Vector2.new(860, 650) }, panel)
	label(panel, {
		Text = "CREATE LOBBY",
		Font = Enum.Font.GothamBlack,
		TextSize = 26,
		Position = UDim2.fromOffset(22, 12),
		Size = UDim2.new(1, -90, 0, 32),
	})
	local subtitle = label(panel, {
		TextColor3 = COLORS.Muted,
		TextSize = 13,
		Position = UDim2.fromOffset(23, 43),
		Size = UDim2.new(1, -90, 0, 18),
	})
	local close = button(panel, "X", COLORS.Card, {
		Name = "Close",
		Position = UDim2.new(1, -56, 0, 14),
		Size = UDim2.fromOffset(42, 42),
		TextSize = 20,
	})
	outline(close)
	make("Frame", { BackgroundColor3 = COLORS.Good, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 73), Size = UDim2.new(1, 0, 0, 4) }, panel)
	local body = make("ScrollingFrame", {
		Name = "Options",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 77),
		Size = UDim2.new(1, 0, 1, -151),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = COLORS.Stroke,
	}, panel)
	make("UIListLayout", { Padding = UDim.new(0, 18), SortOrder = Enum.SortOrder.LayoutOrder }, body)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 18),
		PaddingBottom = UDim.new(0, 18),
		PaddingLeft = UDim.new(0, 22),
		PaddingRight = UDim.new(0, 22),
	}, body)
	local choice = { Size = MatchConfig.MAX_PLAYERS, Map = nil, Difficulty = nil, Privacy = nil }
	local sizeOptions = {}
	for count = 1, MatchConfig.MAX_PLAYERS do
		sizeOptions[count] = { Id = count, Name = tostring(count) }
	end
	local top = make("Frame", { Name = "LobbySettings", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 78), LayoutOrder = 1 }, body)
	local sizeSection, sizeControl = segmented(top, "SQUAD SIZE", sizeOptions, function(option)
		choice.Size = option.Id
	end)
	local privacySection, privacyControl = segmented(top, "PRIVACY", LobbyConfig.Privacies, function(option)
		choice.Privacy = option
	end)
	sizeSection.Name = "SquadSize"
	privacySection.Name = "Privacy"

	local maps = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 196), LayoutOrder = 2 }, body)
	label(maps, {
		Text = "MAP SELECTION",
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = COLORS.Muted,
		Size = UDim2.new(1, 0, 0, 22),
	})
	local mapRow = make("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 30),
		Size = UDim2.new(1, 0, 1, -30),
	}, maps)
	local mapLayout = make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, mapRow)
	local mapButtons = {}
	local function selectMap(index)
		choice.Map = LobbyConfig.Maps[index]
		for i, item in ipairs(mapButtons) do
			local selected = i == index
			item.stroke.Color = selected and Color3.fromRGB(249, 62, 78) or COLORS.Stroke
			item.stroke.Thickness = selected and 3 or 1
			item.check.Visible = selected
		end
	end
	for index, option in ipairs(LobbyConfig.Maps) do
		local tile = button(mapRow, "", COLORS.Card, { Name = option.Id, LayoutOrder = index, ClipsDescendants = true })
		mapPreview(tile, option.Id)
		label(tile, {
			Text = option.Name,
			Font = Enum.Font.GothamBold,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.new(0, 4, 1, -36),
			Size = UDim2.new(1, -8, 0, 36),
		})
		local check = label(tile, {
			Text = "✓",
			Font = Enum.Font.GothamBold,
			TextSize = 20,
			TextXAlignment = Enum.TextXAlignment.Center,
			BackgroundTransparency = 0,
			BackgroundColor3 = COLORS.Good,
			Position = UDim2.new(1, -34, 0, 0),
			Size = UDim2.fromOffset(34, 34),
		})
		local stroke = outline(tile)
		tile.Activated:Connect(function()
			selectMap(index)
		end)
		mapButtons[index] = { button = tile, stroke = stroke, check = check }
	end
	local difficultySection, difficultyControl = segmented(body, "DIFFICULTY", LobbyConfig.Difficulties, function(option)
		choice.Difficulty = option
	end)
	difficultySection.LayoutOrder = 3
	label(body, {
		Text = "Map previews and difficulty settings are concepts; match gameplay is not connected yet.",
		TextColor3 = COLORS.Muted,
		TextSize = 12,
		Size = UDim2.new(1, 0, 0, 32),
		LayoutOrder = 4,
	})

	local footer = make("Frame", {
		Name = "Footer",
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 22, 1, -61),
		Size = UDim2.new(1, -44, 0, 48),
	}, panel)
	local cancel = button(footer, "Cancel", COLORS.Card, { Name = "Cancel", Size = UDim2.new(0.35, -5, 1, 0), TextSize = 16 })
	outline(cancel)
	local create = button(footer, "Create Lobby", COLORS.Good, {
		Name = "Create",
		Position = UDim2.new(0.35, 5, 0, 0),
		Size = UDim2.new(0.65, -5, 1, 0),
		TextSize = 17,
	})
	local function cancelSetup()
		panel.Visible = false
		remote:FireServer("Close")
	end
	close.Activated:Connect(cancelSetup)
	cancel.Activated:Connect(cancelSetup)
	create.Activated:Connect(function()
		remote:FireServer("Create", {
			Size = choice.Size,
			Map = choice.Map.Id,
			Difficulty = choice.Difficulty.Id,
			Privacy = choice.Privacy.Id,
		})
	end)
	local function updateLayout()
		local narrow = panel.AbsoluteSize.X < 620
		top.Size = UDim2.new(1, 0, 0, narrow and 166 or 78)
		sizeSection.Size = UDim2.new(narrow and 1 or 0.5, narrow and 0 or -10, 0, 78)
		privacySection.Position = narrow and UDim2.fromOffset(0, 88) or UDim2.new(0.5, 10, 0, 0)
		privacySection.Size = UDim2.new(narrow and 1 or 0.5, narrow and 0 or -10, 0, 78)
		maps.Size = UDim2.new(1, 0, 0, narrow and 380 or 196)
		mapLayout.FillDirection = narrow and Enum.FillDirection.Vertical or Enum.FillDirection.Horizontal
		for _, item in ipairs(mapButtons) do
			item.button.Size = narrow and UDim2.new(1, 0, 0, 110) or UDim2.new(1 / #mapButtons, -20 / #mapButtons, 1, 0)
		end
	end
	panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateLayout)
	updateLayout()
	local function open(bay)
		subtitle.Text = "Bay " .. bay .. "  •  You are the host"
		sizeControl.Set(MatchConfig.MAX_PLAYERS)
		difficultyControl.Set(2)
		selectMap(1)
		privacyControl.Set(1)
		body.CanvasPosition = Vector2.zero
		panel.Visible = true
	end
	return panel, open
end

local function buildLobbyCard(gui, remote)
	local card = make("Frame", {
		Name = "LobbyCard",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 16, 0.5, 0),
		Size = UDim2.new(0, 270, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = COLORS.Panel,
		BorderSizePixel = 0,
		Visible = false,
	}, gui)
	round(card, 12)
	outline(card)
	make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, card)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 14),
		PaddingBottom = UDim.new(0, 14),
		PaddingLeft = UDim.new(0, 14),
		PaddingRight = UDim.new(0, 14),
	}, card)

	local header = label(card, {
		Text = "LOBBY",
		Font = Enum.Font.GothamBlack,
		TextSize = 18,
		Size = UDim2.new(1, 0, 0, 22),
		LayoutOrder = 1,
	})
	local details = label(card, {
		TextSize = 13,
		TextColor3 = COLORS.Muted,
		Size = UDim2.new(1, 0, 0, 18),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
	})
	local squadTitle = label(card, {
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = COLORS.Muted,
		Size = UDim2.new(1, 0, 0, 16),
		LayoutOrder = 3,
	})

	local slots = {}
	for index = 1, MatchConfig.MAX_PLAYERS do
		local slot = make("Frame", { BackgroundColor3 = COLORS.Card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 3 + index }, card)
		round(slot, 8)
		local name = label(slot, { Font = Enum.Font.GothamBold, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -80, 1, 0) })
		local tag = label(slot, {
			Font = Enum.Font.GothamBold,
			TextSize = 11,
			TextColor3 = COLORS.Muted,
			TextXAlignment = Enum.TextXAlignment.Right,
			Position = UDim2.new(1, -70, 0, 0),
			Size = UDim2.new(0, 58, 1, 0),
		})
		slots[index] = { frame = slot, name = name, tag = tag }
	end

	local actions = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 10 }, card)
	make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, actions)
	local start = button(actions, "Start Match", COLORS.Good, { LayoutOrder = 1 })
	local close = button(actions, "Close Lobby", COLORS.Bad, { LayoutOrder = 2 })

	start.Activated:Connect(function()
		remote:FireServer("Start")
	end)
	close.Activated:Connect(function()
		remote:FireServer(close.Text == "Leave Lobby" and "Leave" or "Close")
	end)

	local function update(info, isHost)
		header.Text = "BAY " .. info.Bay .. "  •  " .. (isHost and "YOUR LOBBY" or "LOBBY")
		details.Text = string.format("%s  •  %s  •  %s", info.Map or "", info.Difficulty or "", info.Privacy or "")
		squadTitle.Text = string.format("SQUAD  %d / %d", #info.Members, info.Size or MatchConfig.MAX_PLAYERS)

		for index, slot in ipairs(slots) do
			local member = info.Members[index]
			slot.frame.BackgroundColor3 = COLORS.Card
			if member then
				slot.name.Text = member.Name
				slot.name.TextColor3 = COLORS.Text
				slot.tag.Text = member.IsHost and "HOST" or ""
			elseif index <= (info.Size or 0) then
				slot.name.Text = "Open slot"
				slot.name.TextColor3 = COLORS.Muted
				slot.tag.Text = ""
			else
				slot.name.Text = "Locked"
				slot.name.TextColor3 = COLORS.Disabled
				slot.tag.Text = ""
			end
		end

		start.Visible = isHost
		close.Text = isHost and "Close Lobby" or "Leave Lobby"
		if info.State == "STARTING" then
			start.Text = "Starting in " .. (info.Countdown or "...")
			start.Active = false
			setButtonColor(start, COLORS.Disabled)
		else
			start.Text = "Start Match"
			start.Active = true
			setButtonColor(start, COLORS.Good)
		end
		card.Visible = true
	end

	return card, update
end

local function buildToast(gui)
	local toast = make("TextLabel", {
		Name = "Toast",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 80),
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = COLORS.Panel,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = COLORS.Text,
		Visible = false,
		ZIndex = 5,
	}, gui)
	round(toast, 10)
	outline(toast)
	make("UIPadding", { PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18) }, toast)

	local token = 0
	return function(text, duration)
		token += 1
		local mine = token
		toast.Text = text
		toast.Visible = true
		task.delay(duration or 3, function()
			if token == mine then
				toast.Visible = false
			end
		end)
	end
end

function LobbyUIController.Initialize()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("LobbyRemote")

	local gui = make("ScreenGui", {
		Name = "LobbyUI",
		ResetOnSpawn = false,
		DisplayOrder = 30,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))

	local createPanel, openCreate = buildCreatePanel(gui, remote)
	local card, updateCard = buildLobbyCard(gui, remote)
	local showToast = buildToast(gui)

	remote.OnClientEvent:Connect(function(kind, data, isHost)
		if kind == "Setup" then
			card.Visible = false
			openCreate(data.Bay)
		elseif kind == "State" then
			createPanel.Visible = false
			updateCard(data, isHost)
		elseif kind == "Closed" then
			createPanel.Visible = false
			card.Visible = false
			if data then
				showToast(data)
			end
		elseif kind == "Started" then
			showToast("Countdown complete. Match deployment is not available yet.", 5)
		elseif kind == "Toast" then
			showToast(data)
		end
	end)
	remote:FireServer("Sync")
end

return LobbyUIController
