local T = require("vise_test")
local UI = require("ui_kit")
local Look = require("real-time/look")

T.test("the sky, every quarter of an hour, on every page: nothing outside, no odd numbers", function()
    UI.draw.use("record")
    for _, floor in { 176, 238, 300 } do
        for minute = 0, 1439, 45 do
            UI.draw.begin_frame(0.03)
            Look.place(0, 0, 1)
            Look.sky(minute, 372, 1170, floor)
            local many = #UI.draw.state.record
            T.truthy(many > 25 and many < 60)
            local odd = 0
            for _, p in UI.draw.state.record do
                for k = 2, 9 do
                    local n, top = p[k], if k < 6 then 2000 elseif k < 9 then 255 else 1
                    if n ~= n or n > top or n < (if k < 6 then -2000 else 0) then
                        odd += 1
                    end
                end
            end
            T.equal(odd, 0)
            UI.draw.end_frame()
            T.wait(34)
        end
    end
end)
T.test("the colours do not jump, not at midnight either", function()
    local before = { Look.colors(23.99) }
    for i = 0, 240 do
        local now = { Look.colors(i / 10) }
        for part = 1, 4 do
            for k = 1, 3 do
                T.truthy(math.abs(now[part][k] - before[part][k]) < 16)
            end
        end
        before = now
    end
end)
