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
        if not state then stopFly(); return end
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
        noclip = state == true
        if not noclip then restoreCollision() end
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
        speedEnabled = true
        applyMovement()
        return customSpeed
    end
    function Core.Movement.ResetSpeed()
        speedEnabled = false
        applyMovement()
    end
    function Core.Movement.SetJumpPower(value)
        local n = tonumber(value)
        if n then customJump = math.clamp(n, 1, 500) end
        jumpEnabled = true
        applyMovement()
        return customJump
    end
    function Core.Movement.ResetJumpPower()
        jumpEnabled = false
        applyMovement()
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
    local outsideZoneSince = nil
    -- Best-effort handling of Roblox losing/gaining window focus.
    -- A LocalScript cannot force Roblox to keep simulating while minimized,
    -- but it can safely pause input and resume the route when focus returns.
    local windowFocused = true
    local lastFarmCFrame
    local cachedHiveCF, cachedHiveName
    local eventsFolder = ReplicatedStorage:FindFirstChild("Events")
    local collectibleEvent = eventsFolder and eventsFolder:FindFirstChild("CollectibleEvent")

    local patterns = {"Spirala", "Na krzyz", "Dookola", "Zygzak", "Siatka", "Losowo"}

    local function setHoldMouse(state, force)
        if holdingMouse == state and not force then return end
        holdingMouse = state
        -- Sztuczne puszczenie przycisku tylko jesli wczesniej cos wcisnelismy;
        -- inaczej co 0.25 s wysylalo to zdarzenie myszy na srodek ekranu i psulo przeciaganie GUI.
        if not state and not virtualMouseDown then return end
        -- Podczas przeciagania kolumny nie wysylamy nic (po puszczeniu petla farmy sama odtworzy stan).
        if guiDragActive then return end
        local camera = workspace.CurrentCamera
        local center = camera and camera.ViewportSize / 2 or Vector2.new(400, 300)
        pcall(function()
            VirtualInputManager:SendMouseButtonEvent(center.X, center.Y, 0, state, game, 1)
        end)
        virtualMouseDown = state
    end

    local function hasWindowFocus()
        -- Farming continues even when Roblox is not the active window.
        return true
    end

    UserInputService.WindowFocusReleased:Connect(function()
        windowFocused = false
        -- Do not release the farm's hold-input when Roblox loses focus.
        -- Releasing it here made Auto Farm stop harvesting after minimizing
        -- or switching to another window. The farm loop continues to refresh
        -- the hold state while the client is still being simulated.
    end)
    UserInputService.WindowFocused:Connect(function()
        windowFocused = true
        -- Main loop refreshes movement and hold state after focus returns.
    end)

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
        outsideZoneSince = nil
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
        if not hum or not root or not farmEnabled or selling or not hasWindowFocus() then return false end

        -- Keep the destination at the character's current height so small terrain
        -- differences do not make Humanoid:MoveTo fail to complete.
        local destination = Vector3.new(pos.X, root.Position.Y, pos.Z)
        local startDistance = (Vector2.new(root.Position.X, root.Position.Z)
            - Vector2.new(destination.X, destination.Z)).Magnitude
        if startDistance <= 2.5 then return true end

        -- The old fixed 2.2 second limit was too short for larger fields / slower
        -- WalkSpeed. Give each waypoint enough time and refresh MoveTo periodically.
        local speed = math.max(tonumber(hum.WalkSpeed) or 16, 6)
        local duration = timeout or math.clamp(startDistance / speed * 2.5 + 2.5, 4, 18)
        local deadline = os.clock() + duration
        local nextMoveRefresh = 0
        local bestDistance = startDistance
        local lastProgressAt = os.clock()

        while alive and farmEnabled and not selling and hasWindowFocus() and os.clock() < deadline do
            local _, currentHum, currentRoot = characterParts()
            if not currentRoot or not currentHum then return false end
            local dist = (Vector2.new(currentRoot.Position.X, currentRoot.Position.Z)
                - Vector2.new(destination.X, destination.Z)).Magnitude
            if dist <= 2.5 then
                currentHum:Move(Vector3.zero, false)
                return true
            end

            if os.clock() >= nextMoveRefresh then
                currentHum:MoveTo(Vector3.new(destination.X, currentRoot.Position.Y, destination.Z))
                nextMoveRefresh = os.clock() + 0.65
            end

            if dist < bestDistance - 0.35 then
                bestDistance = dist
                lastProgressAt = os.clock()
            elseif os.clock() - lastProgressAt >= 2.5 then
                -- Re-issue movement if another controller interrupted the humanoid.
                currentHum:MoveTo(Vector3.new(destination.X, currentRoot.Position.Y, destination.Z))
                lastProgressAt = os.clock()
            end
            task.wait(0.08)
        end

        local _, finalHum, finalRoot = characterParts()
        if finalHum then finalHum:Move(Vector3.zero, false) end
        if finalRoot then
            local finalDistance = (Vector2.new(finalRoot.Position.X, finalRoot.Position.Z)
                - Vector2.new(destination.X, destination.Z)).Magnitude
            return finalDistance <= 3.5
        end
        return false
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
        farmEnabled = state == true
        outsideZoneSince = nil
        if farmEnabled then
            selling = false
            local _,_,root = characterParts()
            if root then lastFarmCFrame = root.CFrame end
            if corners[1] then pivotCharacter(CFrame.new(corners[1] + Vector3.new(0,2.5,0))) end
        else
            setHoldMouse(false, true)
            selling = false
        end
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
    function Core.Farm.SetTokenEnabled(state) tokenEnabled = state == true end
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
    function Core.Farm.SetAutoSell(state) autoSellEnabled = state == true end
    function Core.Farm.GetState()
        return {enabled=farmEnabled, tokenEnabled=tokenEnabled, autoSell=autoSellEnabled,
                tokenMode=tokenMode, pattern=pattern, spacing=spacing, corners=#corners}
    end

    task.spawn(function()
        while alive do
            if farmEnabled and not selling and hasWindowFocus() then
                -- No route until four corners are recorded. Always yield to avoid a busy loop.
                if #corners >= 4 then
                    setHoldMouse(true, true)
                    local waypoints = buildWaypoints(pattern)
                    for _, point in ipairs(waypoints) do
                        if not alive or not farmEnabled or selling or not hasWindowFocus() then break end
                        if not walkTo(point) then
                            task.wait(0.25)
                            walkTo(point)
                        end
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

    -- Auto-recovery: if Auto Farm stays outside the saved field for 5 seconds,
    -- return the character to the field center. Selling is deliberately ignored.
    task.spawn(function()
        while alive do
            if farmEnabled and #corners >= 4 and not selling and hasWindowFocus() then
                local _, _, root = characterParts()
                if root and not insideZone(root.Position) then
                    outsideZoneSince = outsideZoneSince or os.clock()
                    if os.clock() - outsideZoneSince >= 5 then
                        local center = zoneBounds()
                        pivotCharacter(CFrame.new(center + Vector3.new(0, 2.5, 0)))
                        outsideZoneSince = nil
                    end
                else
                    outsideZoneSince = nil
                end
            else
                -- In particular, do not count time spent travelling to/from the hive.
                outsideZoneSince = nil
            end
            task.wait(0.2)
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

-- Stan kontrolek modulow; skroty klawiszowe przechodza przez ten sam
-- setEnabled co klikniecia, wiec animacja i stan GUI dzialaja dla kazdego modulu.
local moduleToggleControls = {}

local function toggleModuleControl(key, fallback)
    local control = moduleToggleControls[key]
    if control then
        control.setEnabled(not control.getEnabled())
    elseif fallback then
        fallback()
    end
end

-- Konfigurowalne skroty klawiszowe. Zmiana skrotu nie zmienia logiki modulow.
local keybinds = {
    ["Fly"] = Enum.KeyCode.F,
    ["NoClip"] = Enum.KeyCode.N,
    ["WalkSpeed"] = Enum.KeyCode.G,
    ["Auto Farm"] = Enum.KeyCode.P,
    ["Auto Token"] = Enum.KeyCode.T,
}
local keybindTargets = {
    Fly = function() toggleModuleControl("Movement/Fly", function() Core.Ghost.ToggleFly() end) end,
    NoClip = function() toggleModuleControl("Movement/NoClip", function() Core.Ghost.ToggleNoClip() end) end,
    WalkSpeed = function() toggleModuleControl("Movement/WalkSpeed", function()
        local state = Core.Movement.GetState()
        if state.speedEnabled then Core.Movement.ResetSpeed() else Core.Movement.SetSpeed(50) end
    end) end,
    ["Auto Farm"] = function() toggleModuleControl("Player/Auto Farm", function()
        local state = Core.Farm.GetState(); Core.Farm.SetEnabled(not state.enabled)
    end) end,
    ["Auto Token"] = function() toggleModuleControl("Player/Auto Token", function()
        local state = Core.Farm.GetState(); Core.Farm.SetTokenEnabled(not state.tokenEnabled)
    end) end,
}
connect(UserInputService.InputBegan, function(input, processed)
    if processed or not alive or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    for action, keyCode in pairs(keybinds) do
        if keyCode and input.KeyCode == keyCode then
            local callback = keybindTargets[action]
            if callback then callback() end
            break
        end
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
    local _, hum = characterParts()
    if hum then
        hum.PlatformStand = false
        hum.WalkSpeed = 16
    end
    if _G.MakkaCore == Core then _G.MakkaCore = nil end
end

print("MAKKA HUB CORE loaded")



-- MAKKA HUB v24 • all module animations
local TweenService = game:GetService("TweenService")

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
	Font = Enum.Font.GothamMedium,
	FontBold = Enum.Font.GothamBold,
}

-- ============ CONFIG (placeholder modules) ============

local fovCircle
local markerFolder
local markerSize = 1.6
local markerShape = "Kula"
local markerColor = Color3.fromRGB(67, 174, 255)
local uiPrimaryHue, uiSecondaryHue = 270, 325
local uiSaturation, uiBrightness = 78, 100
local uiAnimation, uiAnimationSpeed = "Rainbow", 10
local defaultCameraFov = workspace.CurrentCamera and workspace.CurrentCamera.FieldOfView or 70

local Config = {
    { name = "Combat", icon = "⚔", modules = {
        { name = "FOV Circle", settings = {
            { type = "slider", name = "Radius", min = 40, max = 300, default = 120 },
        }},
        { name = "Camera FOV", settings = {
            { type = "slider", name = "Field Of View", min = 50, max = 120, default = defaultCameraFov },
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
        { name = "UI Theme", settings = {
            { type = "slider", name = "Primary Hue", min = 0, max = 360, default = 270 },
            { type = "slider", name = "Secondary Hue", min = 0, max = 360, default = 325 },
            { type = "slider", name = "Saturation", min = 0, max = 100, default = 78 },
            { type = "slider", name = "Brightness", min = 30, max = 100, default = 100 },
            { type = "dropdown", name = "Animation", options = { "Rainbow", "Shift", "Pulse", "Static", "Off" } },
            { type = "slider", name = "Animation Speed", min = 1, max = 30, default = 10 },
        }},
    }},
    { name = "Misc", icon = "✦", modules = {
        { name = "Widgets", settings = {
            { type = "button", name = "Open Widget Editor" },
        }},
        { name = "Keybind Manager", settings = {
            { type = "button", name = "Edit Keybinds" },
        }},
        { name = "Home Manager", settings = {
            { type = "button", name = "Save Current Home" },
        }},
        { name = "Camera", settings = {
            { type = "button", name = "Reset Camera FOV" },
        }},
        { name = "System", settings = {
            { type = "button", name = "Unload" },
        }},
    }},
    { name = "World", icon = "◍", modules = {
        { name = "Farm Pattern", settings = {
            { type = "dropdown", name = "Pattern", options = { "Spirala", "Na krzyz", "Dookola", "Zygzak", "Siatka", "Losowo" } },
            { type = "slider", name = "Spacing", min = 1, max = 50, default = 4 },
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

local function onModuleToggled(panelName, moduleName, enabled)
    if panelName == "Combat" and moduleName == "FOV Circle" then
        if fovCircle then fovCircle.Visible = enabled end
    elseif panelName == "Movement" then
        if moduleName == "Fly" then Core.Ghost.SetFly(enabled)
        elseif moduleName == "NoClip" then Core.Ghost.SetNoClip(enabled)
        elseif moduleName == "WalkSpeed" then
            if enabled then Core.Movement.SetSpeed(50) else Core.Movement.ResetSpeed() end
        elseif moduleName == "Jump Power" then
            if enabled then Core.Movement.SetJumpPower(50) else Core.Movement.ResetJumpPower() end
        end
    elseif panelName == "Player" then
        if moduleName == "Auto Farm" then Core.Farm.SetEnabled(enabled)
        elseif moduleName == "Auto Token" then Core.Farm.SetTokenEnabled(enabled)
        elseif moduleName == "Auto Sell" then Core.Farm.SetAutoSell(enabled)
        end
    elseif panelName == "Visual" and moduleName == "Corner Markers" then
        if markerFolder then markerFolder.Parent = enabled and workspace or nil end
    end
end

local openWidgetEditor
local openKeybindEditor

local function onSettingChanged(panelName, moduleName, settingName, value)
    if value == true then
        if settingName == "Add Farm Corner" then
            Core.Farm.AddCorner(); refreshMarkers(); return
        elseif settingName == "Clear Farm Corners" then
            Core.Farm.ClearCorners(); refreshMarkers(); return
        elseif settingName == "Save Current Home" then
            Core.Homes.Add("Home " .. tostring(#Core.Homes.List() + 1)); return
        elseif settingName == "Reset Camera FOV" then
            local cam = workspace.CurrentCamera
            if cam then cam.FieldOfView = defaultCameraFov end
            return
        elseif settingName == "Reset WalkSpeed" then
            Core.Movement.ResetSpeed(); return
        elseif settingName == "Reset Jump Power" then
            Core.Movement.ResetJumpPower(); return
        elseif settingName == "Unload" then
            Core.Destroy(); return
        elseif settingName == "Open Widget Editor" then
            if openWidgetEditor then openWidgetEditor() end; return
        elseif settingName == "Edit Keybinds" then
            if openKeybindEditor then openKeybindEditor() end; return
        end
    end
    if panelName == "Combat" then
        if moduleName == "FOV Circle" and settingName == "Radius" and fovCircle then
            fovCircle.Size = UDim2.fromOffset(value * 2, value * 2)
        elseif moduleName == "Camera FOV" and settingName == "Field Of View" then
            local cam = workspace.CurrentCamera
            if cam then cam.FieldOfView = value end
        end
    elseif panelName == "Movement" then
        if moduleName == "Fly" and settingName == "Fly Speed" then Core.Ghost.SetFlySpeed(value)
        elseif moduleName == "WalkSpeed" and settingName == "Speed" then Core.Movement.SetSpeed(value)
        elseif moduleName == "Jump Power" and settingName == "Power" then Core.Movement.SetJumpPower(value)
        end
    elseif panelName == "Player" and moduleName == "Auto Token" then
        if settingName == "Token Mode" then Core.Farm.SetTokenMode(value)
        elseif settingName == "Token Interval" then Core.Farm.SetTokenInterval(value / 100)
        elseif settingName == "Token Walk Speed" then Core.Farm.SetTokenWalkSpeed(value)
        end
    elseif panelName == "Visual" and moduleName == "Corner Markers" then
        if settingName == "Marker Size" then markerSize = value / 10; refreshMarkers()
        elseif settingName == "Marker Shape" then markerShape = value; refreshMarkers()
        elseif settingName == "Marker Color" then
            local colors = {
                Blue = Color3.fromRGB(70,190,255), Violet = Color3.fromRGB(160,120,255),
                Mint = Color3.fromRGB(70,235,175), Rose = Color3.fromRGB(255,120,170)
            }
            markerColor = colors[value] or markerColor
            refreshMarkers()
        end
    elseif panelName == "Visual" and moduleName == "UI Theme" then
        if settingName == "Primary Hue" then uiPrimaryHue = value
        elseif settingName == "Secondary Hue" then uiSecondaryHue = value
        elseif settingName == "Saturation" then uiSaturation = value
        elseif settingName == "Brightness" then uiBrightness = value
        elseif settingName == "Animation" then uiAnimation = value
        elseif settingName == "Animation Speed" then uiAnimationSpeed = value
        end
    elseif panelName == "World" and moduleName == "Farm Pattern" then
        if settingName == "Pattern" then Core.Farm.SetPattern(value)
        elseif settingName == "Spacing" then Core.Farm.SetSpacing(value)
        end
    end
end

-- ============ HELPERS ============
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

local animatedGradients = {}

local function accentGradient(parent)
	local gradient = create("UIGradient", {
		Color = ColorSequence.new(Theme.Purple, Theme.Magenta),
		Rotation = 0,
	}, parent)
	table.insert(animatedGradients, gradient)
	return gradient
end

-- Animacje i kolory akcentu konfigurowane w Visual > UI Theme.
connect(RunService.Heartbeat, function()
	if not alive then return end
	local t = os.clock()
	local speed = uiAnimationSpeed / 10
	local hue1 = uiPrimaryHue / 360
	local hue2 = uiSecondaryHue / 360
	local saturation = uiSaturation / 100
	local brightness = uiBrightness / 100
	local c1 = Color3.fromHSV(hue1, saturation, brightness)
	local c2 = Color3.fromHSV(hue2, saturation, brightness)
	local rotation = 0
	if uiAnimation == "Rainbow" then
		local shift = (t * 0.08 * speed) % 1
		c1 = Color3.fromHSV((hue1 + shift) % 1, saturation, brightness)
		c2 = Color3.fromHSV((hue2 + shift) % 1, saturation, brightness)
		rotation = (t * 24 * speed) % 360
	elseif uiAnimation == "Shift" then
		rotation = (t * 35 * speed) % 360
	elseif uiAnimation == "Pulse" then
		local pulse = 0.62 + 0.38 * ((math.sin(t * speed * 2) + 1) / 2)
		c1 = Color3.fromHSV(hue1, saturation, brightness * pulse)
		c2 = Color3.fromHSV(hue2, saturation, brightness * pulse)
	elseif uiAnimation == "Off" then
		c2 = c1
	end
	local sequence = ColorSequence.new(c1, c2)
	for i = #animatedGradients, 1, -1 do
		local gradient = animatedGradients[i]
		if gradient and gradient.Parent then
			gradient.Color = sequence
			gradient.Rotation = rotation
		else
			table.remove(animatedGradients, i)
		end
	end
end)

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

local function listLayout(parent, pad)
	return create("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, pad or 0),
	}, parent)
end

local function tween(obj, props, t)
	TweenService:Create(obj, TweenInfo.new(t or 0.15, Enum.EasingStyle.Quad), props):Play()
end

-- ============ SCREEN GUI ============
local gui = create("ScreenGui", {
	Name = "ModuleGui",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

-- Powiadomienia z animowanym wysuwaniem i znikaniem.
local toastHolder = create("Frame", {
	Name = "MakkaNotifications",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -18, 0, 18),
	Size = UDim2.new(0, 230, 0, 220),
	BackgroundTransparency = 1,
	ZIndex = 100,
}, gui)
local toastLayout = create("UIListLayout", {
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 7),
	HorizontalAlignment = Enum.HorizontalAlignment.Right,
}, toastHolder)
local toastOrder = 0
local function showToast(moduleName, enabled)
	if not gui or not gui.Parent then return end
	toastOrder += 1
	local toast = create("Frame", {
		Size = UDim2.new(0, 0, 0, 42),
		BackgroundColor3 = Theme.Panel,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		LayoutOrder = toastOrder,
		ZIndex = 101,
	}, toastHolder)
	corner(toast, 8)
	local stroke = create("UIStroke", {
		Color = enabled and Theme.Purple or Theme.Off,
		Transparency = 0.2,
		Thickness = 1,
	}, toast)
	local bar = create("Frame", {
		Size = UDim2.new(0, 3, 1, -12),
		Position = UDim2.new(0, 7, 0, 6),
		BackgroundColor3 = enabled and Theme.Magenta or Theme.Off,
		BorderSizePixel = 0,
		ZIndex = 102,
	}, toast)
	corner(bar, 3)
	local title = label(toast, moduleName, 11, Theme.Text, Theme.FontBold)
	title.Position = UDim2.new(0, 18, 0, 5)
	title.Size = UDim2.new(1, -26, 0, 17)
	title.ZIndex = 102
	local status = label(toast, enabled and "MODULE ENABLED" or "MODULE DISABLED", 9, enabled and Theme.Magenta or Theme.SubText)
	status.Position = UDim2.new(0, 18, 0, 22)
	status.Size = UDim2.new(1, -26, 0, 14)
	status.ZIndex = 102
	tween(toast, {Size = UDim2.new(0, 220, 0, 42)}, 0.24)
	task.delay(1.65, function()
		if not toast or not toast.Parent then return end
		tween(toast, {Size = UDim2.new(0, 0, 0, 42), BackgroundTransparency = 1}, 0.2)
		task.delay(0.23, function()
			if toast and toast.Parent then toast:Destroy() end
		end)
	end)
end

fovCircle = create("Frame", {
    Name = "TrainingFOV",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(240, 240),
    BackgroundTransparency = 1,
    Visible = false,
    ZIndex = 20,
}, gui)
corner(fovCircle, 1000)
create("UIStroke", { Color = Theme.Magenta, Transparency = 0.15, Thickness = 1 }, fovCircle)

markerFolder = Instance.new("Folder")
markerFolder.Name = "MakkaCornerMarkers"
markerFolder.Parent = nil

-- ============ SETTING BUILDERS ============
local function buildSlider(parent, panelName, moduleName, s)
	local frame = create("Frame", {
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
	}, parent)

	local name = label(frame, s.name, 11, Theme.SubText)
	name.Position = UDim2.new(0, 8, 0, 2)
	name.Size = UDim2.new(0.6, 0, 0, 14)

	local value = label(frame, tostring(s.default), 11, Theme.Text, Theme.Font, Enum.TextXAlignment.Right)
	value.Position = UDim2.new(0.5, 0, 0, 2)
	value.Size = UDim2.new(0.5, -8, 0, 14)

	local track = create("Frame", {
		Position = UDim2.new(0, 8, 0, 20),
		Size = UDim2.new(1, -16, 0, 4),
		BackgroundColor3 = Theme.Off,
		BorderSizePixel = 0,
	}, frame)
	corner(track, 2)

	local fill = create("Frame", {
		Size = UDim2.new((s.default - s.min) / (s.max - s.min), 0, 1, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
	}, track)
	corner(fill, 2)
	accentGradient(fill)

	local knob = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.new(0, 9, 0, 9),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
	}, fill)
	corner(knob, 5)

	local dragging = false
	local function update(x)
		local rel = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
		local val = math.floor(s.min + (s.max - s.min) * rel + 0.5)
		fill.Size = UDim2.new((val - s.min) / (s.max - s.min), 0, 1, 0)
		value.Text = tostring(val)
		onSettingChanged(panelName, moduleName, s.name, val)
	end

	local hit = create("TextButton", {
		Size = UDim2.new(1, 0, 0, 16),
		Position = UDim2.new(0, 0, 0, -6),
		BackgroundTransparency = 1,
		Text = "",
	}, track)

	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			update(input.Position.X)
		end
	end)
	connect(UserInputService.InputChanged, function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			update(input.Position.X)
		end
	end)
	connect(UserInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

local function buildCheckbox(parent, panelName, moduleName, s)
	local frame = create("TextButton", {
		Size = UDim2.new(1, 0, 0, 22),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
	}, parent)

	local name = label(frame, s.name, 11, Theme.SubText)
	name.Position = UDim2.new(0, 8, 0, 0)
	name.Size = UDim2.new(1, -40, 1, 0)

	local box = create("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.new(0, 14, 0, 14),
		BackgroundColor3 = Theme.Off,
		BorderSizePixel = 0,
	}, frame)
	corner(box, 4)
	local grad = accentGradient(box)
	grad.Enabled = false

	local check = label(box, "✓", 11, Color3.new(1, 1, 1), Theme.FontBold, Enum.TextXAlignment.Center)
	check.Size = UDim2.new(1, 0, 1, 0)
	check.Visible = false

	local state = false
	frame.MouseButton1Click:Connect(function()
		state = not state
		check.Visible = state
		grad.Enabled = state
		box.BackgroundColor3 = state and Color3.new(1, 1, 1) or Theme.Off
		onSettingChanged(panelName, moduleName, s.name, state)
	end)
end

local function buildDropdown(parent, panelName, moduleName, s)
	local container = create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, parent)
	listLayout(container, 2)

	local current = s.options[1]
	local header = create("TextButton", {
		Size = UDim2.new(1, -16, 0, 22),
		BackgroundColor3 = Theme.Row,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = 0,
	}, container)
	corner(header, 4)
	create("UIPadding", { PaddingLeft = UDim.new(0, 0) }, container)

	local name = label(header, s.name, 11, Theme.SubText)
	name.Position = UDim2.new(0, 8, 0, 0)
	name.Size = UDim2.new(0.5, 0, 1, 0)

	local val = label(header, current .. " ▾", 11, Theme.Text, Theme.Font, Enum.TextXAlignment.Right)
	val.Position = UDim2.new(0.4, 0, 0, 0)
	val.Size = UDim2.new(0.6, -8, 1, 0)

	local optionsFrame = create("Frame", {
		Size = UDim2.new(1, -16, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Visible = false,
		LayoutOrder = 1,
	}, container)
	listLayout(optionsFrame, 2)

	for _, opt in ipairs(s.options) do
		local b = create("TextButton", {
			Size = UDim2.new(1, 0, 0, 20),
			BackgroundColor3 = Theme.Setting,
			Text = opt,
			TextSize = 11,
			Font = Theme.Font,
			TextColor3 = Theme.SubText,
			AutoButtonColor = false,
		}, optionsFrame)
		corner(b, 4)
		b.MouseButton1Click:Connect(function()
			current = opt
			val.Text = opt .. " ▾"
			optionsFrame.Visible = false
			onSettingChanged(panelName, moduleName, s.name, opt)
		end)
		b.MouseEnter:Connect(function() b.TextColor3 = Theme.Magenta end)
		b.MouseLeave:Connect(function() b.TextColor3 = Theme.SubText end)
	end

	header.MouseButton1Click:Connect(function()
		optionsFrame.Visible = not optionsFrame.Visible
	end)

	-- wyrównanie marginesu
	header.Position = UDim2.new(0, 8, 0, 0)
	optionsFrame.Position = UDim2.new(0, 8, 0, 0)
end

-- ============ MODULE ============
local function buildModule(parent, panelName, mod, order)
	local container = create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = order,
	}, parent)
	listLayout(container, 0)

	local row = create("TextButton", {
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundColor3 = Theme.Row,
		BackgroundTransparency = 0.4,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = 0,
	}, container)

	local dot = create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.new(0, 6, 0, 6),
		BackgroundColor3 = Theme.Off,
		BorderSizePixel = 0,
	}, row)
	corner(dot, 3)
	local dotGrad = accentGradient(dot)
	dotGrad.Enabled = false

	local name = label(row, mod.name, 12, Theme.SubText)
	name.Position = UDim2.new(0, 22, 0, 0)
	name.Size = UDim2.new(1, -50, 1, 0)

	local hasSettings = #mod.settings > 0
	local arrow
	if hasSettings then
		arrow = create("TextButton", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -4, 0.5, 0),
			Size = UDim2.new(0, 20, 0, 20),
			BackgroundTransparency = 1,
			Text = "+",
			TextSize = 14,
			Font = Theme.FontBold,
			TextColor3 = Theme.SubText,
		}, row)
	end

	local settingsFrame = create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Setting,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		Visible = false,
		LayoutOrder = 1,
	}, container)
	listLayout(settingsFrame, 2)
	create("UIPadding", {
		PaddingTop = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 4),
	}, settingsFrame)

	for _, s in ipairs(mod.settings) do
		if s.type == "slider" then
			buildSlider(settingsFrame, panelName, mod.name, s)
		elseif s.type == "checkbox" then
			buildCheckbox(settingsFrame, panelName, mod.name, s)
		elseif s.type == "dropdown" then
			buildDropdown(settingsFrame, panelName, mod.name, s)
		elseif s.type == "button" then
			local action = create("TextButton", {
				Size = UDim2.new(1, -16, 0, 22),
				Position = UDim2.new(0, 8, 0, 0),
				BackgroundColor3 = Theme.Row,
				Text = s.name,
				TextSize = 10,
				Font = Theme.Font,
				TextColor3 = Theme.Text,
				AutoButtonColor = true,
			}, settingsFrame)
			corner(action, 4)
			action.MouseButton1Click:Connect(function()
				onSettingChanged(panelName, mod.name, s.name, true)
			end)
		end
	end

	local enabled = false
	local function setEnabled(v)
        if enabled == v then return end
		enabled = v
		dotGrad.Enabled = v
		dot.BackgroundColor3 = v and Color3.new(1, 1, 1) or Theme.Off
		name.TextColor3 = v and Theme.Text or Theme.SubText
		tween(row, { BackgroundTransparency = v and 0.12 or 0.4 }, 0.2)
		tween(dot, { Size = v and UDim2.new(0, 9, 0, 9) or UDim2.new(0, 6, 0, 6) }, 0.18)
		showToast(mod.name, v)
		onModuleToggled(panelName, mod.name, v)
	end

    moduleToggleControls[panelName .. "/" .. mod.name] = {
        setEnabled = setEnabled,
        getEnabled = function() return enabled end,
    }

	local expandTweenId = 0
	local function toggleExpand()
		if not hasSettings then return end
		local opening = not settingsFrame.Visible
		expandTweenId += 1
		local thisTween = expandTweenId
		arrow.Text = opening and "–" or "+"
		if opening then
			settingsFrame.Visible = true
			settingsFrame.BackgroundTransparency = 1
			tween(settingsFrame, {BackgroundTransparency = 0.3}, 0.2)
			for _, child in ipairs(settingsFrame:GetDescendants()) do
				if child:IsA("TextLabel") or child:IsA("TextButton") or child:IsA("TextBox") then
					local target = child.TextTransparency
					child.TextTransparency = 1
					tween(child, {TextTransparency = target}, 0.2)
				elseif child:IsA("Frame") and child.BackgroundTransparency < 1 then
					local target = child.BackgroundTransparency
					child.BackgroundTransparency = 1
					tween(child, {BackgroundTransparency = target}, 0.2)
				end
			end
		else
			tween(settingsFrame, {BackgroundTransparency = 1}, 0.16)
			task.delay(0.17, function()
				if expandTweenId == thisTween and settingsFrame.Parent then
					settingsFrame.Visible = false
					settingsFrame.BackgroundTransparency = 0.3
				end
			end)
		end
	end

	row.MouseButton1Click:Connect(function() setEnabled(not enabled) end)
	row.MouseButton2Click:Connect(toggleExpand)
	if arrow then arrow.MouseButton1Click:Connect(toggleExpand) end

	row.MouseEnter:Connect(function()
		if not enabled then tween(row, { BackgroundTransparency = 0.25 }) end
	end)
	row.MouseLeave:Connect(function()
		if not enabled then tween(row, { BackgroundTransparency = 0.4 }) end
	end)
end

-- ============ PANEL ============
local topZ = 1
local function buildPanel(data, index)
	local panel = create("Frame", {
		Name = data.name,
		Position = UDim2.new(0, 60 + (index - 1) * 168, 0, 80),
		Size = UDim2.new(0, 156, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Panel,
		BackgroundTransparency = 0.18,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, gui)
	corner(panel, 8)
	create("UIStroke", {
		Color = Theme.Purple,
		Transparency = 0.7,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, panel)
	listLayout(panel, 0)

	local header = create("Frame", {
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundColor3 = Theme.Header,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		LayoutOrder = 0,
	}, panel)

	local icon = label(header, data.icon, 14, Color3.new(1, 1, 1), Theme.FontBold, Enum.TextXAlignment.Center)
	icon.Position = UDim2.new(0, 6, 0, 0)
	icon.Size = UDim2.new(0, 20, 1, 0)
	accentGradient(icon)

	local title = label(header, data.name, 13, Theme.Text, Theme.FontBold)
	title.Position = UDim2.new(0, 30, 0, 0)
	title.Size = UDim2.new(1, -60, 1, 0)

	local collapseBtn = create("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.new(0, 22, 0, 22),
		BackgroundTransparency = 1,
		Text = "▾",
		TextSize = 14,
		Font = Theme.FontBold,
		TextColor3 = Theme.SubText,
	}, header)

	local line = create("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 2),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
	}, header)
	accentGradient(line)

	local body = create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 1,
	}, panel)
	listLayout(body, 1)
	create("UIPadding", {
		PaddingTop = UDim.new(0, 3),
		PaddingBottom = UDim.new(0, 4),
		PaddingLeft = UDim.new(0, 4),
		PaddingRight = UDim.new(0, 4),
	}, body)

	for i, mod in ipairs(data.modules) do
		buildModule(body, data.name, mod, i)
	end

	-- collapse / expand with a short fade
	local collapsed = false
	local collapseId = 0
	collapseBtn.MouseButton1Click:Connect(function()
		collapsed = not collapsed
		collapseId += 1
		local thisId = collapseId
		collapseBtn.Text = collapsed and "▸" or "▾"
		if collapsed then
			tween(body, {BackgroundTransparency = 1}, 0.14)
			task.delay(0.15, function()
				if collapsed and collapseId == thisId and body.Parent then body.Visible = false end
			end)
		else
			body.Visible = true
			body.BackgroundTransparency = 1
			tween(body, {BackgroundTransparency = 1}, 0.14)
		end
	end)

	-- drag
	local dragging, dragStart, startPos = false, nil, nil
	header.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = panel.Position
			topZ += 1
			panel.ZIndex = topZ
		end
	end)
	connect(UserInputService.InputChanged, function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			panel.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y
			)
		end
	end)
	connect(UserInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)

	local finalPosition = panel.Position
	panel.Position = finalPosition + UDim2.new(0, 0, 0, 10)
	panel.BackgroundTransparency = 1
	tween(panel, {Position = finalPosition, BackgroundTransparency = 0.18}, 0.32)
	return panel
end

local panels = {}
for i, data in ipairs(Config) do
	panels[data.name] = buildPanel(data, i)
end

-- ============ SEARCH BAR ============
local search = create("Frame", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -40),
	Size = UDim2.new(0, 160, 0, 26),
	BackgroundColor3 = Theme.Panel,
	BackgroundTransparency = 0.2,
	BorderSizePixel = 0,
}, gui)
corner(search, 13)
create("UIStroke", { Color = Theme.Purple, Transparency = 0.7 }, search)

local box = create("TextBox", {
	Size = UDim2.new(1, -16, 1, 0),
	Position = UDim2.new(0, 10, 0, 0),
	BackgroundTransparency = 1,
	PlaceholderText = "Search",
	PlaceholderColor3 = Theme.SubText,
	Text = "",
	TextSize = 11,
	Font = Theme.Font,
	TextColor3 = Theme.Text,
	TextXAlignment = Enum.TextXAlignment.Left,
	ClearTextOnFocus = false,
}, search)

box:GetPropertyChangedSignal("Text"):Connect(function()
	local q = box.Text:lower()
	for _, panel in pairs(panels) do
		for _, container in ipairs(panel:GetDescendants()) do
			if container:IsA("Frame") and container.Parent and container.Parent.LayoutOrder == 1
				and container.Parent.Parent == panel and container.LayoutOrder > 0 then
				local row = container:FindFirstChildWhichIsA("TextButton")
				local nameLabel = row and row:FindFirstChildWhichIsA("TextLabel")
				if nameLabel then
					container.Visible = (q == "") or nameLabel.Text:lower():find(q, 1, true) ~= nil
				end
			end
		end
	end
end)


-- ============ WIDGETS + WIDGET EDITOR ============
local keybindPanel
local Lighting = game:GetService("Lighting")
local widgetBlur = Instance.new("BlurEffect")
widgetBlur.Name = "MakkaWidgetEditorBlur"
widgetBlur.Size = 0
widgetBlur.Enabled = false
widgetBlur.Parent = Lighting

local widgetState = {
    Performance = {enabled = true, position = UDim2.new(1, -190, 0, 70), size = UDim2.fromOffset(176, 76)},
    Keybinds = {enabled = true, position = UDim2.new(1, -190, 0, 158), size = UDim2.fromOffset(176, 112)},
    ["Active Modules"] = {enabled = true, position = UDim2.new(1, -190, 0, 282), size = UDim2.fromOffset(176, 120)},
    ["Currently Playing"] = {enabled = true, position = UDim2.new(1, -190, 0, 412), size = UDim2.fromOffset(176, 76)},
}
local widgetFrames = {}
local widgetTexts = {}
local editorOpen = false
local mainGuiVisible = true

local function makeWidget(parent, name, pos, size, preview)
    local frame = create("Frame", {
        Name = "Widget_" .. name:gsub("%s+", ""),
        Position = pos, Size = size,
        BackgroundColor3 = Theme.Panel, BackgroundTransparency = 0.12,
        BorderSizePixel = 0, ClipsDescendants = true, ZIndex = preview and 42 or 8,
    }, parent)
    corner(frame, 8)
    create("UIStroke", {Color = Theme.Purple, Transparency = 0.45, Thickness = 1}, frame)
    local head = create("Frame", {
        Size = UDim2.new(1, 0, 0, 25), BackgroundColor3 = Theme.Header,
        BackgroundTransparency = 0.08, BorderSizePixel = 0, ZIndex = frame.ZIndex + 1,
    }, frame)
    local title = label(head, name, 11, Theme.Text, Theme.FontBold)
    title.Position = UDim2.new(0, 9, 0, 0)
    title.Size = UDim2.new(1, -18, 1, 0)
    title.ZIndex = head.ZIndex + 1
    local content = create("TextLabel", {
        Position = UDim2.new(0, 9, 0, 30), Size = UDim2.new(1, -18, 1, -36),
        BackgroundTransparency = 1, Text = "", TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
        TextColor3 = Theme.SubText, TextSize = 10, Font = Theme.Font,
        ZIndex = frame.ZIndex + 1,
    }, frame)
    return frame, content, head
end

for name, state in pairs(widgetState) do
    local frame, content = makeWidget(gui, name, state.position, state.size, false)
    frame.Visible = state.enabled
    widgetFrames[name], widgetTexts[name] = frame, content
end

local function updateWidgetText()
    local fps = math.floor(1 / math.max(RunService.RenderStepped:Wait(), 1/240))
    local ping = "—"
    pcall(function()
        local stats = game:GetService("Stats")
        local item = stats.Network.ServerStatsItem["Data Ping"]
        ping = tostring(math.floor(item:GetValue())) .. " ms"
    end)
    widgetTexts.Performance.Text = "FPS  " .. tostring(fps) .. "\nPING  " .. ping

    local bindLines = {}
    for action, keyCode in pairs(keybinds) do
        table.insert(bindLines, (keyCode and keyCode.Name or "OFF") .. "  " .. action)
    end
    table.sort(bindLines)
    widgetTexts.Keybinds.Text = table.concat(bindLines, "\n")

    local active = {}
    for key, control in pairs(moduleToggleControls) do
        local ok, enabled = pcall(control.getEnabled)
        if ok and enabled then
            table.insert(active, key:match("([^/]+)$") or key)
        end
    end
    table.sort(active)
    widgetTexts["Active Modules"].Text = #active > 0 and table.concat(active, "\n") or "No active modules"

    local playingSound
    for _, sound in ipairs(game:GetService("SoundService"):GetDescendants()) do
        if sound:IsA("Sound") and sound.IsPlaying then
            playingSound = sound
            break
        end
    end
    if playingSound then
        local trackName = playingSound.Name ~= "" and playingSound.Name or playingSound.SoundId
        widgetTexts["Currently Playing"].Text = "♪ " .. trackName .. "\n" ..
            string.format("%02d:%02d", math.floor(playingSound.TimePosition / 60), math.floor(playingSound.TimePosition % 60))
    else
        widgetTexts["Currently Playing"].Text = "No Roblox audio playing"
    end
end

task.spawn(function()
    while alive and gui.Parent do
        updateWidgetText()
        task.wait(0.75)
    end
end)


local editor = create("Frame", {
    Name = "WidgetEditor", Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = Color3.fromRGB(9, 8, 15), BackgroundTransparency = 0.18,
    BorderSizePixel = 0, Visible = false,
}, gui)
local editorPanel = create("Frame", {
    Position = UDim2.new(0, 22, 0, 70), Size = UDim2.fromOffset(220, 310),
    BackgroundColor3 = Theme.Panel, BackgroundTransparency = 0.04,
    BorderSizePixel = 0,
}, editor)
corner(editorPanel, 10)
create("UIStroke", {Color = Theme.Purple, Transparency = 0.35}, editorPanel)
local editorTitle = label(editorPanel, "WIDGET EDITOR", 13, Theme.Text, Theme.FontBold)
editorTitle.Position = UDim2.new(0, 14, 0, 12)
editorTitle.Size = UDim2.new(1, -28, 0, 22)
editorTitle.ZIndex = 42
local editorHint = label(editorPanel, "Wybierz widget, wlacz go lub zmien rozmiar i polozenie.", 9, Theme.SubText)
editorHint.Position = UDim2.new(0, 14, 0, 38)
editorHint.Size = UDim2.new(1, -28, 0, 34)
editorHint.TextWrapped = true
editorHint.ZIndex = 42

local editorRows = create("Frame", {
    Position = UDim2.new(0, 10, 0, 82), Size = UDim2.new(1, -20, 0, 174),
    BackgroundTransparency = 1, ZIndex = 42,
}, editorPanel)
listLayout(editorRows, 7)

local previewLayer = create("Frame", {
    Name = "WidgetPreviewLayer", Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1, ZIndex = 42,
}, editor)
local previewFrames = {}
local previewText = {}
local selectedWidget = nil

local function updateWidgetGeometry(name)
    local state, frame = widgetState[name], widgetFrames[name]
    if state and frame then
        frame.Position, frame.Size = state.position, state.size
        frame.Visible = state.enabled and not editorOpen
    end
    local preview = previewFrames[name]
    if preview and state then
        preview.Position, preview.Size = state.position, state.size
    end
end

local function makeEditorPreview(name)
    local state = widgetState[name]
    local frame, content, head = makeWidget(previewLayer, name, state.position, state.size, true)
    frame.BackgroundTransparency = 0.04
    frame.Visible = state.enabled
    previewFrames[name], previewText[name] = frame, content
    local resize = create("TextButton", {
        AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 0, 1, 0),
        Size = UDim2.fromOffset(18, 18), BackgroundColor3 = Theme.Purple,
        Text = "↘", TextColor3 = Color3.new(1,1,1), TextSize = 12,
        Font = Theme.FontBold, AutoButtonColor = false, ZIndex = 45,
    }, frame)
    corner(resize, 5)

    local dragging, resizing, startInput, startPos, startSize = false, false, nil, nil, nil
    head.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            selectedWidget = name
            dragging, startInput, startPos = true, input.Position, frame.Position
        end
    end)
    resize.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            selectedWidget = name
            resizing, startInput, startSize = true, input.Position, frame.Size
        end
    end)
    connect(UserInputService.InputChanged, function(input)
        if not editorOpen or not startInput then return end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then return end
        local delta = input.Position - startInput
        if dragging then
            state.position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
            frame.Position = state.position
            widgetFrames[name].Position = state.position
        elseif resizing then
            state.size = UDim2.fromOffset(math.clamp(startSize.X.Offset + delta.X, 130, 420), math.clamp(startSize.Y.Offset + delta.Y, 58, 300))
            frame.Size, widgetFrames[name].Size = state.size, state.size
        end
    end)
    connect(UserInputService.InputEnded, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging, resizing, startInput = false, false, nil
        end
    end)
end

for name in pairs(widgetState) do makeEditorPreview(name) end

for name, state in pairs(widgetState) do
    local row = create("Frame", {
        Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = Theme.Row,
        BackgroundTransparency = 0.18, BorderSizePixel = 0, ZIndex = 42,
    }, editorRows)
    corner(row, 6)
    local title = label(row, name, 10, Theme.Text, Theme.FontBold)
    title.Position = UDim2.new(0, 9, 0, 0)
    title.Size = UDim2.new(1, -62, 1, 0)
    title.ZIndex = 43
    local toggle = create("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0),
        Size = UDim2.fromOffset(42, 22), BackgroundColor3 = state.enabled and Theme.Purple or Theme.Off,
        Text = state.enabled and "ON" or "OFF", TextColor3 = Color3.new(1,1,1),
        TextSize = 9, Font = Theme.FontBold, AutoButtonColor = false, ZIndex = 43,
    }, row)
    corner(toggle, 5)
    toggle.MouseButton1Click:Connect(function()
        state.enabled = not state.enabled
        toggle.Text = state.enabled and "ON" or "OFF"
        toggle.BackgroundColor3 = state.enabled and Theme.Purple or Theme.Off
        previewFrames[name].Visible = state.enabled
    end)
    row.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            selectedWidget = name
            for otherName, preview in pairs(previewFrames) do
                local stroke = preview:FindFirstChildOfClass("UIStroke")
                if stroke then stroke.Transparency = otherName == name and 0.05 or 0.45 end
            end
        end
    end)
end

local function closeWidgetEditor()
    editorOpen = false
    editor.Visible = false
    widgetBlur.Enabled = false
    tween(widgetBlur, {Size = 0}, 0.2)
    for _, panel in pairs(panels) do panel.Visible = true end
    search.Visible = true
    gui.Enabled = mainGuiVisible
    for name in pairs(widgetState) do
        previewFrames[name].Visible = false
        updateWidgetGeometry(name)
    end
end

local backButton = create("TextButton", {
    Position = UDim2.new(0, 12, 1, -48), Size = UDim2.new(0.5, -16, 0, 32),
    BackgroundColor3 = Theme.Row, Text = "BACK", TextColor3 = Theme.Text,
    TextSize = 10, Font = Theme.FontBold, AutoButtonColor = false, ZIndex = 43,
}, editorPanel)
corner(backButton, 6)
local saveButton = create("TextButton", {
    Position = UDim2.new(0.5, 4, 1, -48), Size = UDim2.new(0.5, -16, 0, 32),
    BackgroundColor3 = Theme.Purple, Text = "SAVE", TextColor3 = Color3.new(1,1,1),
    TextSize = 10, Font = Theme.FontBold, AutoButtonColor = false, ZIndex = 43,
}, editorPanel)
corner(saveButton, 6)
backButton.MouseButton1Click:Connect(closeWidgetEditor)
saveButton.MouseButton1Click:Connect(function()
    for name in pairs(widgetState) do updateWidgetGeometry(name) end
    showToast("Widgets", true)
    closeWidgetEditor()
end)

openWidgetEditor = function()
    if editorOpen then return end
    editorOpen = true
    mainGuiVisible = gui.Enabled
    gui.Enabled = true
    keybindPanel.Visible = false
    for _, panel in pairs(panels) do panel.Visible = false end
    search.Visible = false
    editor.Visible = true
    for name in pairs(widgetState) do
        previewFrames[name].Visible = widgetState[name].enabled
        previewText[name].Text = widgetTexts[name].Text
        widgetFrames[name].Visible = false
    end
    widgetBlur.Enabled = true
    tween(widgetBlur, {Size = 16}, 0.22)
end


-- ============ KEYBIND MANAGER ============
keybindPanel = create("Frame", {
    Name = "KeybindManager", AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(300, 330),
    BackgroundColor3 = Theme.Panel, BorderSizePixel = 0, Visible = false, ZIndex = 60,
}, gui)
corner(keybindPanel, 10)
create("UIStroke", {Color = Theme.Purple, Transparency = 0.3}, keybindPanel)
local kbTitle = label(keybindPanel, "KEYBIND MANAGER", 13, Theme.Text, Theme.FontBold)
kbTitle.Position = UDim2.new(0, 14, 0, 10); kbTitle.Size = UDim2.new(1, -28, 0, 24); kbTitle.ZIndex = 61
local kbHint = label(keybindPanel, "Kliknij CHANGE, a nastepnie nacisnij klawisz.", 9, Theme.SubText)
kbHint.Position = UDim2.new(0, 14, 0, 36); kbHint.Size = UDim2.new(1, -28, 0, 22); kbHint.ZIndex = 61
local kbRows = create("Frame", {Position = UDim2.new(0, 12, 0, 66), Size = UDim2.new(1, -24, 1, -116), BackgroundTransparency = 1, ZIndex = 61}, keybindPanel)
listLayout(kbRows, 6)
local waitingForBind = nil
local keybindRowLabels = {}
for action, current in pairs(keybinds) do
    local row = create("Frame", {Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = Theme.Row, BackgroundTransparency = 0.15, BorderSizePixel = 0, ZIndex = 61}, kbRows)
    corner(row, 6)
    local nameLabel = label(row, action, 10, Theme.Text, Theme.FontBold)
    nameLabel.Position = UDim2.new(0, 9, 0, 0); nameLabel.Size = UDim2.new(1, -120, 1, 0); nameLabel.ZIndex = 62
    local valueLabel = label(row, current.Name, 9, Theme.SubText)
    valueLabel.Position = UDim2.new(1, -108, 0, 0); valueLabel.Size = UDim2.fromOffset(48, 34); valueLabel.TextXAlignment = Enum.TextXAlignment.Center; valueLabel.ZIndex = 62
    keybindRowLabels[action] = valueLabel
    local change = create("TextButton", {Position = UDim2.new(1, -56, 0, 6), Size = UDim2.fromOffset(48, 22), BackgroundColor3 = Theme.Purple, Text = "CHANGE", TextColor3 = Color3.new(1,1,1), TextSize = 8, Font = Theme.FontBold, AutoButtonColor = false, ZIndex = 62}, row)
    corner(change, 5)
    change.MouseButton1Click:Connect(function() waitingForBind = action; kbHint.Text = "Nacisnij nowy klawisz dla: " .. action end)
end
local kbClose = create("TextButton", {Position = UDim2.new(0, 12, 1, -40), Size = UDim2.new(1, -24, 0, 28), BackgroundColor3 = Theme.Row, Text = "CLOSE", TextColor3 = Theme.Text, TextSize = 9, Font = Theme.FontBold, AutoButtonColor = false, ZIndex = 62}, keybindPanel)
corner(kbClose, 6)
kbClose.MouseButton1Click:Connect(function() keybindPanel.Visible = false; waitingForBind = nil end)
openKeybindEditor = function()
    keybindPanel.Visible = true
    keybindPanel.ZIndex = 60
end
connect(UserInputService.InputBegan, function(input, processed)
    if not waitingForBind or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    local chosen = input.KeyCode
    if chosen == Enum.KeyCode.Unknown or chosen == Enum.KeyCode.Escape then
        waitingForBind = nil; kbHint.Text = "Zmiana skrotu anulowana."; return
    end
    for action, existing in pairs(keybinds) do
        if action ~= waitingForBind and existing == chosen then
            kbHint.Text = "Ten klawisz jest juz przypisany do: " .. action
            return
        end
    end
    keybinds[waitingForBind] = chosen
    keybindRowLabels[waitingForBind].Text = chosen.Name
    waitingForBind = nil
    kbHint.Text = "Skrot zapisany na czas tej sesji."
end)


-- ============ TOGGLE GUI (RightShift) ============
local previousDestroy = Core.Destroy
function Core.Destroy()
    if widgetBlur then widgetBlur:Destroy() end
    if gui and gui.Parent then gui:Destroy() end
    if markerFolder and markerFolder.Parent then markerFolder:Destroy() end
    if previousDestroy then previousDestroy() end
end

connect(UserInputService.InputBegan, function(input, processed)
	if processed then return end
	if input.KeyCode == Enum.KeyCode.RightShift then
        if editorOpen then closeWidgetEditor() end
        if keybindPanel.Visible then keybindPanel.Visible = false; waitingForBind = nil end
		gui.Enabled = not gui.Enabled
		if gui.Enabled then
			for _, panel in pairs(panels) do
				local target = panel.Position
				panel.Position = target + UDim2.new(0, 0, 0, 5)
				tween(panel, {Position = target}, 0.18)
			end
		end
	end
end)
