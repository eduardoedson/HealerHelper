local _, HB = ...
local S = {}
HB.Safe = S

function S.Public(value)
    if type(issecretvalue) ~= "function" then return true end
    local ok, restricted = pcall(issecretvalue, value)
    return ok and type(restricted) == "boolean" and not restricted
end

function S.Number(value)
    return S.Public(value) and type(value) == "number" and value == value
        and value > -math.huge and value < math.huge
end

function S.Integer(value, low, high)
    return S.Number(value) and value % 1 == 0 and value >= low and value <= high
end

function S.Text(value, maximum)
    if not S.Public(value) or type(value) ~= "string" then return nil end
    return value:gsub("[\r\n\t]", " "):sub(1, maximum or 200)
end

function S.Call(fn, ...)
    if not S.Public(fn) or type(fn) ~= "function" then return false, "Function is unavailable" end
    return pcall(fn, ...)
end
