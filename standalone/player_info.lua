-- Read-only roster information shared by the main and Priority grids.
local B=require("Mazrim_Raid_Frames/standalone/bridge")
local M={}
local function key(id)
  if not B.id(id) or id=="0" then return nil end
  if type(id)=="number" then return string.format("%.0f",id) end
  return id
end
local function canFight(r)
  return r.health and r.health.known==true and r.health.current>0
    and not (r.rangeKnown==true and r.outOfRange==true)
end
function M.new(api)
  local members,combat,marks={},{},{}
  local distributor,lastRead,lootName
  local pending,pendingCount={},0
  local function discard(id)
    if pending[id] then pending[id]=nil;pendingCount=pendingCount-1 end
  end
  local info={}
  function info.reset()
    members,combat,marks={},{},{}
    pending,pendingCount={},0
    distributor,lastRead,lootName=nil,nil,nil
  end
  function info.changed()
    lastRead=nil
  end
  function info.combat(a,b)
    if type(b)=="boolean" then a,b=b,a end
    if type(a)~="boolean" then return end
    local id=key(b)
    if not id then return end
    discard(id)
    local r=members[id]
    -- Joining a raid can deliver combat before the first populated roster.
    -- Wait briefly for this exact ID only. An exit always cancels the entry.
    if a and r~=false and (not r or not r.health or not r.health.known) and pendingCount<64 then
      local now=B.now(api)
      if now then pending[id]=now;pendingCount=pendingCount+1 end
    end
    if not r then return end
    combat[id]=a and canFight(r) and true or nil
  end
  function info.refresh(data,now)
    if not data or data.source~="raid" or type(data.rows)~="table" then info.reset();return end
    local current={}
    local rows=data.coverage=="ROSTER_UNAVAILABLE" and {} or data.rows
    for _,r in ipairs(rows) do
      local id=key(r.identity)
      if id and r.kind=="raid" then
        if current[id]~=nil or (r.offlineKnown and r.offline) then current[id]=false
        else current[id]=r end
      end
    end
    for id in pairs(combat) do
      if not current[id] or not canFight(current[id]) then
        combat[id]=nil
      end
    end
    members=current
    for id,at in pairs(pending) do
      local r=current[id]
      if now<at or now-at>1500 or r==false or (r and r.outOfRange==true) then
        discard(id)
      elseif r and r.health and r.health.known then
        discard(id)
        if canFight(r) then
          combat[id]=true
        end
      end
    end
    if #rows==0 then distributor,lastRead,lootName=nil,nil,nil;marks={};return end
    -- Reconcile missed mark/loot events once a second, never per cell.
    if not lastRead or now<lastRead or now-lastRead>=1000 then
      lastRead=now
      marks={}
      local unit=B.member(api,"Unit")
      for index=1,12 do
        local ok,id=B.call(unit,"GetOverHeadMarkerUnitId",index)
        id=ok and key(id)
        if id then
          if marks[id]==nil then marks[id]=index else marks[id]=false end
        end
      end
      local ok,name=B.call(B.member(api,"Team"),"GetTeamDistributorName")
      lootName=ok and type(name)=="string" and name~="" and name or nil
    end
    distributor=nil
    if lootName then
      for id,r in pairs(members) do
        if r and r.nameKnown and r.name==lootName then
          if distributor then distributor=nil;break end
          distributor=id
        end
      end
    end
  end
  function info.apply(state,row)
    local id=key(row.identity)
    if state.preview or not members[id] or members[id].identity~=row.identity then return end
    state.combat=combat[id]==true
    state.mark=marks[id] or nil
    state.loot=id==distributor
  end
  return info
end
return M
