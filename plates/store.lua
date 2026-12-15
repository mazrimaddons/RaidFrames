local Store = {}
local Appearance = require("Mazrim_Raid_Frames/plates/appearance")
local paths = {"Mazrim_Raid_Frames/.data/plates_settings_a.lua", "Mazrim_Raid_Frames/.data/plates_settings_b.lua"}
local bounds = {
    width = {76,500}, height = {6,500}, offset = {-120,80}, font_size = {9,18},
    opacity = {30,100}, range = {10,120}, launcher_x = {0,10000}, launcher_y = {0,10000},
}
local enums = {
    palette = {health=true, ally=true, class=true, original=true, custom=true},
    original_colour = {auto=true, yellow=true, green=true, blue=true, purple=true, red=true, orange=true},
    custom_mode = {fixed=true, relationship=true},
    modifier = {none=true, shift=true, control=true, alt=true},
    hover_delay = {[0]=true, [50]=true, [100]=true, [200]=true},
    hover_shortcut = {hotbar=true, none=true, raid_status=true, ctrl_shift=true, shift_alt=true, ctrl_shift_alt=true},
}

function Store.defaults()
    return Appearance.classDefaults({enabled=false, width=76, height=20, offset=0, font_size=12, opacity=100, range=120,
        palette="original", names=true, health_text=true, mana=false, distance=false,
        show_team=true, show_self=false, show_target=true, hide_full=false, show_dead=false, show_bloodlust=true,
        hover=false, modifier="none", hover_delay=0, hover_shortcut="none", hover_slot=0, hover_key="", click=true, launcher_x=22, launcher_y=165,
        native_cover=true, quiet_full=false, right_toggle=false, focus_health=true,
        original_colour="auto", custom_mode="fixed", custom_colour="#328093",
        custom_self="#A09242", custom_party="#328093", custom_raid="#488420",
        custom_friendly="#488420", custom_bloodlust="#614886", custom_text="#F2F7F5",
        custom_highlight="#F5C263", custom_mana="#4A87EB", custom_missing="#121813",
        custom_dead="#546163"})
end

function Store.clean(values)
    local result = Store.defaults()
    if type(values) ~= "table" then return result end
    for key, default in pairs(result) do
        local value = values[key]
        if bounds[key] then
            if type(value) == "number" and value == value then
                result[key] = math.floor(math.max(bounds[key][1], math.min(bounds[key][2], value)))
            end
        elseif enums[key] then
            if enums[key][value] then result[key] = value end
        elseif type(default) == "string" and key~="hover_key" then
            local color = Appearance.hex(value)
            if color then result[key] = color end
        elseif type(default) == "boolean" and type(value) == "boolean" then result[key] = value end
    end
    if result.hover_shortcut=="hotbar" then
        local slot,key=values.hover_slot,values.hover_key
        if type(slot)=="number" and slot>=1 and slot<=72 and slot%1==0
            and type(key)=="string" and #key<=32 and key:find("%S") and not key:find("%c") then
            result.hover_slot,result.hover_key=slot,key
        else result.hover_shortcut="none" end
    end
    -- Only the oldest saves used -22 as their default offset. A later
    -- profile can deliberately use the same offset with either old style.
    if values.style == nil and values.native_cover == nil and values.offset == -22 then
        result.offset = 0
    end
    return result
end

local function valid(record)
    return type(record) == "table" and record.version == 1 and type(record.revision) == "number"
        and record.revision >= 1 and record.revision < 1000000000 and record.revision % 1 == 0
        and type(record.values) == "table"
end

local function file(api, method, ...)
    local ok, result = pcall(function(...) return api.File[method](api.File, ...) end, ...)
    return ok and result ~= false, result
end

function Store.open(api)
    local function read()
        local latest, slot, future
        local readable = {}
        for index, path in ipairs(paths) do
            local ok, record = file(api, "Read", path)
            readable[index] = ok
            if ok and type(record) == "table" then
                if type(record.version) == "number" and record.version > 1 then future = true end
                if valid(record) and (not latest or record.revision > latest.revision) then
                    latest, slot = record, index
                end
            end
        end
        return latest, slot, future, readable
    end
    local record, _, newer = read()
    local store = {data = Store.clean(record and record.values), defaults = Store.defaults}
    if newer then store.status = "Saved settings are from a newer version." end

    function store.save()
        local previous, slot, future, readable = read()
        if future then store.status = "Saved settings are from a newer version."; return false end
        local revision = previous and previous.revision + 1 or 1
        if revision >= 1000000000 then store.status = "Settings revision limit reached."; return false end
        local destination = slot == 1 and 2 or 1
        if not readable[1] or not readable[2] then
            store.status = "Could not read saved settings. Changes last until reload."
            return false
        end
        local values = Store.clean(store.data)
        local saved = {version=1, revision=revision, values=values}
        local wrote = file(api, "Write", paths[destination], saved)
        local ok, confirmed = file(api, "Read", paths[destination])
        local equal = wrote and ok and valid(confirmed) and confirmed.revision == revision
        if equal then
            for key, value in pairs(values) do
                if confirmed.values[key] ~= value then equal = false; break end
            end
        end
        if not equal then store.status = "Could not save. Changes last until reload."; return false end
        store.data, store.status = values, nil
        return true
    end

    function store.reset()
        store.data = Store.defaults()
        return store.save()
    end
    return store
end

return Store
