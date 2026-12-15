-- One listener owns the shortcut. Fixed choices remain independent of the
-- group and keep their own existing setting in each surface's store.
local Bridge=require("Mazrim_Raid_Frames/plates/bridge")
local Slots=require("Mazrim_Raid_Frames/plates/slot_shortcut")
local Plates=require("Mazrim_Raid_Frames/plates/controller")
local Dialog=require("Mazrim_Raid_Frames/standalone/hover_dialog")
local path="Mazrim_Raid_Frames/.data/hover_key.lua"
local introPath="Mazrim_Raid_Frames/.data/hover_intro.lua"
local Hub={}
function Hub.new(api,panel,alive)
    local h={popup=false}
    local run,slots,dialog,closed
    local replayIntro=false
    local prefs={version=1,raid=false,plates=false,on=false,raidSeen=false,platesSeen=false,barsOpened=false,index=0,key=""}
    local function active() return not closed and alive() and panel.active and not panel.failed end
    local function linked() return prefs.raid or prefs.plates end
    local function value(id)
        if id=="raid" then return panel.hover_intent==true end
        return run.store.data.hover==true
    end
    local function save()
        local ok,written=Bridge.call(api.File,"Write",path,prefs)
        h.saveFailed=not ok or written==false
    end
    local function set(id,v)
        if id=="raid" then panel.setSharedHover(v) else Plates.setHover(v) end
    end
    local function apply()
        if prefs.raid and value("raid")~=prefs.on then set("raid",prefs.on) end
        if prefs.plates and value("plates")~=prefs.on then set("plates",prefs.on) end
        save()
    end
    local function sync()
        if not linked() or prefs.index==0 then slots.sync(nil);return end
        if not slots.sync(prefs.index,prefs.key) then slots.sync(nil) end
    end
    function h.blockRaid()
        return h.popup or (run and run.settings.visible) or false
    end
    function h.barsEnabled() return run.store.data.enabled end
    function h.blockPlates()
        return h.popup or panel.settings_open or panel.welcome_open or panel.manager_menu_open
            or panel.dragging or panel.aux_drag or panel.member_drag or panel.marker_menu_subject~=nil
            or panel.pointer_pressed or panel.pointer_cell~=nil
    end
    local function blocked()
        return not active() or not panel.visible or h.blockRaid() or panel.settings_open or panel.welcome_open
            or panel.manager_menu_open or panel.dragging or panel.aux_drag or panel.member_drag or panel.marker_menu_subject
            or panel.pointer_pressed or run.preview or run.bridge.nativeMenuOpen()
    end
    local function flip()
        if not active() or not linked() then return end
        prefs.on=not prefs.on
        apply()
    end
    function h.manual(id)
        if not active() or h.popup then return false end
        if prefs[id] then flip() else set(id,not value(id)) end
        return true
    end
    function h.platesChanged()
        if prefs.plates then Plates.setHover(prefs.on) end
    end
    function h.mode(id)
        if prefs[id] then return "key" end
        return value(id) and "on" or "off"
    end
    function h.choose(id,mode)
        if not active() or (id~="raid" and id~="plates") then return end
        if mode=="key" then
            if not linked() then prefs.on=value(id) end
            prefs[id]=true
        else
            prefs[id]=false
            set(id,mode=="on")
        end
        sync();apply()
    end
    function h.assign(item)
        if not active() or not slots.sync(item.index,item.key) then return false end
        prefs.index,prefs.key=item.index,item.key
        prefs.raidSeen=true;prefs.platesSeen=true
        if not linked() then slots.sync(nil) end
        apply()
        return true
    end
    function h.clear()
        prefs.index=0;prefs.key="";prefs.raid=false;prefs.plates=false
        sync();save()
    end
    function h.ready() return slots.ready() end
    function h.scan() return slots.list() end
    function h.group() if linked() then flip() end end
    function h.dismiss()
        dialog.hide();h.popup=false
        if run.settings.visible then run.settings.refresh() end
        panel.restore_hover_intent(run.bridge.now())
    end
    local function show(origin,first)
        if not active() or h.popup then return end
        h.popup=true
        run.model.cancelHover()
        panel.hover.disarm()
        -- Either settings page can trigger setup. Announce nameplates only once.
        local announce=first and (replayIntro or not (prefs.raidSeen or prefs.platesSeen))
        local ok,opened=pcall(dialog.show,first,announce)
        if not ok or not opened then
            h.popup=false;dialog.hide()
            Bridge.call(api.Log,"Info","Raid Frames: Could not open hover controls.")
            return
        end
        prefs[origin.."Seen"]=true
        if replayIntro and first then
            replayIntro=false
            Bridge.call(api.File,"Write",introPath,{pending=false})
        end
        save()
    end
    function h.intro(origin)
        if replayIntro or (not prefs[origin.."Seen"] and prefs.index==0) then show(origin,true) end
    end
    function h.manage() show(run.settings.visible and "plates" or "raid",false) end
    function h.showPlates()
        if not active() or h.popup then return end
        if Plates.show() then
            if not prefs.barsOpened then
                prefs.barsOpened=true
                panel.studio.platesHint=false
                save()
            end
            h.intro("plates")
        end
    end
    function h.back()
        if not active() or h.popup then return end
        run.settings.close()
        panel.backFromPlates()
        h.intro("raid")
    end
    function h.start()
        if not Plates.start(h) then return false end
        run=Plates.instance()
        local read,request=Bridge.call(api.File,"Read",introPath)
        replayIntro=read and type(request)=="table" and request.pending==true
        local ok,stored=Bridge.call(api.File,"Read",path)
        if ok and type(stored)=="table" and stored.version==1 then
            for _,name in ipairs({"raidSeen","platesSeen","barsOpened","raid","plates","on"}) do prefs[name]=stored[name]==true end
            if Bridge.number(stored.index) and stored.index%1==0 and stored.index>=1 and stored.index<=72
                and type(stored.key)=="string" and #stored.key<=32 and stored.key:find("%S") and not stored.key:find("%c") then
                prefs.index,prefs.key=stored.index,stored.key
            end
        elseif run.store.data.hover_shortcut=="hotbar" then
            local p=run.store.data
            prefs.index,prefs.key,prefs.plates,prefs.on=p.hover_slot,p.hover_key,true,p.hover
        end
        slots=Slots.new(api,run.bridge,run.driver,{blocked=blocked,toggle=flip})
        dialog=Dialog.new(api,run.bridge,h,prefs,active)
        panel.studio.platesHint=not prefs.barsOpened
        sync()
        if linked() then apply() end
        return true
    end
    function h.close()
        closed=true;h.popup=false
        if slots and not slots.dispose() then return false end
        if dialog and not dialog.dispose() then return false end
        return Plates.stop()
    end
    return h
end
return Hub
