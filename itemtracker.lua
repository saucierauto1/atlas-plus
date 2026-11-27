-- Item Tracker for Bee Swarm Simulator — by iblame._
-- Tracks every inventory item (eggs, treats, tickets, planters, materials...), plus honey,
-- stickers and beequips: what you have, what you gained / used this session, and gained per hour.
-- Optional Discord webhook summary on a timer.

if _G.ItemTrackerLoaded and _G.ItemTrackerGui then
	pcall(function() _G.ItemTrackerGui:Destroy() end)
end
_G.ItemTrackerLoaded = true

while not game:IsLoaded() do
	task.wait()
end

local function getService(name)
	local service = game:GetService(name)
	return cloneref and cloneref(service) or service
end

local Players = getService("Players")
local ReplicatedStorage = getService("ReplicatedStorage")
local HttpService = getService("HttpService")
local UserInputService = getService("UserInputService")
local CoreGui = getService("CoreGui")

local localPlayer = Players.LocalPlayer
while not localPlayer:FindFirstChild("CoreStats") do
	task.wait(0.5)
end

------------------------------------------------------------------------
-- Game data
------------------------------------------------------------------------

-- Run a game module function at a normal game thread identity (like the game's own scripts)
local function gameCall(fn, ...)
	if not setthreadidentity then
		return pcall(fn, ...)
	end
	local args = table.pack(...)
	local done, ok, result = false, nil, nil
	task.spawn(function()
		pcall(setthreadidentity, 5)
		ok, result = pcall(function()
			return fn(table.unpack(args, 1, args.n))
		end)
		done = true
	end)
	local started = os.clock()
	while not done and os.clock() - started < 5 do
		task.wait()
	end
	return ok, result
end

local StatCache = require(ReplicatedStorage:WaitForChild("ClientStatCache"))
local EggTypesModule = ReplicatedStorage:FindFirstChild("EggTypes") and require(ReplicatedStorage.EggTypes)

local displayNames = {}
local function loadNames()
	if not EggTypesModule or not EggTypesModule.GetTypes then
		return
	end
	local ok, types = gameCall(EggTypesModule.GetTypes)
	if ok and type(types) == "table" then
		for key, info in pairs(types) do
			if type(info) == "table" and type(info.DisplayName) == "string" then
				displayNames[key] = info.DisplayName
			end
		end
	end
end
loadNames()

local function prettyName(key)
	if displayNames[key] then
		return displayNames[key]
	end
	-- "SuperSmoothie" -> "Super Smoothie"
	local spaced = string.gsub(tostring(key), "(%l)(%u)", "%1 %2")
	return spaced
end

local function countArrays(tbl, skipKey)
	local total = 0
	if type(tbl) ~= "table" then
		return 0
	end
	for key, value in pairs(tbl) do
		if key ~= skipKey and type(value) == "table" then
			total += #value
		end
	end
	return total
end

-- Returns { [key] = amount } for everything we track
local function readAll()
	local ok, cache = gameCall(StatCache.Get, nil)
	if not ok or type(cache) ~= "table" then
		return nil
	end

	local items = {}

	if type(cache.Eggs) == "table" then
		for key, amount in pairs(cache.Eggs) do
			if type(amount) == "number" then
				items[key] = amount
			end
		end
	end

	pcall(function()
		items["@Honey"] = localPlayer.CoreStats.Honey.Value
	end)

	pcall(function()
		local stickers = cache.Stickers
		if type(stickers) == "table" then
			items["@Stickers"] = countArrays(stickers, "Stack")
			if type(stickers.Stack) == "table" and type(stickers.Stack.IDs) == "table" then
				items["@StickerStack"] = #stickers.Stack.IDs
			end
		end
	end)

	pcall(function()
		if type(cache.Beequips) == "table" then
			items["@Beequips"] = countArrays(cache.Beequips)
		end
	end)

	return items
end

local specialNames = {
	["@Honey"] = "Honey",
	["@Stickers"] = "Stickers (book)",
	["@StickerStack"] = "Sticker Stack",
	["@Beequips"] = "Beequips",
}

local function nameOf(key)
	return specialNames[key] or prettyName(key)
end

------------------------------------------------------------------------
-- Tracking
------------------------------------------------------------------------

local tracker = {
	start = os.clock(),
	baseline = {},
	current = {},
	gained = {},
	used = {},
	ready = false,
}

local function resetTracker()
	tracker.start = os.clock()
	tracker.gained = {}
	tracker.used = {}
	tracker.baseline = {}
	for key, amount in pairs(tracker.current) do
		tracker.baseline[key] = amount
	end
end

local function poll()
	local items = readAll()
	if not items then
		return false
	end

	if not tracker.ready then
		tracker.current = items
		resetTracker()
		tracker.ready = true
		return true
	end

	local changed = false
	-- items that disappeared count as going to 0
	for key, old in pairs(tracker.current) do
		if items[key] == nil and old ~= 0 then
			items[key] = 0
		end
	end

	for key, amount in pairs(items) do
		local old = tracker.current[key] or 0
		local delta = amount - old
		if delta > 0 then
			tracker.gained[key] = (tracker.gained[key] or 0) + delta
			changed = true
		elseif delta < 0 then
			tracker.used[key] = (tracker.used[key] or 0) - delta
			changed = true
		end
	end

	tracker.current = items
	return changed
end

local function elapsedHours()
	return math.max(os.clock() - tracker.start, 1) / 3600
end

local suffixes = { "", "K", "M", "B", "T", "Qd", "Qn", "Sx" }
local function short(n)
	n = tonumber(n) or 0
	local negative = n < 0
	n = math.abs(n)
	local index = 1
	while n >= 1000 and index < #suffixes do
		n /= 1000
		index += 1
	end
	local text
	if index == 1 then
		text = tostring(math.floor(n + 0.5))
	else
		text = (n >= 100 and string.format("%.0f", n) or n >= 10 and string.format("%.1f", n) or string.format("%.2f", n)) .. suffixes[index]
	end
	return (negative and "-" or "") .. text
end

local function perHour(key)
	local gained = tracker.gained[key] or 0
	if gained == 0 or os.clock() - tracker.start < 60 then
		return gained == 0 and "-" or "..."
	end
	return short(gained / elapsedHours())
end

local function formatTime(seconds)
	seconds = math.floor(seconds)
	return string.format("%dh %02dm %02ds", seconds // 3600, (seconds % 3600) // 60, seconds % 60)
end

------------------------------------------------------------------------
-- Settings (saved to the executor workspace)
------------------------------------------------------------------------

local settingsFile = "itemtracker-" .. localPlayer.Name .. ".json"
local settings = {
	webhook = "",
	webhookEnabled = false,
	interval = 30,
	onlyChanged = true,
	sort = "Gained",
	minimized = false,
}

pcall(function()
	if isfile and isfile(settingsFile) then
		local saved = HttpService:JSONDecode(readfile(settingsFile))
		for key, value in pairs(saved) do
			if settings[key] ~= nil and type(value) == type(settings[key]) then
				settings[key] = value
			end
		end
	end
end)

local function saveSettings()
	pcall(function()
		if writefile then
			writefile(settingsFile, HttpService:JSONEncode(settings))
		end
	end)
end

------------------------------------------------------------------------
-- Webhook
------------------------------------------------------------------------

local httpRequest = (syn and syn.request) or http_request or request or (http and http.request) or (fluxus and fluxus.request)

local function buildReport()
	local rows = {}
	for key, amount in pairs(tracker.gained) do
		if key ~= "@Honey" and amount > 0 then
			table.insert(rows, key)
		end
	end
	table.sort(rows, function(a, b)
		return (tracker.gained[a] or 0) > (tracker.gained[b] or 0)
	end)

	local lines = {}
	local length = 0
	for _, key in ipairs(rows) do
		local line = string.format("**%s** +%s (%s/hr) · have %s", nameOf(key), short(tracker.gained[key]), perHour(key), short(tracker.current[key] or 0))
		if length + #line > 3800 then
			table.insert(lines, string.format("...and %d more", #rows - #lines))
			break
		end
		table.insert(lines, line)
		length += #line + 1
	end

	local usedLines = {}
	local usedRows = {}
	for key, amount in pairs(tracker.used) do
		if key ~= "@Honey" and amount > 0 then
			table.insert(usedRows, key)
		end
	end
	table.sort(usedRows, function(a, b)
		return (tracker.used[a] or 0) > (tracker.used[b] or 0)
	end)
	local usedLength = 0
	for _, key in ipairs(usedRows) do
		local line = string.format("%s -%s", nameOf(key), short(tracker.used[key]))
		if usedLength + #line > 950 then
			break
		end
		table.insert(usedLines, line)
		usedLength += #line + 2
	end

	local honeyGained = (tracker.gained["@Honey"] or 0) - (tracker.used["@Honey"] or 0)

	return {
		username = "Item Tracker",
		embeds = {
			{
				title = "Item Tracker · " .. localPlayer.Name,
				description = #lines > 0 and table.concat(lines, "\n") or "No items gained yet.",
				color = 0xF5B700,
				fields = {
					{ name = "Session", value = formatTime(os.clock() - tracker.start), inline = true },
					{ name = "Honey", value = short(honeyGained) .. " (" .. short(honeyGained / elapsedHours()) .. "/hr)", inline = true },
					{ name = "Used", value = #usedLines > 0 and table.concat(usedLines, ", ") or "Nothing", inline = false },
				},
				footer = { text = "Item Tracker by iblame._" },
				timestamp = DateTime.now():ToIsoDate(),
			},
		},
	}
end

local function sendWebhook()
	if settings.webhook == "" or not httpRequest then
		return false, not httpRequest and "Your executor has no request function" or "No webhook URL"
	end
	local ok, response = pcall(httpRequest, {
		Url = settings.webhook,
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json" },
		Body = HttpService:JSONEncode(buildReport()),
	})
	if not ok then
		return false, tostring(response)
	end
	local code = type(response) == "table" and (response.StatusCode or response.Status) or 0
	if code ~= 0 and (code < 200 or code >= 300) then
		return false, "Discord replied " .. tostring(code)
	end
	return true
end

------------------------------------------------------------------------
-- GUI
------------------------------------------------------------------------

local colors = {
	bg = Color3.fromRGB(24, 24, 28),
	panel = Color3.fromRGB(34, 34, 40),
	row = Color3.fromRGB(40, 40, 47),
	text = Color3.fromRGB(235, 235, 240),
	dim = Color3.fromRGB(150, 150, 160),
	accent = Color3.fromRGB(245, 183, 0),
	green = Color3.fromRGB(110, 210, 120),
	red = Color3.fromRGB(230, 110, 110),
}

local function make(class, props, children)
	local instance = Instance.new(class)
	for key, value in pairs(props or {}) do
		instance[key] = value
	end
	for _, child in ipairs(children or {}) do
		child.Parent = instance
	end
	return instance
end

local function corner(radius)
	return make("UICorner", { CornerRadius = UDim.new(0, radius or 6) })
end

local screenGui = make("ScreenGui", {
	Name = "ItemTracker",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	DisplayOrder = 50,
})
pcall(function()
	if syn and syn.protect_gui then
		syn.protect_gui(screenGui)
	end
end)
screenGui.Parent = (gethui and gethui()) or CoreGui
_G.ItemTrackerGui = screenGui

local WIDTH, HEIGHT = 470, 400

local window = make("Frame", {
	Name = "Window",
	Size = UDim2.fromOffset(WIDTH, HEIGHT),
	Position = UDim2.new(0, 20, 0.5, -HEIGHT / 2),
	BackgroundColor3 = colors.bg,
	BorderSizePixel = 0,
	Parent = screenGui,
}, { corner(8), make("UIStroke", { Color = Color3.fromRGB(60, 60, 70), Thickness = 1 }) })

-- keep it usable on small screens
local scale = make("UIScale", { Parent = window })
local function fitScreen()
	local camera = workspace.CurrentCamera
	if camera then
		local viewport = camera.ViewportSize
		scale.Scale = math.min(1, (viewport.X - 20) / WIDTH, (viewport.Y - 20) / HEIGHT)
	end
end
fitScreen()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitScreen)
end

local titleBar = make("Frame", {
	Size = UDim2.new(1, 0, 0, 32),
	BackgroundColor3 = colors.panel,
	BorderSizePixel = 0,
	Parent = window,
}, { corner(8) })

make("TextLabel", {
	Size = UDim2.new(1, -150, 1, 0),
	Position = UDim2.fromOffset(12, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	TextColor3 = colors.accent,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "Item Tracker",
	Parent = titleBar,
})

local timerLabel = make("TextLabel", {
	Size = UDim2.new(0, 100, 1, 0),
	Position = UDim2.new(1, -170, 0, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = colors.dim,
	TextXAlignment = Enum.TextXAlignment.Right,
	Text = "0h 00m 00s",
	Parent = titleBar,
})

local function titleButton(text, offset)
	return make("TextButton", {
		Size = UDim2.fromOffset(26, 22),
		Position = UDim2.new(1, offset, 0.5, -11),
		BackgroundColor3 = colors.row,
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = colors.text,
		Text = text,
		AutoButtonColor = true,
		Parent = titleBar,
	}, { corner(5) })
end

local minimizeButton = titleButton("–", -62)
local closeButton = titleButton("×", -32)

local body = make("Frame", {
	Size = UDim2.new(1, -16, 1, -40),
	Position = UDim2.fromOffset(8, 36),
	BackgroundTransparency = 1,
	Parent = window,
})

-- dragging (mouse + touch)
do
	local dragging, dragStart, startPos
	titleBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, dragStart, startPos = true, input.Position, window.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			window.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end)
end

-- tabs
local tabBar = make("Frame", { Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, Parent = body })
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), Parent = tabBar })

local pages = {}
local tabButtons = {}
local function addTab(name)
	local button = make("TextButton", {
		Size = UDim2.fromOffset(90, 26),
		BackgroundColor3 = colors.row,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = colors.text,
		Text = name,
		Parent = tabBar,
	}, { corner(5) })
	local page = make("Frame", {
		Size = UDim2.new(1, 0, 1, -32),
		Position = UDim2.fromOffset(0, 32),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = body,
	})
	pages[name] = page
	tabButtons[name] = button
	button.MouseButton1Click:Connect(function()
		for tabName, otherPage in pairs(pages) do
			otherPage.Visible = tabName == name
			tabButtons[tabName].BackgroundColor3 = tabName == name and colors.accent or colors.row
			tabButtons[tabName].TextColor3 = tabName == name and colors.bg or colors.text
		end
	end)
	return page, button
end

local itemsPage, itemsTab = addTab("Items")
local webhookPage = addTab("Webhook")

-- Items page: search + filters
local searchBox = make("TextBox", {
	Size = UDim2.new(1, -230, 0, 26),
	BackgroundColor3 = colors.panel,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = colors.text,
	PlaceholderText = "Search items...",
	PlaceholderColor3 = colors.dim,
	Text = "",
	ClearTextOnFocus = false,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = itemsPage,
}, { corner(5), make("UIPadding", { PaddingLeft = UDim.new(0, 8) }) })

local function smallButton(text, width, xOffset, parent)
	return make("TextButton", {
		Size = UDim2.fromOffset(width, 26),
		Position = UDim2.new(1, xOffset, 0, 0),
		BackgroundColor3 = colors.row,
		Font = Enum.Font.Gotham,
		TextSize = 11,
		TextColor3 = colors.text,
		Text = text,
		Parent = parent,
	}, { corner(5) })
end

local changedButton = smallButton("", 90, -224, itemsPage)
local sortButton = smallButton("", 76, -128, itemsPage)
local resetButton = smallButton("Reset", 46, -46, itemsPage)

local header = make("Frame", {
	Size = UDim2.new(1, 0, 0, 20),
	Position = UDim2.fromOffset(0, 32),
	BackgroundTransparency = 1,
	Parent = itemsPage,
})

local columns = {
	{ "Item", 0, 0.38, Enum.TextXAlignment.Left },
	{ "Have", 0.38, 0.15, Enum.TextXAlignment.Right },
	{ "Gained", 0.53, 0.16, Enum.TextXAlignment.Right },
	{ "Used", 0.69, 0.14, Enum.TextXAlignment.Right },
	{ "/hr", 0.83, 0.15, Enum.TextXAlignment.Right },
}
for _, column in ipairs(columns) do
	make("TextLabel", {
		Size = UDim2.new(column[3], -6, 1, 0),
		Position = UDim2.new(column[2], 6, 0, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 11,
		TextColor3 = colors.dim,
		TextXAlignment = column[4],
		Text = column[1],
		Parent = header,
	})
end

local list = make("ScrollingFrame", {
	Size = UDim2.new(1, 0, 1, -56),
	Position = UDim2.fromOffset(0, 54),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 4,
	ScrollBarImageColor3 = colors.dim,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	Parent = itemsPage,
})
make("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })

local emptyLabel = make("TextLabel", {
	Size = UDim2.new(1, 0, 0, 40),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = colors.dim,
	Text = "Loading your inventory...",
	TextWrapped = true,
	LayoutOrder = 0,
	Parent = list,
})

local rows = {}
local function getRow(key)
	local row = rows[key]
	if row then
		return row
	end
	local frame = make("Frame", {
		Size = UDim2.new(1, -6, 0, 22),
		BackgroundColor3 = colors.row,
		BorderSizePixel = 0,
		Parent = list,
	}, { corner(4) })
	local labels = {}
	for index, column in ipairs(columns) do
		labels[index] = make("TextLabel", {
			Size = UDim2.new(column[3], -6, 1, 0),
			Position = UDim2.new(column[2], 6, 0, 0),
			BackgroundTransparency = 1,
			Font = index == 1 and Enum.Font.GothamMedium or Enum.Font.Gotham,
			TextSize = 12,
			TextColor3 = index == 3 and colors.green or index == 4 and colors.red or colors.text,
			TextXAlignment = column[4],
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = "",
			Parent = frame,
		})
	end
	labels[1].Text = nameOf(key)
	row = { frame = frame, labels = labels }
	rows[key] = row
	return row
end

local function refreshButtons()
	changedButton.Text = settings.onlyChanged and "Changed only" or "All items"
	changedButton.BackgroundColor3 = settings.onlyChanged and colors.accent or colors.row
	changedButton.TextColor3 = settings.onlyChanged and colors.bg or colors.text
	sortButton.Text = "Sort: " .. settings.sort
end

local function refreshList()
	local query = string.lower(searchBox.Text)
	local keys = {}
	local seen = {}

	local function consider(key)
		if seen[key] then
			return
		end
		seen[key] = true
		local changed = (tracker.gained[key] or 0) > 0 or (tracker.used[key] or 0) > 0
		local have = tracker.current[key] or 0
		if settings.onlyChanged and not changed then
			return
		end
		if not settings.onlyChanged and not changed and have <= 0 then
			return
		end
		if query ~= "" and not string.find(string.lower(nameOf(key)), query, 1, true) then
			return
		end
		table.insert(keys, key)
	end

	for key in pairs(tracker.current) do
		consider(key)
	end
	for key in pairs(tracker.gained) do
		consider(key)
	end
	for key in pairs(tracker.used) do
		consider(key)
	end

	table.sort(keys, function(a, b)
		if settings.sort == "Gained" then
			local ga, gb = tracker.gained[a] or 0, tracker.gained[b] or 0
			if ga ~= gb then
				return ga > gb
			end
		elseif settings.sort == "Have" then
			local ha, hb = tracker.current[a] or 0, tracker.current[b] or 0
			if ha ~= hb then
				return ha > hb
			end
		end
		return nameOf(a) < nameOf(b)
	end)

	local visible = {}
	for index, key in ipairs(keys) do
		local row = getRow(key)
		visible[key] = true
		row.frame.LayoutOrder = index
		row.frame.Visible = true
		row.labels[2].Text = short(tracker.current[key] or 0)
		row.labels[3].Text = (tracker.gained[key] or 0) > 0 and "+" .. short(tracker.gained[key]) or "-"
		row.labels[4].Text = (tracker.used[key] or 0) > 0 and "-" .. short(tracker.used[key]) or "-"
		row.labels[5].Text = perHour(key)
	end
	for key, row in pairs(rows) do
		if not visible[key] then
			row.frame.Visible = false
		end
	end

	if not tracker.ready then
		emptyLabel.Text = "Loading your inventory..."
		emptyLabel.Visible = true
	elseif #keys == 0 then
		emptyLabel.Text = query ~= "" and "No items match your search." or settings.onlyChanged and "Nothing gained or used yet. Items show up here as soon as they change.\nTap \"Changed only\" to see everything you own." or "No items found."
		emptyLabel.Visible = true
	else
		emptyLabel.Visible = false
	end
end

changedButton.MouseButton1Click:Connect(function()
	settings.onlyChanged = not settings.onlyChanged
	saveSettings()
	refreshButtons()
	refreshList()
end)

local sortOrder = { "Gained", "Have", "Name" }
sortButton.MouseButton1Click:Connect(function()
	local index = table.find(sortOrder, settings.sort) or 0
	settings.sort = sortOrder[index % #sortOrder + 1]
	saveSettings()
	refreshButtons()
	refreshList()
end)

resetButton.MouseButton1Click:Connect(function()
	resetTracker()
	refreshList()
end)

searchBox:GetPropertyChangedSignal("Text"):Connect(refreshList)

-- Webhook page
local function label(text, y, parent)
	return make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 16),
		Position = UDim2.fromOffset(0, y),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = colors.dim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = text,
		Parent = parent,
	})
end

local function input(y, placeholder, text, parent)
	return make("TextBox", {
		Size = UDim2.new(1, 0, 0, 28),
		Position = UDim2.fromOffset(0, y),
		BackgroundColor3 = colors.panel,
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = colors.text,
		PlaceholderText = placeholder,
		PlaceholderColor3 = colors.dim,
		Text = text,
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = parent,
	}, { corner(5), make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }) })
end

label("Discord webhook URL", 0, webhookPage)
local urlBox = input(18, "https://discord.com/api/webhooks/...", settings.webhook, webhookPage)
label("Send every (minutes)", 56, webhookPage)
local intervalBox = input(74, "30", tostring(settings.interval), webhookPage)
intervalBox.Size = UDim2.fromOffset(100, 28)

local enableButton = make("TextButton", {
	Size = UDim2.fromOffset(150, 30),
	Position = UDim2.fromOffset(0, 116),
	BackgroundColor3 = colors.row,
	Font = Enum.Font.GothamBold,
	TextSize = 12,
	TextColor3 = colors.text,
	Text = "",
	Parent = webhookPage,
}, { corner(5) })

local sendButton = make("TextButton", {
	Size = UDim2.fromOffset(110, 30),
	Position = UDim2.fromOffset(160, 116),
	BackgroundColor3 = colors.row,
	Font = Enum.Font.GothamBold,
	TextSize = 12,
	TextColor3 = colors.text,
	Text = "Send now",
	Parent = webhookPage,
}, { corner(5) })

local statusLabel = make("TextLabel", {
	Size = UDim2.new(1, 0, 0, 60),
	Position = UDim2.fromOffset(0, 156),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = colors.dim,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
	Text = "Sends what you've gained this session (with per-hour rates), what you've used and your honey gained.",
	Parent = webhookPage,
})

local lastSent = os.clock()
local function refreshEnable()
	enableButton.Text = settings.webhookEnabled and "Auto send: ON" or "Auto send: OFF"
	enableButton.BackgroundColor3 = settings.webhookEnabled and colors.accent or colors.row
	enableButton.TextColor3 = settings.webhookEnabled and colors.bg or colors.text
end

urlBox.FocusLost:Connect(function()
	settings.webhook = string.gsub(urlBox.Text, "%s", "")
	urlBox.Text = settings.webhook
	saveSettings()
end)

intervalBox.FocusLost:Connect(function()
	local minutes = tonumber(intervalBox.Text)
	settings.interval = minutes and math.clamp(math.floor(minutes), 1, 1440) or settings.interval
	intervalBox.Text = tostring(settings.interval)
	saveSettings()
end)

enableButton.MouseButton1Click:Connect(function()
	settings.webhookEnabled = not settings.webhookEnabled
	lastSent = os.clock()
	saveSettings()
	refreshEnable()
end)

local function doSend()
	statusLabel.Text = "Sending..."
	local ok, err = sendWebhook()
	lastSent = os.clock()
	statusLabel.Text = ok and ("Sent at " .. os.date("%H:%M:%S")) or ("Failed: " .. tostring(err))
	statusLabel.TextColor3 = ok and colors.green or colors.red
end

sendButton.MouseButton1Click:Connect(function()
	task.spawn(doSend)
end)

-- minimize / close
local function applyMinimized()
	body.Visible = not settings.minimized
	window.Size = settings.minimized and UDim2.fromOffset(WIDTH, 32) or UDim2.fromOffset(WIDTH, HEIGHT)
	minimizeButton.Text = settings.minimized and "+" or "–"
end

minimizeButton.MouseButton1Click:Connect(function()
	settings.minimized = not settings.minimized
	saveSettings()
	applyMinimized()
end)

local running = true
closeButton.MouseButton1Click:Connect(function()
	running = false
	_G.ItemTrackerLoaded = nil
	screenGui:Destroy()
end)
screenGui.Destroying:Connect(function()
	running = false
end)

-- start on the Items tab
for tabName, page in pairs(pages) do
	page.Visible = tabName == "Items"
end
itemsTab.BackgroundColor3 = colors.accent
itemsTab.TextColor3 = colors.bg
refreshButtons()
refreshEnable()
applyMinimized()
refreshList()

------------------------------------------------------------------------
-- Main loop
------------------------------------------------------------------------

task.spawn(function()
	local lastNameLoad = os.clock()
	while running do
		local ok = pcall(poll)
		if ok and tracker.ready then
			-- names can fail to load at the very start; retry now and then for unknown items
			if os.clock() - lastNameLoad > 60 then
				lastNameLoad = os.clock()
				for key in pairs(tracker.current) do
					if not displayNames[key] and not specialNames[key] then
						loadNames()
						for rowKey, row in pairs(rows) do
							row.labels[1].Text = nameOf(rowKey)
						end
						break
					end
				end
			end
		end

		timerLabel.Text = formatTime(os.clock() - tracker.start)
		if not settings.minimized then
			refreshList()
		end

		if settings.webhookEnabled and settings.webhook ~= "" and os.clock() - lastSent >= settings.interval * 60 then
			task.spawn(doSend)
		end

		task.wait(1)
	end
end)
