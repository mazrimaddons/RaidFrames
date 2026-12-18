local Model = {}

-- The tag's radial distance is measured at the unit's base. At close zoom
-- even a centred tag can be much nearer to the camera. Convert a projected
-- world point to forward depth using the measured 1440p focal length.
local function forwardDepth(width,height,focal,px,py,pz)
    if type(px)~="number" or type(py)~="number" or type(pz)~="number"
        or not (px>0 and px<width and py>0 and py<height and pz>0 and pz<math.huge) then return end
    local dx,dy=px-width/2,py-height/2
    return pz/math.sqrt(1+(dx*dx+dy*dy)/(focal*focal))
end

local function lift(focal,depth)
    if depth>0 and depth<math.huge then return .05*focal/math.max(.70,depth) end
end

-- Along the unit's vertical line, (screen X - centre X) * depth is constant.
function Model.projectedRise(x,width,height,px,py,pz)
    local focal=height*(778.89/1440)
    local d=forwardDepth(width,height,focal,px,py,pz)
    if d and x~=width/2 then return lift(focal,d*(px-width/2)/(x-width/2)) end
end

-- Near the vertical centre line the X ratio is unstable. Intersect the
-- tag's viewing ray with the line through two points in camera Y/depth.
function Model.verticalRise(x,y,width,height,span,px,py,pz,qx,qy,qz)
    local focal=height*(778.89/1440)
    local d0=forwardDepth(width,height,focal,px,py,pz)
    if not d0 or math.abs(px-x)>.05*width then return end
    local d1=forwardDepth(width,height,focal,qx,qy,qz)
    if d1 then
        local y0,y1=(py-height/2)*d0/focal,(qy-height/2)*d1/focal
        local dd,dy=d1-d0,y1-y0
        local denom=(y-height/2)*dd/focal-dy
        -- The client can clamp an offscreen projection to a valid-looking
        -- pixel. Reject it if the reconstructed spacing is no longer right.
        if math.abs(dd*dd+dy*dy-span*span)<.04*span*span and math.abs(denom)>.02*span then
            return lift(focal,(y0*d1-y1*d0)/denom)
        end
    end
    -- A single point is useful here only when it nearly coincides with the tag.
    if math.abs(py-y)<.08*height then return lift(focal,d0) end
end

local function smooth(t)
    if t<=0 then return 0 end
    if t>=1 then return 1 end
    return t*t*(3-2*t)
end

-- The native 64 x 75 tiles draw at 48 x 54. The number's centre is
-- 22 units from the top because the last part of the tile is the pointer.
function Model.putSign(signs,n,index,id,x,centre,distance)
    local sign=signs[n] or {}
    sign.index,sign.id,sign.distance=index,id,distance
    sign.x,sign.y=x-24,centre-22
    signs[n]=sign
end

function Model.new(b, store)
    local m = {members={}, hovered=nil, targetRequests=0, status=""}
    local cache, cacheCount = {}, 0
    local flags, samples = {}, 0
    local hover, previousX, previousY
    local numbered,checkNumbers={},0
    local hiddenOwners={}
    local hasNumbers=false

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
        for i=1,12 do
            local holder=b.numberHolder(i)
            if holder then
                numbered[idText(holder)]=i
                hasNumbers=true
            end
        end
    end
    function m.clearFlags()
        flags={}
        numbered,checkNumbers,hasNumbers,hiddenOwners={},0,false,{}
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
        if p.show_team or needsRelations or (p.marks_above and hasNumbers) then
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
        -- Self and team plates can be switched off independently. Their
        -- native marks can still be behind a different player's health bar.
        hiddenOwners={}
        if p.marks_above and hasNumbers then
            local function hidden(token,id)
                if not id or seen[key(id)] then return end
                local index=numbered[idText(id)]
                if not index or b.offline(token) then return end
                seen[key(id)]=true
                hiddenOwners[#hiddenOwners+1]={token=token,id=id,raidNumber=index,
                    distance=id==own and 0 or b.distance(token)}
            end
            hidden("player",own)
            for index=1,50 do
                if teamIds[index] then hidden("team"..index,teamIds[index]) end
            end
            -- A marked target can be outside the group or have its own bar hidden.
            -- Its sign can still be covered by a teammate's bar.
            hidden("target",target)
        end
        if cacheCount > 150 then cache, cacheCount = {}, 0 end
        flags=nextFlags
        m.members = result
        return result
    end

    -- Keep the calibrated fit for distant units and clients without world
    -- projection. Blend in the correction at either side and at close zoom.
    local function anchors(token,x,y,depth,width,screenHeight,height)
        if not depth then return y-height,y-59 end
        local factor=(screenHeight/1440)/math.max(depth,1.7)
        local nameCentre=y-15-43*factor
        local signCentre=y-56-130*factor
        if b.worldProjection and depth>0 and depth<10 and x>0 and x<width and y>0 and y<screenHeight then
            local side=math.abs(x-width/2)/width
            -- Follow the measured projection through 4.5 m for all bars.
            -- Keep the same 6 m cutoff so distant plates need no extra reads.
            local blend=1.5
            local weight=math.max(smooth((6-depth)/blend),smooth((side-.15)/.18)*smooth((10-depth)/4))
            if weight>0 then
                -- Measured tags sat .47 to .59 m below UnitWorldPosition.
                -- Start near the tag and take the second sample towards screen centre.
                local rise
                if side<.02 then
                    local second=y<screenHeight/2 and -1.05 or -.05
                    rise=Model.verticalRise(x,y,width,screenHeight,.5,b.worldProjection(token,-.55,second))
                else
                    rise=Model.projectedRise(x,width,screenHeight,b.worldProjection(token,-.55))
                end
                if rise then
                    nameCentre=nameCentre+weight*(y-15-rise-nameCentre)
                    signCentre=signCentre+weight*(y-56.7-3*rise-signCentre)
                end
            end
        end
        return nameCentre-height/2,signCentre
    end
    -- The native-only mode retains the old clearance for the owner alone.
    local function leaveRoom(row,centre,screenHeight)
        local top,bottom=centre-25,centre+25
        -- Allow the owner's number to overlap near the bottom edge instead
        -- of jumping an entire bar above the number.
        if row.y<bottom and row.y+row.height>top and bottom+row.height+6<=screenHeight then
            row.y=bottom
        end
    end

    -- The live driver can reuse the projected entries until the next roster sample.
    -- Independent callers still get immutable snapshots of earlier frames.
    function m.frame(buffer,scale)
        local p, result = store.data, buffer or {}
        for i=#result,1,-1 do result[i]=nil end
        local signs,signCount=result.signs or {},0
        result.signs=signs
        if not p.enabled then
            for i=#signs,1,-1 do signs[i]=nil end
            return result
        end
        local screenWidth, screenHeight = b.extent()
        -- Screen extents are device pixels. Unit positions are already scaled.
        scale=scale or b.scale()
        screenWidth,screenHeight=screenWidth/scale,screenHeight/scale
        local target = b.id("target")
        local count=#m.members
        for i=1,count+#hiddenOwners do
            local member=m.members[i] or hiddenOwners[i-count]
            local distant = member.distance and member.distance>p.range
            local excluded = i>count or (member.dead and not p.show_dead)
                or (p.hide_full and member.hp and member.hp >= member.max_hp and member.id ~= target)
            local mark=p.marks_above and member.raidNumber
            local x,y,depth
            if not distant and (not excluded or mark) then x,y,depth=b.position(member.token) end
            if x and y and b.id(member.token)==member.id then
                local top,signCentre=anchors(member.token,x,y,depth,screenWidth,screenHeight,p.height)
                if mark and x+24>0 and x-24<screenWidth and signCentre+32>0 and signCentre-22<screenHeight then
                    signCount=signCount+1
                    Model.putSign(signs,signCount,mark,member.id,x,signCentre,
                        member.relationship=="self" and 0 or member.distance)
                end
                top=top+p.offset
                local left = x - p.width / 2
                if not excluded and left >= 0 and top >= 0 and left+p.width <= screenWidth and top+p.height+6 <= screenHeight then
                    local row = buffer and member or {}
                    if not buffer then for k,v in pairs(member) do row[k]=v end end
                    row.x, row.y, row.width, row.height = left, top, p.width, p.height
                    row.native_x, row.native_y = x, y
                    row.target = member.id == target
                    if row.raidNumber and not p.marks_above then
                        leaveRoom(row,signCentre,screenHeight)
                    end
                    result[#result+1] = row
                end
            end
        end
        for i=#signs,signCount+1,-1 do signs[i]=nil end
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
