local Renderer = {}
local Appearance = require("Mazrim_Raid_Frames/plates/appearance")

function Renderer.textLayout(preferences, width, height, name, focused)
    local textHeight = math.max(0, height-2-(preferences.mana and 3 or 0))
    local hasName = type(name) == "string" and name ~= "" and textHeight >= 9
    local hasHealth = preferences.health_text and textHeight >= 9
        and (not preferences.focus_health or focused == true)
    local textSize = math.max(9, math.min(preferences.font_size, textHeight))
    local horizontalInset = math.min(4,width/2)
    local innerWidth = math.max(0,width-horizontalInset*2)
    -- Give every bar the same geometry, even for a one-letter name or a
    -- missing distance sample. Leave enough space for three digits and "m".
    local singleLine=hasName and textHeight<textSize+math.min(12,textSize)+1
    local roomForDistance=not singleLine or innerWidth>=math.min(12,textSize)*3+3+math.min(28,textSize*2)
    if preferences.distance and textHeight>=9 and roomForDistance then
        local small=math.min(12,textSize)
        local stacked=hasName and textHeight>=textSize+small+1
        local meterWidth=math.ceil(small*3)
        local hpWidth=math.ceil(small*2.8)
        local nameW,nameH=innerWidth,textHeight
        local meterX,meterY,meterH=horizontalInset,1,textHeight
        local reserveHP=preferences.health_text
        if stacked then
            nameH=textHeight-small-1
            meterY,meterH=2+nameH,small
        end
        if stacked or not hasName then
            if reserveHP then
                local side=math.floor((innerWidth-meterWidth)/2)-3
                if side>=26 then
                    meterX=horizontalInset+(innerWidth-meterWidth)/2
                    hpWidth=math.min(hpWidth,side)
                else
                    meterWidth=math.floor((innerWidth-3)/2)
                    hpWidth=innerWidth-meterWidth-3
                end
            else
                meterWidth=innerWidth
            end
        else
            reserveHP=reserveHP and innerWidth-meterWidth-hpWidth-6>=textSize*3
            nameW=innerWidth-meterWidth-3-(reserveHP and hpWidth+3 or 0)
            meterX=horizontalInset+nameW+3
        end
        return {
            name={x=horizontalInset,y=1,width=nameW,height=nameH,font=textSize,
                align=stacked and "CENTER" or "LEFT",visible=hasName},
            distance={x=meterX,y=meterY,width=meterWidth,height=meterH,
                font=math.max(9,math.min(small,math.floor(meterWidth/3))),align="CENTER"},
            health={x=width-horizontalInset-hpWidth,y=meterY,width=hpWidth,height=meterH,
                font=math.max(9,math.min(small,math.floor(hpWidth/2.8))),align="RIGHT",visible=reserveHP and hasHealth},
        }
    end
    local nameWidth, healthWidth = innerWidth, innerWidth
    if hasName and hasHealth then
        healthWidth = math.min(math.floor(innerWidth*.4), math.ceil(textSize*2.8+6))
        if innerWidth-healthWidth-4 < #name*textSize*.6 then
            hasHealth = false
        else
            nameWidth = innerWidth-healthWidth-4
        end
    end
    local nameSize = textSize
    -- Keep the selected size. Long names use the native label's ellipsis.
    local healthSize = math.max(9, math.min(textSize, math.floor(healthWidth/2.6)))
    return {
        name = {x=horizontalInset, y=1, width=nameWidth, height=textHeight, font=nameSize,
            align=hasHealth and "LEFT" or "CENTER", visible=hasName},
        health = {x=width-horizontalInset-healthWidth, y=1, width=healthWidth, height=textHeight, font=healthSize,
            align=hasName and "RIGHT" or "CENTER", visible=hasHealth},
    }
end

local colors = {
    track={.07,.095,.075}, text={1,1,1},
    rim={.33,.30,.22}, dark={.13,.12,.09},
    shine={1,.95,.80}, shadow={.02,.05,.04},
}

function Renderer.new(api, bridge, store, callbacks)
    callbacks = callbacks or {}
    local interface = bridge.member(api, "Interface")
    local renderer, pool, widgets, handlers, cache = {}, {}, {}, {}, {}
    local disposed, preview, failed = false, false, false
    local interactive = true
    local hoverOwner
    local parent = callbacks.parent or "UIParent"
    local prefix = callbacks.prefix or "mazrim_rf_plates_bar"

    local function call(object, method, ...)
        local ok, value = bridge.call(object, method, ...)
        return ok and value ~= false, value
    end

    local function remembered(object)
        local value = cache[object]
        if not value then value = {}; cache[object] = value end
        return value
    end

    local function show(object, visible)
        if not object then return false end
        local state = remembered(object)
        if state.visible == visible then return true end
        if not call(object, "Show", visible) then return false end
        state.visible = visible
        return true
    end

    local function place(object, parent, x, y, width, height)
        if not object then return false end
        local state = remembered(object)
        local moved = state.x ~= x or state.y ~= y or state.parent ~= parent
        local resized = state.width ~= width or state.height ~= height
        if not moved and not resized then return true end
        if resized and not call(object, "SetExtent", width, height) then return false end
        if moved and (not call(object, "RemoveAllAnchors")
            or not call(object, "AddAnchor", "TOPLEFT", parent, x, y)) then return false end
        state.parent = parent
        state.x, state.y, state.width, state.height = x, y, width, height
        return true
    end

    local function tint(object, color, alpha)
        if not object then return end
        local state = remembered(object)
        if state.r == color[1] and state.g == color[2] and state.b == color[3] and state.a == alpha then return end
        if call(object, "SetColor", color[1], color[2], color[3], alpha) then
            state.r, state.g, state.b, state.a = color[1], color[2], color[3], alpha
        end
    end

    local function text(object, value)
        if not object then return end
        local state = remembered(object)
        if state.text ~= value and call(object, "SetText", value) then state.text = value end
    end

    local function own(object)
        if object then widgets[#widgets + 1] = object end
        return object
    end

    local function passive(object)
        call(object, "EnablePick", false)
        call(object, "Clickable", false)
    end

    local function label(parent, name, ellipsis, optional)
        local ok, object = call(interface, "CreateWidget", "label", name, parent)
        if not ok or not object then
            if not optional then failed=true end
            return
        end
        own(object)
        passive(object)
        local style = bridge.member(object, "style")
        call(style, "SetEllipsis", ellipsis == true)
        call(object, "SetEllipsis", ellipsis == true)
        call(style, "SetShadow", true)
        local center = bridge.member(ALIGN, "CENTER")
        if center and call(style, "SetAlign", center) then remembered(style).align = center end
        tint(style, colors.text, 1)
        show(object, false)
        return object
    end

    local function surface(parent, color)
        local ok, object = call(parent, "CreateColorDrawable", color[1], color[2], color[3], 1, "background")
        if not ok or not object then failed = true; return end
        show(object, false)
        return object
    end

    local function validRow(row)
        return type(row) == "table" and bridge.number(row.x) and bridge.number(row.y)
            and bridge.number(row.width) and bridge.number(row.height)
            and row.width > 2 and row.height > 2
    end

    local function setPick(bar, enabled)
        if bar.pickable == enabled then return end
        bar.pickable = enabled
        call(bar.root, "EnablePick", enabled)
        call(bar.root, "Clickable", enabled)
        call(bar.button, "EnablePick", enabled)
        call(bar.button, "Clickable", enabled)
        if not enabled then
            bar.inside = false
            if hoverOwner == bar then hoverOwner = nil end
        end
    end

    -- Keep widgets attached to their owners. Only their drawing order changes.
    local stack, dirty = {}, false
    local marks, markOrder = {}, {}
    local function farther(a,b)
        if a.depth == b.depth then return a.index < b.index end
        return a.depth > b.depth
    end
    local function restack()
        if not dirty or callbacks.passive then return end
        dirty=false
        local n=0
        for _,bar in ipairs(pool) do
            if bar.visible then n=n+1;stack[n]=bar end
        end
        for i=#stack,n+1,-1 do stack[i]=nil end
        table.sort(stack,farther)
        -- Lower the nearest changed plate first, then put all farther plates
        -- behind it. Never promote a plate above another window, even while
        -- input is paused by an open menu. Unchanged ranks need no UI calls.
        -- The marks sit below game windows but above even the nearest bar.
        -- Their owners need not have visible or interactive plates.
        local changed,count=false,0
        for _,mark in pairs(marks) do
            if mark.visible then count=count+1;markOrder[count]=mark end
        end
        for i=#markOrder,count+1,-1 do markOrder[i]=nil end
        table.sort(markOrder,farther)
        for rank=count,1,-1 do
            local mark=markOrder[rank]
            if mark.rank~=rank then changed=true end
            if changed then call(mark.root,"Lower") end
            mark.rank=rank
        end
        for rank=n,1,-1 do
            local bar=stack[rank]
            if bar.rank~=rank then changed=true end
            if changed then call(bar.root,"Lower") end
            bar.rank=rank
        end
    end

    -- A delayed enter event from a lower bar must not select through the
    -- foreground plate. Require a native hit before checking the overlap.
    local function frontRow(bar,x,y)
        if not bridge.number(x) or not bridge.number(y) then return bar.row end
        local r=bar.row
        if x<r.x or x>r.x+r.width or y<r.y or y>r.y+r.height then return end
        for i=#stack,(bar.rank or 0)+1,-1 do
            local top=stack[i]
            local row=top.row
            if row and x>=row.x and x<=row.x+row.width and y>=row.y and y<=row.y+row.height then
                if top.pickable then return row end
                return
            end
        end
        return r
    end

    local function clearBar(bar)
        dirty=true
        bar.rank,bar.depth=nil,nil
        if hoverOwner == bar then hoverOwner = nil end
        bar.row, bar.inside, bar.visible, bar.paintVersion = nil, false, false, nil
        setPick(bar, false)
        show(bar.root, false)
    end

    local function bind(object, event, action)
        if not call(object, "SetHandler", event, action) then failed = true; return false end
        handlers[#handlers + 1] = {object=object, event=event}
        return true
    end

    -- The native handlers can receive the button name alone or after self.
    -- Only OnClick has a default left action. An untyped press can be a drag.
    local function mouseKey(button, first, second)
        local key=first
        if first==button or first==nil or type(second)=="string" and type(first)~="string" then key=second end
        if key==nil then return nil end
        if type(key)=="string" then
            key=key:lower()
            if key=="leftbutton" or key=="left" then return "left" end
            if key=="rightbutton" or key=="right" then return "right" end
        end
        return "other"
    end

    local function activate(bar)
        if disposed or callbacks.passive or not interactive
            or not bar.visible or not bar.pickable or not bar.row then return end
        local scale=bridge.scale()
        local x,y=bridge.mouse(scale)
        local row=frontRow(bar,x,y)
        if not row or not row.selectable or (row.dead and not store.data.show_dead) then return end
        if preview or row.preview then
            if preview and row.preview and row.practice and callbacks.practice then
                callbacks.practice(row,x,y,scale)
            end
            return
        end
        if callbacks.click then callbacks.click(row,x,y,scale) end
    end

    local function makeBar(index)
        local name = prefix .. "_" .. index
        local ok, root
        if callbacks.parent then
            ok, root = call(interface, "CreateWidget", "emptywidget", name, parent)
        else
            ok, root = call(interface, "CreateEmptyWindow", name, parent)
        end
        if not ok or not root then failed = true; return end
        own(root)
        -- Only standalone world windows have a layer. The embedded settings
        -- preview must remain a child of its own panel.
        if not callbacks.parent then call(root,"SetUILayer","game") end
        local coverOK, nativeCover = call(interface, "CreateWidget", "emptywidget", name .. "_native_cover", root)
        if not coverOK or not nativeCover then failed = true; return end
        own(nativeCover)
        passive(nativeCover)
        local good, button = call(interface, "CreateWidget", "button", name .. "_hit", root)
        if not good or not button then failed = true; return end
        own(button)
        local bar = {index=index, root=root, button=button, nativeCover=nativeCover, inside=false, visible=false}
        pool[index] = bar
        -- The background drawables and passive labels share one moving surface.
        bar.name = label(button, name .. "_name", true)
        bar.health = label(button, name .. "_health")
        if not bar.name or not bar.health then return end
        bind(button, "OnEnter", function()
            if disposed or callbacks.passive or not interactive or not bar.visible or not bar.row or not bar.pickable
                or (preview and not bar.row.practice) then return end
            if hoverOwner and hoverOwner ~= bar then hoverOwner.inside = false end
            hoverOwner = bar
            bar.inside = true
        end)
        local function leave()
            bar.inside = false
            if hoverOwner == bar then hoverOwner = nil end
        end
        bind(button, "OnLeave", leave)
        bind(root, "OnHide", leave)
        if not callbacks.parent then
            local pressed
            bind(button,"OnMouseDown",function(first,second)
                if not bar.pickable then return end
                -- Resolve the player before the plate can move or be restacked.
                pressed=mouseKey(button,first,second)
                -- Some native windows move to the front on mouse down.
                if bar.visible and bar.pickable and (not pressed or pressed=="left" or #markOrder>0) then
                    bar.rank=nil;dirty=true
                end
                if pressed and pressed~="left" then return false end
                if pressed=="left" then activate(bar) end
            end)
            bind(button,"OnClick",function(first,second)
                local down=pressed
                pressed=nil
                if not bar.pickable then return end
                local key=mouseKey(button,first,second) or down or "left"
                -- Some buttons only report a click. A typed left press has
                -- already selected once, even if another player is here now.
                if key~="left" then return false end
                if down~="left" then activate(bar) end
            end)
        end
        call(button, "RegisterForClicks", "LeftButton", true)
        call(root, "SetCloseOnEscape", false)
        show(button, true)
        clearBar(bar)
        return not failed and bar or nil
    end

    local function ratio(value, maximum)
        if not bridge.number(value) or not bridge.number(maximum) or maximum <= 0 then return end
        return math.max(0, math.min(1, value / maximum))
    end

    local function paintPart(object, owner, x, y, width, height, color, alpha)
        local visible = width > 0 and height > 0
        if visible then
            place(object,owner,x,y,width,height)
            tint(object,color,alpha)
        end
        show(object,visible)
    end

    local function roundedParts(target, left, top, width, height, radius, color, alpha)
        if target[5] then
            paintPart(target[1],target.parent,left+radius,top,width-radius*2,1,color,alpha)
            paintPart(target[2],target.parent,left+1,top+1,width-2,1,color,alpha)
            paintPart(target[3],target.parent,left,top+2,width,height-4,color,alpha)
            paintPart(target[4],target.parent,left+1,top+height-2,width-2,1,color,alpha)
            paintPart(target[5],target.parent,left+radius,top+height-1,width-radius*2,1,color,alpha)
        else
            paintPart(target[1],target.parent,left+radius,top,width-radius*2,radius,color,alpha)
            paintPart(target[2],target.parent,left,top+radius,width,height-radius*2,color,alpha)
            paintPart(target[3],target.parent,left+radius,top+height-radius,width-radius*2,radius,color,alpha)
        end
    end

    -- One set of drawables per pooled bar, shared by the world and previews.
    -- Keep all highlights inside the hit area and off the text layer.
    local function classicParts(bar)
        if bar.skin then return bar.skin end
        local skin={edge={},track={},fill={},cover={}}
        for _,key in ipairs({"edge","track","fill","cover"}) do
            local owner=key=="cover" and bar.nativeCover or bar.button
            skin[key].parent=owner
            local count=(key=="edge" or key=="cover") and 5 or 3
            for i=1,count do skin[key][i]=surface(owner,colors.track) end
        end
        for _,key in ipairs({"bottom","glint","shine","shade","bounce","manaTrack","manaFill"}) do
            skin[key]=surface(bar.button,colors.track)
        end
        if failed then return end
        bar.skin=skin
        return skin
    end

    local function paintClassic(bar,width,height,amount,color,common,alpha,fillAlpha,focused,mana)
        local skin=classicParts(bar)
        if not skin then return false end
        local owner=bar.button
        local radius=math.min(4,math.floor(height/4))
        local inset=height>=12 and 2 or 1
        local w,h=width-2*inset,height-2*inset
        local corner=h>=3 and 1 or 0
        local edge=focused and common.highlight or colors.rim
        if store.data.native_cover then
            if not place(bar.nativeCover,bar.root,0,0,width,height) then return false end
            roundedParts(skin.cover,0,0,width,height,radius,common.missing,1)
        end
        show(bar.nativeCover,store.data.native_cover)
        roundedParts(skin.edge,0,0,width,height,radius,edge,alpha)
        roundedParts(skin.track,inset,inset,w,h,corner,common.missing,alpha)

        -- Only the two outer corners are rounded. The moving HP boundary stays straight.
        local filled=amount and math.min(w,math.floor(w*amount+.5)) or 0
        local cap=math.min(filled-corner,w-2*corner)
        paintPart(skin.fill[1],owner,inset+corner,inset,cap,corner,color,fillAlpha)
        paintPart(skin.fill[2],owner,inset,inset+corner,filled,h-2*corner,color,fillAlpha)
        paintPart(skin.fill[3],owner,inset+corner,inset+h-corner,cap,corner,color,fillAlpha)

        -- Leave the top rim uniform. The bevel starts inside the fill.
        local span=width-2*radius
        local band=math.min(5,math.floor(h*.10))
        paintPart(skin.bottom,owner,radius,height-1,span,1,focused and common.highlight or colors.dark,alpha)
        paintPart(skin.glint,owner,inset+corner,inset,w-2*corner,h>=5 and 1 or 0,colors.shine,.29*alpha)
        paintPart(skin.shine,owner,inset,inset+1,w,band,colors.shine,.115*alpha)
        paintPart(skin.shade,owner,inset,inset+h-1-band,w,band,colors.shadow,.12*alpha)
        paintPart(skin.bounce,owner,inset+corner,inset+h-1,w-2*corner,h>=5 and 1 or 0,colors.shine,.09*alpha)

        local strip=store.data.mana and mana and math.min(3,math.max(1,math.floor(h/5))) or 0
        local mw=w-2*corner
        local y=inset+h-strip
        paintPart(skin.manaTrack,owner,inset+corner,y,mw,strip,common.missing,alpha)
        local mp=mana and mana>0 and math.min(mw,math.max(1,math.floor(mw*mana+.5))) or 0
        paintPart(skin.manaFill,owner,inset+corner,y,mp,strip,common.mana,alpha)
        return true
    end

    local function font(object, size)
        local style = bridge.member(object, "style")
        if not style then return end
        local state = remembered(style)
        if state.size ~= size and call(style, "SetFontSize", size) then state.size = size end
    end

    local function align(object, alignment)
        local style = bridge.member(object,"style")
        local value = bridge.member(ALIGN,alignment)
        if not style or value == nil then return end
        local state = remembered(style)
        if state.align ~= value and call(style,"SetAlign",value) then state.align = value end
    end

    local previousPrefs,paintVersion={},0
    local function paintBar(bar, row, hoveredId)
        local preferences = store.data
        local same = bar.row and bar.row.id == row.id and bar.row.token == row.token
        if not same then
            bar.inside = false
            if hoverOwner == bar then hoverOwner = nil end
        end
        bar.row, bar.visible = row, true
        -- Use the raw range even when the distance label is disabled. Put
        -- unknown ranges behind measured players, including the local player.
        local depth=row.relationship=="self" and 0 or
            (bridge.number(row.distance) and row.distance>=0 and row.distance or math.huge)
        if bar.depth~=depth then bar.depth=depth;dirty=true end
        local width, height = row.width, row.height
        if not place(bar.root, parent, row.x, row.y, width, height) then return false end
        local training=preview and row.preview and row.practice
        local live=not preview and not row.preview
        setPick(bar, interactive and not callbacks.passive and row.selectable==true
            and (not row.dead or preferences.show_dead) and (training or live)==true)
        -- Position always follows the current projection. Only repaint the skin when
        -- the displayed data changes, even if a fresh roster table arrived.
        local focused = row.target == true or row.id == hoveredId
        local distance = preferences.distance and bridge.number(row.distance) and math.floor(row.distance+.5) or nil
        if same and bar.paintVersion==paintVersion and bar.w==width and bar.h==height and bar.focused==focused
            and bar.hp==row.hp and bar.maxHp==row.max_hp and bar.mp==row.mp and bar.maxMp==row.max_mp
            and bar.dead==row.dead and bar.distance==distance and bar.displayName==row.name and bar.class==row.class
            and bar.bloodlust==row.bloodlust and bar.relation==row.relationship then return show(bar.root,true) end
        bar.w,bar.h,bar.focused=width,height,focused
        bar.hp,bar.maxHp,bar.mp,bar.maxMp=row.hp,row.max_hp,row.mp,row.max_mp
        bar.dead,bar.distance,bar.displayName=row.dead,distance,row.name
        bar.class,bar.bloodlust,bar.relation=row.class,row.bloodlust,row.relationship
        local alpha = preferences.opacity / 100
        local amount = ratio(row.hp, row.max_hp)
        local quiet = preferences.quiet_full and amount == 1 and not focused and not row.dead
        local fillAlpha = quiet and alpha*.58 or alpha
        local common = Appearance.colors(preferences)
        local mana = ratio(row.mp, row.max_mp)
        if not place(bar.button, bar.root, 0, 0, width, height) then return false end
        if not paintClassic(bar,width,height,amount,Appearance.color(preferences,row,amount),
            common,alpha,fillAlpha,focused,mana) then return false end
        local name = preferences.names and (row.name or "Group member") or ""
        local layout=Renderer.textLayout(preferences,width,height,name,focused)
        local meters=layout.distance
        if distance and meters then
            if not bar.rangeNote then bar.rangeNote=label(bar.button,prefix.."_"..bar.index.."_distance") end
            if not bar.rangeNote then return false end
            font(bar.rangeNote,meters.font)
            align(bar.rangeNote,meters.align)
            text(bar.rangeNote,distance.."m")
            tint(bridge.member(bar.rangeNote,"style"),common.text,1)
            place(bar.rangeNote,bar.button,meters.x,meters.y,meters.width,meters.height)
        end
        if bar.rangeNote then show(bar.rangeNote,distance~=nil and meters~=nil) end
        font(bar.name, layout.name.font)
        align(bar.name,layout.name.align)
        place(bar.name,bar.button,layout.name.x,layout.name.y,layout.name.width,layout.name.height)
        text(bar.name, name)
        tint(bridge.member(bar.name, "style"), common.text, 1)
        show(bar.name, layout.name.visible)
        font(bar.health, layout.health.font)
        align(bar.health,layout.health.align)
        place(bar.health,bar.button,layout.health.x,layout.health.y,layout.health.width,layout.health.height)
        text(bar.health, row.dead and "Dead" or (amount and (math.floor(amount*100 + 0.5) .. "%") or "?"))
        tint(bridge.member(bar.health,"style"),common.text,1)
        show(bar.health, layout.health.visible)
        bar.paintVersion=paintVersion
        return show(bar.root, true)
    end

    -- Reuse the game's own texture. Only the rectangles covered by this
    -- renderer need restoring. The client keeps drawing the rest of the mark.
    local atlas=bridge.member(TEXTURE_PATH,"OVERHEAD_MARK") or "ui/hud/overhead_mark.dds"
    local function makeMark(index)
        local ok,root=call(interface,"CreateEmptyWindow",prefix.."_mark_"..index,parent)
        if not ok or not root then return end
        own(root)
        passive(root)
        show(root,false)
        call(root,"SetUILayer","game")
        call(root,"SetCloseOnEscape",false)
        local mark={root=root,index=index,parts={},sx=(index-1)%4*64,sy=math.floor((index-1)/4)*75}
        marks[index]=mark
        return mark
    end
    local function hideMark(mark)
        if not mark.visible then return end
        show(mark.root,false)
        mark.visible,mark.rank=false,nil
        dirty=true
    end
    local function imageVisible(image,v)
        local state=remembered(image)
        if state.visible==v then return true end
        if not call(image,"SetVisible",v) and not call(image,"Show",v) then return false end
        state.visible=v
        return true
    end

    -- Each part is a non-overlapping portion of a 64 x 75 source tile,
    -- scaled into the 48 x 54 rectangle measured on the game HUD.
    local function drawPiece(mark,l,t,r,b)
        local n=mark.count+1
        local image=mark.parts[n]
        if not image then
            local ok,obj=call(mark.root,"CreateImageDrawable",atlas,"background")
            if not ok or not obj then return false end
            image=obj
            mark.parts[n]=image
            call(image,"SetTexture",atlas)
            call(image,"SetColor",1,1,1,1)
        end
        local state=remembered(image)
        if state.l~=l or state.t~=t or state.r~=r or state.b~=b then
            local x,y=math.floor(l*64/48+.5),math.floor(t*75/54+.5)
            local w,h=math.floor(r*64/48+.5)-x,math.floor(b*75/54+.5)-y
            if not call(image,"SetCoords",mark.sx+x,mark.sy+y,w,h)
                or not place(image,mark.root,l,t,r-l,b-t) then return false end
            state.l,state.t,state.r,state.b=l,t,r,b
        end
        mark.count=n
        return imageVisible(image,true)
    end

    -- Clip in tile space. Most marks have zero or one rectangle. When
    -- multiple plates overlap, skip contained rectangles and draw each
    -- covered pixel once, leaving genuine gaps to the original artwork.
    local clips={}
    local function intersections(sign,rows)
        if preview then return 0,0,0,48,54 end
        local n=0
        local x,y=sign.x,sign.y
        local left,top,right,bottom=48,54,0,0
        for _,row in ipairs(rows) do
            if row.x<x+48 and row.y<y+54 and row.x+row.width>x and row.y+row.height>y then
                local l=math.max(0,math.floor(row.x-x+.5))
                local t=math.max(0,math.floor(row.y-y+.5))
                local r=math.min(48,math.floor(row.x+row.width-x+.5))
                local b=math.min(54,math.floor(row.y+row.height-y+.5))
                if l<r and t<b then
                    if l==0 and t==0 and r==48 and b==54 then return 0,0,0,48,54 end
                    if l<=left and t<=top and r>=right and b>=bottom then n=0 end
                    n=n+1
                    local clip=clips[n] or {}
                    clip.l,clip.t,clip.r,clip.b=l,t,r,b
                    clips[n]=clip
                    left,top=math.min(l,left),math.min(t,top)
                    right,bottom=math.max(r,right),math.max(b,bottom)
                end
            end
        end
        if n>0 then return n,left,top,right,bottom end
    end
    -- Every live plate is at least as wide as a mark (48 px). On any
    -- scanline coverage can therefore only extend inward from either edge.
    -- Store the two edges, then draw each run of identical rows once. This
    -- avoids stacking translucent copies and splitting a fully covered tile
    -- into dozens of pieces when many players stand on top of one another.
    local leftEnd,rightStart={},{}
    local function restore(mark,n,top,bottom)
        for y=top,bottom do leftEnd[y],rightStart[y]=0,48 end
        for i=1,n do
            local c=clips[i]
            if c.l==0 then
                for y=c.t,c.b-1 do
                    if leftEnd[y]<c.r then leftEnd[y]=c.r end
                end
            else
                for y=c.t,c.b-1 do
                    if rightStart[y]>c.l then rightStart[y]=c.l end
                end
            end
        end
        local l,r,lt,rt=0,48,top,top
        for y=top,bottom do
            local a,b=leftEnd[y],rightStart[y]
            if a>=b then a,b=48,48 end
            if l~=a then
                if l>0 and not drawPiece(mark,0,lt,l,y) then return false end
                l,lt=a,y
            end
            if r~=b then
                if r<48 and not drawPiece(mark,r,rt,48,y) then return false end
                r,rt=b,y
            end
        end
        return true
    end
    local function paintMark(mark,sign,n,l,t,r,b,frame)
        mark.count=0
        if n then
            if not place(mark.root,parent,sign.x,sign.y,48,54) then return false end
            if n<=1 then
                if not drawPiece(mark,l,t,r,b) then return false end
            elseif not restore(mark,n,t,b) then return false end
        end
        -- With no overlap, hide the art but retain the empty, non-pickable
        -- window's place in the stack until the mark leaves the scene.
        -- Re-showing a window would require lowering every plate again.
        for i=mark.count+1,#mark.parts do
            if not imageVisible(mark.parts[i],false) then return false end
        end
        if mark.fallback then show(mark.fallback,false) end
        if not show(mark.root,true) then return false end
        local depth=sign.distance or math.huge
        if not mark.visible or mark.depth~=depth then dirty=true end
        mark.used,mark.visible,mark.depth=frame,true,depth
        return true
    end
    -- A failed crop must not silently disable this sign until the next reload.
    -- Keep a passive text fallback while the texture is unavailable.
    local symbols={"1","2","3","4","5","6","7","8","9","Heart","Star","X"}
    local retry={}
    local function fallback(mark,sign,frame)
        if not mark or not place(mark.root,parent,sign.x,sign.y,48,54) then return false end
        for _,part in ipairs(mark.parts) do imageVisible(part,false) end
        if not mark.fallback and not mark.triedLabel then
            mark.triedLabel=true
            local digit=label(mark.root,prefix.."_mark_text_"..mark.index,false,true)
            if not digit then return false end
            local symbol=symbols[mark.index]
            font(digit,#symbol>1 and 14 or 33)
            text(digit,symbol)
            mark.fallback=digit
        end
        if not mark.fallback or not place(mark.fallback,mark.root,0,0,48,44) then return false end
        if not show(mark.fallback,true) or not show(mark.root,true) then return false end
        local depth=sign.distance or math.huge
        if not mark.visible or mark.depth~=depth then dirty=true end
        mark.used,mark.visible,mark.depth=frame,true,depth
        return true
    end
    renderer.markStats={drawn=0,backups=0,failures=0}
    local function paintMarks(rows,frame)
        local stats=renderer.markStats
        stats.drawn,stats.backups=0,0
        if store.data.marks_above and not callbacks.parent and not callbacks.passive and rows.signs then
            for _,sign in ipairs(rows.signs) do
                local index=sign.index
                local n,l,t,r,b=intersections(sign,rows)
                local mark=marks[index]
                if n then
                    if not retry[index] or frame>=retry[index] then
                        mark=mark or makeMark(index)
                        if mark and paintMark(mark,sign,n,l,t,r,b,frame) then
                            retry[index]=nil
                            stats.drawn=stats.drawn+1
                        else
                            if not retry[index] then stats.failures=stats.failures+1 end
                            retry[index]=frame+120
                        end
                    end
                    if retry[index] and fallback(mark,sign,frame) then
                        stats.backups=stats.backups+1
                    end
                elseif mark and mark.visible then
                    paintMark(mark,sign,nil,nil,nil,nil,nil,frame)
                end
            end
        end
        for _,mark in pairs(marks) do
            if mark.used~=frame then hideMark(mark) end
        end
    end

    -- Reserve visible owners before assigning freed slots. A different player
    -- leaving range must never shift every later click surface to a new owner.
    local byToken,frame,available={},0,{}
    -- Ignore the 120 class swatches on frames that do not use them.
    local paintKeys={"palette","original_colour","names","mana","health_text","focus_health",
        "distance","font_size","opacity","quiet_full","native_cover","custom_mode","custom_colour",
        "custom_self","custom_party","custom_raid","custom_friendly","custom_bloodlust","show_bloodlust","custom_text",
        "custom_highlight","custom_mana","custom_missing","custom_dead"}
    function renderer.paint(rows, hoveredId)
        if disposed or failed then return false end
        for _,k in ipairs(paintKeys) do
            local v=store.data[k]
            if previousPrefs[k]~=v then previousPrefs[k]=v;paintVersion=paintVersion+1 end
        end
        if store.data.palette=="class" then
            for k,v in pairs(store.data) do
                if previousPrefs[k]~=v then previousPrefs[k]=v;paintVersion=paintVersion+1 end
            end
        end
        frame=frame+1
        rows=rows or {}
        for _,row in ipairs(rows) do
            local bar=byToken[row.token]
            if bar and bar.row and bar.row.id==row.id and validRow(row) then bar.reserved=frame end
        end
        local used,free=0,0
        for _,bar in ipairs(pool) do
            if bar.reserved~=frame then
                if bar.row and bar.row.token then byToken[bar.row.token]=nil end
                if bar.visible then clearBar(bar) end
                free=free+1;available[free]=bar
            end
        end
        local nextFree=1
        for _,row in ipairs(rows) do
            if validRow(row) then
                used=used+1
                local bar=byToken[row.token]
                if not bar or bar.used==frame or not bar.row or bar.row.id~=row.id then
                    if nextFree<=free then bar=available[nextFree];nextFree=nextFree+1
                    else bar=makeBar(#pool+1) end
                    if row.token then byToken[row.token]=bar end
                end
                if not bar or not paintBar(bar,row,hoveredId) then
                    renderer.hide();return false
                end
                bar.used=frame
            end
        end
        paintMarks(rows,frame)
        restack()
        if callbacks.count then callbacks.count(used) end
        return true
    end

    function renderer.engineRow(x,y)
        if disposed or callbacks.passive or not interactive or failed then return end
        local bar = hoverOwner
        if bar and bar.inside and bar.visible and bar.pickable and bar.row
            and ((preview and bar.row.practice) or (not preview and not bar.row.preview)) then
            return frontRow(bar,x,y)
        end
    end

    function renderer.hide()
        byToken={};stack={};markOrder={}
        for _,mark in pairs(marks) do hideMark(mark) end
        for _, bar in ipairs(pool) do clearBar(bar) end
    end

    function renderer.setPreview(enabled)
        if preview ~= (enabled == true) then
            preview = enabled == true
            renderer.hide()
        end
    end

    function renderer.setInteractive(enabled)
        interactive = enabled == true and not disposed
        if not interactive then
            for _, bar in ipairs(pool) do setPick(bar, false) end
        end
    end

    function renderer.dispose()
        if not disposed then
            disposed = true
            renderer.hide()
            for index=#handlers,1,-1 do
                call(handlers[index].object, "ReleaseHandler", handlers[index].event)
            end
            pool, handlers = {}, {}
        end
        for index=#widgets,1,-1 do
            show(widgets[index], false)
            if call(interface, "Free", widgets[index]) then
                cache[widgets[index]] = nil
                table.remove(widgets, index)
            end
        end
        return #widgets == 0
    end

    return renderer
end

return Renderer
