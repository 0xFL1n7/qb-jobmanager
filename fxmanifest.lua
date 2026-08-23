fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'khaliddddddddddddd join my discord https://discord.gg/M2DYpDBVRq'
description 'Config-driven job management tablet - hire/fire/promote officers per job, with live mugshots'
version '3.0.0'

shared_scripts {
    'config.lua',
}

client_scripts {
    'client.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server.lua',
}

ui_page 'ui/index.html'

files {
    'ui/index.html',
}

