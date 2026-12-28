--!strict
-- What the app is painted with: the sky of the hour, the sun, the moon and the small signs. The game shows 400 pieces a
-- frame, every letter is one of them and all mods share them, so everything here is made of as few as it takes. Nothing is
-- turned: what the game does with that on the glass of the phone is not known.

local Draw = require("ui_kit").draw

local Look = {}

Look.W, Look.H = 384, 683 -- the page, in its own units, in the shape of the glass

local WHITE = { 255, 255, 255, 1 }
local SUN, MOON = { 255, 214, 110, 1 }, { 232, 232, 255, 1 }

-- hour, the sky above, in the middle, at the horizon, the ground
local HOURS: { { any } } = {
    { 0, { 9, 10, 34 }, { 24, 25, 72 }, { 52, 48, 112 }, { 13, 13, 30 } },
    { 4.6, { 13, 14, 44 }, { 38, 34, 92 }, { 86, 62, 130 }, { 15, 14, 34 } },
    { 6, { 44, 38, 104 }, { 176, 84, 132 }, { 255, 158, 118 }, { 26, 20, 46 } },
    { 7.6, { 58, 112, 190 }, { 122, 168, 220 }, { 255, 204, 164 }, { 22, 28, 54 } },
    { 10, { 30, 98, 196 }, { 74, 150, 228 }, { 150, 206, 244 }, { 17, 32, 60 } },
    { 15.5, { 32, 100, 196 }, { 82, 154, 226 }, { 168, 210, 238 }, { 17, 32, 60 } },
    { 17.6, { 54, 60, 150 }, { 172, 88, 150 }, { 255, 158, 100 }, { 26, 20, 48 } },
    { 19.4, { 40, 27, 92 }, { 146, 48, 124 }, { 255, 110, 92 }, { 23, 18, 44 } },
    { 21, { 16, 14, 52 }, { 50, 34, 98 }, { 108, 60, 128 }, { 16, 14, 36 } },
    { 24, { 9, 10, 34 }, { 24, 25, 72 }, { 52, 48, 112 }, { 13, 13, 30 } },
}

local function mix(a: any, b: any, t: number, alpha: number?): any
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, alpha or 1 }
end
Look.mix = mix

-- Above, middle, horizon and ground at that hour.
function Look.colors(hour: number): (any, any, any, any)
    for i = 2, #HOURS do
        local a, b = HOURS[i - 1], HOURS[i]
        if hour <= b[1] then
            local t = (hour - a[1]) / (b[1] - a[1])
            return mix(a[2], b[2], t), mix(a[3], b[3], t), mix(a[4], b[4], t), mix(a[5], b[5], t)
        end
    end
    local z = HOURS[#HOURS]
    return z[2], z[3], z[4], z[5]
end

-- ---------- in the units of the page ----------

local ox, oy, size = 0, 0, 1
function Look.place(x: number, y: number, by: number)
    ox, oy, size = x, y, by
end
local function rect(x: number, y: number, w: number, h: number, color: any)
    Draw.rect(ox + x * size, oy + y * size, w * size, h * size, color)
end
Look.rect = rect
local function whole(n: number): number
    return math.floor(n + 0.5)
end
-- With round corners, for colours that can't be seen through: its pieces lie over each other, so that no seams show.
function Look.box(x: number, y: number, w: number, h: number, r: number, color: any)
    local left, top = whole(ox + x * size), whole(oy + y * size)
    local wide, high = whole(ox + (x + w) * size) - left, whole(oy + (y + h) * size) - top
    local round = math.min(whole(r * size), wide // 2, high // 2)
    for _, at in { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } } do
        Draw.shape("circle", left + at[1] * (wide - round * 2), top + at[2] * (high - round * 2), round * 2, round * 2, color)
    end
    Draw.rect(left + round, top, wide - round * 2, high, color)
    Draw.rect(left, top + round, wide, high - round * 2, color)
end
local function oval(x: number, y: number, w: number, h: number, color: any)
    Draw.shape("circle", ox + (x - w / 2) * size, oy + (y - h / 2) * size, w * size, h * size, color)
end
local function dot(x: number, y: number, r: number, color: any)
    oval(x, y, r * 2, r * 2, color)
end
Look.dot = dot
local function shape(name: string, x: number, y: number, w: number, h: number, color: any)
    Draw.shape(name, ox + (x - w / 2) * size, oy + (y - h / 2) * size, w * size, h * size, color)
end
function Look.words(text: string, x: number, y: number, cap: number, color: any, face: string?, align: string?)
    Draw.text(text, ox + x * size, oy + y * size, { size = Draw.cap_size(cap * size, face or "plain"), face = face or "plain", color = color, align = align, capline = true })
end
function Look.ready(text: string): boolean
    return Draw.text_ready(text)
end

-- ---------- the sky ----------

-- Where the stars are, always the same.
local STARS: { { number } } = {}
do
    local seed = 7
    local function roll(n: number): number
        seed = (seed * 137 + 41) % 1009
        return seed / 1009 * n
    end
    for _ = 1, 18 do
        table.insert(STARS, { 10 + roll(364), 62 + roll(220), 1 + roll(1.4), 0.35 + roll(0.6) })
    end
end

local MIDDLE = 0.55 -- where the middle colour is
-- minute: of the day. up, down: when the sun does. floor: where the ground begins.
function Look.sky(minute: number, up: number, down: number, floor: number)
    local W = Look.W
    local hour = minute / 60
    local above, middle, low, ground = Look.colors(hour)
    local high = floor + 14
    local half = high * MIDDLE
    rect(0, half - 2, W, high - half + 2, low)
    shape("fade_down", W / 2, (half + high) / 2, W, high - half, middle)
    rect(0, 0, W, half + 2, middle) -- over the edge of the other, or a line shows
    shape("fade_down", W / 2, half / 2, W, half, above)

    local away = math.min((minute - up) % 1440, (down - minute) % 1440) -- minutes since it came up or until it goes, by night far
    local by_day = minute >= up and minute < down
    local dark = if by_day then 0 else math.clamp(math.min((minute - down) % 1440, (up - minute) % 1440) / 60, 0, 1)
    if dark > 0 then
        for _, s in STARS do
            if s[2] < floor - 8 then
                rect(s[1], s[2], s[3], s[3], { 255, 255, 255, s[4] * dark })
            end
        end
    end

    -- the way over the sky, and on it the sun or the moon
    local big = math.clamp((floor - 176) / 124, 0, 1) -- how much sky there is
    local rx, ry = 150 + 12 * (1 - big), floor - 50 - 14 * big
    local k = 0.72 + 0.28 * big
    local function way(t: number): (number, number)
        local a = math.pi * (1 - t)
        return W / 2 + rx * math.cos(a), floor + 4 - ry * math.sin(a)
    end
    for i = 1, 15 do
        local x, y = way(i / 16)
        dot(x, y, 1.6, { 255, 255, 255, 0.45 })
    end
    local t = if by_day then (minute - up) / (down - up) else ((minute - down) % 1440) / ((up - down) % 1440)
    local x, y = way(math.clamp(t, 0, 1))
    if by_day then
        local warm = mix({ 255, 176, 92 }, SUN, math.clamp(away / 120, 0, 1))
        shape("soft", x, y, 120 * k, 120 * k, { warm[1], warm[2], warm[3], 0.7 })
        dot(x, y, 16 * k, warm)
    else
        shape("soft", x, y, 90 * k, 90 * k, { 200, 204, 255, 0.4 })
        dot(x, y, 14 * k, MOON)
        dot(x - 5 * k, y - 3 * k, 3.2 * k, { 196, 197, 228, 1 })
        dot(x + 4 * k, y + 5 * k, 2.4 * k, { 196, 197, 228, 1 })
        dot(x + 5 * k, y - 5 * k, 1.7 * k, { 196, 197, 228, 1 })
    end

    -- hills, a far and a near row
    local far = mix(ground, low, 0.32)
    oval(70, floor + 34, 300, 84, far)
    oval(330, floor + 34, 260, 92, far)
    oval(190, floor + 40, 330, 70, ground)
    oval(20, floor + 36, 220, 60, ground)
    oval(392, floor + 38, 220, 66, ground)
    rect(0, floor + 30, W, Look.H - floor - 30, ground)
end

-- ---------- signs, r is half their size ----------

local function sun(x: number, y: number, r: number, c: any)
    dot(x, y, r * 0.46, c)
    for i = -1, 1, 2 do
        rect(x + i * r * 0.83 - r * 0.17, y - r * 0.09, r * 0.34, r * 0.18, c)
        rect(x - r * 0.09, y + i * r * 0.83 - r * 0.17, r * 0.18, r * 0.34, c)
        dot(x + i * r * 0.6, y + r * 0.6, r * 0.12, c)
        dot(x + i * r * 0.6, y - r * 0.6, r * 0.12, c)
    end
end
local function cloud(x: number, y: number, r: number, c: any)
    dot(x - r * 0.48, y + r * 0.16, r * 0.4, c)
    dot(x + r * 0.05, y - r * 0.14, r * 0.56, c)
    dot(x + r * 0.58, y + r * 0.2, r * 0.36, c)
    rect(x - r * 0.48, y + r * 0.06, r * 1.06, r * 0.5, c)
end

local SIGNS: { [string]: (number, number, number, any, any) -> () } = {
    sun = sun,
    low = function(x, y, r, c, behind) -- the sun at the horizon
        local base = y + r * 0.42
        dot(x, base, r * 0.56, c)
        rect(x - r * 0.6, base, r * 1.2, r * 0.6, behind)
        rect(x - r, base + r * 0.12, r * 2, r * 0.17, c)
        rect(x - r * 0.09, base - r * 1.16, r * 0.18, r * 0.34, c)
        dot(x - r * 0.72, base - r * 0.7, r * 0.12, c)
        dot(x + r * 0.72, base - r * 0.7, r * 0.12, c)
    end,
    moon = function(x, y, r, c, behind)
        dot(x, y, r * 0.8, c)
        dot(x + r * 0.4, y - r * 0.3, r * 0.68, behind)
    end,
    cloud = cloud,
    fair = function(x, y, r, c, behind)
        sun(x + r * 0.34, y - r * 0.32, r * 0.7, c)
        cloud(x - r * 0.12, y + r * 0.26, r * 0.88, behind)
        cloud(x - r * 0.12, y + r * 0.26, r * 0.72, c)
    end,
    rain = function(x, y, r, c)
        cloud(x, y - r * 0.24, r * 0.9, c)
        for i = -1, 1 do
            rect(x + i * r * 0.42 - r * 0.07, y + r * (0.46 + 0.1 * math.abs(i)), r * 0.14, r * 0.38, c)
        end
    end,
    storm = function(x, y, r, c)
        cloud(x, y - r * 0.24, r * 0.9, c)
        rect(x - r * 0.02, y + r * 0.4, r * 0.18, r * 0.32, c)
        rect(x - r * 0.16, y + r * 0.6, r * 0.32, r * 0.14, c)
        rect(x - r * 0.16, y + r * 0.7, r * 0.18, r * 0.34, c)
    end,
    fog = function(x, y, r, c)
        for i = 0, 3 do
            local off = if i % 2 == 0 then -0.12 else 0.12
            rect(x + (off - 0.72) * r, y - r * 0.68 + i * r * 0.42, r * 1.44, r * 0.17, c)
        end
    end,
    wind = function(x, y, r, c)
        rect(x - r * 0.95, y - r * 0.2, r * 1.3, r * 0.16, c)
        shape("ring", x + r * 0.35, y - r * 0.44, r * 0.66, r * 0.66, c)
        rect(x - r * 0.7, y + r * 0.12, r * 1.65, r * 0.16, c)
        rect(x - r * 0.95, y + r * 0.44, r * 1.1, r * 0.16, c)
        shape("ring", x + r * 0.15, y + r * 0.68, r * 0.62, r * 0.62, c)
    end,
    clock = function(x, y, r, c, behind)
        dot(x, y, r * 0.94, c)
        dot(x, y, r * 0.74, behind)
        rect(x - r * 0.09, y - r * 0.5, r * 0.18, r * 0.59, c)
        rect(x - r * 0.09, y - r * 0.09, r * 0.5, r * 0.18, c)
    end,
    speed = function(x, y, r, c)
        shape("arrow", x - r * 0.36, y, r * 1.3, r * 1.5, c)
        shape("arrow", x + r * 0.5, y, r * 1.3, r * 1.5, c)
    end,
    auto = function(x, y, r, c, behind)
        dot(x, y, r * 0.94, c)
        dot(x, y, r * 0.74, behind)
        shape("check", x, y, r * 0.95, r * 0.95, c)
    end,
    left = function(x, y, r, c)
        shape("chevron_left", x, y, r * 2.6, r * 2.6, c)
    end,
    right = function(x, y, r, c)
        shape("chevron_right", x, y, r * 2.6, r * 2.6, c)
    end,
}
-- behind: the colour it stands on, some cut a piece out of themselves
function Look.sign(name: string, x: number, y: number, r: number, color: any, behind: any)
    local paint = SIGNS[name]
    if paint then
        paint(x, y, r, color, behind)
    end
end

Look.WHITE = WHITE
return Look
