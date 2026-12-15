local Model = {}

function Model.new(b, store)
    local m = {members={}, hovered=nil, targetRequests=0, status=""}
    local cache, cacheCount = {}, 0
    local flags, samples = {}, 0
    local hover, previousX, previousY
    local numbered,checkNumbers,hasNumbers={},0,false
    local hiddenNumbers={}

    local function idText(id)
        if type(id) == "number" then return string.format("%.0f", id) end
        return id
    end
    local function key(id)
        return type(id) .. ":" .. idText(id)
    end
    function m.marksChanged()
        checkNumbers=0
    end
    local function readNumbers()
        if samples<checkNumbers then return end
        checkNumbers=samples+5
        numbered,hasNumbers={},false
        if not b.numberHolder then return end
        for i=1,9 do
            local holder=b.numberHolder(i)
            if holder then
                numbered[idText(holder)]=i
                hasNumbers=true
            end
        end
    end
    function m.clearFlags()
        flags={}
        numbered,checkNumbers,hasNumbers,hiddenNumbers={},0,false,{}
    end

    -- Events refer to a unit ID, not a team slot. Only accept tracked IDs.
    function m.forceAttackChanged(id, active)
        if not b.idValid(id) or type(active)~="boolean" then return false end
        for _,row in ipairs(m.members) do
            if idText(row.id)==idText(id) and b.id(row.token)==row.id then
                flags[row.id]={active=active,source="event",check=samples+3}
                return true
            end
        end
        return false
    end
    function m.refresh()
        local p, result, seen = store.data, {}, {}
        local nextFlags = {}
        samples=samples+1
        local own, target = b.id("player"), b.id("target")
        readNumbers()
        local teamIds, teamSlots, ownGroup = {}, {}, nil
        local needsRelations = (p.palette == "original" and p.original_colour == "auto")
            or (p.palette == "custom" and p.custom_mode == "relationship")
        if p.show_team or needsRelations or hasNumbers then
            for index=1,50 do
                local id = b.id("team" .. index)
                teamIds[index] = id
                if id then
                    teamSlots[key(id)] = index
                    if id == own then ownGroup = math.floor((index-1)/5)+1 end
                end
            end
        end
        local inParty = b.inParty and b.inParty() or false
        local function add(token, selectable, knownId)
            local id = knownId or b.id(token)
            if not id or seen[key(id)] or b.offline(token) then return end
            if id == own and not p.show_self then return end
            local metadata = cache[key(id)]
            local freshMetadata=false
            if not metadata or b.now() - metadata.at > 2000 then
                local name, class, isPlayer = b.metadata(token, id)
                metadata = {name=name, class=class or (metadata and metadata.class), isPlayer=isPlayer, at=b.now()}
                freshMetadata=true
            end
            -- A cached name must never keep a newly hostile target visible.
            if token=="target" and (metadata.isPlayer~=true or not b.friendlyTarget()) then return end
            local flag=flags[id]
            if p.show_bloodlust and (not flag or samples>=flag.check) then
                local active=b.bloodlust(token)
                if active~=nil then
                    flag={active=active,source="unit",check=samples+3}
                elseif flag and flag.source=="event" then
                    flag.check=samples+3
                else
                    flag={active=false,source="unknown",check=samples+3}
                end
            end
            local hp, maximum = b.health(token)
            local mp, maxMana
            if p.mana then mp, maxMana = b.mana(token) end
            if b.id(token) ~= id then return end
            if freshMetadata then
                if not cache[key(id)] then cacheCount=cacheCount+1 end
                cache[key(id)]=metadata
            end
            seen[key(id)] = true
            local teamIndex = teamSlots[key(id)]
            local relationship = "friendly"
            if teamIndex then
                relationship = ((inParty and teamIndex <= 5)
                    or (ownGroup and math.floor((teamIndex-1)/5)+1 == ownGroup)) and "party" or "raid"
            end
            if id == own then relationship = "self" end
            local purple=p.show_bloodlust and flag.active and hp~=0
            if p.show_bloodlust then
                nextFlags[id]=flag
            end
            result[#result+1] = {id=id, token=token, name=metadata.name, class=metadata.class,
                raidNumber=numbered[idText(id)],
                bloodlust=purple, hp=hp, max_hp=maximum,
                mp=mp, max_mp=maxMana, distance=b.distance(token), target=id==target,
                selectable=selectable, dead=hp==0, relationship=relationship}
        end
        if p.show_self then add("player", true) end
        if p.show_team then
            for index=1,50 do
                if teamIds[index] then add("team"..index, true, teamIds[index]) end
            end
        end
        if p.show_target then add("target", false) end
        -- Hiding a bar does not hide the game's sign. Keep just the tokens
        -- needed to protect those numbers without creating extra plates.
        hiddenNumbers={}
        if hasNumbers and #result>0 then
            local function protect(token,id)
                if id and numbered[idText(id)] and not seen[key(id)] then
                    hiddenNumbers[#hiddenNumbers+1]={token=token,id=id}
                    seen[key(id)]=true
                end
            end
            if not p.show_self then protect("player",own) end
            if not p.show_team then
                for i,id in pairs(teamIds) do protect("team"..i,id) end
            end
            if not p.show_target then protect("target",target) end
        end
        if cacheCount > 150 then cache, cacheCount = {}, 0 end
        flags=nextFlags
        m.members = result
        return result
    end

    -- The game renders numbers behind all UI widgets. Protect the glyph itself
    -- instead of drawing a second number. The 9 in the 104 x 46 reference sits
    -- about 40-80 UI pixels above the name anchor. Allow a little extra space.
    local numberPoints={}
    local halfWidth,above,below=22,84,34
    local function addPoint(n,x,y)
        n=n+1
        local point=numberPoints[n] or {}
        point.x,point.y=x,y
        numberPoints[n]=point
        return n
    end
    local function ascending(a,b) return a.y<b.y end
    local function avoidNumbers(rows,n,screenHeight)
        for i=#numberPoints,n+1,-1 do numberPoints[i]=nil end
        if n>1 then table.sort(numberPoints,ascending) end
        -- Nearest clear top above or below the intersecting numbers. Both
        -- passes are bounded by nine signs, even when a raid is stacked.
        for _,row in ipairs(rows) do
            local left,right=row.x-halfWidth,row.x+row.width+halfWidth
            local y,h=row.y,row.height
            local down=y
            for i=1,n do
                local p=numberPoints[i]
                if down+h<=p.y-above then break end
                if left<p.x and p.x<right and down<p.y-below then down=p.y-below end
            end
            if down~=y then
                local up=y
                for i=n,1,-1 do
                    local p=numberPoints[i]
                    if up>=p.y-below then break end
                    if left<p.x and p.x<right and up+h>p.y-above then up=p.y-above-h end
                end
                local fits=down+h+6<=screenHeight
                if fits and (up<0 or down-y<=y-up) then row.y=down
                elseif up>=0 then row.y=up end
            end
        end
    end

    -- The live driver can reuse the projected entries until the next roster sample.
    -- Independent callers still get immutable snapshots of earlier frames.
    function m.frame(buffer)
        local p, result = store.data, buffer or {}
        for i=#result,1,-1 do result[i]=nil end
        if not p.enabled then return result end
        local screenWidth, screenHeight = b.extent()
        local target = b.id("target")
        local pointCount=0
        for _, member in ipairs(m.members) do
            local distant = member.distance and member.distance>p.range
            local excluded = distant or (member.dead and not p.show_dead)
                or (p.hide_full and member.hp and member.hp >= member.max_hp and member.id ~= target)
            local x,y
            if not excluded or member.raidNumber then x,y=b.position(member.token) end
            if x and y and b.id(member.token)==member.id then
                if member.raidNumber then pointCount=addPoint(pointCount,x,y) end
                local top = y + p.offset - p.height
                local left = x - p.width / 2
                if not excluded and left >= 0 and top >= 0 and left+p.width <= screenWidth and top+p.height+6 <= screenHeight then
                    local row = buffer and member or {}
                    if not buffer then for k,v in pairs(member) do row[k]=v end end
                    row.x, row.y, row.width, row.height = left, top, p.width, p.height
                    row.native_x, row.native_y = x, y
                    row.target = member.id == target
                    result[#result+1] = row
                end
            end
        end
        if #result>0 then
            for _,unit in ipairs(hiddenNumbers) do
                local x,y=b.position(unit.token)
                if x and y and b.id(unit.token)==unit.id then pointCount=addPoint(pointCount,x,y) end
            end
            if pointCount>0 then avoidNumbers(result,pointCount,screenHeight) end
        end
        return result
    end

    function m.select(row,source)
        if row and row.preview then return false end
        if b.cancelFeedback then b.cancelFeedback() end
        if not store.data.enabled or not row or not row.selectable or (row.dead and not store.data.show_dead) then return false end
        if b.id(row.token) ~= row.id then return false end
        local previousTarget = b.id("target")
        if previousTarget == row.id then
            if b.queueFeedback then b.queueFeedback(row.token,row.id,row.name) end
            return true 
        end
        local distance=b.distance(row.token)
        if distance and distance > store.data.range then return false end
        m.targetRequests=m.targetRequests+1
        local requested=b.target(row.token,row.id)
        if requested and b.queueFeedback then b.queueFeedback(row.token,row.id,row.name,previousTarget) end
        m.status=requested and "Target requested" or "Member unavailable"
        return requested 
    end

    local function releaseHover()
        hover, m.hovered = nil, nil
    end

    function m.cancelHover()
        releaseHover()
        if b.cancelFeedback then b.cancelFeedback() end
    end

    function m.tickInput(dt, rows, x, y, blocked, engineRow, practice)
        local p = store.data
        local moved = b.number(x) and b.number(y) and previousX ~= nil and previousY ~= nil
            and ((x-previousX)^2+(y-previousY)^2) > 0.25
        if b.number(x) and b.number(y) then previousX,previousY=x,y else previousX,previousY=nil,nil end
        if blocked or (not practice and not p.enabled) then m.cancelHover(); return end
        -- A click may still be waiting for the client to confirm its target.
        if not p.hover or not b.number(x) or not b.number(y)
            or (b.modifier("control") and b.modifier("alt"))
            or (p.modifier ~= "none" and not b.modifier(p.modifier)) then
            releaseHover(); return
        end
        local hit
        for _, row in ipairs(rows) do
            if engineRow and engineRow.id==row.id and engineRow.token==row.token
                and x>=row.x and x<=row.x+row.width and y>=row.y and y<=row.y+row.height then
                hit=row
                break
            end
        end
        if not hit or not hit.selectable or (hit.dead and not p.show_dead) then releaseHover(); return end
        if not hover or hover.id~=hit.id or hover.token~=hit.token then
            m.hovered=nil
            hover={id=hit.id, token=hit.token, elapsed=0, intentional=moved, sent=false}
        end
        if moved then hover.intentional=true end
        if not hover.intentional then return end
        m.hovered=hit.id
        hover.elapsed=hover.elapsed+math.max(0,dt or 0)
        if hover.intentional and not hover.sent and hover.elapsed >= p.hover_delay then
            hover.sent=true
            if practice then
                if hit.practice and hit.preview then return hit end
            elseif not hit.preview then m.select(hit,"hover") end
        end
    end
    return m
end

return Model
