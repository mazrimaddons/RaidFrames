-- Mirror the numbered eyes in Raid Info. Membership is deliberately irrelevant.
local Visibility = {contract=1}
local PARTY_COUNT = 10

local function member(object, key)
  if type(object)~="table" and type(object)~="userdata" then return nil end
  local ok, value = pcall(function() return object[key] end)
  if ok then return value end
end

local function call(object, key, ...)
  local fn = member(object, key)
  if type(fn)=="function" then return pcall(fn, object, ...) end
  return false
end

local function validParty(party)
  return type(party)=="number" and party>=1 and party<=PARTY_COUNT and party%1==0
end

function Visibility.new(addon, managerId, alive)
  local hidden, closed = {}, false
  local observer = {contract=1}

  local function current()
    return not closed and alive()
  end

  local function update(party, visible)
    local nextHidden = not visible or nil
    if hidden[party]==nextHidden then return false end
    hidden[party]=nextHidden
    return true
  end

  function observer.isHidden(party)
    return not closed and hidden[party]==true
  end

  function observer.onToggle(party, visible)
    if not validParty(party) or type(visible)~="boolean" or not current() then return false end
    return update(party, visible)
  end

  function observer.readEyes()
    if managerId==nil or not current() then return false end
    local ok, manager = call(addon, "GetContent", managerId)
    if not ok or not current() then return false end
    local parties = member(manager, "party")
    local observed = {}
    for party=1,PARTY_COUNT do
      local eye = member(member(parties, party), "visiblePartyBtn")
      local read, checked = call(eye, "GetChecked")
      if read and type(checked)=="boolean" then observed[party]=checked end
    end
    if not current() then return false end
    local changed = false
    -- A missing checkbox during loading does not clear state already observed.
    for party,checked in pairs(observed) do
      if update(party, checked) then changed=true end
    end
    return changed
  end

  function observer.close()
    closed = true
    hidden = {}
  end

  return observer
end

return Visibility
