local B = {}

local function member(object, key)
    return object and object[key]
end

function B.member(object, key)
    local ok, value = pcall(member, object, key)
    if ok then return value end
end

function B.call(object, key, ...)
    local fn = B.member(object, key)
    if type(fn) ~= "function" then return false end
    return pcall(fn, object, ...)
end

function B.number(value)
    return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

function B.idValid(value)
    if type(value) == "string" then
        return value ~= "" and value ~= "0" and #value <= 128 and not value:find("%c")
    end
    return B.number(value) and value > 0 and value <= 9007199254740991 and value % 1 == 0
end

function B.new(api)
    local b = {member = B.member, call = B.call, number = B.number, idValid = B.idValid}
    local unit, iface = B.member(api, "Unit"), B.member(api, "Interface")
    local pendingFeedback, newestFeedback

    function b.scale()
        local ok, value = B.call(iface, "GetUIScale")
        return ok and B.number(value) and value > 0 and value or 1
    end

    function b.extent()
        local ok, width = B.call(iface, "GetScreenWidth")
        local good, height = B.call(iface, "GetScreenHeight")
        if ok and good and B.number(width) and B.number(height) and width > 0 and height > 0 then
            return width, height
        end
        return 1280, 720
    end

    function b.now()
        local ok, value = B.call(B.member(api, "Time"), "GetUiMsec")
        if ok and B.number(value) and value >= 0 then return value end
        return 0
    end

    function b.mouse(scale)
        local ok, x, y = B.call(B.member(api, "Input"), "GetMousePos")
        if ok and B.number(x) and B.number(y) then
            scale=scale or b.scale()
            return x / scale, y / scale
        end
    end

    local names = {shift = "IsShiftKeyDown", control = "IsControlKeyDown", alt = "IsAltKeyDown"}
    function b.modifier(key)
        local ok, down = B.call(B.member(api, "Input"), names[key])
        return ok and down == true
    end

    function b.modifiers()
        local values = {}
        for key,method in pairs(names) do
            local ok,down = B.call(B.member(api,"Input"),method)
            if not ok or type(down) ~= "boolean" then return end
            values[key] = down
        end
        return values
    end

    function b.id(token)
        local ok, value = B.call(unit, "GetUnitId", token)
        if ok and B.idValid(value) then return value end
    end

    -- The client owns the actual signs. Never set, clear or copy a raid mark.
    function b.numberHolder(index)
        local ok,id=B.call(unit,"GetOverHeadMarkerUnitId",index)
        if ok and B.idValid(id) then return id end
    end

    function b.offline(token)
        local ok, value = B.call(unit, "UnitIsOffline", token)
        return ok and value == true
    end

    function b.inParty()
        local ok, value = B.call(B.member(api, "Team"), "IsPartyTeam")
        return ok and value == true
    end

    function b.health(token)
        local ok, value = B.call(unit, "UnitHealth", token)
        local good, maximum = B.call(unit, "UnitMaxHealth", token)
        if ok and good and B.number(value) and B.number(maximum) and maximum > 0 and value >= 0 then
            return math.min(value, maximum), maximum
        end
    end

    function b.mana(token)
        local ok, value = B.call(unit, "UnitMana", token)
        local good, maximum = B.call(unit, "UnitMaxMana", token)
        if ok and good and B.number(value) and B.number(maximum) and maximum > 0 and value >= 0 then
            return math.min(value, maximum), maximum
        end
    end

    function b.distance(token)
        local ok, value = B.call(unit, "UnitDistance", token)
        if ok and B.number(value) and value >= 0 then return value end
    end

    function b.metadata(token, id)
        local _, info = B.call(unit, "UnitInfo", token)
        if type(info) ~= "table" then info = {} end
        local _, name = B.call(unit, "UnitName", token)
        if type(name) ~= "string" or name == "" then
            local ok, value = B.call(unit, "GetUnitNameById", id)
            name = ok and value or info.name
        end
        if type(name) ~= "string" or name == "" then name = "Group member" end
        name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[%c|]", "")
        local _, class = B.call(B.member(api, "Ability"), "GetUnitClassName", token)
        if type(class) ~= "string" or class == "" then class = nil end
        return name, class, info.isPlayerChar
    end

    -- Never infer friendship from a missing relationship or from Bloodlust.
    function b.friendlyTarget()
        local ok, relation = B.call(unit, "GetCombatRelationshipStr", "target")
        if ok and relation == "friendly" then return true end
        if ok and (relation == "hostile" or relation == "neutral") then return false end
        local available, friend = B.call(unit, "UnitIsFriend", "target")
        return available and friend == true
    end

    function b.bloodlust(token)
        local ok, active = B.call(unit, "UnitIsForceAttack", token)
        if ok and type(active) == "boolean" then return active end
    end

    function b.position(token)
        local ok, x, y, z = B.call(unit, "GetUnitScreenPosition", token)
        if not ok or not B.number(x) or not B.number(y) or (B.number(z) and z < 0) then return end
        local good, nx, ny, nz = B.call(unit, "GetUnitScreenNameTagOffset", token)
        if good and B.number(nx) and B.number(ny) and not (B.number(nz) and nz < 0)
            and math.abs(nx - x) < 160 and math.abs(ny - y) < 220 then
            x, y = nx, ny
        end
        return x, y
    end

    function b.target(token, id)
        if token ~= "player" and not (type(token) == "string" and token:match("^team%d+$")) then return false end
        if b.id(token) ~= id or b.offline(token) or b.id(token) ~= id then return false end
        local ok, result = B.call(unit, "TargetUnit", token)
        return ok and result ~= false
    end

    function b.cancelFeedback()
        pendingFeedback, newestFeedback = nil, nil
    end

    function b.queueFeedback(token, id, name, origin)
        b.cancelFeedback()
        if not B.idValid(id) or type(name) ~= "string" or #name == 0 or #name > 128
            or name:find("[%c|]") or name:match("^%s*$") then return false end
        local ticket = {token=token, id=id, name=name, origin=origin or b.id("target"), deadline=b.now()+1000}
        pendingFeedback, newestFeedback = ticket, ticket
        return true
    end

    -- The native target frame can retain the previous actor's name and style.
    -- Refresh presentation once the requested target is confirmed; never resend selection.
    function b.tickFeedback()
        local ticket = pendingFeedback
        if not ticket then return false end
        local function current()
            return newestFeedback == ticket and b.id(ticket.token) == ticket.id
                and not b.offline(ticket.token) and newestFeedback == ticket
        end
        local function identityMatches()
            if not current() or b.id("target") ~= ticket.id then return false end
            local ok, name = B.call(unit, "UnitName", "target")
            return ok and name == ticket.name and current() and b.id("target") == ticket.id
                and newestFeedback == ticket
        end
        if not current() or b.now() >= ticket.deadline then
            if pendingFeedback == ticket then pendingFeedback = nil end
            return false
        end
        local selected = b.id("target")
        if selected and selected ~= ticket.id and selected ~= ticket.origin then
            if pendingFeedback == ticket then pendingFeedback = nil end
            return false
        end
        if not identityMatches() then return false end
        pendingFeedback = nil
        local content = B.member(UIC, "TARGET_UNITFRAME")
        if content == nil then return false end
        local ok, frame = B.call(ADDON, "GetContent", content)
        if not ok or not frame or B.member(frame, "target") ~= "target" then return false end
        local label, update = B.member(frame, "name"), B.member(frame, "UpdateName")
        if type(update) ~= "function" then return false end
        local function sameFrame()
            local read, latest = B.call(ADDON, "GetContent", content)
            return read and latest == frame and B.member(frame, "target") == "target"
                and B.member(frame, "name") == label and B.member(frame, "UpdateName") == update
                and identityMatches()
        end
        local read, text = B.call(label, "GetText")
        if not read or type(text) ~= "string" or not sameFrame() then return false end
        if text == ticket.name then return true end
        for _, key in ipairs({"ChangedTarget", "UpdateLevel"}) do
            local callback = B.member(frame, key)
            if type(callback) == "function" then
                if not sameFrame() or B.member(frame, key) ~= callback then return false end
                pcall(callback, frame)
                if not sameFrame() then return false end
            end
        end
        if not sameFrame() then return false end
        local refreshed, result = pcall(update, frame)
        if not refreshed or result == false or not sameFrame() then return false end
        local verified, name = B.call(label, "GetText")
        return verified and name == ticket.name and identityMatches()
    end

    local nativeMenus = {"OPTION_FRAME", "SYSTEM_CONFIG_FRAME", "BAG", "ENCHANT_WINDOW"}
    function b.nativeMenuOpen()
        for _, key in ipairs(nativeMenus) do
            local content = B.member(UIC, key)
            if content ~= nil then
                local ok, window = B.call(ADDON, "GetContent", content)
                if ok and window then
                    local read, shown = B.call(window, "IsVisible")
                    if read and shown == true then return true end
                end
            end
        end
        return false
    end
    return b
end

return B
