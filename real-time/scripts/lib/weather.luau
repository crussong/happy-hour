--!strict
-- The weather: held until it is given back to the game.
-- The names the game knows were first listed by Kerosene (MIT).

local SOFT = 8 -- seconds a change takes

export type Kind = { id: string, name: string, icon: string }

local Weather = {}

-- For the tiles.
Weather.few = {
    { id = "am_clear", name = "Clear", icon = "sun" },
    { id = "am_scattered_clouds", name = "Fair", icon = "fair" },
    { id = "am_overcast", name = "Overcast", icon = "cloud" },
    { id = "am_fog", name = "Fog", icon = "fog" },
    { id = "am_rain", name = "Rain", icon = "rain" },
    { id = "am_thunder_storm", name = "Storm", icon = "storm" },
    { id = "am_hurricane", name = "Hurricane", icon = "wind" },
    { id = "sandstorm", name = "Sandstorm", icon = "wind" },
} :: { Kind }

Weather.all = {} :: { Kind }
for line in string.gmatch([[
High pressure;am_highpressure;sun
High pressure, cool;am_highpressure_cool;sun
Clear;am_clear;sun
Clear, cool;am_clear_cool;sun
Sunny;am_sunny;sun
Scattered clouds;am_scattered_clouds;fair
Cloudy;am_clouds;cloud
Mixed clouds;am_mixed;fair
Heavy clouds;am_mixed_heavy;cloud
Light overcast;am_overcast_light;cloud
Bright overcast;am_overcast_bright;cloud
Overcast;am_overcast;cloud
Haze;am_haze;fog
Haze, cool;am_haze_cool;fog
Heavy haze;am_veryhaze;fog
Misty;am_misty;fog
Patchy mist;am_patchymist;fog
Fog;am_fog;fog
Thick fog;am_veryfoggy;fog
Sea fog;am_seafog;fog
Drizzle;am_drizzle;rain
Showers;am_shower;rain
Heavy showers;am_heavyshowera;rain
Rain;am_rain;rain
Heavy rain;am_heavyrain;rain
Storm clouds building;am_convection;cloud
Thunder;am_thunder;storm
Thunder and lightning;am_thunder_lightning;storm
Thunderstorm;am_thunder_storm;storm
Tropical storm;am_tropical_storm;wind
Hurricane;am_hurricane;wind
Sandstorm;sandstorm;wind
]], "[^\n]+") do
    local name, id, icon = string.match(line, "^(.-);(.-);(.+)$")
    if name and id and icon then
        table.insert(Weather.all, { id = id, name = name, icon = icon })
    end
end

local chosen: string? = nil
local left: number? = nil -- until the change is over

local function call(name: string, how: string, ...: any)
    pcall(vise.native.call, name, how, ...)
end

function Weather.chosen(): string?
    return chosen
end

-- Without an id the game decides again.
function Weather.choose(id: string?)
    if id == chosen then
        return
    end
    chosen, left = id, nil
    call("MISC::_SET_WEATHER_TYPE_FROZEN", "b->", false)
    if id then
        call("MISC::SET_WEATHER_TYPE", "u32,b,b,b,f32,b,b->", vise.joaat(id), false, false, true, SOFT, false, false)
        left = SOFT
    else
        call("MISC::CLEAR_OVERRIDE_WEATHER", "->")
        call("MISC::CLEAR_WEATHER_TYPE_PERSIST", "->")
    end
end

function Weather.tick(dt: number)
    if left then
        left -= dt
        if left <= 0 then
            left = nil
            if chosen then -- held there, also where the soft change was not taken
                local key = vise.joaat(chosen)
                call("MISC::SET_CURR_WEATHER_STATE", "u32,u32,f32,b->", key, key, 0, true)
            end
        end
    end
end

function Weather.give_back()
    Weather.choose(nil)
end

return Weather
