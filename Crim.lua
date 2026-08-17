local SCRIPT_NAME = "Wywerus"

local function loadRemoteModule(name, url)
    local downloaded, source = pcall(game.HttpGet, game, url)
    if not downloaded then
        error(string.format("[%s] could not download %s from %s: %s", SCRIPT_NAME, name, url, tostring(source)), 0)
    end

    local chunk, compileError = loadstring(source)
    if not chunk then
        error(string.format("[%s] could not compile %s: %s", SCRIPT_NAME, name, tostring(compileError)), 0)
    end

    local ran, module = pcall(chunk)
    if not ran then
        error(string.format("[%s] %s errored while initialising: %s", SCRIPT_NAME, name, tostring(module)), 0)
    end
    if type(module) ~= "table" then
        error(string.format("[%s] %s returned a %s instead of a module", SCRIPT_NAME, name, type(module)), 0)
    end

    return module
end

local Fluent = loadRemoteModule("Fluent", "https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua")
local SaveManager = loadRemoteModule("SaveManager", "https://raw.githubusercontent.com/dawid-scripts/Fluent/master/Addons/SaveManager.lua")
local InterfaceManager = loadRemoteModule("InterfaceManager", "https://raw.githubusercontent.com/dawid-scripts/Fluent/master/Addons/InterfaceManager.lua")

-- Сервисы
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera
if not Camera then
    error(string.format("[%s] workspace.CurrentCamera is not available", SCRIPT_NAME), 0)
end

---------------------------------------------------------
-- Отчёты об ошибках
---------------------------------------------------------

local ERROR_REPORT_INTERVAL = 5
local lastErrorReport = {}

-- Сообщает об ошибке в консоль и в UI, не чаще одного раза в ERROR_REPORT_INTERVAL секунд на контекст
local function reportError(context, err)
    local message = string.format("[%s] %s: %s", SCRIPT_NAME, context, tostring(err))

    local now = os.clock()
    local last = lastErrorReport[context]
    if last and (now - last) < ERROR_REPORT_INTERVAL then
        return message
    end
    lastErrorReport[context] = now

    warn(message)
    pcall(function()
        Fluent:Notify({ Title = SCRIPT_NAME, Content = message, Duration = 5 })
    end)

    return message
end

local function safeCall(context, fn, ...)
    local results = table.pack(pcall(fn, ...))
    if not results[1] then
        reportError(context, results[2])
        return false
    end
    return true, table.unpack(results, 2, results.n)
end

local function connectRenderStepped(context, callback)
    return RunService.RenderStepped:Connect(function(...)
        safeCall(context, callback, ...)
    end)
end

if type(Drawing) ~= "table" or type(Drawing.new) ~= "function" then
    error(string.format("[%s] this executor does not expose the Drawing library, ESP cannot run", SCRIPT_NAME), 0)
end

local function newDrawing(class)
    local created, drawing = pcall(Drawing.new, class)
    if not created then
        error(string.format("[%s] could not create a %s drawing: %s", SCRIPT_NAME, class, tostring(drawing)), 0)
    end
    return drawing
end

local function removeDrawing(context, drawing)
    if not drawing then return end
    safeCall(context, function()
        drawing:Remove()
    end)
end

local function destroyInstance(context, instance)
    if not instance then return end
    safeCall(context, function()
        instance:Destroy()
    end)
end

-- fireproximityprompt есть не во всех исполнителях, поэтому о его отсутствии нужно сообщать
local function firePrompt(prompt, ...)
    if type(fireproximityprompt) ~= "function" then
        reportError("Auto pickup", "this executor does not expose fireproximityprompt")
        return false
    end
    return (safeCall("fireproximityprompt", fireproximityprompt, prompt, ...))
end

-- Глобальный список союзников
_G.TeamList = {}

-- Создание главного окна
local Window = Fluent:CreateWindow({
    Title = "Wywerus",
    SubTitle = "v0.26",
    TabWidth = 160,
    Size = UDim2.fromOffset(600, 520),
    Acrylic = true,
    Theme = "Aqua",
    MinimizeKey = Enum.KeyCode.RightShift
})

-- Вкладки
local Tabs = {
    Main = Window:AddTab({ Title = "Main", Icon = "home" }),
    Aimbot = Window:AddTab({ Title = "Aimbot", Icon = "crosshair" }),
    Visuals = Window:AddTab({ Title = "Visuals", Icon = "eye" }),
    Automatic = Window:AddTab({ Title = "Automatic", Icon = "zap" }),
    TeamList = Window:AddTab({ Title = "Team List", Icon = "users" }),
    Settings = Window:AddTab({ Title = "UI Settings", Icon = "settings" })
}

---------------------------------------------------------
-- 1. Вкладка: Main
---------------------------------------------------------

Tabs.Main:AddParagraph({
    Title = "Wywerus Hub",
    Content = "Все модули успешно загружены!\nНажмите RightShift для сворачивания меню."
})

---------------------------------------------------------
-- 2. Вкладка: Aimbot
---------------------------------------------------------

local AimSettings = {
    Enabled = false,
    DrawFOV = true,
    WallCheck = true,
    FOV = 5,
    Smoothness = 0.15,
    Priority1 = "Head",             -- 70% Шанс
    Priority2 = "HumanoidRootPart"  -- 30% Шанс
}

local AimSection = Tabs.Aimbot:AddSection("Aim Assist Settings")

AimSection:AddToggle("Aim_Enabled", { Title = "Enable Aim Assist", Default = false }):OnChanged(function(v)
    AimSettings.Enabled = v
end)

AimSection:AddToggle("Aim_WallCheck", { Title = "Wall Check (Проверка стен)", Default = true }):OnChanged(function(v)
    AimSettings.WallCheck = v
end)

AimSection:AddToggle("Aim_DrawFOV", { Title = "Draw FOV Circle", Default = true }):OnChanged(function(v)
    AimSettings.DrawFOV = v
end)

AimSection:AddSlider("Aim_FOV", {
    Title = "FOV Radius",
    Default = 5,
    Min = 5,
    Max = 100,
    Rounding = 0,
    Callback = function(v)
        AimSettings.FOV = v
    end
})

AimSection:AddSlider("Aim_Smoothness", {
    Title = "Smoothness (Плавность)",
    Description = "Меньше = плавнее",
    Default = 15,
    Min = 1,
    Max = 100,
    Rounding = 0,
    Callback = function(v)
        AimSettings.Smoothness = v / 100
    end
})

local BoneOptions = { "Head", "HumanoidRootPart", "Torso", "UpperTorso", "LowerTorso" }

AimSection:AddDropdown("Aim_Priority1", {
    Title = "Priority 1 (70% Шанс)",
    Description = "Основная кость для наводки",
    Values = BoneOptions,
    Multi = false,
    Default = 1,
    Callback = function(v)
        AimSettings.Priority1 = v
    end
})

AimSection:AddDropdown("Aim_Priority2", {
    Title = "Priority 2 (30% Шанс)",
    Description = "Вторичная кость для наводки",
    Values = BoneOptions,
    Multi = false,
    Default = 2,
    Callback = function(v)
        AimSettings.Priority2 = v
    end
})

-- Отрисовка FOV
local FOVCircle = newDrawing("Circle")
FOVCircle.Thickness = 1.5
FOVCircle.Color = Color3.fromRGB(255, 0, 0)
FOVCircle.Filled = false
FOVCircle.Transparency = 0.7
FOVCircle.Visible = false

local function GetCenterOfScreen()
    return Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
end

-- Функция проверки видимости цели
local function IsPartVisible(targetPart, targetCharacter)
    if not AimSettings.WallCheck then return true end

    local origin = Camera.CFrame.Position
    local destination = targetPart.Position
    local direction = destination - origin

    local raycastParams = RaycastParams.new()
    raycastParams.FilterType = Enum.RaycastFilterType.Exclude

    local ignoreList = { Camera }
    if LocalPlayer.Character then table.insert(ignoreList, LocalPlayer.Character) end
    if targetCharacter then table.insert(ignoreList, targetCharacter) end

    raycastParams.FilterDescendantsInstances = ignoreList
    raycastParams.IgnoreWater = true

    local currentOrigin = origin
    local remainingDirection = direction

    for i = 1, 10 do
        local result = workspace:Raycast(currentOrigin, remainingDirection, raycastParams)

        if not result then
            return true
        end

        local hitPart = result.Instance

        local isNonSolid = not hitPart.CanCollide
        local isTransparent = hitPart.Transparency >= 0.75
        local lowerName = hitPart.Name:lower()
        local isTriggerName = lowerName:find("invisible") 
            or lowerName:find("barrier") 
            or lowerName:find("clip") 
            or lowerName:find("zone")

        if isNonSolid or isTransparent or isTriggerName then
            table.insert(ignoreList, hitPart)
            raycastParams.FilterDescendantsInstances = ignoreList

            currentOrigin = result.Position + (direction.Unit * 0.1)
            remainingDirection = destination - currentOrigin
        else
            return false
        end
    end

    return false
end

local currentLockedPlayer = nil
local currentLockedPart = nil

local function PickBoneForTarget(character)
    if not character then return nil end

    local roll = math.random(1, 100)
    local chosenName = (roll <= 70) and AimSettings.Priority1 or AimSettings.Priority2

    local bone = character:FindFirstChild(chosenName)
    if not bone and chosenName == "Torso" then
        bone = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
    end

    if not bone then
        bone = character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart")
    end

    return bone
end

local function GetCurrentTargetPart()
    local centerScreen = GetCenterOfScreen()
    local maxDistance = AimSettings.FOV * 10

    if currentLockedPlayer and currentLockedPart then
        local character = currentLockedPlayer.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")

        if character and humanoid and humanoid.Health > 0 and currentLockedPart:IsDescendantOf(character) then
            local screenPos, onScreen = Camera:WorldToViewportPoint(currentLockedPart.Position)
            if onScreen and IsPartVisible(currentLockedPart, character) then
                local distance = (Vector2.new(screenPos.X, screenPos.Y) - centerScreen).Magnitude
                if distance <= maxDistance then
                    return currentLockedPart
                end
            end
        end
    end

    currentLockedPlayer = nil
    currentLockedPart = nil

    local closestPlayer = nil
    local closestBone = nil
    local shortestDistance = maxDistance

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and not _G.TeamList[player.Name] then
            local character = player.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            if character and humanoid and humanoid.Health > 0 then
                local candidateBone = PickBoneForTarget(character)
                if candidateBone then
                    local screenPos, onScreen = Camera:WorldToViewportPoint(candidateBone.Position)
                    if onScreen and IsPartVisible(candidateBone, character) then
                        local distance = (Vector2.new(screenPos.X, screenPos.Y) - centerScreen).Magnitude
                        if distance < shortestDistance then
                            shortestDistance = distance
                            closestPlayer = player
                            closestBone = candidateBone
                        end
                    end
                end
            end
        end
    end

    if closestPlayer and closestBone then
        currentLockedPlayer = closestPlayer
        currentLockedPart = closestBone
        return currentLockedPart
    end

    return nil
end

connectRenderStepped("Aim assist", function()
    local centerScreen = GetCenterOfScreen()
    
    FOVCircle.Position = centerScreen
    FOVCircle.Radius = AimSettings.FOV * 10
    FOVCircle.Visible = AimSettings.DrawFOV and AimSettings.Enabled

    if AimSettings.Enabled then
        local targetPart = GetCurrentTargetPart()
        if targetPart then
            local targetCFrame = CFrame.new(Camera.CFrame.Position, targetPart.Position)
            Camera.CFrame = Camera.CFrame:Lerp(targetCFrame, AimSettings.Smoothness)
        end
    else
        currentLockedPlayer = nil
        currentLockedPart = nil
    end
end)

---------------------------------------------------------
-- 3. Вкладка: Visuals (ESP Options & World)
---------------------------------------------------------

local ESP_Settings = {
    Names = false,
    Distance = false,
    HealthBar = false,
    Chams = false,
    TextSize = 13,
    Color = Color3.fromRGB(0, 255, 255),
    TeamColor = Color3.fromRGB(0, 255, 0)
}

local VisualsSection = Tabs.Visuals:AddSection("ESP Options")

VisualsSection:AddToggle("ESP_Names", { Title = "Show Names", Default = false }):OnChanged(function(v) ESP_Settings.Names = v end)
VisualsSection:AddToggle("ESP_Distance", { Title = "Show Distance", Default = false }):OnChanged(function(v) ESP_Settings.Distance = v end)
VisualsSection:AddToggle("ESP_HealthBar", { Title = "Health Bar", Default = false }):OnChanged(function(v) ESP_Settings.HealthBar = v end)
VisualsSection:AddToggle("ESP_Chams", { Title = "Chams (Highlight)", Default = false }):OnChanged(function(v) ESP_Settings.Chams = v end)

VisualsSection:AddSlider("ESP_TextSize", {
    Title = "Text Size",
    Description = "Размер шрифта имён и дистанции",
    Default = 13,
    Min = 8,
    Max = 24,
    Rounding = 0,
    Callback = function(v) ESP_Settings.TextSize = v end
})

VisualsSection:AddColorpicker("ESP_Color", {
    Title = "ESP Color",
    Default = Color3.fromRGB(0, 255, 255)
}):OnChanged(function(v) ESP_Settings.Color = v end)

---------------------------------------------------------
-- Visuals: World & Environment (ATMs, Shops & Piles ESP)
---------------------------------------------------------

local WorldSection = Tabs.Visuals:AddSection("World & Environment")

-- Настройки ESP ATMs
local ATM_Settings = {
    Enabled = false,
    TextSize = 14
}

WorldSection:AddToggle("ESP_ATMs", { Title = "ESP ATMs", Default = false }):OnChanged(function(v)
    ATM_Settings.Enabled = v
end)

WorldSection:AddSlider("ATM_TextSize", {
    Title = "ATM Text Size",
    Default = 14,
    Min = 8,
    Max = 26,
    Rounding = 0,
    Callback = function(v) ATM_Settings.TextSize = v end
})

-- Настройки ESP Dealers & Armory
local Shop_Settings = {
    Dealers = false,
    Armory = false,
    TextSize = 14,
    Color = Color3.fromRGB(170, 0, 255) -- Фиолетовый
}

WorldSection:AddToggle("ESP_Dealers", { Title = "ESP Dealers", Default = false }):OnChanged(function(v)
    Shop_Settings.Dealers = v
end)

WorldSection:AddToggle("ESP_Armory", { Title = "ESP Armory (Only Text)", Default = false }):OnChanged(function(v)
    Shop_Settings.Armory = v
end)

WorldSection:AddSlider("Shop_TextSize", {
    Title = "Shops Text Size",
    Default = 14,
    Min = 8,
    Max = 26,
    Rounding = 0,
    Callback = function(v) Shop_Settings.TextSize = v end
})

-- Настройки ESP Мусора (SpawnedPiles)
local Piles_ESP_Settings = {
    Enabled = false,
    TextSize = 14,
    Color = Color3.fromRGB(255, 140, 0) -- Ярко-оранжевый
}

WorldSection:AddToggle("ESP_Piles", { Title = "ESP Piles (Мусор)", Default = false }):OnChanged(function(v)
    Piles_ESP_Settings.Enabled = v
end)

WorldSection:AddSlider("Piles_TextSize", {
    Title = "Piles Text Size",
    Default = 14,
    Min = 8,
    Max = 26,
    Rounding = 0,
    Callback = function(v) Piles_ESP_Settings.TextSize = v end
})

local DefaultLighting = {
    Brightness = Lighting.Brightness,
    ClockTime = Lighting.ClockTime,
    FogEnd = Lighting.FogEnd,
    GlobalShadows = Lighting.GlobalShadows,
    Ambient = Lighting.Ambient,
    OutdoorAmbient = Lighting.OutdoorAmbient
}

-- Fullbright
local FullbrightEnabled = false
WorldSection:AddToggle("World_Fullbright", { Title = "Fullbright", Default = false }):OnChanged(function(v)
    FullbrightEnabled = v
    if not v then
        Lighting.Brightness = DefaultLighting.Brightness
        Lighting.ClockTime = DefaultLighting.ClockTime
        Lighting.GlobalShadows = DefaultLighting.GlobalShadows
    end
end)

connectRenderStepped("Fullbright", function()
    if FullbrightEnabled then
        Lighting.Brightness = 2
        Lighting.ClockTime = 14
        Lighting.GlobalShadows = false
    end
end)

-- No Fog
local NoFogEnabled = false
WorldSection:AddToggle("World_NoFog", { Title = "No Fog", Default = false }):OnChanged(function(v)
    NoFogEnabled = v
    if not v then Lighting.FogEnd = DefaultLighting.FogEnd end
end)

connectRenderStepped("No fog", function()
    if NoFogEnabled then Lighting.FogEnd = 1e6 end
end)

-- Custom Ambience
local AmbienceEnabled = false
local AmbienceColor = Color3.fromRGB(128, 0, 255)

WorldSection:AddToggle("World_AmbienceToggle", { Title = "Custom Ambience", Default = false }):OnChanged(function(v)
    AmbienceEnabled = v
    if not v then
        Lighting.Ambient = DefaultLighting.Ambient
        Lighting.OutdoorAmbient = DefaultLighting.OutdoorAmbient
    end
end)

WorldSection:AddColorpicker("World_AmbienceColor", {
    Title = "Ambience Color",
    Default = Color3.fromRGB(128, 0, 255)
}):OnChanged(function(v)
    AmbienceColor = v
    if AmbienceEnabled then
        Lighting.Ambient = v
        Lighting.OutdoorAmbient = v
    end
end)

connectRenderStepped("Custom ambience", function()
    if AmbienceEnabled then
        Lighting.Ambient = AmbienceColor
        Lighting.OutdoorAmbient = AmbienceColor
    end
end)

-- Custom Skybox
local SkyboxPresets = {
    ["Purple Nebula"] = "rbxassetid://159454299",
    ["Night Sky"] = "rbxassetid://12064107",
    ["Pink Sunset"] = "rbxassetid://271042516",
    ["Cyberpunk"] = "rbxassetid://600886000"
}

local CurrentSky = nil
local CustomSkyEnabled = false
local SelectedSkyTexture = SkyboxPresets["Purple Nebula"]

local function ApplySkybox(assetId)
    if not CurrentSky then
        CurrentSky = Instance.new("Sky")
        CurrentSky.Name = "WywerusSky"
    end
    CurrentSky.SkyboxBk = assetId
    CurrentSky.SkyboxDn = assetId
    CurrentSky.SkyboxFt = assetId
    CurrentSky.SkyboxLf = assetId
    CurrentSky.SkyboxRt = assetId
    CurrentSky.SkyboxUp = assetId
    CurrentSky.Parent = Lighting
end

WorldSection:AddToggle("World_CustomSky", { Title = "Custom Skybox", Default = false }):OnChanged(function(v)
    CustomSkyEnabled = v
    if v then
        ApplySkybox(SelectedSkyTexture)
    else
        if CurrentSky then
            CurrentSky:Destroy()
            CurrentSky = nil
        end
    end
end)

WorldSection:AddDropdown("World_SkyPresets", {
    Title = "Skybox Preset",
    Values = { "Purple Nebula", "Night Sky", "Pink Sunset", "Cyberpunk" },
    Multi = false,
    Default = 1,
    Callback = function(Value)
        SelectedSkyTexture = SkyboxPresets[Value]
        if CustomSkyEnabled then ApplySkybox(SelectedSkyTexture) end
    end
})

---------------------------------------------------------
-- 4. Вкладка: Automatic (Деньги, Предметы, Мусор и Перезарядка)
---------------------------------------------------------

local AutoSection = Tabs.Automatic:AddSection("Auto Options")

local AutoMoneyPickup = false
local AutoToolsPickup = false
local AutoPilesPickup = false
local AutoReloadEnabled = false

local MONEY_RADIUS = 8     -- Радиус подбора денег
local TOOLS_RADIUS = 8     -- Радиус подбора предметов
local PILES_RADIUS = 8     -- Радиус подбора мусора
local PICKUP_DELAY = 0.5   -- Задержка проверки

AutoSection:AddToggle("Auto_Money", { 
    Title = "Auto Pickup Cash", 
    Description = "Подбирает наличные в области", 
    Default = false 
}):OnChanged(function(v) AutoMoneyPickup = v end)

AutoSection:AddToggle("Auto_Tools", { 
    Title = "Auto Pickup SpawnedTools", 
    Description = "Подбирает предметы из Filter.SpawnedTools", 
    Default = false 
}):OnChanged(function(v) AutoToolsPickup = v end)

AutoSection:AddToggle("Auto_Piles", { 
    Title = "Auto Pickup Piles (Мусор)", 
    Description = "Подбирает мусор из Filter.SpawnedPiles", 
    Default = false 
}):OnChanged(function(v) AutoPilesPickup = v end)

AutoSection:AddToggle("Auto_Reload", { 
    Title = "Auto Reload", 
    Description = "Авто-перезарядка", 
    Default = false 
}):OnChanged(function(v) 
    AutoReloadEnabled = v 
end)

---------------------------------------------------------
-- 4.1. Логика подбора ДЕНЕГ
---------------------------------------------------------
local MoneyKeywords = { "cash", "money", "bread", "dollar", "currency", "ruble" }

local function isMoneyPrompt(prompt)
    if not prompt or not prompt:IsA("ProximityPrompt") then return false end
    local promptObject = prompt.Parent
    if not promptObject then return false end

    local name = promptObject.Name:lower()
    local parentName = promptObject.Parent and promptObject.Parent.Name:lower() or ""
    local actionText = prompt.ActionText:lower()
    local objectText = prompt.ObjectText:lower()

    for _, keyword in ipairs(MoneyKeywords) do
        if name:find(keyword) or parentName:find(keyword) or actionText:find(keyword) or objectText:find(keyword) then
            return true
        end
    end
    return false
end

local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Exclude

local function processMoneyPickup(hrp)
    if not AutoMoneyPickup then return end
    
    overlapParams.FilterDescendantsInstances = { hrp.Parent }
    local nearbyParts = workspace:GetPartBoundsInRadius(hrp.Position, MONEY_RADIUS, overlapParams)

    for _, part in ipairs(nearbyParts) do
        local prompt = part:FindFirstChildWhichIsA("ProximityPrompt") 
            or (part.Parent and part.Parent:FindFirstChildWhichIsA("ProximityPrompt"))

        if prompt and prompt.Enabled and isMoneyPrompt(prompt) then
            firePrompt(prompt)
        end
    end
end

---------------------------------------------------------
-- 4.2. Логика подбора ПРЕДМЕТОВ (Filter.SpawnedTools)
---------------------------------------------------------

local function getSpawnedToolsFolder()
    local filterFolder = workspace:FindFirstChild("Filter")
    if filterFolder then
        return filterFolder:FindFirstChild("SpawnedTools")
    end
    return workspace:FindFirstChild("SpawnedTools", true)
end

local function processToolsPickup(hrpPosition)
    if not AutoToolsPickup then return end

    local folder = getSpawnedToolsFolder()
    if not folder then return end

    for _, descendant in ipairs(folder:GetDescendants()) do
        if descendant:IsA("ProximityPrompt") then
            descendant.RequiresLineOfSight = false
            
            if descendant.Enabled then
                local part = descendant:FindFirstAncestorWhichIsA("BasePart")
                local targetPosition = part and part.Position

                if not targetPosition then
                    local model = descendant:FindFirstAncestorWhichIsA("Model")
                    if model then
                        targetPosition = model:GetPivot().Position
                    end
                end

                if targetPosition then
                    local distance = (targetPosition - hrpPosition).Magnitude
                    if distance <= TOOLS_RADIUS then
                        firePrompt(descendant, 0, true)
                        firePrompt(descendant)
                    end
                end
            end
        end
    end
end

---------------------------------------------------------
-- 4.3. Логика подбора МУСОРА (Filter.SpawnedPiles)
---------------------------------------------------------

local function getSpawnedPilesFolder()
    local filterFolder = workspace:FindFirstChild("Filter")
    if filterFolder then
        return filterFolder:FindFirstChild("SpawnedPiles")
    end
    return workspace:FindFirstChild("SpawnedPiles", true)
end

local function processPilesPickup(hrpPosition)
    if not AutoPilesPickup then return end

    local folder = getSpawnedPilesFolder()
    if not folder then return end

    for _, descendant in ipairs(folder:GetDescendants()) do
        if descendant:IsA("ProximityPrompt") then
            descendant.RequiresLineOfSight = false
            
            if descendant.Enabled then
                local part = descendant:FindFirstAncestorWhichIsA("BasePart")
                local targetPosition = part and part.Position

                if not targetPosition then
                    local model = descendant:FindFirstAncestorWhichIsA("Model")
                    if model then
                        targetPosition = model:GetPivot().Position
                    end
                end

                if targetPosition then
                    local distance = (targetPosition - hrpPosition).Magnitude
                    if distance <= PILES_RADIUS then
                        firePrompt(descendant, 0, true)
                        firePrompt(descendant)
                    end
                end
            end
        end
    end
end

---------------------------------------------------------
-- 4.4. ЛОГИКА АВТО-ПЕРЕЗАРЯДКИ
---------------------------------------------------------

local lastReloadTime = 0

local function forcePressR()
    if (tick() - lastReloadTime) < 1.2 then 
        return 
    end
    lastReloadTime = tick()

    VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.R, false, game)
    task.wait(0.08)
    VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.R, false, game)
end

local function getAmmoObjectWithDebug()
    local charName = LocalPlayer.Name
    
    local charactersFolder = workspace:FindFirstChild("Characters")
    local character = (charactersFolder and charactersFolder:FindFirstChild(charName)) 
        or workspace:FindFirstChild(charName) 
        or LocalPlayer.Character

    if not character then
        return nil
    end

    local ammoObj = character:FindFirstChild("SERVER_Ammo", true)
    return ammoObj
end

local function processAutoReload()
    if not AutoReloadEnabled then return end
    
    local ammoObject = getAmmoObjectWithDebug()

    if ammoObject then
        if not ammoObject:IsA("ValueBase") then
            reportError("Auto reload", string.format("SERVER_Ammo is a %s, expected a value object", ammoObject.ClassName))
            return
        end

        local currentAmmo = ammoObject.Value
        if type(currentAmmo) == "number" and currentAmmo == 0 then
            forcePressR()
        end
    end
end

-- Главный цикл секции Automatic
task.spawn(function()
    while true do
        task.wait(PICKUP_DELAY)
        
        local character = LocalPlayer.Character
        local hrp = character and character:FindFirstChild("HumanoidRootPart")

        if hrp then
            safeCall("Auto pickup cash", processMoneyPickup, hrp)
            safeCall("Auto pickup tools", processToolsPickup, hrp.Position)
            safeCall("Auto pickup piles", processPilesPickup, hrp.Position)
        end
        safeCall("Auto reload", processAutoReload)
    end
end)

---------------------------------------------------------
-- 5. Вкладка: Team List
---------------------------------------------------------

local TeamSection = Tabs.TeamList:AddSection("Team Settings")

local function GetPlayerNames()
    local names = {}
    for _, plr in pairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            table.insert(names, plr.Name)
        end
    end
    return names
end

local TeamDropdown = TeamSection:AddDropdown("TeamListDropdown", {
    Title = "Выберите Тиммейтов",
    Description = "Игроки из списка подсвечиваются зелёным цветом",
    Values = GetPlayerNames(),
    Multi = true,
    Default = {},
    Callback = function(Value)
        _G.TeamList = Value
    end
})

TeamSection:AddButton({
    Title = "Обновить список игроков",
    Description = "Обновляет ники игроков на сервере",
    Callback = function()
        safeCall("Refresh team list", function()
            TeamDropdown:SetValues(GetPlayerNames())
        end)
    end
})

---------------------------------------------------------
-- Рендеринг ESP (Игроки + ATMs + Shopz + Piles)
---------------------------------------------------------

local Drawables = {}
local AtmDrawables = {}
local ShopDrawables = {}
local PilesDrawables = {}

-- Настройка ATM
local function SetupAtmESP(atmModel)
    if AtmDrawables[atmModel] then return end

    local text = newDrawing("Text")
    text.Visible = false
    text.Center = true
    text.Outline = true
    text.Color = Color3.fromRGB(255, 255, 0)

    local highlight = Instance.new("Highlight")
    highlight.Enabled = false
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.FillColor = Color3.fromRGB(255, 255, 0)
    highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
    highlight.FillTransparency = 0.5
    highlight.OutlineTransparency = 0

    AtmDrawables[atmModel] = { Text = text, Highlight = highlight }
end

-- Настройка Shopz (Dealers & Armory)
local function SetupShopESP(model)
    if ShopDrawables[model] then return end

    local text = newDrawing("Text")
    text.Visible = false
    text.Center = true
    text.Outline = true
    text.Color = Shop_Settings.Color

    local highlight = Instance.new("Highlight")
    highlight.Enabled = false
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.FillColor = Shop_Settings.Color
    highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
    highlight.FillTransparency = 0.5
    highlight.OutlineTransparency = 0

    ShopDrawables[model] = { Text = text, Highlight = highlight }
end

-- Настройка ESP Мусора (SpawnedPiles)
local function SetupPilesESP(obj)
    if PilesDrawables[obj] then return end

    local text = newDrawing("Text")
    text.Visible = false
    text.Center = true
    text.Outline = true
    text.Color = Piles_ESP_Settings.Color

    local highlight = Instance.new("Highlight")
    highlight.Enabled = false
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.FillColor = Piles_ESP_Settings.Color
    highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
    highlight.FillTransparency = 0.5
    highlight.OutlineTransparency = 0

    PilesDrawables[obj] = { Text = text, Highlight = highlight }
end

-- Настройка Игроков
local function ClearDrawings(player)
    local data = Drawables[player]
    if not data then return end

    -- Ссылка удаляется до очистки, чтобы сбой удаления не оставил игрока в таблице
    Drawables[player] = nil

    for _, drawing in pairs(data.Drawings) do
        removeDrawing("Player ESP cleanup", drawing)
    end
    destroyInstance("Player ESP cleanup", data.Highlight)
end

local function CreateDrawings(player)
    if player == LocalPlayer then return end
    
    local drawings = {
        Name = newDrawing("Text"),
        Distance = newDrawing("Text"),
        HealthOutline = newDrawing("Square"),
        HealthBar = newDrawing("Square")
    }

    drawings.Name.Visible = false
    drawings.Name.Center = true
    drawings.Name.Outline = true

    drawings.Distance.Visible = false
    drawings.Distance.Center = true
    drawings.Distance.Outline = true

    drawings.HealthOutline.Visible = false
    drawings.HealthOutline.Thickness = 1
    drawings.HealthOutline.Color = Color3.fromRGB(0, 0, 0)
    drawings.HealthOutline.Filled = false

    drawings.HealthBar.Visible = false
    drawings.HealthBar.Thickness = 1
    drawings.HealthBar.Filled = true

    local highlight = Instance.new("Highlight")
    highlight.Enabled = false
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop

    Drawables[player] = { Drawings = drawings, Highlight = highlight }
end

Players.PlayerRemoving:Connect(ClearDrawings)

-- Рендер-цикл
connectRenderStepped("ESP render", function()
    -- 1. Рендеринг Игроков
    for _, player in pairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            if not Drawables[player] then CreateDrawings(player) end

            local data = Drawables[player]
            if not data then continue end

            local character = player.Character
            local hrp = character and character:FindFirstChild("HumanoidRootPart")
            local head = character and character:FindFirstChild("Head")
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")

            local isTeammate = _G.TeamList[player.Name] == true
            local currentColor = isTeammate and ESP_Settings.TeamColor or ESP_Settings.Color

            if character and hrp and head and humanoid and humanoid.Health > 0 then
                local headWorldPos = head.Position + Vector3.new(0, 0.5, 0)
                local feetWorldPos = hrp.Position - Vector3.new(0, 3, 0)

                local headScreenPos, headOnScreen = Camera:WorldToViewportPoint(headWorldPos)
                local feetScreenPos, feetOnScreen = Camera:WorldToViewportPoint(feetWorldPos)

                if headOnScreen and feetOnScreen then
                    local topY = headScreenPos.Y
                    local bottomY = feetScreenPos.Y
                    local height = math.abs(bottomY - topY)
                    local width = height * 0.55
                    local posX = headScreenPos.X

                    -- Name ESP
                    if ESP_Settings.Names then
                        data.Drawings.Name.Size = ESP_Settings.TextSize
                        data.Drawings.Name.Text = player.Name
                        data.Drawings.Name.Position = Vector2.new(posX, topY - ESP_Settings.TextSize - 1)
                        data.Drawings.Name.Color = currentColor
                        data.Drawings.Name.Visible = true
                    else
                        data.Drawings.Name.Visible = false
                    end

                    -- Distance ESP
                    if ESP_Settings.Distance then
                        local dist = math.floor((hrp.Position - Camera.CFrame.Position).Magnitude)
                        data.Drawings.Distance.Size = ESP_Settings.TextSize
                        data.Drawings.Distance.Text = string.format("[%d m]", dist)
                        data.Drawings.Distance.Position = Vector2.new(posX, bottomY + 2)
                        data.Drawings.Distance.Color = Color3.fromRGB(220, 220, 220)
                        data.Drawings.Distance.Visible = true
                    else
                        data.Drawings.Distance.Visible = false
                    end

                    -- Health Bar
                    if ESP_Settings.HealthBar then
                        local healthPercent = math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1)
                        local barWidth = 2
                        local barX = posX - (width / 2) - barWidth - 3

                        data.Drawings.HealthOutline.Size = Vector2.new(barWidth + 2, height + 2)
                        data.Drawings.HealthOutline.Position = Vector2.new(barX - 1, topY - 1)
                        data.Drawings.HealthOutline.Visible = true

                        local barHeight = height * healthPercent
                        data.Drawings.HealthBar.Size = Vector2.new(barWidth, barHeight)
                        data.Drawings.HealthBar.Position = Vector2.new(barX, topY + (height - barHeight))
                        data.Drawings.HealthBar.Color = Color3.fromRGB(255 * (1 - healthPercent), 255 * healthPercent, 0)
                        data.Drawings.HealthBar.Visible = true
                    else
                        data.Drawings.HealthOutline.Visible = false
                        data.Drawings.HealthBar.Visible = false
                    end

                    -- Chams
                    if ESP_Settings.Chams then
                        data.Highlight.Parent = character
                        data.Highlight.FillColor = currentColor
                        data.Highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
                        data.Highlight.FillTransparency = 0.5
                        data.Highlight.OutlineTransparency = 0
                        data.Highlight.Enabled = true
                    else
                        data.Highlight.Enabled = false
                    end
                else
                    data.Drawings.Name.Visible = false
                    data.Drawings.Distance.Visible = false
                    data.Drawings.HealthOutline.Visible = false
                    data.Drawings.HealthBar.Visible = false
                    data.Highlight.Enabled = false
                end
            else
                data.Drawings.Name.Visible = false
                data.Drawings.Distance.Visible = false
                data.Drawings.HealthOutline.Visible = false
                data.Drawings.HealthBar.Visible = false
                data.Highlight.Enabled = false
            end
        end
    end

    -- 2. Рендеринг ESP ATMs (workspace.Map.ATMz)
    local atmFolder = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("ATMz")
    if atmFolder then
        for _, atm in ipairs(atmFolder:GetChildren()) do
            if atm:IsA("Model") or atm:IsA("BasePart") then
                if not AtmDrawables[atm] then SetupAtmESP(atm) end

                local data = AtmDrawables[atm]
                if data then
                    if ATM_Settings.Enabled then
                        local pivotPos = atm:GetPivot().Position
                        local screenPos, onScreen = Camera:WorldToViewportPoint(pivotPos)

                        if onScreen then
                            data.Text.Size = ATM_Settings.TextSize
                            data.Text.Text = "ATM"
                            data.Text.Color = Color3.fromRGB(255, 255, 0)
                            data.Text.Position = Vector2.new(screenPos.X, screenPos.Y)
                            data.Text.Visible = true

                            data.Highlight.Parent = atm
                            data.Highlight.FillColor = Color3.fromRGB(255, 255, 0)
                            data.Highlight.Enabled = true
                        else
                            data.Text.Visible = false
                            data.Highlight.Enabled = false
                        end
                    else
                        data.Text.Visible = false
                        data.Highlight.Enabled = false
                    end
                end
            end
        end
    end

    -- 3. Рендеринг ESP Shopz (workspace.Map.Shopz)
    local shopzFolder = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Shopz")
    if shopzFolder then
        for _, obj in ipairs(shopzFolder:GetChildren()) do
            if obj:IsA("Model") or obj:IsA("BasePart") then
                local isDealer = (obj.Name == "Dealer")
                local isArmory = (obj.Name == "ArmoryDealer")

                if isDealer or isArmory then
                    if not ShopDrawables[obj] then SetupShopESP(obj) end

                    local data = ShopDrawables[obj]
                    if data then
                        local shouldShow = (isDealer and Shop_Settings.Dealers) or (isArmory and Shop_Settings.Armory)

                        if shouldShow then
                            local pivotPos = obj:GetPivot().Position
                            local screenPos, onScreen = Camera:WorldToViewportPoint(pivotPos)

                            if onScreen then
                                data.Text.Size = Shop_Settings.TextSize
                                data.Text.Text = isDealer and "Dealer" or "Armory"
                                data.Text.Color = Shop_Settings.Color
                                data.Text.Position = Vector2.new(screenPos.X, screenPos.Y)
                                data.Text.Visible = true

                                if isDealer then
                                    data.Highlight.Parent = obj
                                    data.Highlight.FillColor = Shop_Settings.Color
                                    data.Highlight.Enabled = true
                                else
                                    data.Highlight.Enabled = false
                                end
                            else
                                data.Text.Visible = false
                                data.Highlight.Enabled = false
                            end
                        else
                            data.Text.Visible = false
                            data.Highlight.Enabled = false
                        end
                    end
                end
            end
        end
    end

    -- 4. Рендеринг ESP Мусора (Filter.SpawnedPiles) с фиксом зависания текста и чамсов вплотную
    local pilesFolder = getSpawnedPilesFolder()
    local activePiles = {}

    if pilesFolder then
        for _, obj in ipairs(pilesFolder:GetChildren()) do
            if obj:IsA("Model") or obj:IsA("BasePart") then
                activePiles[obj] = true
                if not PilesDrawables[obj] then SetupPilesESP(obj) end

                local data = PilesDrawables[obj]
                if data then
                    if Piles_ESP_Settings.Enabled then
                        local pivotPos = obj:GetPivot().Position
                        local screenPos, onScreen = Camera:WorldToViewportPoint(pivotPos)
                        local charHrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                        local distanceToPlayer = charHrp and (pivotPos - charHrp.Position).Magnitude or 999

                        if onScreen then
                            data.Text.Size = Piles_ESP_Settings.TextSize
                            data.Text.Text = "Pile"
                            data.Text.Color = Piles_ESP_Settings.Color
                            data.Text.Position = Vector2.new(screenPos.X, screenPos.Y)
                            data.Text.Visible = true

                            -- Отключаем Highlight, если подходим ближе 4 блоков, чтобы избежать багов роблекса
                            if distanceToPlayer > 4 then
                                data.Highlight.Parent = obj
                                data.Highlight.FillColor = Piles_ESP_Settings.Color
                                data.Highlight.Enabled = true
                            else
                                data.Highlight.Enabled = false
                            end
                        else
                            data.Text.Visible = false
                            data.Highlight.Enabled = false
                        end
                    else
                        data.Text.Visible = false
                        data.Highlight.Enabled = false
                    end
                end
            end
        end
    end

    -- Мгновенная очистка текста и чамсов удаленного/собранного мусора
    for obj, data in pairs(PilesDrawables) do
        if not activePiles[obj] then
            PilesDrawables[obj] = nil
            removeDrawing("Piles ESP cleanup", data.Text)
            destroyInstance("Piles ESP cleanup", data.Highlight)
        end
    end
end)

---------------------------------------------------------
-- 6. Менеджер UI и Сохранения
---------------------------------------------------------

SaveManager:SetLibrary(Fluent)
InterfaceManager:SetLibrary(Fluent)

SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({})

InterfaceManager:SetFolder("WywerusHub")
SaveManager:SetFolder("WywerusHub/configs")

safeCall("Interface section", function()
    InterfaceManager:BuildInterfaceSection(Tabs.Settings)
end)
safeCall("Config section", function()
    SaveManager:BuildConfigSection(Tabs.Settings)
end)

Window:SelectTab(1)

Fluent:Notify({
    Title = SCRIPT_NAME,
    Content = "Баг с текстом и чамсами мусора исправлен!",
    Duration = 3
})

safeCall("Autoload config", function()
    SaveManager:LoadAutoloadConfig()
end)