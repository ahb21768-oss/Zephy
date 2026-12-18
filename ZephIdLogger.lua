local MarketplaceService = game:GetService("MarketplaceService")
local SoundService = game:GetService("SoundService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local seenIds = {}
local infoCache = {}
local loggedList = {}
local rowMap = {}
local activeSearch = ""

local previewSound = Instance.new("Sound")
previewSound.Name = "ZephPreviewSound"
previewSound.Volume = 0.75
pcall(function()
	previewSound.Parent = SoundService
end)
if not previewSound.Parent then
	previewSound.Parent = workspace
end

local currentlyPlayingId = nil
local activePlayBtn = nil

local function stopPreview()
	pcall(function()
		previewSound:Stop()
	end)
	currentlyPlayingId = nil
	if activePlayBtn and activePlayBtn.Parent then
		activePlayBtn.Text = "PLAY"
		activePlayBtn.BackgroundColor3 = Color3.fromRGB(24, 138, 104)
	end
	activePlayBtn = nil
end

previewSound.Ended:Connect(stopPreview)

local function extractAssetId(soundIdStr)
	if typeof(soundIdStr) ~= "string" then return nil end
	local digits = string.match(soundIdStr, "rbxassetid://(%d+)")
		or string.match(soundIdStr, "id=(%d+)")
		or string.match(soundIdStr, "(%d+)$")
	return tonumber(digits)
end

local function fetchAssetDetails(assetId)
	if infoCache[assetId] then
		return infoCache[assetId]
	end

	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfoAsync(assetId)
	end)

	if ok and type(info) == "table" then
		local details = {
			Name = info.Name or "Unknown Audio",
			Artist = (info.Creator and info.Creator.Name) or "Unknown Artist",
		}
		infoCache[assetId] = details
		return details
	end

	local fallback = {
		Name = "Restricted / Unknown",
		Artist = "Unknown Artist",
	}
	infoCache[assetId] = fallback
	return fallback
end

local function copyToClipboard(text)
	if type(setclipboard) == "function" then
		local ok = pcall(setclipboard, tostring(text))
		return ok
	elseif type(toclipboard) == "function" then
		local ok = pcall(toclipboard, tostring(text))
		return ok
	end
	return false
end

local function makeDraggable(frame, handle)
	local dragging = false
	local dragInput, dragStart, startPos

	handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = frame.Position

			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)

	handle.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			dragInput = input
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if input == dragInput and dragging then
			local delta = input.Position - dragStart
			frame.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y
			)
		end
	end)
end

local function matchesQuery(entry, query)
	if query == "" then return true end
	local q = string.lower(query)
	local nameMatch = string.find(string.lower(entry.Name), q, 1, true) ~= nil
	local artistMatch = string.find(string.lower(entry.Artist), q, 1, true) ~= nil
	local idMatch = string.find(tostring(entry.AssetId), q, 1, true) ~= nil
	return nameMatch or artistMatch or idMatch
end

local function createUI()
	local playerGui = player and (player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui", 5))
	if not playerGui then
		warn("Zeph ID Logger: PlayerGui not found")
		return nil
	end

	local existing = playerGui:FindFirstChild("ZephIdLoggerUI")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "ZephIdLoggerUI"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local parentOk = pcall(function()
		gui.Parent = playerGui
	end)
	if not parentOk or not gui.Parent then
		warn("Zeph ID Logger: Failed to parent ScreenGui")
		return nil
	end

	local intro = Instance.new("Frame")
	intro.Name = "IntroBanner"
	intro.Size = UDim2.new(0, 320, 0, 76)
	intro.Position = UDim2.new(0.5, -160, 0.13, 0)
	intro.BackgroundColor3 = Color3.fromRGB(11, 13, 18)
	intro.BorderSizePixel = 0
	intro.Parent = gui
	Instance.new("UICorner", intro).CornerRadius = UDim.new(0, 14)

	local introStroke = Instance.new("UIStroke", intro)
	introStroke.Color = Color3.fromRGB(45, 212, 160)
	introStroke.Thickness = 1.4

	local introTitle = Instance.new("TextLabel")
	introTitle.Size = UDim2.new(1, -24, 0, 30)
	introTitle.Position = UDim2.new(0, 12, 0, 10)
	introTitle.BackgroundTransparency = 1
	introTitle.Text = "Zeph ID Logger"
	introTitle.TextColor3 = Color3.fromRGB(242, 245, 250)
	introTitle.Font = Enum.Font.GothamBlack
	introTitle.TextSize = 18
	introTitle.Parent = intro

	local introBy = Instance.new("TextLabel")
	introBy.Size = UDim2.new(1, -24, 0, 20)
	introBy.Position = UDim2.new(0, 12, 0, 40)
	introBy.BackgroundTransparency = 1
	introBy.Text = "Made by Zephyrus"
	introBy.TextColor3 = Color3.fromRGB(45, 212, 160)
	introBy.Font = Enum.Font.GothamBold
	introBy.TextSize = 12
	introBy.Parent = intro

	task.delay(2.0, function()
		if not intro.Parent then return end
		pcall(function()
			local t1 = TweenService:Create(intro, TweenInfo.new(0.35, Enum.EasingStyle.Quad), {
				Position = UDim2.new(0.5, -160, 0.08, 0),
				BackgroundTransparency = 1,
			})
			local t2 = TweenService:Create(introTitle, TweenInfo.new(0.35), { TextTransparency = 1 })
			local t3 = TweenService:Create(introBy, TweenInfo.new(0.35), { TextTransparency = 1 })
			local t4 = TweenService:Create(introStroke, TweenInfo.new(0.35), { Transparency = 1 })
			t1:Play(); t2:Play(); t3:Play(); t4:Play()
			t1.Completed:Once(function()
				if intro.Parent then intro:Destroy() end
			end)
		end)
	end)

	local main = Instance.new("Frame")
	main.Name = "MainWindow"
	main.Size = UDim2.new(0, 485, 0, 375)
	main.Position = UDim2.new(0.5, -242, 0.5, -187)
	main.BackgroundColor3 = Color3.fromRGB(11, 13, 18)
	main.BorderSizePixel = 0
	main.Parent = gui
	Instance.new("UICorner", main).CornerRadius = UDim.new(0, 14)

	local mainStroke = Instance.new("UIStroke", main)
	mainStroke.Color = Color3.fromRGB(34, 40, 54)
	mainStroke.Thickness = 1.2

	local topBar = Instance.new("Frame")
	topBar.Name = "TopBar"
	topBar.Size = UDim2.new(1, 0, 0, 50)
	topBar.BackgroundColor3 = Color3.fromRGB(16, 19, 27)
	topBar.BorderSizePixel = 0
	topBar.Parent = main
	Instance.new("UICorner", topBar).CornerRadius = UDim.new(0, 14)

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(0.68, -14, 0, 22)
	titleLbl.Position = UDim2.new(0, 14, 0, 6)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Text = "Zeph ID Logger"
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.TextColor3 = Color3.fromRGB(244, 247, 252)
	titleLbl.Font = Enum.Font.GothamBlack
	titleLbl.TextSize = 15
	titleLbl.Parent = topBar

	local subLbl = Instance.new("TextLabel")
	subLbl.Size = UDim2.new(0.68, -14, 0, 16)
	subLbl.Position = UDim2.new(0, 14, 0, 27)
	subLbl.BackgroundTransparency = 1
	subLbl.Text = "Made by Zephyrus"
	subLbl.TextXAlignment = Enum.TextXAlignment.Left
	subLbl.TextColor3 = Color3.fromRGB(45, 212, 160)
	subLbl.Font = Enum.Font.GothamBold
	subLbl.TextSize = 11
	subLbl.Parent = topBar

	local stopBtn = Instance.new("TextButton")
	stopBtn.Size = UDim2.new(0, 54, 0, 26)
	stopBtn.Position = UDim2.new(1, -162, 0.5, -13)
	stopBtn.BackgroundColor3 = Color3.fromRGB(28, 33, 46)
	stopBtn.Text = "STOP"
	stopBtn.TextColor3 = Color3.fromRGB(220, 226, 238)
	stopBtn.Font = Enum.Font.GothamBold
	stopBtn.TextSize = 11
	stopBtn.Parent = topBar
	Instance.new("UICorner", stopBtn).CornerRadius = UDim.new(0, 7)

	local clearBtn = Instance.new("TextButton")
	clearBtn.Size = UDim2.new(0, 58, 0, 26)
	clearBtn.Position = UDim2.new(1, -102, 0.5, -13)
	clearBtn.BackgroundColor3 = Color3.fromRGB(28, 33, 46)
	clearBtn.Text = "CLEAR"
	clearBtn.TextColor3 = Color3.fromRGB(220, 226, 238)
	clearBtn.Font = Enum.Font.GothamBold
	clearBtn.TextSize = 11
	clearBtn.Parent = topBar
	Instance.new("UICorner", clearBtn).CornerRadius = UDim.new(0, 7)

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.new(0, 28, 0, 26)
	closeBtn.Position = UDim2.new(1, -38, 0.5, -13)
	closeBtn.BackgroundColor3 = Color3.fromRGB(165, 42, 62)
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 12
	closeBtn.Parent = topBar
	Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 7)

	local searchBox = Instance.new("TextBox")
	searchBox.Name = "SearchBox"
	searchBox.Size = UDim2.new(1, -148, 0, 32)
	searchBox.Position = UDim2.new(0, 12, 0, 58)
	searchBox.BackgroundColor3 = Color3.fromRGB(18, 21, 30)
	searchBox.PlaceholderText = "Search by audio name, artist, or ID..."
	searchBox.PlaceholderColor3 = Color3.fromRGB(115, 126, 148)
	searchBox.Text = ""
	searchBox.TextColor3 = Color3.fromRGB(240, 244, 250)
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.ClearTextOnFocus = false
	searchBox.Font = Enum.Font.Gotham
	searchBox.TextSize = 12
	searchBox.Parent = main
	Instance.new("UICorner", searchBox).CornerRadius = UDim.new(0, 8)
	local searchPad = Instance.new("UIPadding", searchBox)
	searchPad.PaddingLeft = UDim.new(0, 10)
	searchPad.PaddingRight = UDim.new(0, 10)
	local searchStroke = Instance.new("UIStroke", searchBox)
	searchStroke.Color = Color3.fromRGB(34, 40, 54)
	searchStroke.Thickness = 1

	local countBadge = Instance.new("TextLabel")
	countBadge.Size = UDim2.new(0, 118, 0, 32)
	countBadge.Position = UDim2.new(1, -130, 0, 58)
	countBadge.BackgroundColor3 = Color3.fromRGB(18, 21, 30)
	countBadge.Text = "TOTAL: 0"
	countBadge.TextColor3 = Color3.fromRGB(45, 212, 160)
	countBadge.Font = Enum.Font.GothamBold
	countBadge.TextSize = 12
	countBadge.Parent = main
	Instance.new("UICorner", countBadge).CornerRadius = UDim.new(0, 8)

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "AudioScroll"
	scroll.Size = UDim2.new(1, -24, 1, -104)
	scroll.Position = UDim2.new(0, 12, 0, 96)
	scroll.BackgroundColor3 = Color3.fromRGB(15, 18, 25)
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Color3.fromRGB(45, 212, 160)
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.Parent = main
	Instance.new("UICorner", scroll).CornerRadius = UDim.new(0, 10)

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll

	local pad = Instance.new("UIPadding", scroll)
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.PaddingLeft = UDim.new(0, 6)
	pad.PaddingRight = UDim.new(0, 6)

	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		scroll.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 14)
	end)

	local function applyFilter()
		activeSearch = searchBox.Text
		for _, item in ipairs(rowMap) do
			item.Frame.Visible = matchesQuery(item.Entry, activeSearch)
		end
	end

	searchBox:GetPropertyChangedSignal("Text"):Connect(applyFilter)

	stopBtn.MouseButton1Click:Connect(stopPreview)

	closeBtn.MouseButton1Click:Connect(function()
		stopPreview()
		gui:Destroy()
	end)

	clearBtn.MouseButton1Click:Connect(function()
		stopPreview()
		table.clear(loggedList)
		table.clear(seenIds)
		for _, item in ipairs(rowMap) do
			if item.Frame and item.Frame.Parent then
				item.Frame:Destroy()
			end
		end
		table.clear(rowMap)
		countBadge.Text = "TOTAL: 0"
	end)

	makeDraggable(main, topBar)

	return {
		AddEntry = function(index, entry)
			countBadge.Text = "TOTAL: " .. tostring(#loggedList)

			local row = Instance.new("Frame")
			row.Name = "AudioRow_" .. tostring(index)
			row.LayoutOrder = index
			row.Size = UDim2.new(1, -6, 0, 58)
			row.BackgroundColor3 = Color3.fromRGB(22, 26, 36)
			row.BorderSizePixel = 0
			row.Visible = matchesQuery(entry, activeSearch)
			row.Parent = scroll
			Instance.new("UICorner", row).CornerRadius = UDim.new(0, 9)

			local idxBox = Instance.new("TextLabel")
			idxBox.Size = UDim2.new(0, 32, 0, 32)
			idxBox.Position = UDim2.new(0, 8, 0.5, -16)
			idxBox.BackgroundColor3 = Color3.fromRGB(30, 36, 50)
			idxBox.Text = "#" .. tostring(index)
			idxBox.TextColor3 = Color3.fromRGB(45, 212, 160)
			idxBox.Font = Enum.Font.GothamBold
			idxBox.TextSize = 12
			idxBox.Parent = row
			Instance.new("UICorner", idxBox).CornerRadius = UDim.new(0, 7)

			local title = Instance.new("TextLabel")
			title.Size = UDim2.new(1, -175, 0, 20)
			title.Position = UDim2.new(0, 48, 0, 7)
			title.BackgroundTransparency = 1
			title.Text = entry.Name
			title.TextXAlignment = Enum.TextXAlignment.Left
			title.TextTruncate = Enum.TextTruncate.AtEnd
			title.TextColor3 = Color3.fromRGB(242, 245, 250)
			title.Font = Enum.Font.GothamBold
			title.TextSize = 12
			title.Parent = row

			local meta = Instance.new("TextLabel")
			meta.Size = UDim2.new(1, -175, 0, 18)
			meta.Position = UDim2.new(0, 48, 0, 29)
			meta.BackgroundTransparency = 1
			meta.Text = string.format("%s  •  ID: %d", entry.Artist, entry.AssetId)
			meta.TextXAlignment = Enum.TextXAlignment.Left
			meta.TextTruncate = Enum.TextTruncate.AtEnd
			meta.TextColor3 = Color3.fromRGB(152, 163, 184)
			meta.Font = Enum.Font.Gotham
			meta.TextSize = 11
			meta.Parent = row

			local playBtn = Instance.new("TextButton")
			playBtn.Size = UDim2.new(0, 56, 0, 28)
			playBtn.Position = UDim2.new(1, -126, 0.5, -14)
			playBtn.BackgroundColor3 = Color3.fromRGB(24, 138, 104)
			playBtn.Text = "PLAY"
			playBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
			playBtn.Font = Enum.Font.GothamBold
			playBtn.TextSize = 10
			playBtn.Parent = row
			Instance.new("UICorner", playBtn).CornerRadius = UDim.new(0, 7)

			local copyBtn = Instance.new("TextButton")
			copyBtn.Size = UDim2.new(0, 56, 0, 28)
			copyBtn.Position = UDim2.new(1, -64, 0.5, -14)
			copyBtn.BackgroundColor3 = Color3.fromRGB(34, 40, 54)
			copyBtn.Text = "COPY"
			copyBtn.TextColor3 = Color3.fromRGB(230, 236, 246)
			copyBtn.Font = Enum.Font.GothamBold
			copyBtn.TextSize = 10
			copyBtn.Parent = row
			Instance.new("UICorner", copyBtn).CornerRadius = UDim.new(0, 7)

			playBtn.MouseButton1Click:Connect(function()
				if currentlyPlayingId == entry.AssetId then
					stopPreview()
					return
				end
				stopPreview()
				currentlyPlayingId = entry.AssetId
				activePlayBtn = playBtn
				playBtn.Text = "STOP"
				playBtn.BackgroundColor3 = Color3.fromRGB(185, 62, 62)
				previewSound.SoundId = "rbxassetid://" .. tostring(entry.AssetId)
				previewSound.TimePosition = 0
				pcall(function()
					previewSound:Play()
				end)
			end)

			copyBtn.MouseButton1Click:Connect(function()
				local okCopy = copyToClipboard(entry.AssetId)
				copyBtn.Text = okCopy and "COPIED" or tostring(entry.AssetId)
				task.delay(1.0, function()
					if copyBtn and copyBtn.Parent then
						copyBtn.Text = "COPY"
					end
				end)
			end)

			table.insert(rowMap, { Frame = row, Entry = entry })
		end,
	}
end

local ui = nil
pcall(function()
	ui = createUI()
end)

local function logSound(soundObj)
	if not soundObj or not soundObj:IsA("Sound") then return end
	local assetId = extractAssetId(soundObj.SoundId)
	if not assetId then return end

	if seenIds[assetId] then return end
	seenIds[assetId] = true

	task.spawn(function()
		local details = fetchAssetDetails(assetId)
		local entry = {
			AssetId = assetId,
			Name = details.Name,
			Artist = details.Artist,
		}
		table.insert(loggedList, entry)
		if ui and ui.AddEntry then
			pcall(ui.AddEntry, #loggedList, entry)
		end
	end)
end

local function hookSound(obj)
	if not obj:IsA("Sound") then return end

	if obj.IsPlaying or (obj.SoundId and obj.SoundId ~= "") then
		logSound(obj)
	end

	obj.Played:Connect(function()
		logSound(obj)
	end)

	obj:GetPropertyChangedSignal("SoundId"):Connect(function()
		logSound(obj)
	end)
end

local function scanContainer(container)
	if not container then return end
	for _, desc in ipairs(container:GetDescendants()) do
		if desc:IsA("Sound") then
			hookSound(desc)
		end
	end
	container.DescendantAdded:Connect(function(desc)
		if desc:IsA("Sound") then
			hookSound(desc)
		end
	end)
end

scanContainer(workspace)
scanContainer(SoundService)
if player then
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui then
		scanContainer(playerGui)
	end
end
