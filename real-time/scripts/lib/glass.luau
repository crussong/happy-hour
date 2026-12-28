--!strict
-- Draws on the glass of the phone in the player's hand. The game keeps the phone's screen as a picture of its own; while the
-- app is open, one of ours is on the handset instead, and afterwards the phone gets its own back.
--
-- That this can be done, and with which calls, was worked out by phone-kit (MIT License, Copyright (c) 2026 dazacode),
-- vise-trailer and Palmshift. The code here is our own.

local Draw = require("ui_kit").draw

local W, H = 720, 1280 -- our picture in pixels, in the shape of the glass
local RGBA8 = 28
local WARM = 3 -- pictures drawn before ours goes on the handset, so that it never shows an empty one
local SURE, AGAIN = 0.6, 0.15 -- seconds until ours counts as shown, and between putting it there meanwhile
local FIND = 1.5 -- seconds the phone may take to be in the hand
local RETURN = 3 -- seconds the game may take to have its own picture back
local REST = 0.5 -- the game draws a little behind the scripts: ours is kept that long after its last use

type Target = { id: number, phone: any, own: number?, drawn: number, said: boolean, took: boolean, since: number, next: number, closing: number?, free: number }

local Glass = { width = W, height = H }
local target: Target? = nil
local wanted, waited, trouble = false, 0, nil :: string?

local function call(name: string, sig: string, ...: any): any
    local ok, value = pcall(vise.native.call, name, sig, ...)
    return if ok then value else nil
end
local function exists(e: any): boolean
    return e ~= nil and call("ENTITY::DOES_ENTITY_EXIST", "h->b", e) == true
end
local function shown(phone: any): number?
    local id = call("HUD::_GET_ENTITY_RENDER_TARGET_ID", "h,i32->i32", phone, 0)
    return if type(id) == "number" and id > 0 then id else nil
end
local function show(phone: any, id: number)
    call("GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY", "h,i32,i32->i32", phone, 0, id) -- vise-validate: ignore
end

local function in_hand(): any
    local me = call("PLAYER::PLAYER_PED_ID", "->h")
    if not exists(me) then
        return nil
    end
    local model = call("MOBILE::_GET_MOBILE_PHONE_MODEL_FOR_PED", "h->u32", me)
    if type(model) ~= "number" or model == 0 then
        return nil
    end
    for _, hand in { "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND", "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_LEFT_HAND" } do
        local e = call(hand, "h->h", me)
        if exists(e) and call("ENTITY::GET_ENTITY_MODEL", "h->u32", e) == model then
            return e
        end
    end
    return nil
end

local function fail(why: string)
    if not trouble then
        trouble = why
        vise.log("Happy Hour: not on the phone's screen: " .. why)
    end
end

function Glass.open()
    wanted, waited, trouble = true, 0, nil
end

function Glass.close()
    wanted = false
    if target and not target.closing then
        target.closing = 0
    end
end

-- True once the glass can't be had; the page goes on the monitor then.
function Glass.failed(): boolean
    return trouble ~= nil
end

-- True while the app is on the handset.
function Glass.on(): boolean
    return target ~= nil and target.own ~= nil and target.closing == nil
end

-- One picture: paint draws it, from 0, 0 to Draw.width(), Draw.height().
function Glass.draw(paint: () -> ())
    if not wanted or trouble or Draw.state.skipped then
        return
    end
    if Draw.backend() == "overlay" then
        fail("the game's own drawing is not there")
        return
    end
    if target and target.closing then
        return -- the one before is still being taken off
    end
    local phone = in_hand()
    if not phone then
        if waited > FIND then
            fail("no phone in the hand")
        end
        return
    end
    waited = 0
    local t = target
    if not t then
        local id = call("GRAPHICS::_ALLOCATE_RENDER_TARGET", "i32,i32,i32,b->i32", W, H, RGBA8, false)
        if type(id) ~= "number" or id <= 0 then
            fail("no picture to draw on")
            return
        end
        t = { id = id, phone = phone, drawn = 0, said = false, took = false, since = 0, next = 0, free = 0 }
        target = t
    end
    local now: Target = t :: Target
    if now.phone ~= phone then
        fail("another phone")
        Glass.close()
        return
    end

    local w, h = Draw.state.screen_w, Draw.state.screen_h
    Draw.set_screen(W, H)
    call("HUD::SET_TEXT_RENDER_ID", "i32->", now.id)
    local ok, err = pcall(paint)
    call("HUD::SET_TEXT_RENDER_ID", "i32->", 0) -- 0 is the monitor
    Draw.set_screen(w, h)
    if not ok then
        fail("drawing: " .. tostring(err))
        Glass.close()
        return
    end
    now.drawn += 1
    if now.drawn < WARM then
        return
    end

    local has = shown(phone)
    if not now.own then
        if not has or has == now.id then
            fail("the phone has no screen")
            Glass.close()
            return
        end
        now.own = has
    elseif has and has ~= now.id and has ~= now.own then
        fail("the game shows something else on the phone")
        Glass.close()
        return
    end
    -- Often the phone goes on naming its own although ours is seen. So ours is put there a few times at first, and later
    -- only on a phone that did name ours once.
    now.took = now.took or has == now.id
    if has ~= now.id and (now.took or now.since < SURE and now.since >= now.next) then
        show(phone, now.id)
        now.next = now.since + AGAIN
        now.took = now.took or shown(phone) == now.id
    end
    if not now.said and now.since >= SURE then
        now.said = true
        vise.log(string.format("Happy Hour: on the phone's screen (ours %d, its own %d, it names %s)", now.id, now.own :: number, tostring(has)))
    end
end

-- Every tick, also when the app is closed: gives the phone its own screen back and frees ours.
function Glass.tick(dt: number)
    waited += dt
    local t = target
    if t and t.own and not t.closing then
        t.since += dt
    end
    if not t or not t.closing then
        return
    end
    t.closing += dt
    if t.own and exists(t.phone) then
        local has = shown(t.phone)
        -- somebody else's picture on it by now is left alone
        if has == t.id or not has or t.free == 0 and has == t.own then
            show(t.phone, t.own)
            has = shown(t.phone)
        end
        if has == t.id or not has then
            if t.closing > RETURN then
                vise.log("Happy Hour: the phone's own screen did not come back, ours stays") -- freeing it now could crash the game
                target = nil
            end
            t.free = 0.001
            return
        end
    end
    t.free += math.max(dt, 0.001)
    if t.free > REST then
        call("GRAPHICS::_DEALLOCATE_RENDER_TARGET", "i32->", t.id)
        target = nil
    end
end

-- The script goes: the phone has its own screen back at once. Ours is not freed, there is no waiting for the game any more.
function Glass.unload()
    local t = target
    if t and t.own and exists(t.phone) then
        show(t.phone, t.own)
    end
    target, wanted = nil, false
end

return Glass
