local Bridge = require("Mazrim_Raid_Frames/plates/bridge")
local Store = require("Mazrim_Raid_Frames/plates/store")
local Roster = require("Mazrim_Raid_Frames/plates/roster")
local Model = require("Mazrim_Raid_Frames/plates/model")
local Renderer = require("Mazrim_Raid_Frames/plates/renderer")
local Settings = require("Mazrim_Raid_Frames/plates/settings")
local addon = {name="Mazrim Overhead Bars", author="Mazrim", version="0.3.0",
    desc="Party and raid nameplates."}

local current
local function toggleHover(run)
    if current~=run or not run.alive then return false end
    return run.host.manual("plates")
end

local function log(run, text)
    Bridge.call(Bridge.member(run.api, "Log"), "Info", "Overhead Bars: " .. text)
end

local function blocked(run)
    return run.settings.visible or run.preview or run.host.blockPlates() or run.bridge.nativeMenuOpen()
end

local demoNames={"Ayla","Skoal","Kiera","Rowan","Tarin","Lilac","Bryn","Orin","Naya","Ash"}
local demoClasses={"Cleric","Spellsinger","Abolisher","Templar","Primeval"}
local function previewRows(run,dt)
    local p,b=run.store.data,run.bridge
    local w,h=b.extent()
    local limit=run.settings.crowd and 50 or 3
    local training=run.settings.crowd
    if training and not run.settings.paused then run.motion=run.motion+math.min(dt,100)/1000 end
    local t=run.motion
    local cols=math.max(1,math.min(3,math.floor((w-12)/(p.width+12))))
    local lines=math.max(1,math.min(math.ceil(limit/cols),math.floor((h-84)/(p.height+14))))
    local count=math.min(cols*lines,limit)
    if training then
        cols=math.max(1,math.min(10,math.floor((w-12)/(p.width*.82))))
        lines=math.max(1,math.min(math.ceil(limit/cols),math.floor((h-84)/(p.height*.85))))
        count=math.min(cols*lines,limit)
    end
    local rows=run.demoRows
    local startX=(w-cols*(p.width+12)+12)/2
    local startY=math.max(6,(h-68-lines*(p.height+14)+14)/2)
    for i=1,count do
        local row=rows[i]
        if not row then
            local token="preview"..i
            row={id=token,token=token,name=demoNames[(i-1)%10+1],class=demoClasses[(i-1)%5+1],
                relationship=i<=5 and "party" or "raid",max_hp=100,mp=35+(i*13)%66,max_mp=100,
                distance=5+i,selectable=false,preview=true,target=i==1}
            rows[i]=row
        end
        row.relationship=(limit==3 and i>1 or i>5) and "raid" or "party"
        row.bloodlust=i==3
        row.hp=i%3==1 and 100 or i%3==2 and 56 or 21
        row.x=startX+(i-1)%cols*(p.width+12)
        row.y=startY+math.floor((i-1)/cols)*(p.height+14)
        row.practice=training
        row.selectable=training
        row.target=training and run.demoTarget==row.id or (not training and i==1)
        if training then
            -- Neighbours cross on both axes. Keep the footer clear at every phase.
            local cx,cy=(i-1)%cols,math.floor((i-1)/cols)
            local phase=math.floor((i-1)/2)*2.39
            local direction=i%2==1 and 1 or -1
            local x=cx+direction*(.86*math.sin(t*(.72+(i%5)*.065)+phase)+.28*math.sin(t*.53+i))
            local y=cy+.66*math.cos(t*.87+phase)+.29*math.sin(t*.71+i)
            row.x=6+(x+1.16)/(cols+1.32)*math.max(0,w-p.width-12)
            row.y=6+(y+.96)/(lines+.92)*math.max(0,h-p.height-86)
            row.name=demoNames[(i-1)%10+1]..math.floor((i-1)/10+1)
        else row.name=demoNames[i] end
        row.width,row.height=p.width,p.height
    end
    for i=#rows,count+1,-1 do rows[i]=nil end
    return rows
end

-- Snap the final origin after raid-number clearance. Font glyphs and drawn
-- rectangles can round fractional positions at different points in a pan.
-- Both drawing and input use these rows. Keep the raw projection untouched.
local function alignPlates(rows,scale)
    for _,row in ipairs(rows) do
        row.x=math.floor(row.x*scale+.5)/scale
        row.y=math.floor(row.y*scale+.5)/scale
    end
end

local function stop(run)
    if not run then return true end
    run.alive=false
    run.roster.flush()
    run.model.cancelHover()
    local clean=true
    if run.driver then
        Bridge.call(run.driver,"ReleaseHandler","OnUpdate")
        Bridge.call(run.driver,"ReleaseHandler","OnEvent")
        Bridge.call(run.driver,"Show",false)
    end
    if run.settings and run.settings.dispose()==false then clean=false end
    if run.renderer and run.renderer.dispose()==false then clean=false end
    for _,key in ipairs({"driver"}) do
        if run[key] then
            Bridge.call(run[key],"Show",false)
            local ok,result=Bridge.call(run.api.Interface,"Free",run[key])
            if ok and result~=false then run[key]=nil else clean=false end
        end
    end
    if clean and current==run then current=nil end
    return clean
end

function addon.start(host)
    if current then return current.alive end
    local ok,api=pcall(require,"api")
    if not ok or type(api)~="table" then return false end
    local run={host=host,api=api,projected={},demoRows={},alive=true,ready=false,preview=false,refreshElapsed=250,visible=0}
    current=run
    run.bridge=Bridge.new(api)
    run.store=Store.open(api)
    run.roster=Roster.new(api,run.bridge)
    run.model=Model.new(run.bridge,run.store)
    local built,started,reason=pcall(function()
        run.renderer=Renderer.new(api,run.bridge,run.store,{
            toggleHover=function(row)
                if current==run and run.alive and run.store.data.enabled and not blocked(run)
                    and run.bridge.id(row.token)==row.id then toggleHover(run) end
            end,
            click=function(row)
                if current==run and run.alive and not blocked(run) and run.store.data.click then
                    run.model.select(row,"click")
                end
            end,
            practice=function(row)
                if current~=run or not run.alive or not run.preview or not run.settings.crowd
                    or run.dragging or run.bridge.nativeMenuOpen() then return end
                run.demoTarget=row.id
                run.settings.practiceTarget(row)
            end,
        })
        run.settings=Settings.new(api,run.bridge,run.store,{
            roster=run.roster,
            manage=host.manage,
            linked=function() return host.mode("plates")=="key" and host.mode("raid")=="key" end,
            manual=function() host.manual("plates") end,
            back=host.back,
            changed=function()
                host.platesChanged()
                run.model.cancelHover()
                run.refreshElapsed=250
            end,
            preview=function(on) run.preview=on;run.model.cancelHover()
                run.demoTarget=nil;run.motion=0
                if run.renderer then run.renderer.setPreview(on) end
                run.refreshElapsed=250 end,
            openGameOptions=function()
                run.model.cancelHover()
                local key=Bridge.member(UIC,"OPTION_FRAME")
                if key==nil then return false end
                local ok,result=Bridge.call(ADDON,"ShowContent",key,true)
                return ok and result~=false
            end,
            counts=function()
                if not run.store.data.enabled then return "Bars are off" end
                return string.format("%d visible / %d tracked",run.visible,#run.model.members)
            end,
        })
        local made,driver=run.bridge.call(api.Interface,"CreateEmptyWindow","mazrim_rf_plates_driver","UIParent")
        if not made or not driver then return false,"update driver: "..tostring(driver) end
        run.driver=driver
        run.bridge.call(driver,"SetExtent",1,1)
        run.bridge.call(driver,"EnablePick",false)
        run.bridge.call(driver,"Clickable",false)
        local wired,attached=Bridge.call(driver,"SetHandler","OnEvent",function(sender,event,id,active)
            if current~=run or not run.alive then return end
            if sender=="SET_OVERHEAD_MARK" or event=="SET_OVERHEAD_MARK" then
                run.model.marksChanged()
                run.refreshElapsed=250
                return
            end
            if sender=="FORCE_ATTACK_CHANGED" then event,id,active=sender,event,id end
            if event~="FORCE_ATTACK_CHANGED" then return end
            if run.store.data.enabled and run.store.data.show_bloodlust
                and run.model.forceAttackChanged(id,active) then run.refreshElapsed=250 end
        end)
        if wired and attached~=false then
            Bridge.call(driver,"RegisterEvent","FORCE_ATTACK_CHANGED")
            Bridge.call(driver,"RegisterEvent","SET_OVERHEAD_MARK")
        end
        local bound,handlerError=run.bridge.call(driver,"SetHandler","OnUpdate",function(a,c)
            if current~=run or not run.alive then return end
            local dt=a==driver and c or a
            if not run.bridge.number(dt) then dt=16 end
            dt=math.max(0,math.min(dt,1000))
            local inputBlocked=blocked(run)
            if inputBlocked then
                if run.bridge.cancelFeedback then run.bridge.cancelFeedback() end
            elseif run.bridge.tickFeedback then run.bridge.tickFeedback() end
            if not run.preview then run.roster.tick(dt,run.store.data.enabled or run.settings.visible) end
            run.settings.tick(dt)
            if not run.store.data.enabled and not run.preview then
                if not run.idle then
                    run.model.clearFlags()
                    run.renderer.hide();run.model.cancelHover();run.visible=0;run.idle=true
                end
                return
            end
            run.idle=false
            local elapsed=dt
            local frameOK,drawn=pcall(function()
                run.refreshElapsed=run.refreshElapsed+elapsed
                if not run.preview and run.refreshElapsed>=100 then run.refreshElapsed=0;run.model.refresh() end
                local rows=run.preview and previewRows(run,elapsed) or run.model.frame(run.projected)
                local scale=run.bridge.scale()
                alignPlates(rows,scale)
                local x,y=run.bridge.mouse(scale)
                local practice=run.preview and run.settings.crowd
                local pauseInput=inputBlocked
                if practice then pauseInput=run.dragging or run.bridge.nativeMenuOpen() end
                run.renderer.setInteractive(not pauseInput)
                if run.renderer.paint(rows,run.model.hovered)==false then return false end
                local picked=run.model.tickInput(elapsed,rows,x,y,pauseInput,run.renderer.engineRow(x,y),practice)
                if practice and picked then
                    run.demoTarget=picked.id
                    for _,row in ipairs(rows) do row.target=row.id==picked.id end
                    run.settings.practiceTarget(picked)
                end
                if not host.popup and run.settings.raise then run.settings.raise() end
                run.visible=#rows
                return true
            end)
            if not frameOK or drawn~=true then
                run.model.cancelHover()
                run.renderer.hide()
                if not run.failed then log(run,"Drawing paused. Open the in-game Addon Settings and refresh your addons.") end
                run.failed=true
            end
        end)
        if not bound then return false,"update handler: "..tostring(handlerError) end
        run.bridge.call(driver,"Show",true)
        return true
    end)
    if not built or started~=true then
        local failure=built and reason or started
        log(run,"Could not create the UI: "..tostring(failure):sub(1,240))
        stop(run)
        return false
    end
    run.ready=true
    return true
end

function addon.instance() return current end
function addon.show()
    if not current or not current.alive then return false end
    current.model.cancelHover()
    return current.settings.open()
end
function addon.setHover(enabled)
    local r=current
    if not r or r.store.data.hover==enabled then return end
    r.model.cancelHover()
    -- Toggling hover must not interrupt an independent click or right-click.
    r.store.data.hover=enabled
    if not enabled and not r.store.data.click and not r.store.data.right_toggle then
        r.renderer.setInteractive(false)
    end
    r.store.save()
    r.settings.refresh()
end
function addon.stop() return stop(current) end
return addon
