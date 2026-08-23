local QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Shared' })

local function GetTabletConfig(name)
    for _, tablet in ipairs(Config.Tablets) do
        if tablet.name == name then return tablet end
    end
    return nil
end

local function HasAccess(Player, tablet)
    if not Player or not tablet then return false end
    local job = Player.PlayerData.job
    if job.name ~= tablet.targetJob then return false end
    if not job.grade then return false end

    for _, level in ipairs(tablet.allowedGrades) do
        if level == job.grade.level then return true end
    end

    return false
end

local function SendWebhook(title, color, fields)
    if not Config.Webhook or not Config.Webhook.url or Config.Webhook.url == '' then return end

    PerformHttpRequest(Config.Webhook.url, function() end, 'POST', json.encode({
        embeds = { {
            title     = title,
            color     = color,
            fields    = fields,
            footer    = { text = 'Job Management Tablet' },
            timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
        } },
    }), { ['Content-Type'] = 'application/json' })
end

local function ActorTag(Player)
    return ('%s (%s)'):format(GetPlayerName(Player.PlayerData.source), Player.PlayerData.job.grade.name)
end

local function ExploitBan(src, reason)
    MySQL.insert('INSERT INTO bans (name, license, discord, ip, reason, expire, bannedby) VALUES (?, ?, ?, ?, ?, ?, ?)', {
        GetPlayerName(src),
        QBCore.Functions.GetIdentifier(src, 'license'),
        QBCore.Functions.GetIdentifier(src, 'discord'),
        QBCore.Functions.GetIdentifier(src, 'ip'),
        reason,
        2147483647,
        'police-jobmanager',
    })
    TriggerEvent('qb-log:server:CreateLog', 'bans', 'Player Banned', 'red', string.format('%s was banned by police-jobmanager for %s', GetPlayerName(src), reason), true)
    DropPlayer(src, 'You were removed from the server for exploiting.')
end

local function GetVisibleGrades(tablet)
    local jobInfo = QBCore.Shared.Jobs[tablet.targetJob]
    if not jobInfo then return {} end

    local grades = {}
    for level, gradeInfo in pairs(jobInfo.grades) do
        local levelNum = tonumber(level)
        local override = tablet.grades and tablet.grades[levelNum]
        local show = not (override and override.show == false)

        if show then
            grades[#grades + 1] = {
                level = levelNum,
                name  = (override and override.label) or gradeInfo.name,
                isboss = gradeInfo.isboss or false,
            }
        end
    end

    table.sort(grades, function(a, b) return a.level < b.level end)
    return grades
end

local mugshotCache = {}
local pendingMugshots = {}
local nextRequestId = 0

RegisterNetEvent('police-jobmanager:server:MugshotResult', function(requestId, data)
    local p = pendingMugshots[requestId]
    if not p then return end
    pendingMugshots[requestId] = nil
    p:resolve(data)
end)

local function IsMugshotFresh(citizenid)
    local cached = mugshotCache[citizenid]
    if not cached then return false end
    return (os.time() - cached.ts) < (Config.Mugshots.cacheTime * 60)
end

local function CaptureMugshots(targets)
    if not Config.Mugshots.enabled then return end

    local requests = {}

    for _, target in ipairs(targets) do
        if not IsMugshotFresh(target.citizenid) then
            nextRequestId = nextRequestId + 1
            local requestId = nextRequestId
            local p = promise.new()

            pendingMugshots[requestId] = p
            requests[#requests + 1] = { citizenid = target.citizenid, id = requestId, promise = p }

            TriggerClientEvent('police-jobmanager:client:CaptureMugshot', target.src, requestId)
        end
    end

    if #requests == 0 then return end

    CreateThread(function()
        Wait(Config.Mugshots.timeout)
        for _, request in ipairs(requests) do
            local p = pendingMugshots[request.id]
            if p then
                pendingMugshots[request.id] = nil
                p:resolve(nil)
            end
        end
    end)

    for _, request in ipairs(requests) do
        local data = Citizen.Await(request.promise)
        if data then
            mugshotCache[request.citizenid] = { data = data, ts = os.time() }
        end
    end
end

local function BuildRoster(tablet)
    local grades = GetVisibleGrades(tablet)

    local visibleLevels = {}
    local roster = {}
    for _, grade in ipairs(grades) do
        visibleLevels[grade.level] = true
        roster[grade.level] = {}
    end

    local seenCitizenIds = {}
    local onlineTargets = {}

    for _, targetSrc in ipairs(QBCore.Functions.GetPlayers()) do
        local Target = QBCore.Functions.GetPlayer(targetSrc)
        local job = Target and Target.PlayerData.job

        if job and job.name == tablet.targetJob and job.grade and visibleLevels[job.grade.level] then
            local citizenid = Target.PlayerData.citizenid
            seenCitizenIds[citizenid] = true
            onlineTargets[#onlineTargets + 1] = { citizenid = citizenid, src = targetSrc }

            table.insert(roster[job.grade.level], {
                citizenid = citizenid,
                name      = Target.PlayerData.charinfo.firstname .. ' ' .. Target.PlayerData.charinfo.lastname,
                grade     = job.grade.level,
                gradeName = job.grade.name,
                isboss    = job.isboss or false,
                online    = true,
            })
        end
    end

    local rows = MySQL.query.await('SELECT citizenid, charinfo, job FROM players', {})

    for _, row in ipairs(rows or {}) do
        if not seenCitizenIds[row.citizenid] then
            local okCharinfo, charinfo = pcall(json.decode, row.charinfo)
            local okJob, job = pcall(json.decode, row.job)

            if okCharinfo and okJob and job and job.name == tablet.targetJob and job.grade and visibleLevels[job.grade.level] then
                table.insert(roster[job.grade.level], {
                    citizenid = row.citizenid,
                    name      = (charinfo.firstname or '?') .. ' ' .. (charinfo.lastname or '?'),
                    grade     = job.grade.level,
                    gradeName = job.grade.name,
                    isboss    = job.isboss or false,
                    online    = false,
                })
            end
        end
    end

    for _, list in pairs(roster) do
        table.sort(list, function(a, b) return a.name < b.name end)
    end

    CaptureMugshots(onlineTargets)

    for _, list in pairs(roster) do
        for _, officer in ipairs(list) do
            local cached = mugshotCache[officer.citizenid]
            officer.mugshot = cached and cached.data or nil
        end
    end

    return grades, roster
end

local function RosterPayload(Player, tablet)
    local grades, roster = BuildRoster(tablet)
    local canManage = HasAccess(Player, tablet)
    return {
        ok      = true,
        tablet  = { name = tablet.name, label = tablet.label, subLabel = tablet.subLabel, icon = tablet.icon },
        grades  = grades,
        roster  = roster,
        canManage = canManage,
        myGrade = canManage and Player.PlayerData.job.grade.level or nil,
    }
end

QBCore.Functions.CreateCallback('police-jobmanager:server:GetRoster', function(source, cb, tabletName)
    local Player = QBCore.Functions.GetPlayer(source)
    local tablet = GetTabletConfig(tabletName)

    if not tablet or not HasAccess(Player, tablet) then
        cb({ ok = false, message = 'You do not have access to this tablet.' })
        return
    end

    cb(RosterPayload(Player, tablet))
end)

QBCore.Functions.CreateCallback('police-jobmanager:server:GetNearby', function(source, cb, tabletName)
    local Player = QBCore.Functions.GetPlayer(source)
    local tablet = GetTabletConfig(tabletName)

    if not tablet or not HasAccess(Player, tablet) then
        cb({ ok = false, message = 'You do not have permission to assign officers.' })
        return
    end

    local myCoords = GetEntityCoords(GetPlayerPed(source))
    local nearby = {}

    for _, targetSrc in ipairs(QBCore.Functions.GetPlayers()) do
        if targetSrc ~= source then
            local Target = QBCore.Functions.GetPlayer(targetSrc)
            if Target and Target.PlayerData.job.name ~= tablet.targetJob then
                local dist = #(myCoords - GetEntityCoords(GetPlayerPed(targetSrc)))
                if dist <= Config.NearbyRadius then
                    nearby[#nearby + 1] = {
                        src  = targetSrc,
                        name = Target.PlayerData.charinfo.firstname .. ' ' .. Target.PlayerData.charinfo.lastname,
                        job  = Target.PlayerData.job.label,
                    }
                end
            end
        end
    end

    table.sort(nearby, function(a, b) return a.name < b.name end)
    cb({ ok = true, nearby = nearby })
end)

QBCore.Functions.CreateCallback('police-jobmanager:server:Hire', function(source, cb, tabletName, targetSrc)
    local Player = QBCore.Functions.GetPlayer(source)
    local tablet = GetTabletConfig(tabletName)

    if not tablet or not HasAccess(Player, tablet) then
        if Player then ExploitBan(source, 'police-jobmanager: Hire exploit attempt') end
        cb({ ok = false, message = 'You do not have permission to hire officers.' })
        return
    end

    local Target = QBCore.Functions.GetPlayer(tonumber(targetSrc))
    if not Target then
        cb({ ok = false, message = 'That player is no longer online.', grades = GetVisibleGrades(tablet) })
        return
    end

    local grades = GetVisibleGrades(tablet)
    local startGrade = grades[1] and grades[1].level or 0

    Target.Functions.SetJob(tablet.targetJob, startGrade)
    Target.Functions.Save()

    QBCore.Functions.Notify(source, ('%s was hired as %s.'):format(Target.PlayerData.charinfo.firstname, tablet.label), 'success')
    QBCore.Functions.Notify(Target.PlayerData.source, ('You were hired as %s.'):format(tablet.label), 'success')
    TriggerEvent('qb-log:server:CreateLog', 'police-jobmanager', 'Hire', 'lightgreen', ('%s hired %s into %s'):format(GetPlayerName(source), GetPlayerName(Target.PlayerData.source), tablet.targetJob), false)

    SendWebhook('Officer Hired', Config.Webhook.hireColor, {
        { name = 'Hired By', value = ActorTag(Player), inline = true },
        { name = 'New Officer', value = Target.PlayerData.charinfo.firstname .. ' ' .. Target.PlayerData.charinfo.lastname, inline = true },
        { name = 'Job', value = tablet.label, inline = true },
        { name = 'Citizen ID', value = Target.PlayerData.citizenid, inline = true },
    })

    local payload = RosterPayload(Player, tablet)
    payload.message = 'Officer hired.'
    cb(payload)
end)

QBCore.Functions.CreateCallback('police-jobmanager:server:Fire', function(source, cb, tabletName, citizenid)
    local Player = QBCore.Functions.GetPlayer(source)
    local tablet = GetTabletConfig(tabletName)

    if not tablet or not HasAccess(Player, tablet) then
        if Player then ExploitBan(source, 'police-jobmanager: Fire exploit attempt') end
        cb({ ok = false, message = 'You do not have permission to fire officers.' })
        return
    end

    if citizenid == Player.PlayerData.citizenid then
        cb({ ok = false, message = "You can't fire yourself." })
        return
    end

    local Employee = QBCore.Functions.GetPlayerByCitizenId(citizenid) or QBCore.Functions.GetOfflinePlayerByCitizenId(citizenid)
    if not Employee or Employee.PlayerData.job.name ~= tablet.targetJob then
        cb({ ok = false, message = 'That officer could not be found.' })
        return
    end

    if Employee.PlayerData.job.grade.level > Player.PlayerData.job.grade.level then
        cb({ ok = false, message = 'You cannot fire someone above your rank.' })
        return
    end

    Employee.Functions.SetJob('unemployed', 0)
    Employee.Functions.Save()

    if Employee.PlayerData.source then
        QBCore.Functions.Notify(Employee.PlayerData.source, 'You have been let go.', 'error')
    end
    QBCore.Functions.Notify(source, 'Officer fired.', 'success')
    TriggerEvent('qb-log:server:CreateLog', 'police-jobmanager', 'Fire', 'red', ('%s fired %s from %s'):format(GetPlayerName(source), Employee.PlayerData.charinfo.firstname .. ' ' .. Employee.PlayerData.charinfo.lastname, tablet.targetJob), false)

    SendWebhook('Officer Terminated', Config.Webhook.fireColor, {
        { name = 'Fired By', value = ActorTag(Player), inline = true },
        { name = 'Officer', value = Employee.PlayerData.charinfo.firstname .. ' ' .. Employee.PlayerData.charinfo.lastname, inline = true },
        { name = 'Job', value = tablet.label, inline = true },
        { name = 'Citizen ID', value = citizenid, inline = true },
    })

    mugshotCache[citizenid] = nil

    local payload = RosterPayload(Player, tablet)
    payload.message = 'Officer fired.'
    cb(payload)
end)

QBCore.Functions.CreateCallback('police-jobmanager:server:SetGrade', function(source, cb, tabletName, citizenid, gradeLevel)
    local Player = QBCore.Functions.GetPlayer(source)
    local tablet = GetTabletConfig(tabletName)

    if not tablet or not HasAccess(Player, tablet) then
        if Player then ExploitBan(source, 'police-jobmanager: SetGrade exploit attempt') end
        cb({ ok = false, message = 'You do not have permission to change ranks.' })
        return
    end

    gradeLevel = tonumber(gradeLevel)

    local visibleGrades = GetVisibleGrades(tablet)

    local allowed = false
    local gradeName = nil
    for _, grade in ipairs(visibleGrades) do
        if grade.level == gradeLevel then
            allowed = true
            gradeName = grade.name
            break
        end
    end

    if not allowed then
        local levels = {}
        for _, grade in ipairs(visibleGrades) do
            levels[#levels + 1] = ('%s=%s'):format(grade.level, grade.name)
        end

        print(('[police-jobmanager] SetGrade rejected on tablet "%s": requested level %s. QBCore.Shared.Jobs["%s"] currently has these grades loaded: %s'):format(
            tablet.name,
            tostring(gradeLevel),
            tablet.targetJob,
            #levels > 0 and table.concat(levels, ', ') or '(none - qb-core has not (re)loaded this job, restart qb-core then police-jobmanager)'
        ))

        cb({ ok = false, message = 'That rank is not available on this tablet.' })
        return
    end

    if gradeLevel >= Player.PlayerData.job.grade.level then
        cb({ ok = false, message = 'You can only assign a rank below your own.' })
        return
    end

    local Employee = QBCore.Functions.GetPlayerByCitizenId(citizenid) or QBCore.Functions.GetOfflinePlayerByCitizenId(citizenid)
    if not Employee or Employee.PlayerData.job.name ~= tablet.targetJob then
        cb({ ok = false, message = 'That officer could not be found.' })
        return
    end

    if not Employee.Functions.SetJob(tablet.targetJob, gradeLevel) then
        cb({ ok = false, message = 'Failed to update rank.' })
        return
    end
    Employee.Functions.Save()

    if Employee.PlayerData.source then
        QBCore.Functions.Notify(Employee.PlayerData.source, ('Your rank was changed to %s.'):format(gradeName), 'success')
    end
    QBCore.Functions.Notify(source, 'Rank updated.', 'success')
    TriggerEvent('qb-log:server:CreateLog', 'police-jobmanager', 'Rank Change', 'blue', ('%s set %s to %s (%s)'):format(GetPlayerName(source), Employee.PlayerData.charinfo.firstname .. ' ' .. Employee.PlayerData.charinfo.lastname, gradeName, tablet.targetJob), false)

    SendWebhook('Rank Changed', Config.Webhook.rankColor, {
        { name = 'Changed By', value = ActorTag(Player), inline = true },
        { name = 'Officer', value = Employee.PlayerData.charinfo.firstname .. ' ' .. Employee.PlayerData.charinfo.lastname, inline = true },
        { name = 'New Rank', value = gradeName, inline = true },
        { name = 'Citizen ID', value = citizenid, inline = true },
    })

    local payload = RosterPayload(Player, tablet)
    payload.message = 'Rank updated.'
    cb(payload)
end)

QBCore.Functions.CreateUseableItem('policelaptopjob', function(source, item)
    local tablets = {}
    for _, tablet in ipairs(Config.Tablets) do
        if tablet.item == item.name then
            tablets[#tablets + 1] = tablet
        end
    end

    if #tablets == 0 then return end
   
    TriggerClientEvent('police-jobmanager:client:UseItem', source, item.name)
end)
