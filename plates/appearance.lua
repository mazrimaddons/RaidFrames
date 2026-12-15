-- Shared colour definitions for world bars and the settings preview.
local Appearance = {}
local rgbCache = {}

function Appearance.hex(value)
    if type(value) ~= "string" or #value > 16 then return end
    local cleaned = value:match("^%s*(.-)%s*$")
    if cleaned:sub(1,1) == "#" then cleaned = cleaned:sub(2) end
    if #cleaned ~= 6 or not cleaned:match("^%x%x%x%x%x%x$") then return end
    return "#" .. string.upper(cleaned)
end

function Appearance.rgb(value)
    if type(value) == "string" and rgbCache[value] then return rgbCache[value] end
    local normalized = Appearance.hex(value)
    if not normalized then return end
    if not rgbCache[normalized] then
        rgbCache[normalized] = {tonumber(normalized:sub(2,3),16)/255,
            tonumber(normalized:sub(4,5),16)/255,tonumber(normalized:sub(6,7),16)/255}
    end
    return rgbCache[normalized]
end

Appearance.originalOrder = {"yellow", "green", "blue", "purple", "red", "orange"}
Appearance.originalColors = {
    yellow=Appearance.rgb("#A09242"), green=Appearance.rgb("#488420"),
    blue=Appearance.rgb("#328093"), purple=Appearance.rgb("#614886"),
    red=Appearance.rgb("#A02C2C"), orange=Appearance.rgb("#A05522"),
}
Appearance.classColors = {
    cleric={0.44,0.82,0.60}, templar={0.82,0.75,0.45}, confessor={0.73,0.61,0.87},
    argent={0.88,0.75,0.47}, darkrunner={0.87,0.43,0.37}, abolisher={0.77,0.58,0.40},
    primeval={0.40,0.73,0.54}, ebonsong={0.70,0.55,0.85}, spellsinger={0.38,0.68,0.89},
    daggerspell={0.57,0.55,0.88}, revenant={0.45,0.72,0.79}, skullknight={0.61,0.64,0.76},
}

-- English class catalogue from Mazrim Raid Frames. Keep the original hand-picked colours.
Appearance.classes={}
Appearance.classNames={}
function Appearance.classKey(name)
    if type(name)~="string" or #name>64 then return end
    local clean=name:lower():match("^%s*(.-)%s*$"):gsub("%s+","_")
    if Appearance.classNames[clean] then return clean end
end
for _,group in ipairs({
    {"#71C998", "Assassin|Athame|Caretaker|Cleric|Confessor|Death Warden|Doombringer|Edgewalker|Hierophant|Justicar|Necromancer|Shadowbane|Soothsayer|Sorrowsong|Templar"},
    {"#98A5D0", "Dark Aegis|Defiler|Dreadnaught|Dreambreaker|Eidolon|Enchantrix|Exorcist|Nightbearer|Nightblade|Nightcloak|Nightwitch|Nocturne|Phantasm|Planeshifter|Poxbane|Shadowknight|Shroudmaster|Skullknight|Tomb Warden|Tombcaller"},
    {"#DA8062", "Abolisher|Argent|Blackguard|Blade Dancer|Blighter|Bloodreaver|Bloodthrall|Darkrunner|Dawncaller|Dervish|Dirgeweaver|Doomlord|Executioner|Herald|Hex Warden|Hexblade|Hordebreaker|Inquisitor|Lorebreaker|Paladin|Shadowblade"},
    {"#64B1B8", "Arcane Hunter|Archon|Astral Ranger|Bastion|Blood Arrow|Bloodskald|Bonestalker|Dreadbow|Dreadhunter|Dreadstone|Druid|Ebonsong|Gravesinger|Hex Ranger|Honorguard|Howler|Liberator|Oracle|Outrider|Primeval|Ranger|Shadehunter|Shadestriker|Soulbow|Soulsong|Stone Arrow|Trickster|Warpriest"},
    {"#B799D9", "Animist|Arcanist|Battlemage|Boneweaver|Cabalist|Crusader|Cultist|Daggerspell|Demonologist|Earthsinger|Enforcer|Enigmatist|Evoker|Farslayer|Fiendhunter|Fleshshaper|Gypsy|Harbinger|Hellweaver|Infiltrator|Lamentor|Naturalist|Ravager|Reaper|Requiem|Revenant|Scion|Shaman|Spellbow|Spellsinger|Spellsong|Spellsword|Stormcaster|Stormchaser|Swiftstone|Thaumaturge"},
}) do
    for name in group[2]:gmatch("[^|]+") do
        local key=name:lower():gsub(" ","_")
        Appearance.classes[#Appearance.classes+1]=name
        Appearance.classNames[key]=name
        Appearance.classColors[key]=Appearance.classColors[key] or Appearance.rgb(group[1])
    end
end
table.sort(Appearance.classes)
function Appearance.classDefaults(p)
    for _,name in ipairs(Appearance.classes) do
        local key=Appearance.classKey(name)
        local c=Appearance.classColors[key]
        p["class_"..key]=string.format("#%02X%02X%02X",math.floor(c[1]*255+.5),
            math.floor(c[2]*255+.5),math.floor(c[3]*255+.5))
    end
    return p
end

local common = {text={1,1,1},highlight={1,.86,.51},mana={0.29,0.53,0.92},
    missing={0.07,0.095,0.075},dead={0.33,0.38,0.41}}
local legacy = {ally={0.22,0.72,0.79},healthy={0.26,0.62,0.38},
    injured={0.94,0.62,0.22},critical={0.91,0.28,0.27}}
local relationColours = {self="yellow",party="blue",raid="green",friendly="green"}
local customDefaults = {self="#A09242",party="#328093",raid="#488420",friendly="#488420"}
local lastCustomKey, lastCustom

function Appearance.colors(preferences)
    local p = preferences or {}
    if p.palette ~= "custom" then return common end
    local key = tostring(p.custom_text) .. ":" .. tostring(p.custom_highlight) .. ":"
        .. tostring(p.custom_mana) .. ":" .. tostring(p.custom_missing) .. ":" .. tostring(p.custom_dead)
    if lastCustomKey ~= key then
        lastCustom = {text=Appearance.rgb(p.custom_text) or common.text,
            highlight=Appearance.rgb(p.custom_highlight) or common.highlight,
            mana=Appearance.rgb(p.custom_mana) or common.mana,
            missing=Appearance.rgb(p.custom_missing) or common.missing,
            dead=Appearance.rgb(p.custom_dead) or common.dead}
        lastCustomKey = key
    end
    return lastCustom
end

function Appearance.color(preferences, row, amount)
    local p, member = preferences or {}, row or {}
    if member.dead then return Appearance.colors(p).dead end
    if member.bloodlust and p.show_bloodlust~=false then
        return Appearance.rgb(p.custom_bloodlust) or Appearance.originalColors.purple
    end
    local relationship = member.relationship or "friendly"
    if p.palette == "original" then
        if p.original_colour ~= "auto" and Appearance.originalColors[p.original_colour] then
            return Appearance.originalColors[p.original_colour]
        end
        return Appearance.originalColors[relationColours[relationship] or "green"]
    elseif p.palette == "custom" then
        if p.custom_mode == "relationship" then
            local role = customDefaults[relationship] and relationship or "friendly"
            return Appearance.rgb(p["custom_" .. role]) or Appearance.rgb(customDefaults[role])
        end
        return Appearance.rgb(p.custom_colour) or Appearance.originalColors.blue
    elseif p.palette == "ally" then
        return legacy.ally
    elseif p.palette == "class" then
        local class = Appearance.classKey(member.class) or ""
        return Appearance.rgb(p["class_"..class]) or Appearance.classColors[class] or legacy.ally
    end
    if amount and amount <= .25 then return legacy.critical end
    if amount and amount <= .60 then return legacy.injured end
    return legacy.healthy
end

return Appearance
