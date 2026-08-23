Config = {}
Config.NearbyRadius = 10.0
Config.Mugshots = { enabled = true, cacheTime = 20, timeout = 3000,}

Config.Webhook = {
    url = '',
    hireColor = 3066993,
    fireColor = 15158332,
    rankColor = 3447003,
}
--[[
    policelaptop                 = { name = 'policelaptop', label = 'Police Laptop', weight = 2000, type = 'item', image = 'laptop.png', unique = false, useable = true, shouldClose = true, description = 'Department management laptop for command staff' },
]]

Config.Tablets = {
    {
        name = 'police',
        label = 'Police Management',
        subLabel = 'Los Santos Police Department',
        icon = 'fa-solid fa-shield-halved',
        item = 'policelaptopjob',
        targetJob = 'police',
        allowedGrades = { 12 },
        grades = {
            [0] = { show = true },
            [1] = { show = true },
            [2] = { show = true },
            [3] = { show = true },
            [4] = { show = true },
            [5] = { show = true },
            [6] = { show = true },
            [7] = { show = true },
            [8] = { show = true },
            [9] = { show = true },
            [10] = { show = true },
            [11] = { show = true },
            [12] = { show = true },
        },
    },
 --   {
 --       name = 'Ems',
 --       label = 'Ems Management',
 --       subLabel = 'Los Santos Ems Department',
 --       icon = 'fa-solid fa-shield-halved',
 --       item = 'emslaptop',
 --       targetJob = 'ems',
 --       allowedGrades = { 12 },
 --       grades = {
 --           [0] = { show = true },
 --           [1] = { show = true },
 --           [2] = { show = true },
 --           [3] = { show = true },
 --           [4] = { show = true },
 --           [5] = { show = true },
 --           [6] = { show = true },
 --           [7] = { show = true },
 --           [8] = { show = true },
 --           [9] = { show = true },
 --           [10] = { show = true },
 --           [11] = { show = true },
 --           [12] = { show = true },
 --       },
 --   },
}
