--!strict
-- The clock: its speeds, for the day and the night, and the time itself.

local GET, SET = "CLOCK::GET_MILLISECONDS_PER_GAME_MINUTE", "CLOCK::_SET_MILLISECONDS_PER_GAME_MINUTE"
local LOOK_EVERY = 2 -- seconds; missions can set a speed of their own
local USUAL = 5000 -- the game's own speed, should it never have been seen
local STILL = 600000 -- the slowest speed, for the stopped clock
local GLIDE = 1.4 -- seconds the time takes to a new one
local DAY = 1440 -- minutes

export type Step = { id: string, name: string, ms: number? }

local Clock = {}

-- ms: real milliseconds for one minute in the game, 60000 is a real clock. None: the game's own speed.
Clock.steps = {
    { id = "lapse", name = "Time lapse", ms = 1000 },
    { id = "game", name = "Normal", ms = nil },
    { id = "relaxed", name = "Relaxed", ms = 10000 },
    { id = "slow", name = "Slow", ms = 15000 },
    { id = "slower", name = "Very slow", ms = 30000 },
    { id = "real", name = "Real time", ms = 60000 },
    { id = "half", name = "Half speed", ms = 120000 },
} :: { Step }

local before: number? = nil -- the game's own speed, for the way back
local since, tries, told = LOOK_EVERY, 0, false
local last = 0 -- the step the game was brought to
local held: number? = nil -- the minute of the day the clock is stopped at
local glide: { from: number, way: number, at: number, put: number }? = nil

local function find(id: any): number?
    for i, step in Clock.steps do
        if step.id == id then
            return i
        end
    end
    return nil
end
local day: number = find(vise.storage.get("speed")) or find("real") :: number
local night: number = find(vise.storage.get("speed_night")) or day

local function read(name: string, kind: string?): number?
    local ok, n = pcall(vise.native.call, name, "->" .. (kind or "i32"))
    return if ok and type(n) == "number" then n else nil
end

local function speed(): number?
    local ms = read(GET)
    return if ms and ms > 0 then ms else nil
end

-- The minute of the day in the game, nothing while no story is loaded.
function Clock.minute(): number?
    if not speed() then
        return nil
    end
    local h, m = read("CLOCK::GET_CLOCK_HOURS"), read("CLOCK::GET_CLOCK_MINUTES")
    return if h and m then h * 60 + m else nil
end

-- When the sun comes up and goes down, as minutes of the day.
function Clock.sun(): (number, number)
    local up, down = read("CLOCK::_GET_SUNRISE_TIME", "f32"), read("CLOCK::_GET_SUNSET_TIME", "f32")
    if up and down and up > 2 and up < 11 and down > 14 and down < 23 then
        return math.floor(up * 60), math.floor(down * 60)
    end
    return 6 * 60, 20 * 60
end

function Clock.is_night(minute: number?): boolean
    if not minute then
        return false
    end
    local up, down = Clock.sun()
    return minute < up or minute >= down
end

-- The day of the month and the month, 1 to 12.
function Clock.date(): (number?, number?)
    local d, m = read("CLOCK::GET_CLOCK_DAY_OF_MONTH"), read("CLOCK::GET_CLOCK_MONTH")
    return d, if m then m + 1 else nil
end

-- ---------- how fast ----------

-- The step for the day and the one for the night.
function Clock.chosen(): (number, number)
    return day, night
end

-- The one that counts now.
function Clock.active(): number
    return if day ~= night and Clock.is_night(Clock.minute()) then night else day
end

-- Real milliseconds for one minute in the game at that step.
function Clock.ms(i: number): number
    return Clock.steps[i].ms or before or USUAL
end

-- part: "day" or "night", both without it
function Clock.choose(i: number, part: string?)
    if not Clock.steps[i] then
        return
    end
    if part ~= "night" then
        day = i
        vise.storage.set("speed", Clock.steps[i].id)
    end
    if part ~= "day" then
        night = i
    end
    vise.storage.set("speed_night", Clock.steps[night].id)
    since, tries, told = LOOK_EVERY, 0, false
end

function Clock.give_back()
    if before then
        pcall(vise.native.call, SET, "i32->", before)
    end
end

-- ---------- what time ----------

local function put(minute: number)
    pcall(vise.native.call, "CLOCK::SET_CLOCK_TIME", "i32,i32,i32,b->", minute // 60, minute % 60, 0, false)
end

-- Where the time is going to, or is.
function Clock.goal(): number?
    local g = glide
    return if g then (g.from + g.way) % DAY else Clock.minute()
end

-- Lets the time run to that minute of the day, the shorter way round.
function Clock.go(minute: number)
    local now = Clock.minute()
    if not now then
        return
    end
    minute = math.floor(minute) % DAY
    if held then
        held = minute
    end
    glide = { from = now, way = (minute - now + DAY / 2) % DAY - DAY / 2, at = 0, put = now }
end

function Clock.stopped(): boolean
    return held ~= nil
end

function Clock.stop(on: boolean)
    held = if on then Clock.goal() else nil
    since, tries, told = LOOK_EVERY, 0, false
end

-- The clock of the PC, at its speed.
function Clock.like_mine()
    local ok, t = pcall((vise :: any).time.date, "*t")
    if ok and type(t) == "table" and t.hour and t.min then
        held = nil
        Clock.choose(find("real") :: number)
        Clock.go(t.hour * 60 + t.min)
    end
end

local function run(dt: number)
    local g = glide
    if g then
        g.at = math.min(g.at + dt / GLIDE, 1)
        local eased = 1 - (1 - g.at) ^ 3
        local minute = math.floor(g.from + g.way * eased + 0.5) % DAY
        if minute ~= g.put then
            g.put = minute
            put(minute)
        end
        if g.at >= 1 then
            glide = nil
        end
        return
    end
    if held then
        local now = Clock.minute()
        if now and now ~= held then
            -- a minute went by; a longer way was sleep or a mission, and that counts
            if (now - held) % DAY <= 5 then
                put(held)
            else
                held = now
            end
        end
    end
end

function Clock.tick(dt: number)
    run(dt)
    since += dt
    if since < LOOK_EVERY then
        return
    end
    since = 0
    local now = speed()
    if not now then
        return -- the story is not loaded yet
    end
    before = before or now
    local step = Clock.active()
    local wanted = if held then STILL else Clock.steps[step].ms
    if not wanted then
        if last ~= step then
            last = step
            Clock.give_back() -- and from here on the game may do as it likes
        end
        return
    end
    last = if held then 0 else step
    if now == wanted then
        if not told and not held then
            told = true
            vise.log(string.format("Happy Hour: %s, one hour in the game takes %.0f minutes, the game's own are %.1f", Clock.steps[step].name, wanted / 1000, before / 1000))
        end
        tries = 0
        return
    end
    tries += 1
    if tries == 5 then
        vise.log(string.format("Happy Hour: the game does not take the speed, it stays at %d ms for a minute", now))
    end
    pcall(vise.native.call, SET, "i32->", wanted)
end

return Clock
