local repo = "https://raw.githubusercontent.com/mstudio45/LinoriaLib/main/"

local Library = loadstring(game:HttpGet(repo .. "Library.lua"))()
local ThemeManager = loadstring(game:HttpGet(repo .. "addons/ThemeManager.lua"))()
local SaveManager = loadstring(game:HttpGet(repo .. "addons/SaveManager.lua"))()

local Options = Library.Options
local Toggles = Library.Toggles

local RS = game:GetService("RunService")
local P = game:GetService("Players")
local LP = P.LocalPlayer
local V = CFrame.new(9000, 9000, 9000)
local T = {}
local spamTick = false

-- Initialize api table
local api = {}

-- Tool cache
local ToolCache = {
    instance = nil,
    offset = nil,
    handle = nil,
    ammo = 0,
    ignores_spawn = false,
    gun = false,
    shotgun = false,
    max_ammo = 0,
    automatic = false,
    client = false
}

-- Data cache for players
local DataCache = {}

-- Status cache for players
local StatusCache = {}

-- Character cache for players
local CharacterCache = {}

-- Team/Crew cache
local CrewCache = {}

-- Target caches for different aim types
local TargetCaches = {
    ragebot = {
        part = nil,
        player = nil
    },
    aimbot = {
        part = nil,
        player = nil
    },
    silent = {
        part = nil,
        player = nil
    }
}

-- Ragebot state management
local RagebotState = {
    Forced = false,
    ForcedValue = false,
    OriginalValue = false,
    Status = "inactive",
    Data = nil,
    StrafeCallbacks = {},
    Unsafe = false,
    FakeOverride = false,
    FakeCFrame = nil,
    FakeRefresh = false,
    CurrentFakePosition = nil,
    FakeEnabled = false,
    IsDesyncing = false,
    DesyncPriority = nil,
    ClientCFrame = nil,
    LastKnownClientCFrame = nil,
    DesyncCFrame = nil,
    UseCustomDesync = false,
    ServerCFrame = nil,
    DesyncCallbacks = {
        [1] = {},
        [2] = {}
    },
    CurrentDesyncCFrame = nil,
    ProcessingDesync = false,
    LuaName = "",
    Connections = {},
    EventCallbacks = {}
}

local Window = Library:CreateWindow({
	Title = "aim.cc Private",
	Center = true,
	AutoShow = true,
	Resizable = true,
	ShowCustomCursor = true,
	NotifySide = "Left",
	TabPadding = 8,
	MenuFadeTime = 0.2
})

local Tabs = {
	Main = Window:AddTab("Main"),
	Misc = Window:AddTab("Misc"),
	["settings"] = Window:AddTab("settings"),
}

-- API functions
function api:is_ragebot()
    if RagebotState.Forced then
        return RagebotState.ForcedValue
    end
    return Toggles.RagebotEnabled and Toggles.RagebotEnabled.Value or false
end

function api:set_ragebot(enabled)
    if not Toggles.RagebotEnabled then return false end
    
    if enabled then
        RagebotState.Forced = true
        RagebotState.ForcedValue = true
        RagebotState.OriginalValue = Toggles.RagebotEnabled.Value
        Toggles.RagebotEnabled:SetValue(true)
    else
        RagebotState.Forced = false
        if not RagebotState.OriginalValue then
            Toggles.RagebotEnabled:SetValue(false)
        end
    end
    return true
end

function api:get_ragebot_status()
    if not api:is_ragebot() then
        return "inactive", nil
    end
    if RagebotState.Status then
        return RagebotState.Status, RagebotState.Data
    end
    return "no target", nil
end

function api:set_ragebot_status(status, data)
    RagebotState.Status = status
    RagebotState.Data = data
    updateStatusDisplay()
end

function api:ragebot_strafe_override(callback)
    if type(callback) ~= "function" then
        error("Callback must be a function", 2)
    end
    table.insert(RagebotState.StrafeCallbacks, callback)
    return nil
end

function api:add_desync_callback(priority, callback)
    if type(callback) ~= "function" then
        error("Callback must be a function", 2)
    end
    if priority ~= 1 and priority ~= 2 then
        error("Priority must be 1 or 2", 2)
    end
    
    table.insert(RagebotState.DesyncCallbacks[priority], callback)
    return nil
end

function api:set_fake(override, cframe, refresh)
    RagebotState.FakeOverride = override
    RagebotState.FakeCFrame = cframe
    RagebotState.FakeRefresh = refresh or false
    
    if not override then
        if Toggles.FakePositionEnabled and Toggles.FakePositionEnabled.Value then
            RagebotState.FakeEnabled = true
            if refresh then
                RagebotState.CurrentFakePosition = nil
            end
        end
        return nil
    end
    
    if override and cframe then
        RagebotState.FakeEnabled = true
        RagebotState.CurrentFakePosition = cframe
        if refresh then
            RagebotState.CurrentFakePosition = nil
        end
    elseif override then
        RagebotState.FakeEnabled = true
        RagebotState.CurrentFakePosition = nil
    end
    
    updateStatusDisplay()
    return nil
end

function api:can_desync()
    if RagebotState.IsDesyncing then
        return false
    end
    if RagebotState.Status == "buying" or 
       RagebotState.Status == "hiding" or 
       RagebotState.Status == "killing" then
        return false
    end
    if RagebotState.Unsafe then
        return true
    end
    if RagebotState.FakeEnabled and Toggles.FakePositionEnabled.Value then
        return true
    end
    return true
end

function api:get_client_cframe()
    if not RagebotState.IsDesyncing then
        return nil
    end
    if RagebotState.UseCustomDesync and RagebotState.DesyncCFrame then
        return RagebotState.DesyncCFrame
    end
    if RagebotState.ClientCFrame then
        return RagebotState.ClientCFrame
    end
    if RagebotState.LastKnownClientCFrame then
        return RagebotState.LastKnownClientCFrame
    end
    if LP.Character and LP.Character:FindFirstChild("HumanoidRootPart") then
        return LP.Character.HumanoidRootPart.CFrame
    end
    return nil
end

function api:get_desync_cframe()
    if not RagebotState.IsDesyncing then
        return nil
    end
    if RagebotState.CurrentDesyncCFrame then
        return RagebotState.CurrentDesyncCFrame
    end
    if RagebotState.ServerCFrame then
        return RagebotState.ServerCFrame
    end
    if RagebotState.UseCustomDesync and RagebotState.DesyncCFrame then
        return RagebotState.DesyncCFrame
    end
    return api:get_client_cframe()
end

function api:set_desync_cframe(point)
    if not point or type(point) ~= "CFrame" then
        error("Expected CFrame argument", 2)
        return nil
    end
    RagebotState.DesyncCFrame = point
    RagebotState.UseCustomDesync = true
    updateStatusDisplay()
    return nil
end

function api:clear_desync_cframe()
    RagebotState.DesyncCFrame = nil
    RagebotState.UseCustomDesync = false
    updateStatusDisplay()
    return nil
end

function api:update_server_cframe(cframe)
    RagebotState.ServerCFrame = cframe
    updateStatusDisplay()
    return nil
end

function api:update_client_cframe(cframe)
    RagebotState.ClientCFrame = cframe
    if cframe then
        RagebotState.LastKnownClientCFrame = cframe
    end
    updateStatusDisplay()
    return nil
end

function api:start_desync(priority)
    RagebotState.IsDesyncing = true
    RagebotState.DesyncPriority = priority or "normal"
    if LP.Character and LP.Character:FindFirstChild("HumanoidRootPart") then
        RagebotState.ClientCFrame = LP.Character.HumanoidRootPart.CFrame
        RagebotState.LastKnownClientCFrame = RagebotState.ClientCFrame
        RagebotState.ServerCFrame = RagebotState.ClientCFrame
    end
    updateStatusDisplay()
end

function api:end_desync()
    RagebotState.IsDesyncing = false
    RagebotState.DesyncPriority = nil
    RagebotState.ClientCFrame = nil
    RagebotState.ServerCFrame = nil
    RagebotState.CurrentDesyncCFrame = nil
    updateStatusDisplay()
end

function api:get_tool()
    if LP.Character then
        local tool = LP.Character:FindFirstChildOfClass("Tool")
        if tool then
            return tool
        end
    end
    return nil
end

function api:get_tool_cache()
    local tool = api:get_tool()
    
    if not tool then
        ToolCache.instance = nil
        ToolCache.offset = nil
        ToolCache.handle = nil
        ToolCache.ammo = 0
        ToolCache.ignores_spawn = false
        ToolCache.gun = false
        ToolCache.shotgun = false
        ToolCache.max_ammo = 0
        ToolCache.automatic = false
        ToolCache.client = false
        return ToolCache
    end
    
    ToolCache.instance = tool
    
    local handle = tool:FindFirstChild("Handle")
    ToolCache.handle = handle
    
    local offset = nil
    if handle then
        if handle:FindFirstChild("Offset") then
            offset = handle.Offset.Value
        elseif tool:FindFirstChild("Offset") then
            offset = tool.Offset.Value
        else
            offset = CFrame.new(0, 0, -2)
        end
    end
    ToolCache.offset = offset or CFrame.new(0, 0, -2)
    
    local isGun = false
    local isShotgun = false
    local isAutomatic = false
    local ignoresSpawn = false
    local isClient = true
    
    if tool:FindFirstChild("IsGun") then
        isGun = tool.IsGun.Value
    elseif tool.Name:match("Gun") or tool.Name:match("Rifle") or tool.Name:match("Pistol") or tool.Name:match("Shotgun") then
        isGun = true
    end
    
    if tool:FindFirstChild("IsShotgun") then
        isShotgun = tool.IsShotgun.Value
    elseif tool.Name:match("Shotgun") then
        isShotgun = true
    end
    
    if tool:FindFirstChild("Automatic") then
        isAutomatic = tool.Automatic.Value
    elseif tool:FindFirstChild("IsAutomatic") then
        isAutomatic = tool.IsAutomatic.Value
    end
    
    if tool:FindFirstChild("IgnoresSpawn") then
        ignoresSpawn = tool.IgnoresSpawn.Value
    elseif tool:FindFirstChild("IgnoreSpawn") then
        ignoresSpawn = tool.IgnoreSpawn.Value
    end
    
    if tool:FindFirstChild("Client") then
        isClient = tool.Client.Value
    end
    
    ToolCache.gun = isGun
    ToolCache.shotgun = isShotgun
    ToolCache.automatic = isAutomatic
    ToolCache.ignores_spawn = ignoresSpawn
    ToolCache.client = isClient
    
    local ammo = 0
    local maxAmmo = 0
    
    if tool:FindFirstChild("Ammo") then
        ammo = tool.Ammo.Value
    elseif tool:FindFirstChild("CurrentAmmo") then
        ammo = tool.CurrentAmmo.Value
    elseif tool:FindFirstChild("Bullets") then
        ammo = tool.Bullets.Value
    end
    
    if tool:FindFirstChild("MaxAmmo") then
        maxAmmo = tool.MaxAmmo.Value
    elseif tool:FindFirstChild("MaxBullets") then
        maxAmmo = tool.MaxBullets.Value
    elseif tool:FindFirstChild("ClipSize") then
        maxAmmo = tool.ClipSize.Value
    end
    
    ToolCache.ammo = ammo
    ToolCache.max_ammo = maxAmmo
    
    return ToolCache
end

function api:get_data_cache(player)
    if not player or not player.Character then
        return nil
    end
    
    if not DataCache[player.UserId] then
        DataCache[player.UserId] = {
            Crew = "",
            Wanted = 0,
            Currency = 0,
            MuscleInformation = 0,
            Level = 0,
            XP = 0,
            Health = 100,
            Armor = 0,
            Kills = 0,
            Deaths = 0
        }
    end
    
    local char = player.Character
    local cache = DataCache[player.UserId]
    
    if char:FindFirstChild("Crew") then
        cache.Crew = char.Crew.Value or ""
    elseif char:FindFirstChild("Team") then
        cache.Crew = char.Team.Value or ""
    elseif char:FindFirstChild("Gang") then
        cache.Crew = char.Gang.Value or ""
    end
    
    if char:FindFirstChild("Wanted") then
        cache.Wanted = char.Wanted.Value or 0
    elseif char:FindFirstChild("WantedLevel") then
        cache.Wanted = char.WantedLevel.Value or 0
    elseif char:FindFirstChild("Bounty") then
        cache.Wanted = char.Bounty.Value or 0
    end
    
    if char:FindFirstChild("Currency") then
        cache.Currency = char.Currency.Value or 0
    elseif char:FindFirstChild("Money") then
        cache.Currency = char.Money.Value or 0
    elseif char:FindFirstChild("Cash") then
        cache.Currency = char.Cash.Value or 0
    end
    
    if char:FindFirstChild("Muscle") then
        cache.MuscleInformation = char.Muscle.Value or 0
    elseif char:FindFirstChild("Size") then
        cache.MuscleInformation = char.Size.Value or 0
    elseif char:FindFirstChild("BodySize") then
        cache.MuscleInformation = char.BodySize.Value or 0
    end
    
    if char:FindFirstChild("Level") then
        cache.Level = char.Level.Value or 0
    end
    
    if char:FindFirstChild("XP") then
        cache.XP = char.XP.Value or 0
    end
    
    local humanoid = char:FindFirstChildOfClass("Humanoid")
    if humanoid then
        cache.Health = humanoid.Health or 100
    end
    
    if char:FindFirstChild("Armor") then
        cache.Armor = char.Armor.Value or 0
    end
    
    if char:FindFirstChild("Kills") then
        cache.Kills = char.Kills.Value or 0
    end
    
    if char:FindFirstChild("Deaths") then
        cache.Deaths = char.Deaths.Value or 0
    end
    
    return cache
end

function api:get_status_cache(player)
    if not player or not player.Character then
        return nil
    end
    
    if not StatusCache[player.UserId] then
        StatusCache[player.UserId] = {
            MousePos = Vector3.new(0, 0, 0),
            FireArmor = 0,
            Armor = 0,
            Dead = false,
            Defense = 0,
            Anonymous = false,
            Reload = false,
            K_O = false,
            SDeath = false,
            Grabbed = false,
            Crouching = false,
            Sprinting = false,
            Swimming = false,
            Flying = false,
            Ragdoll = false,
            Stunned = false,
            InVehicle = false
        }
    end
    
    local char = player.Character
    local cache = StatusCache[player.UserId]
    local humanoid = char:FindFirstChildOfClass("Humanoid")
    
    if char:FindFirstChild("MousePos") then
        cache.MousePos = char.MousePos.Value or Vector3.new(0, 0, 0)
    elseif char:FindFirstChild("CursorPosition") then
        cache.MousePos = char.CursorPosition.Value or Vector3.new(0, 0, 0)
    end
    
    if char:FindFirstChild("FireArmor") then
        cache.FireArmor = char.FireArmor.Value or 0
    elseif char:FindFirstChild("FireResistance") then
        cache.FireArmor = char.FireResistance.Value or 0
    end
    
    if char:FindFirstChild("Armor") then
        cache.Armor = char.Armor.Value or 0
    elseif char:FindFirstChild("BodyArmor") then
        cache.Armor = char.BodyArmor.Value or 0
    end
    
    if char:FindFirstChild("Defense") then
        cache.Defense = char.Defense.Value or 0
    end
    
    if char:FindFirstChild("Anonymous") then
        cache.Anonymous = char.Anonymous.Value or false
    elseif char:FindFirstChild("Masked") then
        cache.Anonymous = char.Masked.Value or false
    elseif char:FindFirstChild("WearingMask") then
        cache.Anonymous = char.WearingMask.Value or false
    end
    
    if char:FindFirstChild("Reload") then
        cache.Reload = char.Reload.Value or false
    elseif char:FindFirstChild("IsReloading") then
        cache.Reload = char.IsReloading.Value or false
    end
    
    if char:FindFirstChild("KO") then
        cache.K_O = char.KO.Value or false
    elseif char:FindFirstChild("Knocked") then
        cache.K_O = char.Knocked.Value or false
    elseif char:FindFirstChild("IsKO") then
        cache.K_O = char.IsKO.Value or false
    end
    
    if char:FindFirstChild("SDeath") then
        cache.SDeath = char.SDeath.Value or false
    elseif char:FindFirstChild("Stomped") then
        cache.SDeath = char.Stomped.Value or false
    end
    
    if char:FindFirstChild("Grabbed") then
        cache.Grabbed = char.Grabbed.Value or false
    elseif char:FindFirstChild("Carried") then
        cache.Grabbed = char.Carried.Value or false
    end
    
    cache.Dead = false
    if humanoid then
        cache.Dead = humanoid.Health <= 0
        cache.Defense = humanoid.MaxHealth or cache.Defense
        
        cache.Crouching = humanoid:GetState() == Enum.HumanoidStateType.Seated and char:FindFirstChild("LowerTorso") and char.LowerTorso.Position.Y < char.HumanoidRootPart.Position.Y - 2
        cache.Sprinting = humanoid:GetState() == Enum.HumanoidStateType.Sprinting
        cache.Swimming = humanoid:GetState() == Enum.HumanoidStateType.Swimming
        cache.Flying = humanoid:GetState() == Enum.HumanoidStateType.Flying
        cache.Ragdoll = humanoid:GetState() == Enum.HumanoidStateType.Physics
        cache.Stunned = humanoid:GetState() == Enum.HumanoidStateType.Stunned
    end
    
    cache.InVehicle = false
    if char:FindFirstChild("Seat") then
        cache.InVehicle = true
    end
    
    return cache
end

function api:get_character_cache(player)
    if not player or not player.Character then
        return nil
    end
    
    if not CharacterCache[player.UserId] then
        CharacterCache[player.UserId] = {
            Character = nil,
            Humanoid = nil,
            HumanoidRootPart = nil,
            Head = nil,
            Torso = nil,
            UpperTorso = nil,
            LowerTorso = nil,
            LeftArm = nil,
            RightArm = nil,
            LeftLeg = nil,
            RightLeg = nil,
            LeftHand = nil,
            RightHand = nil,
            LeftFoot = nil,
            RightFoot = nil,
            Neck = nil,
            RootPart = nil,
            Chest = nil,
            Spine = nil,
            Pelvis = nil,
            Hat = nil,
            Glasses = nil,
            Tool = nil,
            Handle = nil,
            Helmet = nil,
            Vest = nil,
            Seat = nil,
            BodyParts = {}
        }
    end
    
    local char = player.Character
    local cache = CharacterCache[player.UserId]
    
    cache.Character = char
    cache.Humanoid = char:FindFirstChildOfClass("Humanoid")
    cache.HumanoidRootPart = char:FindFirstChild("HumanoidRootPart")
    cache.RootPart = cache.HumanoidRootPart
    
    cache.Torso = char:FindFirstChild("Torso")
    cache.UpperTorso = char:FindFirstChild("UpperTorso")
    cache.LowerTorso = char:FindFirstChild("LowerTorso")
    cache.Chest = char:FindFirstChild("Chest")
    cache.Spine = char:FindFirstChild("Spine")
    cache.Pelvis = char:FindFirstChild("Pelvis")
    
    cache.Head = char:FindFirstChild("Head")
    cache.Neck = char:FindFirstChild("Neck")
    
    cache.LeftArm = char:FindFirstChild("LeftArm")
    cache.RightArm = char:FindFirstChild("RightArm")
    cache.LeftHand = char:FindFirstChild("LeftHand")
    cache.RightHand = char:FindFirstChild("RightHand")
    
    cache.LeftLeg = char:FindFirstChild("LeftLeg")
    cache.RightLeg = char:FindFirstChild("RightLeg")
    cache.LeftFoot = char:FindFirstChild("LeftFoot")
    cache.RightFoot = char:FindFirstChild("RightFoot")
    
    cache.Hat = char:FindFirstChild("Hat")
    cache.Glasses = char:FindFirstChild("Glasses")
    
    local tool = char:FindFirstChildOfClass("Tool")
    cache.Tool = tool
    if tool then
        cache.Handle = tool:FindFirstChild("Handle")
    end
    
    cache.Helmet = char:FindFirstChild("Helmet")
    cache.Vest = char:FindFirstChild("Vest")
    cache.Seat = char:FindFirstChild("Seat")
    
    local bodyParts = {}
    local partNames = {"Head", "Torso", "UpperTorso", "LowerTorso", "Chest", "Spine", "Pelvis", 
                       "LeftArm", "RightArm", "LeftHand", "RightHand", 
                       "LeftLeg", "RightLeg", "LeftFoot", "RightFoot",
                       "Neck", "HumanoidRootPart", "RootPart"}
    
    for _, name in ipairs(partNames) do
        local part = char:FindFirstChild(name)
        if part then
            bodyParts[name] = part
        end
    end
    
    for _, child in ipairs(char:GetChildren()) do
        if child:IsA("BasePart") and not bodyParts[child.Name] then
            bodyParts[child.Name] = child
        end
    end
    
    cache.BodyParts = bodyParts
    
    return cache
end

function api:is_crew(player, target)
    if not player or not target then
        return false
    end
    
    if player == target then
        return true
    end
    
    local cacheKey = player.UserId .. "_" .. target.UserId
    if CrewCache[cacheKey] ~= nil then
        return CrewCache[cacheKey]
    end
    
    local isCrew = false
    
    local playerData = api:get_data_cache(player)
    local targetData = api:get_data_cache(target)
    
    if playerData and targetData then
        if playerData.Crew and targetData.Crew and playerData.Crew ~= "" and targetData.Crew ~= "" then
            if playerData.Crew == targetData.Crew then
                isCrew = true
            end
        end
    end
    
    if not isCrew then
        local playerChar = player.Character
        local targetChar = target.Character
        
        if playerChar and targetChar then
            local playerTeam = playerChar:FindFirstChild("Team")
            local targetTeam = targetChar:FindFirstChild("Team")
            if playerTeam and targetTeam and playerTeam.Value == targetTeam.Value then
                isCrew = true
            end
            
            if not isCrew then
                local playerTeamAttr = playerChar:GetAttribute("Team")
                local targetTeamAttr = targetChar:GetAttribute("Team")
                if playerTeamAttr and targetTeamAttr and playerTeamAttr == targetTeamAttr then
                    isCrew = true
                end
            end
            
            if not isCrew then
                local playerColor = playerChar:GetAttribute("Color")
                local targetColor = targetChar:GetAttribute("Color")
                if playerColor and targetColor and playerColor == targetColor then
                    isCrew = true
                end
            end
        end
    end
    
    if not isCrew then
        local playerTeam = player.Team
        local targetTeam = target.Team
        if playerTeam and targetTeam and playerTeam == targetTeam then
            isCrew = true
        end
    end
    
    CrewCache[cacheKey] = isCrew
    
    return isCrew
end

function api:get_target_cache(type)
    if type ~= "ragebot" and type ~= "aimbot" and type ~= "silent" then
        error("Invalid type. Must be 'ragebot', 'aimbot', or 'silent'", 2)
        return nil
    end
    return TargetCaches[type]
end

function api:get_target(type)
    if type ~= "ragebot" and type ~= "aimbot" and type ~= "silent" then
        error("Invalid type. Must be 'ragebot', 'aimbot', or 'silent'", 2)
        return nil
    end
    
    local cache = TargetCaches[type]
    if cache and cache.player then
        return cache.player
    end
    return nil
end

function api:get_current_vehicle()
    if not LP.Character then
        return nil
    end
    
    local seat = LP.Character:FindFirstChildOfClass("Seat")
    if seat then
        local vehicle = seat.Parent
        if vehicle then
            if vehicle:IsA("Model") then
                if vehicle:FindFirstChild("Wheel") or 
                   vehicle:FindFirstChild("Tire") or 
                   vehicle:FindFirstChild("VehicleSeat") or
                   vehicle:FindFirstChildOfClass("VehicleSeat") then
                    return vehicle
                end
            end
            if vehicle:IsA("BasePart") and vehicle:FindFirstChild("VehicleSeat") then
                return vehicle
            end
        end
    end
    
    for _, child in ipairs(LP.Character:GetChildren()) do
        if child:IsA("Seat") or child:IsA("VehicleSeat") then
            local parent = child.Parent
            if parent and parent ~= LP.Character then
                if parent:IsA("Model") then
                    if parent:FindFirstChild("Wheel") or 
                       parent:FindFirstChild("Tire") or
                       parent:FindFirstChild("VehicleSeat") or
                       parent:FindFirstChildOfClass("VehicleSeat") then
                        return parent
                    end
                end
                if parent:IsA("BasePart") then
                    local model = parent.Parent
                    if model and model:IsA("Model") then
                        if model:FindFirstChild("Wheel") or 
                           model:FindFirstChild("Tire") or
                           model:FindFirstChild("VehicleSeat") or
                           model:FindFirstChildOfClass("VehicleSeat") then
                            return model
                        end
                    end
                end
            end
        end
    end
    
    if LP.Character:FindFirstChild("HumanoidRootPart") then
        local hrp = LP.Character.HumanoidRootPart
        for _, v in pairs(workspace:GetChildren()) do
            if v:IsA("Model") and v:FindFirstChild("VehicleSeat") then
                local vehicleSeat = v:FindFirstChild("VehicleSeat")
                if vehicleSeat and vehicleSeat:FindFirstChild("Occupant") then
                    if vehicleSeat.Occupant.Value == LP.Character then
                        return v
                    end
                end
            end
        end
    end
    
    return nil
end

-- New API functions
function api:buy_vehicle(cframe)
    -- Attempts to buy/find a vehicle and put the localplayer in it
    if not api:can_desync() then
        return nil
    end
    
    -- This is a placeholder - implement based on your game's vehicle system
    -- You would need to find the vehicle shop, buy a vehicle, and teleport to it
    api:set_ragebot_status("buying", "Vehicle")
    api:start_desync("buying_vehicle")
    
    -- Simulate buying a vehicle
    task.wait(0.5)
    
    if cframe then
        api:teleport(cframe)
    end
    
    api:end_desync()
    api:set_ragebot_status("no target", nil)
    
    return nil
end

function api:force_shoot(handle, part, origin, position, visualize)
    -- Shoots someone with the gun's handle
    if not handle or not part or not origin or not position then
        return nil
    end
    
    -- Check distance
    local distance = (origin - position).Magnitude
    if distance > 200 then
        warn("Target too far: " .. distance .. " studs (max 200)")
        return nil
    end
    
    -- Check visibility (raycast)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {LP.Character}
    
    local raycast = workspace:Raycast(origin, (position - origin).Unit * distance, params)
    
    if raycast then
        local hitPart = raycast.Instance
        local hitPosition = raycast.Position
        
        -- Check if we hit the intended part
        if hitPart == part or hitPart.Parent == part.Parent then
            if visualize then
                -- Create visual effect
                local attachment = Instance.new("Attachment")
                attachment.Parent = part
                
                local beam = Instance.new("Beam")
                beam.Attachment0 = attachment
                beam.Color = ColorSequence.new(Color3.fromRGB(255, 0, 0))
                beam.Width0 = 0.1
                beam.Width1 = 0.1
                beam.Texture = "rbxassetid://123456789" -- Replace with actual texture
                beam.Parent = workspace
                
                task.wait(0.1)
                beam:Destroy()
                attachment:Destroy()
            end
            
            -- Trigger hit effects
            api:notify("Shot hit " .. part.Name)
            
            return true
        end
    end
    
    return nil
end

function api:buy_item(item, ammo, equipped)
    -- Buys an item from the shop
    if not api:can_desync() then
        return nil
    end
    
    if not item or item == "" then
        return nil
    end
    
    api:set_ragebot_status("buying", item)
    api:start_desync("buying_item")
    
    -- This is a placeholder - implement based on your game's shop system
    -- Find items that match the name
    -- If ammo is true, only look through ammo offers
    -- If equipped is true, don't unequip current tools
    
    task.wait(0.3)
    
    api:notify("Bought: " .. item)
    
    api:end_desync()
    api:set_ragebot_status("no target", nil)
    
    return nil
end

function api:teleport(cframe)
    -- Teleports the localplayer or current vehicle to the cframe
    if not cframe or type(cframe) ~= "CFrame" then
        return nil
    end
    
    if not api:can_desync() then
        return nil
    end
    
    local vehicle = api:get_current_vehicle()
    
    if vehicle then
        -- Teleport vehicle
        local primaryPart = vehicle:FindFirstChild("PrimaryPart") or vehicle:FindFirstChild("HumanoidRootPart")
        if primaryPart then
            primaryPart.CFrame = cframe
        end
    elseif LP.Character then
        -- Teleport player
        local hrp = LP.Character:FindFirstChild("HumanoidRootPart")
        if hrp then
            hrp.CFrame = cframe
        end
    end
    
    return nil
end

function api:chat(message)
    -- Sends a message in chat
    if not message or message == "" then
        return nil
    end
    
    local chatService = game:GetService("Chat")
    if chatService and chatService:FindFirstChild("Chat") then
        local chat = chatService:FindFirstChild("Chat")
        if chat and chat:FindFirstChild("SendMessage") then
            chat:SendMessage(message)
        end
    end
    
    return nil
end

function api:notify(message, lifetime)
    -- Sends a notification
    if not message then
        return nil
    end
    
    if Library and Library:Notify then
        Library:Notify(message, lifetime or 5)
    end
    
    return nil
end

function api:on_event(name, callback)
    -- Registers an event callback
    if not name or type(callback) ~= "function" then
        return nil
    end
    
    if not RagebotState.EventCallbacks[name] then
        RagebotState.EventCallbacks[name] = {}
    end
    
    table.insert(RagebotState.EventCallbacks[name], callback)
    
    -- Return a connection object
    local connection = {
        Disconnect = function(self)
            for i, cb in ipairs(RagebotState.EventCallbacks[name]) do
                if cb == callback then
                    table.remove(RagebotState.EventCallbacks[name], i)
                    break
                end
            end
        end
    }
    
    return connection
end

function api:fire_event(name, ...)
    -- Fires an event
    if RagebotState.EventCallbacks[name] then
        for _, callback in ipairs(RagebotState.EventCallbacks[name]) do
            pcall(callback, ...)
        end
    end
end

function api:add_connection(connection)
    -- Adds a connection to be cleaned up on unload
    if connection and type(connection) == "RBXScriptConnection" then
        table.insert(RagebotState.Connections, connection)
        return connection
    end
    return nil
end

function api:set_lua_name(name)
    -- Sets the Lua name for config storage
    if name and type(name) == "string" then
        RagebotState.LuaName = name
    end
    return nil
end

function api:get_lua_name()
    -- Gets the Lua name
    return RagebotState.LuaName or "Unnamed"
end

function api:get_ui_object(flag)
    -- Gets a UI object by flag
    if not flag then
        return nil
    end
    
    -- Search through all tabs and their groups for the flag
    for tabName, tab in pairs(Tabs) do
        if tab and tab.Objects then
            for _, obj in ipairs(tab.Objects) do
                if obj and obj.Flag and obj.Flag == flag then
                    return obj
                end
            end
        end
    end
    
    return nil
end

function api:override_key_state(key, override)
    -- Forces a keybind state
    if not key then
        return nil
    end
    
    local keyObject = key
    if type(key) == "string" then
        keyObject = api:get_ui_object(key)
    end
    
    if keyObject and keyObject.OverrideState then
        keyObject:OverrideState(override)
    end
    
    return nil
end

-- UI Elements
local MovementBox = Tabs.Main:AddLeftGroupbox("Movement")

MovementBox:AddToggle("VoidLua", { Text = "Void (Lua)", Default = false })
MovementBox:AddToggle("Voidspam", { Text = "Voidspam", Default = false })
MovementBox:AddInput("VoidspamSpeed", { Default = "0.1", Numeric = true, Text = "Voidspam Speed" })

local OrbitBox = Tabs.Main:AddRightGroupbox("Orbit")

OrbitBox:AddToggle("OrbitEnabled", { Text = "Enabled", Default = false })
OrbitBox:AddSlider("OrbitDistance", { Text = "Orbit Radius", Default = 7, Min = 0, Max = 1000, Rounding = 0 })
OrbitBox:AddSlider("OrbitSpeed", { Text = "Speed", Default = 5, Min = 0, Max = 20, Rounding = 0 })

local CombatBox = Tabs.Misc:AddLeftGroupbox("Combat")

CombatBox:AddToggle("SlingBypass", { Text = "Sling bypass", Default = false })
CombatBox:AddToggle("AntiReload", { Text = "Anti Reload", Default = false })

local Ragebox = Tabs.Misc:AddRightGroupbox("Ragebot")
Ragebox:AddToggle("RagebotEnabled", { Text = "Enable Ragebot", Default = false })
Ragebox:AddSlider("RagebotFOV", { Text = "FOV", Default = 45, Min = 0, Max = 360, Rounding = 0 })
Ragebox:AddSlider("RagebotSmoothness", { Text = "Smoothness", Default = 5, Min = 1, Max = 20, Rounding = 0 })

local FakeBox = Tabs.Misc:AddRightGroupbox("Fake Position")
FakeBox:AddToggle("FakePositionEnabled", { Text = "Enable Fake Position", Default = false })
FakeBox:AddButton("Refresh Fake Position", function()
    api:set_fake(true, nil, true)
end)

local DesyncBox = Tabs.Misc:AddRightGroupbox("Desync CFrame")
DesyncBox:AddButton("Set Desync to Current Position", function()
    if LP.Character and LP.Character:FindFirstChild("HumanoidRootPart") then
        api:set_desync_cframe(LP.Character.HumanoidRootPart.CFrame)
        Library:Notify("Desync CFrame set to current position")
    end
end)
DesyncBox:AddButton("Set Desync to Void", function()
    api:set_desync_cframe(CFrame.new(9000, 9000, 9000))
    Library:Notify("Desync CFrame set to void position")
end)
DesyncBox:AddButton("Clear Desync CFrame", function()
    api:clear_desync_cframe()
    Library:Notify("Desync CFrame cleared")
end)

local AutoAimBox = Tabs.Misc:AddRightGroupbox("Auto Aim")
AutoAimBox:AddToggle("AutoAimEnabled", { Text = "Auto Aim", Default = false })
AutoAimBox:AddSlider("AimSensitivity", { Text = "Sensitivity", Default = 5, Min = 1, Max = 10, Rounding = 0 })

local StatusBox = Tabs.Main:AddLeftGroupbox("Status")
local StatusLabel = StatusBox:AddLabel("Ragebot Status: Inactive")
local StatusDataLabel = StatusBox:AddLabel("Status Data: None")
local ForceLabel = StatusBox:AddLabel("Forced: false")
local UnsafeLabel = StatusBox:AddLabel("Unsafe: false")
local FakeLabel = StatusBox:AddLabel("Fake Position: Disabled")
local DesyncLabel = StatusBox:AddLabel("Can Desync: true")
local DesyncStatusLabel = StatusBox:AddLabel("Desyncing: false")
local ClientCFrameLabel = StatusBox:AddLabel("Client CFrame: None")
local ServerCFrameLabel = StatusBox:AddLabel("Server CFrame: None")
local CustomDesyncLabel = StatusBox:AddLabel("Custom Desync: None")
local DesyncCallbackLabel = StatusBox:AddLabel("Desync Callbacks: 0")

local ToolBox = Tabs.Main:AddRightGroupbox("Tool Info")
local ToolNameLabel = ToolBox:AddLabel("Tool: None")
local ToolGunLabel = ToolBox:AddLabel("Gun: No")
local ToolAmmoLabel = ToolBox:AddLabel("Ammo: 0/0")
local ToolTypeLabel = ToolBox:AddLabel("Type: Unknown")
local ToolOffsetLabel = ToolBox:AddLabel("Offset: None")
local ToolHandleLabel = ToolBox:AddLabel("Handle: None")

local PlayerDataBox = Tabs.Main:AddRightGroupbox("Player Data")
local PlayerNameLabel = PlayerDataBox:AddLabel("Player: None")
local PlayerCrewLabel = PlayerDataBox:AddLabel("Crew: None")
local PlayerWantedLabel = PlayerDataBox:AddLabel("Wanted: 0")
local PlayerCurrencyLabel = PlayerDataBox:AddLabel("Currency: 0")
local PlayerMuscleLabel = PlayerDataBox:AddLabel("Muscle: 0")
local PlayerLevelLabel = PlayerDataBox:AddLabel("Level: 0")
local PlayerHealthLabel = PlayerDataBox:AddLabel("Health: 100")
local PlayerArmorLabel = PlayerDataBox:AddLabel("Armor: 0")

local PlayerStatusBox = Tabs.Main:AddRightGroupbox("Player Status")
local StatusDeadLabel = PlayerStatusBox:AddLabel("Dead: No")
local StatusKOLabel = PlayerStatusBox:AddLabel("K.O: No")
local StatusStompedLabel = PlayerStatusBox:AddLabel("Stomped: No")
local StatusGrabbedLabel = PlayerStatusBox:AddLabel("Grabbed: No")
local StatusReloadLabel = PlayerStatusBox:AddLabel("Reloading: No")
local StatusAnonymousLabel = PlayerStatusBox:AddLabel("Anonymous: No")
local StatusFireArmorLabel = PlayerStatusBox:AddLabel("Fire Armor: 0")
local StatusArmorLabel = PlayerStatusBox:AddLabel("Armor: 0")
local StatusDefenseLabel = PlayerStatusBox:AddLabel("Defense: 0")

local TargetBox = Tabs.Main:AddRightGroupbox("Target Info")
local TargetTypeLabel = TargetBox:AddLabel("Type: None")
local TargetNameLabel = TargetBox:AddLabel("Target: None")
local TargetPartLabel = TargetBox:AddLabel("Part: None")

local CharacterBox = Tabs.Main:AddRightGroupbox("Character Cache")
local CharHeadLabel = CharacterBox:AddLabel("Head: None")
local CharTorsoLabel = CharacterBox:AddLabel("Torso: None")
local CharHRPLabel = CharacterBox:AddLabel("HRP: None")
local CharHumanoidLabel = CharacterBox:AddLabel("Humanoid: None")
local CharPartsLabel = CharacterBox:AddLabel("Body Parts: 0")

local CrewBox = Tabs.Main:AddRightGroupbox("Crew Info")
local CrewStatusLabel = CrewBox:AddLabel("In Crew: Unknown")

local VehicleBox = Tabs.Main:AddRightGroupbox("Vehicle Info")
local VehicleNameLabel = VehicleBox:AddLabel("Vehicle: None")
local VehicleTypeLabel = VehicleBox:AddLabel("Type: None")

local APITestBox = Tabs.Main:AddRightGroupbox("API Test")
local TestButton1 = APITestBox:AddButton("Test Notify", function()
    api:notify("Test notification!", 3)
end)
local TestButton2 = APITestBox:AddButton("Test Chat", function()
    api:chat("Hello from API!")
end)
local TestButton3 = APITestBox:AddButton("Test Teleport", function()
    if LP.Character and LP.Character:FindFirstChild("HumanoidRootPart") then
        local pos = LP.Character.HumanoidRootPart.Position
        api:teleport(CFrame.new(pos.X, pos.Y + 50, pos.Z))
    end
end)
local TestButton4 = APITestBox:AddButton("Test Buy Item", function()
    api:buy_item("[LMG", false, true)
end)

-- Update functions
local StatusColors = {
    inactive = Color3.fromRGB(128, 128, 128),
    buying = Color3.fromRGB(255, 165, 0),
    hiding = Color3.fromRGB(0, 255, 255),
    stomping = Color3.fromRGB(255, 0, 0),
    killing = Color3.fromRGB(255, 0, 0),
    reloading = Color3.fromRGB(255, 255, 0),
    ["no target"] = Color3.fromRGB(255, 255, 255)
}

function updateStatusDisplay()
    local status, data = api:get_ragebot_status()
    local statusText = status:gsub("^%l", string.upper)
    
    if StatusLabel then
        StatusLabel:SetText("Ragebot Status: " .. statusText)
        local color = StatusColors[status] or Color3.fromRGB(255, 255, 255)
        StatusLabel:SetColor(color)
    end
    
    if StatusDataLabel then
        local dataText = "None"
        if data then
            if type(data) == "table" then
                dataText = data.Name or tostring(data)
            else
                dataText = tostring(data)
            end
        end
        StatusDataLabel:SetText("Status Data: " .. dataText)
    end
    
    if ForceLabel then
        ForceLabel:SetText("Forced: " .. tostring(RagebotState.Forced))
    end
    
    if UnsafeLabel then
        UnsafeLabel:SetText("Unsafe: " .. tostring(RagebotState.Unsafe))
        if RagebotState.Unsafe then
            UnsafeLabel:SetColor(Color3.fromRGB(255, 0, 0))
        else
            UnsafeLabel:SetColor(Color3.fromRGB(255, 255, 255))
        end
    end
    
    if FakeLabel then
        local fakeStatus = "Disabled"
        if RagebotState.FakeEnabled then
            fakeStatus = "Enabled"
            if RagebotState.FakeCFrame then
                fakeStatus = "Enabled (Override)"
            end
        end
        FakeLabel:SetText("Fake Position: " .. fakeStatus)
    end
    
    if DesyncLabel then
        local canDesync = api:can_desync()
        DesyncLabel:SetText("Can Desync: " .. tostring(canDesync))
        if canDesync then
            DesyncLabel:SetColor(Color3.fromRGB(0, 255, 0))
        else
            DesyncLabel:SetColor(Color3.fromRGB(255, 0, 0))
        end
    end
    
    if DesyncStatusLabel then
        DesyncStatusLabel:SetText("Desyncing: " .. tostring(RagebotState.IsDesyncing))
        if RagebotState.IsDesyncing then
            DesyncStatusLabel:SetColor(Color3.fromRGB(255, 165, 0))
            if RagebotState.DesyncPriority then
                DesyncStatusLabel:SetText("Desyncing: " .. RagebotState.DesyncPriority)
            end
        else
            DesyncStatusLabel:SetColor(Color3.fromRGB(255, 255, 255))
        end
    end
    
    if ClientCFrameLabel then
        local cframe = api:get_client_cframe()
        if cframe then
            local pos = cframe.Position
            ClientCFrameLabel:SetText(string.format("Client CFrame: (%.1f, %.1f, %.1f)", pos.X, pos.Y, pos.Z))
            ClientCFrameLabel:SetColor(Color3.fromRGB(0, 255, 0))
        else
            ClientCFrameLabel:SetText("Client CFrame: None")
            ClientCFrameLabel:SetColor(Color3.fromRGB(255, 255, 255))
        end
    end
    
    if ServerCFrameLabel then
        local cframe = api:get_desync_cframe()
        if cframe then
            local pos = cframe.Position
            ServerCFrameLabel:SetText(string.format("Server CFrame: (%.1f, %.1f, %.1f)", pos.X, pos.Y, pos.Z))
            ServerCFrameLabel:SetColor(Color3.fromRGB(255, 165, 0))
        else
            ServerCFrameLabel:SetText("Server CFrame: None")
            ServerCFrameLabel:SetColor(Color3.fromRGB(255, 255, 255))
        end
    end
    
    if CustomDesyncLabel then
        if RagebotState.UseCustomDesync and RagebotState.DesyncCFrame then
            local pos = RagebotState.DesyncCFrame.Position
            CustomDesyncLabel:SetText(string.format("Custom Desync: (%.1f, %.1f, %.1f)", pos.X, pos.Y, pos.Z))
            CustomDesyncLabel:SetColor(Color3.fromRGB(255, 165, 0))
        else
            CustomDesyncLabel:SetText("Custom Desync: None")
            CustomDesyncLabel:SetColor(Color3.fromRGB(255, 255, 255))
        end
    end
    
    if DesyncCallbackLabel then
        local total = #RagebotState.DesyncCallbacks[1] + #RagebotState.DesyncCallbacks[2]
        DesyncCallbackLabel:SetText("Desync Callbacks: " .. total)
    end
    
    -- Update tool info
    local tool = api:get_tool()
    local cache = api:get_tool_cache()
    
    if ToolNameLabel then
        if tool then
            ToolNameLabel:SetText("Tool: " .. tool.Name)
        else
            ToolNameLabel:SetText("Tool: None")
        end
    end
    
    if ToolGunLabel then
        if cache.gun then
            ToolGunLabel:SetText("Gun: Yes")
            ToolGunLabel:SetColor(Color3.fromRGB(0, 255, 0))
        else
            ToolGunLabel:SetText("Gun: No")
            ToolGunLabel:SetColor(Color3.fromRGB(255, 255, 255))
        end
    end
    
    if ToolAmmoLabel then
        ToolAmmoLabel:SetText(string.format("Ammo: %d/%d", cache.ammo, cache.max_ammo))
        if cache.gun and cache.ammo == 0 then
            ToolAmmoLabel:SetColor(Color3.fromRGB(255, 0, 0))
        else
            ToolAmmoLabel:SetColor(Color3.fromRGB(255, 255, 255))
        end
    end
    
    if ToolTypeLabel then
        local typeStr = "Unknown"
        if cache.gun and cache.shotgun then
            typeStr = "Shotgun"
        elseif cache.gun and cache.automatic then
            typeStr = "Automatic Rifle"
        elseif cache.gun then
            typeStr = "Pistol/Rifle"
        end
        if cache.ignores_spawn then
            typeStr = typeStr .. " (Ignores Spawn)"
        end
        ToolTypeLabel:SetText("Type: " .. typeStr)
    end
    
    if ToolOffsetLabel then
        if cache.offset then
            local pos = cache.offset.Position
            ToolOffsetLabel:SetText(string.format("Offset: (%.1f, %.1f, %.1f)", pos.X, pos.Y, pos.Z))
        else
            ToolOffsetLabel:SetText("Offset: None")
        end
    end
    
    if ToolHandleLabel then
        if cache.handle then
            ToolHandleLabel:SetText("Handle: " .. cache.handle.Name)
        else
            ToolHandleLabel:SetText("Handle: None")
        end
    end
    
    -- Update player data
    local dataCache = api:get_data_cache(LP)
    if dataCache then
        if PlayerNameLabel then
            PlayerNameLabel:SetText("Player: " .. LP.Name)
        end
        
        if PlayerCrewLabel then
            if dataCache.Crew and dataCache.Crew ~= "" then
                PlayerCrewLabel:SetText("Crew: " .. dataCache.Crew)
                PlayerCrewLabel:SetColor(Color3.fromRGB(0, 255, 255))
            else
                PlayerCrewLabel:SetText("Crew: None")
                PlayerCrewLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
        
        if PlayerWantedLabel then
            PlayerWantedLabel:SetText("Wanted: " .. dataCache.Wanted)
            if dataCache.Wanted > 0 then
                PlayerWantedLabel:SetColor(Color3.fromRGB(255, 0, 0))
            else
                PlayerWantedLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
        
        if PlayerCurrencyLabel then
            PlayerCurrencyLabel:SetText("Currency: $" .. dataCache.Currency)
            PlayerCurrencyLabel:SetColor(Color3.fromRGB(0, 255, 0))
        end
        
        if PlayerMuscleLabel then
            PlayerMuscleLabel:SetText("Muscle: " .. dataCache.MuscleInformation)
            if dataCache.MuscleInformation > 50 then
                PlayerMuscleLabel:SetColor(Color3.fromRGB(255, 165, 0))
            else
                PlayerMuscleLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
        
        if PlayerLevelLabel then
            PlayerLevelLabel:SetText("Level: " .. (dataCache.Level or 0))
        end
        
        if PlayerHealthLabel then
            PlayerHealthLabel:SetText("Health: " .. (dataCache.Health or 100))
            if (dataCache.Health or 100) < 30 then
                PlayerHealthLabel:SetColor(Color3.fromRGB(255, 0, 0))
            elseif (dataCache.Health or 100) < 60 then
                PlayerHealthLabel:SetColor(Color3.fromRGB(255, 165, 0))
            else
                PlayerHealthLabel:SetColor(Color3.fromRGB(0, 255, 0))
            end
        end
        
        if PlayerArmorLabel then
            PlayerArmorLabel:SetText("Armor: " .. (dataCache.Armor or 0))
            if (dataCache.Armor or 0) > 0 then
                PlayerArmorLabel:SetColor(Color3.fromRGB(0, 150, 255))
            else
                PlayerArmorLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
    end
    
    -- Update player status
    local statusCache = api:get_status_cache(LP)
    if statusCache then
        if StatusDeadLabel then
            StatusDeadLabel:SetText("Dead: " .. (statusCache.Dead and "Yes" or "No"))
            if statusCache.Dead then
                StatusDeadLabel:SetColor(Color3.fromRGB(255, 0, 0))
            else
                StatusDeadLabel:SetColor(Color3.fromRGB(0, 255, 0))
            end
        end
        
        if StatusKOLabel then
            StatusKOLabel:SetText("K.O: " .. (statusCache.K_O and "Yes" or "No"))
            if statusCache.K_O then
                StatusKOLabel:SetColor(Color3.fromRGB(255, 165, 0))
            else
                StatusKOLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
        
        if StatusStompedLabel then
            StatusStompedLabel:SetText("Stomped: " .. (statusCache.SDeath and "Yes" or "No"))
            if statusCache.SDeath then
                StatusStompedLabel:SetColor(Color3.fromRGB(255, 0, 0))
            else
                StatusStompedLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
        
        if StatusGrabbedLabel then
            StatusGrabbedLabel:SetText("Grabbed: " .. (statusCache.Grabbed and "Yes" or "No"))
            if statusCache.Grabbed then
                StatusGrabbedLabel:SetColor(Color3.fromRGB(255, 0, 255))
            else
                StatusGrabbedLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
        
        if StatusReloadLabel then
            StatusReloadLabel:SetText("Reloading: " .. (statusCache.Reload and "Yes" or "No"))
            if statusCache.Reload then
                StatusReloadLabel:SetColor(Color3.fromRGB(255, 255, 0))
            else
                StatusReloadLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
        
        if StatusAnonymousLabel then
            StatusAnonymousLabel:SetText("Anonymous: " .. (statusCache.Anonymous and "Yes" or "No"))
            if statusCache.Anonymous then
                StatusAnonymousLabel:SetColor(Color3.fromRGB(128, 128, 128))
            else
                StatusAnonymousLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
        
        if StatusFireArmorLabel then
            StatusFireArmorLabel:SetText("Fire Armor: " .. statusCache.FireArmor)
            if statusCache.FireArmor > 0 then
                StatusFireArmorLabel:SetColor(Color3.fromRGB(255, 100, 0))
            else
                StatusFireArmorLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
        
        if StatusArmorLabel then
            StatusArmorLabel:SetText("Armor: " .. statusCache.Armor)
            if statusCache.Armor > 0 then
                StatusArmorLabel:SetColor(Color3.fromRGB(0, 150, 255))
            else
                StatusArmorLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
        
        if StatusDefenseLabel then
            StatusDefenseLabel:SetText("Defense: " .. statusCache.Defense)
            if statusCache.Defense > 0 then
                StatusDefenseLabel:SetColor(Color3.fromRGB(0, 255, 150))
            else
                StatusDefenseLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
    end
    
    -- Update target info
    for _, typeName in ipairs({"ragebot", "aimbot", "silent"}) do
        local target = api:get_target(typeName)
        if TargetTypeLabel then
            TargetTypeLabel:SetText("Type: " .. typeName:gsub("^%l", string.upper))
        end
        
        if TargetNameLabel then
            if target then
                TargetNameLabel:SetText("Target: " .. target.Name)
                TargetNameLabel:SetColor(Color3.fromRGB(255, 0, 0))
            else
                TargetNameLabel:SetText("Target: None")
                TargetNameLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
        
        local cache = api:get_target_cache(typeName)
        if TargetPartLabel then
            if cache and cache.part then
                TargetPartLabel:SetText("Part: " .. cache.part.Name)
                TargetPartLabel:SetColor(Color3.fromRGB(255, 165, 0))
            else
                TargetPartLabel:SetText("Part: None")
                TargetPartLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
    end
    
    -- Update character cache info
    local charCache = api:get_character_cache(LP)
    if charCache then
        if CharHeadLabel then
            if charCache.Head then
                CharHeadLabel:SetText("Head: " .. charCache.Head.Name)
                CharHeadLabel:SetColor(Color3.fromRGB(0, 255, 0))
            else
                CharHeadLabel:SetText("Head: None")
                CharHeadLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
        
        if CharTorsoLabel then
            if charCache.Torso then
                CharTorsoLabel:SetText("Torso: " .. charCache.Torso.Name)
                CharTorsoLabel:SetColor(Color3.fromRGB(0, 255, 0))
            elseif charCache.UpperTorso then
                CharTorsoLabel:SetText("Torso: " .. charCache.UpperTorso.Name)
                CharTorsoLabel:SetColor(Color3.fromRGB(0, 255, 0))
            else
                CharTorsoLabel:SetText("Torso: None")
                CharTorsoLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
        
        if CharHRPLabel then
            if charCache.HumanoidRootPart then
                CharHRPLabel:SetText("HRP: " .. charCache.HumanoidRootPart.Name)
                CharHRPLabel:SetColor(Color3.fromRGB(0, 255, 0))
            else
                CharHRPLabel:SetText("HRP: None")
                CharHRPLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
        
        if CharHumanoidLabel then
            if charCache.Humanoid then
                CharHumanoidLabel:SetText("Humanoid: " .. charCache.Humanoid.ClassName)
                CharHumanoidLabel:SetColor(Color3.fromRGB(0, 255, 0))
            else
                CharHumanoidLabel:SetText("Humanoid: None")
                CharHumanoidLabel:SetColor(Color3.fromRGB(255, 255, 255))
            end
        end
        
        if CharPartsLabel then
            local count = 0
            if charCache.BodyParts then
                for _ in pairs(charCache.BodyParts) do
                    count = count + 1
                end
            end
            CharPartsLabel:SetText("Body Parts: " .. count)
        end
    end
    
    -- Update crew info
    if CrewStatusLabel then
        local randomPlayer = nil
        for _, v in pairs(P:GetPlayers()) do
            if v ~= LP then
                randomPlayer = v
                break
            end
        end
        
        if randomPlayer then
            local isCrew = api:is_crew(LP, randomPlayer)
            CrewStatusLabel:SetText("In Crew with " .. randomPlayer.Name .. ": " .. tostring(isCrew))
            if isCrew then
                CrewStatusLabel:SetColor(Color3.fromRGB(0, 255, 0))
            else
                CrewStatusLabel:SetColor(Color3.fromRGB(255, 0, 0))
            end
        else
            CrewStatusLabel:SetText("In Crew: No other players")
            CrewStatusLabel:SetColor(Color3.fromRGB(255, 255, 255))
        end
    end
    
    -- Update vehicle info
    local vehicle = api:get_current_vehicle()
    if VehicleNameLabel then
        if vehicle then
            VehicleNameLabel:SetText("Vehicle: " .. vehicle.Name)
            VehicleNameLabel:SetColor(Color3.fromRGB(0, 255, 0))
        else
            VehicleNameLabel:SetText("Vehicle: None")
            VehicleNameLabel:SetColor(Color3.fromRGB(255, 255, 255))
        end
    end
    
    if VehicleTypeLabel then
        if vehicle then
            local typeStr = "Unknown"
            if vehicle:FindFirstChild("Wheel") or vehicle:FindFirstChild("Tire") then
                typeStr = "Car/Truck"
            elseif vehicle:FindFirstChild("VehicleSeat") then
                typeStr = "Vehicle"
            end
            if vehicle.Name:match("Boat") or vehicle.Name:match("Ship") then
                typeStr = "Boat"
            elseif vehicle.Name:match("Heli") or vehicle.Name:match("Helicopter") then
                typeStr = "Helicopter"
            elseif vehicle.Name:match("Plane") or vehicle.Name:match("Jet") then
                typeStr = "Aircraft"
            end
            VehicleTypeLabel:SetText("Type: " .. typeStr)
            VehicleTypeLabel:SetColor(Color3.fromRGB(255, 165, 0))
        else
            VehicleTypeLabel:SetText("Type: None")
            VehicleTypeLabel:SetColor(Color3.fromRGB(255, 255, 255))
        end
    end
end

-- Update functions
local function updateTargetCaches()
    local function findTarget()
        local closest, dist = nil, math.huge
        local closestPlayer = nil
        
        for _, v in pairs(P:GetPlayers()) do
            if v ~= LP and v.Character and v.Character:FindFirstChild("HumanoidRootPart") then
                if api:is_crew(LP, v) then
                    continue
                end
                
                local hrp = v.Character.HumanoidRootPart
                local magnitude = (LP.Character and LP.Character:FindFirstChild("HumanoidRootPart") and LP.Character.HumanoidRootPart.Position - hrp.Position).Magnitude or math.huge
                if magnitude < dist then
                    dist = magnitude
                    closest = hrp
                    closestPlayer = v
                end
            end
        end
        
        return closest, closestPlayer
    end
    
    local ragebotPart, ragebotPlayer = findTarget()
    TargetCaches.ragebot.part = ragebotPart
    TargetCaches.ragebot.player = ragebotPlayer
    
    TargetCaches.aimbot.part = ragebotPart
    TargetCaches.aimbot.player = ragebotPlayer
    
    TargetCaches.silent.part = ragebotPart
    TargetCaches.silent.player = ragebotPlayer
end

local function updateToolCache()
    local tool = api:get_tool()
    
    if not tool then
        ToolCache.instance = nil
        ToolCache.offset = nil
        ToolCache.handle = nil
        ToolCache.ammo = 0
        ToolCache.ignores_spawn = false
        ToolCache.gun = false
        ToolCache.shotgun = false
        ToolCache.max_ammo = 0
        ToolCache.automatic = false
        ToolCache.client = false
        return
    end
    
    if tool:FindFirstChild("Ammo") then
        ToolCache.ammo = tool.Ammo.Value
    elseif tool:FindFirstChild("CurrentAmmo") then
        ToolCache.ammo = tool.CurrentAmmo.Value
    elseif tool:FindFirstChild("Bullets") then
        ToolCache.ammo = tool.Bullets.Value
    end
    
    local handle = tool:FindFirstChild("Handle")
    if handle then
        ToolCache.handle = handle
    end
end

local function updateDataCaches()
    for _, player in pairs(P:GetPlayers()) do
        if player.Character then
            api:get_data_cache(player)
        end
    end
end

local function updateStatusCaches()
    for _, player in pairs(P:GetPlayers()) do
        if player.Character then
            api:get_status_cache(player)
        end
    end
end

local function updateCharacterCaches()
    for _, player in pairs(P:GetPlayers()) do
        if player.Character then
            api:get_character_cache(player)
        end
    end
end

local function processDesyncCallbacks()
    if not RagebotState.IsDesyncing then
        return nil
    end
    
    if RagebotState.ProcessingDesync then
        return nil
    end
    
    RagebotState.ProcessingDesync = true
    
    for _, callback in ipairs(RagebotState.DesyncCallbacks[1]) do
        local success, result = pcall(callback)
        if success then
            if result == nil then
                -- Continue
            elseif type(result) == "CFrame" then
                RagebotState.CurrentDesyncCFrame = result
                RagebotState.ProcessingDesync = false
                return result
            else
                warn("Invalid return type from desync callback: " .. type(result))
            end
        else
            warn("Error in desync callback: " .. tostring(success))
        end
    end
    
    for _, callback in ipairs(RagebotState.DesyncCallbacks[2]) do
        local success, result = pcall(callback)
        if success then
            if result == nil then
                -- Continue
            elseif type(result) == "CFrame" then
                RagebotState.CurrentDesyncCFrame = result
                RagebotState.ProcessingDesync = false
                return result
            else
                warn("Invalid return type from desync callback: " .. type(result))
            end
        else
            warn("Error in desync callback: " .. tostring(success))
        end
    end
    
    RagebotState.CurrentDesyncCFrame = nil
    RagebotState.ProcessingDesync = false
    return nil
end

local function getFakePosition()
    if not RagebotState.FakeEnabled then
        return nil
    end
    if RagebotState.FakeCFrame then
        if RagebotState.FakeRefresh then
            local randomX = math.random(-10000, 10000)
            local randomZ = math.random(-10000, 10000)
            local randomY = math.random(0, 1000)
            RagebotState.CurrentFakePosition = CFrame.new(randomX, randomY, randomZ)
            RagebotState.FakeRefresh = false
        end
        return RagebotState.FakeCFrame
    end
    if not RagebotState.CurrentFakePosition then
        local randomX = math.random(-10000, 10000)
        local randomZ = math.random(-10000, 10000)
        local randomY = math.random(0, 1000)
        RagebotState.CurrentFakePosition = CFrame.new(randomX, randomY, randomZ)
    end
    return RagebotState.CurrentFakePosition
end

local function getClosestPlayer()
    local closest, dist = nil, math.huge
    for _, v in pairs(P:GetPlayers()) do
        if v ~= LP and v.Character and v.Character:FindFirstChild("HumanoidRootPart") then
            if api:is_crew(LP, v) then
                continue
            end
            
            local magnitude = (LP.Character.HumanoidRootPart.Position - v.Character.HumanoidRootPart.Position).Magnitude
            if magnitude < dist then
                dist = magnitude
                closest = v.Character.HumanoidRootPart
            end
        end
    end
    return closest
end

local function handleRagebot()
    if not api:is_ragebot() then
        api:set_ragebot_status("inactive", nil)
        return
    end
    
    RagebotState.Unsafe = Toggles.VoidLua.Value or Toggles.Voidspam.Value
    
    local strafeResult = processStrafeOverrides()
    if strafeResult then
        if LP.Character and LP.Character:FindFirstChild("HumanoidRootPart") then
            LP.Character.HumanoidRootPart.CFrame = strafeResult
        end
        return
    end
    
    local target = getClosestPlayer()
    if not target then
        api:set_ragebot_status("no target", nil)
        return
    end
    
    local fov = Options.RagebotFOV.Value
    local smoothness = Options.RagebotSmoothness.Value
    
    local direction = (target.Position - LP.Character.HumanoidRootPart.Position).Unit
    local currentDirection = LP.Character.HumanoidRootPart.CFrame.LookVector
    local angle = math.deg(math.acos(currentDirection:Dot(direction)))
    
    if angle <= fov then
        local targetPlayer = P:GetPlayerFromCharacter(target.Parent)
        if targetPlayer then
            api:set_ragebot_status("killing", target)
            if api:can_desync() then
                local currentCFrame = LP.Character.HumanoidRootPart.CFrame
                local targetCFrame = CFrame.new(currentCFrame.Position, target.Position)
                local smoothed = currentCFrame:lerp(targetCFrame, 1 / smoothness)
                LP.Character.HumanoidRootPart.CFrame = smoothed
            end
        else
            api:set_ragebot_status("stomping", target)
        end
    else
        api:set_ragebot_status("no target", nil)
    end
end

local function handleAutoAim()
    if not Toggles.AutoAimEnabled.Value then return end
    
    local target = getClosestPlayer()
    if not target then return end
    
    local sensitivity = Options.AimSensitivity.Value
    local currentCFrame = LP.Character.HumanoidRootPart.CFrame
    local targetCFrame = CFrame.new(currentCFrame.Position, target.Position)
    
    LP.Character.HumanoidRootPart.CFrame = targetCFrame:lerp(currentCFrame, 1 / sensitivity)
end

local function processStrafeOverrides()
    if not api:is_ragebot() then
        return nil
    end
    
    RagebotState.Unsafe = Toggles.VoidLua.Value or Toggles.Voidspam.Value
    
    for _, callback in ipairs(RagebotState.StrafeCallbacks) do
        local success, result = pcall(callback)
        if success then
            if result == nil then
                -- Continue
            elseif type(result) == "CFrame" then
                return result
            else
                warn("Invalid return type from strafe callback: " .. type(result))
            end
        else
            warn("Error in strafe callback: " .. tostring(success))
        end
    end
    
    return nil
end

-- Event connections
Toggles.RagebotEnabled:OnValueChanged(function()
    if not RagebotState.Forced then
        updateStatusDisplay()
    end
end)

Toggles.FakePositionEnabled:OnValueChanged(function()
    if Toggles.FakePositionEnabled.Value then
        RagebotState.FakeEnabled = true
        if not RagebotState.CurrentFakePosition then
            local randomX = math.random(-10000, 10000)
            local randomZ = math.random(-10000, 10000)
            local randomY = math.random(0, 1000)
            RagebotState.CurrentFakePosition = CFrame.new(randomX, randomY, randomZ)
        end
    else
        RagebotState.FakeEnabled = false
    end
    updateStatusDisplay()
end)

-- Example desync callbacks
api:add_desync_callback(2, function()
    return math.random(1, 100) > 50 and CFrame.new(
        math.random(-1000, 1000),
        math.random(0, 500),
        math.random(-1000, 1000)
    ) or nil
end)

api:add_desync_callback(1, function()
    if RagebotState.Unsafe then
        return CFrame.new(9000, 9000, 9000)
    end
    return nil
end)

-- Example strafe override
api:ragebot_strafe_override(function()
    if Toggles.OrbitEnabled.Value then
        local target = getClosestPlayer()
        if target then
            local radius = Options.OrbitDistance.Value
            local speed = Options.OrbitSpeed.Value
            local angle = tick() * speed
            local offset = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
            return CFrame.new(target.Position + offset)
        end
    end
    return nil
end)

-- Example event listeners
api:on_event("target_changed", function(target)
    if target then
        print("New target:", target.Name)
    else
        print("No target")
    end
end)

api:on_event("localplayer_died", function()
    print("Player died!")
end)

api:on_event("localplayer_spawned", function(character)
    print("Player spawned with character:", character)
end)

api:on_event("localplayer_hit_player", function(player, part, damage, weapon, origin, position)
    print("Hit", player.Name, "for", damage, "damage with", weapon)
end)

api:on_event("localplayer_rode_vehicle", function(vehicle)
    if vehicle then
        print("Entered vehicle:", vehicle.Name)
    else
        print("Exited vehicle")
    end
end)

-- Main loop
RS.Heartbeat:Connect(function()
    if Toggles.SlingBypass.Value then
        for _, v in pairs(P:GetPlayers()) do
            if v ~= LP and v.Character then
                local hrp = v.Character:FindFirstChild("HumanoidRootPart")
                if hrp then
                    hrp.CFrame = V
                    hrp.AssemblyLinearVelocity = Vector3.zero
                    hrp.AssemblyAngularVelocity = Vector3.zero
                end
            end
        end
    end

    if LP.Character and LP.Character:FindFirstChild("HumanoidRootPart") then
        local hrp = LP.Character.HumanoidRootPart
        
        updateToolCache()
        updateDataCaches()
        updateStatusCaches()
        updateCharacterCaches()
        updateTargetCaches()
        
        if RagebotState.IsDesyncing then
            local desyncResult = processDesyncCallbacks()
            if desyncResult then
                RagebotState.ServerCFrame = desyncResult
            end
            
            RagebotState.ClientCFrame = hrp.CFrame
            RagebotState.LastKnownClientCFrame = hrp.CFrame
        end
        
        if RagebotState.FakeEnabled and Toggles.FakePositionEnabled.Value and api:can_desync() then
            local fakePos = getFakePosition()
            if fakePos then
                hrp.CFrame = fakePos
                goto skip_movement
            end
        end
        
        if Toggles.VoidLua.Value then
            hrp.CFrame = hrp.CFrame * CFrame.new(0, math.huge, 0)
        end

        if Toggles.Voidspam.Value then
            spamTick = not spamTick
            local height = spamTick and math.huge or 1000000000000000
            hrp.CFrame = hrp.CFrame * CFrame.new(0, height, 0)
            local waitTime = tonumber(Options.VoidspamSpeed.Value) or 0.1
            task.wait(waitTime)
        end

        if Toggles.AntiReload.Value then
            for _, v in pairs(LP.Character:GetChildren()) do
                if v:IsA("Tool") and v:FindFirstChild("Reload") then
                    v.Reload:Destroy()
                end
            end
        end
        
        ::skip_movement::
        handleRagebot()
        handleAutoAim()
        updateStatusDisplay()
    end
end)

ThemeManager:SetLibrary(Library)
SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ "MenuKeybind" })
ThemeManager:SetFolder("AimPrivate")
SaveManager:SetFolder("AimPrivate/Main")
SaveManager:BuildConfigSection(Tabs["settings"])
ThemeManager:ApplyToTab(Tabs["settings"])
SaveManager:LoadAutoloadConfig()