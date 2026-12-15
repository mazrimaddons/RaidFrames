-- The world renderer is shared by the examples and the live plates.
local Settings={}
local Renderer=require("Mazrim_Raid_Frames/plates/renderer")
local Appearance=require("Mazrim_Raid_Frames/plates/appearance")
local WIDTH,HEIGHT,CONTENT_WIDTH=896,584,550
local colors={
    canvas={.106,.094,.083}, panel={.140,.121,.103}, row={.161,.141,.118},
    edge={.36,.30,.22}, button={.19,.163,.133}, active={.275,.22,.145},
    text={.98,.944,.855}, muted={.79,.734,.635}, gold={.945,.779,.472},
    deep={.079,.071,.062},green={.53,.88,.77}, sea={.09,.25,.22},
    line={.255,.22,.175}, ink={.14,.10,.055},
}
local pageDefinitions={
    {"appearance","Layout","Classic Bevel","Choose a preset or type your own dimensions."},
    {"colours","Colours","Bar colours","Choose what the fill colour tells you."},
    {"text","Text & mana","Inside the bar","Names take priority when space is tight."},
    {"display","Visibility","Who to show","Filter players by group, distance or health."},
    {"targeting","Targeting","Select a player","Hover changes your target. You still cast the heal yourself."},
    {"native","Game plates","Cover game plates","Match your bar to the nameplate underneath."},
}
local customFields = {
    {"custom_colour","Single colour"}, {"custom_self","Your character"}, {"custom_party","Your party"},
    {"custom_raid","Other raid"}, {"custom_friendly","Other friendly"}, {"custom_bloodlust","Bloodlust"},
    {"custom_text","Name & HP text"}, {"custom_highlight","Target outline"}, {"custom_mana","Mana"},
    {"custom_missing","Missing health"}, {"custom_dead","Dead player"},
}
local labels = {
    health="Health", ally="Ally blue", class="Class", original="Original", custom="Custom",
    none="No modifier", shift="Hold Shift", control="Hold Control", alt="Hold Alt",
    yellow="Yellow",green="Green",blue="Blue",purple="Purple",red="Red",orange="Orange",
}
function Settings.new(api,bridge,store,callbacks)
    callbacks=callbacks or {}
    local interface=bridge.member(api,"Interface")
    local s={visible=false,page="appearance",worldPreview=false}
    local widgets,handlers,rows,tabs,pages={},{},{},{},{}
    local root,header,statusLabel,countLabel,enabledButton,hoverButton,previewButton,previewRenderer
    local sample={relation="party",focused=false,buttons={},captions={},hp=100,class="Cleric"}
    local directChoices,classButtons={},{}
    local roster=callbacks.roster or require("Mazrim_Raid_Frames/plates/roster").new(api,bridge)
    local classPage,perPage,classRevision=1,20,-1
    local classPrev,classNext,classPageText,colourDescription
    local originalState,resetButton,resetPending,previewExit,previewTime
    local fieldButtons={}
    local lastCustomKey="custom_colour"
    local function copyPrefs(data)
        local out={}
        for k,v in pairs(data) do out[k]=v end
        return out
    end
    local paletteButtons,originalButtons,customButtons,customModeButtons={},{},{},{}
    local colourGroups,colourHint={},nil
    local shortcutHelp
    local hexField,hexSwatch,hexTitle
    local rgbFields={}
    local customKey="custom_colour"
    local disposed,built,failed=false,false,false
    local notice,statusTime=nil,0
    local panelX,panelY=0,0
    local refresh,commitEntries,updatePreview,commitRGB
    local function call(object,method,...) return bridge.call(object,method,...) end
    local function place(object,parent,x,y,width,height)
        if not object then return false end
        call(object,"RemoveAllAnchors")
        local anchored,a=call(object,"AddAnchor","TOPLEFT",parent,x,y)
        local sized,b=call(object,"SetExtent",width,height)
        return anchored and a~=false and sized and b~=false
    end
    local function tint(object,color,alpha)
        if object and color then call(object,"SetColor",color[1],color[2],color[3],alpha or 1) end
    end
    local function show(object,visible) if object then call(object,"Show",visible==true) end end
    local function passive(object) call(object,"EnablePick",false); call(object,"Clickable",false) end
    local function widget(kind,parent,id,x,y,width,height)
        local ok,object=call(interface,"CreateWidget",kind,"mazrim_rf_plates_settings_"..id,parent)
        if not ok or not object then failed=true; return end
        widgets[#widgets+1]=object
        if not place(object,parent,x,y,width,height) then failed=true end
        show(object,true)
        return object
    end
    local function surface(parent,color,x,y,width,height)
        local ok,object=call(parent,"CreateColorDrawable",color[1],color[2],color[3],1,"background")
        if not ok or not object then failed=true; return end
        place(object,parent,x,y,width,height); show(object,true)
        return object
    end
    local function style(object,size,color,align)
        local textStyle=bridge.member(object,"style")
        call(textStyle,"SetFontSize",size); tint(textStyle,color or colors.text)
        call(textStyle,"SetEllipsis",false); call(object,"SetEllipsis",false)
        local alignment=bridge.member(ALIGN,align or "LEFT")
        if alignment then call(textStyle,"SetAlign",alignment) end
    end
    local function label(parent,id,text,x,y,width,height,size,color,align)
        local object=widget("label",parent,id,x,y,width,height)
        passive(object); style(object,size or 12,color,align); call(object,"SetText",text)
        return object
    end
    local function bind(object,event,action)
        local ok,result=call(object,"SetHandler",event,function(...)
            if disposed or not s.visible then return end
            action(...)
        end)
        if not ok or result==false then failed=true end
        handlers[#handlers+1]={object,event}
    end
    local function image(parent,sx,sy,sw,sh,x,y,w,h)
        local path="Addon/Mazrim_Raid_Frames/plates/lookout.dds"
        local ok,d=call(parent,"CreateImageDrawable",path,"background")
        if ok and d then
            call(d,"SetTexture",path)
            call(d,"SetColor",1,1,1,1)
            if call(d,"SetCoords",sx,sy,sw,sh) and place(d,parent,x,y,w,h) then
                if not call(d,"SetVisible",true) then call(d,"Show",true) end
            elseif not call(d,"SetVisible",false) then call(d,"Show",false) end
        end
    end
    local function decorate(v,over)
        local active=v.active
        local buttonColor=active and colors.active or colors.button
        local border=active and colors.gold or colors.edge
        local textColor=active and colors.gold or colors.text
        if v.switch and active then buttonColor=colors.sea;textColor=colors.green;border=colors.green end
        if v.primary then buttonColor=colors.gold;textColor=colors.ink;border=colors.gold end
        tint(v.background,over and colors.text or border)
        if not v.swatch then tint(v.fill,over and not v.primary and colors.active or buttonColor) end
        tint(bridge.member(v.object,"style"),v.swatch and colors.text or textColor)
        if v.accent then show(v.accent,active) end
    end
    local function button(parent,id,text,x,y,width,height,action,swatch)
        local object=widget("button",parent,id,x,y,width,height)
        style(object,13,colors.text,"CENTER"); call(object,"SetText",text)
        call(object,"EnablePick",true); call(object,"Clickable",true)
        local result={object=object,active=false,swatch=swatch}
        result.background=surface(object,colors.edge,0,0,width,height)
        result.fill=surface(object,swatch or colors.button,1,1,width-2,height-2)
        if swatch then call(bridge.member(object,"style"),"SetShadow",true) end
        bind(object,"OnClick",function(owner,mouse)
            if mouse==nil and type(owner)=="string" then mouse=owner end
            local key=type(mouse)=="string" and mouse:lower() or mouse
            if key==nil or key=="leftbutton" or key=="left" then action() end
        end)
        bind(object,"OnEnter",function() decorate(result,true) end)
        bind(object,"OnLeave",function() decorate(result,false) end)
        return result
    end
    local function setButton(value,text,active)
        if not value then return end
        value.active=active==true
        if text then call(value.object,"SetText",text) end
        decorate(value,false)
    end
    local function changed()
        notice=nil;resetPending=false;store.save()
        if callbacks.changed then callbacks.changed() end
        refresh()
    end
    local function toggle(key) if key=="hover" then callbacks.manual();return end;store.data[key]=not store.data[key]; changed() end
    local function cycle(key,choices)
        local nextIndex=1
        for index,value in ipairs(choices) do
            if store.data[key]==value then nextIndex=index%#choices+1; break end
        end
        store.data[key]=choices[nextIndex]; changed()
    end
    local function syncEntry(row)
        row.syncing=true; row.draft=false
        call(row.value,"SetText",tostring(store.data[row.key])); row.syncing=false
    end
    local function edit(parent,id,x,y,width,height)
        local value=widget("x2editbox",parent,id,x,y,width,height)
        style(value,12,colors.text,"CENTER"); surface(value,colors.deep,0,0,width,height)
        call(value,"EnablePick",true); call(value,"Clickable",true)
        call(value,"ClearTextOnEnter",false); call(value,"SetMaxTextLength",16); call(value,"SetInset",4,0,4,0)
        return value
    end
    local function addRow(page,key,title,kind,y,choices,low,high,step,suffix)
        local container=widget("emptywidget",pages[page],key.."_row",0,y,CONTENT_WIDTH,36)
        surface(container,colors.row,0,0,CONTENT_WIDTH,36)
        label(container,key.."_label",title,12,0,key=="hover_shortcut" and 146 or 300,36,14)
        local row={key=key,kind=kind,container=container}
        if kind=="number" then
            row.value=edit(container,key.."_value",372,3,104,30)
            label(container,key.."_unit",suffix or "",516,3,32,30,11,colors.muted)
            row.commit=function(explicit)
                local ok,raw=call(row.value,"GetText")
                if not row.draft and raw==tostring(store.data[key]) then
                    if explicit==true then notice=nil; refresh() end
                    return true
                end
                local value=ok and type(raw)=="string" and tonumber(raw) or nil
                if not bridge.number(value) then
                    syncEntry(row); notice=title..": enter a number from "..low.." to "..high.."."
                    refresh(); return false
                end
                value=math.floor(math.max(low,math.min(high,value))); row.draft=false
                if value~=store.data[key] then store.data[key]=value; changed()
                else notice=nil; syncEntry(row); refresh() end
                return true
            end
            bind(row.value,"OnTextChanged",function() if not row.syncing then row.draft=true end end)
            bind(row.value,"OnEnterPressed",function() row.commit(true); call(row.value,"ClearFocus") end)
            bind(row.value,"OnKillFocus",row.commit)
            row.minus=button(container,key.."_minus","-",334,3,32,30,function()
                if row.draft then row.commit() end
                store.data[key]=math.max(low,store.data[key]-step); changed()
            end)
            row.plus=button(container,key.."_plus","+",482,3,32,30,function()
                if row.draft then row.commit() end
                store.data[key]=math.min(high,store.data[key]+step); changed()
            end)
        else
            row.button=button(container,key.."_choice","",kind=="toggle" and 447 or 334,3,kind=="toggle" and 96 or 209,30,function()
                if kind=="toggle" then toggle(key) else cycle(key,choices) end
            end)
            row.button.switch=kind=="toggle"
        end
        rows[page][#rows[page]+1]=row
        return row
    end
    local function commitHex(explicit)
        if not hexField then return true end
        local ok,raw=call(hexField.value,"GetText")
        if not hexField.draft and raw==store.data[customKey] then
            if explicit==true then notice=nil; refresh() end
            return true
        end
        local value=ok and Appearance.hex(raw) or nil
        hexField.draft=false
        if not value then
            hexField.key=customKey; syncEntry(hexField)
            notice="Enter six colour digits, for example #328093."; refresh(); return false
        end
        if store.data[customKey]~=value then store.data[customKey]=value; changed()
        else notice=nil; hexField.key=customKey; syncEntry(hexField); refresh() end
        return true
    end
    local function syncRGB()
        local value=Appearance.rgb(store.data[customKey])
        for index,row in ipairs(rgbFields) do
            if not row.draft then
                row.syncing=true
                call(row.value,"SetText",tostring(math.floor(value[index]*255+.5)))
                row.syncing=false
            end
        end
    end
    local function discardColourDrafts()
        if hexField then hexField.draft=false end
        for _,row in ipairs(rgbFields) do row.draft=false end
    end
    commitRGB=function(explicit)
        local values,dirty={},false
        for index,row in ipairs(rgbFields) do
            dirty=dirty or row.draft
            local ok,raw=call(row.value,"GetText")
            local value=ok and type(raw)=="string" and tonumber(raw) or nil
            if not bridge.number(value) then
                for _,entry in ipairs(rgbFields) do entry.draft=false end
                syncRGB()
                notice="Red, green and blue each need a number from 0 to 255."
                refresh()
                return false
            end
            values[index]=math.floor(math.max(0,math.min(255,value)))
        end
        if not dirty then
            if explicit==true then notice=nil; refresh() end
            return true
        end
        local value=string.format("#%02X%02X%02X",values[1],values[2],values[3])
        discardColourDrafts()
        if store.data[customKey]~=value then store.data[customKey]=value; changed()
        else notice=nil; syncRGB(); refresh() end
        return true
    end
    commitEntries=function()
        for _,pageRows in pairs(rows) do
            for _,row in ipairs(pageRows) do
                if row.kind=="number" and row.draft then row.commit(); call(row.value,"ClearFocus") end
            end
        end
        if hexField and hexField.draft then commitHex(); call(hexField.value,"ClearFocus") end
        local rgbDirty=false
        for _,row in ipairs(rgbFields) do rgbDirty=rgbDirty or row.draft end
        if rgbDirty then
            commitRGB()
            for _,row in ipairs(rgbFields) do call(row.value,"ClearFocus") end
        end
    end
    local examples={
        party={"Skoal","Cleric",100,12},raid={"Rowan","Darkrunner",54,24},
        self={"You","Templar",85,0},bloodlust={"Kiera","Spellsinger",70,31},
        friendly={"Tarin","Spellsinger",21,31},
    }
    updatePreview=function()
        if not built or not s.visible or s.worldPreview or not previewRenderer then return end
        local p=store.data
        local scale=math.min(1,246/p.width,54/p.height)
        local width,height=math.max(3,p.width*scale),math.max(3,p.height*scale)
        local sp={}
        for k,v in pairs(p) do sp[k]=v end
        if scale<1 then sp.names=false;sp.health_text=false;sp.distance=false end
        sample.store.data=sp
        local demo={}
        local order={sample.relation}
        for _,role in ipairs({"party","raid",p.show_bloodlust and "bloodlust" or "friendly","self"}) do
            if role~=sample.relation and #order<3 then order[#order+1]=role end
        end
        for i,role in ipairs(order) do
            local e=examples[role]
            local class=i==1 and p.palette=="class" and sample.class or e[2]
            local hp=i==1 and sample.hp or e[3]
            local purple=role=="bloodlust"
            local tag=role=="self" and "You" or role=="party" and "Party" or role=="raid" and "Raid" or "Friendly"
            if p.palette=="class" then tag=class end
            if purple then tag=p.show_bloodlust and "Bloodlust" or "Bloodlust off" end
            call(sample.captions[i],"SetText",tag.."   /   "..hp.."%")
            demo[i]={id="example"..i,token="example"..i,name=e[1],class=class,
                relationship=purple and "raid" or role,bloodlust=purple,hp=hp,max_hp=100,mp=92-i*17,max_mp=100,
                distance=e[4],x=(270-width)/2,y=45+(i-1)*72-height/2,
                width=width,height=height,target=i==1 and sample.focused,preview=true,selectable=false}
        end
        previewRenderer.paint(demo,nil)
        call(sample.note,"SetText",scale<1 and "Scaled example" or "Live preview")
        call(sample.summary,"SetText",p.width.." x "..p.height.." px")
        local room=p.height-2-(p.mana and 3 or 0)
        local message="Long names shorten. Distance moves below when space allows."
        if room<9 then message="Increase bar height to show text."
        elseif room<p.font_size then message="Text fits at "..room.." px. Increase bar height for "..p.font_size.." px."
        elseif scale<1 then message="Use Preview on screen to check text at full size." end
        call(sample.textHelp,"SetText",message)
    end
    local function refreshColours()
        local prefs=store.data
        for key,value in pairs(paletteButtons) do setButton(value,labels[key],prefs.palette==key) end
        show(colourGroups.original,s.page=="colours" and prefs.palette=="original")
        local byClass=prefs.palette=="class"
        local editing=byClass or prefs.palette=="custom"
        show(colourGroups.custom,s.page=="colours" and editing)
        show(colourGroups.info,s.page=="colours" and not editing and prefs.palette~="original")
        local pagesCount=math.ceil(#roster.order/perPage)
        if byClass then customKey="class_"..Appearance.classKey(sample.class)
        else customKey=lastCustomKey end
        classRevision=roster.revision
        call(colourDescription,"SetText",byClass and "Group classes have a gold stripe. Frequent past classes follow." or pageDefinitions[2][4])
        show(classPrev.object,byClass);show(classNext.object,byClass);show(classPageText,byClass)
        setButton(classPrev,"Prev",false);setButton(classNext,"Next",false)
        call(classPageText,"SetText",classPage.." / "..pagesCount)
        for i,value in ipairs(classButtons) do
            local key=roster.order[(classPage-1)*perPage+i]
            value.key=key
            show(value.object,byClass and key~=nil)
            if byClass and key then
                setButton(value,Appearance.classNames[key],customKey=="class_"..key)
                tint(value.chip,Appearance.rgb(prefs["class_"..key]))
                show(value.marker,roster.current[key]~=nil)
            end
        end
        for _,value in ipairs(fieldButtons) do
            show(value.object,not byClass)
            if value.chip then tint(value.chip,Appearance.rgb(prefs[value.key])) end
        end
        for key,value in pairs(originalButtons) do setButton(value,key=="auto" and "By relationship" or labels[key],prefs.original_colour==key) end
        for key,value in pairs(customModeButtons) do setButton(value,key=="fixed" and "Single colour" or "By relationship",prefs.custom_mode==key) end
        for key,value in pairs(customButtons) do setButton(value,nil,customKey==key) end
        if hexField then
            hexField.key=customKey
            if not hexField.draft then syncEntry(hexField) end
            tint(hexSwatch,Appearance.rgb(prefs[customKey]))
            local title=byClass and sample.class or ""
            for _,field in ipairs(customFields) do if field[1]==customKey then title=field[2]; break end end
            local count=byClass and roster.current[Appearance.classKey(sample.class)]
            call(hexTitle,"SetText","Editing  /  "..title..(count and "   ("..count.." in group)" or ""))
            syncRGB()
        end
        local descriptions={
            health="Bars turn from green to amber to red as health falls.",
            ally="Friendly players use blue. Bloodlust can override this colour.",
            class="Players with an unknown class use blue.",
        }
        call(colourHint,"SetText",descriptions[prefs.palette] or "")
    end
    refresh=function()
        if not built then return end
        for page,pageRows in pairs(rows) do
            show(pages[page],s.page==page)
            for _,row in ipairs(pageRows) do
                show(row.container,s.page==page)
                if row.kind=="number" then if not row.draft then syncEntry(row) end
                elseif row.kind=="toggle" then setButton(row.button,store.data[row.key] and "On" or "Off",store.data[row.key])
                elseif row.kind=="choice" then
                    local value=store.data[row.key]
                    local title=labels[value] or tostring(value).." ms"
                    setButton(row.button,title,true)
                elseif row.kind=="presets" then
                    for _,preset in ipairs(row.presets) do
                        local selected=true
                        for key,value in pairs(preset.values) do if store.data[key]~=value then selected=false; break end end
                        setButton(preset.button,preset.title,selected)
                    end
                end
            end
        end
        for page,tab in pairs(tabs) do setButton(tab,tab.title,s.page==page) end
        setButton(enabledButton,store.data.enabled and "Bars on" or "Bars off",store.data.enabled)
        setButton(hoverButton,(callbacks.linked() and "Hover for both  " or "Hover select  ")..(store.data.hover and "On" or "Off"),store.data.hover)
        setButton(previewButton,s.worldPreview and "Hide screen preview" or "Preview on screen",s.worldPreview)
        for key,value in pairs(sample.buttons) do
            setButton(value,nil,key=="focus" and sample.focused or key==sample.relation)
        end
        setButton(sample.health,sample.hp.."% HP",false)
        for key,group in pairs(directChoices) do
            for choice,value in pairs(group) do setButton(value,nil,store.data[key]==choice) end
        end
        refreshColours()
        local p=store.data
        local hint="Click a number to type it. Press Enter to save."
        if s.page=="colours" then hint=p.show_bloodlust and "Bloodlust overrides all colours. Toggle in Visibility." or "Bloodlust highlighting is off in Visibility."
        elseif s.page=="text" then hint="Narrow plates hide HP first. Very short bars hide both labels."
        elseif s.page=="display" then hint="Selecting another friendly player can show their bar."
        elseif s.page=="targeting" then hint="Hold Ctrl + Alt to pause hover. Move off a bar to keep your target."
        elseif s.page=="native" then hint="The cover stays within your bar." end
        if not p.enabled then hint="Bars are off. Turn them on above to see real players."
        elseif s.page=="display" and not p.show_team and not p.show_self and not p.show_target then
            hint="No players selected. Turn on at least one group."
        elseif s.page=="targeting" and not p.click and not p.hover then
            hint=p.right_toggle and "Right-click a group bar to turn hover on." or "Display only. Mouse clicks pass through."
        elseif p.height<(p.mana and 14 or 11) and (p.names or p.health_text) then
            hint="Increase bar height to show text." end
        setButton(resetButton,resetPending and "Confirm reset" or "Defaults",resetPending)
        call(sample.hint,"SetText",hint)
        call(statusLabel,"SetText",notice or store.status or "Changes save automatically")
        updatePreview()
    end
    local function stopMoving() call(root,"StopMovingOrSizing") end
    local function buildColours()
        local page=pages.colours
        for index,key in ipairs({"health","ally","class","original","custom"}) do
            paletteButtons[key]=button(page,"palette_"..key,labels[key],(index-1)*112,61,102,30,function()
                commitEntries()
                if key=="class" then
                    roster.scan();classPage=1
                    sample.relation="party"
                    sample.class=Appearance.classNames[roster.order[1]]
                end
                store.data.palette=key; changed()
            end)
        end
        colourGroups.original=widget("emptywidget",page,"original_colours",0,103,550,242)
        label(colourGroups.original,"original_colour_help","Use the old colours automatically, or pick one for every bar.",8,0,532,24,12,colors.muted)
        originalButtons.auto=button(colourGroups.original,"original_colour_auto","By relationship",8,33,532,30,function()
            store.data.original_colour="auto"; changed()
        end)
        for index,key in ipairs(Appearance.originalOrder) do
            local column,line=(index-1)%3,math.floor((index-1)/3)
            originalButtons[key]=button(colourGroups.original,"original_colour_"..key,labels[key],8+column*180,78+line*49,172,40,function()
                store.data.original_colour=key; changed()
            end,Appearance.originalColors[key])
        end
        label(colourGroups.original,"original_mapping","Your plate is yellow. Your party is blue.",8,177,532,20,11,colors.muted)
        label(colourGroups.original,"original_allies","Other allies are green.",8,197,532,20,11,colors.muted)
        label(colourGroups.original,"original_manual","Change the Bloodlust colour under Custom.",8,217,532,20,11,colors.muted)
        colourGroups.custom=widget("emptywidget",page,"custom_colours",0,103,550,242)
        customModeButtons.fixed=button(colourGroups.custom,"custom_mode_fixed","Single colour",8,0,260,28,function()
            commitEntries(); store.data.custom_mode="fixed"; changed()
        end)
        customModeButtons.relationship=button(colourGroups.custom,"custom_mode_relationship","By relationship",280,0,260,28,function()
            commitEntries(); store.data.custom_mode="relationship"; changed()
        end)
        for index,entry in ipairs(customFields) do
            local key,title=entry[1],entry[2]
            local column,line=(index-1)%3,math.floor((index-1)/3)
            customButtons[key]=button(colourGroups.custom,"edit_"..key,title,8+column*180,35+line*25,172,23,function()
                commitEntries()
                lastCustomKey=key
                local role=key:sub(8)
                if examples[role] then sample.relation=role end
                refresh()
            end)
            local v=customButtons[key]
            v.key=key;v.chip=surface(v.object,colors.gold,5,5,10,13)
            fieldButtons[#fieldButtons+1]=v
        end
        for _,v in pairs(customModeButtons) do fieldButtons[#fieldButtons+1]=v end
        for i=1,perPage do
            local v
            v=button(colourGroups.custom,"class_cell_"..i,"",8+((i-1)%4)*134,
                math.floor((i-1)/4)*27,130,25,function()
                    local name=Appearance.classNames[v.key]
                    if name then commitEntries();sample.relation="party";sample.class=name;refresh() end
                end)
            style(v.object,12,colors.text,"CENTER")
            v.chip=surface(v.object,colors.gold,6,6,9,13)
            v.marker=surface(v.object,colors.gold,0,0,3,25)
            classButtons[i]=v
        end
        local function turn(delta)
            commitEntries()
            classPage=1+(classPage-1+delta)%math.ceil(#roster.order/perPage)
            sample.class=Appearance.classNames[roster.order[(classPage-1)*perPage+1]]
            refresh()
        end
        classPrev=button(colourGroups.custom,"class_prev","Prev",343,135,57,20,function() turn(-1) end)
        classPageText=label(colourGroups.custom,"class_page","",400,135,81,20,12,colors.muted,"CENTER")
        classNext=button(colourGroups.custom,"class_next","Next",481,135,59,20,function() turn(1) end)
        hexTitle=label(colourGroups.custom,"custom_edit_title","",8,135,330,20,12,colors.muted)
        hexField={key=customKey,value=edit(colourGroups.custom,"custom_hex_value",8,157,125,27)}
        hexSwatch=surface(colourGroups.custom,colors.active,142,157,40,27)
        button(colourGroups.custom,"custom_hex_apply","Apply code",192,157,110,27,function() commitHex(true) end)
        button(colourGroups.custom,"custom_hex_reset","Reset this colour",312,157,228,27,function()
            discardColourDrafts(); store.data[customKey]=store.defaults()[customKey]; changed()
        end)
        bind(hexField.value,"OnTextChanged",function() if not hexField.syncing then hexField.draft=true end end)
        bind(hexField.value,"OnEnterPressed",function() commitHex(true); call(hexField.value,"ClearFocus") end)
        bind(hexField.value,"OnKillFocus",commitHex)
        for index,channel in ipairs({"R","G","B"}) do
            local x=8+(index-1)*100
            label(colourGroups.custom,"custom_rgb_"..index.."_label",channel,x,189,18,24,12,colors.muted)
            local row={value=edit(colourGroups.custom,"custom_rgb_"..index.."_value",x+20,189,67,24)}
            rgbFields[index]=row
            call(row.value,"SetMaxTextLength",8)
            bind(row.value,"OnTextChanged",function() if not row.syncing then row.draft=true end end)
            bind(row.value,"OnEnterPressed",function() commitRGB(true); call(row.value,"ClearFocus") end)
            bind(row.value,"OnKillFocus",commitRGB)
        end
        label(colourGroups.custom,"custom_rgb_help","RGB values from 0 to 255",312,189,228,24,11,colors.muted)
        for index,key in ipairs(Appearance.originalOrder) do
            button(colourGroups.custom,"custom_swatch_"..key,labels[key],8+(index-1)*90,218,82,23,function()
                local c=Appearance.originalColors[key]
                local value=string.format("#%02X%02X%02X",math.floor(c[1]*255+.5),math.floor(c[2]*255+.5),math.floor(c[3]*255+.5))
                discardColourDrafts(); store.data[customKey]=value; changed()
            end,Appearance.originalColors[key])
        end
        colourGroups.info=widget("emptywidget",page,"colour_info",0,103,550,242)
        surface(colourGroups.info,colors.panel,0,0,550,142)
        label(colourGroups.info,"colour_info_title","Your current colour mode",14,12,522,26,15)
        colourHint=label(colourGroups.info,"colour_info_text","",14,49,522,65,12,colors.muted)
    end
    local function choices(page,key,title,y,options)
        local area=pages[page]
        label(area,key.."_label",title,12,y,175,36,14)
        local group={}
        directChoices[key]=group
        for i,entry in ipairs(options) do
            local value=entry[1]
            group[value]=button(area,key.."_"..i,entry[2],190+(i-1)*91,y+2,87,32,function()
                store.data[key]=value;changed()
            end)
        end
    end
    local function leavePreview()
        s.worldPreview=false
        if callbacks.preview then callbacks.preview(false) end
        show(previewExit,false);show(root,true);call(root,"Raise");refresh()
    end
    function s.practiceTarget(row)
        if not s.worldPreview or not s.crowd then return end
        local p=store.data
        local message=row and ("Target   "..row.name.."    /    "..row.hp.."% HP")
            or (p.click and p.hover and "Click or hover over a bar")
            or (p.click and "Left-click a bar to select")
            or (p.hover and "Move onto a bar to select") or "Display only"
        call(sample.practiceLabel,"SetText",message)
    end
    local function startPreview(crowd)
        commitEntries()
        s.crowd=crowd;s.worldPreview=true;s.paused=false;previewTime=crowd and 60 or 15
        local w,h=bridge.extent()
        local width=crowd and 604 or 340
        place(previewExit,"UIParent",math.max(0,math.floor((w-width)/2)),h-68,width,52)
        place(sample.exitBg,previewExit,0,0,width,52)
        show(sample.pause.object,crowd);show(sample.practiceLabel,crowd);show(sample.practiceHelp,crowd)
        if crowd then
            local p=store.data
            local how=p.modifier=="none" and "Hover" or labels[p.modifier].." + hover"
            local help=p.hover and (how.."   /   "..p.hover_delay.." ms") or "Hover off"
            call(sample.practiceHelp,"SetText","Practice only   /   "..help)
            setButton(sample.pause,"Pause motion",false)
            s.practiceTarget()
        end
        place(sample.returnButton.object,previewExit,width-181,6,175,40)
        setButton(sample.returnButton,"Back to settings   "..previewTime.."s",false)
        show(root,false);show(previewExit,true);call(previewExit,"Raise")
        if callbacks.preview then callbacks.preview(true) end
    end
    local function build()
        local ok,object=call(interface,"CreateEmptyWindow","mazrim_rf_plates_settings","UIParent")
        if not ok or not object then return false end
        root=object; widgets[#widgets+1]=root
        call(root,"SetExtent",WIDTH,HEIGHT);call(root,"EnablePick",true);call(root,"Clickable",true)
        surface(root,colors.edge,0,0,WIDTH,HEIGHT)
        surface(root,colors.canvas,1,1,WIDTH-2,HEIGHT-2)
        header=widget("emptywidget",root,"header",2,2,WIDTH-4,62)
        surface(header,colors.panel,0,0,WIDTH-4,62)
        image(header,280,0,64,64,15,4,54,54)
        label(header,"title","Overhead Bars",78,4,240,32,24)
        button(root,"raid_back","Raid frames",301,16,95,34,callbacks.back)
        button(root,"hover_key","Hover key",402,16,99,34,callbacks.manage)
        countLabel=label(header,"counts","Party and raid",79,35,218,19,12,colors.muted)
        hoverButton=button(root,"hover_quick","",510,16,166,34,function() toggle("hover") end)
        enabledButton=button(root,"enabled","",686,16,139,34,function() toggle("enabled") end)
        enabledButton.switch=true;hoverButton.switch=true
        button(root,"close","X",838,16,36,34,function() s.close() end)
        call(header,"EnableDrag",true)
        bind(header,"OnDragStart",function() call(root,"StartMoving") end)
        bind(header,"OnDragStop",stopMoving);bind(header,"OnDragEnd",stopMoving)
        surface(root,colors.line,20,114,856,1)
        for i,entry in ipairs(pageDefinitions) do
            local key,title=entry[1],entry[2]
            rows[key]={}
            pages[key]=widget("emptywidget",root,"page_"..key,326,130,CONTENT_WIDTH,374)
            label(pages[key],"page_title_"..key,entry[3],0,0,540,27,20,colors.gold)
            local description=label(pages[key],"page_description_"..key,entry[4],1,29,546,22,13,colors.muted)
            if key=="colours" then colourDescription=description end
            local tab=button(root,"tab_"..key,title,20+(i-1)*144,74,136,34,function()
                commitEntries();s.page=key;resetPending=false;notice=nil;refresh()
            end)
            tab.accent=surface(tab.object,colors.gold,1,31,134,2)
            tab.title=title;tabs[key]=tab
        end
        surface(root,colors.edge,20,130,272,374)
        surface(root,colors.panel,21,131,270,372)
        sample.note=label(root,"demo_note","",31,132,153,32,15,colors.text)
        sample.summary=label(root,"demo_summary","",178,132,102,32,12,colors.muted,"RIGHT")
        sample.host=widget("emptywidget",root,"demo",21,165,270,220)
        passive(sample.host)
        surface(sample.host,colors.deep,0,0,270,220)
        image(sample.host,0,0,270,220,0,0,270,220)
        for i=1,3 do
            local caption=label(sample.host,"caption_"..i,"",0,(i-1)*72,270,18,12,colors.text,"CENTER")
            call(bridge.member(caption,"style"),"SetShadow",true)
            sample.captions[i]=caption
        end
        sample.store={data=store.data}
        previewRenderer=Renderer.new(api,bridge,sample.store,{parent=sample.host,prefix="mazrim_rf_plates_settings_preview",passive=true})
        label(root,"demo_tip","Try a different top plate",32,389,245,23,12,colors.muted)
        for i,entry in ipairs({{"party","Party"},{"raid","Raid"},{"self","You"},{"bloodlust","Bloodlust"}}) do
            local key,title=entry[1],entry[2]
            sample.buttons[key]=button(root,"demo_"..key,title,31+(i-1)*56,416,i==4 and 83 or 51,31,function()
                sample.relation=key;refresh()
            end)
        end
        sample.buttons.focus=button(root,"demo_focus","Selected",31,456,122,34,function()
            sample.focused=not sample.focused;refresh()
        end)
        sample.health=button(root,"demo_hp","",161,456,121,34,function()
            sample.hp=sample.hp==100 and 55 or sample.hp==55 and 20 or 100;refresh()
        end)
        surface(root,colors.line,307,133,1,370)
        local presetRow=widget("emptywidget",pages.appearance,"presets",0,57,550,40)
        local presets={
            {title="Native",values={width=76,height=20}},
            {title="Compact",values={width=126,height=14,font_size=11,opacity=95,names=true,health_text=false,mana=false}},
            {title="Healer",values={width=166,height=20,font_size=12,opacity=100,names=true,health_text=true,mana=true,focus_health=false}},
            {title="Large",values={width=206,height=24,font_size=14,opacity=100,names=true,health_text=true,mana=true}},
            {title="Tall",values={width=84,height=40}},
        }
        for i,preset in ipairs(presets) do
            preset.button=button(presetRow,"preset_"..i,preset.title,(i-1)*111,1,105,35,function()
                commitEntries()
                for k,v in pairs(preset.values) do store.data[k]=v end
                changed()
            end)
        end
        rows.appearance[#rows.appearance+1]={kind="presets",container=presetRow,presets=presets}
        addRow("appearance","width","Width","number",109,nil,76,500,10," px")
        addRow("appearance","height","Height","number",152,nil,6,500,2," px")
        addRow("appearance","offset","Vertical offset","number",195,nil,-120,80,4," px")
        addRow("appearance","opacity","Opacity","number",238,nil,30,100,5,"%")
        addRow("appearance","quiet_full","Dim full health bars","toggle",281)
        buildColours()
        addRow("text","font_size","Text size","number",62,nil,9,18,1," px")
        for i,e in ipairs({{"names","Player name"},{"health_text","Health percentage"},{"mana","Mana along the bottom"},{"distance","Distance in metres"}}) do
            addRow("text",e[1],e[2],"toggle",62+i*41)
        end
        sample.textHelp=label(pages.text,"text_help","",10,267,530,28,13,colors.muted)
        addRow("display","range","Maximum distance","number",62,nil,10,120,5," m")
        for i,e in ipairs({{"show_team","Party and raid members"},{"show_self","My character"},{"show_target","Current friendly target"},{"hide_full","Hide full health unless targeted"},{"show_dead","Dead players"},{"show_bloodlust","Highlight Bloodlust"}}) do
            addRow("display",e[1],e[2],"toggle",62+i*43)
        end
        addRow("targeting","hover","Hover to select","toggle",57)
        choices("targeting","modifier","Required key",98,{{"none","None"},{"shift","Shift"},{"control","Ctrl"},{"alt","Alt"}})
        choices("targeting","hover_delay","Hover delay",139,{{0,"Instant"},{50,"50 ms"},{100,"100 ms"},{200,"200 ms"}})
        addRow("targeting","click","Left-click to select","toggle",180)
        addRow("targeting","right_toggle","Right-click a bar to toggle hover","toggle",221)
        addRow("targeting","focus_health","HP only on target or hover","toggle",262)
        button(pages.targeting,"manage_hover","Hover shortcut",0,304,550,35,callbacks.manage)
        shortcutHelp=label(pages.targeting,"targeting_help","Choose which hover controls follow your hotbar key.",6,344,540,27,12,colors.muted)
        addRow("native","native_cover","Cover the original plate","toggle",64)
        local nativeHelp=widget("emptywidget",pages.native,"native_help",0,118,CONTENT_WIDTH,242)
        surface(nativeHelp,colors.panel,0,0,550,242)
        label(nativeHelp,"native_help_title","Still seeing the old name?",16,12,505,29,17,colors.gold)
        label(nativeHelp,"native_help_body","The cover matches your bar. A smaller bar can leave edges visible.",16,49,518,25,13)
        label(nativeHelp,"native_help_align","Centre it over the original and choose the closest size.",16,76,518,25,13)
        for i,size in ipairs({{76,20},{84,40}}) do
            button(nativeHelp,"match_"..i,"Align  "..size[1].." x "..size[2],16+(i-1)*261,112,252,34,function()
                store.data.width,store.data.height=size[1],size[2]
                store.data.offset=0;store.data.native_cover=true;changed()
            end)
        end
        label(nativeHelp,"native_options_guide","Game Settings > Name Info",16,178,290,36,13,colors.muted)
        button(nativeHelp,"native_options","Open game options",317,178,211,36,function()
            local opened=false
            if type(callbacks.openGameOptions)=="function" then
                local ok,value=pcall(callbacks.openGameOptions);opened=ok and value==true
            end
            if opened then s.close() else notice="Open game Options manually.";refresh() end
        end)
        rows.native[#rows.native+1]={kind="help",container=nativeHelp}
        surface(root,colors.line,20,517,856,1)
        sample.hint=label(root,"hint","",21,525,440,21,12,colors.text)
        statusLabel=label(root,"status","",21,547,440,22,12,colors.gold)
        local function restore(values)
            discardColourDrafts()
            for _,pageRows in pairs(rows) do for _,r in ipairs(pageRows) do r.draft=false end end
            local x,y=store.data.launcher_x,store.data.launcher_y
                store.data=copyPrefs(values)
            store.data.launcher_x,store.data.launcher_y=x,y
            changed()
        end
        resetButton=button(root,"reset","Defaults",465,532,104,35,function()
            if resetPending then restore(store.defaults())
            else resetPending=true;notice="Click Confirm reset to restore all settings.";refresh() end
        end)
        button(root,"undo","Undo edits",576,532,92,35,function()
            if originalState then restore(originalState) end
        end)
        previewButton=button(root,"world_preview","Preview on screen",675,532,125,35,function() startPreview(false) end)
        previewButton.primary=true
        button(root,"crowd","Raid test",807,532,69,35,function() startPreview(true) end)
        local made,exit=call(interface,"CreateEmptyWindow","mazrim_rf_plates_preview_exit","UIParent")
        if not made or not exit then return false end
        previewExit=exit;widgets[#widgets+1]=exit
        show(exit,false)
        sample.exitBg=surface(exit,colors.canvas,0,0,340,52)
        sample.practiceLabel=label(exit,"practice_target","",14,3,274,24,15,colors.gold)
        sample.practiceHelp=label(exit,"practice_help","",14,26,280,22,12,colors.muted)
        sample.pause=button(exit,"pause_motion","Pause motion",294,6,121,40,function()
            s.paused=not s.paused
            setButton(sample.pause,s.paused and "Resume motion" or "Pause motion",s.paused)
        end)
        sample.returnButton=button(exit,"return","Back to settings",159,6,175,40,leavePreview)
        sample.returnButton.primary=true
        built=not failed;show(root,false)
        return built
    end
    function s.open()
        if disposed then return false end
        if not built and not build() then s.dispose(); return false end
        if s.worldPreview then leavePreview();return true end
        if not s.visible then
            if store.data.palette=="class" then
                roster.scan();classPage=1;sample.class=Appearance.classNames[roster.order[1]]
            end
            originalState=copyPrefs(store.data);resetPending=false;notice=nil
            local width,height=bridge.extent()
            panelX=math.max(0,math.floor((width-WIDTH)/2)); panelY=math.max(0,math.floor((height-HEIGHT)/2))
            place(root,"UIParent",panelX,panelY,WIDTH,HEIGHT)
        end
        s.visible=true; refresh(); show(root,true); call(root,"Raise")
        return true
    end
    function s.raise() if not disposed and s.visible then call(s.worldPreview and previewExit or root,"Raise") end end
    function s.refresh() if not disposed and built then refresh() end end
    function s.close()
        if s.visible then commitEntries() end
        s.visible=false; s.worldPreview=false;show(previewExit,false)
        if callbacks.preview then callbacks.preview(false) end
        if previewRenderer then previewRenderer.hide() end
        stopMoving(); show(root,false)
    end
    function s.contains(x,y)
        if not s.visible or type(x)~="number" or type(y)~="number" then return false end
        local ok,px,py=call(root,"GetOffset")
        if ok and type(px)=="number" and type(py)=="number" then panelX,panelY=px,py end
        return x>=panelX and x<=panelX+WIDTH and y>=panelY and y<=panelY+HEIGHT
    end
    function s.tick(dt)
        if disposed or not s.visible then return end
        local ms=type(dt)=="number" and dt or 0
        if s.worldPreview then
            local prev=math.ceil(previewTime)
            previewTime=math.max(0,previewTime-ms/1000)
            if previewTime<=0 then leavePreview();return end
            if prev~=math.ceil(previewTime) then
                setButton(sample.returnButton,"Back to settings   "..math.ceil(previewTime).."s",false)
            end
            return
        end
        statusTime=statusTime+ms
        if statusTime<100 then return end
        statusTime=0
        if s.page=="colours" and store.data.palette=="class" and classRevision~=roster.revision then refreshColours() end
        updatePreview()
        if callbacks.counts then call(countLabel,"SetText",callbacks.counts() or "") end
    end
    function s.dispose()
        if not disposed then s.close(); disposed=true end
        local cleaned=true
        if previewRenderer then if previewRenderer.dispose() then previewRenderer=nil else cleaned=false end end
        if previewRenderer then return false end
        for index=#handlers,1,-1 do
            local binding=handlers[index]
            local ok,result=call(binding[1],"ReleaseHandler",binding[2])
            if ok and result~=false then table.remove(handlers,index) else cleaned=false end
        end
        for index=#widgets,1,-1 do
            show(widgets[index],false)
            local ok,result=call(interface,"Free",widgets[index])
            if ok and result~=false then
                local object=widgets[index]
                for handlerIndex=#handlers,1,-1 do if handlers[handlerIndex][1]==object then table.remove(handlers,handlerIndex) end end
                table.remove(widgets,index)
            else cleaned=false; break end
        end
        return cleaned and #handlers==0 and #widgets==0
    end
    return s
end
return Settings

