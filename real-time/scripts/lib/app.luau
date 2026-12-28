--!strict
-- The app: pages on the glass of the phone for the time, the speed and the weather, under the sky of the hour. Where the
-- glass can't be had, it is a small one on the monitor.

local UI = require("ui_kit")
local Draw, Input = UI.draw, UI.input

-- The phone writes these beside its own buttons too.
Input.bind("accept", { "RETURN", "SPACE" })
Input.bind("back", { "BACK", "CTRL" })

local GONE = 0.4 -- seconds the phone may be away before the app closes
local TOKEN = 0x52544D45
local REST = 0.3 -- seconds the buttons are held back after closing, so that the last press does not reach the phone
-- What the phone's home screen waits for: to start the app under the highlight, and to be put away.
local EVENTS = { 0xE15DE0A1, 0xDE4D21CB }
-- The game's names for the menu buttons; the phone behind the page would move its highlight with them.
local BUTTONS = {
    0x911CB09E, 0x0DC15ADD, 0x6319DB71, 0x4403F97F, 0xB1DA5574, 0x05CA7C52, -- up, down
    0xAD7FCC5B, 0x1AF81D9E, 0xA65EBAB4, 0x65F9EC5B, 0x82A9B758, 0xDEB34313, -- left, right
    0x43DBF61F, 0x37933367, 0xC7B5340A, 0x308588E6, 0x22A3B800, 0x156F7119, -- accept, back
    0xFBD7B3E6, 0xA4DB0458, 0x6DB8C62F, 0xD596CFB0, 0x771D6E13, 0x7C0162C0, -- the other two
    0xCBD5B26E, 0xE624C062, 0xE885EF16, 0x110AD1D2, 0x91E9231C, 0x17BEC168, -- the shoulder buttons
}

local RIM, EDGE = 10, 22
local STEP = 15 -- minutes, for setting the time
local LINES = 8 -- of the long list

local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
local PARTS = { { name = "All day" }, { id = "day", name = "Day" }, { id = "night", name = "Night" } }
local TABS = { { name = "Time", sign = "clock" }, { name = "Speed", sign = "speed" }, { name = "Weather", sign = "cloud" } }
-- Where the ground begins on each page.
local GROUND = { 300, 176, 176 }

-- Clock, Weather, Look: the modules of that name. Glass: the handset, see glass.luau
return function(Clock: any, Glass: any, Weather: any, Look: any): any
    local App = {}
    local page: any = { blur = false }
    local W, H = Look.W, Look.H
    local WHITE, INK = Look.WHITE, { 6, 7, 11, 1 }
    local SOFT, FAINT, LIME = { 255, 255, 255, 0.72 }, { 255, 255, 255, 0.1 }, { 182, 243, 43, 1 }
    local rect, box, dot, words, sign = Look.rect, Look.box, Look.dot, Look.words, Look.sign

    local tab, row = 1, 1
    local spots = { 1, 1, 1 } -- in the row of tiles, the part of the day, the weather
    local speed_at, list_at = 1, 1
    local list = false -- all the weather
    local floor = GROUND[1]
    local seen, gone = false, 0
    local shown = 0 -- the minute the page shows

    local function phone(name: string, ...: any): any
        local g = (vise :: any).gameui
        local p = if type(g) == "table" then g.phone else nil
        if type(p) ~= "table" or type(p[name]) ~= "function" then
            return nil
        end
        local out = table.pack(pcall(p[name], ...))
        if not out[1] then
            return nil
        end
        return table.unpack(out, 2, out.n)
    end

    -- How long something takes, in words: from milliseconds.
    local function span(ms: number): string
        local minutes = ms / 60000
        if minutes < 60 then
            return string.format(if minutes % 1 < 0.05 then "%.0f min" else "%.1f min", minutes)
        end
        local hours = minutes / 60
        return string.format(if hours % 1 < 0.05 then "%.0f %s" else "%.1f %s", hours, if hours == 1 then "hour" else "hours")
    end
    local function clock(minute: number): string
        return string.format("%02d:%02d", minute // 60, minute % 60)
    end
    local function jumps(): { any }
        local up, down = Clock.sun()
        return {
            { name = "Sunrise", at = up, sign = "low", color = { 255, 157, 122, 1 } },
            { name = "Noon", at = 720, sign = "sun", color = { 143, 208, 255, 1 } },
            { name = "Sunset", at = down, sign = "low", color = { 255, 176, 103, 1 } },
            { name = "Midnight", at = 0, sign = "moon", color = { 185, 182, 255, 1 } },
        }
    end

    -- ---------- the buttons ----------

    local function turn(to: number)
        tab = (to - 1) % #TABS + 1
        row, list = 1, false
        if tab == 2 then
            speed_at = Clock.active()
        end
    end
    -- The last row of each page is the bar at the bottom.
    local function rows(): number
        return if tab == 1 then 5 elseif tab == 2 then #Clock.steps + 2 else 5
    end

    local function steer()
        local across = if Input.pressed("right") then 1 elseif Input.pressed("left") then -1 else 0
        local down = if Input.pressed("down") then 1 elseif Input.pressed("up") then -1 else 0
        local yes = Input.pressed("accept")
        if Input.pressed("tab_right") then
            turn(tab + 1)
            return
        elseif Input.pressed("tab_left") then
            turn(tab - 1)
            return
        end
        if list then
            list_at = (list_at - 1 + down) % #Weather.all + 1
            if yes then
                Weather.choose(Weather.all[list_at].id)
            end
            return
        end
        if down ~= 0 then
            row = (row - 1 + down) % rows() + 1
        end
        if row == rows() then
            if across ~= 0 then
                turn(tab + across)
                row = rows()
            end
            return
        end
        if tab == 1 then
            if row == 1 then
                spots[1] = (spots[1] - 1 + across) % 4 + 1
                if yes then
                    Clock.go(jumps()[spots[1]].at)
                end
            elseif row == 2 and across ~= 0 then
                local now = Clock.goal()
                if now then -- to the next quarter of an hour
                    Clock.go(if across > 0 then (now // STEP + 1) * STEP else (math.ceil(now / STEP) - 1) * STEP)
                end
            elseif row == 3 and (yes or across ~= 0) then
                Clock.stop(not Clock.stopped())
            elseif row == 4 and yes then
                Clock.like_mine()
            end
        elseif tab == 2 then
            if row == 1 then
                spots[2] = (spots[2] - 1 + across) % #PARTS + 1
            else
                speed_at = row - 1
                if yes then
                    Clock.choose(speed_at, PARTS[spots[2]].id)
                end
            end
        else
            -- the tiles: the game's own choice first, three in a row
            local n = #Weather.few + 1
            if row <= 3 then
                local column = (spots[3] - 1) % 3
                column = (column + across) % 3
                spots[3] = math.min((row - 1) * 3 + column + 1, n)
            end
            if yes then
                if row <= 3 then
                    Weather.choose(if spots[3] == 1 then nil else Weather.few[spots[3] - 1].id)
                else
                    list, list_at = true, 1
                    for i, kind in Weather.all do
                        if kind.id == Weather.chosen() then
                            list_at = i
                        end
                    end
                end
            end
        end
    end

    function page.update(_self: any, dt: number): boolean
        if phone("is_open") == true then
            seen, gone = true, 0
        elseif seen then
            gone += dt
            if gone > GONE then
                return false -- the phone was put away
            end
        end
        if Input.pressed("back") then
            if list then
                list = false
                return true
            end
            return false
        end
        steer()
        floor += (GROUND[tab] - floor) * math.min(dt * 11, 1)
        if math.abs(GROUND[tab] - floor) < 0.5 then
            floor = GROUND[tab]
        end
        return true
    end

    -- ---------- the pages ----------

    -- What the rows stand on; lit is the one the buttons are at.
    local function card(ground: any, x: number, y: number, w: number, h: number, lit: boolean)
        box(x, y, w, h, 14, if lit then WHITE else Look.mix(ground, WHITE, 0.1))
    end

    local function time_page(ground: any)
        words("Jump to", EDGE + 4, 334, 11, SOFT)
        for i, j in jumps() do
            local x, lit = EDGE + (i - 1) * 86.7, row == 1 and spots[1] == i
            card(ground, x, 356, 80, 90, lit)
            local back = if lit then WHITE else Look.mix(ground, WHITE, 0.1)
            sign(j.sign, x + 40, 380, 12, if lit then ground else j.color, back)
            words(j.name, x + 40, 405, 9.5, if lit then ground else WHITE, "bold", "center")
            words(clock(j.at), x + 40, 424, 9.5, if lit then ground else SOFT, nil, "center")
        end
        local top = 454
        for i, name in { "Set time", "Stop the clock", "Match my PC's time" } do
            local lit = row == i + 1
            local ink = if lit then ground else WHITE
            local mid = top + 22
            card(ground, EDGE, top, W - EDGE * 2, 44, lit)
            words(name, EDGE + 18, mid - 6, 12.5, ink, "bold")
            if i == 1 then
                sign("left", 252, mid, 8, ink)
                words(clock(Clock.goal() or shown), 298, mid - 7, 14, ink, "bold", "center")
                sign("right", 344, mid, 8, ink)
            elseif i == 2 then
                local on = Clock.stopped()
                box(300, mid - 11, 44, 22, 11, if on then LIME elseif lit then { 190, 190, 204, 1 } else Look.mix(ground, WHITE, 0.34))
                dot(if on then 333 else 311, mid, 8, if on then { 20, 24, 40, 1 } else WHITE)
            else
                local ok, t = pcall((vise :: any).time.date, "%H:%M")
                words(if ok then t else "", 344, mid - 6, 12.5, ink, nil, "right")
            end
            top += 50
        end
    end

    local function speed_page(ground: any)
        local day, night = Clock.chosen()
        box(EDGE, 206, W - EDGE * 2, 42, 14, Look.mix(ground, WHITE, 0.1))
        for i, part in PARTS do
            local each = (W - EDGE * 2) / 3
            local x, on = EDGE + (i - 1) * each, spots[2] == i
            if on then
                box(x + 3, 209, each - 6, 36, 12, if row == 1 then WHITE else Look.mix(ground, WHITE, 0.32))
            end
            words(part.name, x + each / 2, 221, 12, if on and row == 1 then ground elseif on then WHITE else SOFT, if on then "bold" else nil, "center")
        end
        words("1 game hour", W - EDGE - 14, 264, 10, SOFT, nil, "right")
        local part = PARTS[spots[2]].id
        for i, step in Clock.steps do
            local top = 282 + (i - 1) * 46
            local mid, lit = top + 21, row == i + 1
            if lit then
                box(EDGE, top, W - EDGE * 2, 42, 13, WHITE)
            end
            local on = if part == "day" then i == day elseif part == "night" then i == night else i == day and i == night
            local ink = if lit then ground elseif on then LIME else WHITE
            words(step.name, EDGE + 18, mid - 6.5, 13, ink, if on then "bold" else nil)
            words(span(Clock.ms(i) * 60), W - EDGE - 14, mid - 6.5, 13, if lit then ground elseif on then LIME else SOFT, if on then "bold" else nil, "right")
            if on then
                sign("auto", 214, mid, 9, ink, if lit then WHITE else ground)
            elseif part == nil and (i == day or i == night) then
                sign(if i == day then "sun" else "moon", 214, mid, 9, if lit then ground else LIME, if lit then WHITE else ground)
            end
        end
    end

    local function weather_page(ground: any)
        local now = Weather.chosen()
        if list then
            local first = math.clamp(list_at - LINES // 2, 1, #Weather.all - LINES + 1)
            for k = 0, LINES - 1 do
                local kind = Weather.all[first + k]
                local top = 206 + k * 49
                local mid, lit, on = top + 22, first + k == list_at, kind.id == now
                if lit then
                    box(EDGE, top, W - EDGE * 2, 45, 13, WHITE)
                end
                local ink = if lit then ground elseif on then LIME else WHITE
                sign(kind.icon, EDGE + 26, mid, 11, ink, if lit then WHITE else ground)
                words(kind.name, EDGE + 52, mid - 6.5, 13, ink, if on then "bold" else nil)
            end
            -- how far down the list is
            rect(W - 12, 212, 3, 380, FAINT)
            rect(W - 12, 212 + (first - 1) / #Weather.all * 380, 3, LINES / #Weather.all * 380, SOFT)
            return
        end
        local listed = now == nil
        for i = 0, #Weather.few do
            local kind = Weather.few[i]
            local x, y = EDGE + (i % 3) * 115, 206 + (i // 3) * 109
            local lit = row <= 3 and spots[3] == i + 1
            local on = if kind then kind.id == now else now == nil
            listed = listed or on
            card(ground, x, y, 110, 102, lit)
            local back = if lit then WHITE else Look.mix(ground, WHITE, 0.1)
            local ink = if lit then ground elseif on then LIME else WHITE
            sign(if kind then kind.icon else "auto", x + 55, y + 40, 18, ink, back)
            words(if kind then kind.name else "Auto", x + 55, y + 76, 11, ink, if on then "bold" else nil, "center")
        end
        -- one that is only in the long list
        local name = "All weather"
        if not listed then
            for _, kind in Weather.all do
                if kind.id == now then
                    name = kind.name
                end
            end
        end
        local lit = row == 4
        card(ground, EDGE, 536, W - EDGE * 2, 48, lit)
        words(name, EDGE + 18, 553, 13, if lit then ground elseif listed then WHITE else LIME, "bold")
        sign("right", W - EDGE - 22, 560, 8, if lit then ground else WHITE)
    end

    local function paint()
        local minute = Clock.minute()
        shown = minute or shown
        local up, down = Clock.sun()
        Look.sky(shown, up, down, floor)
        local _, _, _, ground = Look.colors(shown / 60)

        words("Happy Hour", EDGE + 4, 24, 13, WHITE, "bold")
        local d, m = Clock.date()
        if minute and d and m and MONTHS[m] then
            words(string.format("%d %s", d, MONTHS[m]), W - EDGE - 4, 25, 12, SOFT, nil, "right")
        end
        -- the time stands in the sky, smaller where there is less of it
        local big = math.clamp((floor - 176) / (300 - 176), 0, 1)
        local cap = 36 + big * 18
        words(if minute then clock(minute) else "--:--", W / 2, floor - 86 - big * 48, cap, WHITE, "bold", "center")
        local by_day = minute and minute >= up and minute < down
        local left = ((if by_day then down else up) - shown) % 1440
        local line = if Clock.stopped() then "The clock stands still"
            elseif left >= 60 then string.format("%s in %d h %02d min", if by_day then "Sunset" else "Sunrise", left // 60, left % 60)
            else string.format("%s in %d min", if by_day then "Sunset" else "Sunrise", left)
        words(if minute then line else "", W / 2, floor - 34 - big * 12, 11.5, WHITE, nil, "center")

        if tab == 1 then
            time_page(ground)
        elseif tab == 2 then
            speed_page(ground)
        else
            weather_page(ground)
        end

        box(12, 614, W - 24, 58, 18, Look.mix(ground, WHITE, 0.08))
        local at_bar = row == rows()
        for i, t in TABS do
            local x, on = 12 + (W - 24) / 6 * (2 * i - 1), i == tab
            if on and at_bar then
                box(x - 50, 618, 100, 50, 15, WHITE)
            end
            local back = if on and at_bar then WHITE else Look.mix(ground, WHITE, 0.08)
            local ink = if on and at_bar then ground elseif on then LIME else Look.mix(back, WHITE, 0.68)
            sign(t.sign, x, 635, 11, ink, back)
            words(t.name, x, 653, 9, ink, if on then "bold" else nil, "center")
        end
    end

    function page.draw(_self: any, _on_top: boolean)
        if not Glass.failed() then
            Glass.draw(function()
                Look.place(0, 0, Draw.width() / W)
                paint()
            end)
            return
        end
        -- at the left, where the game writes none of its buttons
        Look.place(60, (Draw.height() - H) / 2, 1)
        rect(-RIM, -RIM, W + RIM * 2, H + RIM * 2, INK)
        paint()
    end

    local held, rest = false, 0
    local function hold(on: boolean)
        if held == on then
            return
        end
        held = on
        for _, event in EVENTS do
            phone("select_watch", event, on)
        end
    end

    function page._closed(_self: any)
        rest = REST
        Glass.close()
        phone("overlay_set", TOKEN, false)
    end

    function App.open()
        if UI.is_open(page) then
            return -- the phone reports its button again while the app is up
        end
        seen, gone = false, 0
        turn(1)
        floor = GROUND[1]
        hold(true)
        phone("overlay_set", TOKEN, true, "Happy Hour")
        Glass.open()
        UI.focus(page)
    end

    function App.tick(dt: number)
        UI.tick(dt) -- reads the buttons first
        Glass.tick(dt)
        if UI.is_open(page) then
            rest = REST
        elseif held then
            -- and until the button that closed the page is let go
            if Input.held("back") or Input.held("accept") then
                rest = REST
            end
            rest -= dt
            if rest <= 0 then
                hold(false)
            end
        end
        if held then
            for _, button in BUTTONS do
                pcall(vise.native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, button, false)
            end
        end
    end

    -- The script goes.
    function App.unload()
        Glass.unload()
        phone("overlay_set", TOKEN, false)
        hold(false)
    end

    return App
end
