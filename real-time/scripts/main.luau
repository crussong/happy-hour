--!strict
-- Happy Hour: the time of day, how fast it goes by and the weather, chosen in an app on the phone.
-- By itself it only sets the speed. Sleeping or a mission can still move the time on.

local GameUI = require("game_ui")
local Clock = require("@/clock")
local Weather = require("@/weather")
local App = require("@/app")(Clock, require("@/glass"), Weather, require("@/look"))

local TILE_EVERY, TILE_TRIES = 6, 10 -- seconds between tries to put the app on the phone, and how many
local tile: number? = nil
local since, tries = TILE_EVERY - 2, 0

local function put_on_phone(dt: number)
    if tile or tries >= TILE_TRIES then
        return
    end
    since += dt
    if since < TILE_EVERY then
        return
    end
    since = 0
    tries += 1
    local ok, id, why = pcall(GameUI.phone.app, {
        id = "real-time",
        label = "Happy Hour",
        icon_path = "@/assets/icon.png",
        on_open = App.open,
    })
    if ok and type(id) == "number" then
        tile = id
        vise.log("Happy Hour: the app is on the phone")
    elseif tries == TILE_TRIES then
        vise.log("Happy Hour: no app on the phone: " .. tostring(if ok then why else id))
    end
end

vise.on_tick(function(dt: number)
    Clock.tick(dt)
    Weather.tick(dt)
    put_on_phone(dt)
    GameUI.update(dt)
    App.tick(dt)
end)

vise.on_unload(function()
    App.unload()
    if tile then
        pcall(GameUI.phone.remove, "app", tile)
    end
    Clock.give_back()
    Weather.give_back()
end)
