```lua
--[[
    MAKKA HUB - ADDON v1 (LocalScript)
    Dodatek do MAKKA HUB v14. Uruchom PO głównym skrypcie (sam poczeka na _G.MakkaCore i GUI).

    Co robi:
      1) Auto Farm działa w tle (po zminimalizowaniu okna Robloxa):
         - zbiera przez tool:Activate() zamiast samego VirtualInputManager (który wymaga fokusu okna),
         - udaje fokus okna (firesignal, jeśli executor to wspiera),
         - pętle w tle chodzą na Heartbeat (RenderStepped staje się nieaktywny przy minimalizacji).
      2) Efekty wizualne: animowane gradienty, pulsujące obramowania, świecące aktywne moduły,
         animacja wejścia/wyjścia paneli, tryb Rainbow.
      3) Misc -> "Unload": całkowicie wyłącza skrypt (GUI, pętle, połączenia, _G.MakkaCore).

    Publiczne API:
      _G.MakkaAddon.Unload()
      _G.MakkaAddon.SetAnimations(bool)
      _G.MakkaAddon.SetRainbow(bool)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Poprzednia instancja dodatku (ponowne uruchomienie)
local previousAddon = _G.MakkaAddon
if previousAddon and previousAddon.Unload then
	pcall(previousAddon.Unload)
end

local Addon = {}
_G.MakkaAddon = Addon

-- ============ CZEKANIE NA CORE + GUI ============
local Core, gui
do
	local startedAt = os.clock()
	while os.clock() - startedAt < 20 do
		Core = _G.MakkaCore
		gui = playerGui:FindFirstChild("ModuleGui")
		if Core and gui and Core.Farm and Core.Destroy then break end
		task.wait(0.2)
	end
end
if not Core or not gui then
	warn("[MakkaAddon] Nie znaleziono MakkaCore / ModuleGui - dodatek nie zostal uruchomiony")
	if _G.MakkaAddon == Addon then _G.MakkaAddon = nil end
	return
end

-- ============ THEME (taki sam jak w GUI) ============
local Theme = {
	Panel = Color3.fromRGB(18, 18, 26),
	Row = Color3.fromRGB(30, 29, 42),
	Text = Color3.fromRGB(225, 225, 235),
	SubText = Color3.fromRGB(150, 150, 170),
	Off = Color3.fromRGB(70, 70, 90),
	Purple = Color3.fromRGB(168, 85, 247),
	Magenta = Color3.fromRGB(236, 72, 153),
	Danger = Color3.fromRGB(255, 90, 110),
	Font = Enum.Font.GothamMedium,
	FontBold = Enum.Font.GothamBold,
}

-- ============ STAN ============
local unloaded = false
local connections = {}
local windowFocused = true
local animEnabled = true
local rainbow = false
local startFov = workspace.CurrentCamera and workspace.CurrentCamera.FieldOfView or 70

local function connect(signal, callback)
	local c = signal:Connect(callback)
	table.insert(connections, c)
	return c
end

local function create(class, props, parent)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local function corner(parent, r)
	return create("UICorner", { CornerRadius = UDim.new(0, r or 6) }, parent)
end

local function label(parent, text, size, color, font, alignX)
	return create("TextLabel", {
		BackgroundTransparency = 1,
		Text = text,
		TextSize = size or 12,
		TextColor3 = color or Theme.Text,
		Font = font or Theme.Font,
		TextXAlignment = alignX or Enum.TextXAlignment.Left,
	}, parent)
end

local function tween(obj, props, t, style, dir)
	local tw = TweenService:Create(obj, TweenInfo.new(t or 0.15, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

-- =========================================================
-- 1) AUTO FARM W TLE (minimalizacja okna)
-- =========================================================
local function farmActive()
	local ok, state = pcall(Core.Farm.GetState)
	return ok and state and state.enabled and state.corners >= 4
end

-- Udawanie fokusu okna (dziala tylko jesli executor ma firesignal)
local function fakeFocus()
	if firesignal then
		pcall(function() firesignal(UserInputService.WindowFocused) end)
	end
end

connect(UserInputService.WindowFocusReleased, function()
	windowFocused = false
	if farmActive() then
		fakeFocus()
		-- Najlepsze starania: nie pozwol, zeby klatki spadly do minimum w tle
		if setfpscap then pcall(setfpscap, 60) end
	end
end)

connect(UserInputService.WindowFocused, function()
	windowFocused = true
end)

-- Heartbeat dziala takze przy zminimalizowanym oknie (RenderStepped nie)
local farmAcc = 0
connect(RunService.Heartbeat, function(dt)
	if unloaded then return end
	farmAcc += dt
	if farmAcc < 0.1 then return end
	farmAcc = 0
	if not farmActive() then return end

	if not windowFocused then fakeFocus() end

	-- Zbieranie przez Tool:Activate() - nie wymaga fokusu ani myszy
	local char = player.Character
	local tool = char and char:FindFirstChildOfClass("Tool")
	if tool then
		pcall(function() tool:Activate() end)
	end
end)

-- =========================================================
-- 2) EFEKTY WIZUALNE
-- =========================================================
local gradients, rows, strokes = {}, {}, {}
local dirty = true

local function rescan()
	gradients, rows, strokes = {}, {}, {}
	for _, obj in ipairs(gui:GetDescendants()) do
		if obj:IsA("UIGradient") then
			table.insert(gradients, obj)
		elseif obj:IsA("UIStroke") and obj.Parent and obj.Parent.Parent == gui then
			table.insert(strokes, obj)
		elseif obj:IsA("TextButton") and obj.Size.Y.Offset == 26 then
			local dot = obj:FindFirstChildWhichIsA("Frame")
			local g = dot and dot:FindFirstChildOfClass("UIGradient")
			if g then table.insert(rows, { row = obj, grad = g }) end
		end
	end
end

connect(gui.DescendantAdded, function() dirty = true end)

local function accentColors(t)
	if rainbow then
		local h = (t * 0.15) % 1
		return Color3.fromHSV(h, 0.7, 1),
			Color3.fromHSV((h + 0.12) % 1, 0.7, 1),
			Color3.fromHSV((h + 0.24) % 1, 0.7, 1)
	end
	-- fiolet <-> magenta, plynnie
	local s = math.sin(t * 1.2) * 0.5 + 0.5
	local a = 0.70 + 0.07 * s
	local b = 0.88 + 0.08 * (1 - s)
	return Color3.fromHSV(a, 0.72, 1), Color3.fromHSV((a + b) / 2, 0.72, 1), Color3.fromHSV(b, 0.72, 1)
end

local function restoreStaticColors()
	local seq = ColorSequence.new(Theme.Purple, Theme.Magenta)
	for _, g in ipairs(gradients) do
		if g.Parent then g.Color = seq end
	end
	for _, r in ipairs(rows) do
		if r.row.Parent then r.row.BackgroundColor3 = Theme.Row end
	end
	for _, s in ipairs(strokes) do
		if s.Parent and s.Parent.Name ~= "TrainingFOV" then
			s.Color = Theme.Purple
			s.Transparency = 0.7
		end
	end
end

local t0 = os.clock()
local visAcc = 0
connect(RunService.Heartbeat, function(dt)
	if unloaded or not animEnabled or not windowFocused then return end
	visAcc += dt
	if visAcc < 1 / 30 then return end
	visAcc = 0

	if dirty then
		dirty = false
		rescan()
	end

	local t = os.clock() - t0
	local c1, c2, c3 = accentColors(t)
	local seq = ColorSequence.new({
		ColorSequenceKeypoint.new(0, c1),
		ColorSequenceKeypoint.new(0.5, c2),
		ColorSequenceKeypoint.new(1, c3),
	})

	for _, g in ipairs(gradients) do
		if g.Parent and g.Enabled then g.Color = seq end
	end

	-- Aktywne moduly "swieca" zmieniajacym sie kolorem
	local glow = Theme.Row:Lerp(c2, 0.28)
	for _, r in ipairs(rows) do
		if r.row.Parent then
			r.row.BackgroundColor3 = r.grad.Enabled and glow or Theme.Row
		end
	end

	-- Pulsujace obramowania paneli
	local pulse = 0.55 + 0.15 * math.sin(t * 2)
	for _, s in ipairs(strokes) do
		if s.Parent and s.Parent.Name ~= "TrainingFOV" then
			s.Color = c2
			s.Transparency = pulse
		end
	end
end)

-- Animacja wejscia paneli (skala + zanikanie)
local scales = {}
local function introAnimation()
	local order = 0
	for _, obj in ipairs(gui:GetChildren()) do
		if obj:IsA("Frame") and obj.ClipsDescendants then
			order += 1
			local targetTransparency = obj.BackgroundTransparency
			local scale = create("UIScale", { Scale = 0.85 }, obj)
			scales[obj] = { scale = scale, transparency = targetTransparency }
			obj.BackgroundTransparency = 1
			local delay = order * 0.06
			task.delay(delay, function()
				if unloaded or not obj.Parent then return end
				tween(scale, { Scale = 1 }, 0.4, Enum.EasingStyle.Back)
				tween(obj, { BackgroundTransparency = targetTransparency }, 0.4)
			end)
		end
	end
end

local function outroAnimation()
	for obj, info in pairs(scales) do
		if obj.Parent then
			tween(info.scale, { Scale = 0.8 }, 0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			tween(obj, { BackgroundTransparency = 1 }, 0.25)
		end
	end
	task.wait(0.28)
end

-- =========================================================
-- 3) NOWE MODULY W GUI (Visual + Misc)
-- =========================================================
local function findBody(panel)
	for _, c in ipairs(panel:GetChildren()) do
		if c:IsA("Frame") and c.LayoutOrder == 1 then return c end
	end
end

-- Modul-przelacznik w stylu reszty GUI
local function addToggleModule(panelName, text, default, callback)
	local panel = gui:FindFirstChild(panelName)
	local body = panel and findBody(panel)
	if not body then return end

	local container = create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 100,
	}, body)

	local row = create("TextButton", {
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundColor3 = Theme.Row,
		BackgroundTransparency = 0.4,
		Text = "",
		AutoButtonColor = false,
	}, container)

	local dot = create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.new(0, 6, 0, 6),
		BackgroundColor3 = Theme.Off,
		BorderSizePixel = 0,
	}, row)
	corner(dot, 3)
	local dotGrad = create("UIGradient", {
		Color = ColorSequence.new(Theme.Purple, Theme.Magenta),
		Enabled = false,
	}, dot)

	local name = label(row, text, 12, Theme.SubText)
	name.Position = UDim2.new(0, 22, 0, 0)
	name.Size = UDim2.new(1, -30, 1, 0)

	local enabled = false
	local function set(v, silent)
		enabled = v
		dotGrad.Enabled = v
		dot.BackgroundColor3 = v and Color3.new(1, 1, 1) or Theme.Off
		name.TextColor3 = v and Theme.Text or Theme.SubText
		tween(row, { BackgroundTransparency = v and 0.15 or 0.4 })
		if not silent then callback(v) end
	end

	row.MouseButton1Click:Connect(function() set(not enabled) end)
	row.MouseEnter:Connect(function()
		if not enabled then tween(row, { BackgroundTransparency = 0.25 }) end
	end)
	row.MouseLeave:Connect(function()
		if not enabled then tween(row, { BackgroundTransparency = 0.4 }) end
	end)

	if default then set(true, true) end
	dirty = true
	return set
end

-- Przycisk akcji (Unload)
local function addButtonModule(panelName, text, color, callback)
	local panel = gui:FindFirstChild(panelName)
	local body = panel and findBody(panel)
	if not body then return end

	local container = create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 999,
	}, body)

	local row = create("TextButton", {
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundColor3 = Theme.Row,
		BackgroundTransparency = 0.4,
		Text = "",
		AutoButtonColor = false,
	}, container)
	corner(row, 4)
	local stroke = create("UIStroke", { Color = color, Transparency = 0.6, Thickness = 1 }, row)

	local name = label(row, text, 12, color, Theme.FontBold, Enum.TextXAlignment.Center)
	name.Size = UDim2.new(1, 0, 1, 0)

	row.MouseEnter:Connect(function()
		tween(row, { BackgroundColor3 = color:Lerp(Theme.Row, 0.7), BackgroundTransparency = 0.15 })
		tween(stroke, { Transparency = 0.1 })
	end)
	row.MouseLeave:Connect(function()
		tween(row, { BackgroundColor3 = Theme.Row, BackgroundTransparency = 0.4 })
		tween(stroke, { Transparency = 0.6 })
	end)

	-- Potwierdzenie dwuklikiem (zeby nie wylaczyc skryptu przypadkiem)
	local armed = false
	row.MouseButton1Click:Connect(function()
		if not armed then
			armed = true
			name.Text = "Kliknij ponownie!"
			task.delay(2, function()
				if armed and name.Parent then
					armed = false
					name.Text = text
				end
			end)
			return
		end
		callback()
	end)
	return row
end

-- Visual: przelaczniki animacji
local setAnimToggle = addToggleModule("Visual", "UI Animations", true, function(v)
	animEnabled = v
	if not v then restoreStaticColors() end
end)

addToggleModule("Visual", "Rainbow Mode", false, function(v)
	rainbow = v
end)

-- =========================================================
-- 4) UNLOAD
-- =========================================================
local previousDestroy = Core.Destroy

local function unload()
	if unloaded then return end
	unloaded = true

	-- Wylacz funkcje, zanim zniknie Core
	pcall(function() Core.Farm.SetEnabled(false) end)
	pcall(function() Core.Farm.SetTokenEnabled(false) end)
	pcall(function() Core.Ghost.SetFly(false) end)
	pcall(function() Core.Ghost.SetNoClip(false) end)
	pcall(function() Core.Movement.ResetSpeed() end)
	pcall(function() Core.Movement.ResetJumpPower() end)

	local cam = workspace.CurrentCamera
	if cam then pcall(function() cam.FieldOfView = startFov end) end

	-- Rozlacz polaczenia dodatku
	for _, c in ipairs(connections) do
		pcall(function() c:Disconnect() end)
	end
	table.clear(connections)

	-- Wlasciwy Destroy (usuwa GUI, markery, petle i polaczenia Core)
	if previousDestroy then pcall(previousDestroy) end
	if gui and gui.Parent then pcall(function() gui:Destroy() end) end

	if _G.MakkaCore == Core then _G.MakkaCore = nil end
	if _G.MakkaAddon == Addon then _G.MakkaAddon = nil end
end

-- Zewnetrzne wywolanie Core.Destroy() tez sprzata dodatek
Core.Destroy = function()
	unload()
end

addButtonModule("Misc", "Unload", Theme.Danger, function()
	task.spawn(function()
		pcall(outroAnimation)
		unload()
	end)
end)

-- ============ API ============
function Addon.Unload() unload() end
function Addon.SetAnimations(state)
	animEnabled = state == true
	if not animEnabled then restoreStaticColors() end
	if setAnimToggle then setAnimToggle(animEnabled, true) end
end
function Addon.SetRainbow(state) rainbow = state == true end

introAnimation()
print("MAKKA HUB ADDON loaded")
```
