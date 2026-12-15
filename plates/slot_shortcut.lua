-- An enabled off-screen copy of a normal action slot receives one mouse
-- down/up pair from the game's shortcut. Never modify the original slot.
local Slot={}
local kind=type(ISLOT_ACTION)=="number" and ISLOT_ACTION or 254

function Slot.new(api,bridge,parent,options)
    local s={}
    local current,serial,closed=nil,0,false
    local retired={}
    local function ok(w,method,...)
        local called,result=bridge.call(w,method,...)
        return called and result~=false
    end
    local function free(r)
        local w=r.widget
        ok(w,"Show",false)
        ok(w,"ReleaseHandler","OnMouseDown");ok(w,"ReleaseHandler","OnMouseUp")
        if r.attached then ok(w,"ReleaseSlot");r.attached=false end
        if not ok(api.Interface,"Free",w) then retired[#retired+1]=w end
    end
    local function clear()
        local old=current
        current=nil
        if old then free(old) end
    end
    local function create()
        serial=serial+1
        local made,w=bridge.call(api.Interface,"CreateWidget","slot","mazrim_rf_plates_slot_"..serial,parent)
        if not made or not w then return end
        local r={widget=w}
        if not ok(w,"Show",false) or not ok(w,"Enable",false)
            or type(bridge.member(w,"ReleaseSlot"))~="function" then free(r);return end
        return r
    end
    local function read(r)
        local success,key=bridge.call(r.widget,"GetHotKey",kind,r.index)
        if not success or type(key)~="string" or #key>32 or not key:find("%S") or key:find("%c") then return end
        local checked,v=bridge.call(r.widget,"GetBindedType")
        if checked and (v==nil or v=="" or v=="none" or v=="empty") then return key end
    end
    local function attach(r,i)
        r.index=i
        r.attached=ok(r.widget,"EstablishSlot",kind,i)
        if r.attached then return read(r) end
    end
    -- Scan on explicit request only. A second, disabled copy never receives input.
    function s.list()
        local rows={}
        if closed then return rows end
        local r=create()
        if not r then return rows end
        for i=1,72 do
            local key=attach(r,i)
            if not r.attached then break end
            if key then rows[#rows+1]={index=i,key=key} end
            if not ok(r.widget,"ReleaseSlot") then break end
            r.attached=false
        end
        free(r)
        return rows
    end
    local function valid(r)
        if not r or not r.active or read(r)~=r.key then return false end
        local got,x,y=bridge.call(r.widget,"GetOffset")
        return got and bridge.number(x) and bridge.number(y) and x<=-64 and y<=-64
    end
    function s.ready() return valid(current) end
    function s.sync(index,key)
        if closed then return false end
        if not index then clear();return true end
        if type(index)~="number" or index<1 or index>72 or index%1~=0
            or type(key)~="string" or key=="" then return false end
        if current and current.index==index and current.key==key and valid(current) then return true end
        local r=create()
        if not r then return false end
        local w=r.widget
        r.key=key
        local function down()
            if closed or current~=r or r.held then return end
            r.held=true
            if not valid(r) or options.blocked() then return end
            options.toggle()
        end
        local function up() r.held=false end
        if attach(r,index)~=key or not ok(w,"Enable",true) or not ok(w,"Clickable",false)
            or not ok(w,"SetExtent",36,36) or not ok(w,"AddAnchor","TOPLEFT","UIParent",-160,-160)
            or not ok(w,"SetHandler","OnMouseDown",down) or not ok(w,"SetHandler","OnMouseUp",up)
            or not ok(w,"Show",true) then free(r);return false end
        r.active=true
        if not valid(r) then free(r);return false end
        clear()
        current=r
        return true
    end
    function s.dispose()
        closed=true
        clear()
        for i=#retired,1,-1 do
            if ok(api.Interface,"Free",retired[i]) then table.remove(retired,i) end
        end
        return #retired==0
    end
    return s
end
return Slot
