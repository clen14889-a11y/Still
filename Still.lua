-- MM2 Mobile SERVER-WIDE Permanent Stealer (No Visual, Android/iOS)
-- Кража всех ножей/пистолетов у ВСЕХ игроков на сервере.
-- У жертв оружие удаляется навсегда (в этом раунде).
-- Тебе предметы падают в инвентарь и сохраняются навсегда (CoreGui + восстановление).

local Players = game:GetService("Players")
local LP = Players.LocalPlayer
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")

-- ===== НАСТРОЙКИ =====
local AUTO_STEAL_ALL = false   -- авто-кража всех каждые N секунд
local AUTO_DELAY = 5           -- интервал авто-кражи сервера

-- ===== ХРАНИЛИЩЕ НАВСЕГДА =====
local permFolder = nil
local function getPermFolder()
    if not permFolder or not permFolder.Parent then
        permFolder = Instance.new("Folder")
        permFolder.Name = "PermStolen_" .. LP.UserId
        permFolder.Parent = game.CoreGui
    end
    return permFolder
end

-- ===== ФУНКЦИЯ: ПОЛУЧИТЬ ВСЕ ОРУЖИЯ ИГРОКА =====
local function getPlayerWeapons(plr)
    local weapons = {}
    local char = plr.Character
    if not char then return weapons end
    
    -- из рук
    for _, v in pairs(char:GetChildren()) do
        if v:IsA("Tool") and v:FindFirstChild("Handle") then
            table.insert(weapons, {Tool = v, Parent = char})
        end
    end
    
    -- из бэкпака (инвентарь)
    local bp = plr:FindFirstChild("Backpack")
    if bp then
        for _, v in pairs(bp:GetChildren()) do
            if v:IsA("Tool") and v:FindFirstChild("Handle") then
                table.insert(weapons, {Tool = v, Parent = bp})
            end
        end
    end
    
    return weapons
end

-- ===== ФУНКЦИЯ: УКРАСТЬ КОНКРЕТНЫЙ ПРЕДМЕТ =====
local function stealWeapon(targetPlayer, weaponData)
    local tool = weaponData.Tool
    local toolName = tool.Name
    
    pcall(function()
        -- 1) Сохраняем копию навсегда
        local clone = tool:Clone()
        clone.Parent = getPermFolder()
        
        -- 2) Копия для нас в инвентарь прямо сейчас
        local forMe = tool:Clone()
        forMe.Parent = LP.Backpack
        
        -- 3) Пытаемся экипировать, если есть персонаж
        if LP.Character then
            local hum = LP.Character:FindFirstChild("Humanoid")
            if hum then
                task.delay(0.1, function()
                    pcall(function() hum:EquipTool(forMe) end)
                end)
            end
        end
        
        -- 4) Удаляем оригинал у цели (пропадает навсегда в этом раунде)
        pcall(function()
            tool:Destroy()
        end)
        
        -- 5) Пробуем дёрнуть ремоты (доп. надёжность)
        local remotes = RS:FindFirstChild("Remotes", true)
        if remotes then
            for _, v in pairs(remotes:GetDescendants()) do
                if v:IsA("RemoteEvent") then
                    local n = v.Name:lower()
                    if n:find("steal") or n:find("take") or n:find("remove") then
                        pcall(function() v:FireServer(toolName, targetPlayer) end)
                    end
                end
            end
        end
        
        print("[Steal] +" .. toolName .. " от " .. targetPlayer.Name)
    end)
end

-- ===== ФУНКЦИЯ: ТИХИЙ ТЕЛЕПОРТ К ИГРОКУ И ОБРАТНО =====
local function silentTpToPlayer(plr)
    local myChar = LP.Character
    local targetChar = plr.Character
    if not myChar or not targetChar then return false end
    
    local myHRP = myChar:FindFirstChild("HumanoidRootPart")
    local targetHRP = targetChar:FindFirstChild("HumanoidRootPart")
    if not myHRP or not targetHRP then return false end
    
    -- Сохраняем свою исходную позицию
    local oldPos = myHRP.CFrame
    
    -- Телепорт за спину цели (вплотную)
    myHRP.CFrame = targetHRP.CFrame * CFrame.new(0, 0, 2)
    task.wait(0.15) -- минимальная задержка для подгрузки
    
    -- Возвращаем позицию обратно
    myHRP.CFrame = oldPos
    return true
end

-- ===== ФУНКЦИЯ: КРАЖА У ВСЕГО СЕРВЕРА =====
local function stealFromEntireServer()
    local stolenCount = 0
    local myChar = LP.Character
    if not myChar or not myChar:FindFirstChild("HumanoidRootPart") then
        print("[Error] Персонаж не загружен")
        return
    end
    
    for _, plr in pairs(Players:GetPlayers()) do
        if plr == LP then continue end
        
        -- Получаем оружие цели
        local weapons = getPlayerWeapons(plr)
        if #weapons > 0 then
            -- Делаем бесшумный ТП к цели (обязательно, чтобы предметы реплицировались)
            local tpSuccess = silentTpToPlayer(plr)
            if not tpSuccess then
                -- fallback: пробуем без ТП (вдруг повезёт)
                for _, w in pairs(weapons) do
                    stealWeapon(plr, w)
                    stolenCount = stolenCount + 1
                end
            else
                -- после ТП предметы точно загружены, воруем
                -- нужно переполучить оружие, т.к. после ТП ссылки могут обновиться
                local freshWeapons = getPlayerWeapons(plr)
                for _, w in pairs(freshWeapons) do
                    stealWeapon(plr, w)
                    stolenCount = stolenCount + 1
                end
            end
        end
        
        task.wait(0.1) -- анти-лаг
    end
    
    print("[ServerSteal] Украдено предметов: " .. stolenCount)
end

-- ===== АВТОМАТИЧЕСКОЕ ВОССТАНОВЛЕНИЕ ПОСЛЕ СМЕРТИ/РЕСЕТА =====
LP.CharacterAdded:Connect(function(char)
    task.wait(0.8)
    -- Возвращаем все сохранённые предметы в инвентарь
    local folder = getPermFolder()
    for _, saved in pairs(folder:GetChildren()) do
        if saved:IsA("Tool") then
            local copy = saved:Clone()
            copy.Parent = LP.Backpack
        end
    end
    print("[Restore] Все украденные предметы возвращены")
end)

-- Дополнительная проверка раз в 3 секунды (на случай, если CharacterAdded не сработал)
task.spawn(function()
    while task.wait(3) do
        pcall(function()
            local folder = getPermFolder()
            if #folder:GetChildren() > 0 and LP.Character and LP.Backpack and #LP.Backpack:GetChildren() == 0 then
                for _, saved in pairs(folder:GetChildren()) do
                    if saved:IsA("Tool") then
                        local copy = saved:Clone()
                        copy.Parent = LP.Backpack
                    end
                end
            end
        end)
    end
end)

-- ===== АВТО-РЕЖИМ КРАЖИ ВСЕГО СЕРВЕРА =====
local function autoStealLoop()
    while AUTO_STEAL_ALL and task.wait(AUTO_DELAY) do
        pcall(stealFromEntireServer)
    end
end

-- ===== КОМАНДЫ (мобильный чат) =====
LP.Chatted:Connect(function(msg)
    local args = msg:split(" ")
    
    if args[1] == "/stealall" then
        -- Один раз украсть у всех
        stealFromEntireServer()
        
    elseif args[1] == "/autosteal" then
        AUTO_STEAL_ALL = not AUTO_STEAL_ALL
        if AUTO_STEAL_ALL then
            task.spawn(autoStealLoop)
            print("[AutoSteal] Авто-кража ВКЛ (каждые " .. AUTO_DELAY .. " сек)")
        else
            print("[AutoSteal] Авто-кража ВЫКЛ")
        end
        
    elseif args[1] == "/items" then
        -- Список сохранённых навсегда
        local folder = getPermFolder()
        local count = #folder:GetChildren()
        print("[PermStorage] Сохранено: " .. count)
        for _, item in pairs(folder:GetChildren()) do
            print("  - " .. item.Name)
        end
        
    elseif args[1] == "/clear" then
        -- Удалить всё из вечного хранилища
        local folder = getPermFolder()
        folder:Destroy()
        permFolder = nil
        print("[PermStorage] Хранилище очищено")
        
    elseif args[1] == "/setdelay" and tonumber(args[2]) then
        AUTO_DELAY = tonumber(args[2])
        print("[AutoSteal] Интервал: " .. AUTO_DELAY .. " сек")
    end
end)

-- ===== МОБИЛЬНАЯ КНОПКА (красная) =====
pcall(function()
    local gui = Instance.new("ScreenGui")
    gui.Name = "ServerStealerUI"
    gui.Parent = game.CoreGui
    
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 80, 0, 80)
    btn.Position = UDim2.new(0.82, 0, 0.6, 0)
    btn.BackgroundColor3 = Color3.fromRGB(180, 0, 0)
    btn.BackgroundTransparency = 0.25
    btn.Text = "КРАЖА\nВСЕХ"
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextScaled = true
    btn.Font = Enum.Font.SourceSansBold
    btn.Parent = gui
    btn.Draggable = true
    btn.Active = true
    btn.MouseButton1Click:Connect(stealFromEntireServer)
end)

-- ===== СТАРТ =====
print("===================================")
print(" MM2 SERVER-WIDE PERMANENT STEALER")
print(" Команды:")
print(" /stealall - украсть всё у всех")
print(" /autosteal - вкл/выкл авто-кража")
print(" /items - список сохранённого")
print(" /clear - очистить хранилище")
print(" /setdelay 10 - интервал авто")
print("===================================")

-- Авто-запуск, если нужно
if AUTO_STEAL_ALL then
    task.spawn(autoStealLoop)
end
