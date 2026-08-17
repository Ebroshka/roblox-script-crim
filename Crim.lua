local Fluent = loadstring(game:HttpGet("https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"))()
local SaveManager = loadstring(game:HttpGet("https://raw.githubusercontent.com/dawid-scripts/Fluent/master/Addons/SaveManager.lua"))()
local InterfaceManager = loadstring(game:HttpGet("https://raw.githubusercontent.com/dawid-scripts/Fluent/master/Addons/InterfaceManager.lua"))()

-- Сервисы
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- Глобальный список союзников
_G.TeamList = {}

---------------------------------------------------------
-- 0. Общие утилиты (UI, ESP, поиск объектов)
---------------------------------------------------------

local Util = {}

function Util.GetCenterOfScreen()
    return Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
end

function Util.WorldToScreen(worldPosition)
    local screenPos, onScreen = Camera:WorldToViewportPoint(worldPosition)
    return Vector2.new(screenPos.X, screenPos.Y), onScreen, screenPos
end

-- Тоггл, который пишет своё значение прямо в таблицу настроек
function Util.BindToggle(section, id, options, settings, key, onChanged)
    return section:AddToggle(id, options):OnChanged(function(v)
        settings[key] = v
        if onChanged then onChanged(v) end
    end)
end

-- Слайдер размера шрифта (settings.TextSize)
function Util.AddTextSizeSlider(section, id, options, settings)
    return section:AddSlider(id, {
        Title = options.Title,
        Description = options.Description,
        Default = settings.TextSize,
        Min = options.Min or 8,
        Max = options.Max or 26,
        Rounding = 0,
        Callback = function(v) settings.TextSize = v end
    })
end

function Util.NewESPText(color)
    local text = Drawing.new("Text")
    text.Visible = false
    text.Center = true
    text.Outline = true
    if color then text.Color = color end
    return text
end

function Util.NewHighlight(fillColor)
    local highlight = Instance.new("Highlight")
    highlight.Enabled = false
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    if fillColor then
        highlight.FillColor = fillColor
        highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
        highlight.FillTransparency = 0.5
        highlight.OutlineTransparency = 0
    end
    return highlight
end

function Util.GetObjectDrawables(store, key, color)
    local data = store[key]
    if not data then
        data = { Text = Util.NewESPText(color), Highlight = Util.NewHighlight(color) }
        store[key] = data
    end
    return data
end

function Util.HideObjectDrawables(data)
    data.Text.Visible = false
    data.Highlight.Enabled = false
end

function Util.RemoveObjectDrawables(store, key)
    local data = store[key]
    if not data then return end
    if data.Text then data.Text:Remove() end
    if data.Highlight then data.Highlight:Destroy() end
    store[key] = nil
end

-- Общий рендер ESP объектов мира: текст в точке пивота + опциональный чамс
-- config: { Enabled, Label, Color, TextSize, Highlight }
function Util.RenderObjectESP(store, object, config)
    local data = Util.GetObjectDrawables(store, object, config.Color)

    if not config.Enabled then
        Util.HideObjectDrawables(data)
        return data
    end

    local screenPos, onScreen = Util.WorldToScreen(object:GetPivot().Position)
    if not onScreen then
        Util.HideObjectDrawables(data)
        return data
    end

    data.Text.Size = config.TextSize
    data.Text.Text = config.Label
    data.Text.Color = config.Color
    data.Text.Position = screenPos
    data.Text.Visible = true

    if config.Highlight then
        data.Highlight.Parent = object
        data.Highlight.FillColor = config.Color
        data.Highlight.Enabled = true
    else
        data.Highlight.Enabled = false
    end

    return data
end

-- Папка внутри workspace.Filter (с фоллбэком на глобальный поиск)
function Util.GetFilterFolder(folderName)
    local filterFolder = workspace:FindFirstChild("Filter")
    if filterFolder then
        return filterFolder:FindFirstChild(folderName)
    end
    return workspace:FindFirstChild(folderName, true)
end

-- Папка внутри workspace.Map
function Util.GetMapFolder(folderName)
    local map = workspace:FindFirstChild("Map")
    return map and map:FindFirstChild(folderName)
end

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

Util.BindToggle(AimSection, "Aim_Enabled", { Title = "Enable Aim Assist", Default = false }, AimSettings, "Enabled")
Util.BindToggle(AimSection, "Aim_WallCheck", { Title = "Wall Check (Проверка стен)", Default = true }, AimSettings, "WallCheck")
Util.BindToggle(AimSection, "Aim_DrawFOV", { Title = "Draw FOV Circle", Default = true }, AimSettings, "DrawFOV")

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

local function AddBonePriorityDropdown(id, title, description, default, key)
    AimSection:AddDropdown(id, {
        Title = title,
        Description = description,
        Values = BoneOptions,
        Multi = false,
        Default = default,
        Callback = function(v)
            AimSettings[key] = v
        end
    })
end

AddBonePriorityDropdown("Aim_Priority1", "Priority 1 (70% Шанс)", "Основная кость для наводки", 1, "Priority1")
AddBonePriorityDropdown("Aim_Priority2", "Priority 2 (30% Шанс)", "Вторичная кость для наводки", 2, "Priority2")

-- Отрисовка FOV
local FOVCircle = Drawing.new("Circle")
FOVCircle.Thickness = 1.5
FOVCircle.Color = Color3.fromRGB(255, 0, 0)
FOVCircle.Filled = false
FOVCircle.Transparency = 0.7
FOVCircle.Visible = false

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

-- Дистанция от центра экрана до видимой кости (nil, если не видна)
local function GetScreenDistanceToBone(bone, character, centerScreen)
    local screenPos, onScreen = Util.WorldToScreen(bone.Position)
    if not onScreen or not IsPartVisible(bone, character) then return nil end
    return (screenPos - centerScreen).Magnitude
end

local function GetCurrentTargetPart()
    local centerScreen = Util.GetCenterOfScreen()
    local maxDistance = AimSettings.FOV * 10

    if currentLockedPlayer and currentLockedPart then
        local character = currentLockedPlayer.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")

        if character and humanoid and humanoid.Health > 0 and currentLockedPart:IsDescendantOf(character) then
            local distance = GetScreenDistanceToBone(currentLockedPart, character, centerScreen)
            if distance and distance <= maxDistance then
                return currentLockedPart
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
                    local distance = GetScreenDistanceToBone(candidateBone, character, centerScreen)
                    if distance and distance < shortestDistance then
                        shortestDistance = distance
                        closestPlayer = player
                        closestBone = candidateBone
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

RunService.RenderStepped:Connect(function()
    local centerScreen = Util.GetCenterOfScreen()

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

Util.BindToggle(VisualsSection, "ESP_Names", { Title = "Show Names", Default = false }, ESP_Settings, "Names")
Util.BindToggle(VisualsSection, "ESP_Distance", { Title = "Show Distance", Default = false }, ESP_Settings, "Distance")
Util.BindToggle(VisualsSection, "ESP_HealthBar", { Title = "Health Bar", Default = false }, ESP_Settings, "HealthBar")
Util.BindToggle(VisualsSection, "ESP_Chams", { Title = "Chams (Highlight)", Default = false }, ESP_Settings, "Chams")

Util.AddTextSizeSlider(VisualsSection, "ESP_TextSize", {
    Title = "Text Size",
    Description = "Размер шрифта имён и дистанции",
    Max = 24
}, ESP_Settings)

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
    TextSize = 14,
    Color = Color3.fromRGB(255, 255, 0) -- Жёлтый
}

Util.BindToggle(WorldSection, "ESP_ATMs", { Title = "ESP ATMs", Default = false }, ATM_Settings, "Enabled")
Util.AddTextSizeSlider(WorldSection, "ATM_TextSize", { Title = "ATM Text Size" }, ATM_Settings)

-- Настройки ESP Dealers & Armory
local Shop_Settings = {
    Dealers = false,
    Armory = false,
    TextSize = 14,
    Color = Color3.fromRGB(170, 0, 255) -- Фиолетовый
}

Util.BindToggle(WorldSection, "ESP_Dealers", { Title = "ESP Dealers", Default = false }, Shop_Settings, "Dealers")
Util.BindToggle(WorldSection, "ESP_Armory", { Title = "ESP Armory (Only Text)", Default = false }, Shop_Settings, "Armory")
Util.AddTextSizeSlider(WorldSection, "Shop_TextSize", { Title = "Shops Text Size" }, Shop_Settings)

-- Настройки ESP Мусора (SpawnedPiles)
local Piles_ESP_Settings = {
    Enabled = false,
    TextSize = 14,
    Color = Color3.fromRGB(255, 140, 0) -- Ярко-оранжевый
}

Util.BindToggle(WorldSection, "ESP_Piles", { Title = "ESP Piles (Мусор)", Default = false }, Piles_ESP_Settings, "Enabled")
Util.AddTextSizeSlider(WorldSection, "Piles_TextSize", { Title = "Piles Text Size" }, Piles_ESP_Settings)

local DefaultLighting = {
    Brightness = Lighting.Brightness,
    ClockTime = Lighting.ClockTime,
    FogEnd = Lighting.FogEnd,
    GlobalShadows = Lighting.GlobalShadows,
    Ambient = Lighting.Ambient,
    OutdoorAmbient = Lighting.OutdoorAmbient
}

local function ApplyLighting(properties)
    for name, value in pairs(properties) do
        Lighting[name] = value
    end
end

local function RestoreLighting(propertyNames)
    for _, name in ipairs(propertyNames) do
        Lighting[name] = DefaultLighting[name]
    end
end

-- Тоггл, который каждый кадр удерживает свои свойства Lighting и
-- возвращает их к исходным значениям при выключении
local function AddLightingToggle(id, options, propertyNames, getValues)
    local state = { Enabled = false }

    WorldSection:AddToggle(id, options):OnChanged(function(v)
        state.Enabled = v
        if v then
            ApplyLighting(getValues())
        else
            RestoreLighting(propertyNames)
        end
    end)

    RunService.RenderStepped:Connect(function()
        if state.Enabled then
            ApplyLighting(getValues())
        end
    end)

    return state
end

-- Fullbright
AddLightingToggle("World_Fullbright", { Title = "Fullbright", Default = false },
    { "Brightness", "ClockTime", "GlobalShadows" },
    function()
        return { Brightness = 2, ClockTime = 14, GlobalShadows = false }
    end)

-- No Fog
AddLightingToggle("World_NoFog", { Title = "No Fog", Default = false },
    { "FogEnd" },
    function()
        return { FogEnd = 1e6 }
    end)

-- Custom Ambience
local AmbienceColor = Color3.fromRGB(128, 0, 255)

local AmbienceState = AddLightingToggle("World_AmbienceToggle", { Title = "Custom Ambience", Default = false },
    { "Ambient", "OutdoorAmbient" },
    function()
        return { Ambient = AmbienceColor, OutdoorAmbient = AmbienceColor }
    end)

WorldSection:AddColorpicker("World_AmbienceColor", {
    Title = "Ambience Color",
    Default = Color3.fromRGB(128, 0, 255)
}):OnChanged(function(v)
    AmbienceColor = v
    if AmbienceState.Enabled then
        ApplyLighting({ Ambient = v, OutdoorAmbient = v })
    end
end)

-- Custom Skybox
local SkyboxPresetNames = { "Purple Nebula", "Night Sky", "Pink Sunset", "Cyberpunk" }
local SkyboxPresets = {
    ["Purple Nebula"] = "rbxassetid://159454299",
    ["Night Sky"] = "rbxassetid://12064107",
    ["Pink Sunset"] = "rbxassetid://271042516",
    ["Cyberpunk"] = "rbxassetid://600886000"
}

local CurrentSky = nil
local CustomSkyEnabled = false
local SelectedSkyTexture = SkyboxPresets["Purple Nebula"]

local SkyboxFaces = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" }

local function ApplySkybox(assetId)
    if not CurrentSky then
        CurrentSky = Instance.new("Sky")
        CurrentSky.Name = "WywerusSky"
    end
    for _, face in ipairs(SkyboxFaces) do
        CurrentSky[face] = assetId
    end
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
    Values = SkyboxPresetNames,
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

local AutoSettings = {
    Money = false,
    Tools = false,
    Piles = false,
    Reload = false
}

local MONEY_RADIUS = 8     -- Радиус подбора денег
local TOOLS_RADIUS = 8     -- Радиус подбора предметов
local PILES_RADIUS = 8     -- Радиус подбора мусора
local PICKUP_DELAY = 0.5   -- Задержка проверки

Util.BindToggle(AutoSection, "Auto_Money", {
    Title = "Auto Pickup Cash",
    Description = "Подбирает наличные в области",
    Default = false
}, AutoSettings, "Money")

Util.BindToggle(AutoSection, "Auto_Tools", {
    Title = "Auto Pickup SpawnedTools",
    Description = "Подбирает предметы из Filter.SpawnedTools",
    Default = false
}, AutoSettings, "Tools")

Util.BindToggle(AutoSection, "Auto_Piles", {
    Title = "Auto Pickup Piles (Мусор)",
    Description = "Подбирает мусор из Filter.SpawnedPiles",
    Default = false
}, AutoSettings, "Piles")

Util.BindToggle(AutoSection, "Auto_Reload", {
    Title = "Auto Reload",
    Description = "Авто-перезарядка",
    Default = false
}, AutoSettings, "Reload")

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
    if not AutoSettings.Money then return end

    overlapParams.FilterDescendantsInstances = { hrp.Parent }
    local nearbyParts = workspace:GetPartBoundsInRadius(hrp.Position, MONEY_RADIUS, overlapParams)

    for _, part in ipairs(nearbyParts) do
        local prompt = part:FindFirstChildWhichIsA("ProximityPrompt") 
            or (part.Parent and part.Parent:FindFirstChildWhichIsA("ProximityPrompt"))

        if prompt and prompt.Enabled and isMoneyPrompt(prompt) then
            if fireproximityprompt then
                fireproximityprompt(prompt)
            end
        end
    end
end

---------------------------------------------------------
-- 4.2. Общая логика подбора по ProximityPrompt
-- (Filter.SpawnedTools и Filter.SpawnedPiles)
---------------------------------------------------------

local function getPromptPosition(prompt)
    local part = prompt:FindFirstAncestorWhichIsA("BasePart")
    if part then return part.Position end

    local model = prompt:FindFirstAncestorWhichIsA("Model")
    return model and model:GetPivot().Position
end

local function processPromptPickup(folderName, hrpPosition, radius)
    local folder = Util.GetFilterFolder(folderName)
    if not folder then return end

    for _, descendant in ipairs(folder:GetDescendants()) do
        if descendant:IsA("ProximityPrompt") then
            descendant.RequiresLineOfSight = false

            if descendant.Enabled then
                local targetPosition = getPromptPosition(descendant)

                if targetPosition and (targetPosition - hrpPosition).Magnitude <= radius then
                    if fireproximityprompt then
                        fireproximityprompt(descendant, 0, true)
                        fireproximityprompt(descendant)
                    end
                end
            end
        end
    end
end

---------------------------------------------------------
-- 4.3. ЛОГИКА АВТО-ПЕРЕЗАРЯДКИ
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
    if not AutoSettings.Reload then return end

    local ammoObject = getAmmoObjectWithDebug()

    if ammoObject then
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
        
        pcall(function()
            if hrp then
                processMoneyPickup(hrp)
                if AutoSettings.Tools then
                    processPromptPickup("SpawnedTools", hrp.Position, TOOLS_RADIUS)
                end
                if AutoSettings.Piles then
                    processPromptPickup("SpawnedPiles", hrp.Position, PILES_RADIUS)
                end
            end
            processAutoReload()
        end)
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
        TeamDropdown:SetValues(GetPlayerNames())
    end
})

---------------------------------------------------------
-- Рендеринг ESP (Игроки + ATMs + Shopz + Piles)
---------------------------------------------------------

local Drawables = {}
local AtmDrawables = {}
local ShopDrawables = {}
local PilesDrawables = {}

local function IsESPObject(instance)
    return instance:IsA("Model") or instance:IsA("BasePart")
end

-- Настройка Игроков
local function ClearDrawings(player)
    if Drawables[player] then
        for _, drawing in pairs(Drawables[player].Drawings) do
            drawing:Remove()
        end
        if Drawables[player].Highlight then
            Drawables[player].Highlight:Destroy()
        end
        Drawables[player] = nil
    end
end

local function CreateDrawings(player)
    if player == LocalPlayer then return end

    local drawings = {
        Name = Util.NewESPText(),
        Distance = Util.NewESPText(),
        HealthOutline = Drawing.new("Square"),
        HealthBar = Drawing.new("Square")
    }

    drawings.HealthOutline.Visible = false
    drawings.HealthOutline.Thickness = 1
    drawings.HealthOutline.Color = Color3.fromRGB(0, 0, 0)
    drawings.HealthOutline.Filled = false

    drawings.HealthBar.Visible = false
    drawings.HealthBar.Thickness = 1
    drawings.HealthBar.Filled = true

    Drawables[player] = { Drawings = drawings, Highlight = Util.NewHighlight() }
end

local function HidePlayerESP(data)
    for _, drawing in pairs(data.Drawings) do
        drawing.Visible = false
    end
    data.Highlight.Enabled = false
end

Players.PlayerRemoving:Connect(ClearDrawings)

-- Рендер-цикл
RunService.RenderStepped:Connect(function()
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

                local headScreenPos, headOnScreen = Util.WorldToScreen(headWorldPos)
                local feetScreenPos, feetOnScreen = Util.WorldToScreen(feetWorldPos)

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
                    HidePlayerESP(data)
                end
            else
                HidePlayerESP(data)
            end
        end
    end

    -- 2. Рендеринг ESP ATMs (workspace.Map.ATMz)
    local atmFolder = Util.GetMapFolder("ATMz")
    if atmFolder then
        for _, atm in ipairs(atmFolder:GetChildren()) do
            if IsESPObject(atm) then
                Util.RenderObjectESP(AtmDrawables, atm, {
                    Enabled = ATM_Settings.Enabled,
                    Label = "ATM",
                    Color = ATM_Settings.Color,
                    TextSize = ATM_Settings.TextSize,
                    Highlight = true
                })
            end
        end
    end

    -- 3. Рендеринг ESP Shopz (workspace.Map.Shopz)
    local shopzFolder = Util.GetMapFolder("Shopz")
    if shopzFolder then
        for _, obj in ipairs(shopzFolder:GetChildren()) do
            local isDealer = (obj.Name == "Dealer")
            local isArmory = (obj.Name == "ArmoryDealer")

            if IsESPObject(obj) and (isDealer or isArmory) then
                Util.RenderObjectESP(ShopDrawables, obj, {
                    Enabled = (isDealer and Shop_Settings.Dealers) or (isArmory and Shop_Settings.Armory),
                    Label = isDealer and "Dealer" or "Armory",
                    Color = Shop_Settings.Color,
                    TextSize = Shop_Settings.TextSize,
                    Highlight = isDealer -- у Armory только текст
                })
            end
        end
    end

    -- 4. Рендеринг ESP Мусора (Filter.SpawnedPiles) с фиксом зависания текста и чамсов вплотную
    local pilesFolder = Util.GetFilterFolder("SpawnedPiles")
    local activePiles = {}

    if pilesFolder then
        local charHrp = Piles_ESP_Settings.Enabled and LocalPlayer.Character
            and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")

        for _, obj in ipairs(pilesFolder:GetChildren()) do
            if IsESPObject(obj) then
                activePiles[obj] = true

                local distanceToPlayer = charHrp and (obj:GetPivot().Position - charHrp.Position).Magnitude or 999

                Util.RenderObjectESP(PilesDrawables, obj, {
                    Enabled = Piles_ESP_Settings.Enabled,
                    Label = "Pile",
                    Color = Piles_ESP_Settings.Color,
                    TextSize = Piles_ESP_Settings.TextSize,
                    -- Отключаем Highlight, если подходим ближе 4 блоков, чтобы избежать багов роблекса
                    Highlight = distanceToPlayer > 4
                })
            end
        end
    end

    -- Мгновенная очистка текста и чамсов удаленного/собранного мусора
    for obj in pairs(PilesDrawables) do
        if not activePiles[obj] then
            Util.RemoveObjectDrawables(PilesDrawables, obj)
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

InterfaceManager:BuildInterfaceSection(Tabs.Settings)
SaveManager:BuildConfigSection(Tabs.Settings)

Window:SelectTab(1)

Fluent:Notify({
    Title = "Wywerus",
    Content = "Баг с текстом и чамсами мусора исправлен!",
    Duration = 3
})

SaveManager:LoadAutoloadConfig()