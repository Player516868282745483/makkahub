--[[
    MAKKA HUB v9
    Wyciagniete funkcje z "makka hub-fix(1).lua" bez GUI.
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

    Brak ScreenGui, przyciskow, etykiet i okien.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local VirtualUser = game:GetService("VirtualUser")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local old = _G.MakkaCore
if old and old.Destroy then
    pcall(old.Destroy)
end

local Core = {}
_G.MakkaCore = Core

local alive = true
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
    local lastFarmCFrame
    local cachedHiveCF, cachedHiveName
    local eventsFolder = ReplicatedStorage:FindFirstChild("Events")
    local collectibleEvent = eventsFolder and eventsFolder:FindFirstChild("CollectibleEvent")

    local patterns = {"Spirala", "Na krzyz", "Dookola", "Zygzak", "Siatka", "Losowo"}

    local function setHoldMouse(state, force)
        if holdingMouse == state and not force then return end
        holdingMouse = state
        local camera = workspace.CurrentCamera
        local center = camera and camera.ViewportSize / 2 or Vector2.new(400, 300)
        pcall(function()
            VirtualInputManager:SendMouseButtonEvent(center.X, center.Y, 0, state, game, 1)
        end)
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
        farmEnabled = state == true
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
    local _, hum = characterParts()
    if hum then
        hum.PlatformStand = false
        hum.WalkSpeed = 16
    end
    if _G.MakkaCore == Core then _G.MakkaCore = nil end
end

print("MAKKA HUB CORE loaded — no GUI")

-- =========================================================
-- MAKKA HUB GUI / compact floating columns
-- GUI layer only: existing Core implementation above remains intact.
-- =========================================================
do
    local TweenService = game:GetService("TweenService")
    local GuiService = game:GetService("GuiService")
    local camera = workspace.CurrentCamera

    local uiAnimations = true
    local gradientEnabled = true
    local columnGradients = {}
    local columnPanels = {}
    local topZ = 1
    local columnsLocked = false
    local collapseEnabled = true
    local uiScaleValue = 1
    local panelOpacity = 0.06
    local COLORS = {
        panel = Color3.fromRGB(17, 20, 32),
        panel2 = Color3.fromRGB(23, 27, 43),
        line = Color3.fromRGB(69, 78, 111),
        text = Color3.fromRGB(235, 239, 255),
        muted = Color3.fromRGB(145, 155, 184),
        accent = Color3.fromRGB(133, 111, 255),
        accent2 = Color3.fromRGB(67, 174, 255),
        good = Color3.fromRGB(91, 220, 166),
        bad = Color3.fromRGB(255, 112, 137),
    }

    local gui = Instance.new("ScreenGui")
    gui.Name = "MakkaHubGui"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = playerGui

    local root = Instance.new("Frame")
    root.Name = "ColumnsRoot"
    root.BackgroundTransparency = 1
    root.Size = UDim2.fromScale(1, 1)
    root.Parent = gui

    -- Compact HUD notification: purple MH text only, no logo background.
    local hudEnabled = true
    local hudShowLogo = true
    local hudShowTitle = true
    local hudShowStatus = true
    local hudScale = 1
    local hudDuration = 3
    local hudPosition = "Top Right"
    local hud = Instance.new("Frame")
    hud.Name = "MakkaHUD"
    hud.AnchorPoint = Vector2.new(1, 0)
    hud.Position = UDim2.new(1, -24, 0, 42)
    hud.Size = UDim2.fromOffset(300, 44)
    hud.BackgroundTransparency = 1
    hud.Visible = false
    hud.ZIndex = 80
    hud.Parent = gui
    local hudScaleObject = Instance.new("UIScale")
    hudScaleObject.Scale = hudScale
    hudScaleObject.Parent = hud
    local hudLogo = Instance.new("TextLabel")
    hudLogo.Name = "Logo"
    hudLogo.BackgroundTransparency = 1
    hudLogo.Position = UDim2.fromOffset(0, 1)
    hudLogo.Size = UDim2.fromOffset(42, 38)
    hudLogo.Font = Enum.Font.GothamBlack
    hudLogo.Text = "MH"
    hudLogo.TextColor3 = COLORS.accent
    hudLogo.TextSize = 21
    hudLogo.TextXAlignment = Enum.TextXAlignment.Left
    hudLogo.ZIndex = 81
    hudLogo.Parent = hud
    local hudTitle = Instance.new("TextLabel")
    hudTitle.Name = "Title"
    hudTitle.BackgroundTransparency = 1
    hudTitle.Position = UDim2.fromOffset(46, 3)
    hudTitle.Size = UDim2.new(1, -48, 0, 18)
    hudTitle.Font = Enum.Font.GothamBold
    hudTitle.Text = "MAKKA HUB"
    hudTitle.TextColor3 = COLORS.text
    hudTitle.TextSize = 12
    hudTitle.TextXAlignment = Enum.TextXAlignment.Left
    hudTitle.ZIndex = 81
    hudTitle.Parent = hud
    local hudStatus = Instance.new("TextLabel")
    hudStatus.Name = "Status"
    hudStatus.BackgroundTransparency = 1
    hudStatus.Position = UDim2.fromOffset(46, 21)
    hudStatus.Size = UDim2.new(1, -48, 0, 16)
    hudStatus.Font = Enum.Font.Gotham
    hudStatus.Text = "Loaded — Ready for use!"
    hudStatus.TextColor3 = COLORS.muted
    hudStatus.TextSize = 10
    hudStatus.TextXAlignment = Enum.TextXAlignment.Left
    hudStatus.ZIndex = 81
    hudStatus.Parent = hud
    local hudToastToken = 0

    local function applyHudPosition()
        if hudPosition == "Top Left" then
            hud.AnchorPoint = Vector2.new(0, 0)
            hud.Position = UDim2.new(0, 24, 0, 42)
        elseif hudPosition == "Bottom Right" then
            hud.AnchorPoint = Vector2.new(1, 1)
            hud.Position = UDim2.new(1, -24, 1, -28)
        elseif hudPosition == "Bottom Left" then
            hud.AnchorPoint = Vector2.new(0, 1)
            hud.Position = UDim2.new(0, 24, 1, -28)
        else
            hud.AnchorPoint = Vector2.new(1, 0)
            hud.Position = UDim2.new(1, -24, 0, 42)
        end
    end

    local function notify(message)
        if not hudEnabled then return end
        hudStatus.Text = tostring(message or "Loaded — Ready for use!")
        hudLogo.TextTransparency = 0
        hudTitle.TextTransparency = 0
        hudStatus.TextTransparency = 0
        hudLogo.Visible = hudShowLogo
        hudTitle.Visible = hudShowTitle
        hudStatus.Visible = hudShowStatus
        local textX = hudShowLogo and 46 or 0
        hudTitle.Position = UDim2.fromOffset(textX, 3)
        hudStatus.Position = UDim2.fromOffset(textX, 21)
        hudTitle.Size = UDim2.new(1, -textX, 0, 18)
        hudStatus.Size = UDim2.new(1, -textX, 0, 16)
        hud.Visible = hudShowLogo or hudShowTitle or hudShowStatus
        hudToastToken += 1
        local token = hudToastToken
        hud.BackgroundTransparency = 1
        task.delay(hudDuration, function()
            if hud.Parent and token == hudToastToken then
                -- Fade the text elements individually; the HUD itself stays transparent.
                for _, object in ipairs({hudLogo, hudTitle, hudStatus}) do
                    TweenService:Create(object, TweenInfo.new(0.25), {TextTransparency = 1}):Play()
                end
                task.delay(0.3, function()
                    if hud.Parent and token == hudToastToken then
                        hud.Visible = false
                        hudLogo.TextTransparency = 0
                        hudTitle.TextTransparency = 0
                        hudStatus.TextTransparency = 0
                    end
                end)
            end
        end)
    end

    local function corner(object, radius)
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, radius or 8)
        c.Parent = object
        return c
    end

    local function stroke(object, color, transparency)
        local s = Instance.new("UIStroke")
        s.Color = color or COLORS.line
        s.Transparency = transparency or 0.35
        s.Thickness = 1
        s.Parent = object
        return s
    end

    local function newLabel(parent, text, size, color, height)
        local label = Instance.new("TextLabel")
        label.BackgroundTransparency = 1
        label.Size = UDim2.new(1, 0, 0, height or 18)
        label.Font = Enum.Font.GothamMedium
        label.Text = text
        label.TextSize = size or 11
        label.TextColor3 = color or COLORS.text
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.Parent = parent
        return label
    end

    local function newButton(parent, text, callback, height)
        local button = Instance.new("TextButton")
        button.AutoButtonColor = false
        button.Size = UDim2.new(1, 0, 0, height or 29)
        button.BackgroundColor3 = COLORS.panel2
        button.Text = text
        button.TextColor3 = COLORS.text
        button.TextSize = 11
        button.Font = Enum.Font.GothamMedium
        button.Parent = parent
        corner(button, 7)
        local outline = stroke(button, COLORS.line, 0.45)
        button.MouseEnter:Connect(function()
            TweenService:Create(button, TweenInfo.new(uiAnimations and 0.12 or 0), {BackgroundColor3 = Color3.fromRGB(37, 43, 66)}):Play()
            outline.Color = COLORS.accent
        end)
        button.MouseLeave:Connect(function()
            TweenService:Create(button, TweenInfo.new(uiAnimations and 0.12 or 0), {BackgroundColor3 = COLORS.panel2}):Play()
            outline.Color = COLORS.line
        end)
        button.Activated:Connect(function()
            if callback then
                local ok, err = pcall(callback)
                if not ok then notify("Błąd: " .. tostring(err)) end
            end
        end)
        return button
    end

    local function newToggle(parent, text, initial, callback)
        local row = Instance.new("Frame")
        row.BackgroundColor3 = COLORS.panel2
        row.Size = UDim2.new(1, 0, 0, 31)
        row.Parent = parent
        corner(row, 7)
        stroke(row, COLORS.line, 0.58)
        local label = newLabel(row, text, 10, COLORS.text, 31)
        label.Position = UDim2.fromOffset(9, 0)
        label.Size = UDim2.new(1, -54, 1, 0)
        local switch = Instance.new("TextButton")
        switch.AutoButtonColor = false
        switch.Size = UDim2.fromOffset(34, 18)
        switch.Position = UDim2.new(1, -43, 0.5, -9)
        switch.Text = ""
        switch.Parent = row
        corner(switch, 20)
        local knob = Instance.new("Frame")
        knob.Size = UDim2.fromOffset(12, 12)
        knob.Position = UDim2.fromOffset(3, 3)
        knob.BackgroundColor3 = Color3.fromRGB(235, 239, 255)
        knob.Parent = switch
        corner(knob, 20)
        local state = initial == true
        local function paint()
            switch.BackgroundColor3 = state and COLORS.accent or Color3.fromRGB(57, 64, 86)
            TweenService:Create(knob, TweenInfo.new(uiAnimations and 0.13 or 0), {Position = state and UDim2.fromOffset(19, 3) or UDim2.fromOffset(3, 3)}):Play()
        end
        local function set(value, silent)
            state = value == true
            paint()
            if not silent and callback then callback(state) end
        end
        switch.Activated:Connect(function() set(not state) end)
        paint()
        return {Set = set, Get = function() return state end}
    end

    local function newEntry(parent, title, initial, callback)
        local holder = Instance.new("Frame")
        holder.BackgroundTransparency = 1
        holder.Size = UDim2.new(1, 0, 0, 47)
        holder.Parent = parent
        newLabel(holder, title, 10, COLORS.muted, 16)
        local box = Instance.new("TextBox")
        box.ClearTextOnFocus = false
        box.Size = UDim2.new(1, 0, 0, 27)
        box.Position = UDim2.fromOffset(0, 18)
        box.BackgroundColor3 = COLORS.panel2
        box.TextColor3 = COLORS.text
        box.PlaceholderColor3 = COLORS.muted
        box.TextSize = 11
        box.Font = Enum.Font.Gotham
        box.Text = tostring(initial or "")
        box.Parent = holder
        corner(box, 7)
        stroke(box, COLORS.line, 0.5)
        box.FocusLost:Connect(function(enter)
            if enter and callback then callback(box.Text) end
        end)
        return box
    end

    local function newSlider(parent, title, minValue, maxValue, initial, callback, suffix)
        local holder = Instance.new("Frame")
        holder.BackgroundTransparency = 1
        holder.Size = UDim2.new(1, 0, 0, 48)
        holder.Parent = parent
        local titleLabel = newLabel(holder, title, 10, COLORS.muted, 16)
        titleLabel.Size = UDim2.new(1, -48, 0, 16)
        local valueLabel = newLabel(holder, "", 10, COLORS.text, 16)
        valueLabel.Size = UDim2.fromOffset(48, 16)
        valueLabel.Position = UDim2.new(1, -48, 0, 0)
        valueLabel.TextXAlignment = Enum.TextXAlignment.Right
        local track = Instance.new("Frame")
        track.Name = "Track"
        track.Active = true
        track.Position = UDim2.fromOffset(0, 25)
        track.Size = UDim2.new(1, 0, 0, 8)
        track.BackgroundColor3 = Color3.fromRGB(54, 61, 82)
        track.Parent = holder
        corner(track, 10)
        local fill = Instance.new("Frame")
        fill.Active = false
        fill.BackgroundColor3 = COLORS.accent
        fill.Size = UDim2.new(0, 0, 1, 0)
        fill.Parent = track
        corner(fill, 10)
        local knob = Instance.new("Frame")
        knob.Active = true
        knob.AnchorPoint = Vector2.new(0.5, 0.5)
        knob.Size = UDim2.fromOffset(14, 14)
        knob.BackgroundColor3 = Color3.fromRGB(238, 241, 255)
        knob.Position = UDim2.new(0, 0, 0.5, 0)
        knob.Parent = track
        corner(knob, 20)
        stroke(knob, COLORS.accent2, 0.15)
        local value = math.clamp(tonumber(initial) or minValue, minValue, maxValue)
        local active = false
        local activeTouch = nil
        local function paint(shouldCallback)
            local alpha = (value - minValue) / math.max(1, maxValue - minValue)
            fill.Size = UDim2.new(alpha, 0, 1, 0)
            knob.Position = UDim2.new(alpha, 0, 0.5, 0)
            valueLabel.Text = tostring(math.floor(value + 0.5)) .. (suffix or "")
            if shouldCallback and callback then callback(value) end
        end
        local function setFromX(x)
            local width = math.max(1, track.AbsoluteSize.X)
            local alpha = math.clamp((x - track.AbsolutePosition.X) / width, 0, 1)
            value = math.floor(minValue + (maxValue - minValue) * alpha + 0.5)
            paint(true)
        end
        local function beginDrag(input)
            if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
            active = true
            activeTouch = input.UserInputType == Enum.UserInputType.Touch and input or nil
            setFromX(input.Position.X)
        end
        track.InputBegan:Connect(beginDrag)
        knob.InputBegan:Connect(beginDrag)
        connect(UserInputService.InputChanged, function(input)
            if not active then return end
            if input.UserInputType == Enum.UserInputType.MouseMovement then
                setFromX(input.Position.X)
            elseif activeTouch and input == activeTouch then
                setFromX(input.Position.X)
            end
        end)
        connect(UserInputService.InputEnded, function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or (activeTouch and input == activeTouch) then
                active = false
                activeTouch = nil
            end
        end)
        paint(false)
        return {Get = function() return value end, Set = function(v, silent)
            value = math.clamp(tonumber(v) or minValue, minValue, maxValue)
            paint(not silent)
        end}
    end

    local function newCycle(parent, title, values, initial, callback)
        local holder = Instance.new("Frame")
        holder.BackgroundTransparency = 1
        holder.Size = UDim2.new(1, 0, 0, 30)
        holder.AutomaticSize = Enum.AutomaticSize.Y
        holder.Parent = parent
        local list = Instance.new("UIListLayout")
        list.Padding = UDim.new(0, 4)
        list.SortOrder = Enum.SortOrder.LayoutOrder
        list.Parent = holder
        local current = 1
        for i, value in ipairs(values) do if value == initial then current = i end end
        local open = false
        local options = {}
        local button = newButton(holder, title .. "  ·  " .. tostring(values[current]) .. "  ▾", function()
            open = not open
            for _, option in ipairs(options) do option.Visible = open end
            button.Text = title .. "  ·  " .. tostring(values[current]) .. (open and "  ▴" or "  ▾")
        end, 30)
        for i, value in ipairs(values) do
            local option = newButton(holder, "     " .. tostring(value), function()
                current = i
                open = false
                for _, item in ipairs(options) do item.Visible = false end
                button.Text = title .. "  ·  " .. tostring(values[current]) .. "  ▾"
                if callback then callback(value) end
            end, 26)
            option.Visible = false
            table.insert(options, option)
        end
        return button
    end

    local function newColumn(title, subtitle, order)
        local width = 184
        local panel = Instance.new("Frame")
        panel.Name = title .. "Column" .. tostring(order)
        panel.Size = UDim2.fromOffset(width, 420)
        panel.Position = UDim2.new(0, 14 + (order - 1) * 194, 0, 96)
        panel.BackgroundColor3 = COLORS.panel
        panel.BackgroundTransparency = panelOpacity
        panel.ClipsDescendants = true
        panel.Parent = root
        table.insert(columnPanels, panel)
        local panelScale = Instance.new("UIScale")
        panelScale.Scale = uiScaleValue
        panelScale.Parent = panel
        corner(panel, 11)
        stroke(panel, COLORS.line, 0.2)
        local gradient = Instance.new("UIGradient")
        gradient.Color = ColorSequence.new({ColorSequenceKeypoint.new(0, Color3.fromRGB(31, 35, 57)), ColorSequenceKeypoint.new(1, COLORS.panel)})
        gradient.Rotation = 90
        gradient.Parent = panel
        table.insert(columnGradients, gradient)

        local header = Instance.new("TextButton")
        header.Name = "Header"
        header.AutoButtonColor = false
        header.Size = UDim2.new(1, 0, 0, 49)
        header.BackgroundColor3 = COLORS.panel2
        header.BackgroundTransparency = 0.15
        header.Text = ""
        header.Parent = panel
        corner(header, 10)
        local titleLabel = newLabel(header, title, 12, COLORS.text, 19)
        titleLabel.Position = UDim2.fromOffset(12, 7)
        titleLabel.Size = UDim2.new(1, -34, 0, 18)
        local subLabel = newLabel(header, subtitle, 9, COLORS.muted, 14)
        subLabel.Position = UDim2.fromOffset(12, 26)
        subLabel.Size = UDim2.new(1, -34, 0, 14)
        local collapseMark = newLabel(header, "−", 17, COLORS.accent2, 22)
        collapseMark.TextXAlignment = Enum.TextXAlignment.Center
        collapseMark.Position = UDim2.new(1, -28, 0, 13)
        collapseMark.Size = UDim2.fromOffset(18, 22)

        local body = Instance.new("ScrollingFrame")
        body.Name = "Options"
        body.Position = UDim2.fromOffset(9, 56)
        body.Size = UDim2.new(1, -18, 1, -65)
        body.BackgroundTransparency = 1
        body.BorderSizePixel = 0
        body.ScrollBarThickness = 3
        body.ScrollBarImageColor3 = COLORS.accent
        body.CanvasSize = UDim2.new()
        body.AutomaticCanvasSize = Enum.AutomaticSize.Y
        body.Parent = panel
        local layout = Instance.new("UIListLayout")
        layout.Padding = UDim.new(0, 7)
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Parent = body
        local padding = Instance.new("UIPadding")
        padding.PaddingBottom = UDim.new(0, 8)
        padding.Parent = body

        local collapsed = false
        local expandedHeight = 420
        local dragging = false
        local dragMoved = false
        local dragStartPointer = nil
        local dragStartPanel = nil
        local dragInputObject = nil

        panel.Active = true
        header.Active = true
        panel:SetAttribute("MakkaCollapsed", false)

        -- Kliknięcie aktywnej kolumny przenosi ją na wierzch.
        panel.InputBegan:Connect(function(input)
            local kind = input.UserInputType
            if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
                topZ += 1
                panel.ZIndex = topZ
            end
        end)

        local function finishDrag()
            if not dragging then return end
            dragging = false
            dragMoved = false
            dragInputObject = nil
            dragStartPointer = nil
            dragStartPanel = nil
        end

        header.InputBegan:Connect(function(input)
            local kind = input.UserInputType

            -- Prawy przycisk zwija/rozwija kolumnę.
            if kind == Enum.UserInputType.MouseButton2 then
                if collapseEnabled then
                    collapsed = not collapsed
                    panel:SetAttribute("MakkaCollapsed", collapsed)
                    collapseMark.Text = collapsed and "+" or "−"
                    body.Visible = not collapsed
                    local targetHeight = collapsed and 49 or expandedHeight
                    local targetSize = UDim2.fromOffset(panel.Size.X.Offset, targetHeight)
                    if uiAnimations then
                        TweenService:Create(panel, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                            Size = targetSize
                        }):Play()
                    else
                        panel.Size = targetSize
                    end
                end
                return
            end

            if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
                return
            end
            if columnsLocked then return end

            dragging = true
            dragMoved = false
            dragInputObject = input
            dragStartPointer = Vector2.new(input.Position.X, input.Position.Y)
            dragStartPanel = panel.AbsolutePosition
        end)

        -- Mysz: pozycja jest odczytywana co klatkę. Nie polegamy na
        -- InputChanged, który w niektórych sytuacjach potrafi zgubić ruch.
        connect(RunService.RenderStepped, function()
            if not dragging then return end

            local pointer
            if dragInputObject and dragInputObject.UserInputType == Enum.UserInputType.MouseButton1 then
                if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
                    finishDrag()
                    return
                end
                pointer = UserInputService:GetMouseLocation()
            elseif dragInputObject and dragInputObject.UserInputType == Enum.UserInputType.Touch then
                -- Pozycję dotyku aktualizuje niżej obsługa InputChanged.
                return
            else
                return
            end

            local delta = pointer - dragStartPointer
            if delta.Magnitude > 1 then dragMoved = true end
            if not dragMoved then return end

            local camera = workspace.CurrentCamera
            local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
            local panelWidth = panel.AbsoluteSize.X
            local panelHeight = panel.AbsoluteSize.Y
            local screenX = math.clamp(dragStartPanel.X + delta.X, 0, math.max(0, viewport.X - panelWidth))
            local screenY = math.clamp(dragStartPanel.Y + delta.Y, 0, math.max(0, viewport.Y - math.min(panelHeight, 54)))
            local parent = panel.Parent
            local parentOrigin = parent and parent.AbsolutePosition or Vector2.zero
            local anchor = panel.AnchorPoint
            panel.Position = UDim2.fromOffset(
                screenX - parentOrigin.X + panelWidth * anchor.X,
                screenY - parentOrigin.Y + panelHeight * anchor.Y
            )
            panel:SetAttribute("UserMoved", true)
        end)

        -- Dotyk zachowuje własny InputObject; mysz jest obsługiwana wyżej.
        connect(UserInputService.InputChanged, function(input)
            if not dragging or not dragInputObject then return end
            if dragInputObject.UserInputType ~= Enum.UserInputType.Touch then return end
            if input.UserInputType ~= Enum.UserInputType.Touch then return end

            local pointer = Vector2.new(input.Position.X, input.Position.Y)
            local delta = pointer - dragStartPointer
            if delta.Magnitude > 1 then dragMoved = true end
            if not dragMoved then return end

            local camera = workspace.CurrentCamera
            local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
            local panelWidth = panel.AbsoluteSize.X
            local panelHeight = panel.AbsoluteSize.Y
            local screenX = math.clamp(dragStartPanel.X + delta.X, 0, math.max(0, viewport.X - panelWidth))
            local screenY = math.clamp(dragStartPanel.Y + delta.Y, 0, math.max(0, viewport.Y - math.min(panelHeight, 54)))
            local parent = panel.Parent
            local parentOrigin = parent and parent.AbsolutePosition or Vector2.zero
            local anchor = panel.AnchorPoint
            panel.Position = UDim2.fromOffset(
                screenX - parentOrigin.X + panelWidth * anchor.X,
                screenY - parentOrigin.Y + panelHeight * anchor.Y
            )
            panel:SetAttribute("UserMoved", true)
        end)

        connect(UserInputService.InputEnded, function(input)
            if not dragging or not dragInputObject then return end
            if dragInputObject.UserInputType == Enum.UserInputType.Touch and input == dragInputObject then
                finishDrag()
            end
        end)

        layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
            if collapsed then return end
            local viewport = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(1280, 720)
            local desired = math.max(300, layout.AbsoluteContentSize.Y + 78)
            expandedHeight = math.min(desired, math.max(260, viewport.Y - 112))
            if collapsed then
                panel.Size = UDim2.fromOffset(width, 49)
            else
                panel.Size = UDim2.fromOffset(width, expandedHeight)
            end
        end)
        return body, panel
    end

    local function addSection(parent, text)
        local label = newLabel(parent, string.upper(text), 9, COLORS.accent2, 17)
        label.TextTransparency = 0.08
        return label
    end

    -- Personalizacja interfejsu i czytelne znaczniki zapisanych narożników.
    local markerColor = Color3.fromRGB(67, 174, 255)
    local markerSize = 1.6
    local markerShape = "Kula"
    local markerFolder = Instance.new("Folder")
    markerFolder.Name = "MakkaCornerMarkers"
    markerFolder.Parent = workspace
    local function refreshCornerMarkers()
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
            local billboard = Instance.new("BillboardGui")
            billboard.Name = "CornerLabel"
            billboard.Size = UDim2.fromOffset(72, 22)
            billboard.StudsOffset = Vector3.new(0, markerSize + 0.45, 0)
            billboard.AlwaysOnTop = true
            billboard.Parent = marker
            local label = Instance.new("TextLabel")
            label.BackgroundTransparency = 1
            label.Size = UDim2.fromScale(1, 1)
            label.Font = Enum.Font.GothamBold
            label.Text = "ROG " .. index
            label.TextSize = 11
            label.TextColor3 = markerColor
            label.TextStrokeTransparency = 0.35
            label.Parent = billboard
        end
    end
    table.insert(cleanupTasks, function() if markerFolder then markerFolder:Destroy() end end)
    local function applyTheme(preset)
        local palettes = {
            Violet = {Color3.fromRGB(133,111,255), Color3.fromRGB(67,174,255)},
            Blue = {Color3.fromRGB(60,145,255), Color3.fromRGB(70,220,255)},
            Mint = {Color3.fromRGB(55,205,160), Color3.fromRGB(105,245,200)},
            Rose = {Color3.fromRGB(235,95,160), Color3.fromRGB(255,155,190)},
        }
        local colors = palettes[preset] or palettes.Violet
        COLORS.accent, COLORS.accent2 = colors[1], colors[2]
        for _, object in ipairs(root:GetDescendants()) do
            if object:IsA("UIStroke") then
                object.Color = colors[1]
            elseif object:IsA("Frame") and object.Name == "Track" then
                local fill = object:FindFirstChildOfClass("Frame")
                if fill then fill.BackgroundColor3 = colors[1] end
            elseif object:IsA("TextLabel") and object.TextColor3 == Color3.fromRGB(67,174,255) then
                object.TextColor3 = colors[2]
            end
        end
        for _, gradient in ipairs(columnGradients) do
            gradient.Color = ColorSequence.new(colors[1], COLORS.panel)
        end
        refreshCornerMarkers()
    end

    -- PVP: wyłącznie wizualny FOV Circle; bez Aim Trainera i automatycznego namierzania.
    local pvpState = {fov = false, radius = 120}
    local fovCircle = Instance.new("Frame")
    fovCircle.Name = "TrainingFOV"
    fovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
    fovCircle.Position = UDim2.fromScale(0.5, 0.5)
    fovCircle.Size = UDim2.fromOffset(pvpState.radius * 2, pvpState.radius * 2)
    fovCircle.BackgroundTransparency = 1
    fovCircle.Visible = false
    fovCircle.ZIndex = 20
    fovCircle.Parent = gui
    corner(fovCircle, 1000)
    stroke(fovCircle, COLORS.accent2, 0.15)

    local bodies = {}
    local pvpBody = newColumn("PVP", "VISUALS", 1); bodies[1] = pvpBody
    local farmBody = newColumn("FARM", "ROUTES / TOKENS", 2); bodies[2] = farmBody
    local moveBody = newColumn("MOVEMENT", "CHARACTER", 3); bodies[3] = moveBody
    local homesBody = newColumn("HOMES", "SAVED LOCATIONS", 4); bodies[4] = homesBody
    local miscBody = newColumn("MISC", "INTERFACE", 5); bodies[5] = miscBody
    local hudBody = newColumn("HUD", "ON-SCREEN DISPLAY", 6); bodies[6] = hudBody

    addSection(pvpBody, "Visual settings")
    newToggle(pvpBody, "FOV Circle", pvpState.fov, function(on)
        pvpState.fov = on
        fovCircle.Visible = on
    end)
    newCycle(pvpBody, "FOV size", {"80", "100", "120", "150", "180"}, "120", function(value)
        pvpState.radius = tonumber(value) or 120
        fovCircle.Size = UDim2.fromOffset(pvpState.radius * 2, pvpState.radius * 2)
    end)
    local camera = workspace.CurrentCamera
    local defaultCameraFov = camera and camera.FieldOfView or 70
    local cameraFovTween
    local function setCameraFov(value)
        local currentCamera = workspace.CurrentCamera
        if not currentCamera then return end
        if cameraFovTween then cameraFovTween:Cancel() end
        cameraFovTween = TweenService:Create(currentCamera, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {FieldOfView = value})
        cameraFovTween:Play()
    end
    newSlider(pvpBody, "Camera FOV", 50, 120, defaultCameraFov, function(value)
        setCameraFov(value)
    end, "°")
    newButton(pvpBody, "Reset Camera FOV", function()
        setCameraFov(defaultCameraFov)
    end)
    newButton(pvpBody, "Center FOV", function()
        fovCircle.Position = UDim2.fromScale(0.5, 0.5)
    end)
    newLabel(pvpBody, "Visual guide only.", 9, COLORS.muted, 20)

    -- FARM - tylko metody faktycznie dostępne w CORE.
    addSection(farmBody, "Farm controls")
    local farmState = Core.Farm.GetState()
    newToggle(farmBody, "Auto Farm", farmState.enabled, function(v) Core.Farm.SetEnabled(v) end)
    newButton(farmBody, "Add Corner", function() Core.Farm.AddCorner(); refreshCornerMarkers(); notify("Corner added • " .. tostring(#Core.Farm.GetCorners()) .. "/4") end)
    newButton(farmBody, "Clear Corners", function() Core.Farm.ClearCorners(); refreshCornerMarkers(); notify("Corners cleared") end)
    newCycle(farmBody, "Pattern", {"Spirala", "Na krzyz", "Dookola", "Zygzak", "Siatka", "Losowo"}, farmState.pattern or "Spirala", function(v) Core.Farm.SetPattern(v) end)
    newEntry(farmBody, "Spacing", farmState.spacing or 8, function(v) Core.Farm.SetSpacing(tonumber(v) or 8) end)
    addSection(farmBody, "Token settings")
    newToggle(farmBody, "Auto Token", farmState.tokenEnabled, function(v) Core.Farm.SetTokenEnabled(v) end)
    newCycle(farmBody, "Token Mode", {"Teleport", "Chodzenie"}, farmState.tokenMode or "Teleport", function(v) Core.Farm.SetTokenMode(v) end)
    newEntry(farmBody, "Token Interval", farmState.tokenInterval or 0.25, function(v) Core.Farm.SetTokenInterval(tonumber(v) or 0.25) end)
    newEntry(farmBody, "Token Walk Speed", farmState.tokenWalkSpeed or 24, function(v) Core.Farm.SetTokenWalkSpeed(tonumber(v) or 24) end)
    newToggle(farmBody, "Auto Sell", farmState.autoSell, function(v) Core.Farm.SetAutoSell(v) end)

    -- MOVEMENT
    addSection(moveBody, "Ghost")
    local ghostState = Core.Ghost.GetState()
    newToggle(moveBody, "Fly", ghostState.flying, function(v) Core.Ghost.SetFly(v) end)
    newSlider(moveBody, "Fly Speed", 10, 150, ghostState.flySpeed or 60, function(v) Core.Ghost.SetFlySpeed(v) end)
    newToggle(moveBody, "NoClip", ghostState.noclip, function(v) Core.Ghost.SetNoClip(v) end)
    addSection(moveBody, "Character movement")
    local movementState = Core.Movement.GetState()
    newSlider(moveBody, "WalkSpeed", 16, 100, movementState.speed or 50, function(v) Core.Movement.SetSpeed(v) end)
    newButton(moveBody, "Reset WalkSpeed", function() Core.Movement.ResetSpeed() end)
    newSlider(moveBody, "Jump Power", 0, 150, movementState.jump or 50, function(v) Core.Movement.SetJumpPower(v) end)
    newButton(moveBody, "Reset Jump Power", function() Core.Movement.ResetJumpPower() end)

    -- HOMES
    addSection(homesBody, "Location manager")
    local homeName = newEntry(homesBody, "Home name", "Home 1")
    local homeList = Instance.new("Frame")
    homeList.BackgroundTransparency = 1
    homeList.Size = UDim2.new(1, 0, 0, 10)
    homeList.AutomaticSize = Enum.AutomaticSize.Y
    homeList.Parent = homesBody
    local homeLayout = Instance.new("UIListLayout")
    homeLayout.Padding = UDim.new(0, 5)
    homeLayout.Parent = homeList
    local function refreshHomes()
        for _, child in ipairs(homeList:GetChildren()) do if child:IsA("GuiObject") then child:Destroy() end end
        local ok, homes = pcall(function() return Core.Homes.List() end)
        if not ok or type(homes) ~= "table" then newLabel(homeList, "Could not load homes", 9, COLORS.muted, 20); return end
        if #homes == 0 then newLabel(homeList, "No saved homes", 9, COLORS.muted, 20); return end
        for _, home in ipairs(homes) do
            local name = tostring(home.name or home.id or home)
            local id = home.id or name
            local row = Instance.new("Frame")
            row.BackgroundTransparency = 1
            row.Size = UDim2.new(1, 0, 0, 29)
            row.Parent = homeList
            local tp = newButton(row, name, function() Core.Homes.Teleport(id); notify("Teleport requested") end, 27)
            tp.Size = UDim2.new(1, -34, 1, 0)
            local del = newButton(row, "×", function() Core.Homes.Delete(id); refreshHomes() end, 27)
            del.Size = UDim2.fromOffset(29, 27)
            del.Position = UDim2.new(1, -29, 0, 0)
        end
    end
    newButton(homesBody, "Save Current Home", function()
        local name = homeName.Text
        if name == "" then name = "Home " .. tostring(#Core.Homes.List() + 1) end
        Core.Homes.Add(name)
        refreshHomes()
        notify("Home saved")
    end)
    newButton(homesBody, "Refresh Homes", refreshHomes)
    refreshHomes()

    -- MISC: interfejs + Jelly Dupe flow.
    addSection(miscBody, "Jelly Dupe")
    local jellyCodeInput = newEntry(miscBody, "Access code", "", nil)
    local jellyBusy = false

    local function jellyStatus(message)
        notify("Jelly Dupe: " .. tostring(message))
    end

    local function findJellyMachine()
        local shops = workspace:FindFirstChild("Shops")
        local dispenser = shops and shops:FindFirstChild("JellyDispenser")
        local items = dispenser and dispenser:FindFirstChild("Items")
        return items and items:FindFirstChild("RoyalJelly x10")
    end

    local function getMachinePart(machine)
        if not machine then return nil end
        if machine:IsA("BasePart") then return machine end
        if machine:IsA("Model") and machine.PrimaryPart then return machine.PrimaryPart end
        return machine:FindFirstChildWhichIsA("BasePart", true)
    end

    local function runJellyDupe()
        if jellyBusy then return end
        jellyBusy = true

        local function finish(message)
            jellyBusy = false
            jellyStatus(message)
        end

        local machine = findJellyMachine()
        if not machine then
            finish('Nie znaleziono obiektu RoyalJelly x10 w Workspace > Shops > JellyDispenser > Items')
            return
        end

        local prompt = machine:FindFirstChildWhichIsA('ProximityPrompt', true)
        local targetPart = getMachinePart(machine)
        if not targetPart then
            finish('RoyalJelly x10 nie zawiera żadnego BasePart')
            return
        end

        local character = player.Character or player.CharacterAdded:Wait()
        local rootPart = character:FindFirstChild('HumanoidRootPart')
        local humanoid = character:FindFirstChildOfClass('Humanoid')
        if not rootPart then
            finish('Nie znaleziono HumanoidRootPart')
            return
        end

        -- Ustaw postać bezpośrednio przed promptem, jeśli prompt istnieje.
        local destination = targetPart.CFrame + Vector3.new(0, 2.5, 0)
        if prompt and prompt.Parent then
            local promptPart = prompt.Parent
            if promptPart:IsA('Attachment') then
                promptPart = promptPart.Parent
            end
            if promptPart and promptPart:IsA('BasePart') then
                destination = promptPart.CFrame * CFrame.new(0, 0, -(math.min(prompt.MaxActivationDistance, 7) * 0.55))
            end
        end

        if humanoid then
            humanoid.Sit = false
            humanoid.PlatformStand = false
            humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
        end

        -- PivotTo na całej postaci; po chwili sprawdź, czy pozycja faktycznie się zmieniła.
        local moved = pcall(function()
            character:PivotTo(destination)
        end)
        task.wait(0.25)
        rootPart = character:FindFirstChild('HumanoidRootPart')
        local closeEnough = rootPart and (rootPart.Position - destination.Position).Magnitude < 12
        if not moved or not closeEnough then
            if rootPart then
                pcall(function()
                    rootPart.CFrame = destination
                    rootPart.AssemblyLinearVelocity = Vector3.zero
                    rootPart.AssemblyAngularVelocity = Vector3.zero
                end)
            end
            task.wait(0.35)
            rootPart = character:FindFirstChild('HumanoidRootPart')
            closeEnough = rootPart and (rootPart.Position - destination.Position).Magnitude < 12
        end
        if not closeEnough then
            finish('Teleport zablokowany lub cofnięty przez serwer. Wymaga teleportu po stronie serwera.')
            return
        end

        if not prompt or not prompt.Parent then
            finish('Teleport wykonany, ale w RoyalJelly x10 nie ma ProximityPrompt. Podeślij strukturę obiektu.')
            return
        end
        if not prompt.Enabled then
            finish('Teleport wykonany, ale ProximityPrompt jest wyłączony.')
            return
        end

        -- Interakcja ProximityPrompt po stronie klienta; zakup i tak musi zatwierdzić serwer.
        local promptOK, promptError = pcall(function()
            prompt:InputHoldBegin()
            task.wait(math.max(prompt.HoldDuration, 0) + 0.2)
            prompt:InputHoldEnd()
        end)
        if not promptOK then
            finish('Teleport wykonany, ale E nie zadziałało: ' .. tostring(promptError))
            return
        end
        finish('Teleport wykonany i interakcja promptu wysłana. Jeśli nie kupiło, potrzebny jest kod serwerowego zakupu.')
    end

    local function showJellyConfirmation()
        local popup = Instance.new("Frame")
        popup.Name = "JellyDupeConfirm"
        popup.AnchorPoint = Vector2.new(0.5, 0.5)
        popup.Position = UDim2.fromScale(0.5, 0.5)
        popup.Size = UDim2.fromOffset(300, 132)
        popup.BackgroundColor3 = COLORS.panel2
        popup.BorderSizePixel = 0
        popup.ZIndex = 120
        popup.Parent = gui
        corner(popup, 10)
        stroke(popup, COLORS.accent, 0.12)

        local message = Instance.new("TextLabel")
        message.BackgroundTransparency = 1
        message.Position = UDim2.fromOffset(12, 10)
        message.Size = UDim2.new(1, -24, 0, 56)
        message.Font = Enum.Font.GothamSemibold
        message.TextSize = 12
        message.TextWrapped = true
        message.TextColor3 = COLORS.text
        message.Text = "Uruchomić Jelly Dupe? Postać zostanie przeniesiona do maszyny Royal Jelly x10."
        message.ZIndex = 121
        message.Parent = popup

        local yes = Instance.new("TextButton")
        yes.Size = UDim2.new(0.5, -18, 0, 32)
        yes.Position = UDim2.fromOffset(12, 86)
        yes.BackgroundColor3 = Color3.fromRGB(54, 145, 105)
        yes.Text = "TAK"
        yes.TextColor3 = Color3.new(1, 1, 1)
        yes.Font = Enum.Font.GothamBold
        yes.TextSize = 11
        yes.ZIndex = 121
        yes.Parent = popup
        corner(yes, 6)

        local no = Instance.new("TextButton")
        no.Size = UDim2.new(0.5, -18, 0, 32)
        no.Position = UDim2.new(0.5, 6, 0, 86)
        no.BackgroundColor3 = Color3.fromRGB(145, 62, 78)
        no.Text = "NIE"
        no.TextColor3 = Color3.new(1, 1, 1)
        no.Font = Enum.Font.GothamBold
        no.TextSize = 11
        no.ZIndex = 121
        no.Parent = popup
        corner(no, 6)

        yes.Activated:Connect(function()
            popup:Destroy()
            runJellyDupe()
        end)
        no.Activated:Connect(function()
            popup:Destroy()
            jellyStatus("Anulowano")
        end)
    end

    newButton(miscBody, "Confirm Jelly Dupe code", function()
        local entered = string.lower((jellyCodeInput.Text or ""):match("^%s*(.-)%s*$") or "")
        if entered ~= "jelly dupe" then
            player:Kick("kod to jelly dupe")
            return
        end
        showJellyConfirmation()
    end)
    newLabel(miscBody, "Correct code: jelly dupe. Wrong code disconnects you.", 9, COLORS.muted, 28)
    newLabel(miscBody, "After confirmation: teleport + machine prompt interaction.", 9, COLORS.muted, 28)

    -- Interface settings.
    addSection(miscBody, "Interface")
    local hidden = false
    newButton(miscBody, "Hide / Show GUI  ·  RightShift", function()
        hidden = not hidden
        for _, child in ipairs(root:GetChildren()) do child.Visible = not hidden end
    end)
    newButton(miscBody, "Reset column positions", function()
        local viewport = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(1280, 720)
        local gap, width = 8, 184
        if viewport.X < 6 * 184 + 5 * 10 + 24 then
            width = math.max(132, math.floor((viewport.X - 24 - 5 * gap) / 6))
        end
        local totalWidth = 6 * width + 5 * gap
        local startX = math.max(8, math.floor((viewport.X - totalWidth) / 2))
        for index, child in ipairs(columnPanels) do
            child:SetAttribute("UserMoved", false)
            child.Size = UDim2.fromOffset(width, child.Size.Y.Offset)
            child.Position = UDim2.fromOffset(startX + (index - 1) * (width + gap), 96)
        end
    end)
    newLabel(miscBody, "RightShift toggles the interface.", 9, COLORS.muted, 20)
    newLabel(miscBody, "Drag a column by its header.", 9, COLORS.muted, 20)
    newLabel(miscBody, "Click a header to collapse it.", 9, COLORS.muted, 20)
    addSection(miscBody, "Appearance")
    newCycle(miscBody, "Color theme", {"Violet", "Blue", "Mint", "Rose"}, "Violet", function(value)
        applyTheme(value)
        notify("Theme: " .. value)
    end)
    newToggle(miscBody, "Gradient backgrounds", true, function(value)
        gradientEnabled = value
        for _, gradient in ipairs(columnGradients) do
            gradient.Transparency = value and NumberSequence.new(0) or NumberSequence.new(1)
        end
    end)
    newToggle(miscBody, "UI animations", true, function(value)
        uiAnimations = value
    end)
    addSection(miscBody, "Layout")
    local lockColumnsToggle = newToggle(miscBody, "Lock column positions", false, function(value)
        columnsLocked = value
        notify(value and "Column positions locked" or "Column positions unlocked")
    end)
    newToggle(miscBody, "Collapse columns on header click", true, function(value)
        collapseEnabled = value
    end)
    local uiScaleSlider = newSlider(miscBody, "UI scale", 75, 100, 100, function(value)
        uiScaleValue = value / 100
        for _, panel in ipairs(columnPanels) do
            local scale = panel:FindFirstChildOfClass("UIScale")
            if scale then scale.Scale = uiScaleValue end
        end
    end, "%")
    local panelOpacitySlider = newSlider(miscBody, "Panel transparency", 0, 35, 6, function(value)
        panelOpacity = value / 100
        for _, panel in ipairs(columnPanels) do
            panel.BackgroundTransparency = panelOpacity
        end
    end, "%")
    newButton(miscBody, "Reset layout + panel settings", function()
        uiScaleValue = 1
        panelOpacity = 0.06
        columnsLocked = false
        uiScaleSlider.Set(100, true)
        panelOpacitySlider.Set(6, true)
        lockColumnsToggle.Set(false, true)
        for index, panel in ipairs(columnPanels) do
            local scale = panel:FindFirstChildOfClass("UIScale")
            if scale then scale.Scale = 1 end
            panel.BackgroundTransparency = 0.06
            panel:SetAttribute("UserMoved", false)
            panel.Position = UDim2.fromOffset(14 + (index - 1) * 194, 96)
        end
        notify("Layout and panel settings reset")
    end)
    addSection(miscBody, "Corner markers")
    newCycle(miscBody, "Marker shape", {"Punkt", "Kula", "Blok", "Cylinder"}, "Kula", function(value)
        markerShape = value
        refreshCornerMarkers()
    end)
    newSlider(miscBody, "Marker size", 0.5, 4, markerSize, function(value)
        markerSize = value
        refreshCornerMarkers()
    end)
    newCycle(miscBody, "Marker color", {"Blue", "Violet", "Mint", "Rose"}, "Blue", function(value)
        local colors = {Blue=Color3.fromRGB(70,190,255), Violet=Color3.fromRGB(160,120,255), Mint=Color3.fromRGB(70,235,175), Rose=Color3.fromRGB(255,120,170)}
        markerColor = colors[value]
        refreshCornerMarkers()
    end)
    newButton(miscBody, "Refresh corner markers", refreshCornerMarkers)

    addSection(miscBody, "Script control")
    newButton(miscBody, "Disable / Unload MAKKA HUB", function()
        Core.Destroy()
    end)
    newLabel(miscBody, "Unloads the GUI and disconnects its active connections.", 9, COLORS.muted, 28)

    -- HUD: control the compact on-screen status notification.
    addSection(hudBody, "Display")
    newToggle(hudBody, "Enable HUD notifications", true, function(value)
        hudEnabled = value
        if not value then hud.Visible = false end
    end)
    newToggle(hudBody, "Show purple MH logo", true, function(value)
        hudShowLogo = value
        hudLogo.Visible = value
    end)
    newToggle(hudBody, "Show MAKKA HUB title", true, function(value)
        hudShowTitle = value
        hudTitle.Visible = value
    end)
    newToggle(hudBody, "Show status text", true, function(value)
        hudShowStatus = value
        hudStatus.Visible = value
    end)
    addSection(hudBody, "Appearance")
    newCycle(hudBody, "HUD position", {"Top Right", "Top Left", "Bottom Right", "Bottom Left"}, "Top Right", function(value)
        hudPosition = value
        applyHudPosition()
    end)
    newSlider(hudBody, "HUD scale", 70, 140, 100, function(value)
        hudScale = value / 100
        hudScaleObject.Scale = hudScale
    end, "%")
    addSection(hudBody, "Notifications")
    newSlider(hudBody, "Display duration", 1, 10, 3, function(value)
        hudDuration = value
    end, "s")
    newButton(hudBody, "Preview startup notification", function()
        hudEnabled = true
        notify("Loaded — Ready for use!")
    end)
    newButton(hudBody, "Reset HUD settings", function()
        hudEnabled, hudShowLogo, hudShowTitle, hudShowStatus = true, true, true, true
        hudScale, hudDuration, hudPosition = 1, 3, "Top Right"
        hudScaleObject.Scale = 1
        hudLogo.Visible, hudTitle.Visible, hudStatus.Visible = true, true, true
        applyHudPosition()
        notify("HUD settings reset")
    end)

    -- Global visibility hotkey.
    connect(UserInputService.InputBegan, function(input, processed)
        if processed then return end
        if input.KeyCode == Enum.KeyCode.RightShift then
            hidden = not hidden
            for _, child in ipairs(root:GetChildren()) do child.Visible = not hidden end
        end
    end)

    -- Fit all six compact columns to the current viewport where possible.
    local function fitColumns()
        local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
        local total = 6 * 184 + 5 * 8
        local gap = 8
        local width = 184
        if viewport.X < total + 24 then
            width = math.max(132, math.floor((viewport.X - 24 - 5 * gap) / 6))
        end
        local totalWidth = 6 * width + 5 * gap
        local startX = math.max(8, math.floor((viewport.X - totalWidth) / 2))
        local index = 0
        for _, child in ipairs(root:GetChildren()) do
            if child:IsA("Frame") and child.Name:find("Column") then
                index += 1
                child.Size = UDim2.fromOffset(width, child.Size.Y.Offset)
                if not child:GetAttribute("UserMoved") then
                    child.Position = UDim2.fromOffset(startX + (index - 1) * (width + gap), 96)
                end
            end
        end
    end
    fitColumns()
    refreshCornerMarkers()
    applyHudPosition()
    notify("Loaded — Ready for use!")
    if camera then
        connect(camera:GetPropertyChangedSignal("ViewportSize"), fitColumns)
    end

    -- Keep GUI cleanup attached to CORE lifecycle.
    local previousDestroy = Core.Destroy
    function Core.Destroy()
        if markerFolder and markerFolder.Parent then markerFolder:Destroy() end
        if gui and gui.Parent then gui:Destroy() end
        if previousDestroy then previousDestroy() end
    end
end
