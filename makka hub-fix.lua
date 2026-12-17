local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local VirtualUser = game:GetService("VirtualUser")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera

local MANAGED_GUI_NAMES = {
	"MakkaHubLauncher",
	"MakkaGhostGui",
	"MakkaSpeedGui",
	"PakkasStoneGui",
	"MakkaAutoCollectGui",
}

for _, guiName in ipairs(MANAGED_GUI_NAMES) do
	local existing = playerGui:FindFirstChild(guiName)
	if existing then
		existing:Destroy()
	end
end

local hubToggleKey = Enum.KeyCode.RightShift
local waitingForHubBind = false
local globalConnections = {}
local activeModuleCleanups = {}
local isDestructing = false

local function registerCleanup(fn)
	if type(fn) == "function" then
		table.insert(activeModuleCleanups, fn)
	end
end

local function resetCharacterMovement()
	pcall(function()
		local char = player.Character
		if not char then return end
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.PlatformStand = false
			hum.Sit = false
			hum.WalkSpeed = 16
		end
		local hrp = char:FindFirstChild("HumanoidRootPart")
		if hrp then
			for _, child in ipairs(hrp:GetChildren()) do
				if child:IsA("BodyMover") or child:IsA("LinearVelocity") or child:IsA("AlignOrientation") or child:IsA("VectorForce") then
					child:Destroy()
				end
			end
		end
	end)
end

local function destroyAllMakkaHub()
	if isDestructing then return end
	isDestructing = true
	waitingForHubBind = false

	for i = #activeModuleCleanups, 1, -1 do
		local cleanupFn = activeModuleCleanups[i]
		pcall(cleanupFn)
	end
	table.clear(activeModuleCleanups)

	for _, conn in ipairs(globalConnections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(globalConnections)

	resetCharacterMovement()

	for _, child in ipairs(playerGui:GetChildren()) do
		if table.find(MANAGED_GUI_NAMES, child.Name) then
			pcall(function()
				child:Destroy()
			end)
		end
	end

	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("BasePart") and (
			string.match(obj.Name, "^CornerMarker_")
			or obj.Name == "SellMarker"
		) then
			pcall(function()
				obj:Destroy()
			end)
		end
	end
end

table.insert(globalConnections, player.Idled:Connect(function()
	if isDestructing then return end
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new())
	end)
end))

local function makeDraggable(dragBar, targetFrame)
	local dragging = false
	local dragInput = nil
	local dragStart = nil
	local startPos = nil

	-- Start dragging from the title bar (mouse or touch).
	table.insert(globalConnections, dragBar.InputBegan:Connect(function(input)
		if isDestructing then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragInput = input
			dragStart = input.Position
			startPos = targetFrame.Position
		end
	end))

	-- Mouse movement is reported as MouseMovement; touch keeps its own input object.
	table.insert(globalConnections, UserInputService.InputChanged:Connect(function(input)
		if isDestructing or not dragging or not dragStart or not startPos then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement
			or (dragInput and input == dragInput) then
			local delta = input.Position - dragStart
			targetFrame.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y
			)
		end
	end))

	-- IMPORTANT: listen globally for release so dragging cannot get stuck
	-- when the cursor leaves the title bar or the window.
	table.insert(globalConnections, UserInputService.InputEnded:Connect(function(input)
		if not dragging then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or (dragInput and input == dragInput)
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
			dragInput = nil
			dragStart = nil
			startPos = nil
		end
	end))
end

local function createWindow(guiName, titleText, size, pos)
	local gui = Instance.new("ScreenGui")
	gui.Name = guiName
	gui.ResetOnSpawn = false
	gui.Parent = playerGui

	local frame = Instance.new("Frame", gui)
	frame.Size = size
	frame.Position = pos
	frame.BackgroundColor3 = Color3.fromRGB(13, 10, 22)
	frame.BorderSizePixel = 0
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 13)
	local windowStroke = Instance.new("UIStroke", frame)
	windowStroke.Color = Color3.fromRGB(125, 55, 205)
	windowStroke.Thickness = 1.7
	windowStroke.Transparency = 0.12
	local frameGradient = Instance.new("UIGradient", frame)
	frameGradient.Rotation = 35
	frameGradient.Color = ColorSequence.new(Color3.fromRGB(29, 19, 43), Color3.fromRGB(10, 8, 17))

	local bar = Instance.new("Frame", frame)
	bar.Size = UDim2.new(1, 0, 0, 34)
	bar.BackgroundColor3 = Color3.fromRGB(25, 17, 39)
	bar.BorderSizePixel = 0
	Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 13)
	local barGradient = Instance.new("UIGradient", bar)
	barGradient.Color = ColorSequence.new(Color3.fromRGB(58, 35, 83), Color3.fromRGB(23, 16, 35))
	barGradient.Rotation = 0
	makeDraggable(bar, frame)

	local title = Instance.new("TextLabel", bar)
	title.Size = UDim2.new(0.75, 0, 1, 0)
	title.Position = UDim2.new(0, 10, 0, 0)
	title.BackgroundTransparency = 1
	title.Text = titleText
	title.TextColor3 = Color3.fromRGB(255, 255, 255)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 12
	title.TextXAlignment = Enum.TextXAlignment.Left

	local closeBtn = Instance.new("TextButton", bar)
	closeBtn.Size = UDim2.new(0, 24, 0, 24)
	closeBtn.Position = UDim2.new(1, -29, 0.5, -12)
	closeBtn.BackgroundColor3 = Color3.fromRGB(190, 62, 82)
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 11
	Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 8)
	local closeStroke = Instance.new("UIStroke", closeBtn)
	closeStroke.Color = Color3.fromRGB(255, 150, 165)
	closeStroke.Transparency = 0.55
	closeBtn.MouseEnter:Connect(function() TweenService:Create(closeBtn, TweenInfo.new(0.12), {BackgroundColor3 = Color3.fromRGB(235, 70, 95)}):Play() end)
	closeBtn.MouseLeave:Connect(function() TweenService:Create(closeBtn, TweenInfo.new(0.12), {BackgroundColor3 = Color3.fromRGB(190, 62, 82)}):Play() end)

	-- Premium styling for every control created inside tab-launched module windows.
	-- Keeps each control's existing function and state colors, while giving it a
	-- consistent rounded, layered look with subtle hover feedback.
	local function polishControl(obj)
		if obj:IsA("TextButton") then
			obj.AutoButtonColor = false
			obj.Font = Enum.Font.GothamSemibold
			obj.TextSize = math.max(obj.TextSize, 11)
			if not obj:FindFirstChildOfClass("UICorner") then
				local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, 9) c.Parent = obj
			end
			if not obj:FindFirstChild("MakkaControlStroke") then
				local st = Instance.new("UIStroke") st.Name = "MakkaControlStroke" st.Thickness = 1 st.Transparency = 0.62 st.Color = Color3.fromRGB(155, 125, 220) st.Parent = obj
			end
			if not obj:GetAttribute("MakkaHoverBound") then
				obj:SetAttribute("MakkaHoverBound", true)
				local hoverBase = nil
				obj.MouseEnter:Connect(function()
					if obj.Parent then
						hoverBase = obj.BackgroundColor3
						TweenService:Create(obj, TweenInfo.new(0.13), {BackgroundColor3 = hoverBase:Lerp(Color3.fromRGB(155, 115, 235), 0.22)}):Play()
					end
				end)
				obj.MouseLeave:Connect(function()
					if obj.Parent and hoverBase then TweenService:Create(obj, TweenInfo.new(0.16), {BackgroundColor3 = hoverBase}):Play() end
				end)
			end
		elseif obj:IsA("TextBox") then
			obj.Font = Enum.Font.Gotham
			obj.TextSize = math.max(obj.TextSize, 11)
			obj.ClearTextOnFocus = false
			if not obj:FindFirstChildOfClass("UICorner") then
				local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, 9) c.Parent = obj
			end
			if not obj:FindFirstChild("MakkaInputStroke") then
				local st = Instance.new("UIStroke") st.Name = "MakkaInputStroke" st.Thickness = 1 st.Transparency = 0.72 st.Color = Color3.fromRGB(120, 105, 155) st.Parent = obj
			end
		elseif obj:IsA("ScrollingFrame") then
			obj.ScrollBarThickness = math.max(obj.ScrollBarThickness, 5)
			obj.ScrollBarImageColor3 = Color3.fromRGB(145, 105, 220)
			if not obj:FindFirstChildOfClass("UICorner") then
				local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, 11) c.Parent = obj
			end
		elseif obj:IsA("Frame") and obj ~= frame and obj ~= bar then
			if not obj:FindFirstChildOfClass("UICorner") then
				local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, 9) c.Parent = obj
			end
		end
	end
	for _, descendant in ipairs(frame:GetDescendants()) do polishControl(descendant) end
	local styleConnection = frame.DescendantAdded:Connect(function(descendant)
		polishControl(descendant)
	end)
	gui.Destroying:Connect(function() pcall(function() styleConnection:Disconnect() end) end)

	-- A slim accent rail makes the module windows feel less flat.
	local accentRail = Instance.new("Frame")
	accentRail.Name = "MakkaAccentRail"
	accentRail.Size = UDim2.new(0, 3, 1, -48)
	accentRail.Position = UDim2.new(0, 0, 0, 42)
	accentRail.BackgroundColor3 = Color3.fromRGB(165, 105, 255)
	accentRail.BorderSizePixel = 0
	accentRail.Parent = frame
	Instance.new("UICorner", accentRail).CornerRadius = UDim.new(1, 0)
	local railGradient = Instance.new("UIGradient", accentRail)
	railGradient.Rotation = 90
	railGradient.Color = ColorSequence.new(Color3.fromRGB(80, 205, 255), Color3.fromRGB(190, 90, 255))

	return gui, frame, closeBtn
end

-- ==========================================
-- 1. MAKKAGHOST
-- ==========================================
local function launchMakkaGhost()
	if isDestructing or playerGui:FindFirstChild("MakkaGhostGui") then return end
	local flying, noclip, flySpeed = false, false, 60
	local bv, bg, savedCols, conns = nil, nil, {}, {}
	local gui, frame, closeBtn = createWindow(
		"MakkaGhostGui",
		"MakkaGhost",
		UDim2.new(0, 230, 0, 155),
		UDim2.new(0.28, 0, 0.25, 0)
	)

	local flyBtn = Instance.new("TextButton", frame)
	flyBtn.Size = UDim2.new(0.9, 0, 0, 28)
	flyBtn.Position = UDim2.new(0.05, 0, 0, 38)
	flyBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 54)
	flyBtn.Text = "Fly [F]: OFF"
	flyBtn.TextColor3 = Color3.fromRGB(220, 220, 230)
	flyBtn.Font = Enum.Font.GothamSemibold
	flyBtn.TextSize = 11
	Instance.new("UICorner", flyBtn).CornerRadius = UDim.new(0, 5)

	local speedBox = Instance.new("TextBox", frame)
	speedBox.Size = UDim2.new(0.9, 0, 0, 26)
	speedBox.Position = UDim2.new(0.05, 0, 0, 72)
	speedBox.BackgroundColor3 = Color3.fromRGB(36, 36, 44)
	speedBox.Text = "60"
	speedBox.TextColor3 = Color3.fromRGB(255, 255, 255)
	speedBox.Font = Enum.Font.Gotham
	speedBox.TextSize = 11
	Instance.new("UICorner", speedBox).CornerRadius = UDim.new(0, 5)

	local noclipBtn = Instance.new("TextButton", frame)
	noclipBtn.Size = UDim2.new(0.9, 0, 0, 28)
	noclipBtn.Position = UDim2.new(0.05, 0, 0, 104)
	noclipBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 54)
	noclipBtn.Text = "Noclip [N]: OFF"
	noclipBtn.TextColor3 = Color3.fromRGB(220, 220, 230)
	noclipBtn.Font = Enum.Font.GothamSemibold
	noclipBtn.TextSize = 11
	Instance.new("UICorner", noclipBtn).CornerRadius = UDim.new(0, 5)

	local function stopFly()
		flying = false
		pcall(function()
			flyBtn.Text = "Fly [F]: OFF"
			flyBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 54)
		end)
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then hum.PlatformStand = false end
		if bv then pcall(function() bv:Destroy() end) bv = nil end
		if bg then pcall(function() bg:Destroy() end) bg = nil end
	end

	local function stopNoclip()
		noclip = false
		pcall(function()
			noclipBtn.Text = "Noclip [N]: OFF"
			noclipBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 54)
		end)
		for p, orig in pairs(savedCols) do
			if p and p.Parent then
				pcall(function() p.CanCollide = orig end)
			end
		end
		table.clear(savedCols)
	end

	local function toggleFly()
		if flying then
			stopFly()
			return
		end
		flying = true
		flyBtn.Text = "Fly [F]: ON"
		flyBtn.BackgroundColor3 = Color3.fromRGB(45, 165, 85)
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not hrp or not hum then
			stopFly()
			return
		end
		hum.PlatformStand = true
		bv = Instance.new("BodyVelocity", hrp)
		bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
		bv.Velocity = Vector3.zero
		bg = Instance.new("BodyGyro", hrp)
		bg.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
		bg.P = 9000
		bg.CFrame = hrp.CFrame
	end

	local function toggleNoclip()
		if noclip then
			stopNoclip()
		else
			noclip = true
			noclipBtn.Text = "Noclip [N]: ON"
			noclipBtn.BackgroundColor3 = Color3.fromRGB(45, 165, 85)
		end
	end

	local function cleanupGhost()
		stopFly()
		stopNoclip()
		for _, c in ipairs(conns) do
			pcall(function() c:Disconnect() end)
		end
		table.clear(conns)
		if gui and gui.Parent then
			pcall(function() gui:Destroy() end)
		end
	end

	registerCleanup(cleanupGhost)

	flyBtn.MouseButton1Click:Connect(toggleFly)
	noclipBtn.MouseButton1Click:Connect(toggleNoclip)
	speedBox.FocusLost:Connect(function()
		local n = tonumber(speedBox.Text)
		if n then flySpeed = math.clamp(n, 1, 1000) end
		speedBox.Text = tostring(flySpeed)
	end)

	table.insert(conns, UserInputService.InputBegan:Connect(function(inp, gp)
		if isDestructing or gp then return end
		if inp.KeyCode == Enum.KeyCode.F then
			toggleFly()
		elseif inp.KeyCode == Enum.KeyCode.N then
			toggleNoclip()
		end
	end))
	table.insert(conns, RunService.Stepped:Connect(function()
		if isDestructing then return end
		if noclip and player.Character then
			for _, p in ipairs(player.Character:GetDescendants()) do
				if p:IsA("BasePart") then
					if savedCols[p] == nil then savedCols[p] = p.CanCollide end
					p.CanCollide = false
				end
			end
		end
	end))
	table.insert(conns, RunService.RenderStepped:Connect(function()
		if isDestructing or not flying or not bv or not bg then return end
		local dir = Vector3.zero
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir += camera.CFrame.LookVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir -= camera.CFrame.LookVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir += camera.CFrame.RightVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir -= camera.CFrame.RightVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.yAxis end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.yAxis end
		bv.Velocity = (dir.Magnitude > 0) and (dir.Unit * flySpeed) or Vector3.zero
		bg.CFrame = camera.CFrame
	end))

	closeBtn.MouseButton1Click:Connect(cleanupGhost)
end

-- ==========================================
-- 2. MAKKASPEED
-- ==========================================
local function launchMakkaSpeed()
	if isDestructing or playerGui:FindFirstChild("MakkaSpeedGui") then return end
	local speedOn, customSpeed, defaultSpeed, conns = false, 50, 16, {}
	local gui, frame, closeBtn = createWindow(
		"MakkaSpeedGui",
		"MakkaSpeed",
		UDim2.new(0, 220, 0, 110),
		UDim2.new(0.28, 0, 0.52, 0)
	)

	local spdBtn = Instance.new("TextButton", frame)
	spdBtn.Size = UDim2.new(0.9, 0, 0, 28)
	spdBtn.Position = UDim2.new(0.05, 0, 0, 38)
	spdBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 54)
	spdBtn.Text = "Speed [G]: OFF"
	spdBtn.TextColor3 = Color3.fromRGB(220, 220, 230)
	spdBtn.Font = Enum.Font.GothamSemibold
	spdBtn.TextSize = 11
	Instance.new("UICorner", spdBtn).CornerRadius = UDim.new(0, 5)

	local spdBox = Instance.new("TextBox", frame)
	spdBox.Size = UDim2.new(0.9, 0, 0, 26)
	spdBox.Position = UDim2.new(0.05, 0, 0, 72)
	spdBox.BackgroundColor3 = Color3.fromRGB(36, 36, 44)
	spdBox.Text = "50"
	spdBox.TextColor3 = Color3.fromRGB(255, 255, 255)
	spdBox.Font = Enum.Font.Gotham
	spdBox.TextSize = 11
	Instance.new("UICorner", spdBox).CornerRadius = UDim.new(0, 5)

	local function apply()
		pcall(function()
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if hum then hum.WalkSpeed = speedOn and customSpeed or defaultSpeed end
		end)
	end
	local function toggle()
		speedOn = not speedOn
		spdBtn.Text = speedOn and "Speed [G]: ON" or "Speed [G]: OFF"
		spdBtn.BackgroundColor3 = speedOn and Color3.fromRGB(45, 165, 85) or Color3.fromRGB(45, 45, 54)
		apply()
	end

	local function cleanupSpeed()
		speedOn = false
		apply()
		for _, c in ipairs(conns) do
			pcall(function() c:Disconnect() end)
		end
		table.clear(conns)
		if gui and gui.Parent then
			pcall(function() gui:Destroy() end)
		end
	end

	registerCleanup(cleanupSpeed)

	spdBtn.MouseButton1Click:Connect(toggle)
	spdBox.FocusLost:Connect(function()
		local n = tonumber(spdBox.Text)
		if n then customSpeed = math.clamp(n, 1, 500) end
		spdBox.Text = tostring(customSpeed)
		if speedOn then apply() end
	end)
	table.insert(conns, UserInputService.InputBegan:Connect(function(inp, gp)
		if isDestructing or gp then return end
		if inp.KeyCode == Enum.KeyCode.G then toggle() end
	end))
	closeBtn.MouseButton1Click:Connect(cleanupSpeed)
end

-- ==========================================
-- 3. PAKKA'S STONE
-- ==========================================
local function launchPakkasStone()
	if isDestructing or playerGui:FindFirstChild("PakkasStoneGui") then return end
	local SAVE_FILE = "PakkasStone_Data_v2.json"
	local SAVE_ATTR = "PakkasStone_BackupData_v2"
	local savedState = { rootHomes = {}, folders = {} }
	local selectedFolderUI = nil
	local allFolderUIs = {}
	local activeBindCallback = nil
	local activeTeleports = {}
	local conns = {}
	local draggingHome = false
	local dragGhost = nil

	local function saveData()
		local ok, encoded = pcall(function() return HttpService:JSONEncode(savedState) end)
		if not ok then return end
		pcall(function() player:SetAttribute(SAVE_ATTR, encoded) end)
		if writefile then
			pcall(function() writefile(SAVE_FILE, encoded) end)
		end
	end

	local function loadData()
		local raw = nil
		if isfile and readfile then
			local ok, exists = pcall(function() return isfile(SAVE_FILE) end)
			if ok and exists then
				pcall(function() raw = readfile(SAVE_FILE) end)
			end
		end
		if not raw then
			raw = player:GetAttribute(SAVE_ATTR)
		end
		if type(raw) == "string" and raw ~= "" then
			local ok, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
			if ok and type(decoded) == "table" then
				savedState.rootHomes = type(decoded.rootHomes) == "table" and decoded.rootHomes or {}
				savedState.folders = type(decoded.folders) == "table" and decoded.folders or {}
			end
		end
	end

	local function cframeToTable(cf) return { cf:GetComponents() } end
	local function tableToCFrame(t)
		if type(t) == "table" and #t >= 12 then
			return CFrame.new(table.unpack(t))
		end
		return CFrame.new()
	end

	local gui, frame, closeBtn = createWindow(
		"PakkasStoneGui",
		"Pakka's Stone (Auto-Save)",
		UDim2.new(0, 325, 0, 355),
		UDim2.new(0.48, 0, 0.25, 0)
	)

	local nameBox = Instance.new("TextBox", frame)
	nameBox.Size = UDim2.new(0.92, 0, 0, 26)
	nameBox.Position = UDim2.new(0.04, 0, 0, 36)
	nameBox.BackgroundColor3 = Color3.fromRGB(40, 40, 48)
	nameBox.PlaceholderText = "Name (optional)"
	nameBox.Text = ""
	nameBox.TextColor3 = Color3.fromRGB(255, 255, 255)
	nameBox.Font = Enum.Font.Gotham
	nameBox.TextSize = 11
	Instance.new("UICorner", nameBox).CornerRadius = UDim.new(0, 5)

	local addHomeBtn = Instance.new("TextButton", frame)
	addHomeBtn.Size = UDim2.new(0.45, 0, 0, 26)
	addHomeBtn.Position = UDim2.new(0.04, 0, 0, 68)
	addHomeBtn.BackgroundColor3 = Color3.fromRGB(55, 115, 200)
	addHomeBtn.Text = "+ Add Home"
	addHomeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	addHomeBtn.Font = Enum.Font.GothamBold
	addHomeBtn.TextSize = 11
	Instance.new("UICorner", addHomeBtn).CornerRadius = UDim.new(0, 5)

	local addFolderBtn = Instance.new("TextButton", frame)
	addFolderBtn.Size = UDim2.new(0.45, 0, 0, 26)
	addFolderBtn.Position = UDim2.new(0.51, 0, 0, 68)
	addFolderBtn.BackgroundColor3 = Color3.fromRGB(190, 130, 40)
	addFolderBtn.Text = "+ Folder"
	addFolderBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	addFolderBtn.Font = Enum.Font.GothamBold
	addFolderBtn.TextSize = 11
	Instance.new("UICorner", addFolderBtn).CornerRadius = UDim.new(0, 5)

	local targetLbl = Instance.new("TextLabel", frame)
	targetLbl.Size = UDim2.new(0.92, 0, 0, 16)
	targetLbl.Position = UDim2.new(0.04, 0, 0, 97)
	targetLbl.BackgroundTransparency = 1
	targetLbl.Text = "Target: Main List (drag [=] to move)"
	targetLbl.TextColor3 = Color3.fromRGB(160, 160, 175)
	targetLbl.Font = Enum.Font.Gotham
	targetLbl.TextSize = 10
	targetLbl.TextXAlignment = Enum.TextXAlignment.Left

	local scroll = Instance.new("ScrollingFrame", frame)
	scroll.Size = UDim2.new(0.92, 0, 0, 230)
	scroll.Position = UDim2.new(0.04, 0, 0, 116)
	scroll.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	Instance.new("UICorner", scroll).CornerRadius = UDim.new(0, 6)

	local scrollLayout = Instance.new("UIListLayout", scroll)
	scrollLayout.Padding = UDim.new(0, 5)
	scrollLayout.SortOrder = Enum.SortOrder.LayoutOrder

	local pad = Instance.new("UIPadding", scroll)
	pad.PaddingTop, pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 5), UDim.new(0, 5), UDim.new(0, 5)

	local function selectFolder(folderUI)
		selectedFolderUI = folderUI
		for _, ui in ipairs(allFolderUIs) do
			ui.stroke.Color = (ui == folderUI) and Color3.fromRGB(235, 175, 55) or Color3.fromRGB(55, 55, 65)
		end
		if folderUI then
			targetLbl.Text = "Target: Folder [" .. folderUI.data.name .. "]"
			targetLbl.TextColor3 = Color3.fromRGB(235, 180, 70)
		else
			targetLbl.Text = "Target: Main List (drag [=] to move)"
			targetLbl.TextColor3 = Color3.fromRGB(160, 160, 175)
		end
	end

	local function getFolderAtPosition(pos)
		for _, fUI in ipairs(allFolderUIs) do
			local w = fUI.wrap
			if w and w.Parent and w.Visible then
				local ap, as = w.AbsolutePosition, w.AbsoluteSize
				if pos.X >= ap.X and pos.X <= ap.X + as.X and pos.Y >= ap.Y and pos.Y <= ap.Y + as.Y then
					return fUI
				end
			end
		end
		return nil
	end

	table.insert(conns, UserInputService.InputChanged:Connect(function(inp)
		if isDestructing then return end
		if draggingHome and dragGhost and inp.UserInputType == Enum.UserInputType.MouseMovement then
			dragGhost.Position = UDim2.new(0, inp.Position.X + 12, 0, inp.Position.Y - 12)
			local hovered = getFolderAtPosition(inp.Position)
			for _, fUI in ipairs(allFolderUIs) do
				if fUI == hovered then
					fUI.stroke.Color = Color3.fromRGB(60, 215, 110)
				else
					fUI.stroke.Color = (fUI == selectedFolderUI) and Color3.fromRGB(235, 175, 55) or Color3.fromRGB(55, 55, 65)
				end
			end
		end
	end))

	local function renderHomeItem(homeRecord, currentListRef, parentUI)
		local targetCF = tableToCFrame(homeRecord.cf)
		local bindEntry = { key = homeRecord.key and Enum.KeyCode[homeRecord.key] or nil, fn = nil }
		table.insert(activeTeleports, bindEntry)
		local ownerList = currentListRef

		local item = Instance.new("Frame")
		item.Name = "HomeItem_" .. tostring(homeRecord.id or HttpService:GenerateGUID(false))
		item.Size = UDim2.new(1, -2, 0, 30)
		item.BackgroundColor3 = Color3.fromRGB(38, 38, 46)
		item.Parent = parentUI
		Instance.new("UICorner", item).CornerRadius = UDim.new(0, 5)

		local dragHandle = Instance.new("TextButton", item)
		dragHandle.Size = UDim2.new(0, 18, 0, 22)
		dragHandle.Position = UDim2.new(0, 4, 0.5, -11)
		dragHandle.BackgroundColor3 = Color3.fromRGB(52, 52, 62)
		dragHandle.Text = "="
		dragHandle.TextColor3 = Color3.fromRGB(195, 195, 205)
		dragHandle.Font = Enum.Font.GothamBold
		dragHandle.TextSize = 12
		Instance.new("UICorner", dragHandle).CornerRadius = UDim.new(0, 4)

		local hName = Instance.new("TextBox", item)
		hName.Size = UDim2.new(0.36, 0, 0, 22)
		hName.Position = UDim2.new(0, 25, 0.5, -11)
		hName.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
		hName.Text = homeRecord.name
		hName.TextColor3 = Color3.fromRGB(255, 255, 255)
		hName.Font = Enum.Font.GothamSemibold
		hName.TextSize = 10
		hName.ClearTextOnFocus = false
		Instance.new("UICorner", hName).CornerRadius = UDim.new(0, 4)

		local bBtn = Instance.new("TextButton", item)
		bBtn.Size = UDim2.new(0.22, 0, 0, 22)
		bBtn.Position = UDim2.new(0.46, 0, 0.5, -11)
		bBtn.BackgroundColor3 = Color3.fromRGB(52, 52, 62)
		bBtn.Text = bindEntry.key and ("[" .. bindEntry.key.Name .. "]") or "[Bind:]"
		bBtn.TextColor3 = Color3.fromRGB(215, 215, 225)
		bBtn.Font = Enum.Font.Gotham
		bBtn.TextSize = 9
		Instance.new("UICorner", bBtn).CornerRadius = UDim.new(0, 4)

		local tpBtn = Instance.new("TextButton", item)
		tpBtn.Size = UDim2.new(0.16, 0, 0, 22)
		tpBtn.Position = UDim2.new(0.70, 0, 0.5, -11)
		tpBtn.BackgroundColor3 = Color3.fromRGB(55, 175, 85)
		tpBtn.Text = "TP"
		tpBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		tpBtn.Font = Enum.Font.GothamBold
		tpBtn.TextSize = 10
		Instance.new("UICorner", tpBtn).CornerRadius = UDim.new(0, 4)

		local delBtn = Instance.new("TextButton", item)
		delBtn.Size = UDim2.new(0.10, 0, 0, 22)
		delBtn.Position = UDim2.new(0.88, 0, 0.5, -11)
		delBtn.BackgroundColor3 = Color3.fromRGB(190, 55, 55)
		delBtn.Text = "X"
		delBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		delBtn.Font = Enum.Font.GothamBold
		delBtn.TextSize = 10
		Instance.new("UICorner", delBtn).CornerRadius = UDim.new(0, 4)

		dragHandle.InputBegan:Connect(function(inp)
			if isDestructing then return end
			if inp.UserInputType == Enum.UserInputType.MouseButton1 then
				draggingHome = true
				item.BackgroundTransparency = 0.5
				if dragGhost then dragGhost:Destroy() end
				dragGhost = Instance.new("TextLabel", gui)
				dragGhost.Size = UDim2.new(0, 140, 0, 24)
				dragGhost.Position = UDim2.new(0, inp.Position.X + 12, 0, inp.Position.Y - 12)
				dragGhost.BackgroundColor3 = Color3.fromRGB(55, 115, 200)
				dragGhost.Text = "  " .. hName.Text
				dragGhost.TextColor3 = Color3.fromRGB(255, 255, 255)
				dragGhost.Font = Enum.Font.GothamBold
				dragGhost.TextSize = 11
				dragGhost.TextXAlignment = Enum.TextXAlignment.Left
				dragGhost.ZIndex = 30
				Instance.new("UICorner", dragGhost).CornerRadius = UDim.new(0, 5)

				local endConn
				endConn = inp.Changed:Connect(function()
					if inp.UserInputState == Enum.UserInputState.End then
						if endConn then endConn:Disconnect() end
						if isDestructing then
							draggingHome = false
							if dragGhost then dragGhost:Destroy() dragGhost = nil end
							return
						end
						local dropFolder = getFolderAtPosition(inp.Position)
						local newList = dropFolder and dropFolder.data.homes or savedState.rootHomes
						local newContainer = dropFolder and dropFolder.box or scroll
						if ownerList ~= newList then
							local oldIdx = table.find(ownerList, homeRecord)
							if oldIdx then table.remove(ownerList, oldIdx) end
							table.insert(newList, homeRecord)
							ownerList = newList
							item.Parent = newContainer
							if dropFolder then dropFolder.setExpanded(true) end
							saveData()
						end
						item.BackgroundTransparency = 0
						draggingHome = false
						if dragGhost then dragGhost:Destroy() dragGhost = nil end
						selectFolder(selectedFolderUI)
					end
				end)
			end
		end)

		local function doTP()
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hrp then
				hrp.AssemblyLinearVelocity = Vector3.zero
				char:PivotTo(targetCF)
			end
		end
		bindEntry.fn = doTP

		hName.FocusLost:Connect(function()
			homeRecord.name = hName.Text
			saveData()
		end)

		bBtn.MouseButton1Click:Connect(function()
			bBtn.Text = "..."
			activeBindCallback = function(k)
				if k == Enum.KeyCode.Backspace or k == Enum.KeyCode.Escape then
					bindEntry.key = nil
					homeRecord.key = nil
					bBtn.Text = "[Bind:]"
				else
					bindEntry.key = k
					homeRecord.key = k.Name
					bBtn.Text = "[" .. k.Name .. "]"
				end
				saveData()
			end
		end)

		tpBtn.MouseButton1Click:Connect(doTP)

		delBtn.MouseButton1Click:Connect(function()
			bindEntry.key = nil
			local idx = table.find(ownerList, homeRecord)
			if idx then table.remove(ownerList, idx) end
			item:Destroy()
			saveData()
		end)
	end

	local function renderFolder(folderRecord)
		if type(folderRecord.homes) ~= "table" then
			folderRecord.homes = {}
		end

		local wrap = Instance.new("Frame")
		wrap.Name = "FolderWrap_" .. tostring(folderRecord.id or HttpService:GenerateGUID(false))
		wrap.Size = UDim2.new(1, -2, 0, 30)
		wrap.AutomaticSize = Enum.AutomaticSize.Y
		wrap.BackgroundColor3 = Color3.fromRGB(32, 32, 38)
		wrap.Parent = scroll
		Instance.new("UICorner", wrap).CornerRadius = UDim.new(0, 5)

		local st = Instance.new("UIStroke", wrap)
		st.Color = Color3.fromRGB(55, 55, 65)

		local lay = Instance.new("UIListLayout", wrap)
		lay.SortOrder = Enum.SortOrder.LayoutOrder
		lay.Padding = UDim.new(0, 3)

		local hdr = Instance.new("TextButton", wrap)
		hdr.Size = UDim2.new(1, 0, 0, 28)
		hdr.BackgroundColor3 = Color3.fromRGB(45, 44, 54)
		hdr.Text = ""
		hdr.AutoButtonColor = false
		hdr.LayoutOrder = 1
		Instance.new("UICorner", hdr).CornerRadius = UDim.new(0, 5)

		local col = Instance.new("TextButton", hdr)
		col.Size = UDim2.new(0, 22, 0, 20)
		col.Position = UDim2.new(0, 4, 0.5, -10)
		col.BackgroundColor3 = Color3.fromRGB(60, 60, 72)
		col.Text = folderRecord.expanded and "v" or ">"
		col.TextColor3 = Color3.fromRGB(255, 255, 255)
		col.Font = Enum.Font.GothamBold
		col.TextSize = 10
		Instance.new("UICorner", col).CornerRadius = UDim.new(0, 4)

		local fName = Instance.new("TextBox", hdr)
		fName.Size = UDim2.new(0.7, 0, 0, 20)
		fName.Position = UDim2.new(0, 30, 0.5, -10)
		fName.BackgroundTransparency = 1
		fName.Text = folderRecord.name
		fName.TextColor3 = Color3.fromRGB(245, 200, 90)
		fName.Font = Enum.Font.GothamBold
		fName.TextSize = 11
		fName.TextXAlignment = Enum.TextXAlignment.Left
		fName.ClearTextOnFocus = false

		local delF = Instance.new("TextButton", hdr)
		delF.Size = UDim2.new(0, 20, 0, 20)
		delF.Position = UDim2.new(1, -24, 0.5, -10)
		delF.BackgroundColor3 = Color3.fromRGB(180, 55, 55)
		delF.Text = "X"
		delF.TextColor3 = Color3.fromRGB(255, 255, 255)
		delF.Font = Enum.Font.GothamBold
		delF.TextSize = 10
		Instance.new("UICorner", delF).CornerRadius = UDim.new(0, 4)

		local box = Instance.new("Frame", wrap)
		box.Name = "FolderContent"
		box.Size = UDim2.new(1, 0, 0, 0)
		box.AutomaticSize = Enum.AutomaticSize.Y
		box.BackgroundTransparency = 1
		box.LayoutOrder = 2
		box.Visible = folderRecord.expanded
		Instance.new("UIListLayout", box).Padding = UDim.new(0, 3)

		local fPad = Instance.new("UIPadding", box)
		fPad.PaddingLeft = UDim.new(0, 8)
		fPad.PaddingBottom = UDim.new(0, 4)

		local function setExpanded(state)
			folderRecord.expanded = state
			box.Visible = state
			col.Text = state and "v" or ">"
			saveData()
		end

		local folderUI = {
			wrap = wrap,
			box = box,
			stroke = st,
			data = folderRecord,
			setExpanded = setExpanded
		}
		table.insert(allFolderUIs, folderUI)

		for _, hRec in ipairs(folderRecord.homes) do
			renderHomeItem(hRec, folderRecord.homes, box)
		end

		col.MouseButton1Click:Connect(function() setExpanded(not folderRecord.expanded) end)
		hdr.MouseButton1Click:Connect(function()
			selectFolder(selectedFolderUI == folderUI and nil or folderUI)
		end)
		fName.FocusLost:Connect(function()
			folderRecord.name = fName.Text
			if selectedFolderUI == folderUI then selectFolder(folderUI) end
			saveData()
		end)
		delF.MouseButton1Click:Connect(function()
			if selectedFolderUI == folderUI then selectFolder(nil) end
			local uIdx = table.find(allFolderUIs, folderUI)
			if uIdx then table.remove(allFolderUIs, uIdx) end
			local dIdx = table.find(savedState.folders, folderRecord)
			if dIdx then table.remove(savedState.folders, dIdx) end
			wrap:Destroy()
			saveData()
		end)

		return folderUI
	end

	loadData()
	for _, hRec in ipairs(savedState.rootHomes) do
		renderHomeItem(hRec, savedState.rootHomes, scroll)
	end
	for _, fRec in ipairs(savedState.folders) do
		renderFolder(fRec)
	end

	addHomeBtn.MouseButton1Click:Connect(function()
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not hrp then return end
		local isFolderValid = selectedFolderUI and selectedFolderUI.wrap and selectedFolderUI.wrap.Parent
		local targetList = isFolderValid and selectedFolderUI.data.homes or savedState.rootHomes
		local targetContainer = isFolderValid and selectedFolderUI.box or scroll
		local newRecord = {
			id = HttpService:GenerateGUID(false),
			name = (nameBox.Text ~= "" and nameBox.Text) or ("Home #" .. (#targetList + 1)),
			cf = cframeToTable(hrp.CFrame),
			key = nil
		}
		table.insert(targetList, newRecord)
		renderHomeItem(newRecord, targetList, targetContainer)
		nameBox.Text = ""
		saveData()
	end)

	addFolderBtn.MouseButton1Click:Connect(function()
		local newFolderRecord = {
			id = HttpService:GenerateGUID(false),
			name = (nameBox.Text ~= "" and nameBox.Text) or ("Folder #" .. (#savedState.folders + 1)),
			expanded = true,
			homes = {}
		}
		table.insert(savedState.folders, newFolderRecord)
		local createdUI = renderFolder(newFolderRecord)
		selectFolder(createdUI)
		nameBox.Text = ""
		saveData()
	end)

	table.insert(conns, UserInputService.InputBegan:Connect(function(inp, gp)
		if isDestructing or inp.UserInputType ~= Enum.UserInputType.Keyboard then return end
		if activeBindCallback then
			local cb = activeBindCallback
			activeBindCallback = nil
			cb(inp.KeyCode)
			return
		end
		if gp then return end
		for _, entry in ipairs(activeTeleports) do
			if entry.key == inp.KeyCode and entry.fn then entry.fn() end
		end
	end))

	local function cleanupStone()
		draggingHome = false
		activeBindCallback = nil
		if dragGhost then
			pcall(function() dragGhost:Destroy() end)
			dragGhost = nil
		end
		saveData()
		for _, c in ipairs(conns) do
			pcall(function() c:Disconnect() end)
		end
		table.clear(conns)
		if gui and gui.Parent then
			pcall(function() gui:Destroy() end)
		end
	end

	registerCleanup(cleanupStone)
	closeBtn.MouseButton1Click:Connect(cleanupStone)
end

-- ==========================================
-- 4. AUTO-COLLECT (TP CORNER #1 + DROPDOWN + RANDOM + TP-TO-TOKEN & RETURN)
-- ==========================================
local function launchAutoCollect()
	if isDestructing or playerGui:FindFirstChild("MakkaAutoCollectGui") then return end

	local alive = true
	local farmOn = false
	local tokenOn = false
	local tokenMode = "Teleport" -- Teleport albo Chodzenie
	local tokenInterval = 0.10
	local tokenWalkSpeed = 24
	local tokenDropdownOpen = false
	local dropdownOpen = false
	local isHoldingLMB = false
	local corners = {}
	local markers = {}
	local autoSellOn = true
	local isSelling = false
	local hasPressedSell = false
	local lastFarmCFrame = nil
	local cachedHiveCF = nil
	local cachedHiveName = nil
	local spacing = 4
	local toggleKey = Enum.KeyCode.P
	local conns = {}

	local patterns = { "Spirala", "Na krzyz", "Dookola", "Zygzak", "Siatka", "Losowo" }
	local patternIndex = 1

	local eventsFolder = game:GetService("ReplicatedStorage"):FindFirstChild("Events")
	local CollectibleEvent = eventsFolder and eventsFolder:FindFirstChild("CollectibleEvent")

	local gui, frame, closeBtn = createWindow(
		"MakkaAutoCollectGui",
		"Auto Farm",
		UDim2.new(0, 270, 0, 396),
		UDim2.new(0.48, 0, 0.55, 0)
	)

	local toggleBtn = Instance.new("TextButton", frame)
	toggleBtn.Size = UDim2.new(0.92, 0, 0, 26)
	toggleBtn.Position = UDim2.new(0.04, 0, 0, 36)
	toggleBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 54)
	toggleBtn.Text = "Auto-Collect [P]: OFF"
	toggleBtn.TextColor3 = Color3.fromRGB(220, 220, 230)
	toggleBtn.Font = Enum.Font.GothamSemibold
	toggleBtn.TextSize = 11
	Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(0, 5)

	local patternBtn = Instance.new("TextButton", frame)
	patternBtn.Size = UDim2.new(0.92, 0, 0, 24)
	patternBtn.Position = UDim2.new(0.04, 0, 0, 66)
	patternBtn.BackgroundColor3 = Color3.fromRGB(62, 52, 92)
	patternBtn.Text = "Pattern: " .. patterns[patternIndex] .. "  v"
	patternBtn.TextColor3 = Color3.fromRGB(245, 245, 255)
	patternBtn.Font = Enum.Font.GothamBold
	patternBtn.TextSize = 10
	patternBtn.ZIndex = 15
	Instance.new("UICorner", patternBtn).CornerRadius = UDim.new(0, 5)

	local dropdownFrame = Instance.new("Frame", frame)
	dropdownFrame.Size = UDim2.new(0.92, 0, 0, #patterns * 22 + 6)
	dropdownFrame.Position = UDim2.new(0.04, 0, 0, 92)
	dropdownFrame.BackgroundColor3 = Color3.fromRGB(32, 31, 42)
	dropdownFrame.BorderSizePixel = 0
	dropdownFrame.Visible = false
	dropdownFrame.ZIndex = 25
	Instance.new("UICorner", dropdownFrame).CornerRadius = UDim.new(0, 6)
	local ddStroke = Instance.new("UIStroke", dropdownFrame)
	ddStroke.Color = Color3.fromRGB(95, 82, 140)

	local ddLayout = Instance.new("UIListLayout", dropdownFrame)
	ddLayout.Padding = UDim.new(0, 2)
	ddLayout.SortOrder = Enum.SortOrder.LayoutOrder
	local ddPad = Instance.new("UIPadding", dropdownFrame)
	ddPad.PaddingTop = UDim.new(0, 3)
	ddPad.PaddingLeft = UDim.new(0, 3)
	ddPad.PaddingRight = UDim.new(0, 3)

	local tokenBtn = Instance.new("TextButton", frame)
	tokenBtn.Size = UDim2.new(0.92, 0, 0, 26)
	tokenBtn.Position = UDim2.new(0.04, 0, 0, 94)
	tokenBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 54)
	tokenBtn.Text = "Auto Token [T]: OFF"
	tokenBtn.TextColor3 = Color3.fromRGB(220, 220, 230)
	tokenBtn.Font = Enum.Font.GothamSemibold
	tokenBtn.TextSize = 11
	Instance.new("UICorner", tokenBtn).CornerRadius = UDim.new(0, 5)

	local statusLbl = Instance.new("TextLabel", frame)
	statusLbl.Size = UDim2.new(0.92, 0, 0, 16)
	statusLbl.Position = UDim2.new(0.04, 0, 0, 124)
	statusLbl.BackgroundTransparency = 1
	statusLbl.Text = "Rogi: 0/4 | Auto Sell: ON | Hive: ?"
	statusLbl.TextColor3 = Color3.fromRGB(175, 175, 185)
	statusLbl.Font = Enum.Font.Gotham
	statusLbl.TextSize = 10

	local cBtn = Instance.new("TextButton", frame)
	cBtn.Size = UDim2.new(0.32, 0, 0, 24)
	cBtn.Position = UDim2.new(0.04, 0, 0, 144)
	cBtn.BackgroundColor3 = Color3.fromRGB(55, 115, 200)
	cBtn.Text = "+ Rog (0/4)"
	cBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	cBtn.Font = Enum.Font.GothamBold
	cBtn.TextSize = 10
	Instance.new("UICorner", cBtn).CornerRadius = UDim.new(0, 5)

	local sBtn = Instance.new("TextButton", frame)
	sBtn.Size = UDim2.new(0.32, 0, 0, 24)
	sBtn.Position = UDim2.new(0.38, 0, 0, 144)
	sBtn.BackgroundColor3 = Color3.fromRGB(45, 165, 85)
	sBtn.Text = "Auto Sell: ON"
	sBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	sBtn.Font = Enum.Font.GothamBold
	sBtn.TextSize = 10
	Instance.new("UICorner", sBtn).CornerRadius = UDim.new(0, 5)

	local rBtn = Instance.new("TextButton", frame)
	rBtn.Size = UDim2.new(0.24, 0, 0, 24)
	rBtn.Position = UDim2.new(0.72, 0, 0, 144)
	rBtn.BackgroundColor3 = Color3.fromRGB(185, 55, 55)
	rBtn.Text = "Reset"
	rBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	rBtn.Font = Enum.Font.GothamBold
	rBtn.TextSize = 10
	Instance.new("UICorner", rBtn).CornerRadius = UDim.new(0, 5)

	local spLbl = Instance.new("TextLabel", frame)
	spLbl.Size = UDim2.new(0.60, 0, 0, 22)
	spLbl.Position = UDim2.new(0.04, 0, 0, 174)
	spLbl.BackgroundTransparency = 1
	spLbl.Text = "Odstep (studs):"
	spLbl.TextColor3 = Color3.fromRGB(205, 205, 215)
	spLbl.Font = Enum.Font.Gotham
	spLbl.TextSize = 10
	spLbl.TextXAlignment = Enum.TextXAlignment.Left

	local spBox = Instance.new("TextBox", frame)
	spBox.Size = UDim2.new(0.30, 0, 0, 22)
	spBox.Position = UDim2.new(0.66, 0, 0, 174)
	spBox.BackgroundColor3 = Color3.fromRGB(36, 36, 44)
	spBox.Text = "4"
	spBox.TextColor3 = Color3.fromRGB(255, 255, 255)
	spBox.Font = Enum.Font.GothamBold
	spBox.TextSize = 11
	Instance.new("UICorner", spBox).CornerRadius = UDim.new(0, 5)

	local bpLbl = Instance.new("TextLabel", frame)
	bpLbl.Size = UDim2.new(0.92, 0, 0, 18)
	bpLbl.Position = UDim2.new(0.04, 0, 0, 202)
	bpLbl.BackgroundTransparency = 1
	bpLbl.Text = "Chodzenie: Gotowe (ustaw 4 rogi)"
	bpLbl.TextColor3 = Color3.fromRGB(160, 160, 175)
	bpLbl.Font = Enum.Font.GothamSemibold
	bpLbl.TextSize = 10

	local tokenStatus = Instance.new("TextLabel", frame)
	tokenStatus.Size = UDim2.new(0.92, 0, 0, 16)
	tokenStatus.Position = UDim2.new(0.04, 0, 0, 224)
	tokenStatus.BackgroundTransparency = 1
	tokenStatus.Text = "Tokeny: OFF (" .. tokenMode .. ")"
	tokenStatus.TextColor3 = Color3.fromRGB(160, 160, 175)
	tokenStatus.Font = Enum.Font.Gotham
	tokenStatus.TextSize = 10

	-- Ustawienia Auto Token: tryb ruchu, odstep skanowania i predkosc chodzenia.
	local tokenModeBtn = Instance.new("TextButton", frame)
	tokenModeBtn.Size = UDim2.new(0.92, 0, 0, 24)
	tokenModeBtn.Position = UDim2.new(0.04, 0, 0, 246)
	tokenModeBtn.BackgroundColor3 = Color3.fromRGB(62, 52, 92)
	tokenModeBtn.Text = "Tryb: " .. tokenMode .. "  v"
	tokenModeBtn.TextColor3 = Color3.fromRGB(245, 245, 255)
	tokenModeBtn.Font = Enum.Font.GothamBold
	tokenModeBtn.TextSize = 10
	tokenModeBtn.ZIndex = 35
	Instance.new("UICorner", tokenModeBtn).CornerRadius = UDim.new(0, 5)

	local tokenModeDropdown = Instance.new("Frame", frame)
	tokenModeDropdown.Size = UDim2.new(0.92, 0, 0, 48)
	tokenModeDropdown.Position = UDim2.new(0.04, 0, 0, 272)
	tokenModeDropdown.BackgroundColor3 = Color3.fromRGB(32, 31, 42)
	tokenModeDropdown.BorderSizePixel = 0
	tokenModeDropdown.Visible = false
	tokenModeDropdown.ZIndex = 40
	Instance.new("UICorner", tokenModeDropdown).CornerRadius = UDim.new(0, 6)
	local modeStroke = Instance.new("UIStroke", tokenModeDropdown)
	modeStroke.Color = Color3.fromRGB(95, 82, 140)

	local function chooseTokenMode(mode)
		tokenMode = mode
		tokenModeBtn.Text = "Tryb: " .. tokenMode .. "  v"
		tokenModeDropdown.Visible = false
	end

	for i, mode in ipairs({"Teleport", "Chodzenie"}) do
		local option = Instance.new("TextButton", tokenModeDropdown)
		option.Size = UDim2.new(1, -8, 0, 20)
		option.Position = UDim2.fromOffset(4, 4 + (i - 1) * 22)
		option.BackgroundColor3 = Color3.fromRGB(44, 43, 56)
		option.Text = mode
		option.TextColor3 = Color3.fromRGB(255, 255, 255)
		option.Font = Enum.Font.GothamSemibold
		option.TextSize = 10
		option.ZIndex = 41
		Instance.new("UICorner", option).CornerRadius = UDim.new(0, 4)
		option.MouseButton1Click:Connect(function() chooseTokenMode(mode) end)
	end
	tokenModeBtn.MouseButton1Click:Connect(function()
		tokenModeDropdown.Visible = not tokenModeDropdown.Visible
		tokenModeBtn.Text = "Tryb: " .. tokenMode .. (tokenModeDropdown.Visible and "  ^" or "  v")
	end)

	local intervalLabel = Instance.new("TextLabel", frame)
	intervalLabel.Size = UDim2.new(0.60, 0, 0, 20)
	intervalLabel.Position = UDim2.new(0.04, 0, 0, 302)
	intervalLabel.BackgroundTransparency = 1
	intervalLabel.Text = "Odstep TP/skanu (s):"
	intervalLabel.TextColor3 = Color3.fromRGB(205, 205, 215)
	intervalLabel.Font = Enum.Font.Gotham
	intervalLabel.TextSize = 10
	intervalLabel.TextXAlignment = Enum.TextXAlignment.Left

	local intervalBox = Instance.new("TextBox", frame)
	intervalBox.Size = UDim2.new(0.30, 0, 0, 21)
	intervalBox.Position = UDim2.new(0.66, 0, 0, 301)
	intervalBox.BackgroundColor3 = Color3.fromRGB(36, 36, 44)
	intervalBox.Text = tostring(tokenInterval)
	intervalBox.TextColor3 = Color3.fromRGB(255, 255, 255)
	intervalBox.Font = Enum.Font.GothamBold
	intervalBox.TextSize = 10
	Instance.new("UICorner", intervalBox).CornerRadius = UDim.new(0, 5)

	local speedLabel = Instance.new("TextLabel", frame)
	speedLabel.Size = UDim2.new(0.60, 0, 0, 20)
	speedLabel.Position = UDim2.new(0.04, 0, 0, 329)
	speedLabel.BackgroundTransparency = 1
	speedLabel.Text = "WalkSpeed (chodzenie):"
	speedLabel.TextColor3 = Color3.fromRGB(205, 205, 215)
	speedLabel.Font = Enum.Font.Gotham
	speedLabel.TextSize = 10
	speedLabel.TextXAlignment = Enum.TextXAlignment.Left

	local speedBox = Instance.new("TextBox", frame)
	speedBox.Size = UDim2.new(0.30, 0, 0, 21)
	speedBox.Position = UDim2.new(0.66, 0, 0, 328)
	speedBox.BackgroundColor3 = Color3.fromRGB(36, 36, 44)
	speedBox.Text = tostring(tokenWalkSpeed)
	speedBox.TextColor3 = Color3.fromRGB(255, 255, 255)
	speedBox.Font = Enum.Font.GothamBold
	speedBox.TextSize = 10
	Instance.new("UICorner", speedBox).CornerRadius = UDim.new(0, 5)

	local backpackStatus = Instance.new("TextLabel", frame)
	backpackStatus.Size = UDim2.new(0.92, 0, 0, 18)
	backpackStatus.Position = UDim2.new(0.04, 0, 0, 356)
	backpackStatus.BackgroundTransparency = 1
	backpackStatus.Text = "Plecak: szukam licznika..."
	backpackStatus.TextColor3 = Color3.fromRGB(160, 160, 175)
	backpackStatus.Font = Enum.Font.GothamSemibold
	backpackStatus.TextSize = 10
	backpackStatus.TextXAlignment = Enum.TextXAlignment.Left

	local function setDropdownOpen(open)
		dropdownOpen = open
		dropdownFrame.Visible = open
		local arrow = open and "^" or "v"
		patternBtn.Text = "Pattern: " .. patterns[patternIndex] .. "  " .. arrow
	end

	for idx, pName in ipairs(patterns) do
		local optBtn = Instance.new("TextButton", dropdownFrame)
		optBtn.Size = UDim2.new(1, 0, 0, 20)
		optBtn.LayoutOrder = idx
		optBtn.BackgroundColor3 = (idx == patternIndex) and Color3.fromRGB(78, 65, 118) or Color3.fromRGB(44, 43, 56)
		optBtn.Text = pName
		optBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		optBtn.Font = (idx == patternIndex) and Enum.Font.GothamBold or Enum.Font.GothamSemibold
		optBtn.TextSize = 10
		optBtn.ZIndex = 26
		Instance.new("UICorner", optBtn).CornerRadius = UDim.new(0, 4)

		optBtn.MouseButton1Click:Connect(function()
			patternIndex = idx
			for _, child in ipairs(dropdownFrame:GetChildren()) do
				if child:IsA("TextButton") then
					local active = (child.Text == pName)
					child.BackgroundColor3 = active and Color3.fromRGB(78, 65, 118) or Color3.fromRGB(44, 43, 56)
					child.Font = active and Enum.Font.GothamBold or Enum.Font.GothamSemibold
				end
			end
			setDropdownOpen(false)
		end)
	end

	patternBtn.MouseButton1Click:Connect(function()
		setDropdownOpen(not dropdownOpen)
	end)

	-- Wykrywa hive gracza: workspace.Honeycombs -> Owner.Value == LocalPlayer
	local function findOwnHiveCFrame(forceRefresh)
		if not forceRefresh and cachedHiveCF then
			return cachedHiveCF, cachedHiveName
		end

		local myName = player.Name
		local myId = tostring(player.UserId)
		local bestCF, bestName = nil, nil

		local function ownerMatches(value)
			if value == nil then return false end
			if typeof(value) == "Instance" then
				if value:IsA("Player") then
					return value == player or value.Name == myName or tostring(value.UserId) == myId
				end
				return value.Name == myName
			end
			local s = tostring(value)
			return s == myName or s == myId
		end

		local function extractCF(hive)
			local spawnPos = hive:FindFirstChild("SpawnPos")
			if spawnPos then
				if spawnPos:IsA("CFrameValue") then
					return spawnPos.Value
				elseif spawnPos:IsA("Vector3Value") then
					return CFrame.new(spawnPos.Value + Vector3.new(0, 3, 0))
				elseif spawnPos:IsA("ValueBase") then
					local v = spawnPos.Value
					if typeof(v) == "CFrame" then return v end
					if typeof(v) == "Vector3" then return CFrame.new(v + Vector3.new(0, 3, 0)) end
				end
			end
			local attrSpawn = hive:GetAttribute("SpawnPos")
			if typeof(attrSpawn) == "CFrame" then
				return attrSpawn
			elseif typeof(attrSpawn) == "Vector3" then
				return CFrame.new(attrSpawn + Vector3.new(0, 3, 0))
			elseif type(attrSpawn) == "table" and #attrSpawn >= 12 then
				local ok, cf = pcall(function()
					return CFrame.new(table.unpack(attrSpawn))
				end)
				if ok and typeof(cf) == "CFrame" then return cf end
			end
			local platform = hive:FindFirstChild("Platform", true)
			if platform and platform:IsA("BasePart") then
				return platform.CFrame + Vector3.new(0, 3, 0)
			end
			if hive:IsA("Model") then
				local ok, pivot = pcall(function() return hive:GetPivot() end)
				if ok and typeof(pivot) == "CFrame" then
					return pivot + Vector3.new(0, 3, 0)
				end
			end
			local anyPart = hive:FindFirstChildWhichIsA("BasePart", true)
			if anyPart then
				return anyPart.CFrame + Vector3.new(0, 3, 0)
			end
			return nil
		end

		-- GLOWNA METODA (Twoja struktura): workspace.Honeycombs
		local honeycombs = workspace:FindFirstChild("Honeycombs")
		if honeycombs then
			for _, hive in ipairs(honeycombs:GetChildren()) do
				local owner = hive:FindFirstChild("Owner")
				local ownerValue = nil
				if owner then
					if owner:IsA("ValueBase") then
						ownerValue = owner.Value
					elseif owner:IsA("TextLabel") or owner:IsA("TextBox") then
						ownerValue = owner.Text
					end
				else
					ownerValue = hive:GetAttribute("Owner")
				end

				if ownerMatches(ownerValue) then
					local cf = extractCF(hive)
					if cf then
						bestCF = cf
						local hiveId = hive:FindFirstChild("HiveID")
						if hiveId and hiveId:IsA("ValueBase") then
							bestName = "Hive" .. tostring(hiveId.Value)
						else
							local attrId = hive:GetAttribute("HiveID")
							bestName = attrId ~= nil and ("Hive" .. tostring(attrId)) or hive.Name
						end
						break
					end
				end
			end
		end

		-- Fallback: HivePlatforms TextLabel z nickiem
		if not bestCF then
			local hivePlatforms = workspace:FindFirstChild("HivePlatforms")
			if hivePlatforms then
				for _, desc in ipairs(hivePlatforms:GetDescendants()) do
					if (desc:IsA("TextLabel") or desc:IsA("TextBox")) and desc.Text == myName then
						local platform = desc.Parent and desc.Parent.Parent
						if platform and platform:IsA("BasePart") then
							bestCF = platform.CFrame + Vector3.new(0, 3, 0)
							bestName = platform.Name
							break
						elseif desc.Parent and desc.Parent:IsA("BasePart") then
							bestCF = desc.Parent.CFrame + Vector3.new(0, 3, 0)
							bestName = desc.Parent.Name
							break
						end
					end
				end
			end
		end

		cachedHiveCF = bestCF
		cachedHiveName = bestName
		return bestCF, bestName
	end

	local function refreshLabels()
		if not alive then return end
		local hiveCF, hiveName = findOwnHiveCFrame(false)
		local hiveTxt = hiveCF and (hiveName or "OK") or "Brak"
		local sellTxt = autoSellOn and "ON" or "OFF"
		statusLbl.Text = string.format("Rogi: %d/4 | Auto Sell: %s | Hive: %s", #corners, sellTxt, hiveTxt)
		cBtn.Text = string.format("+ Rog (%d/4)", #corners)
		sBtn.Text = autoSellOn and "Auto Sell: ON" or "Auto Sell: OFF"
		sBtn.BackgroundColor3 = autoSellOn and Color3.fromRGB(45, 165, 85) or Color3.fromRGB(45, 45, 54)
		if #corners < 4 then
			pcall(function() bpLbl.Text = "Chodzenie: Ustaw 4 rogi" end)
		end
	end

	local function createMarker(pos, color, name)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = Vector3.new(1.2, 1.2, 1.2)
		part.Shape = Enum.PartType.Ball
		part.Material = Enum.Material.Neon
		part.Color = color
		part.Anchored = true
		part.CanCollide = false
		part.Position = pos
		part.Parent = workspace
		return part
	end

	local function clearMarkers()
		for _, m in ipairs(markers) do
			if m and m.Parent then pcall(function() m:Destroy() end) end
		end
		table.clear(markers)
		table.clear(corners)
		isSelling = false
		hasPressedSell = false
		lastFarmCFrame = nil
		refreshLabels()
	end

	local function pivotCharacter(cf)
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not char or not hrp or typeof(cf) ~= "CFrame" then return false end

		if hum then
			pcall(function()
				hum.Sit = false
				hum.PlatformStand = false
			end)
		end

		local ok = pcall(function()
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
			char:PivotTo(cf)
		end)
		if not ok then
			ok = pcall(function()
				hrp.CFrame = cf
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.AssemblyAngularVelocity = Vector3.zero
		end)
		end
		if not ok then return false end
		task.wait()
		return true
	end

	-- Wykrywanie plecaka: korzysta z widocznego licznika tekstowego, np. 48/50.
	local SUFFIXES = { k = 1e3, m = 1e6, b = 1e9, t = 1e12, qa = 1e15, qi = 1e18 }
	local function parseBackpackNumber(value)
		if not value then return nil end
		local clean = tostring(value):lower():gsub("%s+", "")
		local numberPart, suffix = clean:match("^([%d%.,]+)(%a*)$")
		if not numberPart then return nil end
		if suffix == "" then
			numberPart = numberPart:gsub("[%.%,]", "")
		else
			numberPart = numberPart:gsub(",", ".")
		end
		local number = tonumber(numberPart)
		if not number then return nil end
		return (SUFFIXES[suffix] and number * SUFFIXES[suffix]) or number
	end

	local function scanBackpackState()
		-- Wybieraj licznik o najwiekszej pojemnosci, zamiast pierwszego
		-- napotkanego tekstu typu 1/1 z dowolnego elementu GUI.
		local bestCurrent, bestMaximum, bestText = nil, nil, nil
		local bestRatio = -1
		for _, obj in ipairs(playerGui:GetDescendants()) do
			if (obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox"))
				and obj.Visible and not obj:IsDescendantOf(gui) then
				local left, right = obj.Text:match("([%d%.,]+%s*%a*)%s*/%s*([%d%.,]+%s*%a*)")
				if left and right then
					local c, m = parseBackpackNumber(left), parseBackpackNumber(right)
					if c and m and m > 0 and c >= 0 and c <= m then
						local ratio = c / m
						if not bestMaximum or m > bestMaximum or (m == bestMaximum and ratio > bestRatio) then
							bestCurrent, bestMaximum, bestText, bestRatio = c, m, obj.Text, ratio
						end
					end
				end
			end
		end
		local isFull = bestCurrent ~= nil and bestMaximum ~= nil and bestCurrent >= bestMaximum
		return isFull, bestCurrent, bestMaximum, bestText
	end

	local function pressSellInteractOnce()
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if not hrp then return end

		-- BSS: wlaczenie konwersji pyłku na honey przy hive
		pcall(function()
			local events = game:GetService("ReplicatedStorage"):FindFirstChild("Events")
			local playerActives = events and events:FindFirstChild("PlayerActivesCommand")
			if playerActives then
				playerActives:FireServer({["Name"] = "ToggleHoneyMaking"})
			end
		end)
		pcall(function()
			local events = game:GetService("ReplicatedStorage"):FindFirstChild("Events")
			if events then
				local remote = events:FindFirstChild("ToggleHoneyMaking")
					or events:FindFirstChild("PlayerActivesCommand")
				if remote and remote:IsA("RemoteEvent") then
					remote:FireServer("ToggleHoneyMaking")
					remote:FireServer({Name = "ToggleHoneyMaking"})
				end
			end
		end)

		for _, prompt in ipairs(workspace:GetDescendants()) do
			if prompt:IsA("ProximityPrompt") and prompt.Enabled then
				local parent = prompt.Parent
				local part = parent:IsA("BasePart") and parent or parent:FindFirstChildWhichIsA("BasePart")
				if not part and parent:IsA("Attachment") then part = parent.Parent end
				if part and part:IsA("BasePart") and (part.Position - hrp.Position).Magnitude <= 25 then
					task.spawn(function()
						pcall(function()
							prompt:InputHoldBegin()
							task.wait((prompt.HoldDuration or 0) + 0.1)
							prompt:InputHoldEnd()
						end)
					end)
				end
			end
		end
		pcall(function()
			VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.E, false, game)
			task.wait(0.15)
			VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.E, false, game)
		end)
	end

	local function teleportToCorner1()
		if not alive or isDestructing then return false end
		if #corners < 1 then return false end
		local c1 = corners[1]
		return pivotCharacter(CFrame.new(c1.X, c1.Y + 2.5, c1.Z))
	end

	local function isPointInsideCorners(pos)
		if #corners < 4 or typeof(pos) ~= "Vector3" then return false end
		-- Cztery punkty wyznaczaja prostokat; ich kolejnosc nie ma znaczenia.
		local minX, maxX = math.huge, -math.huge
		local minY, maxY = math.huge, -math.huge
		local minZ, maxZ = math.huge, -math.huge
		for _, c in ipairs(corners) do
			minX, maxX = math.min(minX, c.X), math.max(maxX, c.X)
			minY, maxY = math.min(minY, c.Y), math.max(maxY, c.Y)
			minZ, maxZ = math.min(minZ, c.Z), math.max(maxZ, c.Z)
		end
		local margin = 4
		return pos.X >= minX - margin and pos.X <= maxX + margin
			and pos.Z >= minZ - margin and pos.Z <= maxZ + margin
			and pos.Y >= minY - 30 and pos.Y <= maxY + 30
	end

	local function getZoneBounds()
		local sum = Vector3.zero
		local minX, maxX = math.huge, -math.huge
		local minZ, maxZ = math.huge, -math.huge
		for _, c in ipairs(corners) do
			sum += c
			if c.X < minX then minX = c.X end
			if c.X > maxX then maxX = c.X end
			if c.Z < minZ then minZ = c.Z end
			if c.Z > maxZ then maxZ = c.Z end
		end
		local center = sum / #corners
		local maxRadius = math.max(
			(Vector2.new(minX, minZ) - Vector2.new(center.X, center.Z)).Magnitude,
			(Vector2.new(maxX, minZ) - Vector2.new(center.X, center.Z)).Magnitude,
			(Vector2.new(minX, maxZ) - Vector2.new(center.X, center.Z)).Magnitude,
			(Vector2.new(maxX, maxZ) - Vector2.new(center.X, center.Z)).Magnitude
		)
		return center, minX, maxX, minZ, maxZ, maxRadius
	end

	local function getObjectPosition(obj)
		if obj:IsA("BasePart") then
			return obj.Position
		elseif obj:IsA("Model") then
			return obj:GetPivot().Position
		end
		return nil
	end

	local function setHoldLMB(hold, force)
		-- GUI klikniecia lub inne elementy interfejsu moga przerwac stan wejscia.
		-- force=true ponawia sygnal bez zmiany stanu Auto-Collect.
		if isHoldingLMB == hold and not force then return end
		isHoldingLMB = hold
		local cam = workspace.CurrentCamera
		local center = cam and (cam.ViewportSize / 2) or Vector2.new(400, 300)
		pcall(function()
			VirtualInputManager:SendMouseButtonEvent(center.X, center.Y, 0, hold, game, 1)
		end)
	end

	local function walkToPosition(targetPos, timeout)
		if not alive or isDestructing or not farmOn then return false end
		local char = player.Character
		if not char then return false end
		local hum = char:FindFirstChildOfClass("Humanoid")
		local hrp = char:FindFirstChild("HumanoidRootPart")
		if not hum or not hrp then return false end

		local dest = Vector3.new(targetPos.X, hrp.Position.Y, targetPos.Z)
		hum:MoveTo(dest)

		local deadline = os.clock() + (timeout or 2.2)
		while alive and not isDestructing and farmOn and not isSelling and os.clock() < deadline do
			local currentHrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if not currentHrp then return false end
			local flatDist = (Vector2.new(currentHrp.Position.X, currentHrp.Position.Z) - Vector2.new(dest.X, dest.Z)).Magnitude
			if flatDist <= 2.5 then
				return true
			end
			task.wait(0.08)
		end
		return true
	end

	local function buildPatternWaypoints(modeName)
		local center, minX, maxX, minZ, maxZ, maxRadius = getZoneBounds()
		local step = math.max(2, spacing)
		local points = {}

		if modeName == "Losowo" then
			local attempts = 0
			local maxPoints = math.clamp(math.floor((maxX - minX) * (maxZ - minZ) / math.max(8, step * step * 2)), 12, 80)
			while #points < maxPoints and attempts < (maxPoints * 4) do
				attempts += 1
				local rx = minX + math.random() * math.max(0.1, maxX - minX)
				local rz = minZ + math.random() * math.max(0.1, maxZ - minZ)
				local pt = Vector3.new(rx, center.Y, rz)
				if isPointInsideCorners(pt) then
					table.insert(points, pt)
				end
			end
		elseif modeName == "Spirala" then
			local angle = 0
			local radius = step
			while radius <= math.max(step * 2, maxRadius) do
				local pt = Vector3.new(
					center.X + math.cos(angle) * radius,
					center.Y,
					center.Z + math.sin(angle) * radius
				)
				if isPointInsideCorners(pt) then
					table.insert(points, pt)
				end
				angle += 0.65
				radius += step * 0.25
			end
		elseif modeName == "Na krzyz" then
			local stepsCount = math.max(2, math.floor(maxRadius / step))
			for i = 0, stepsCount do
				local t = i / stepsCount
				local pt = corners[1]:Lerp(corners[3], t)
				if isPointInsideCorners(pt) then table.insert(points, pt) end
			end
			for i = 0, stepsCount do
				local t = i / stepsCount
				local pt = corners[2]:Lerp(corners[4], t)
				if isPointInsideCorners(pt) then table.insert(points, pt) end
			end
			for x = minX, maxX, step do
				local pt = Vector3.new(x, center.Y, center.Z)
				if isPointInsideCorners(pt) then table.insert(points, pt) end
			end
			for z = minZ, maxZ, step do
				local pt = Vector3.new(center.X, center.Y, z)
				if isPointInsideCorners(pt) then table.insert(points, pt) end
			end
		elseif modeName == "Dookola" then
			local n = #corners
			for i = 1, n do
				local a = corners[i]
				local b = corners[(i % n) + 1]
				local dist = (Vector2.new(a.X, a.Z) - Vector2.new(b.X, b.Z)).Magnitude
				local segs = math.max(1, math.floor(dist / step))
				for s = 0, segs do
					local pt = a:Lerp(b, s / segs)
					if isPointInsideCorners(pt) then
						table.insert(points, pt)
					end
				end
			end
		elseif modeName == "Zygzak" then
			local rowIndex = 0
			for z = minZ, maxZ, step do
				rowIndex += 1
				if rowIndex % 2 == 1 then
					for x = minX, maxX, step do
						local pt = Vector3.new(x, center.Y, z)
						if isPointInsideCorners(pt) then table.insert(points, pt) end
					end
				else
					for x = maxX, minX, -step do
						local pt = Vector3.new(x, center.Y, z)
						if isPointInsideCorners(pt) then table.insert(points, pt) end
					end
				end
			end
		elseif modeName == "Siatka" then
			for x = minX, maxX, step do
				for z = minZ, maxZ, step do
					local pt = Vector3.new(x, center.Y, z)
					if isPointInsideCorners(pt) then table.insert(points, pt) end
				end
			end
		end

		if #points == 0 then
			table.insert(points, center)
		end
		return points
	end

	-- Auto Token: pozycje tokenow pobierane z CollectibleEvent("Spawn", data)
	-- Event dostarcza Pos jako Vector3; token nie musi miec nazwy zawierajacej "token".
	local spawnedTokens = {}
	local spawnConnection

	if CollectibleEvent and CollectibleEvent:IsA("RemoteEvent") then
		spawnConnection = CollectibleEvent.OnClientEvent:Connect(function(action, data)
			if action ~= "Spawn" or type(data) ~= "table" then return end
			if typeof(data.Pos) ~= "Vector3" then return end
			local now = os.clock()
			local key = tostring(data.ID or "") .. ":" ..
				string.format("%.2f:%.2f:%.2f", data.Pos.X, data.Pos.Y, data.Pos.Z)
			spawnedTokens[key] = {
				position = data.Pos,
				id = data.ID,
				expires = now + math.max(tonumber(data.Dur) or 8, 1)
			}
		end)
		table.insert(conns, spawnConnection)
	end

	local function findTokensInZone()
		local found = {}
		if #corners < 4 then return found end

		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if not hrp then return found end

		local now = os.clock()
		for key, token in pairs(spawnedTokens) do
			if token.expires <= now then
				spawnedTokens[key] = nil
			elseif token.position and isPointInsideCorners(token.position) then
				table.insert(found, {
					key = key,
					position = token.position,
					id = token.id,
					distance = (hrp.Position - token.position).Magnitude
				})
			end
		end

		table.sort(found, function(a, b)
			return a.distance < b.distance
		end)
		return found
	end

	local function collectTokenAndReturn(token)
		if not alive or isDestructing or not tokenOn or not token then return false end
		local tokenPos = token.position
		if typeof(tokenPos) ~= "Vector3" or not isPointInsideCorners(tokenPos) then return false end

		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not char or not hrp or not hum then return false end

		if tokenMode == "Teleport" then
			local returnCF = hrp.CFrame
			local moved = pivotCharacter(CFrame.new(tokenPos + Vector3.new(0, 3, 0)))
			if not moved then
				tokenStatus.Text = "Tokeny: teleport nieudany"
				return false
			end
			-- Czas pozostania przy tokenie przed powrotem.
			if tokenInterval > 0 then task.wait(tokenInterval) end
			if alive and not isDestructing and hrp.Parent then pivotCharacter(returnCF) end
		else
			-- Tryb chodzenia: nie teleportuje; idzie do tokena z ustawionym WalkSpeed.
			local oldSpeed = hum.WalkSpeed
			hum.WalkSpeed = tokenWalkSpeed
			hum:MoveTo(Vector3.new(tokenPos.X, hrp.Position.Y, tokenPos.Z))
			local timeout = math.clamp((tokenPos - hrp.Position).Magnitude / math.max(tokenWalkSpeed, 1) + 2, 2, 20)
			local deadline = os.clock() + timeout
			while alive and not isDestructing and tokenOn and os.clock() < deadline do
				local current = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if not current or (Vector2.new(current.Position.X, current.Position.Z) - Vector2.new(tokenPos.X, tokenPos.Z)).Magnitude <= 3 then break end
				task.wait(0.05)
			end
			if hum.Parent then hum.WalkSpeed = oldSpeed end
		end

		-- Event Spawn jest informacja o tokenie; serwer musi sam zatwierdzic jego zebranie.
		if token.key then spawnedTokens[token.key] = nil end
		return true
	end

	cBtn.MouseButton1Click:Connect(function()
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not hrp then return end
		if #corners >= 4 then
			clearMarkers()
		end
		local pos = hrp.Position
		table.insert(corners, pos)
		table.insert(markers, createMarker(pos, Color3.fromRGB(65, 145, 255), "CornerMarker_" .. #corners))
		refreshLabels()
	end)

	sBtn.MouseButton1Click:Connect(function()
		autoSellOn = not autoSellOn
		if autoSellOn then
			cachedHiveCF, cachedHiveName = nil, nil
			findOwnHiveCFrame(true)
		end
		refreshLabels()
	end)

	rBtn.MouseButton1Click:Connect(function()
		clearMarkers()
	end)

	spBox.FocusLost:Connect(function()
		local num = tonumber(spBox.Text)
		if num then
			spacing = math.clamp(num, 1, 50)
		end
		spBox.Text = tostring(spacing)
	end)

	intervalBox.FocusLost:Connect(function()
		local value = tonumber(intervalBox.Text)
		if value then tokenInterval = math.clamp(value, 0.03, 5) end
		intervalBox.Text = string.format("%.2f", tokenInterval)
	end)

	speedBox.FocusLost:Connect(function()
		local value = tonumber(speedBox.Text)
		if value then tokenWalkSpeed = math.clamp(value, 4, 100) end
		speedBox.Text = tostring(tokenWalkSpeed)
	end)

	local function setTokenState(state)
		tokenOn = state
		tokenBtn.Text = tokenOn and "Auto Token [T]: ON" or "Auto Token [T]: OFF"
		tokenBtn.BackgroundColor3 = tokenOn and Color3.fromRGB(45, 165, 85) or Color3.fromRGB(45, 45, 54)
		if not tokenOn then
			tokenStatus.Text = "Tokeny: OFF (" .. tokenMode .. ")"
		elseif #corners < 4 then
			tokenStatus.Text = "Tokeny: ON (ustaw 4 rogi!)"
		else
			lastTokenScan = 0
			tokenStatus.Text = "Tokeny: ON (" .. tokenMode .. ")"
		end
	end

	local function setFarmState(state)
		farmOn = state
		toggleBtn.Text = farmOn and "Auto-Collect [P]: ON" or "Auto-Collect [P]: OFF"
		toggleBtn.BackgroundColor3 = farmOn and Color3.fromRGB(45, 165, 85) or Color3.fromRGB(45, 45, 54)
		setHoldLMB(farmOn)
		if farmOn then
			isSelling = false
			hasPressedSell = false
			local currentChar = player.Character
			local currentRoot = currentChar and currentChar:FindFirstChild("HumanoidRootPart")
			if currentRoot then lastFarmCFrame = currentRoot.CFrame end
			if #corners >= 1 then
				teleportToCorner1()
				pcall(function() bpLbl.Text = "TP -> Rog #1" end)
			else
				pcall(function() bpLbl.Text = "Chodzenie: Ustaw 4 rogi!" end)
			end
		else
			isSelling = false
			hasPressedSell = false
			setHoldLMB(false, true)
			pcall(function() bpLbl.Text = "Chodzenie: OFF" end)
		end
	end

	tokenBtn.MouseButton1Click:Connect(function()
		setTokenState(not tokenOn)
	end)

	toggleBtn.MouseButton1Click:Connect(function()
		setFarmState(not farmOn)
	end)

	table.insert(conns, UserInputService.InputBegan:Connect(function(inp, gp)
		if not alive or isDestructing or gp then return end
		if inp.KeyCode == Enum.KeyCode.T then
			setTokenState(not tokenOn)
		elseif inp.KeyCode == toggleKey then
			setFarmState(not farmOn)
		end
	end))

	-- Petla Auto-Collect
	task.spawn(function()
		while alive and not isDestructing do
			if farmOn and not isSelling then
				-- Odśwież przytrzymanie również po kliknięciu elementów menu.
				setHoldLMB(true, true)
				if #corners < 4 then
					pcall(function() bpLbl.Text = "Chodzenie: Czekam na 4 rogi" end)
					task.wait(0.25)
				else
					local currentPattern = patterns[patternIndex]
					local waypoints = buildPatternWaypoints(currentPattern)
					for idx, pt in ipairs(waypoints) do
						if not alive or isDestructing or not farmOn or isSelling or #corners < 4 then break end
						if patterns[patternIndex] ~= currentPattern then break end
						pcall(function()
							bpLbl.Text = string.format("%s [%d/%d]", currentPattern, idx, #waypoints)
						end)
						walkToPosition(pt, 2.2)
						task.wait(0.08)
					end
				end
			else
				task.wait(0.25)
			end
		end
	end)

	-- Niezalezny watchdog LPM: dziala takze wtedy, gdy Auto-Collect czeka na MoveTo.
	task.spawn(function()
		while alive and not isDestructing do
			if farmOn and not isSelling then
				setHoldLMB(true, true)
			elseif isSelling then
				setHoldLMB(false, true)
			end
			task.wait(0.20)
		end
	end)

	-- Petla Auto Token (pozycje z CollectibleEvent Spawn)
	task.spawn(function()
		while alive and not isDestructing do
			if tokenOn and not isSelling then
				if #corners < 4 then
					pcall(function()
						tokenStatus.Text = string.format("Tokeny: Czekam na rogi (%d/4)", #corners)
					end)
				else
					local tokens = findTokensInZone()
					pcall(function()
						tokenStatus.Text = string.format("Tokeny: %d (%s)", #tokens, tokenMode)
					end)
					-- Jeden token na raz: po powrocie skanuj ponownie, aby wybrac
					-- aktualnie najblizszy (a nie stara liste obiektow).
					if #tokens > 0 and alive and not isDestructing and tokenOn then
						local nearestToken = tokens[1]
						collectTokenAndReturn(nearestToken)
						lastTokenScan = 0
					end
				end
				task.wait(tokenInterval)
			else
				task.wait(0.35)
			end
		end
	end)

	-- Monitor plecaka: wymagaj kilku kolejnych odczytow pelnego licznika,
	-- potem Auto Sell -> TP na wlasny hive (Owner) i konwersja.
	local fullReadings = 0
	task.spawn(function()
		while alive and not isDestructing do
			local full, current, maximum, rawText = scanBackpackState()
			if full then
				fullReadings = math.min(fullReadings + 1, 5)
			else
				fullReadings = 0
			end
			if current ~= nil and maximum ~= nil then
				if isSelling then
					backpackStatus.Text = "Sprzedawanie @ hive: " .. tostring(rawText)
					backpackStatus.TextColor3 = Color3.fromRGB(235, 180, 60)
					if not hasPressedSell then
						hasPressedSell = true
						pressSellInteractOnce()
					end
					if current <= 0 then
						backpackStatus.Text = "Plecak pusty — oczekiwanie 5 s..."
						backpackStatus.TextColor3 = Color3.fromRGB(45, 210, 105)
						task.wait(5)

						local returnCF
						if #corners >= 4 then
							local minX, maxX = math.huge, -math.huge
							local minY, maxY = math.huge, -math.huge
							local minZ, maxZ = math.huge, -math.huge
							for _, corner in ipairs(corners) do
								minX, maxX = math.min(minX, corner.X), math.max(maxX, corner.X)
								minY, maxY = math.min(minY, corner.Y), math.max(maxY, corner.Y)
								minZ, maxZ = math.min(minZ, corner.Z), math.max(maxZ, corner.Z)
							end
							local center = Vector3.new((minX + maxX) / 2, (minY + maxY) / 2 + 2.5, (minZ + maxZ) / 2)
							returnCF = CFrame.new(center)
						else
							returnCF = lastFarmCFrame or (#corners > 0 and CFrame.new(corners[1].X, corners[1].Y + 2.5, corners[1].Z))
						end

						if returnCF then
							pivotCharacter(returnCF)
							task.wait(0.12)
							pivotCharacter(returnCF)
						end
						isSelling = false
						hasPressedSell = false
						fullReadings = 0
						backpackStatus.Text = "Plecak pusty — powrot na srodek pola"
						backpackStatus.TextColor3 = Color3.fromRGB(45, 210, 105)
						if farmOn then setHoldLMB(true, true) end
					end
				else
					backpackStatus.Text = "Plecak: " .. tostring(rawText)
					backpackStatus.TextColor3 = full and Color3.fromRGB(235, 70, 70) or Color3.fromRGB(160, 160, 175)
					if full and fullReadings >= 5 and farmOn and autoSellOn then
						local hiveCF, hiveName = findOwnHiveCFrame(true)
						if not hiveCF then
							backpackStatus.Text = "Auto Sell: nie znaleziono Twojego hive!"
							backpackStatus.TextColor3 = Color3.fromRGB(235, 100, 70)
							fullReadings = 0
						else
							local char = player.Character
							local root = char and char:FindFirstChild("HumanoidRootPart")
							if root then lastFarmCFrame = root.CFrame end
							isSelling = true
							fullReadings = 0
							hasPressedSell = false
							setHoldLMB(false, true)
							backpackStatus.Text = "TP do " .. tostring(hiveName or "Hive") .. "..."
							backpackStatus.TextColor3 = Color3.fromRGB(235, 180, 60)
							pivotCharacter(hiveCF + Vector3.new(0, 2.5, 0))
							task.wait(0.3)
						end
					end
				end
			else
				backpackStatus.Text = "Plecak: nie znaleziono licznika"
				backpackStatus.TextColor3 = Color3.fromRGB(235, 150, 70)
			end
			task.wait(0.15)
		end
	end)

	local function cleanupAutoCollect()
		alive = false
		tokenOn = false
		farmOn = false
		dropdownOpen = false
		setHoldLMB(false)
		clearMarkers()
		for _, c in ipairs(conns) do
			pcall(function() c:Disconnect() end)
		end
		table.clear(conns)
		if gui and gui.Parent then
			pcall(function() gui:Destroy() end)
		end
	end

	task.defer(function()
		findOwnHiveCFrame(true)
		refreshLabels()
	end)

	registerCleanup(cleanupAutoCollect)
	closeBtn.MouseButton1Click:Connect(cleanupAutoCollect)
end

-- ==========================================
-- MAKKA HUB PURPLE SIDEBAR + INTRO
-- ==========================================


local PURPLE = Color3.fromRGB(151, 66, 255)
local PURPLE_DARK = Color3.fromRGB(83, 35, 145)
local BG = Color3.fromRGB(10, 8, 17)
local PANEL = Color3.fromRGB(20, 16, 31)
local CARD = Color3.fromRGB(29, 23, 43)
local TEXT = Color3.fromRGB(246, 241, 255)
local MUTED = Color3.fromRGB(164, 151, 185)
local MAKKA_LOGO_ASSET = "rbxassetid://0" -- Upload the supplied MAKKA logo to Roblox, then paste its image asset ID here.

-- Intro: cinematic logo reveal and loading bar.
local introGui = Instance.new("ScreenGui")
introGui.Name = "MakkaHubIntro"
introGui.IgnoreGuiInset = true
introGui.ResetOnSpawn = false
introGui.DisplayOrder = 1000
introGui.Parent = playerGui

-- SAFETY WATCHDOG: never leave the player trapped behind the intro.
-- If a later initialization step errors, this removes the loading overlay.
task.delay(12, function()
    if introGui and introGui.Parent then
        pcall(function()
            introGui:Destroy()
        end)
        introGui = nil
        warn("MAKKA HUB: intro watchdog removed a stuck loading screen. Check executor output for the original error.")
    end
end)

local introBg = Instance.new("Frame")
introBg.Size = UDim2.fromScale(1, 1)
introBg.BackgroundColor3 = BG
introBg.BorderSizePixel = 0
introBg.Parent = introGui
local introGrad = Instance.new("UIGradient")
introGrad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(5, 4, 10)),
    ColorSequenceKeypoint.new(0.5, Color3.fromRGB(31, 12, 52)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(5, 4, 10))
})
introGrad.Rotation = 35
introGrad.Parent = introBg

local introLogo = Instance.new("TextLabel")
introLogo.BackgroundTransparency = 1
introLogo.AnchorPoint = Vector2.new(0.5, 0.5)
introLogo.Position = UDim2.fromScale(0.5, 0.38)
introLogo.Size = UDim2.fromOffset(180, 130)
introLogo.Text = "M"
introLogo.TextColor3 = PURPLE
introLogo.TextTransparency = 1
introLogo.Font = Enum.Font.GothamBlack
introLogo.TextSize = 100
introLogo.Parent = introBg
local introImage = Instance.new("ImageLabel")
introImage.Name = "MakkaBrandImage"
introImage.BackgroundTransparency = 1
introImage.AnchorPoint = Vector2.new(0.5, 0.5)
introImage.Position = introLogo.Position
introImage.Size = UDim2.fromOffset(300, 170)
introImage.ScaleType = Enum.ScaleType.Fit
introImage.Image = MAKKA_LOGO_ASSET
introImage.Visible = MAKKA_LOGO_ASSET ~= "rbxassetid://0"
introImage.Parent = introBg
introLogo.Visible = not introImage.Visible
local logoStroke = Instance.new("UIStroke")
logoStroke.Color = Color3.fromRGB(211, 165, 255)
logoStroke.Thickness = 1.5
logoStroke.Transparency = 1
logoStroke.Parent = introLogo

local introTitle = Instance.new("TextLabel")
introTitle.BackgroundTransparency = 1
introTitle.AnchorPoint = Vector2.new(0.5, 0.5)
introTitle.Position = UDim2.fromScale(0.5, 0.54)
introTitle.Size = UDim2.fromOffset(520, 55)
introTitle.Text = "MAKKA HUB"
introTitle.TextColor3 = TEXT
introTitle.TextTransparency = 1
introTitle.Font = Enum.Font.GothamBlack
introTitle.TextSize = 38
introTitle.Parent = introBg

local introStatus = Instance.new("TextLabel")
introStatus.BackgroundTransparency = 1
introStatus.AnchorPoint = Vector2.new(0.5, 0.5)
introStatus.Position = UDim2.fromScale(0.5, 0.62)
introStatus.Size = UDim2.fromOffset(400, 25)
introStatus.Text = "INITIALIZING CLIENT..."
introStatus.TextColor3 = Color3.fromRGB(193, 145, 255)
introStatus.TextTransparency = 1
introStatus.Font = Enum.Font.GothamBold
introStatus.TextSize = 12
introStatus.Parent = introBg

local introBarBack = Instance.new("Frame")
introBarBack.AnchorPoint = Vector2.new(0.5, 0.5)
introBarBack.Position = UDim2.fromScale(0.5, 0.70)
introBarBack.Size = UDim2.fromOffset(310, 7)
introBarBack.BackgroundColor3 = Color3.fromRGB(48, 34, 65)
introBarBack.BorderSizePixel = 0
introBarBack.Parent = introBg
Instance.new("UICorner", introBarBack).CornerRadius = UDim.new(1, 0)
local introBar = Instance.new("Frame")
introBar.Size = UDim2.fromScale(0, 1)
introBar.BackgroundColor3 = PURPLE
introBar.BorderSizePixel = 0
introBar.Parent = introBarBack
Instance.new("UICorner", introBar).CornerRadius = UDim.new(1, 0)

local introPercent = Instance.new("TextLabel")
introPercent.BackgroundTransparency = 1
introPercent.AnchorPoint = Vector2.new(0.5, 0.5)
introPercent.Position = UDim2.fromScale(0.5, 0.75)
introPercent.Size = UDim2.fromOffset(100, 22)
introPercent.Text = "0%"
introPercent.TextColor3 = TEXT
introPercent.TextTransparency = 1
introPercent.Font = Enum.Font.GothamBold
introPercent.TextSize = 12
introPercent.Parent = introBg

local function introTween(obj, duration, props, style)
    local tw = TweenService:Create(obj, TweenInfo.new(duration, style or Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props)
    tw:Play()
    return tw
end

introTween(introLogo, 0.9, {TextTransparency = 0, TextSize = 112}, Enum.EasingStyle.Back)
introTween(logoStroke, 0.9, {Transparency = 0.15})
introTween(introTitle, 0.8, {TextTransparency = 0})
introTween(introStatus, 0.8, {TextTransparency = 0})
introTween(introPercent, 0.8, {TextTransparency = 0})
task.wait(0.25)
for i = 1, 100 do
    introBar.Size = UDim2.fromScale(i / 100, 1)
    introPercent.Text = tostring(i) .. "%"
    if i == 30 then introStatus.Text = "LOADING MODULES..." end
    if i == 65 then introStatus.Text = "PREPARING INTERFACE..." end
    if i == 90 then introStatus.Text = "ALMOST READY..." end
    task.wait(0.01)
end
introStatus.Text = "CLIENT READY"
task.wait(0.2)

-- Main hub window.
local hubGui = Instance.new("ScreenGui")
hubGui.Name = "MakkaHubLauncher"
hubGui.ResetOnSpawn = false
hubGui.Parent = playerGui

local main = Instance.new("Frame")
main.Name = "Main"
main.Size = UDim2.fromOffset(820, 520)
main.Position = UDim2.fromScale(0.5, 0.5)
main.AnchorPoint = Vector2.new(0.5, 0.5)
main.BackgroundColor3 = BG
main.BorderSizePixel = 0
main.Parent = hubGui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 14)
local mainGradient = Instance.new("UIGradient")
mainGradient.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(17, 12, 27)),
    ColorSequenceKeypoint.new(0.55, Color3.fromRGB(10, 8, 17)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(19, 11, 29))
})
mainGradient.Rotation = 35
mainGradient.Parent = main
local mainStroke = Instance.new("UIStroke", main)
mainStroke.Color = PURPLE
mainStroke.Thickness = 1.6

local top = Instance.new("Frame")
top.Size = UDim2.new(1, 0, 0, 66)
top.BackgroundColor3 = Color3.fromRGB(17, 12, 27)
top.BorderSizePixel = 0
top.Parent = main
Instance.new("UICorner", top).CornerRadius = UDim.new(0, 14)
local topGradient = Instance.new("UIGradient")
topGradient.Color = ColorSequence.new(Color3.fromRGB(31, 18, 48), Color3.fromRGB(15, 11, 24))
topGradient.Rotation = 0
topGradient.Parent = top
makeDraggable(top, main)

local logo = Instance.new("TextLabel")
logo.BackgroundTransparency = 1
logo.Position = UDim2.fromOffset(17, 4)
logo.Size = UDim2.fromOffset(52, 56)
logo.Text = "M"
logo.TextColor3 = PURPLE
logo.Font = Enum.Font.GothamBlack
logo.TextSize = 43
logo.Parent = top
local headerLogoImage = Instance.new("ImageLabel")
headerLogoImage.Name = "MakkaBrandImage"
headerLogoImage.BackgroundTransparency = 1
headerLogoImage.Position = UDim2.fromOffset(8, 3)
headerLogoImage.Size = UDim2.fromOffset(64, 60)
headerLogoImage.ScaleType = Enum.ScaleType.Fit
headerLogoImage.Image = MAKKA_LOGO_ASSET
headerLogoImage.Visible = MAKKA_LOGO_ASSET ~= "rbxassetid://0"
headerLogoImage.Parent = top
logo.Visible = not headerLogoImage.Visible

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(76, 0)
title.Size = UDim2.fromOffset(300, 66)
title.Text = "MAKKA HUB"
title.TextColor3 = TEXT
title.Font = Enum.Font.GothamBlack
title.TextSize = 23
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = top
local titleSub = Instance.new("TextLabel")
titleSub.BackgroundTransparency = 1
titleSub.Position = UDim2.fromOffset(78, 37)
titleSub.Size = UDim2.fromOffset(260, 18)
titleSub.Text = "PERSONAL CONTROL CENTER"
titleSub.TextColor3 = MUTED
titleSub.Font = Enum.Font.GothamBold
titleSub.TextSize = 9
titleSub.TextXAlignment = Enum.TextXAlignment.Left
titleSub.Parent = top

local version = Instance.new("TextLabel")
version.BackgroundTransparency = 1
version.AnchorPoint = Vector2.new(1, 0.5)
version.Position = UDim2.new(1, -60, 0.5, 0)
version.Size = UDim2.fromOffset(50, 25)
version.Text = "v1.0"
version.TextColor3 = Color3.fromRGB(194, 147, 255)
version.Font = Enum.Font.GothamBold
version.TextSize = 12
version.Parent = top

local closeHub = Instance.new("TextButton")
closeHub.Size = UDim2.fromOffset(30, 30)
closeHub.Position = UDim2.new(1, -43, 0, 18)
closeHub.BackgroundColor3 = Color3.fromRGB(55, 28, 76)
closeHub.Text = "×"
closeHub.TextColor3 = TEXT
closeHub.Font = Enum.Font.GothamBold
closeHub.TextSize = 23
closeHub.Parent = top
Instance.new("UICorner", closeHub).CornerRadius = UDim.new(0, 7)

local sidebar = Instance.new("Frame")
sidebar.Position = UDim2.fromOffset(0, 66)
sidebar.Size = UDim2.new(0, 205, 1, -66)
sidebar.BackgroundColor3 = Color3.fromRGB(15, 12, 23)
sidebar.BorderSizePixel = 0
sidebar.Parent = main
local sidebarGradient = Instance.new("UIGradient")
sidebarGradient.Color = ColorSequence.new(Color3.fromRGB(20, 15, 31), Color3.fromRGB(12, 10, 19))
sidebarGradient.Rotation = 90
sidebarGradient.Parent = sidebar
local sidePad = Instance.new("UIPadding", sidebar)
sidePad.PaddingTop = UDim.new(0, 20)
sidePad.PaddingLeft = UDim.new(0, 13)
sidePad.PaddingRight = UDim.new(0, 13)
local sideLayout = Instance.new("UIListLayout", sidebar)
sideLayout.Padding = UDim.new(0, 9)
sideLayout.SortOrder = Enum.SortOrder.LayoutOrder

local content = Instance.new("Frame")
content.Position = UDim2.fromOffset(225, 86)
content.Size = UDim2.new(1, -245, 1, -106)
content.BackgroundTransparency = 1
content.Parent = main

local pageHeading = Instance.new("TextLabel")
pageHeading.Size = UDim2.new(1, 0, 0, 40)
pageHeading.BackgroundTransparency = 1
pageHeading.Text = "Welcome to Makka Hub!"
pageHeading.TextColor3 = TEXT
pageHeading.Font = Enum.Font.GothamBold
pageHeading.TextSize = 25
pageHeading.TextXAlignment = Enum.TextXAlignment.Left
pageHeading.Parent = content

local pageSub = Instance.new("TextLabel")
pageSub.Position = UDim2.fromOffset(0, 39)
pageSub.Size = UDim2.new(1, 0, 0, 26)
pageSub.BackgroundTransparency = 1
pageSub.Text = "Choose a feature from the left menu."
pageSub.TextColor3 = MUTED
pageSub.Font = Enum.Font.Gotham
pageSub.TextSize = 13
pageSub.TextXAlignment = Enum.TextXAlignment.Left
pageSub.Parent = content

local pageBody = Instance.new("Frame")
pageBody.Position = UDim2.fromOffset(0, 78)
pageBody.Size = UDim2.new(1, 0, 1, -78)
pageBody.BackgroundTransparency = 1
pageBody.Parent = content

local pages = {"MakkaGhost", "MakkaSpeed", "Pakka's Stone", "Auto Farm", "Settings"}
local tabButtons = {}
local activeTab = nil
local accent = PURPLE
local accentDark = PURPLE_DARK
local notificationsEnabled = true
local keybindsEnabled = true
local uiScaleValue = 1
local animationsEnabled = true
local compactSidebar = false
local confirmExit = true
local panelTransparency = 0
local currentThemeName = "Purple"
local currentGuiStyle = "GRADIENT"
local hubBindButton = nil
local themePalette = {
    Purple = {accent = Color3.fromRGB(151, 66, 255), dark = Color3.fromRGB(83, 35, 145)},
    Blue = {accent = Color3.fromRGB(65, 145, 255), dark = Color3.fromRGB(35, 82, 155)},
    Pink = {accent = Color3.fromRGB(255, 75, 170), dark = Color3.fromRGB(155, 40, 105)},
    Green = {accent = Color3.fromRGB(65, 205, 145), dark = Color3.fromRGB(30, 125, 90)},
    Red = {accent = Color3.fromRGB(255, 85, 95), dark = Color3.fromRGB(155, 40, 55)},
    Cyan = {accent = Color3.fromRGB(45, 205, 220), dark = Color3.fromRGB(20, 105, 125)},
    Orange = {accent = Color3.fromRGB(255, 145, 55), dark = Color3.fromRGB(150, 75, 25)},
    Gold = {accent = Color3.fromRGB(245, 190, 65), dark = Color3.fromRGB(135, 95, 25)},
    Ice = {accent = Color3.fromRGB(160, 220, 255), dark = Color3.fromRGB(55, 115, 155)},
}

-- Persistent interface preferences (requires executor file APIs).
local SETTINGS_FILE = "MAKKA_HUB/settings.json"
local savedCustomHex = {accent = "#9742FF", background = "#0A0811", panel = "#1D172B", text = "#F6F1FF"}
local function saveHubSettings()
    if not (writefile and makefolder) then return end
    pcall(function()
        if not (isfolder and isfolder("MAKKA_HUB")) then makefolder("MAKKA_HUB") end
        local data = {
            theme = currentThemeName, style = currentGuiStyle, accent = savedCustomHex.accent,
            background = savedCustomHex.background, panel = savedCustomHex.panel,
            text = savedCustomHex.text, scale = uiScaleValue,
            transparency = panelTransparency, animations = animationsEnabled,
            notifications = notificationsEnabled, keybinds = keybindsEnabled,
            compact = compactSidebar, confirmExit = confirmExit,
            toggleKey = hubToggleKey.Name,
        }
        writefile(SETTINGS_FILE, HttpService:JSONEncode(data))
    end)
end
local function loadHubSettings()

-- Subtle animated brand glow (respects the Interface animations setting).
local logoPulseTween
local function startBrandAnimation()
    if not animationsEnabled then
        if logoPulseTween then logoPulseTween:Cancel(); logoPulseTween = nil end
        logo.TextSize = 43
        if headerLogoImage then headerLogoImage.Size = UDim2.fromOffset(64, 60) end
        return
    end
    if logoPulseTween then logoPulseTween:Cancel() end
    logoPulseTween = TweenService:Create(logo, TweenInfo.new(1.15, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {TextSize = 47})
    if not headerLogoImage.Visible then logoPulseTween:Play() end
end
    if not (isfile and readfile and isfile(SETTINGS_FILE)) then return end
    pcall(function()
        local data = HttpService:JSONDecode(readfile(SETTINGS_FILE))
        if type(data) ~= "table" then return end
        if type(data.theme) == "string" and themePalette[data.theme] then currentThemeName = data.theme end
        if type(data.style) == "string" and table.find({"SOLID", "GRADIENT", "GLASS", "NEON"}, data.style) then currentGuiStyle = data.style end
        for _, key in ipairs({"accent", "background", "panel", "text"}) do
            if type(data[key]) == "string" and #data[key] == 7 then savedCustomHex[key] = data[key] end
        end
        if type(data.scale) == "number" then uiScaleValue = math.clamp(data.scale, 0.75, 1.25) end
        if type(data.transparency) == "number" then panelTransparency = math.clamp(data.transparency, 0, 0.3) end
        if type(data.animations) == "boolean" then animationsEnabled = data.animations end
        if type(data.notifications) == "boolean" then notificationsEnabled = data.notifications end
        if type(data.keybinds) == "boolean" then keybindsEnabled = data.keybinds end
        if type(data.compact) == "boolean" then compactSidebar = data.compact end
        if type(data.confirmExit) == "boolean" then confirmExit = data.confirmExit end
        if type(data.toggleKey) == "string" then
            local key = Enum.KeyCode[data.toggleKey]
            if key then hubToggleKey = key end
        end
    end)
end
loadHubSettings()

local function makeLabel(parent, textValue, position, size, textSize, color, font)
    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Position = position
    lbl.Size = size
    lbl.Text = textValue
    lbl.TextColor3 = color or TEXT
    lbl.Font = font or Enum.Font.Gotham
    lbl.TextSize = textSize or 14
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = parent
    return lbl
end

local function makeCard(parent, y, height)
    local card = Instance.new("Frame")
    card.Position = UDim2.fromOffset(0, y)
    card.Size = UDim2.new(1, -4, 0, height)
    card.BackgroundColor3 = CARD
    card.BorderSizePixel = 0
    card.Parent = parent
    Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)
    local st = Instance.new("UIStroke", card)
    st.Color = Color3.fromRGB(58, 42, 78)
    st.Transparency = 0.25
    return card
end

local function showHubNotification(message)
    if not notificationsEnabled or not hubGui or not hubGui.Parent then return end
    local toast = Instance.new("Frame")
    toast.AnchorPoint = Vector2.new(1, 0)
    toast.Position = UDim2.new(1, 330, 0, 78)
    toast.Size = UDim2.fromOffset(285, 54)
    toast.BackgroundColor3 = CARD
    toast.BorderSizePixel = 0
    toast.Parent = hubGui
    Instance.new("UICorner", toast).CornerRadius = UDim.new(0, 9)
    local stroke = Instance.new("UIStroke", toast)
    stroke.Color = accent
    stroke.Transparency = 0.15
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Position = UDim2.fromOffset(13, 0)
    label.Size = UDim2.new(1, -24, 1, 0)
    label.Text = message
    label.TextColor3 = TEXT
    label.Font = Enum.Font.GothamSemibold
    label.TextSize = 12
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = toast
    if animationsEnabled then
        introTween(toast, 0.25, {Position = UDim2.new(1, -18, 0, 78)}, Enum.EasingStyle.Quint)
    else
        toast.Position = UDim2.new(1, -18, 0, 78)
    end
    task.delay(1.8, function()
        if not toast.Parent then return end
        if animationsEnabled then
            local tw = introTween(toast, 0.2, {Position = UDim2.new(1, 330, 0, 78)})
            tw.Completed:Wait()
        end
        if toast.Parent then toast:Destroy() end
    end)
end

local function makeActionButton(parent, textValue, y, callback)
    local b = Instance.new("TextButton")
    b.Position = UDim2.fromOffset(14, y)
    b.Size = UDim2.fromOffset(180, 36)
    b.BackgroundColor3 = PURPLE_DARK
    b.Text = textValue
    b.TextColor3 = TEXT
    b.Font = Enum.Font.GothamBold
    b.TextSize = 13
    b.Parent = parent
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 7)
    b.MouseButton1Click:Connect(function()
        callback()
        showHubNotification(textValue:gsub("OPEN ", "") .. " opened")
    end)
    return b
end

local function makeToggle(parent, labelText, y, initial, callback)
    local card = makeCard(parent, y, 55)
    makeLabel(card, labelText, UDim2.fromOffset(15, 0), UDim2.new(1, -100, 1, 0), 13, TEXT, Enum.Font.GothamSemibold)
    local on = initial
    local b = Instance.new("TextButton")
    b.AnchorPoint = Vector2.new(1, 0.5)
    b.Position = UDim2.new(1, -14, 0.5, 0)
    b.Size = UDim2.fromOffset(52, 26)
    b.BackgroundColor3 = on and PURPLE or Color3.fromRGB(65, 57, 76)
    b.Text = on and "ON" or "OFF"
    b.TextColor3 = TEXT
    b.Font = Enum.Font.GothamBold
    b.TextSize = 10
    b.Parent = card
    Instance.new("UICorner", b).CornerRadius = UDim.new(1, 0)
    b.MouseButton1Click:Connect(function()
        on = not on
        b.Text = on and "ON" or "OFF"
        introTween(b, 0.18, {BackgroundColor3 = on and PURPLE or Color3.fromRGB(65, 57, 76)})
        if callback then callback(on) end
    end)
    return card
end

local function animatePageIn()
    if not animationsEnabled then
        pageBody.Position = UDim2.fromOffset(0, 78)
        pageBody.BackgroundTransparency = 1
        return
    end
    pageBody.Position = UDim2.fromOffset(0, 91)
    pageBody.BackgroundTransparency = 1
    introTween(pageBody, 0.24, {Position = UDim2.fromOffset(0, 78)}, Enum.EasingStyle.Quint)
end

local function clearPage()
    for _, child in ipairs(pageBody:GetChildren()) do child:Destroy() end
end

local function showPage(tabName)
    activeTab = tabName
    clearPage()
    animatePageIn()
    pageHeading.Text = tabName == "Home" and "Welcome to Makka Hub!" or tabName
    pageSub.Text = tabName == "Home" and "Enjoy your experience." or ("MAKKA HUB  /  " .. tabName)
    for name, button in pairs(tabButtons) do
        local selected = name == tabName
        button.BackgroundColor3 = selected and Color3.fromRGB(73, 35, 112) or Color3.fromRGB(27, 21, 39)
        button.TextColor3 = selected and TEXT or MUTED
        local indicator = button:FindFirstChild("ActiveIndicator")
        if indicator then indicator.Visible = selected end
    end

    if tabName == "Home" then
        local status = makeCard(pageBody, 0, 92)
        makeLabel(status, "✦   STATUS", UDim2.fromOffset(18, 12), UDim2.new(1, -30, 0, 22), 12, Color3.fromRGB(193, 143, 255), Enum.Font.GothamBold)
        makeLabel(status, "Client is ready!", UDim2.fromOffset(18, 39), UDim2.new(1, -30, 0, 30), 18, TEXT, Enum.Font.GothamBold)
        local badge = makeLabel(status, "v1.0", UDim2.new(1, -70, 0, 33), UDim2.fromOffset(48, 25), 12, PURPLE, Enum.Font.GothamBold)
        badge.TextXAlignment = Enum.TextXAlignment.Center
        local info = makeCard(pageBody, 108, 170)
        makeLabel(info, "HUB INFORMATION", UDim2.fromOffset(18, 12), UDim2.new(1, -30, 0, 24), 13, Color3.fromRGB(193, 143, 255), Enum.Font.GothamBold)
        makeLabel(info, "Creator:   Makka", UDim2.fromOffset(18, 50), UDim2.new(0.6, 0, 0, 22), 14, TEXT, Enum.Font.GothamSemibold)
        makeLabel(info, "Version:   1.0.0", UDim2.fromOffset(18, 82), UDim2.new(0.6, 0, 0, 22), 14, TEXT, Enum.Font.GothamSemibold)
        makeLabel(info, "Build:      Stable", UDim2.fromOffset(18, 114), UDim2.new(0.6, 0, 0, 22), 14, TEXT, Enum.Font.GothamSemibold)
        makeLabel(info, "M", UDim2.new(1, -145, 0, 32), UDim2.fromOffset(100, 100), 76, PURPLE, Enum.Font.GothamBlack)
        makeLabel(pageBody, "M A K K A   H U B   •   POWERED BY MAKKA", UDim2.new(0, 0, 1, -25), UDim2.new(1, 0, 0, 20), 10, MUTED, Enum.Font.GothamBold)

    elseif tabName == "MakkaGhost" then
        local card = makeCard(pageBody, 0, 112)
        makeLabel(card, "MAKKAGHOST MODULE", UDim2.fromOffset(16, 12), UDim2.new(1, -25, 0, 24), 15, TEXT, Enum.Font.GothamBold)
        makeLabel(card, "Open the Ghost controls in a separate module window.", UDim2.fromOffset(16, 42), UDim2.new(1, -25, 0, 35), 12, MUTED)
        makeActionButton(card, "OPEN MAKKAGHOST", 70, launchMakkaGhost)

    elseif tabName == "MakkaSpeed" then
        local card = makeCard(pageBody, 0, 112)
        makeLabel(card, "MAKKASPEED MODULE", UDim2.fromOffset(16, 12), UDim2.new(1, -25, 0, 24), 15, TEXT, Enum.Font.GothamBold)
        makeLabel(card, "Open the speed controls in a separate module window.", UDim2.fromOffset(16, 42), UDim2.new(1, -25, 0, 35), 12, MUTED)
        makeActionButton(card, "OPEN MAKKASPEED", 70, launchMakkaSpeed)

    elseif tabName == "Pakka's Stone" then
        local card = makeCard(pageBody, 0, 112)
        makeLabel(card, "PAKKA'S STONE MODULE", UDim2.fromOffset(16, 12), UDim2.new(1, -25, 0, 24), 15, TEXT, Enum.Font.GothamBold)
        makeLabel(card, "Open saved locations, folders and teleport controls.", UDim2.fromOffset(16, 42), UDim2.new(1, -25, 0, 35), 12, MUTED)
        makeActionButton(card, "OPEN PAKKA'S STONE", 70, launchPakkasStone)

    elseif tabName == "Auto Farm" then
        local card = makeCard(pageBody, 0, 112)
        makeLabel(card, "AUTO FARM MODULE", UDim2.fromOffset(16, 12), UDim2.new(1, -25, 0, 24), 15, TEXT, Enum.Font.GothamBold)
        makeLabel(card, "Open the farm setup, route pattern and token controls.", UDim2.fromOffset(16, 42), UDim2.new(1, -25, 0, 35), 12, MUTED)
        makeActionButton(card, "OPEN AUTO FARM", 70, launchAutoCollect)

    elseif tabName == "Settings" then
        -- Scrollable, expanded settings page.
        local settingsScroll = Instance.new("ScrollingFrame")
        settingsScroll.Name = "SettingsScroll"
        settingsScroll.Size = UDim2.fromScale(1, 1)
        settingsScroll.BackgroundTransparency = 1
        settingsScroll.BorderSizePixel = 0
        settingsScroll.ScrollBarThickness = 4
        settingsScroll.ScrollBarImageColor3 = accent
        settingsScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
        settingsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
        settingsScroll.Parent = pageBody

        local settingsList = Instance.new("UIListLayout")
        settingsList.Padding = UDim.new(0, 10)
        settingsList.SortOrder = Enum.SortOrder.LayoutOrder
        settingsList.Parent = settingsScroll
        local settingsPad = Instance.new("UIPadding")
        settingsPad.PaddingRight = UDim.new(0, 7)
        settingsPad.PaddingBottom = UDim.new(0, 12)
        settingsPad.Parent = settingsScroll

        local function sectionLabel(text)
            local wrap = Instance.new("Frame")
            wrap.Name = "SectionHeader"
            wrap.Size = UDim2.new(1, -4, 0, 30)
            wrap.BackgroundColor3 = Color3.fromRGB(28, 21, 40)
            wrap.BackgroundTransparency = 0.12
            wrap.BorderSizePixel = 0
            wrap.Parent = settingsScroll
            Instance.new("UICorner", wrap).CornerRadius = UDim.new(0, 8)
            local accentBar = Instance.new("Frame")
            accentBar.Size = UDim2.new(0, 3, 1, -10)
            accentBar.Position = UDim2.fromOffset(8, 5)
            accentBar.BackgroundColor3 = accent
            accentBar.BorderSizePixel = 0
            accentBar.Parent = wrap
            Instance.new("UICorner", accentBar).CornerRadius = UDim.new(1, 0)
            local label = Instance.new("TextLabel")
            label.Position = UDim2.fromOffset(20, 0)
            label.Size = UDim2.new(1, -28, 1, 0)
            label.BackgroundTransparency = 1
            label.Text = string.upper(text)
            label.TextColor3 = accent
            label.Font = Enum.Font.GothamBlack
            label.TextSize = 10
            label.TextXAlignment = Enum.TextXAlignment.Left
            label.Parent = wrap
            return wrap
        end

        local function settingRow(titleText, detailText, height)
            local row = Instance.new("Frame")
            row.Name = "SettingCard"
            row.Size = UDim2.new(1, -4, 0, height or 62)
            row.BackgroundColor3 = CARD
            row.BackgroundTransparency = math.clamp(panelTransparency * 0.55, 0, 0.25)
            row.BorderSizePixel = 0
            row.Parent = settingsScroll
            Instance.new("UICorner", row).CornerRadius = UDim.new(0, 12)
            local outline = Instance.new("UIStroke", row)
            outline.Color = Color3.fromRGB(83, 66, 111)
            outline.Thickness = 1
            outline.Transparency = 0.48
            local gradient = Instance.new("UIGradient")
            gradient.Rotation = 18
            gradient.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromRGB(38, 29, 54)),
                ColorSequenceKeypoint.new(0.55, CARD),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(25, 20, 36))
            })
            gradient.Parent = row
            local accentBar = Instance.new("Frame")
            accentBar.Name = "AccentEdge"
            accentBar.Position = UDim2.fromOffset(0, 12)
            accentBar.Size = UDim2.new(0, 3, 1, -24)
            accentBar.BackgroundColor3 = accent
            accentBar.BorderSizePixel = 0
            accentBar.Parent = row
            Instance.new("UICorner", accentBar).CornerRadius = UDim.new(1, 0)
            local name = Instance.new("TextLabel")
            name.Position = UDim2.fromOffset(15, 8)
            name.Size = UDim2.new(1, -170, 0, 22)
            name.BackgroundTransparency = 1
            name.Text = titleText
            name.TextColor3 = TEXT
            name.Font = Enum.Font.GothamBold
            name.TextSize = 13
            name.TextXAlignment = Enum.TextXAlignment.Left
            name.Parent = row
            local detail = Instance.new("TextLabel")
            detail.Position = UDim2.fromOffset(15, 31)
            detail.Size = UDim2.new(1, -170, 0, 20)
            detail.BackgroundTransparency = 1
            detail.Text = detailText or ""
            detail.TextColor3 = MUTED
            detail.Font = Enum.Font.Gotham
            detail.TextSize = 10
            detail.TextXAlignment = Enum.TextXAlignment.Left
            detail.Parent = row
            local hit = Instance.new("TextButton")
            hit.Name = "HoverSurface"
            hit.Size = UDim2.fromScale(1, 1)
            hit.BackgroundTransparency = 1
            hit.Text = ""
            hit.ZIndex = 0
            hit.Parent = row
            hit.MouseEnter:Connect(function()
                TweenService:Create(outline, TweenInfo.new(0.16), {Transparency = 0.12, Color = accent}):Play()
            end)
            hit.MouseLeave:Connect(function()
                TweenService:Create(outline, TweenInfo.new(0.2), {Transparency = 0.48, Color = Color3.fromRGB(83, 66, 111)}):Play()
            end)
            return row
        end

        local function settingButton(row, text, width)
            local b = Instance.new("TextButton")
            b.AnchorPoint = Vector2.new(1, 0.5)
            b.Position = UDim2.new(1, -12, 0.5, 0)
            b.Size = UDim2.fromOffset(width or 112, 34)
            b.BackgroundColor3 = accentDark or PURPLE_DARK
            b.Text = text
            b.TextColor3 = TEXT
            b.Font = Enum.Font.GothamBlack
            b.TextSize = 10
            b.AutoButtonColor = false
            b.Parent = row
            Instance.new("UICorner", b).CornerRadius = UDim.new(0, 9)
            local stroke = Instance.new("UIStroke", b)
            stroke.Color = accent
            stroke.Transparency = 0.58
            local gradient = Instance.new("UIGradient", b)
            gradient.Rotation = 90
            gradient.Color = ColorSequence.new(accent, accentDark or PURPLE_DARK)
            b.MouseEnter:Connect(function()
                TweenService:Create(b, TweenInfo.new(0.14), {BackgroundColor3 = accent, Size = UDim2.fromOffset((width or 112) + 3, 36)}):Play()
                stroke.Transparency = 0.12
            end)
            b.MouseLeave:Connect(function()
                TweenService:Create(b, TweenInfo.new(0.14), {BackgroundColor3 = accentDark or PURPLE_DARK, Size = UDim2.fromOffset(width or 112, 34)}):Play()
                stroke.Transparency = 0.58
            end)
            return b
        end

        local function settingToggle(titleText, detailText, getter, setter)
            local row = settingRow(titleText, detailText, 62)
            local b = settingButton(row, getter() and "ON" or "OFF", 58)
            local function refresh()
                local state = getter()
                b.Text = state and "ON" or "OFF"
                b.BackgroundColor3 = state and accent or Color3.fromRGB(62, 55, 75)
            end
            b.MouseButton1Click:Connect(function()
                setter(not getter())
                refresh()
                saveHubSettings()
            end)
            refresh()
            return row
        end

        sectionLabel("Appearance")
        local themeRow = settingRow("Color theme", "Choose the hub accent color", 62)
        local themeNames = {"Purple", "Blue", "Pink", "Green", "Red", "Cyan", "Orange", "Gold", "Ice"}
        local themeIndex = table.find(themeNames, currentThemeName) or 1
        local themeButton = settingButton(themeRow, currentThemeName, 112)
        local function applyTheme(name)
            currentThemeName = name
            local palette = themePalette[name]
            accent = palette.accent
            accentDark = palette.dark
            mainStroke.Color = accent
            logo.TextColor3 = accent
            introLogo.TextColor3 = accent
            for tab, button in pairs(tabButtons) do
                local indicator = button:FindFirstChild("ActiveIndicator")
                if indicator then indicator.BackgroundColor3 = accent end
                if tab == activeTab then button.BackgroundColor3 = Color3.fromRGB(43, 30, 62) end
            end
            themeButton.Text = name
            themeButton.BackgroundColor3 = accentDark
            settingsScroll.ScrollBarImageColor3 = accent
            saveHubSettings()
        end
        themeButton.MouseButton1Click:Connect(function()
            themeIndex = themeIndex % #themeNames + 1
            applyTheme(themeNames[themeIndex])
        end)
        applyTheme(currentThemeName)

        -- FULL CUSTOM COLOR EDITOR (HEX)
        sectionLabel("Custom colors")
        local function colorEditorRow(titleText, detailText, defaultHex, yOrder)
            local row = settingRow(titleText, detailText, 62)
            local box = Instance.new("TextBox")
            box.AnchorPoint = Vector2.new(1, 0.5)
            box.Position = UDim2.new(1, -122, 0.5, 0)
            box.Size = UDim2.fromOffset(94, 31)
            box.BackgroundColor3 = Color3.fromRGB(17, 14, 25)
            box.TextColor3 = TEXT
            box.PlaceholderColor3 = MUTED
            box.Text = defaultHex
            box.PlaceholderText = "#RRGGBB"
            box.ClearTextOnFocus = false
            box.Font = Enum.Font.GothamBold
            box.TextSize = 11
            box.Parent = row
            Instance.new("UICorner", box).CornerRadius = UDim.new(0, 7)
            local swatch = Instance.new("Frame")
            swatch.AnchorPoint = Vector2.new(1, 0.5)
            swatch.Position = UDim2.new(1, -14, 0.5, 0)
            swatch.Size = UDim2.fromOffset(24, 24)
            swatch.BackgroundColor3 = Color3.fromRGB(151, 66, 255)
            swatch.BorderSizePixel = 0
            swatch.Parent = row
            Instance.new("UICorner", swatch).CornerRadius = UDim.new(0, 6)
            return box, swatch
        end

        local customAccentBox, customAccentSwatch = colorEditorRow("Accent color", "Buttons, highlights and active indicators", savedCustomHex.accent)
        local customBgBox, customBgSwatch = colorEditorRow("Window background", "Main hub background color", savedCustomHex.background)
        local customPanelBox, customPanelSwatch = colorEditorRow("Panel color", "Cards, sidebar and settings rows", savedCustomHex.panel)
        local customTextBox, customTextSwatch = colorEditorRow("Text color", "Main labels and headings", savedCustomHex.text)

        -- VISUAL COLOR PICKER: click a swatch instead of typing HEX.
        local colorChoices = {
            {"Purple", Color3.fromRGB(151, 66, 255)},
            {"Violet", Color3.fromRGB(111, 55, 210)},
            {"Blue", Color3.fromRGB(55, 135, 255)},
            {"Cyan", Color3.fromRGB(45, 205, 220)},
            {"Pink", Color3.fromRGB(255, 75, 170)},
            {"Red", Color3.fromRGB(235, 65, 75)},
            {"Orange", Color3.fromRGB(255, 145, 55)},
            {"Green", Color3.fromRGB(65, 195, 115)},
            {"White", Color3.fromRGB(245, 242, 255)},
            {"Dark", Color3.fromRGB(18, 15, 25)},
        }
        local function colorToHex(c)
            return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
        end
        local function addSwatches(row, box, swatch)
            -- Keep the HEX field as an optional advanced input; swatches are the easy picker.
            box.Position = UDim2.new(1, -122, 0.5, 0)
            box.Size = UDim2.fromOffset(94, 31)
            local picker = Instance.new("TextButton")
            picker.Name = "QuickColorPicker"
            picker.AnchorPoint = Vector2.new(1, 0.5)
            picker.Position = UDim2.new(1, -224, 0.5, 0)
            picker.Size = UDim2.fromOffset(88, 30)
            picker.BackgroundColor3 = Color3.fromRGB(45, 35, 60)
            picker.Text = "PICK COLOR"
            picker.TextColor3 = TEXT
            picker.Font = Enum.Font.GothamBold
            picker.TextSize = 9
            picker.Parent = row
            Instance.new("UICorner", picker).CornerRadius = UDim.new(0, 7)

            local palette = Instance.new("Frame")
            palette.Name = "ColorPalette"
            palette.AnchorPoint = Vector2.new(1, 0)
            palette.Position = UDim2.new(1, -12, 1, 4)
            palette.Size = UDim2.fromOffset(210, 76)
            palette.BackgroundColor3 = Color3.fromRGB(20, 16, 29)
            palette.BorderSizePixel = 0
            palette.Visible = false
            palette.ZIndex = 30
            palette.Parent = row
            Instance.new("UICorner", palette).CornerRadius = UDim.new(0, 8)
            local stroke = Instance.new("UIStroke")
            stroke.Color = accent
            stroke.Transparency = 0.25
            stroke.Parent = palette
            local grid = Instance.new("UIGridLayout")
            grid.CellSize = UDim2.fromOffset(31, 25)
            grid.CellPadding = UDim2.fromOffset(6, 6)
            grid.SortOrder = Enum.SortOrder.LayoutOrder
            grid.Parent = palette
            local pad = Instance.new("UIPadding")
            pad.PaddingTop = UDim.new(0, 7)
            pad.PaddingLeft = UDim.new(0, 7)
            pad.Parent = palette
            for i, choice in ipairs(colorChoices) do
                local chip = Instance.new("TextButton")
                chip.Name = choice[1]
                chip.LayoutOrder = i
                chip.BackgroundColor3 = choice[2]
                chip.Text = ""
                chip.AutoButtonColor = true
                chip.ZIndex = 31
                chip.Parent = palette
                Instance.new("UICorner", chip).CornerRadius = UDim.new(0, 6)
                local chipStroke = Instance.new("UIStroke")
                chipStroke.Color = Color3.fromRGB(255, 255, 255)
                chipStroke.Transparency = 0.65
                chipStroke.Parent = chip
                chip.MouseButton1Click:Connect(function()
                    box.Text = colorToHex(choice[2])
                    swatch.BackgroundColor3 = choice[2]
                    palette.Visible = false
                    picker.Text = choice[1]:upper()
                end)
            end
            picker.MouseButton1Click:Connect(function()
                palette.Visible = not palette.Visible
            end)
        end
        addSwatches(customAccentBox.Parent, customAccentBox, customAccentSwatch)
        addSwatches(customBgBox.Parent, customBgBox, customBgSwatch)
        addSwatches(customPanelBox.Parent, customPanelBox, customPanelSwatch)
        addSwatches(customTextBox.Parent, customTextBox, customTextSwatch)

        -- Full visual color studio: circular HSV palette, brightness control and live preview.
        local colorStudio = settingRow("Visual color studio", "Choose a target, pick directly from the color wheel", 326)
        colorStudio.Name = "VisualColorStudio"
        local targets = {
            {"ACCENT", customAccentBox, customAccentSwatch},
            {"BACKGROUND", customBgBox, customBgSwatch},
            {"PANEL", customPanelBox, customPanelSwatch},
            {"TEXT", customTextBox, customTextSwatch},
        }
        local selectedTarget = 1
        local selectedHue, selectedSat, selectedValue = 0.73, 0.72, 1
        local wheelSize = 206
        local wheel = Instance.new("Frame")
        wheel.Name = "HSVColorWheel"
        wheel.Position = UDim2.fromOffset(18, 74)
        wheel.Size = UDim2.fromOffset(wheelSize, wheelSize)
        wheel.BackgroundColor3 = Color3.fromRGB(25, 22, 32)
        wheel.BorderSizePixel = 0
        wheel.ClipsDescendants = true
        wheel.Parent = colorStudio
        Instance.new("UICorner", wheel).CornerRadius = UDim.new(1, 0)
        local wheelStroke = Instance.new("UIStroke", wheel)
        wheelStroke.Color = accent
        wheelStroke.Thickness = 1.5
        -- Colored dots form a smooth circular hue/saturation field without external assets.
        for ring = 1, 12 do
            local radius = (ring / 12) * 96
            local count = math.max(16, math.floor(2 * math.pi * radius / 8))
            for dot = 1, count do
                local angle = (dot / count) * math.pi * 2
                local hue = (angle / (math.pi * 2)) % 1
                local sat = ring / 12
                local chip = Instance.new("Frame")
                chip.Size = UDim2.fromOffset(8, 8)
                chip.AnchorPoint = Vector2.new(0.5, 0.5)
                chip.Position = UDim2.fromOffset(103 + math.cos(angle) * radius, 103 + math.sin(angle) * radius)
                chip.BackgroundColor3 = Color3.fromHSV(hue, sat, 1)
                chip.BorderSizePixel = 0
                chip.Parent = wheel
                Instance.new("UICorner", chip).CornerRadius = UDim.new(1, 0)
            end
        end
        local wheelInput = Instance.new("TextButton")
        wheelInput.Name = "WheelInput"
        wheelInput.Size = UDim2.fromScale(1, 1)
        wheelInput.BackgroundTransparency = 1
        wheelInput.Text = ""
        wheelInput.ZIndex = 5
        wheelInput.Parent = wheel
        local selector = Instance.new("Frame")
        selector.Name = "ColorSelector"
        selector.Size = UDim2.fromOffset(13, 13)
        selector.AnchorPoint = Vector2.new(0.5, 0.5)
        selector.BackgroundTransparency = 1
        selector.BorderSizePixel = 0
        selector.ZIndex = 7
        selector.Parent = wheel
        local selectorStroke = Instance.new("UIStroke", selector)
        selectorStroke.Color = Color3.new(1, 1, 1)
        selectorStroke.Thickness = 2
        Instance.new("UICorner", selector).CornerRadius = UDim.new(1, 0)

        local brightness = Instance.new("TextButton")
        brightness.Name = "BrightnessSlider"
        brightness.Position = UDim2.fromOffset(238, 80)
        brightness.Size = UDim2.fromOffset(22, 190)
        brightness.BackgroundColor3 = Color3.new(1, 1, 1)
        brightness.Text = ""
        brightness.AutoButtonColor = false
        brightness.Parent = colorStudio
        Instance.new("UICorner", brightness).CornerRadius = UDim.new(1, 0)
        local brightnessGrad = Instance.new("UIGradient", brightness)
        brightnessGrad.Rotation = 90
        brightnessGrad.Color = ColorSequence.new(Color3.new(1,1,1), Color3.new(0,0,0))
        local brightnessKnob = Instance.new("Frame")
        brightnessKnob.Size = UDim2.new(1, 8, 0, 5)
        brightnessKnob.Position = UDim2.new(0, -4, 0, 0)
        brightnessKnob.BackgroundColor3 = Color3.new(1,1,1)
        brightnessKnob.BorderSizePixel = 0
        brightnessKnob.ZIndex = 4
        brightnessKnob.Parent = brightness
        Instance.new("UICorner", brightnessKnob).CornerRadius = UDim.new(1, 0)

        local preview = Instance.new("Frame")
        preview.Position = UDim2.fromOffset(282, 82)
        preview.Size = UDim2.fromOffset(54, 54)
        preview.BackgroundColor3 = Color3.fromHSV(selectedHue, selectedSat, selectedValue)
        preview.BorderSizePixel = 0
        preview.Parent = colorStudio
        Instance.new("UICorner", preview).CornerRadius = UDim.new(0, 12)
        local previewStroke = Instance.new("UIStroke", preview)
        previewStroke.Color = Color3.fromRGB(255,255,255)
        previewStroke.Transparency = 0.5
        local hexLabel = makeLabel(colorStudio, "#FFFFFF", UDim2.fromOffset(278, 143), UDim2.fromOffset(100, 20), 12, TEXT, Enum.Font.GothamBold)
        local targetLabel = makeLabel(colorStudio, "TARGET", UDim2.fromOffset(278, 166), UDim2.fromOffset(100, 16), 9, MUTED, Enum.Font.GothamBold)
        local targetButtons = {}
        local function setTarget(index)
            selectedTarget = index
            for i, button in ipairs(targetButtons) do
                button.BackgroundColor3 = (i == index) and accent or Color3.fromRGB(43, 36, 54)
            end
            local raw = targets[index][2].Text
            local hex = string.gsub(raw or "", "#", "")
            if #hex == 6 and string.match(hex, "^%x%x%x%x%x%x$") then
                local r,g,b = tonumber(hex:sub(1,2),16), tonumber(hex:sub(3,4),16), tonumber(hex:sub(5,6),16)
                selectedHue, selectedSat, selectedValue = Color3.fromRGB(r,g,b):ToHSV()
            end
            preview.BackgroundColor3 = Color3.fromHSV(selectedHue, selectedSat, selectedValue)
            selector.Position = UDim2.fromOffset(103 + math.cos(selectedHue*math.pi*2)*selectedSat*96, 103 + math.sin(selectedHue*math.pi*2)*selectedSat*96)
            brightnessKnob.Position = UDim2.new(0, -4, 0, (1-selectedValue)*185)
            hexLabel.Text = string.upper(raw)
            targetLabel.Text = targets[index][1]
        end
        for i, target in ipairs(targets) do
            local b = Instance.new("TextButton")
            b.Size = UDim2.fromOffset(76, 25)
            b.Position = UDim2.fromOffset(278 + ((i-1)%2)*82, 195 + math.floor((i-1)/2)*31)
            b.BackgroundColor3 = Color3.fromRGB(43,36,54)
            b.Text = target[1]
            b.TextColor3 = TEXT
            b.Font = Enum.Font.GothamBold
            b.TextSize = 8
            b.Parent = colorStudio
            Instance.new("UICorner", b).CornerRadius = UDim.new(0,6)
            targetButtons[i] = b
            b.MouseButton1Click:Connect(function() setTarget(i) end)
        end
        local function updateStudioColor()
            local color = Color3.fromHSV(selectedHue, selectedSat, selectedValue)
            local hex = colorToHex(color)
            preview.BackgroundColor3 = color
            hexLabel.Text = hex
            targets[selectedTarget][2].Text = hex
            targets[selectedTarget][3].BackgroundColor3 = color
            selector.Position = UDim2.fromOffset(103 + math.cos(selectedHue*math.pi*2)*selectedSat*96, 103 + math.sin(selectedHue*math.pi*2)*selectedSat*96)
            brightnessKnob.Position = UDim2.new(0, -4, 0, (1-selectedValue)*185)
        end
        local function pickWheel(input)
            local pos = input.Position
            local center = wheel.AbsolutePosition + wheel.AbsoluteSize/2
            local dx, dy = pos.X-center.X, pos.Y-center.Y
            local radius = math.sqrt(dx*dx+dy*dy)
            if radius > 98 then return end
            selectedHue = (math.atan2(dy, dx)/(math.pi*2)) % 1
            selectedSat = math.clamp(radius/96, 0, 1)
            updateStudioColor()
        end
        wheelInput.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then pickWheel(input) end
        end)
        brightness.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                selectedValue = 1-math.clamp((input.Position.Y-brightness.AbsolutePosition.Y)/brightness.AbsoluteSize.Y,0,1)
                updateStudioColor()
            end
        end)
        local targetApplyHint = makeLabel(colorStudio, "Select target • pick color • APPLY COLORS", UDim2.fromOffset(18, 286), UDim2.new(1,-30,0,18), 10, MUTED)
        setTarget(1)

        local function parseHex(value)
            local hex = string.gsub(value or "", "#", "")
            if #hex ~= 6 or not string.match(hex, "^%x%x%x%x%x%x$") then return nil end
            local r = tonumber(string.sub(hex, 1, 2), 16)
            local g = tonumber(string.sub(hex, 3, 4), 16)
            local b = tonumber(string.sub(hex, 5, 6), 16)
            return Color3.fromRGB(r, g, b)
        end

        local function replaceColor(oldColor, newColor)
            for _, obj in ipairs(hubGui:GetDescendants()) do
                if obj:IsA("GuiObject") then
                    pcall(function()
                        if obj.BackgroundColor3 == oldColor then obj.BackgroundColor3 = newColor end
                    end)
                    if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
                        pcall(function()
                            if obj.TextColor3 == oldColor then obj.TextColor3 = newColor end
                        end)
                    end
                elseif obj:IsA("UIStroke") then
                    if obj.Color == oldColor then obj.Color = newColor end
                end
            end
        end

        local function applyCustomColors()
            local newAccent = parseHex(customAccentBox.Text)
            local newBg = parseHex(customBgBox.Text)
            local newPanel = parseHex(customPanelBox.Text)
            local newText = parseHex(customTextBox.Text)
            if not (newAccent and newBg and newPanel and newText) then
                showHubNotification("Invalid HEX. Use format #RRGGBB")
                return
            end
            local oldAccent, oldBg, oldPanel, oldText = accent, main.BackgroundColor3, CARD, TEXT
            savedCustomHex.accent = customAccentBox.Text
            savedCustomHex.background = customBgBox.Text
            savedCustomHex.panel = customPanelBox.Text
            savedCustomHex.text = customTextBox.Text
            accent = newAccent
            accentDark = Color3.new(newAccent.R * 0.55, newAccent.G * 0.55, newAccent.B * 0.55)
            replaceColor(oldAccent, newAccent)
            replaceColor(oldBg, newBg)
            replaceColor(oldPanel, newPanel)
            replaceColor(oldText, newText)
            main.BackgroundColor3 = newBg
            sidebar.BackgroundColor3 = newPanel
            top.BackgroundColor3 = newPanel
            mainStroke.Color = newAccent
            logo.TextColor3 = newAccent
            customAccentSwatch.BackgroundColor3 = newAccent
            customBgSwatch.BackgroundColor3 = newBg
            customPanelSwatch.BackgroundColor3 = newPanel
            customTextSwatch.BackgroundColor3 = newText
            for name, button in pairs(tabButtons) do
                local indicator = button:FindFirstChild("ActiveIndicator")
                if indicator then indicator.BackgroundColor3 = newAccent end
                if name == activeTab then button.BackgroundColor3 = accentDark end
            end
            settingsScroll.ScrollBarImageColor3 = newAccent
            themeButton.Text = "Custom"
            themeButton.BackgroundColor3 = accentDark
            showHubNotification("Custom color scheme applied")
            saveHubSettings()
        end

        local applyColorsRow = settingRow("Apply custom palette", "Enter HEX colors above, then apply", 58)
        local applyColorsButton = settingButton(applyColorsRow, "APPLY COLORS", 112)
        applyColorsButton.MouseButton1Click:Connect(applyCustomColors)
        -- Reapply the saved custom palette automatically on startup.
        applyCustomColors()

        sectionLabel("GUI styles")
        local styleRow = settingRow("Interface style", "Solid, gradient, glass or neon accent", 66)
        local styleNames = {"SOLID", "GRADIENT", "GLASS", "NEON"}
        local currentStyle = currentGuiStyle
        local styleButtons = {}
        local function applyGuiStyle(style)
            currentStyle = style
            currentGuiStyle = style
            mainGradient.Enabled = style == "GRADIENT" or style == "NEON"
            topGradient.Enabled = style == "GRADIENT" or style == "NEON"
            sidebarGradient.Enabled = style == "GRADIENT" or style == "NEON"
            if style == "SOLID" then
                main.BackgroundColor3 = parseHex(savedCustomHex.background) or BG
                top.BackgroundColor3 = parseHex(savedCustomHex.panel) or CARD
                sidebar.BackgroundColor3 = parseHex(savedCustomHex.panel) or CARD
                main.BackgroundTransparency = 0
            elseif style == "GRADIENT" then
                mainGradient.Color = ColorSequence.new(accentDark, parseHex(savedCustomHex.background) or BG)
                mainGradient.Rotation = 35
                topGradient.Color = ColorSequence.new(accentDark, parseHex(savedCustomHex.panel) or CARD)
                sidebarGradient.Color = ColorSequence.new(parseHex(savedCustomHex.panel) or CARD, BG)
                main.BackgroundTransparency = 0
            elseif style == "GLASS" then
                mainGradient.Color = ColorSequence.new(Color3.fromRGB(55,48,72), Color3.fromRGB(17,15,26))
                topGradient.Color = ColorSequence.new(Color3.fromRGB(75,65,95), Color3.fromRGB(30,25,42))
                sidebarGradient.Color = ColorSequence.new(Color3.fromRGB(42,36,58), Color3.fromRGB(18,16,27))
                main.BackgroundTransparency = 0.08
            elseif style == "NEON" then
                mainGradient.Color = ColorSequence.new(accentDark, Color3.fromRGB(8,8,15))
                topGradient.Color = ColorSequence.new(accent, accentDark)
                sidebarGradient.Color = ColorSequence.new(Color3.fromRGB(28,18,45), Color3.fromRGB(8,8,15))
                mainGradient.Rotation = 45
                main.BackgroundTransparency = 0
                mainStroke.Thickness = 2.5
            end
            for i,b in ipairs(styleButtons) do b.BackgroundColor3 = (styleNames[i] == style) and accent or Color3.fromRGB(43,36,54) end
            saveHubSettings()
        end
        for i, name in ipairs(styleNames) do
            local b = Instance.new("TextButton")
            b.Size = UDim2.fromOffset(76, 32)
            b.Position = UDim2.new(1, -((#styleNames-i+1)*82), 0.5, -16)
            b.BackgroundColor3 = Color3.fromRGB(43,36,54)
            b.Text = name
            b.TextColor3 = TEXT
            b.Font = Enum.Font.GothamBold
            b.TextSize = 9
            b.Parent = styleRow
            Instance.new("UICorner", b).CornerRadius = UDim.new(0,7)
            styleButtons[i] = b
            b.MouseButton1Click:Connect(function() applyGuiStyle(name) end)
        end
        applyGuiStyle(currentStyle)

        local scaleRow = settingRow("Interface scale", "Adjust the size of the whole hub", 68)
        local scaleDown = settingButton(scaleRow, "−", 38)
        scaleDown.Position = UDim2.new(1, -100, 0.5, 0)
        local scaleValue = Instance.new("TextLabel")
        scaleValue.AnchorPoint = Vector2.new(1, 0.5)
        scaleValue.Position = UDim2.new(1, -53, 0.5, 0)
        scaleValue.Size = UDim2.fromOffset(42, 28)
        scaleValue.BackgroundTransparency = 1
        scaleValue.Text = tostring(math.floor(uiScaleValue * 100)) .. "%"
        scaleValue.TextColor3 = TEXT
        scaleValue.Font = Enum.Font.GothamBold
        scaleValue.TextSize = 11
        scaleValue.Parent = scaleRow
        local scaleUp = settingButton(scaleRow, "+", 38)
        local function setScale(value)
            uiScaleValue = math.clamp(value, 0.75, 1.25)
            uiScaleValue = math.floor(uiScaleValue * 20 + 0.5) / 20
            scaleValue.Text = tostring(math.floor(uiScaleValue * 100)) .. "%"
            local baseSize = compactSidebar and 780 or 820
            main.Size = UDim2.fromOffset(baseSize * uiScaleValue, 520 * uiScaleValue)
            saveHubSettings()
        end
        scaleDown.MouseButton1Click:Connect(function() setScale(uiScaleValue - 0.05) end)
        scaleUp.MouseButton1Click:Connect(function() setScale(uiScaleValue + 0.05) end)

        local transparencyRow = settingRow("Panel transparency", "Cycle between solid and glass-like panels", 62)
        local transparencyButton = settingButton(transparencyRow, "0%", 72)
        transparencyButton.MouseButton1Click:Connect(function()
            panelTransparency = panelTransparency >= 0.3 and 0 or panelTransparency + 0.1
            transparencyButton.Text = tostring(math.floor(panelTransparency * 100)) .. "%"
            main.BackgroundTransparency = panelTransparency
            sidebar.BackgroundTransparency = panelTransparency
            top.BackgroundTransparency = panelTransparency
            saveHubSettings()
        end)

        sectionLabel("Behavior")
        settingToggle("Interface animations", "Animate page transitions and window effects", function() return animationsEnabled end, function(v) animationsEnabled = v; startBrandAnimation() end)
        settingToggle("Notifications", "Enable in-hub status notifications", function() return notificationsEnabled end, function(v) notificationsEnabled = v end)
        settingToggle("Global menu hotkey", "Allow the keyboard shortcut to hide or show the hub", function() return keybindsEnabled end, function(v) keybindsEnabled = v end)
        settingToggle("Compact sidebar", "Use a narrower navigation panel", function() return compactSidebar end, function(v)
            compactSidebar = v
            local width = compactSidebar and 170 or 205
            sidebar.Size = UDim2.new(0, width, 1, -66)
            content.Position = UDim2.fromOffset(width + 20, 86)
            content.Size = UDim2.new(1, -(width + 40), 1, -106)
            setScale(uiScaleValue)
        end)
        settingToggle("Confirm before exit", "Ask before closing and cleaning up the hub", function() return confirmExit end, function(v) confirmExit = v end)

        sectionLabel("Controls")
        local bindRow = settingRow("Toggle menu key", "Current shortcut: " .. hubToggleKey.Name, 62)
        hubBindButton = settingButton(bindRow, "CHANGE KEY", 112)
        hubBindButton.MouseButton1Click:Connect(function()
            waitingForHubBind = true
            hubBindButton.Text = "PRESS KEY..."
        end)

        local resetRow = settingRow("Reset interface settings", "Restore default theme, scale and display options", 62)
        local resetButton = settingButton(resetRow, "RESET", 82)
        resetButton.BackgroundColor3 = Color3.fromRGB(112, 72, 145)
        resetButton.MouseButton1Click:Connect(function()
            notificationsEnabled = true
            keybindsEnabled = true
            animationsEnabled = true
            compactSidebar = false
            confirmExit = true
            panelTransparency = 0
            hubToggleKey = Enum.KeyCode.RightShift
            applyTheme("Purple")
            sidebar.Size = UDim2.new(0, 205, 1, -66)
            content.Position = UDim2.fromOffset(225, 86)
            content.Size = UDim2.new(1, -245, 1, -106)
            main.BackgroundTransparency = 0
            sidebar.BackgroundTransparency = 0
            top.BackgroundTransparency = 0
            setScale(1)
            savedCustomHex = {accent = "#9742FF", background = "#0A0811", panel = "#1D172B", text = "#F6F1FF"}
            customAccentBox.Text, customBgBox.Text = savedCustomHex.accent, savedCustomHex.background
            customPanelBox.Text, customTextBox.Text = savedCustomHex.panel, savedCustomHex.text
            applyCustomColors()
            saveHubSettings()
            showPage("Settings")
        end)

        local cleanupRow = settingRow("Close module windows", "Close active module panels without exiting the hub", 62)
        local cleanupButton = settingButton(cleanupRow, "CLOSE ALL", 92)
        cleanupButton.MouseButton1Click:Connect(function()
            for i = #activeModuleCleanups, 1, -1 do
                pcall(activeModuleCleanups[i])
            end
            table.clear(activeModuleCleanups)
        end)

        local exitRow = settingRow("Exit MAKKA HUB", "Clean up the interface and active module connections", 62)
        local exitButton = settingButton(exitRow, "EXIT HUB", 92)
        exitButton.BackgroundColor3 = Color3.fromRGB(145, 48, 65)
        exitButton.MouseButton1Click:Connect(function()
            if confirmExit then
                exitButton.Text = exitButton.Text == "CONFIRM?" and "EXIT HUB" or "CONFIRM?"
                if exitButton.Text == "CONFIRM?" then
                    task.delay(2, function()
                        if exitButton and exitButton.Parent then exitButton.Text = "EXIT HUB" end
                    end)
                    return
                end
            end
            destroyAllMakkaHub()
        end)

    end
end

local tabIcons = {
    ["MakkaGhost"] = "◈",
    ["MakkaSpeed"] = "⚡",
    ["Pakka's Stone"] = "◆",
    ["Auto Farm"] = "♧",
    ["Settings"] = "⚙"
}
for index, tabName in ipairs(pages) do
    local button = Instance.new("TextButton")
    button.Name = tabName .. "Tab"
    button.Size = UDim2.new(1, 0, 0, 43)
    button.BackgroundColor3 = Color3.fromRGB(27, 21, 39)
    button.BorderSizePixel = 0
    button.Text = "   " .. (tabIcons[tabName] or "•") .. "    " .. tabName
    button.TextColor3 = MUTED
    button.Font = Enum.Font.GothamBold
    button.TextSize = 13
    button.TextXAlignment = Enum.TextXAlignment.Left
    button.LayoutOrder = index
    button.Parent = sidebar
    Instance.new("UICorner", button).CornerRadius = UDim.new(0, 8)
    local indicator = Instance.new("Frame")
    indicator.Name = "ActiveIndicator"
    indicator.Size = UDim2.new(0, 3, 0.65, 0)
    indicator.Position = UDim2.new(0, 0, 0.175, 0)
    indicator.BackgroundColor3 = PURPLE
    indicator.BorderSizePixel = 0
    indicator.Visible = false
    indicator.Parent = button
    Instance.new("UICorner", indicator).CornerRadius = UDim.new(1, 0)
    tabButtons[tabName] = button
    button.MouseEnter:Connect(function()
        if animationsEnabled and tabName ~= activeTab then
            introTween(button, 0.12, {BackgroundColor3 = Color3.fromRGB(43, 31, 59)}, Enum.EasingStyle.Quad)
        end
    end)
    button.MouseLeave:Connect(function()
        if animationsEnabled and tabName ~= activeTab then
            introTween(button, 0.14, {BackgroundColor3 = Color3.fromRGB(27, 21, 39)}, Enum.EasingStyle.Quad)
        end
    end)
    button.MouseButton1Click:Connect(function() showPage(tabName) end)
end

-- Sidebar footer.
local footer = Instance.new("TextLabel")
footer.AnchorPoint = Vector2.new(0, 1)
footer.Position = UDim2.new(0, 12, 1, -12)
footer.Size = UDim2.new(1, -24, 0, 20)
footer.BackgroundTransparency = 1
footer.Text = "POWERED BY MAKKA"
footer.TextColor3 = Color3.fromRGB(112, 93, 137)
footer.Font = Enum.Font.GothamBold
footer.TextSize = 9
footer.Parent = sidebar

local hubVisible = true
local function setHubVisible(state)
    hubVisible = state
    if state then
        main.Visible = true
        main.Size = UDim2.fromOffset(780 * uiScaleValue, 490 * uiScaleValue)
        if animationsEnabled then
            introTween(main, 0.22, {Size = UDim2.fromOffset((compactSidebar and 780 or 820) * uiScaleValue, 520 * uiScaleValue)}, Enum.EasingStyle.Back)
        else
            main.Size = UDim2.fromOffset((compactSidebar and 780 or 820) * uiScaleValue, 520 * uiScaleValue)
        end
    else
        main.Visible = false
    end
end
closeHub.MouseButton1Click:Connect(function() setHubVisible(false) end)

table.insert(globalConnections, UserInputService.InputBegan:Connect(function(input, processed)
    if isDestructing then return end
    if waitingForHubBind then
        waitingForHubBind = false
        if input.UserInputType == Enum.UserInputType.Keyboard
            and input.KeyCode ~= Enum.KeyCode.Escape
            and input.KeyCode ~= Enum.KeyCode.Backspace then
            hubToggleKey = input.KeyCode
            saveHubSettings()
        end
        if hubBindButton and hubBindButton.Parent then
            hubBindButton.Text = "CHANGE KEY"
            for _, label in ipairs(hubBindButton.Parent:GetChildren()) do
                if label:IsA("TextLabel") and string.find(label.Text, "Current shortcut:", 1, true) then
                    label.Text = "Current shortcut: " .. hubToggleKey.Name
                end
            end
        end
        return
    end
    if processed then return end
    if keybindsEnabled and input.KeyCode == hubToggleKey then setHubVisible(not hubVisible) end
end))

-- Restore persisted layout values after the controls and pages exist.
if compactSidebar then
    sidebar.Size = UDim2.new(0, 170, 1, -66)
    content.Position = UDim2.fromOffset(190, 86)
    content.Size = UDim2.new(1, -210, 1, -106)
end
main.Size = UDim2.fromOffset((compactSidebar and 780 or 820) * uiScaleValue, 520 * uiScaleValue)
main.BackgroundTransparency = panelTransparency
sidebar.BackgroundTransparency = panelTransparency
top.BackgroundTransparency = panelTransparency
showPage("MakkaGhost")
startBrandAnimation()
saveHubSettings()
introTween(introBg, 0.65, {BackgroundTransparency = 1})
for _, obj in ipairs(introBg:GetDescendants()) do
    if obj:IsA("GuiObject") then
        local props = {}
        if obj:IsA("TextLabel") then props.TextTransparency = 1 end
        if obj:IsA("Frame") then props.BackgroundTransparency = 1 end
        if next(props) then introTween(obj, 0.45, props) end
    end
end
task.wait(0.7)
introGui:Destroy()
introGui = nil

print("MAKKA HUB v1.0 loaded")
