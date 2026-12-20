```lua
--[[
    MAKKA HUB v14 (poprawione przeciaganie kolumn)
    Funkcje CORE + nowy interfejs kolumnowy.
    Roblox LocalScript / klient.

    Publiczne API:
      _G.MakkaCore.Ghost.SetFly(true/false)
      _G.MakkaCore.Ghost.SetNoClip(true/false)
      _G.MakkaCore.Ghost.SetFlySpeed(number)
      _G.MakkaCore.Movement.SetSpeed(number) / ResetSpeed()
      _G.MakkaCore.Movement.SetJumpPower(number) / ResetJumpPower()
      _G.MakkaCore.Homes.Add(name), Teleport(name), Delete(name), List()
      _G.MakkaCore.Farm.AddCorner(), ClearCorners(), SetEnabled(bool)
      _G.MakkaCore.Farm.SetPattern(name), SetSpacing(number)
      _G.MakkaCore.Farm.SetTokenEnabled(bool), SetTokenMode("Teleport"|"Chodzenie")
      _G.MakkaCore.Farm.SetTokenInterval(number), SetTokenWalkSpeed(number)
      _G.MakkaCore.Farm.SetAutoSell(bool)
      _G.MakkaCore.Destroy()

    Interfejs: Combat, Movement, Player, Visual, Misc, World.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local VirtualUser = game:GetService("VirtualUser")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Players = game:GetService("Players")
local player = Players.LocalPlayer

local WHITELIST = {
    [1784397180] = true, --mój
    --[2212498430] = true, --epstein
    [872776569] = true, --kajzerka
    [3076543773]= true,--narciox
}

if not WHITELIST[player.UserId] then
    player:Kick("you are not whitelisted")
    return
end

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local old = _G.MakkaCore
if old and old.Destroy then
    pcall(old.Destroy)
end

local Core = {}
_G.MakkaCore = Core

local alive = true
local guiDragActive = false -- true, gdy uzytkownik przeciaga kolumne GUI (farma nie wysyla wtedy sztucznych klikniec)
local virtualMouseDown = false
local connections = {}
local cleanupTasks = {}
local function connect(signal, callback)
    local c = signal:Connect(callback)
    table.insert(connections, c)
    return c
end

-- Powiadomienia o zmianie stanu modulow (np. po uzyciu skrotu klawiszowego)
local moduleStateListeners = {}
local function notifyModuleState(panelName, moduleName, enabled)
    for _, fn in ipairs(moduleStateListeners) do
        pcall(fn, panelName, moduleName, enabled)
    end
end

local function characterParts()
    local char = player.Character
    if not char then return end
    return char, char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("HumanoidRootPart")
end

local function pivotCharacter(cf)
    local char, hum, root = characterParts()
    if not char or not root or typeof(cf) ~= "CFrame" then return false end
    if hum then
        hum.Sit = false
        hum.PlatformStand = false
    end
    local ok = pcall(function()
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
        char:PivotTo(cf)
    end)
    if not ok then
        ok = pcall(function()
            root.CFrame = cf
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
        end)
    end
    return ok
end

-- Anti-idle zachowany z oryginalnego skryptu.
connect(player.Idled, function()
    if not alive then return end
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new())
    end)
end)

-- =========================================================
-- GHOST: FLY + NOCLIP
-- =========================================================
Core.Ghost = {}
do
    local flying, noclip = false, false
    local flySpeed = 60
    local velocity, gyro
    local savedCollision = {}

    local function stopFly()
        flying = false
        local _, hum = characterParts()
        if hum then hum.PlatformStand = false end
        if velocity then velocity:Destroy(); velocity = nil end
        if gyro then gyro:Destroy(); gyro = nil end
    end

    local function setFly(state)
        if not alive then return end
        if not state then
            local was = flying
            stopFly()
            if was then notifyModuleState("Movement", "Fly", false) end
            return
        end
        if flying then return end
        local _, hum, root = characterParts()
        if not hum or not root then return end
        flying = true
        hum.PlatformStand = true
        velocity = Instance.new("BodyVelocity")
        velocity.MaxForce = Vector3.new(9e9, 9e9, 9e9)
        velocity.Velocity = Vector3.zero
        velocity.Parent = root
        gyro = Instance.new("BodyGyro")
        gyro.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
        gyro.P = 9000
        gyro.CFrame = root.CFrame
        gyro.Parent = root
        notifyModuleState("Movement", "Fly", true)
    end

    local function restoreCollision()
        noclip = false
        for part, original in pairs(savedCollision) do
            if part and part.Parent then
                pcall(function() part.CanCollide = original end)
            end
        end
        table.clear(savedCollision)
    end

    local function setNoClip(state)
        local newState = state == true
        local changed = newState ~= noclip
        noclip = newState
        if not noclip then restoreCollision() end
        if changed then notifyModuleState("Movement", "NoClip", noclip) end
    end

    function Core.Ghost.SetFly(state) setFly(state == true) end
    function Core.Ghost.ToggleFly() setFly(not flying) end
    function Core.Ghost.SetNoClip(state) setNoClip(state == true) end
    function Core.Ghost.ToggleNoClip() setNoClip(not noclip) end
    function Core.Ghost.SetFlySpeed(value)
        local n = tonumber(value)
        if n then flySpeed = math.clamp(n, 1, 1000) end
        return flySpeed
    end
    function Core.Ghost.GetState()
        return {flying = flying, noclip = noclip, flySpeed = flySpeed}
    end
    table.insert(cleanupTasks, function()
        stopFly()
        restoreCollision()
    end)

    connect(RunService.Stepped, function()
        if not alive or not noclip then return end
        local char = player.Character
        if not char then return end
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then
                if savedCollision[part] == nil then
                    savedCollision[part] = part.CanCollide
                end
                part.CanCollide = false
            end
        end
    end)

    connect(RunService.RenderStepped, function()
        if not alive or not flying or not velocity or not gyro then return end
        local camera = workspace.CurrentCamera
        if not camera then return end
        local direction = Vector3.zero
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then direction += camera.CFrame.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then direction -= camera.CFrame.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then direction += camera.CFrame.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then direction -= camera.CFrame.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) then direction += Vector3.yAxis end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then direction -= Vector3.yAxis end
        velocity.Velocity = direction.Magnitude > 0 and direction.Unit * flySpeed or Vector3.zero
        gyro.CFrame = camera.CFrame
    end)
end

-- =========================================================
-- MOVEMENT: WALKSPEED + JUMPPOWER
-- =========================================================
Core.Movement = {}
do
    local speedEnabled = false
    local customSpeed = 50
    local defaultSpeed = 16
    local jumpEnabled = false
    local customJump = 50
    local defaultJump = 50

    local function applyMovement()
        local _, hum = characterParts()
        if not hum then return end
        hum.WalkSpeed = speedEnabled and customSpeed or defaultSpeed
        if hum.UseJumpPower then
            hum.JumpPower = jumpEnabled and customJump or defaultJump
        else
            hum.JumpHeight = jumpEnabled and customJump or 7.2
        end
    end

    function Core.Movement.SetSpeed(value)
        local n = tonumber(value)
        if n then customSpeed = math.clamp(n, 1, 500) end
        local changed = not speedEnabled
        speedEnabled = true
        applyMovement()
        if changed then notifyModuleState("Movement", "WalkSpeed", true) end
        return customSpeed
    end
    function Core.Movement.ResetSpeed()
        local changed = speedEnabled
        speedEnabled = false
        applyMovement()
        if changed then notifyModuleState("Movement", "WalkSpeed", false) end
    end
    function Core.Movement.SetJumpPower(value)
        local n = tonumber(value)
        if n then customJump = math.clamp(n, 1, 500) end
        local changed = not jumpEnabled
        jumpEnabled = true
        applyMovement()
        if changed then notifyModuleState("Movement", "Jump Power", true) end
        return customJump
    end
    function Core.Movement.ResetJumpPower()
        local changed = jumpEnabled
        jumpEnabled = false
        applyMovement()
        if changed then notifyModuleState("Movement", "Jump Power", false) end
    end
    function Core.Movement.GetState()
        return {speedEnabled = speedEnabled, speed = customSpeed,
                jumpEnabled = jumpEnabled, jump = customJump}
    end
    connect(player.CharacterAdded, function()
        task.wait(0.25)
        if alive then applyMovement() end
    end)
    table.insert(cleanupTasks, function()
        speedEnabled, jumpEnabled = false, false
        applyMovement()
    end)
end

-- =========================================================
-- PAKKA'S STONE: ZAPISANE POZYCJE / TELEPORTY
-- =========================================================
Core.Homes = {}
do
    local SAVE_FILE = "PakkasStone_Data_v2.json"
    local SAVE_ATTR = "PakkasStone_BackupData_v2"
    local savedState = {rootHomes = {}, folders = {}}
    local function allHomeRecords()
        local result = {}
        for _, entry in ipairs(savedState.rootHomes) do table.insert(result, entry) end
        for _, folder in ipairs(savedState.folders) do
            if type(folder.homes) == "table" then
                for _, entry in ipairs(folder.homes) do table.insert(result, entry) end
            end
        end
        return result
    end
    local function encodePosition(cf)
        return {cf:GetComponents()}
    end
    local function decodePosition(data)
        if type(data) == "table" and #data >= 12 then
            return CFrame.new(table.unpack(data))
        end
    end
    local function save()
        local ok, json = pcall(function()
            return HttpService:JSONEncode(savedState)
        end)
        if not ok then return false end
        pcall(function() player:SetAttribute(SAVE_ATTR, json) end)
        if writefile then pcall(function() writefile(SAVE_FILE, json) end) end
        return true
    end
    local function load()
        local raw
        if isfile and readfile then
            local ok, exists = pcall(function() return isfile(SAVE_FILE) end)
            if ok and exists then pcall(function() raw = readfile(SAVE_FILE) end) end
        end
        if not raw then raw = player:GetAttribute(SAVE_ATTR) end
        if type(raw) == "string" and raw ~= "" then
            local ok, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
            if ok and type(decoded) == "table" then
                savedState.rootHomes = type(decoded.rootHomes) == "table" and decoded.rootHomes or {}
                savedState.folders = type(decoded.folders) == "table" and decoded.folders or {}
            end
        end
    end
    load()

    function Core.Homes.Add(name)
        local _, _, root = characterParts()
        if not root then return false end
        local entry = {
            id = HttpService:GenerateGUID(false),
            name = tostring(name or ("Home " .. (#allHomeRecords() + 1))),
            cf = encodePosition(root.CFrame),
        }
        table.insert(savedState.rootHomes, entry)
        save()
        return entry.id
    end
    function Core.Homes.Teleport(nameOrId)
        for _, entry in ipairs(allHomeRecords()) do
            if entry.id == nameOrId or entry.name == nameOrId then
                local cf = decodePosition(entry.cf)
                return cf and pivotCharacter(cf) or false
            end
        end
        return false
    end
    function Core.Homes.Delete(nameOrId)
        for _, list in ipairs({savedState.rootHomes}) do
            for i, entry in ipairs(list) do
                if entry.id == nameOrId or entry.name == nameOrId then
                    table.remove(list, i)
                    save()
                    return true
                end
            end
        end
        for _, folder in ipairs(savedState.folders) do
            if type(folder.homes) == "table" then
                for i, entry in ipairs(folder.homes) do
                    if entry.id == nameOrId or entry.name == nameOrId then
                        table.remove(folder.homes, i)
                        save()
                        return true
                    end
                end
            end
        end
        return false
    end
    function Core.Homes.List()
        local result = {}
        for i, entry in ipairs(allHomeRecords()) do
            result[i] = {id = entry.id, name = entry.name}
        end
        return result
    end
    function Core.Homes.Save() return save() end
end

-- =========================================================
-- AUTO FARM + AUTO TOKEN
-- =========================================================
Core.Farm = {}
do
    local farmEnabled = false
    local tokenEnabled = false
    local autoSellEnabled = true
    local selling = false
    local tokenMode = "Teleport"
    local tokenInterval = 0.10
    local tokenWalkSpeed = 24
    local spacing = 4
    local pattern = "Spirala"
    local corners = {}
    local spawnedTokens = {}
    local holdingMouse = false
    local lastFarmCFrame
    local cachedHiveCF, cachedHiveName
    local eventsFolder = ReplicatedStorage:FindFirstChild("Events")
    local collectibleEvent = eventsFolder and eventsFolder:FindFirstChild("CollectibleEvent")

    local patterns = {"Spirala", "Na krzyz", "Dookola", "Zygzak", "Siatka", "Losowo"}

    local function sendMouse(state)
        local camera = workspace.CurrentCamera
        local center = camera and camera.ViewportSize / 2 or Vector2.new(400, 300)
        pcall(function()
            VirtualInputManager:SendMouseButtonEvent(center.X, center.Y, 0, state, game, 1)
        end)
    end

    local function setHoldMouse(state, force)
        if holdingMouse == state and not force then return end
        holdingMouse = state
        -- Sztuczne puszczenie przycisku tylko jesli wczesniej cos wcisnelismy;
        -- inaczej co 0.25 s wysylalo to zdarzenie myszy na srodek ekranu i psulo przeciaganie GUI.
        if not state and not virtualMouseDown then return end
        -- Podczas przeciagania kolumny nie wysylamy nic (po puszczeniu petla farmy sama odtworzy stan).
        if guiDragActive then return end
        sendMouse(state)
        virtualMouseDown = state
    end

    local function addCorner()
        local _, _, root = characterParts()
        if not root then return false end
        if #corners >= 4 then table.clear(corners) end
        table.insert(corners, root.Position)
        return #corners
    end

    local function clearCorners()
        table.clear(corners)
        selling = false
        lastFarmCFrame = nil
    end

    local function insideZone(pos)
        if #corners < 4 or typeof(pos) ~= "Vector3" then return false end
        local minX, maxX = math.huge, -math.huge
        local minY, maxY = math.huge, -math.huge
        local minZ, maxZ = math.huge, -math.huge
        for _, c in ipairs(corners) do
            minX, maxX = math.min(minX, c.X), math.max(maxX, c.X)
            minY, maxY = math.min(minY, c.Y), math.max(maxY, c.Y)
            minZ, maxZ = math.min(minZ, c.Z), math.max(maxZ, c.Z)
        end
        return pos.X >= minX - 4 and pos.X <= maxX + 4
            and pos.Z >= minZ - 4 and pos.Z <= maxZ + 4
            and pos.Y >= minY - 30 and pos.Y <= maxY + 30
    end

    local function zoneBounds()
        local sum = Vector3.zero
        local minX, maxX = math.huge, -math.huge
        local minZ, maxZ = math.huge, -math.huge
        for _, c in ipairs(corners) do
            sum += c
            minX, maxX = math.min(minX, c.X), math.max(maxX, c.X)
            minZ, maxZ = math.min(minZ, c.Z), math.max(maxZ, c.Z)
        end
        local center = sum / #corners
        local radius = math.max(
            (Vector2.new(minX, minZ) - Vector2.new(center.X, center.Z)).Magnitude,
            (Vector2.new(maxX, minZ) - Vector2.new(center.X, center.Z)).Magnitude,
            (Vector2.new(minX, maxZ) - Vector2.new(center.X, center.Z)).Magnitude,
            (Vector2.new(maxX, maxZ) - Vector2.new(center.X, center.Z)).Magnitude
        )
        return center, minX, maxX, minZ, maxZ, radius
    end

    local function buildWaypoints(mode)
        if #corners < 4 then return {} end
        local center, minX, maxX, minZ, maxZ, radius = zoneBounds()
        local step = math.max(2, spacing)
        local points = {}
        if mode == "Losowo" then
            local count = math.clamp(math.floor((maxX-minX)*(maxZ-minZ)/math.max(8, step*step*2)), 12, 80)
            local attempts = 0
            while #points < count and attempts < count * 4 do
                attempts += 1
                local p = Vector3.new(minX + math.random()*(maxX-minX), center.Y,
                                      minZ + math.random()*(maxZ-minZ))
                if insideZone(p) then table.insert(points, p) end
            end
        elseif mode == "Spirala" then
            local angle, r = 0, step
            while r <= math.max(step*2, radius) do
                local p = Vector3.new(center.X+math.cos(angle)*r, center.Y,
                                      center.Z+math.sin(angle)*r)
                if insideZone(p) then table.insert(points, p) end
                angle += 0.65
                r += step*0.25
            end
        elseif mode == "Na krzyz" then
            local n = math.max(2, math.floor(radius/step))
            for i = 0, n do
                local t = i/n
                local a = corners[1]:Lerp(corners[3], t)
                local b = corners[2]:Lerp(corners[4], t)
                if insideZone(a) then table.insert(points, a) end
                if insideZone(b) then table.insert(points, b) end
            end
            for x = minX, maxX, step do
                local p = Vector3.new(x, center.Y, center.Z)
                if insideZone(p) then table.insert(points, p) end
            end
        elseif mode == "Dookola" then
            for i = 1, 4 do
                local a, b = corners[i], corners[(i % 4)+1]
                local distance = (Vector2.new(a.X,a.Z)-Vector2.new(b.X,b.Z)).Magnitude
                local segments = math.max(1, math.floor(distance/step))
                for j = 0, segments do
                    local p = a:Lerp(b, j/segments)
                    if insideZone(p) then table.insert(points, p) end
                end
            end
        elseif mode == "Zygzak" then
            local row = 0
            for z = minZ, maxZ, step do
                row += 1
                if row % 2 == 1 then
                    for x = minX, maxX, step do
                        local p = Vector3.new(x, center.Y, z)
                        if insideZone(p) then table.insert(points, p) end
                    end
                else
                    for x = maxX, minX, -step do
                        local p = Vector3.new(x, center.Y, z)
                        if insideZone(p) then table.insert(points, p) end
                    end
                end
            end
        elseif mode == "Siatka" then
            for x = minX, maxX, step do
                for z = minZ, maxZ, step do
                    local p = Vector3.new(x, center.Y, z)
                    if insideZone(p) then table.insert(points, p) end
                end
            end
        end
        if #points == 0 then table.insert(points, center) end
        return points
    end

    local function walkTo(pos, timeout)
        local _, hum, root = characterParts()
        if not hum or not root or not farmEnabled or selling then return false end
        local destination = Vector3.new(pos.X, root.Position.Y, pos.Z)
        hum:MoveTo(destination)
        local deadline = os.clock() + (timeout or 2.2)
        while alive and farmEnabled and not selling and os.clock() < deadline do
            local _, _, currentRoot = characterParts()
            if not currentRoot then return false end
            local dist = (Vector2.new(currentRoot.Position.X,currentRoot.Position.Z)
                        - Vector2.new(destination.X,destination.Z)).Magnitude
            if dist <= 2.5 then return true end
            task.wait(0.08)
        end
        return true
    end

    local function findOwnHive(force)
        if not force and cachedHiveCF then return cachedHiveCF, cachedHiveName end
        local bestCF, bestName
        local function ownerMatches(value)
            if value == nil then return false end
            if typeof(value) == "Instance" then
                if value:IsA("Player") then return value == player end
                return value.Name == player.Name
            end
            return tostring(value) == player.Name or tostring(value) == tostring(player.UserId)
        end
        local function getHiveCF(hive)
            local spawn = hive:FindFirstChild("SpawnPos")
            if spawn and spawn:IsA("CFrameValue") then return spawn.Value end
            if spawn and spawn:IsA("Vector3Value") then return CFrame.new(spawn.Value + Vector3.new(0,3,0)) end
            local attr = hive:GetAttribute("SpawnPos")
            if typeof(attr) == "CFrame" then return attr end
            if typeof(attr) == "Vector3" then return CFrame.new(attr + Vector3.new(0,3,0)) end
            local platform = hive:FindFirstChild("Platform", true)
            if platform and platform:IsA("BasePart") then return platform.CFrame + Vector3.new(0,3,0) end
            if hive:IsA("Model") then
                local ok, cf = pcall(function() return hive:GetPivot() end)
                if ok then return cf + Vector3.new(0,3,0) end
            end
            local part = hive:FindFirstChildWhichIsA("BasePart", true)
            return part and part.CFrame + Vector3.new(0,3,0) or nil
        end
        local hives = workspace:FindFirstChild("Honeycombs")
        if hives then
            for _, hive in ipairs(hives:GetChildren()) do
                local owner = hive:FindFirstChild("Owner")
                local value = owner and (owner:IsA("ValueBase") and owner.Value or owner:IsA("TextLabel") and owner.Text)
                    or hive:GetAttribute("Owner")
                if ownerMatches(value) then
                    bestCF = getHiveCF(hive)
                    bestName = hive.Name
                    if bestCF then break end
                end
            end
        end
        if not bestCF then
            local platforms = workspace:FindFirstChild("HivePlatforms")
            if platforms then
                for _, obj in ipairs(platforms:GetDescendants()) do
                    if (obj:IsA("TextLabel") or obj:IsA("TextBox")) and obj.Text == player.Name then
                        local candidate = obj.Parent and obj.Parent.Parent
                        if candidate and candidate:IsA("BasePart") then
                            bestCF, bestName = candidate.CFrame + Vector3.new(0,3,0), candidate.Name
                            break
                        end
                    end
                end
            end
        end
        cachedHiveCF, cachedHiveName = bestCF, bestName
        return bestCF, bestName
    end

    local function parseNumber(value)
        local suffixes = {k=1e3,m=1e6,b=1e9,t=1e12,qa=1e15,qi=1e18}
        if not value then return nil end
        local clean = tostring(value):lower():gsub("%s+","")
        local digits, suffix = clean:match("^([%d%.,]+)(%a*)$")
        if not digits then return nil end
        if suffix == "" then digits = digits:gsub("[%.%,]","") else digits = digits:gsub(",",".") end
        local n = tonumber(digits)
        return n and n * (suffixes[suffix] or 1)
    end

    local function backpackState()
        local bestCurrent, bestMax, bestText, bestRatio
        for _, obj in ipairs(playerGui:GetDescendants()) do
            if (obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox")) and obj.Visible then
                local a,b = obj.Text:match("([%d%.,]+%s*%a*)%s*/%s*([%d%.,]+%s*%a*)")
                local current, maximum = parseNumber(a), parseNumber(b)
                if current and maximum and maximum > 0 and current >= 0 and current <= maximum then
                    local ratio = current/maximum
                    if not bestMax or maximum > bestMax or (maximum == bestMax and ratio > bestRatio) then
                        bestCurrent,bestMax,bestText,bestRatio = current,maximum,obj.Text,ratio
                    end
                end
            end
        end
        return bestCurrent ~= nil and bestCurrent >= bestMax, bestCurrent, bestMax, bestText
    end

    local function sellInteract()
        local _, _, root = characterParts()
        if not root then return end
        local events = ReplicatedStorage:FindFirstChild("Events")
        local command = events and events:FindFirstChild("PlayerActivesCommand")
        if command and command:IsA("RemoteEvent") then
            pcall(function() command:FireServer({Name = "ToggleHoneyMaking"}) end)
        end
        for _, prompt in ipairs(workspace:GetDescendants()) do
            if prompt:IsA("ProximityPrompt") and prompt.Enabled then
                local parent = prompt.Parent
                local part = parent:IsA("BasePart") and parent or parent:FindFirstChildWhichIsA("BasePart")
                if part and (part.Position-root.Position).Magnitude <= 25 then
                    task.spawn(function()
                        pcall(function()
                            prompt:InputHoldBegin()
                            task.wait((prompt.HoldDuration or 0)+0.1)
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

    local function findTokens()
        local found = {}
        if #corners < 4 then return found end
        local _, _, root = characterParts()
        if not root then return found end
        local now = os.clock()
        for key, token in pairs(spawnedTokens) do
            if token.expires <= now then
                spawnedTokens[key] = nil
            elseif insideZone(token.position) then
                table.insert(found, {
                    key = key, position = token.position, id = token.id,
                    distance = (root.Position-token.position).Magnitude
                })
            end
        end
        table.sort(found, function(a,b) return a.distance < b.distance end)
        return found
    end

    local function collectToken(token)
        if not tokenEnabled or selling or not token then return end
        local _, hum, root = characterParts()
        if not hum or not root or not insideZone(token.position) then return end
        if tokenMode == "Teleport" then
            local returnCF = root.CFrame
            if pivotCharacter(CFrame.new(token.position + Vector3.new(0,3,0))) then
                task.wait(tokenInterval)
                if alive then pivotCharacter(returnCF) end
            end
        else
            local oldSpeed = hum.WalkSpeed
            hum.WalkSpeed = tokenWalkSpeed
            hum:MoveTo(Vector3.new(token.position.X,root.Position.Y,token.position.Z))
            local timeout = math.clamp((token.position-root.Position).Magnitude/math.max(tokenWalkSpeed,1)+2,2,20)
            local deadline = os.clock()+timeout
            while alive and tokenEnabled and os.clock()<deadline do
                local _,_,r = characterParts()
                if not r or (Vector2.new(r.Position.X,r.Position.Z)-Vector2.new(token.position.X,token.position.Z)).Magnitude <= 3 then break end
                task.wait(0.05)
            end
            if hum.Parent then hum.WalkSpeed = oldSpeed end
        end
        spawnedTokens[token.key] = nil
    end

    if collectibleEvent and collectibleEvent:IsA("RemoteEvent") then
        connect(collectibleEvent.OnClientEvent, function(action, data)
            if action ~= "Spawn" or type(data) ~= "table" or typeof(data.Pos) ~= "Vector3" then return end
            local key = tostring(data.ID or "") .. ":" ..
                string.format("%.2f:%.2f:%.2f", data.Pos.X,data.Pos.Y,data.Pos.Z)
            spawnedTokens[key] = {
                position = data.Pos, id = data.ID,
                expires = os.clock() + math.max(tonumber(data.Dur) or 8, 1)
            }
        end)
    end

    function Core.Farm.AddCorner() return addCorner() end
    function Core.Farm.ClearCorners() clearCorners() end
    function Core.Farm.GetCorners() return table.clone(corners) end
    function Core.Farm.SetEnabled(state)
        local newState = state == true
        local changed = newState ~= farmEnabled
        farmEnabled = newState
        if farmEnabled then
            selling = false
            local _,_,root = characterParts()
            if root then lastFarmCFrame = root.CFrame end
            if corners[1] then pivotCharacter(CFrame.new(corners[1] + Vector3.new(0,2.5,0))) end
        else
            setHoldMouse(false, true)
            selling = false
        end
        if changed then notifyModuleState("Player", "Auto Farm", farmEnabled) end
    end
    function Core.Farm.SetPattern(name)
        if table.find(patterns,name) then pattern = name end
        return pattern
    end
    function Core.Farm.SetSpacing(value)
        local n = tonumber(value)
        if n then spacing = math.clamp(n,1,50) end
        return spacing
    end
    function Core.Farm.SetTokenEnabled(state)
        local newState = state == true
        local changed = newState ~= tokenEnabled
        tokenEnabled = newState
        if changed then notifyModuleState("Player", "Auto Token", tokenEnabled) end
    end
    function Core.Farm.SetTokenMode(mode)
        if mode == "Teleport" or mode == "Chodzenie" then tokenMode = mode end
        return tokenMode
    end
    function Core.Farm.SetTokenInterval(value)
        local n = tonumber(value)
        if n then tokenInterval = math.clamp(n,0.03,5) end
        return tokenInterval
    end
    function Core.Farm.SetTokenWalkSpeed(value)
        local n = tonumber(value)
        if n then tokenWalkSpeed = math.clamp(n,4,100) end
        return tokenWalkSpeed
    end
    function Core.Farm.SetAutoSell(state)
        local newState = state == true
        local changed = newState ~= autoSellEnabled
        autoSellEnabled = newState
        if changed then notifyModuleState("Player", "Auto Sell", autoSellEnabled) end
    end
    function Core.Farm.GetState()
        return {enabled=farmEnabled, tokenEnabled=tokenEnabled, autoSell=autoSellEnabled,
                tokenMode=tokenMode, pattern=pattern, spacing=spacing, corners=#corners}
    end

    task.spawn(function()
        while alive do
            if farmEnabled and not selling then
                -- No route until four corners are recorded. Always yield to avoid a busy loop.
                if #corners >= 4 then
                    setHoldMouse(true, true)
                    local waypoints = buildWaypoints(pattern)
                    for _, point in ipairs(waypoints) do
                        if not alive or not farmEnabled or selling then break end
                        walkTo(point, 2.2)
                        task.wait(0.12)
                    end
                    task.wait(0.15)
                else
                    setHoldMouse(false, true)
                    task.wait(0.25)
                end
            else
                setHoldMouse(false, true)
                task.wait(0.25)
            end
        end
    end)

    task.spawn(function()
        while alive do
            if (not farmEnabled or #corners < 4 or selling) and holdingMouse then
                setHoldMouse(false, true)
            end
            task.wait(0.25)
        end
    end)

    -- Podtrzymanie LMB: gdy okno gry traci fokus, ponownie wysylamy wcisniecie przycisku,
    -- zeby LMB byl trzymany nawet gdy gracz nie jest w oknie gry.
    task.spawn(function()
        while alive do
            if farmEnabled and #corners >= 4 and not selling and holdingMouse and not guiDragActive then
                local focused = true
                pcall(function() focused = UserInputService:GetFocusedTextBox() == nil end)
                local windowFocused = true
                pcall(function() windowFocused = UserInputService.WindowFocused ~= false end)
                if not windowFocused or not virtualMouseDown then
                    sendMouse(true)
                    virtualMouseDown = true
                end
            end
            task.wait(0.2)
        end
    end)

    connect(UserInputService.WindowFocusReleased, function()
        if alive and farmEnabled and holdingMouse and not selling then
            task.defer(function()
                if alive and farmEnabled and holdingMouse and not guiDragActive then
                    sendMouse(true)
                    virtualMouseDown = true
                end
            end)
        end
    end)
    connect(UserInputService.WindowFocused, function()
        if alive and farmEnabled and holdingMouse and not selling and not guiDragActive then
            sendMouse(true)
            virtualMouseDown = true
        end
    end)

    task.spawn(function()
        while alive do
            if tokenEnabled and not selling then
                local tokens = findTokens()
                if tokens[1] then collectToken(tokens[1]) end
                task.wait(tokenInterval)
            else
                task.wait(0.35)
            end
        end
    end)

    task.spawn(function()
        local fullReadings = 0
        while alive do
            local full,current,maximum = backpackState()
            if full then fullReadings = math.min(fullReadings+1,5) else fullReadings = 0 end
            if current and maximum then
                if selling and current <= 0 then
                    task.wait(5)
                    local returnCF
                    if #corners >= 4 then
                        local minX,maxX,minY,maxY,minZ,maxZ = math.huge,-math.huge,math.huge,-math.huge,math.huge,-math.huge
                        for _,c in ipairs(corners) do
                            minX,maxX = math.min(minX,c.X),math.max(maxX,c.X)
                            minY,maxY = math.min(minY,c.Y),math.max(maxY,c.Y)
                            minZ,maxZ = math.min(minZ,c.Z),math.max(maxZ,c.Z)
                        end
                        returnCF = CFrame.new((minX+maxX)/2,(minY+maxY)/2+2.5,(minZ+maxZ)/2)
                    else
                        returnCF = lastFarmCFrame
                    end
                    if returnCF then pivotCharacter(returnCF) end
                    selling = false
                    fullReadings = 0
                elseif not selling and full and fullReadings >= 5 and farmEnabled and autoSellEnabled then
                    local hiveCF = findOwnHive(true)
                    if hiveCF then
                        local _,_,root = characterParts()
                        if root then lastFarmCFrame = root.CFrame end
                        selling = true
                        fullReadings = 0
                        setHoldMouse(false,true)
                        pivotCharacter(hiveCF + Vector3.new(0,2.5,0))
                        task.wait(0.3)
                        sellInteract()
                    else
                        fullReadings = 0
                    end
                end
            end
            task.wait(0.15)
        end
    end)

    table.insert(cleanupTasks, function()
        farmEnabled, tokenEnabled, selling = false, false, false
        setHoldMouse(false, true)
        clearCorners()
        table.clear(spawnedTokens)
    end)
end

-- Wygodne klawisze jak w oryginale.
connect(UserInputService.InputBegan, function(input, processed)
    if processed or not alive then return end
    if input.KeyCode == Enum.KeyCode.F then Core.Ghost.ToggleFly() end
    if input.KeyCode == Enum.KeyCode.N then Core.Ghost.ToggleNoClip() end
    if input.KeyCode == Enum.KeyCode.G then
        local state = Core.Movement.GetState()
        if state.speedEnabled then Core.Movement.ResetSpeed()
        else Core.Movement.SetSpeed(50) end
    end
    if input.KeyCode == Enum.KeyCode.P then
        local state = Core.Farm.GetState()
        Core.Farm.SetEnabled(not state.enabled)
    end
    if input.KeyCode == Enum.KeyCode.T then
        local state = Core.Farm.GetState()
        Core.Farm.SetTokenEnabled(not state.tokenEnabled)
    end
end)

function Core.Destroy()
    if not alive then return end
    alive = false
    for i = #cleanupTasks, 1, -1 do
        pcall(cleanupTasks[i])
    end
    table.clear(cleanupTasks)
    for _, connection in ipairs(connections) do
        pcall(function() connection:Disconnect() end)
    end
    table.clear(connections)
    table.clear(moduleStateListeners)
    local _, hum = characterParts()
    if hum then
        hum.PlatformStand = false
        hum.WalkSpeed = 16
    end
    if _G.MakkaCore == Core then _G.MakkaCore = nil end
end

print("MAKKA HUB CORE loaded")



-- MAKKA HUB v14 • new module-column interface
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")

-- ============ THEME ============
local Theme = {
	Panel = Color3.fromRGB(18, 18, 26),
	Header = Color3.fromRGB(26, 24, 38),
	Row = Color3.fromRGB(30, 29, 42),
	Setting = Color3.fromRGB(22, 21, 32),
	Text = Color3.fromRGB(225, 225, 235),
	SubText = Color3.fromRGB(150, 150, 170),
	Off = Color3.fromRGB(70, 70, 90),
	Purple = Color3.fromRGB(168, 85, 247),
	Magenta = Color3.fromRGB(236, 72, 153),
	Green = Color3.fromRGB(74, 222, 128),
	Font = Enum.Font.GothamMedium,
	FontBold = Enum.Font.GothamBold,
}

-- ============ CONFIG (placeholder modules) ============

local fovCircle
local markerFolder
local markerSize = 1.6
local markerShape = "Kula"
local markerColor = Color3.fromRGB(67, 174, 255)
local defaultCameraFov = workspace.CurrentCamera and workspace.CurrentCamera.FieldOfView or 70

-- Stan efektow wizualnych
local fx = {
    fullbright = false,
    saturation = 0.3,
    bloom = false,
    bloomIntensity = 1,
    blur = false,
    blurSize = 12,
    sunrays = false,
    crosshair = false,
    crosshairSize = 10,
    trail = false,
    aura = false,
    espEnabled = false,
    rainbowUI = false,
    vignette = false,
}
local fxObjects = {}
local savedLighting = {
    Brightness = Lighting.Brightness,
    ClockTime = Lighting.ClockTime,
    Ambient = Lighting.Ambient,
    OutdoorAmbient = Lighting.OutdoorAmbient,
    GlobalShadows = Lighting.GlobalShadows,
    FogEnd = Lighting.FogEnd,
}

local Config = {
    { name = "Combat", icon = "⚔", modules = {
        { name = "FOV Circle", settings = {
            { type = "slider", name = "Radius", min = 40, max = 300, default = 120 },
        }},
        { name = "Camera FOV", settings = {
            { type = "slider", name = "Field Of View", min = 50, max = 120, default = defaultCameraFov },
        }},
        { name = "Crosshair", settings = {
            { type = "slider", name = "Crosshair Size", min = 4, max = 40, default = 10 },
        }},
    }},
    { name = "Movement", icon = "➤", modules = {
        { name = "Fly", settings = {
            { type = "slider", name = "Fly Speed", min = 10, max = 150, default = 60 },
        }},
        { name = "NoClip", settings = {} },
        { name = "WalkSpeed", settings = {
            { type = "slider", name = "Speed", min = 16, max = 100, default = 50 },
            { type = "button", name = "Reset WalkSpeed" },
        }},
        { name = "Jump Power", settings = {
            { type = "slider", name = "Power", min = 0, max = 150, default = 50 },
            { type = "button", name = "Reset Jump Power" },
        }},
    }},
    { name = "Player", icon = "☺", modules = {
        { name = "Auto Farm", settings = {} },
        { name = "Farm Zone", settings = {
            { type = "button", name = "Add Farm Corner" },
            { type = "button", name = "Clear Farm Corners" },
        }},
        { name = "Auto Token", settings = {
            { type = "dropdown", name = "Token Mode", options = { "Teleport", "Chodzenie" } },
            { type = "slider", name = "Token Interval", min = 3, max = 100, default = 10 },
            { type = "slider", name = "Token Walk Speed", min = 4, max = 100, default = 24 },
        }},
        { name = "Auto Sell", settings = {} },
    }},
    { name = "Visual", icon = "◉", modules = {
        { name = "Corner Markers", settings = {
            { type = "slider", name = "Marker Size", min = 1, max = 40, default = 16 },
            { type = "dropdown", name = "Marker Shape", options = { "Punkt", "Kula", "Blok", "Cylinder" } },
            { type = "dropdown", name = "Marker Color", options = { "Blue", "Violet", "Mint", "Rose" } },
        }},
        { name = "Fullbright", settings = {} },
        { name = "Color Boost", settings = {
            { type = "slider", name = "Saturation", min = 0, max = 100, default = 30 },
        }},
        { name = "Bloom", settings = {
            { type = "slider", name = "Bloom Intensity", min = 1, max = 30, default = 10 },
        }},
        { name = "Blur", settings = {
            { type = "slider", name = "Blur Size", min = 1, max = 40, default = 12 },
        }},
        { name = "Sun Rays", settings = {} },
        { name = "Vignette", settings = {} },
        { name = "Player ESP", settings = {} },
        { name = "Trail", settings = {} },
        { name = "Aura", settings = {} },
        { name = "Rainbow UI", settings = {} },
    }},
    { name = "Misc", icon = "✦", modules = {
        { name = "Home Manager", settings = {
            { type = "button", name = "Save Current Home" },
        }},
        { name = "Camera", settings = {
            { type = "button", name = "Reset Camera FOV" },
        }},
    }},
    { name = "World", icon = "◍", modules = {
        { name = "Farm Pattern", settings = {
            { type = "dropdown", name = "Pattern", options = { "Spirala", "Na krzyz", "Dookola", "Zygzak", "Siatka", "Losowo" } },
            { type = "slider", name = "Spacing", min = 1, max = 50, default = 4 },
        }},
        { name = "Time Of Day", settings = {
            { type = "slider", name = "Clock Time", min = 0, max = 24, default = 14 },
            { type = "button", name = "Reset Time" },
        }},
    }},
}

local function refreshMarkers()
    if not markerFolder then return end
    markerFolder:ClearAllChildren()
    local points = Core.Farm.GetCorners()
    for index, position in ipairs(points) do
        local marker = Instance.new("Part")
        marker.Name = "Corner_" .. index
        marker.Anchored = true
        marker.CanCollide = false
        marker.CanTouch = false
        marker.CanQuery = false
        marker.Material = Enum.Material.Neon
        marker.Color = markerColor
        marker.Transparency = 0.08
        marker.Size = Vector3.new(markerSize, markerSize, markerSize)
        if markerShape == "Punkt" or markerShape == "Kula" then
            marker.Shape = Enum.PartType.Ball
        elseif markerShape == "Cylinder" then
            marker.Shape = Enum.PartType.Cylinder
        else
            marker.Shape = Enum.PartType.Block
        end
        marker.Position = position + Vector3.new(0, markerSize * 0.65, 0)
        marker.Parent = markerFolder
    end
end

-- ============ VISUAL EFFECTS ============
local function getFxObject(key, class)
    local obj = fxObjects[key]
    if obj and obj.Parent then return obj end
    obj = Instance.new(class)
    obj.Name = "Makka_" .. key
    fxObjects[key] = obj
    return obj
end

local function setFullbright(on)
    fx.fullbright = on
    if on then
        Lighting.Brightness = 3
        Lighting.ClockTime = 14
        Lighting.Ambient = Color3.fromRGB(190, 190, 190)
        Lighting.OutdoorAmbient = Color3.fromRGB(190, 190, 190)
        Lighting.GlobalShadows = false
        Lighting.FogEnd = 1e6
    else
        Lighting.Brightness = savedLighting.Brightness
        Lighting.ClockTime = savedLighting.ClockTime
        Lighting.Ambient = savedLighting.Ambient
        Lighting.OutdoorAmbient = savedLighting.OutdoorAmbient
        Lighting.GlobalShadows = savedLighting.GlobalShadows
        Lighting.FogEnd = savedLighting.FogEnd
    end
end

local function setColorBoost(on)
    local cc = getFxObject("ColorCorrection", "ColorCorrectionEffect")
    if on then
        cc.Saturation = fx.saturation
        cc.Contrast = 0.1
        cc.Parent = Lighting
    else
        cc.Parent = nil
    end
end

local function setBloom(on)
    fx.bloom = on
    local b = getFxObject("Bloom", "BloomEffect")
    if on then
        b.Intensity = fx.bloomIntensity
        b.Size = 24
        b.Threshold = 1.5
        b.Parent = Lighting
    else
        b.Parent = nil
    end
end

local function setBlur(on)
    fx.blur = on
    local b = getFxObject("Blur", "BlurEffect")
    if on then
        b.Size = fx.blurSize
        b.Parent = Lighting
    else
        b.Parent = nil
    end
end

local function setSunRays(on)
    fx.sunrays = on
    local s = getFxObject("SunRays", "SunRaysEffect")
    if on then
        s.Intensity = 0.25
        s.Spread = 1
        s.Parent = Lighting
    else
        s.Parent = nil
    end
end

local vignetteFrame
local function setVignette(on)
    fx.vignette = on
    if vignetteFrame then vignetteFrame.Visible = on end
end

local crosshairFrame
local function updateCrosshair()
    if not crosshairFrame then return end
    local s = fx.crosshairSize
    for _, child in ipairs(crosshairFrame:GetChildren()) do
        if child.Name == "H" then
            child.Size = UDim2.fromOffset(s * 2, 2)
        elseif child.Name == "V" then
            child.Size = UDim2.fromOffset(2, s * 2)
        end
    end
end
local function setCrosshair(on)
    fx.crosshair = on
    if crosshairFrame then crosshairFrame.Visible = on end
end

-- ESP (Highlight)
local espFolder
local espHighlights = {}
local function clearEsp()
    for p, h in pairs(espHighlights) do
        pcall(function() h:Destroy() end)
        espHighlights[p] = nil
    end
end
local function updateEsp()
    if not fx.espEnabled then return end
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= player then
            local char = plr.Character
            local h = espHighlights[plr]
            if char then
                if not h or not h.Parent then
                    h = Instance.new("Highlight")
                    h.Name = "MakkaESP"
                    h.FillColor = Theme.Purple
                    h.OutlineColor = Theme.Magenta
                    h.FillTransparency = 0.6
                    h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    espHighlights[plr] = h
                end
                h.Adornee = char
                h.Parent = espFolder
            elseif h then
                h:Destroy()
                espHighlights[plr] = nil
            end
        end
    end
end
local function setEsp(on)
    fx.espEnabled = on
    if on then updateEsp() else clearEsp() end
end

-- Trail
local trailObjects = {}
local function clearTrail()
    for _, o in ipairs(trailObjects) do pcall(function() o:Destroy() end) end
    table.clear(trailObjects)
end
local function applyTrail()
    clearTrail()
    if not fx.trail then return end
    local char, _, root = characterParts()
    if not root then return end
    local a0 = Instance.new("Attachment")
    a0.Position = Vector3.new(0, 0.8, 0)
    a0.Parent = root
    local a1 = Instance.new("Attachment")
    a1.Position = Vector3.new(0, -0.8, 0)
    a1.Parent = root
    local t = Instance.new("Trail")
    t.Attachment0 = a0
    t.Attachment1 = a1
    t.Lifetime = 0.6
    t.LightEmission = 1
    t.Color = ColorSequence.new(Theme.Purple, Theme.Magenta)
    t.Transparency = NumberSequence.new(0.1, 1)
    t.Parent = root
    table.insert(trailObjects, a0)
    table.insert(trailObjects, a1)
    table.insert(trailObjects, t)
end
local function setTrail(on)
    fx.trail = on
    applyTrail()
end

-- Aura (czasteczki)
local auraObjects = {}
local function clearAura()
    for _, o in ipairs(auraObjects) do pcall(function() o:Destroy() end) end
    table.clear(auraObjects)
end
local function applyAura()
    clearAura()
    if not fx.aura then return end
    local _, _, root = characterParts()
    if not root then return end
    local pe = Instance.new("ParticleEmitter")
    pe.Rate = 25
    pe.Lifetime = NumberRange.new(0.8, 1.4)
    pe.Speed = NumberRange.new(1, 3)
    pe.SpreadAngle = Vector2.new(180, 180)
    pe.LightEmission = 1
    pe.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.5),
        NumberSequenceKeypoint.new(1, 0),
    })
    pe.Color = ColorSequence.new(Theme.Purple, Theme.Magenta)
    pe.Transparency = NumberSequence.new(0.2, 1)
    pe.Parent = root
    table.insert(au
