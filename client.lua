local QBCore = exports['qb-core']:GetCoreObject({ 'Functions' })

local tabletOpen = false
local pendingTabletName = nil
local PlayerJob = {}

local function GetTabletConfig(name)
    for _, tablet in ipairs(Config.Tablets) do
        if tablet.name == name then return tablet end
    end
    return nil
end

local function HasAccess(tablet)
    if not tablet then return false end
    if not PlayerJob.name or PlayerJob.name ~= tablet.targetJob then return false end
    if not PlayerJob.grade then return false end

    for _, level in ipairs(tablet.allowedGrades) do
        if level == PlayerJob.grade.level then return true end
    end

    return false
end

local function FindOpenableTablet(itemName)
    for _, tablet in ipairs(Config.Tablets) do
        if tablet.item == itemName and HasAccess(tablet) then
            return tablet
        end
    end
    return nil
end

AddEventHandler('onResourceStart', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    PlayerJob = QBCore.Functions.GetPlayerData().job or {}
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    PlayerJob = QBCore.Functions.GetPlayerData().job or {}
end)

local function CloseTablet()
    if not tabletOpen then return end

    tabletOpen = false
    pendingTabletName = nil

    SetNuiFocus(false, false)
    SetNuiFocusKeepInput(false)

    SendNUIMessage({ action = 'close' })
end

RegisterNetEvent('QBCore:Client:OnJobUpdate', function(job)
    PlayerJob = job

    if tabletOpen and not HasAccess(GetTabletConfig(pendingTabletName)) then
        CloseTablet()
    end
end)

local function OpenTablet(itemName)
    if tabletOpen then return end

    local tablet = FindOpenableTablet(itemName)
    if not tablet then return end

    tabletOpen = true
    pendingTabletName = tablet.name

    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(false)

    SendNUIMessage({ action = 'open' })
end

RegisterNetEvent('police-jobmanager:client:UseItem', function(itemName)
    OpenTablet(itemName)
     print("testr1")
end)

RegisterNUICallback('closeTablet', function(_, cb)
    CloseTablet()
    cb('ok')
end)

RegisterNUICallback('tabletReady', function(_, cb)
    cb('ok')
end)

RegisterNUICallback('systemStart', function(_, cb)
    if not pendingTabletName then
        cb({ ok = false, message = 'No tablet available.' })
        return
    end

    QBCore.Functions.TriggerCallback('police-jobmanager:server:GetRoster', function(result)
        cb(result)
    end, pendingTabletName)
end)

RegisterNUICallback('getRoster', function(data, cb)
    QBCore.Functions.TriggerCallback('police-jobmanager:server:GetRoster', function(result)
        cb(result)
    end, data.tablet)
end)

RegisterNUICallback('getNearby', function(data, cb)
    QBCore.Functions.TriggerCallback('police-jobmanager:server:GetNearby', function(result)
        cb(result)
    end, data.tablet)
end)

RegisterNUICallback('hire', function(data, cb)
    QBCore.Functions.TriggerCallback('police-jobmanager:server:Hire', function(result)
        cb(result)
    end, data.tablet, data.targetSrc)
end)

RegisterNUICallback('fire', function(data, cb)
    QBCore.Functions.TriggerCallback('police-jobmanager:server:Fire', function(result)
        cb(result)
    end, data.tablet, data.citizenid)
end)

RegisterNUICallback('setGrade', function(data, cb)
    QBCore.Functions.TriggerCallback('police-jobmanager:server:SetGrade', function(result)
        cb(result)
    end, data.tablet, data.citizenid, data.grade)
end)

RegisterNetEvent('police-jobmanager:client:CaptureMugshot', function(requestId)
    local ped = PlayerPedId()
    local mugshot = nil

    if GetResourceState('MugShotBase64') == 'started' then
        local ok, result = pcall(function()
            return exports['MugShotBase64']:GetMugShotBase64(ped, false)
        end)

        if ok and type(result) == 'string' and result ~= '' and result ~= 'none' then
            mugshot = result
        end
    end

    TriggerServerEvent('police-jobmanager:server:MugshotResult', requestId, mugshot)
end)

CreateThread(function()
    while true do
        if tabletOpen then
            Wait(0)

            DisableControlAction(0, 1, true)
            DisableControlAction(0, 2, true)
            DisableControlAction(0, 24, true)
            DisableControlAction(0, 25, true)
            DisableControlAction(0, 37, true)
            DisableControlAction(0, 44, true)
            DisableControlAction(0, 45, true)
            DisableControlAction(0, 200, true)
        else
            Wait(500)
        end
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    if tabletOpen then
        SetNuiFocus(false, false)
    end
end)
