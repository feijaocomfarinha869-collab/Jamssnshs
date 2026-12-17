--Ghost Hub Admin

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local HubRuntime = PlayerGui:FindFirstChild("GhostHubRuntime")
if not HubRuntime then return end

local genv = (getgenv and getgenv()) or _G
if genv.GhostConns then
    for _, c in ipairs(genv.GhostConns) do pcall(function() c:Disconnect() end) end
end
genv.GhostConns = {}
local function track(c)
    table.insert(genv.GhostConns, c)
    return c
end

pcall(function()
    local old = CoreGui:FindFirstChild("GhostHubAdmin")
    if old then old:Destroy() end
end)

local WHITELIST = {
    ["fantasma1l40"] = true,
    ["Name"] = true,
}

local function hasAccess(plr)
    return plr ~= nil and WHITELIST[plr.Name:lower()] == true
end

local CanUse = hasAccess(LocalPlayer)
local function panelActive()
    return HubRuntime.Parent == PlayerGui
end

local WindUI
local Version = "1.4.0"

local ok, res = pcall(function()
    local url = "https://github.com/Footagesus/WindUI/releases/download/" .. Version .. "/main.lua"
    return loadstring(game:HttpGet(url, true))()
end)

if not (ok and res) then return end
WindUI = res

local Window
local function notify(title, content)
    pcall(function()
        WindUI:Notify({ Title = title, Content = content, Duration = 3 })
    end)
end

local function notifyDenied()
    notify("Sem acesso", "Usuario fora da whitelist.")
end

local registeredDropdowns = {}
local function registerDropdown(d) table.insert(registeredDropdowns, d) end

local function getPlayersList()
    local list = {}
    for _, p in ipairs(Players:GetPlayers()) do list[#list + 1] = p.Name end
    table.sort(list)
    return list
end

local function updateAllDropdowns()
    local list = getPlayersList()
    for _, d in ipairs(registeredDropdowns) do
        pcall(function()
            if d.Refresh then d:Refresh(list)
            elseif d.SetValues then d:SetValues(list)
            elseif d.Set then d:Set(list)
            elseif d.UpdateValues then d:UpdateValues(list) end
        end)
    end
end

local refreshQueued = false
local function queueRefresh()
    if refreshQueued then return end
    refreshQueued = true
    task.delay(0.6, function()
        refreshQueued = false
        updateAllDropdowns()
    end)
end
track(Players.PlayerAdded:Connect(queueRefresh))
track(Players.PlayerRemoving:Connect(queueRefresh))

local TargetName = LocalPlayer.Name
local originalMovement
local CASTIGO_PLAYERS = {}
local JAILED_PLAYERS = {}
local loopSitActive, loopSitThread
local loopKillActive, loopKillThread
local isTeleportingBackrooms = false
local previousBackroomsCFrame
local cacheCuts, cacheShrine

local SUK_AUDIO = "rbxassetid://9114239283"
local SUK_CUT_ID = 18618934824
local SUK_SHRINE_ID = 16303278003
local sukBusy = false
local sukAbort = false
local SUK_ACCEPT = true
local SUK_DMG_PCT = 0.5

local gojoBusy = false
local gojoAbort = false
local gojoCdEnd = 0
local gojoToken = 0

local GOJO_COOLDOWN = 20
local GOJO_HOLD = 9.5
local GOJO_HOLE_STUDS = 150
local GOJO_SOUND = "rbxassetid://6667923288"
local GOJO_COSMOS_SKY = "108682468477856"
local GOJO_ANIM = "rbxassetid://15489784732"
local gojoLow = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local GOJO_WHITE = Color3.new(1, 1, 1)
local GOJO_CYAN = Color3.fromRGB(150, 220, 255)
local GOJO_OLIVE = Color3.fromRGB(128, 128, 0)
local GOJO_LIGHT_KEYS = { "Ambient", "OutdoorAmbient", "Brightness", "ClockTime", "FogColor", "FogStart", "FogEnd", "ExposureCompensation" }
local GOJO_SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local GOJO_RAINBOW = ColorSequence.new({
    ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 255, 255)),
    ColorSequenceKeypoint.new(0.15, Color3.fromRGB(255, 220, 150)),
    ColorSequenceKeypoint.new(0.30, Color3.fromRGB(190, 255, 170)),
    ColorSequenceKeypoint.new(0.45, Color3.fromRGB(140, 220, 255)),
    ColorSequenceKeypoint.new(0.60, Color3.fromRGB(170, 140, 255)),
    ColorSequenceKeypoint.new(0.75, Color3.fromRGB(255, 160, 220)),
    ColorSequenceKeypoint.new(1.00, Color3.fromRGB(255, 255, 255)),
})

local function sendChatMessage(msg)
    pcall(function()
        if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
            local channels = TextChatService:FindFirstChild("TextChannels")
            local general = channels and channels:FindFirstChild("RBXGeneral")
            if general then general:SendAsync(msg) return end
        end
        local chatEvents = ReplicatedStorage:FindFirstChild("DefaultChatSystemChatEvents")
        local sayReq = chatEvents and chatEvents:FindFirstChild("SayMessageRequest")
        if sayReq then sayReq:FireServer(msg, "All") end
    end)
end

local function SendSlashCommand(command, targetName)
    local msg = "/" .. tostring(command)
    if targetName and targetName ~= "" then msg = msg .. " " .. tostring(targetName) end
    sendChatMessage(msg)
end

local function getLocalHumanoid()
    local c = LocalPlayer.Character
    return c and c:FindFirstChildOfClass("Humanoid")
end

local function getLocalRoot()
    local c = LocalPlayer.Character
    return c and c:FindFirstChild("HumanoidRootPart")
end

local function hasTarget()
    return TargetName ~= nil and TargetName ~= ""
end

local function resetLocalPlayer()
    local h = getLocalHumanoid()
    if h then h.Health = 0 end
end

local function kickLocalPlayer()
    pcall(function() LocalPlayer:Kick("Removido.") end)
end

local function flingLocalPlayer()
    local hrp = getLocalRoot()
    if not hrp then return end
    local bv = Instance.new("BodyVelocity")
    bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
    bv.Velocity = Vector3.new(0, 1000, 0)
    bv.Parent = hrp
    Debris:AddItem(bv, 1)
end

local function bringToSender(senderName)
    local sender = Players:FindFirstChild(senderName)
    local myRoot = getLocalRoot()
    local sRoot = sender and sender.Character and sender.Character:FindFirstChild("HumanoidRootPart")
    if myRoot and sRoot then
        myRoot.CFrame = sRoot.CFrame * CFrame.new(0, 0, 3)
    end
end

local function killPlusPlayer(targetPlayer)
    local tp = targetPlayer or LocalPlayer
    local hrp = tp.Character and tp.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local pos = hrp.Position
    local parts = {}
    for i = 1, 5 do
        local part = Instance.new("Part")
        part.Name = "KillPlusPart_" .. i
        part.Size = Vector3.new(2, 2, 2)
        part.Position = pos + Vector3.new(math.random(-10, 10), -5, math.random(-10, 10))
        part.Anchored = true
        part.CanCollide = true
        part.Material = Enum.Material.Neon
        part.Color = Color3.fromRGB(255, 0, 0)
        part.Parent = workspace
        Debris:AddItem(part, 5)
        parts[i] = part
    end
    local hitOnce = false
    for _, part in ipairs(parts) do
        local dist = (pos - part.Position).Magnitude
        local dur = math.max(dist / 50, 0.05)
        local tw = TweenService:Create(part, TweenInfo.new(dur, Enum.EasingStyle.Linear), { Position = pos + Vector3.new(0, 1, 0) })
        part.Anchored = false
        tw:Play()
        local conn
        conn = part.Touched:Connect(function(hit)
            if hitOnce then return end
            if tp.Character and hit:IsDescendantOf(tp.Character) and hrp.Parent then
                hitOnce = true
                if conn then conn:Disconnect() end
                local bv = Instance.new("BodyVelocity")
                bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
                bv.Velocity = Vector3.new(math.random(-50, 50), 100, math.random(-50, 50))
                bv.Parent = hrp
                Debris:AddItem(bv, 0.5)
            end
        end)
    end
end

local function startLoopKill()
    if loopKillActive then return end
    loopKillActive = true
    loopKillThread = task.spawn(function()
        while loopKillActive and panelActive() do
            resetLocalPlayer()
            task.wait(0.4)
        end
        loopKillActive = false
        loopKillThread = nil
    end)
end

local function stopLoopKill()
    loopKillActive = false
    if loopKillThread then pcall(function() task.cancel(loopKillThread) end) loopKillThread = nil end
end

local function sitLocalPlayer()
    local h = getLocalHumanoid()
    if h then h.Sit = true end
end

local function startLoopSit()
    if loopSitActive then return end
    loopSitActive = true
    loopSitThread = task.spawn(function()
        while loopSitActive and panelActive() do
            local h = getLocalHumanoid()
            if h then h.Sit = true end
            task.wait(0.3)
        end
        loopSitActive = false
        loopSitThread = nil
    end)
end

local function stopLoopSit()
    loopSitActive = false
    if loopSitThread then pcall(function() task.cancel(loopSitThread) end) loopSitThread = nil end
    local h = getLocalHumanoid()
    if h then h.Sit = false end
end

local function runVerifyCheck()
    sendChatMessage("Ghost" .. tostring(math.random(1000, 9999)))
end

local function freezeLocalPlayer()
    local h = getLocalHumanoid()
    if not h then return end
    if not originalMovement then
        originalMovement = {
            WalkSpeed = h.WalkSpeed, JumpPower = h.JumpPower,
            JumpHeight = h.JumpHeight, UseJumpPower = h.UseJumpPower
        }
    end
    h.WalkSpeed, h.JumpPower, h.JumpHeight = 0, 0, 0
end

local function unfreezeLocalPlayer()
    local h = getLocalHumanoid()
    if not h then return end
    if originalMovement then
        h.UseJumpPower = originalMovement.UseJumpPower
        h.WalkSpeed = originalMovement.WalkSpeed
        h.JumpPower = originalMovement.JumpPower
        h.JumpHeight = originalMovement.JumpHeight
        originalMovement = nil
    else
        h.WalkSpeed, h.JumpPower, h.JumpHeight = 16, 50, 7.2
    end
end

local function CreateAndManageJail(player)
    if not player or not player.Character then return false end
    local old = workspace:FindFirstChild("Jail_" .. player.Name)
    if old then old:Destroy() end
    local jp = JAILED_PLAYERS[player.Name]
    if jp and jp.loop then task.cancel(jp.loop) end

    local hrp = player.Character:FindFirstChild("HumanoidRootPart")
    local hum = player.Character:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum then return false end

    local m = Instance.new("Model")
    m.Name = "Jail_" .. player.Name
    local s, p = 8, hrp.Position
    local t = {}
    for _, n in ipairs({ "Base", "Roof", "Wall1", "Wall2", "Wall3", "Wall4" }) do
        t[n] = Instance.new("Part", m)
        t[n].Material = Enum.Material.Neon
        t[n].Color = Color3.fromRGB(0, 0, 0)
        t[n].Transparency = 0.6
        t[n].Anchored = true
        t[n].CanCollide = true
    end
    t.Base.Size = Vector3.new(s, 0.5, s)
    t.Base.Position = p - Vector3.new(0, hum.HipHeight + 0.25, 0)
    t.Roof.Size = Vector3.new(s, 0.5, s)
    t.Roof.Position = t.Base.Position + Vector3.new(0, s, 0)
    t.Wall1.Size = Vector3.new(0.5, s, s)
    t.Wall1.Position = t.Base.Position + Vector3.new(s / 2, s / 2, 0)
    t.Wall2.Size = Vector3.new(0.5, s, s)
    t.Wall2.Position = t.Base.Position - Vector3.new(s / 2, -s / 2, 0)
    t.Wall3.Size = Vector3.new(s, s, 0.5)
    t.Wall3.Position = t.Base.Position + Vector3.new(0, s / 2, s / 2)
    t.Wall4.Size = Vector3.new(s, s, 0.5)
    t.Wall4.Position = t.Base.Position - Vector3.new(0, -s / 2, s / 2)
    m.Parent = workspace

    local c = t.Base.Position + Vector3.new(0, hum.HipHeight, 0)
    local l = task.spawn(function()
        while JAILED_PLAYERS[player.Name] and player.Parent and player.Character and player.Character.Parent do
            if player == LocalPlayer then
                local h = player.Character:FindFirstChild("HumanoidRootPart")
                if h and (h.Position - c).Magnitude > (s / 2) - 1 then
                    h.CFrame = CFrame.new(c)
                end
            end
            task.wait(0.2)
        end
    end)
    JAILED_PLAYERS[player.Name] = { loop = l }
    return true
end

local function RemoveJail(player)
    if not player then return false end
    local w = workspace:FindFirstChild("Jail_" .. player.Name)
    if w then w:Destroy() end
    local d = JAILED_PLAYERS[player.Name]
    if not d then return false end
    if d.loop then task.cancel(d.loop) end
    JAILED_PLAYERS[player.Name] = nil
    return true
end

local function CastigoPlayer(targetPlayer)
    if not targetPlayer or not targetPlayer.Character then return false end
    local old = CASTIGO_PLAYERS[targetPlayer.Name]
    if old then
        if old.jailModel and old.jailModel.Parent then old.jailModel:Destroy() end
        if old.loop then task.cancel(old.loop) end
    end

    local hrp = targetPlayer.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return false end

    local originalPosition = hrp.Position
    CASTIGO_PLAYERS[targetPlayer.Name] = { originalPosition = originalPosition }

    local castigoPosition = Vector3.new(1159, 1727, 421)
    local jailSize = 12
    local jailModel = Instance.new("Model")
    jailModel.Name = "Castigo_" .. targetPlayer.Name

    local parts = {}
    for _, n in ipairs({ "Base", "Roof", "Wall1", "Wall2", "Wall3", "Wall4" }) do
        parts[n] = Instance.new("Part", jailModel)
        parts[n].Anchored = true
        parts[n].CanCollide = true
        parts[n].Material = Enum.Material.Plastic
        parts[n].Color = Color3.fromRGB(255, 255, 255)
    end
    parts.Base.Size = Vector3.new(jailSize, 0.5, jailSize)
    parts.Base.Position = castigoPosition - Vector3.new(0, 3, 0)
    parts.Roof.Size = Vector3.new(jailSize, 0.5, jailSize)
    parts.Roof.Position = parts.Base.Position + Vector3.new(0, jailSize, 0)

    local walls = {
        { Vector3.new(0.5, jailSize, jailSize), parts.Base.Position + Vector3.new(jailSize / 2, jailSize / 2, 0) },
        { Vector3.new(0.5, jailSize, jailSize), parts.Base.Position + Vector3.new(-jailSize / 2, jailSize / 2, 0) },
        { Vector3.new(jailSize, jailSize, 0.5), parts.Base.Position + Vector3.new(0, jailSize / 2, jailSize / 2) },
        { Vector3.new(jailSize, jailSize, 0.5), parts.Base.Position + Vector3.new(0, jailSize / 2, -jailSize / 2) }
    }
    for i, w in ipairs(walls) do
        parts["Wall" .. i].Size = w[1]
        parts["Wall" .. i].Position = w[2]
    end

    local imageId = "rbxassetid://7409940017"
    for _, part in pairs(parts) do
        for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right, Enum.NormalId.Top, Enum.NormalId.Bottom }) do
            local decal = Instance.new("Decal", part)
            decal.Face = face
            decal.Texture = imageId
            decal.Transparency = 0.1
        end
    end
    jailModel.Parent = workspace

    local center = parts.Base.Position + Vector3.new(0, jailSize / 2, 0)
    hrp.CFrame = CFrame.new(center)

    local monitorLoop = task.spawn(function()
        while CASTIGO_PLAYERS[targetPlayer.Name] and targetPlayer.Parent and targetPlayer.Character and targetPlayer.Character.Parent do
            local currentHrp = targetPlayer.Character:FindFirstChild("HumanoidRootPart")
            if currentHrp and (currentHrp.Position - center).Magnitude > (jailSize / 2) - 1 then
                currentHrp.CFrame = CFrame.new(center)
            end
            task.wait(0.3)
        end
    end)
    CASTIGO_PLAYERS[targetPlayer.Name].jailModel = jailModel
    CASTIGO_PLAYERS[targetPlayer.Name].loop = monitorLoop
    return true
end

local function DescastigoPlayer(targetPlayer)
    if not targetPlayer then return false end
    local cd = CASTIGO_PLAYERS[targetPlayer.Name]
    if not cd then return false end
    if cd.jailModel and cd.jailModel.Parent then cd.jailModel:Destroy() end
    if cd.loop then task.cancel(cd.loop) end
    if targetPlayer.Character and targetPlayer.Character:FindFirstChild("HumanoidRootPart") then
        targetPlayer.Character.HumanoidRootPart.CFrame = CFrame.new(cd.originalPosition)
    end
    CASTIGO_PLAYERS[targetPlayer.Name] = nil
    return true
end

local function backrooms()
    if isTeleportingBackrooms then return end
    local character = LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root then return end

    isTeleportingBackrooms = true
    previousBackroomsCFrame = root.CFrame

    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "BackroomsTransition"
    screenGui.DisplayOrder = 9999
    screenGui.IgnoreGuiInset = true
    screenGui.ResetOnSpawn = false
    screenGui.Parent = PlayerGui

    local blackFrame = Instance.new("Frame")
    blackFrame.Size = UDim2.fromScale(1, 1)
    blackFrame.BackgroundColor3 = Color3.new(0, 0, 0)
    blackFrame.BackgroundTransparency = 1
    blackFrame.BorderSizePixel = 0
    blackFrame.Parent = screenGui

    TweenService:Create(blackFrame, TweenInfo.new(0.5), { BackgroundTransparency = 0 }):Play()
    task.wait(1.2)

    local existingMap = workspace:FindFirstChild("BackroomsMap")
    if not existingMap then
        local loaded, map = pcall(function() return game:GetObjects("rbxassetid://10581711055")[1] end)
        if loaded and map then
            map.Name = "BackroomsMap"
            map.Parent = workspace
            if map:IsA("Model") then
                map.PrimaryPart = map.PrimaryPart or map:FindFirstChildWhichIsA("BasePart", true)
                if map.PrimaryPart then map:SetPrimaryPartCFrame(CFrame.new(0, 10000, 0)) end
            elseif map:IsA("BasePart") then
                map.CFrame = CFrame.new(0, 10000, 0)
            end
        else
            screenGui:Destroy()
            isTeleportingBackrooms = false
            return
        end
    end

    character = LocalPlayer.Character
    root = character and character:FindFirstChild("HumanoidRootPart")
    if root then character:MoveTo(Vector3.new(59, 9996, 19)) end

    TweenService:Create(blackFrame, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
    task.wait(0.6)
    screenGui:Destroy()
    isTeleportingBackrooms = false
end

local function unbackrooms()
    local character = LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")

    local screenGui, blackFrame
    if PlayerGui then
        screenGui = Instance.new("ScreenGui")
        screenGui.Name = "UnbackroomsTransition"
        screenGui.DisplayOrder = 9999
        screenGui.IgnoreGuiInset = true
        screenGui.ResetOnSpawn = false
        screenGui.Parent = PlayerGui

        blackFrame = Instance.new("Frame")
        blackFrame.Size = UDim2.fromScale(1, 1)
        blackFrame.BackgroundColor3 = Color3.new(0, 0, 0)
        blackFrame.BackgroundTransparency = 1
        blackFrame.BorderSizePixel = 0
        blackFrame.Parent = screenGui

        TweenService:Create(blackFrame, TweenInfo.new(0.4), { BackgroundTransparency = 0 }):Play()
        task.wait(0.5)
    end

    local existingMap = workspace:FindFirstChild("BackroomsMap")
    if existingMap then pcall(function() existingMap:Destroy() end) end

    if root then
        if previousBackroomsCFrame then
            root.CFrame = previousBackroomsCFrame
            previousBackroomsCFrame = nil
        else
            character:MoveTo(Vector3.new(0, 5, 0))
        end
    end

    if screenGui and blackFrame then
        TweenService:Create(blackFrame, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
        task.wait(0.5)
        screenGui:Destroy()
    end
end

local function buildShrine(parent)
    if cacheShrine then
        local c = cacheShrine:Clone()
        c.Parent = parent
        return c
    end
    local loaded, map = pcall(function() return game:GetObjects("rbxassetid://" .. SUK_SHRINE_ID)[1] end)
    if not (loaded and map) then return nil end

    map.Name = "MalevolentShrine"
    for _, p in ipairs(map:GetDescendants()) do
        if p:IsA("BasePart") then
            p.Anchored = true
            p.CanCollide = false
            p.CanQuery = false
            p.CanTouch = false
        elseif p:IsA("Script") or p:IsA("LocalScript") then
            p:Destroy()
        end
    end
    if map:IsA("Model") then
        map.PrimaryPart = map.PrimaryPart or map:FindFirstChildWhichIsA("BasePart", true)
        if map.PrimaryPart then map:SetPrimaryPartCFrame(CFrame.new(0, 0, 0)) end
    elseif map:IsA("BasePart") then
        map.CFrame = CFrame.new(0, 0, 0)
    end
    cacheShrine = map:Clone()
    map.Parent = parent
    return map
end

local function runSukunaDomain(senderName)
    if sukBusy then return end
    local sp = Players:FindFirstChild(senderName)
    local sc = sp and sp.Character
    local sh = sc and sc:FindFirstChild("HumanoidRootPart")
    local sHum = sc and sc:FindFirstChildOfClass("Humanoid")
    if not sh or not sHum or sHum.Health <= 0 then return end

    sukBusy = true
    sukAbort = false
    local iAmCaster = (senderName == LocalPlayer.Name)
    local casterPos = sh.Position
    local myChar, myHrp, myHum

    if iAmCaster then
        myChar = LocalPlayer.Character
        myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
        myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
        if not myHrp or not myHum or myHum.Health <= 0 then sukBusy = false return end
    end

    local near = iAmCaster or (LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        and (LocalPlayer.Character.HumanoidRootPart.Position - casterPos).Magnitude <= 60)

    local function mkp(parent, size, cf, color, mat, transp, shape)
        local p = Instance.new("Part")
        p.Anchored = true
        p.CanCollide = false
        p.CanQuery = false
        p.CanTouch = false
        p.CastShadow = false
        if shape then p.Shape = shape end
        p.Size, p.CFrame, p.Color = size, cf, color
        p.Material = mat or Enum.Material.SmoothPlastic
        p.Transparency = transp or 0
        p.Parent = parent
        return p
    end

    local function tw(obj, t, props, style)
        local tween = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
        tween:Play()
        return tween
    end

    local folder = Instance.new("Folder")
    folder.Name = "SukunaDomain"
    folder.Parent = workspace

    if near then
        local sphere = mkp(folder, Vector3.new(1, 1, 1), CFrame.new(casterPos), Color3.new(0, 0, 0), nil, 0, Enum.PartType.Ball)
        local shell = mkp(folder, Vector3.new(1, 1, 1), CFrame.new(casterPos), Color3.fromRGB(150, 220, 255), Enum.Material.Neon, 0.85, Enum.PartType.Ball)
        tw(sphere, 0.7, { Size = Vector3.new(22, 22, 22) }, Enum.EasingStyle.Back)
        tw(shell, 0.7, { Size = Vector3.new(26, 26, 26) }, Enum.EasingStyle.Back)
        task.delay(1.1, function()
            pcall(function()
                tw(sphere, 0.3, { Size = Vector3.new(1, 1, 1) })
                tw(shell, 0.3, { Size = Vector3.new(1, 1, 1), Transparency = 1 })
            end)
        end)
    end

    if iAmCaster then sHum.WalkSpeed = 0 end
    pcall(function()
        local snd = Instance.new("Sound", sh)
        snd.SoundId, snd.Volume = SUK_AUDIO, 5
        snd:Play()
        Debris:AddItem(snd, 20)
    end)

    task.wait(1.1)
    if sukAbort then
        pcall(function() folder:Destroy() end)
        if iAmCaster then sHum.WalkSpeed = 16 end
        sukBusy = false
        return
    end

    if not iAmCaster then
        if near and SUK_ACCEPT ~= false then
            local tHum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
            if tHum and tHum.Health > 0 then
                local total = tHum.MaxHealth * SUK_DMG_PCT
                local ticks = 20
                for _ = 1, ticks do
                    if sukAbort or tHum.Health <= 0 then break end
                    pcall(function() tHum:TakeDamage(total / ticks) end)
                    task.wait(0.5)
                end
            end
        else
            task.wait(3)
        end
        pcall(function() folder:Destroy() end)
        sukBusy = false
        return
    end

    local saved = {}
    local hiddenAtm, hiddenSky = {}, {}
    local atm, sky
    local returnCF = myHrp.CFrame
    local C = Vector3.new(((tonumber(sp.UserId) or 0) % 40) * 800, 9503, 500)
    local spawnSpot = CFrame.lookAt(C + Vector3.new(0, 8, 40), C + Vector3.new(0, 4, 0))

    for _, k in ipairs({ "Ambient", "OutdoorAmbient", "Brightness", "ClockTime", "FogColor", "FogStart", "FogEnd", "ExposureCompensation" }) do
        pcall(function() saved[k] = Lighting[k] end)
    end
    pcall(function()
        for _, c in ipairs(Lighting:GetChildren()) do
            if c:IsA("Atmosphere") then
                table.insert(hiddenAtm, c)
                c.Parent = nil
            elseif c:IsA("Sky") then
                table.insert(hiddenSky, c)
                c.Parent = nil
            end
        end
    end)

    local floorPart = mkp(folder, Vector3.new(500, 4, 500), CFrame.new(C), Color3.fromRGB(8, 14, 40), Enum.Material.SmoothPlastic, 0)
    floorPart.CanCollide = true
    for _, off in ipairs({ Vector3.new(-250, 120, 0), Vector3.new(250, 120, 0), Vector3.new(0, 120, -250), Vector3.new(0, 120, 250), Vector3.new(0, 245, 0) }) do
        local b = mkp(folder, Vector3.new(500, 500, 4), CFrame.new(C + off), Color3.new(1, 1, 1), nil, 1)
        b.CanCollide = true
    end

    pcall(function() Lighting.ClockTime = 0 end)
    pcall(function() Lighting.Ambient = Color3.fromRGB(90, 90, 110) end)
    pcall(function() Lighting.OutdoorAmbient = Color3.fromRGB(90, 90, 110) end)

    sky = Instance.new("Sky")
    sky.Name = "SukunaSky"
    sky.StarCount = 0
    sky.CelestialBodiesShown = false
    sky.Parent = Lighting

    atm = Instance.new("Atmosphere")
    atm.Name = "SukunaAtmosphere"
    atm.Color, atm.Decay = Color3.fromRGB(255, 0, 0), Color3.fromRGB(190, 0, 0)
    atm.Density, atm.Offset, atm.Glare, atm.Haze = 0.6, 1, 0, 10
    atm.Parent = Lighting

    myHrp.AssemblyLinearVelocity = Vector3.zero
    myHrp.CFrame = spawnSpot
    notify("Sukuna", "Santuario Malevolente.")

    local shrine = buildShrine(folder)
    if shrine and shrine.PrimaryPart then
        local floorTop = C.Y + 2
        local bcf, bs = shrine:GetBoundingBox()
        local bo = shrine:GetPivot().Position.Y - (bcf.Position.Y - bs.Y / 2)
        local tcf = CFrame.new(C.X, floorTop + bo, C.Z - 40)
        local scf = tcf * CFrame.new(0, -45, 0)
        shrine:PivotTo(scf)
        for i = 1, 30 do
            local a = i / 30
            shrine:PivotTo(scf:Lerp(tcf, a * a * (3 - 2 * a)))
            task.wait(0.025)
        end
        shrine:PivotTo(tcf)
    end

    local cam = workspace.CurrentCamera
    local shakeName = "SukunaShake" .. tostring(math.random(1, 1000000))
    local shake = 0
    RunService:BindToRenderStep(shakeName, Enum.RenderPriority.Camera.Value + 1, function()
        if shake > 0.01 and cam then
            local s = shake
            cam.CFrame = cam.CFrame
                * CFrame.Angles((math.random() - 0.5) * 0.05 * s, (math.random() - 0.5) * 0.05 * s, (math.random() - 0.5) * 0.08 * s)
                + Vector3.new((math.random() - 0.5) * 0.6 * s, (math.random() - 0.5) * 0.6 * s, 0)
            shake *= 0.9
        end
    end)

    local cutTemplate = cacheCuts
    if not cutTemplate then
        local cok, cobjs = pcall(function() return game:GetObjects("rbxassetid://" .. tostring(SUK_CUT_ID)) end)
        if cok and cobjs and cobjs[1] then
            cutTemplate = cobjs[1]
            if not cutTemplate:IsA("Model") then
                local wrap = Instance.new("Model")
                for _, o in ipairs(cobjs) do o.Parent = wrap end
                cutTemplate = wrap
            end
            cacheCuts = cutTemplate:Clone()
        end
    end

    local cutBaseSize = 1
    if cutTemplate then
        pcall(function()
            local s = cutTemplate:GetExtentsSize()
            cutBaseSize = math.max(s.X, s.Y, s.Z, 0.01)
        end)
    end

    local function spawnCut(pos, dir)
        if not cutTemplate then return end
        local m = cutTemplate:Clone()
        for _, p in ipairs(m:GetDescendants()) do
            if p:IsA("BasePart") then
                p.Anchored = true
                p.CanCollide = false
                p.CanQuery = false
                p.CanTouch = false
            elseif p:IsA("ParticleEmitter") or p:IsA("Trail") or p:IsA("Beam") then
                p.Enabled = true
            elseif p:IsA("Script") or p:IsA("LocalScript") then
                p:Destroy()
            end
        end
        local targetSize = math.random(45, 95)
        pcall(function() m:ScaleTo(targetSize / cutBaseSize) end)
        m:PivotTo(CFrame.lookAt(pos, pos + dir))
        m.Parent = folder
        Debris:AddItem(m, 0.9)
    end

    local DOMAIN_R = 230
    local st = os.clock()
    while os.clock() - st < 10 and not sukAbort and myHrp.Parent and myHum.Health > 0 do
        shake = math.min(shake + 0.12, 1.4)
        for _ = 1, (gojoLow and 1 or 2) do
            local ang = math.random() * math.pi * 2
            local r = math.sqrt(math.random()) * DOMAIN_R
            local pos = C + Vector3.new(math.cos(ang) * r, 5 + math.random() * 120, math.sin(ang) * r)
            local dir = Vector3.new(math.random() - 0.5, (math.random() - 0.5) * 0.8, math.random() - 0.5)
            if dir.Magnitude < 0.05 then dir = Vector3.new(1, 0, 0) end
            spawnCut(pos, dir.Unit)
        end
        do
            local pos = myHrp.Position + Vector3.new(math.random(-25, 25), math.random(0, 15), math.random(-25, 25))
            local dir = Vector3.new(math.random() - 0.5, (math.random() - 0.5) * 0.6, math.random() - 0.5)
            if dir.Magnitude < 0.05 then dir = Vector3.new(1, 0, 0) end
            spawnCut(pos, dir.Unit)
        end
        task.wait(0.22)
    end

    pcall(function() RunService:UnbindFromRenderStep(shakeName) end)
    pcall(function()
        myHrp.AssemblyLinearVelocity = Vector3.zero
        myHrp.CFrame = returnCF
    end)
    if atm then atm:Destroy() end
    if sky then sky:Destroy() end
    for k, v in pairs(saved) do pcall(function() Lighting[k] = v end) end
    for _, a in ipairs(hiddenAtm) do pcall(function() a.Parent = Lighting end) end
    for _, a in ipairs(hiddenSky) do pcall(function() a.Parent = Lighting end) end
    sHum.WalkSpeed = 16
    pcall(function() folder:Destroy() end)
    sukBusy = false
end

local function gojoResolve(id)
    if type(id) ~= "string" or id == "" then return "" end
    if id:find("rbxassetid://") or id:find("rbxasset://") or id:find("http") then return id end
    return "rbxassetid://" .. id
end

local function gojoTw(obj, t, props, style)
    local tw = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
    tw:Play()
    return tw
end

local function gojoMkp(parent, size, cf, color, mat, transp, shape)
    local p = Instance.new("Part")
    p.Anchored = true
    p.CanCollide = false
    p.CanQuery = false
    p.CanTouch = false
    p.CastShadow = false
    if shape then p.Shape = shape end
    p.Size, p.CFrame, p.Color = size, cf, color
    p.Material = mat or Enum.Material.SmoothPlastic
    p.Transparency = transp or 0
    p.Parent = parent
    return p
end

local function gojoCircle(parent, scale, color, z, transp)
    local f = Instance.new("Frame")
    f.AnchorPoint = Vector2.new(.5, .5)
    f.Position = UDim2.fromScale(.5, .5)
    f.Size = UDim2.fromScale(scale, scale)
    f.BackgroundColor3 = color
    f.BackgroundTransparency = transp or 0
    f.BorderSizePixel = 0
    f.ZIndex = z
    Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
    f.Parent = parent
    return f
end

local function gojoRing(parent, scale, thickness, color, z, transp)
    local f = gojoCircle(parent, scale, color, z, 1)
    local s = Instance.new("UIStroke", f)
    s.Color = color
    s.Thickness = thickness
    s.Transparency = transp or 0
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    return f, s
end

local function gojoBuildHole(adornee, studs)
    local bb = Instance.new("BillboardGui")
    bb.Name = "VoidEye"
    bb.Adornee = adornee
    bb.Size = UDim2.fromScale(studs, studs)
    bb.LightInfluence = 0
    bb.AlwaysOnTop = false
    bb.MaxDistance = 100000
    bb.ResetOnSpawn = false
    bb.Parent = PlayerGui

    local rootF = Instance.new("Frame", bb)
    rootF.Size = UDim2.fromScale(1, 1)
    rootF.BackgroundTransparency = 1
    rootF.Name = "Root"

    local L = {}
    L.glow = gojoCircle(rootF, 1.0, Color3.fromRGB(120, 160, 255), 1, .85)
    local gg = Instance.new("UIGradient", L.glow)
    gg.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, .2),
        NumberSequenceKeypoint.new(.5, .7),
        NumberSequenceKeypoint.new(1, .2)
    })

    L.gold, L.goldStroke = gojoRing(rootF, .95, 7, Color3.fromRGB(255, 225, 90), 2, .1)
    L.olive, L.oliveStroke = gojoRing(rootF, .9, 18, GOJO_OLIVE, 2, .15)
    local og = Instance.new("UIGradient", L.oliveStroke)
    og.Color = ColorSequence.new(Color3.fromRGB(230, 225, 190), Color3.fromRGB(150, 145, 100))
    L.oliveGrad = og
    L.olive2, L.olive2Stroke = gojoRing(rootF, .82, 6, Color3.fromRGB(240, 236, 210), 2, .3)

    L.rainbow, L.rainbowStroke = gojoRing(rootF, .74, 10, GOJO_WHITE, 3, 0)
    L.rainbowGrad = Instance.new("UIGradient", L.rainbowStroke)
    L.rainbowGrad.Color = GOJO_RAINBOW
    L.rainbowGrad.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(.35, .1),
        NumberSequenceKeypoint.new(.6, .75),
        NumberSequenceKeypoint.new(.85, .2),
        NumberSequenceKeypoint.new(1, 0)
    })
    L.rainbowThin, L.rainbowThinStroke = gojoRing(rootF, .7, 3, GOJO_WHITE, 3, 0)
    L.rainbowThinGrad = Instance.new("UIGradient", L.rainbowThinStroke)
    L.rainbowThinGrad.Color = GOJO_RAINBOW

    L.swirl = gojoCircle(rootF, .68, Color3.fromRGB(150, 160, 210), 4, 0)
    L.swirlGrad = Instance.new("UIGradient", L.swirl)
    L.swirlGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(230, 235, 255)),
        ColorSequenceKeypoint.new(.25, Color3.fromRGB(90, 100, 150)),
        ColorSequenceKeypoint.new(.5, Color3.fromRGB(200, 210, 245)),
        ColorSequenceKeypoint.new(.75, Color3.fromRGB(70, 80, 130)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(230, 235, 255)),
    })

    L.wisps = {}
    local nWisps = gojoLow and 3 or 5
    for i = 1, nWisps do
        local w, ws = gojoRing(rootF, .66 - i * .025, 4 + (i % 3) * 2, GOJO_WHITE, 5, .35)
        local wg = Instance.new("UIGradient", ws)
        wg.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(.2, .2),
            NumberSequenceKeypoint.new(.45, 1),
            NumberSequenceKeypoint.new(1, 1)
        })
        wg.Rotation = i * 60
        L.wisps[i] = { g = wg, speed = (40 + i * 18) * (i % 2 == 0 and -1 or 1) }
    end

    L.coreEdge = gojoCircle(rootF, .43, Color3.fromRGB(20, 22, 40), 6, .3)
    L.core = gojoCircle(rootF, .4, Color3.new(0, 0, 0), 7, 0)

    L.splats = {}
    local nSplats = gojoLow and 12 or 18
    for i = 1, nSplats do
        local ang = math.random() * math.pi * 2
        local d = .1 + math.random() * .32
        local s = .015 + math.random() * .05
        local sp = Instance.new("Frame", rootF)
        sp.AnchorPoint = Vector2.new(.5, .5)
        sp.Position = UDim2.fromScale(.5 + math.cos(ang) * d, .5 + math.sin(ang) * d)
        sp.Size = UDim2.fromScale(s * (1 + math.random() * 1.5), s)
        sp.Rotation = math.random(0, 360)
        sp.BackgroundColor3 = GOJO_WHITE
        sp.BackgroundTransparency = 0
        sp.BorderSizePixel = 0
        sp.ZIndex = 8
        Instance.new("UICorner", sp).CornerRadius = UDim.new(1, 0)
        L.splats[i] = sp
    end

    L.splash = {}
    local function blob(x, y, w, h, rot)
        local f = Instance.new("Frame")
        f.AnchorPoint = Vector2.new(.5, .5)
        f.Position = UDim2.fromScale(x, y)
        f.Size = UDim2.fromScale(0, 0)
        f.Rotation = rot or 0
        f.BackgroundColor3 = GOJO_WHITE
        f.BorderSizePixel = 0
        f.ZIndex = 9
        Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
        f.Parent = rootF
        L.splash[#L.splash + 1] = { f = f, w = w, h = h }
    end
    for _ = 1, (gojoLow and 10 or 16) do
        local a, d = math.random() * math.pi * 2, math.random() * .13
        local s = .05 + math.random() * .11
        blob(.5 + math.cos(a) * d, .5 + math.sin(a) * d, s * (1 + math.random()), s, math.random(0, 360))
    end
    for _ = 1, (gojoLow and 12 or 20) do
        local a, d = math.random() * math.pi * 2, .12 + math.random() * .3
        local s = .01 + math.random() * .035
        blob(.5 + math.cos(a) * d, .5 + math.sin(a) * d, s * (1 + math.random() * 2), s, math.random(0, 360))
    end
    for _ = 1, (gojoLow and 3 or 5) do
        local a, d = math.random() * math.pi * 2, .15 + math.random() * .25
        blob(.5 + math.cos(a) * d, .5 + math.sin(a) * d, .12 + math.random() * .1, .008, math.deg(a))
    end

    rootF.Size = UDim2.fromScale(0, 0)
    rootF.AnchorPoint = Vector2.new(.5, .5)
    rootF.Position = UDim2.fromScale(.5, .5)
    return bb, rootF, L
end

local function runGojoDomain(senderName, targetName)
    local sp = Players:FindFirstChild(senderName)
    local sc = sp and sp.Character
    local sh = sc and sc:FindFirstChild("HumanoidRootPart")
    local sHum = sc and sc:FindFirstChildOfClass("Humanoid")
    if gojoBusy or not sh or not sHum or sHum.Health <= 0 then return end

    local left = math.max(gojoCdEnd - os.clock(), 0)
    if left > 0 then
        notify("Gojo", "Recarga " .. math.ceil(left) .. "s")
        return
    end

    gojoBusy = true
    gojoAbort = false
    gojoToken = gojoToken + 1
    local token = gojoToken

    local tname = string.lower(tostring(targetName or ""))
    local iAmCaster = (senderName == LocalPlayer.Name)
    local nameIsMe = (string.lower(LocalPlayer.Name) == tname or string.lower(LocalPlayer.DisplayName) == tname)
    local iAmTarget = nameIsMe and not iAmCaster
    local participant = iAmCaster or iAmTarget

    local myChar = LocalPlayer.Character
    local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
    local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
    if participant and (not myHrp or not myHum or myHum.Health <= 0) then
        gojoBusy = false
        return
    end

    local casterPos = sh.Position
    local near = participant or (myHrp ~= nil and (myHrp.Position - casterPos).Magnitude <= 300)

    local function alive()
        return gojoToken == token and not gojoAbort
            and sc.Parent ~= nil and sh.Parent ~= nil and sHum.Health > 0
    end

    local C = Vector3.new(((tonumber(sp.UserId) or 0) % 40) * 800, 6000, 0)
    local casterSpot = CFrame.lookAt(C + Vector3.new(-6, 4, -12), C + Vector3.new(-6, 4, 80))
    local targetSpot = CFrame.lookAt(C + Vector3.new(7, 4, 8), C + Vector3.new(7, 4, 90))
    local holeC = C + Vector3.new(0, 18, 118)

    local oldWS = myHum and myHum.WalkSpeed or 16
    local oldJP = myHum and myHum.JumpPower or 50
    local oldCasterWS = sHum.WalkSpeed

    local folder = Instance.new("Folder")
    folder.Name = "GojoDomain"
    folder.Parent = workspace

    local cam = workspace.CurrentCamera
    local oldFov = cam and cam.FieldOfView or 70
    local renderName = "GojoRender" .. tostring(math.random(1, 1000000))
    local saved, hiddenAtm, hiddenSky = {}, {}, {}
    local cc, bloom, gui, flash, domainSky, bb, domainSnd
    local running, paralyzed, teleported = true, false, false
    local frozen = {}
    local casterTrack
    local returnCF
    local aimFrames = 0
    local oldLook = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
    local T0 = os.clock()

    local function waitUntil(t)
        while alive() and os.clock() - T0 < t do task.wait() end
        return alive()
    end

    local ok2, err = pcall(function()
        if near then
            local sphere = gojoMkp(folder, Vector3.new(1, 1, 1), CFrame.new(casterPos), Color3.new(0, 0, 0), nil, 0, Enum.PartType.Ball)
            local shell = gojoMkp(folder, Vector3.new(1, 1, 1), CFrame.new(casterPos), GOJO_CYAN, Enum.Material.Neon, 0.85, Enum.PartType.Ball)
            gojoTw(sphere, 0.8, { Size = Vector3.new(24, 24, 24) }, Enum.EasingStyle.Back)
            gojoTw(shell, 0.8, { Size = Vector3.new(28, 28, 28) }, Enum.EasingStyle.Back)
            task.delay(1.15, function()
                pcall(function()
                    gojoTw(sphere, 0.35, { Size = Vector3.new(1, 1, 1) })
                    gojoTw(shell, 0.35, { Size = Vector3.new(1, 1, 1), Transparency = 1 })
                end)
            end)
            if casterTrack == nil then
                local hum = sc:FindFirstChildOfClass("Humanoid")
                local animator = hum and (hum:FindFirstChildOfClass("Animator") or hum:FindFirstChild("Animator"))
                if animator then
                    local anim = Instance.new("Animation")
                    anim.AnimationId = GOJO_ANIM
                    local okA, track = pcall(function() return animator:LoadAnimation(anim) end)
                    if okA and track then
                        pcall(function() track:Play() end)
                        casterTrack = track
                    end
                end
            end
        end
        if iAmCaster then sHum.WalkSpeed = 0 end

        if GOJO_SOUND ~= "" and near then
            domainSnd = Instance.new("Sound")
            domainSnd.SoundId = GOJO_SOUND
            domainSnd.Volume = 4
            domainSnd.Looped = false
            domainSnd.Parent = participant and SoundService or sh
            domainSnd:Play()
            Debris:AddItem(domainSnd, 60)
        end

        local lineData, smokes, splashE, stars = {}, {}, {}, nil
        local inkGroup
        local linesOn = false
        local L

        local function setLook(kind, t)
            local p
            if kind == "A" then
                p = { Ambient = Color3.fromRGB(70, 25, 100), OutdoorAmbient = Color3.fromRGB(50, 20, 85), Brightness = 0.3,
                      ClockTime = 0, FogColor = Color3.fromRGB(22, 6, 40), FogStart = 120, FogEnd = 1000, ExposureCompensation = 0 }
            else
                p = { Ambient = Color3.fromRGB(25, 55, 85), OutdoorAmbient = Color3.fromRGB(18, 40, 70), Brightness = 0.3,
                      ClockTime = 0, FogColor = Color3.fromRGB(3, 12, 22), FogStart = 250, FogEnd = 1800, ExposureCompensation = 0 }
            end
            pcall(function()
                if t <= 0 then
                    for k, v in pairs(p) do Lighting[k] = v end
                else
                    gojoTw(Lighting, t, p)
                end
            end)
        end

        if participant then
            for _, k in ipairs(GOJO_LIGHT_KEYS) do pcall(function() saved[k] = Lighting[k] end) end
            pcall(function()
                for _, c in ipairs(Lighting:GetChildren()) do
                    if c:IsA("Atmosphere") then table.insert(hiddenAtm, c) c.Parent = nil
                    elseif c:IsA("Sky") then table.insert(hiddenSky, c) c.Parent = nil end
                end
            end)

            gui = Instance.new("ScreenGui")
            gui.Name = "GojoDomainGui"
            gui.IgnoreGuiInset = true
            gui.ResetOnSpawn = false
            gui.DisplayOrder = 60
            gui.Parent = PlayerGui

            flash = Instance.new("Frame")
            flash.Size = UDim2.new(1, 0, 1, 0)
            flash.BackgroundColor3 = GOJO_WHITE
            flash.BorderSizePixel = 0
            flash.BackgroundTransparency = 1
            flash.ZIndex = 100
            flash.Parent = gui

            cc = Instance.new("ColorCorrectionEffect")
            cc.Parent = Lighting
            bloom = Instance.new("BloomEffect")
            bloom.Intensity = 0
            bloom.Size = 40
            bloom.Threshold = 0.8
            bloom.Parent = Lighting
            gojoTw(bloom, 1.0, { Intensity = 2.2, Size = 60 })
            if cam then gojoTw(cam, 1.0, { FieldOfView = oldFov - 12 }) end

            domainSky = Instance.new("Sky")
            domainSky.Name = "GojoCosmos"
            local face = gojoResolve(GOJO_COSMOS_SKY)
            domainSky.SkyboxBk, domainSky.SkyboxDn, domainSky.SkyboxFt = face, face, face
            domainSky.SkyboxLf, domainSky.SkyboxRt, domainSky.SkyboxUp = face, face, face
            domainSky.StarCount = gojoLow and 800 or 2000
            domainSky.CelestialBodiesShown = false
            domainSky.Parent = Lighting

            local function solid(size, off)
                local b = gojoMkp(folder, size, CFrame.new(C + off), GOJO_WHITE, nil, 1)
                b.CanCollide = true
            end
            solid(Vector3.new(170, 4, 170), Vector3.new(0, -2, 0))
            solid(Vector3.new(4, 260, 170), Vector3.new(-85, 110, 0))
            solid(Vector3.new(4, 260, 170), Vector3.new(85, 110, 0))
            solid(Vector3.new(170, 260, 4), Vector3.new(0, 110, -85))
            solid(Vector3.new(170, 260, 4), Vector3.new(0, 110, 85))
            solid(Vector3.new(170, 4, 170), Vector3.new(0, 240, 0))

            local starPart = gojoMkp(folder, Vector3.new(460, 460, 460), CFrame.new(C + Vector3.new(0, 100, 0)), GOJO_WHITE, nil, 1)
            stars = Instance.new("ParticleEmitter")
            pcall(function()
                stars.Shape = Enum.ParticleEmitterShape.Box
                stars.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
                stars.ShapeInOut = Enum.ParticleEmitterShapeInOut.InAndOut
            end)
            stars.Rate = gojoLow and 12 or 28
            stars.Lifetime = NumberRange.new(6, 10)
            stars.Speed = NumberRange.new(0, 2)
            stars.Size = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0),
                NumberSequenceKeypoint.new(0.2, 5),
                NumberSequenceKeypoint.new(0.8, 5),
                NumberSequenceKeypoint.new(1, 0)
            })
            stars.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, GOJO_WHITE),
                ColorSequenceKeypoint.new(0.6, GOJO_CYAN),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 150, 255))
            })
            stars.LightEmission = 1
            stars.LightInfluence = 0
            stars.Parent = starPart
            stars:Emit(gojoLow and 50 or 120)

            local cols = { Color3.fromRGB(255, 40, 220), Color3.fromRGB(180, 50, 255), Color3.fromRGB(255, 45, 90), Color3.fromRGB(255, 170, 255) }
            for i = 1, (gojoLow and 20 or 40) do
                local side = (i % 2 == 0) and 1 or -1
                local V = C + Vector3.new(0, 20, 320 * side)
                local d = Vector3.new((math.random() - 0.5) * 1.8, (math.random() - 0.5) * 1.2, -side * (0.5 + math.random() * 0.8)).Unit
                local len = 60 + math.random() * 160
                local p = gojoMkp(folder, Vector3.new(0.5, 0.5, len), CFrame.new(V), cols[math.random(#cols)], Enum.Material.Neon, 1)
                lineData[i] = { part = p, V = V, d = d, r = 60 + math.random() * 500, sp = 260 + math.random() * 420 }
            end

            local teal = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromRGB(60, 140, 170)),
                ColorSequenceKeypoint.new(0.5, Color3.fromRGB(30, 80, 115)),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 30, 55))
            })
            local nSmoke = gojoLow and 4 or 7
            for i = 1, nSmoke do
                local a = (i / nSmoke) * math.pi * 2
                local rad = 200 + math.random() * 120
                local pos = C + Vector3.new(math.cos(a) * rad, 20 + math.random() * 120, math.sin(a) * rad)
                local sPart = gojoMkp(folder, Vector3.new(4, 4, 4), CFrame.new(pos), GOJO_WHITE, nil, 1)
                local e = Instance.new("ParticleEmitter")
                e.Texture = GOJO_SMOKE
                e.Rate = gojoLow and 0.8 or 1.6
                e.Lifetime = NumberRange.new(14, 20)
                e.Speed = NumberRange.new(2, 6)
                e.SpreadAngle = Vector2.new(180, 180)
                e.Rotation = NumberRange.new(0, 360)
                e.RotSpeed = NumberRange.new(-6, 6)
                e.Drag = 0.5
                e.LightEmission = 0.35
                e.LightInfluence = 0
                e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 160), NumberSequenceKeypoint.new(1, 320) })
                e.Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 1),
                    NumberSequenceKeypoint.new(0.25, 0.55),
                    NumberSequenceKeypoint.new(0.75, 0.7),
                    NumberSequenceKeypoint.new(1, 1)
                })
                e.Color = teal
                e.Enabled = false
                e.Parent = sPart
                smokes[#smokes + 1] = e
            end

            for _, off in ipairs({ Vector3.new(130, 30, 110), Vector3.new(105, -10, 135), Vector3.new(150, 60, 140) }) do
                local sPart = gojoMkp(folder, Vector3.new(4, 4, 4), CFrame.new(C + off), GOJO_WHITE, nil, 1)
                local e = Instance.new("ParticleEmitter")
                e.Texture = GOJO_SMOKE
                e.Rate = gojoLow and 2 or 4
                e.Lifetime = NumberRange.new(4, 7)
                e.Speed = NumberRange.new(4, 14)
                e.SpreadAngle = Vector2.new(180, 180)
                e.Rotation = NumberRange.new(0, 360)
                e.RotSpeed = NumberRange.new(-40, 40)
                e.Drag = 1.2
                e.LightEmission = 0.8
                e.LightInfluence = 0
                e.Size = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 14),
                    NumberSequenceKeypoint.new(0.5, 32),
                    NumberSequenceKeypoint.new(1, 44)
                })
                e.Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 1),
                    NumberSequenceKeypoint.new(0.15, 0.1),
                    NumberSequenceKeypoint.new(0.7, 0.45),
                    NumberSequenceKeypoint.new(1, 1)
                })
                e.Color = ColorSequence.new(GOJO_WHITE, Color3.fromRGB(200, 225, 245))
                e.Enabled = false
                e.Parent = sPart
                splashE[#splashE + 1] = e
            end

            do
                local backWall = gojoMkp(folder, Vector3.new(900, 450, 1), CFrame.new(C + Vector3.new(0, 90, 360)), GOJO_WHITE, nil, 1)
                local sgui = Instance.new("SurfaceGui")
                sgui.Face = Enum.NormalId.Front
                sgui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
                sgui.CanvasSize = Vector2.new(1800, 900)
                sgui.LightInfluence = 0
                sgui.AlwaysOnTop = false
                sgui.Parent = backWall
                inkGroup = Instance.new("CanvasGroup")
                inkGroup.Size = UDim2.fromScale(1, 1)
                inkGroup.BackgroundTransparency = 1
                inkGroup.GroupTransparency = 1
                inkGroup.Parent = sgui
                local function blob(cx, cy, px, col, tr)
                    local f = Instance.new("Frame")
                    f.AnchorPoint = Vector2.new(0.5, 0.5)
                    f.Position = UDim2.fromScale(cx, cy)
                    f.Size = UDim2.fromOffset(px, px * (0.7 + math.random() * 0.6))
                    f.Rotation = math.random(0, 360)
                    f.BackgroundColor3 = col
                    f.BackgroundTransparency = tr
                    f.BorderSizePixel = 0
                    Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
                    f.Parent = inkGroup
                end
                for _ = 1, (gojoLow and 4 or 7) do
                    local cx, cy = 0.06 + math.random() * 0.88, 0.1 + math.random() * 0.8
                    for _ = 1, 5 do
                        local a, d = math.random() * math.pi * 2, math.random() * 0.07
                        local bx, by = cx + math.cos(a) * d * 0.5, cy + math.sin(a) * d
                        local px = 40 + math.random() * 150
                        blob(bx, by, px * 1.5, Color3.fromRGB(190, 225, 255), 0.6)
                        blob(bx, by, px, GOJO_WHITE, 0.03)
                    end
                end
            end

            local rt0 = os.clock()
            RunService:BindToRenderStep(renderName, Enum.RenderPriority.Camera.Value + 1, function(dt)
                local t = os.clock() - rt0
                if aimFrames > 0 and cam and myHrp and myHrp.Parent then
                    aimFrames = aimFrames - 1
                    local p = myHrp.Position
                    cam.CFrame = CFrame.lookAt(p + Vector3.new(0, 4, -13), p + Vector3.new(0, 6, 40))
                end
                if linesOn then
                    for _, ln in ipairs(lineData) do
                        ln.r = ln.r + ln.sp * dt
                        if ln.r > 650 then ln.r = 40 end
                        local pos = ln.V + ln.d * ln.r
                        ln.part.CFrame = CFrame.lookAt(pos, pos + ln.d)
                    end
                end
                if L then
                    L.rainbowGrad.Rotation = (L.rainbowGrad.Rotation + 22 * dt) % 360
                    L.swirlGrad.Rotation = (L.swirlGrad.Rotation - 12 * dt) % 360
                    for _, w in ipairs(L.wisps) do
                        w.g.Rotation = (w.g.Rotation + w.speed * dt) % 360
                    end
                end
                if iAmTarget and paralyzed and cam then
                    cam.FieldOfView = oldFov + math.sin(t * 7) * 3
                    cam.CFrame = cam.CFrame * CFrame.Angles(
                        (math.random() - 0.5) * 0.008, (math.random() - 0.5) * 0.008, (math.random() - 0.5) * 0.012)
                end
            end)
        end

        if not waitUntil(0.9) then return end
        if flash then gojoTw(flash, 0.25, { BackgroundTransparency = 0 }) end

        if not waitUntil(1.15) then return end
        if participant then
            returnCF = myHrp.CFrame
            myHrp.AssemblyLinearVelocity = Vector3.zero
            myHrp.CFrame = iAmCaster and casterSpot or targetSpot
            teleported = true
            aimFrames = 12
            if iAmTarget then
                myHrp.Anchored = true
                myHum.WalkSpeed = 0
                myHum.JumpPower = 0
                pcall(function() myHum.JumpHeight = 0 end)
                pcall(function()
                    local an = myHum:FindFirstChildOfClass("Animator") or myHum
                    for _, tr in ipairs(an:GetPlayingAnimationTracks()) do
                        tr:AdjustSpeed(0)
                        table.insert(frozen, tr)
                    end
                end)
                paralyzed = true
            end
            setLook("A", 0)
            gojoTw(cc, 0.6, { TintColor = Color3.fromRGB(255, 190, 255), Saturation = 0.25, Contrast = 0.2 })
            gojoTw(bloom, 0.6, { Intensity = 0.9, Size = 30 })
            linesOn = true
            for _, ln in ipairs(lineData) do gojoTw(ln.part, 0.5, { Transparency = 0.1 }) end
            gojoTw(flash, 1.1, { BackgroundTransparency = 1 })
            if cam then gojoTw(cam, 1.1, { FieldOfView = oldFov }) end
        end

        if not waitUntil(4.0) then return end
        if casterTrack then pcall(function() casterTrack:Stop(0.5) end) end
        if iAmCaster then pcall(function() sHum.WalkSpeed = oldCasterWS end) end

        if participant then
            for _, ln in ipairs(lineData) do gojoTw(ln.part, 0.9, { Transparency = 1 }) end
            task.delay(1.0, function() linesOn = false end)
            setLook("B", 1.2)
            gojoTw(cc, 1.2, { TintColor = Color3.fromRGB(190, 225, 255), Saturation = 0.1, Contrast = 0.25 })
            for _, e in ipairs(smokes) do e.Enabled = true e:Emit(4) end
            for _, e in ipairs(splashE) do e.Enabled = true e:Emit(3) end

            local holeAnchor = gojoMkp(folder, Vector3.new(1, 1, 1), CFrame.new(holeC), GOJO_WHITE, nil, 1)
            local rootF
            bb, rootF, L = gojoBuildHole(holeAnchor, GOJO_HOLE_STUDS)
            gojoTw(rootF, 0.9, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Back)
            if inkGroup then gojoTw(inkGroup, 1.4, { GroupTransparency = 0 }) end
            if cam then
                gojoTw(cam, 0.3, { FieldOfView = oldFov - 8 })
                task.delay(0.35, function()
                    if running and cam then gojoTw(cam, 1.2, { FieldOfView = oldFov }, Enum.EasingStyle.Quint) end
                end)
            end
        end

        if not waitUntil(5.2) then return end
        if participant and L then
            task.delay(0.4, function()
                if not running then return end
                for _, s in ipairs(L.splash) do
                    task.delay(math.random() * 0.25, function()
                        if running and s.f.Parent then
                            gojoTw(s.f, 0.35, { Size = UDim2.fromScale(s.w, s.h) }, Enum.EasingStyle.Back)
                        end
                    end)
                end
            end)
        end

        local h0 = (iAmTarget and myHum) and myHum.Health or 0
        local st = os.clock()
        while alive() and os.clock() - st < GOJO_HOLD do
            if iAmTarget and myHum and myHum.Parent and myHum.Health > 0 then
                local a = (os.clock() - st) / GOJO_HOLD
                myHum.Health = math.min(myHum.Health, h0 * (1 - a))
            end
            task.wait(0.08)
        end
        if alive() and iAmTarget and myHum and myHum.Parent then
            if myHrp then myHrp.Anchored = false end
            paralyzed = false
            myHum.Health = 0
        end
    end)

    running = false
    pcall(function() RunService:UnbindFromRenderStep(renderName) end)
    pcall(function()
        if flash then
            flash.BackgroundColor3 = GOJO_WHITE
            flash.BackgroundTransparency = 0.15
        end
        task.wait(0.2)
        if participant and teleported and returnCF and myHrp and myHrp.Parent and myHum and myHum.Health > 0 then
            myHrp.AssemblyLinearVelocity = Vector3.zero
            myHrp.CFrame = returnCF
            if cam then
                for _ = 1, 6 do
                    local p = myHrp.Position
                    cam.CFrame = CFrame.lookAt(p - oldLook * 12 + Vector3.new(0, 3, 0), p + oldLook * 40)
                    RunService.RenderStepped:Wait()
                end
            end
        end
    end)
    pcall(function()
        if iAmTarget then
            if myHrp and myHrp.Parent and paralyzed then myHrp.Anchored = false end
            if myHum and myHum.Parent then
                myHum.WalkSpeed = oldWS
                myHum.JumpPower = oldJP
            end
            for _, tr in ipairs(frozen) do pcall(function() tr:AdjustSpeed(1) end) end
            paralyzed = false
        end
        if iAmCaster then sHum.WalkSpeed = oldCasterWS end
        if casterTrack then casterTrack:Stop(0.3) end
    end)
    pcall(function() if cam then cam.FieldOfView = oldFov end end)
    pcall(function() folder:Destroy() end)
    pcall(function() if bb then bb:Destroy() end end)
    pcall(function() if domainSky then domainSky:Destroy() end end)
    pcall(function()
        if domainSnd then
            gojoTw(domainSnd, 0.8, { Volume = 0 })
            Debris:AddItem(domainSnd, 1)
        end
    end)
    pcall(function() if cc then cc:Destroy() end end)
    pcall(function() if bloom then bloom:Destroy() end end)
    for k, v in pairs(saved) do pcall(function() Lighting[k] = v end) end
    for _, a in ipairs(hiddenAtm) do pcall(function() a.Parent = Lighting end) end
    for _, a in ipairs(hiddenSky) do pcall(function() a.Parent = Lighting end) end
    if flash then pcall(function() gojoTw(flash, 0.9, { BackgroundTransparency = 1 }) end) end
    task.delay(1.0, function() pcall(function() if gui then gui:Destroy() end end) end)
    if iAmCaster then gojoCdEnd = os.clock() + GOJO_COOLDOWN end
    gojoBusy = false
end

local commandMap = {
    KILL = "KILL", KILLPLUS = "KILLPLUS", LOOPKILL = "LOOPKILL", UNLOOPKILL = "UNLOOPKILL",
    SIT = "SIT", LOOPSIT = "LOOPSIT", UNLOOPSIT = "UNLOOPSIT", VERIFIQUE = "VERIFIQUE",
    FREEZE = "FREEZE", UNFREEZE = "UNFREEZE", BRING = "BRING", JAIL = "JAIL", UNJAIL = "UNJAIL",
    CASTIGO = "CASTIGO", UNCASTIGO = "UNCASTIGO", DESCASTIGO = "DESCASTIGO",
    KICK = "KICK", FLING = "FLING", BACKROOMS = "BACKROOMS", UNBACKROOMS = "UNBACKROOMS",
}

track(LocalPlayer.Chatted:Connect(function(message)
    local raw = tostring(message or ""):gsub("^/", "")
    local args = string.split(raw, " ")
    local cmdKey = string.upper(args[1] or "")
    local cmd = commandMap[cmdKey]
    if not cmd then return end

    local targetStr = args[2]
    local resolvedTarget = LocalPlayer.Name
    if targetStr and targetStr ~= "" then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr.Name:lower() == targetStr:lower() or plr.DisplayName:lower() == targetStr:lower() then
                resolvedTarget = plr.Name
                break
            end
        end
    end

    if Players:FindFirstChild(resolvedTarget) ~= LocalPlayer then return end

    if cmd == "KILL" then resetLocalPlayer()
    elseif cmd == "KILLPLUS" then killPlusPlayer(LocalPlayer)
    elseif cmd == "LOOPKILL" then startLoopKill()
    elseif cmd == "UNLOOPKILL" then stopLoopKill()
    elseif cmd == "SIT" then sitLocalPlayer()
    elseif cmd == "LOOPSIT" then startLoopSit()
    elseif cmd == "UNLOOPSIT" then stopLoopSit()
    elseif cmd == "VERIFIQUE" then runVerifyCheck()
    elseif cmd == "FREEZE" then freezeLocalPlayer()
    elseif cmd == "UNFREEZE" then unfreezeLocalPlayer()
    elseif cmd == "BRING" then bringToSender(message:match("^/bring%s+(%S+)") or "")
    elseif cmd == "JAIL" then CreateAndManageJail(LocalPlayer)
    elseif cmd == "UNJAIL" then RemoveJail(LocalPlayer)
    elseif cmd == "CASTIGO" then CastigoPlayer(LocalPlayer)
    elseif cmd == "UNCASTIGO" or cmd == "DESCASTIGO" then DescastigoPlayer(LocalPlayer)
    elseif cmd == "KICK" then kickLocalPlayer()
    elseif cmd == "FLING" then flingLocalPlayer()
    elseif cmd == "BACKROOMS" then task.spawn(backrooms)
    elseif cmd == "UNBACKROOMS" then task.spawn(unbackrooms)
    end
end))

if not CanUse then return end

local themeName = "Dark"
do
    local okTheme = pcall(function()
        WindUI:AddTheme({
            Name = "Cinza",
            Accent = Color3.fromRGB(175, 175, 180),
            Dialog = Color3.fromRGB(34, 34, 38),
            Outline = Color3.fromRGB(90, 90, 96),
            Text = Color3.fromRGB(235, 235, 240),
            Placeholder = Color3.fromRGB(150, 150, 156),
            Background = Color3.fromRGB(30, 30, 34),
            Button = Color3.fromRGB(52, 52, 58),
            Icon = Color3.fromRGB(190, 190, 196),
        })
    end)
    if okTheme then themeName = "Cinza" end
end

Window = WindUI:CreateWindow({
    Title = "Ghost HUB | ADMIN",
    Icon = "shield",
    Author = "By Fantasma1l",
    Folder = "GhostHubAdmin",
    Size = UDim2.fromOffset(300, 300),
    Transparent = true,
    Theme = themeName,
    Resizable = true,
    SideBarWidth = 175,
    HideSearchBar = false,
    ScrollBarEnabled = true,
    User = { Enabled = true, Anonymous = false, Callback = function() end }
})
pcall(function() WindUI:SetTheme(themeName) end)

task.spawn(function()
    local GRAY = Color3.fromRGB(175, 175, 180)
    local BG_MIN, BG_MAX = 0.13, 0.26

    local function findWindowGui()
        local roots = { CoreGui, PlayerGui }
        if type(gethui) == "function" then
            local okH, h = pcall(gethui)
            if okH and h then table.insert(roots, h) end
        end
        for _, root in ipairs(roots) do
            for _, d in ipairs(root:GetChildren()) do
                if d:IsA("ScreenGui") then
                    local n = d.Name:lower()
                    if n:find("windui", 1, true) or n:find("ghosthubadmin", 1, true) then
                        return d
                    end
                end
            end
        end
        return nil
    end

    local gui
    for _ = 1, 40 do
        gui = findWindowGui()
        if gui then break end
        task.wait(0.15)
    end
    if not gui then return end
    task.wait(0.4)

    local all = gui:GetDescendants()

    pcall(function()
        local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1000, 600)
        local frame
        for i, d in ipairs(all) do
            if (d:IsA("TextLabel") or d:IsA("TextButton")) and (
                d.Text:find("Ghost HUB", 1, true) or d.Text:find("By Fantasma1l", 1, true)
            ) then
                local cur = d.Parent
                while cur and not cur:IsA("ScreenGui") do
                    if cur:IsA("Frame") or cur:IsA("CanvasGroup") then
                        local s = cur.AbsoluteSize
                        if s.X >= 220 and s.Y >= 180 and s.X < vp.X * 0.95 and s.Y < vp.Y * 0.95 then
                            frame = cur
                        end
                    end
                    cur = cur.Parent
                end
                if frame then break end
            end
        end
        if frame then
            local oldBg = frame:FindFirstChild("FundoGhostAdmin", true)
            if oldBg then oldBg:Destroy() end

            local bg = Instance.new("ImageLabel")
            bg.Name = "FundoGhostAdmin"
            bg.Size = UDim2.fromScale(1, 1)
            bg.Position = UDim2.fromScale(0, 0)
            bg.BackgroundTransparency = 1
            bg.BorderSizePixel = 0
            bg.Image = "rbxassetid://106727648293359"
            bg.ScaleType = Enum.ScaleType.Crop
            bg.ImageTransparency = 0.25
            bg.ZIndex = 1
            bg.Parent = frame

            local corner = Instance.new("UICorner")
            local fc = frame:FindFirstChildOfClass("UICorner")
            corner.CornerRadius = fc and fc.CornerRadius or UDim.new(0, 12)
            corner.Parent = bg

            local function lift(d)
                if d ~= bg and d:IsA("GuiObject") and d.ZIndex < 2 then d.ZIndex = 2 end
            end
            local fd = frame:GetDescendants()
            for i, d in ipairs(fd) do
                lift(d)
                if i % 200 == 0 then task.wait() end
            end
            track(frame.DescendantAdded:Connect(lift))
        end
    end)

    for _, d in ipairs(all) do
        if (d:IsA("TextLabel") or d:IsA("TextButton")) then
            local up = d.Text:upper()
            if up:find("GHOST HUB", 1, true) and up:find("ADMIN", 1, true) then
                d.RichText = false
                d.TextColor3 = Color3.new(1, 1, 1)
                local old = d:FindFirstChild("GhostAdminTitleGradient")
                if old then old:Destroy() end
                local g = Instance.new("UIGradient")
                g.Name = "GhostAdminTitleGradient"
                g.Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0, Color3.fromRGB(70, 70, 75)),
                    ColorSequenceKeypoint.new(0.22, Color3.fromRGB(120, 120, 126)),
                    ColorSequenceKeypoint.new(0.5, Color3.fromRGB(215, 215, 220)),
                    ColorSequenceKeypoint.new(0.78, Color3.fromRGB(120, 120, 126)),
                    ColorSequenceKeypoint.new(1, Color3.fromRGB(70, 70, 75))
                })
                g.Offset = Vector2.new(-1, 0)
                g.Parent = d
                TweenService:Create(g, TweenInfo.new(2.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), {
                    Offset = Vector2.new(1, 0)
                }):Play()
                break
            end
        end
    end

    local done = {}
    local function toGray(c)
        local _, _, v = c:ToHSV()
        local g = math.clamp(v * 0.9 + 0.06, BG_MIN, BG_MAX)
        return Color3.new(g, g, g)
    end

    local function style(o)
        if done[o] or not o.Parent then return end
        done[o] = true
        if o:IsA("TextLabel") or o:IsA("TextButton") then
            local t = o.Text:lower()
            if t:find("by fantasma1l", 1, true) or t == "fantasma1l" then o.TextColor3 = GRAY end
        elseif o:IsA("ImageLabel") or o:IsA("ImageButton") then
            if o.Name ~= "FundoGhostAdmin" and o.Image ~= "" then
                local s = o.AbsoluteSize
                if s.X > 0 and s.X <= 42 and s.Y <= 42 then o.ImageColor3 = GRAY end
            end
        elseif o:IsA("Frame") or o:IsA("ScrollingFrame") or o:IsA("CanvasGroup") then
            local s = o.AbsoluteSize
            if o.BackgroundTransparency < 0.95 and s.X >= 60 and s.Y >= 20 then
                local _, _, v = o.BackgroundColor3:ToHSV()
                if v <= 0.45 then o.BackgroundColor3 = toGray(o.BackgroundColor3) end
            end
        elseif o:IsA("UIStroke") then
            o.Color = GRAY
        elseif o:IsA("UIGradient") and o.Name ~= "GhostAdminTitleGradient" then
            local kps = {}
            for _, k in ipairs(o.Color.Keypoints) do
                local _, _, v = k.Value:ToHSV()
                kps[#kps + 1] = ColorSequenceKeypoint.new(k.Time, Color3.new(v, v, v))
            end
            if #kps >= 2 then o.Color = ColorSequence.new(kps) end
        end
    end

    for i, o in ipairs(all) do
        style(o)
        if i % 150 == 0 then task.wait() end
    end
    track(gui.DescendantAdded:Connect(function(o) task.delay(0.1, style, o) end))
end)

local TabComandos = Window:Tab({ Title = "Comandos", Icon = "terminal" })
Window:SelectTab(1)

local Dropdown = TabComandos:Dropdown({
    Title = "Selecionar Jogador",
    Values = getPlayersList(),
    Value = LocalPlayer.Name,
    Multi = false,
    AllowNone = true,
    Callback = function(option) TargetName = option or "" end
})
registerDropdown(Dropdown)

TabComandos:Section({ Title = "Administracao", TextXAlignment = "Left", TextSize = 17 })

local function cmdButton(title, desc, cmd)
    TabComandos:Button({
        Title = title, Desc = desc,
        Callback = function()
            if not CanUse then notifyDenied() return end
            if hasTarget() then SendSlashCommand(cmd, TargetName) end
        end
    })
end

cmdButton("/Kill", "Mata o jogador selecionado", "kill")
cmdButton("/KillPlus", "Mata e arremessa o jogador selecionado com blocos", "killplus")
cmdButton("/LoopKill", "Mata o jogador selecionado em loop", "loopkill")
cmdButton("/UnloopKill", "Desativa o LoopKill", "unloopkill")
cmdButton("/Sit", "Faz o jogador selecionado sentar", "sit")
cmdButton("/LoopSit", "Mantem o jogador selecionado sentado em loop", "loopsit")
cmdButton("/UnloopSit", "Desativa o LoopSit", "unloopsit")
cmdButton("/Verifique", "Verifica quem esta usando o Ghost Hub", "verifique")
cmdButton("/Freeze", "Freeze no jogador selecionado", "freeze")
cmdButton("/Unfreeze", "Remove o Freeze", "unfreeze")
cmdButton("/Bring", "Traz o jogador selecionado ate voce", "bring")
cmdButton("/Jail", "Prende o jogador selecionado", "jail")
cmdButton("/Unjail", "Remove a Jail", "unjail")
cmdButton("/Fling", "Arremessa o jogador selecionado", "fling")
cmdButton("/Castigo", "Manda o jogador selecionado para o castigo", "castigo")
cmdButton("/Uncastigo", "Remove o jogador selecionado do castigo", "uncastigo")
cmdButton("/Kick", "Remove o jogador selecionado da sessao", "kick")

local MapTab = Window:Tab({ Title = "Map", Icon = "map" })
MapTab:Section({ Title = "Mapas", TextXAlignment = "Left", TextSize = 17 })

MapTab:Button({
    Title = "Backrooms", Desc = "Entrar no mapa Backrooms",
    Callback = function()
        if not CanUse then notifyDenied() return end
        task.spawn(backrooms)
    end
})
MapTab:Button({
    Title = "Unbackrooms", Desc = "Sair do mapa Backrooms",
    Callback = function()
        if not CanUse then notifyDenied() return end
        task.spawn(unbackrooms)
    end
})

local ExpansionTab = Window:Tab({ Title = "Expansão", Icon = "flame" })
ExpansionTab:Section({ Title = "Dominios", TextXAlignment = "Left", TextSize = 17 })

ExpansionTab:Button({
    Title = "Sukuna", Desc = "Santuario Malevolente",
    Callback = function()
        if not CanUse then notifyDenied() return end
        task.spawn(function() runSukunaDomain(LocalPlayer.Name) end)
    end
})
ExpansionTab:Button({
    Title = "Gojo", Desc = "Expansao Ilimitada",
    Callback = function()
        if not CanUse then notifyDenied() return end
        task.spawn(function()
            local target = TargetName
            if not target or target == "" then target = LocalPlayer.Name end
            runGojoDomain(LocalPlayer.Name, target)
        end)
    end
})

local ranks = {
    fantasma1l40 = { "DONO" },
    darkadm_ofc = { "ADMIN" },
    influencer1 = { "INFLUENCER" },
}

local function killTag(p)
    local c = p and p.Character
    if not c then return end
    local o = c:FindFirstChild("RankTag", true)
    if o then o:Destroy() end
end

local function putTag(p)
    if not p then return end
    local info = ranks[string.lower(p.Name)]
    local c = p.Character
    if not c then return end
    killTag(p)
    if not info then return end

    local hd = c:FindFirstChild("Head") or c:WaitForChild("Head", 3)
    if not hd then return end

    local bb = Instance.new("BillboardGui")
    bb.Name = "RankTag"
    bb.Adornee = hd
    bb.Size = UDim2.fromOffset(500, 100)
    bb.StudsOffset = Vector3.new(0, 4, 0)
    bb.AlwaysOnTop = true
    bb.MaxDistance = 1500
    bb.Parent = hd

    local lb = Instance.new("TextLabel")
    lb.Size = UDim2.fromScale(1, 1)
    lb.BackgroundTransparency = 1
    lb.Text = info[1]
    lb.Font = Enum.Font.GothamBlack
    lb.TextScaled = true
    lb.TextColor3 = Color3.new(1, 1, 1)
    lb.TextStrokeTransparency = 0
    lb.TextStrokeColor3 = Color3.new(0, 0, 0)
    lb.Parent = bb

    local sc = Instance.new("UITextSizeConstraint")
    sc.MaxTextSize = 40
    sc.Parent = lb
end

local function watchPlayer(p)
    if not ranks[string.lower(p.Name)] then return end
    task.spawn(putTag, p)
    track(p.CharacterAdded:Connect(function()
        task.wait(0.4)
        putTag(p)
    end))
end

for _, p in ipairs(Players:GetPlayers()) do watchPlayer(p) end
track(Players.PlayerAdded:Connect(watchPlayer))
track(Players.PlayerRemoving:Connect(killTag))

local AvataTab = Window:Tab({ Title = "Avatar", Icon = "user" })
AvataTab:Section({ Title = "Avatar", TextXAlignment = "Left", TextSize = 17 })

AvataTab:Button({
    Title = "goner", Desc = "Goner Avatar",
Callback = function()
        if not CanUse then notifyDenied() return end
        task.spawn(function()
            local target = TargetName
            if not target or target == "" then target = LocalPlayer.Name end
            runGojoDomain(LocalPlayer.Name, target)
        end)
    end
})

task.delay(1, updateAllDropdowns)

print("GHOST HUB ADMIN CARREGADO")
