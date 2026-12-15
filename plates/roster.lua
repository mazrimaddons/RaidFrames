local A=require("Mazrim_Raid_Frames/plates/appearance")
local Roster={}
local path="Mazrim_Raid_Frames/.data/plates_class_counts.lua"

function Roster.new(api,b)
    local r={current={},counts={},revision=0,order={},total=0}
    local ok,data=b.call(api.File,"Read",path)
    local writable=ok and (data==nil or type(data)=="table" and data.version==1)
    if ok and type(data)=="table" and data.version==1 and type(data.counts)=="table" then
        for k,v in pairs(data.counts) do
            if A.classNames[k] and b.number(v) and v>0 and v<1e9 then r.counts[k]=math.floor(v) end
        end
    end
    local seen,prior,empty,dirty,elapsed,saveTime={},{},0,false,0,0
    function r.flush()
        if not dirty or not writable then return end
        local wrote,res=b.call(api.File,"Write",path,{version=1,counts=r.counts})
        if wrote and res~=false then dirty=false end
    end
    local function sort()
        local list={}
        for i,name in ipairs(A.classes) do list[i]=A.classKey(name) end
        table.sort(list,function(a,c)
            local x,y=r.current[a] or 0,r.current[c] or 0
            if x~=y then return x>y end
            x,y=r.counts[a] or 0,r.counts[c] or 0
            if x~=y then return x>y end
            return A.classNames[a]<A.classNames[c]
        end)
        r.order=list;r.revision=r.revision+1
    end
    sort()
    function r.scan()
        elapsed=0
        local active,members,unique,overlap,any={},{},0,false,false
        local player=b.id("player")
        for i=1,50 do
            local token="team"..i
            local id=b.id(token)
            if id and not members[id] and not b.offline(token) then
                local _,name=b.call(api.Ability,"GetUnitClassName",token)
                local key=A.classKey(name)
                if id==b.id(token) then
                    members[id]=key or prior[id] or true
                    if id~=player then
                        any=true
                        if prior[id] then overlap=true end
                    end
                end
            end
        end
        -- Count each member/class once in an observed group, independent of slots,
        -- projections and time spent together. No names or IDs are written to disk.
        if not any then
            empty=empty+1
            if empty>=2 then prior={};seen={} end
        else
            if not overlap then seen={} end
            empty=0;prior=members
            for id,key in pairs(members) do
                if type(key)=="string" then
                    if not active[key] then unique=unique+1 end
                    active[key]=(active[key] or 0)+1
                    local history=seen[id] or {}
                    if not history[key] then
                        history[key]=true;seen[id]=history
                        r.counts[key]=(r.counts[key] or 0)+1
                        dirty=true
                    end
                end
            end
        end
        local changed=unique~=r.total
        for k,v in pairs(active) do if r.current[k]~=v then changed=true;break end end
        if changed then r.current=active;r.total=unique;sort() end
        if dirty and (not any or saveTime>=10000) then r.flush();saveTime=0 end
    end
    function r.tick(dt,active)
        elapsed=elapsed+dt;saveTime=saveTime+dt
        if elapsed>=(active and 2500 or 6000) then r.scan() end
    end
    return r
end
return Roster
