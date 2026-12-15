-- Shared, on-demand panel. No global key listener, login dialog or polling.
local D={}
function D.new(api,b,h,p,alive)
    local ui=api.Interface
    local dialog,objects,rows,choices={},{},{},{}
    local root,main,picker,heading,assigned,message,group,done,help,clear,pg,tip,choose,keyHelp
    local states={}
    local news,instructions
    local moving,posX,posY=false,nil,nil
    local first,page,items=false,1,{}
    local gold={.96,.8,.49}
    local cream={.98,.93,.81}
    local muted={.83,.77,.66}
    local teal={.55,.92,.82}
    local function call(o,k,...) local ok,val=b.call(o,k,...);if ok then return val end end
    local function show(o,v) call(o,"Show",v) end
    local function text(o,t) call(o,"SetText",t) end
    local function colour(o,c) call(o,"SetColor",c[1],c[2],c[3],1) end
    local function place(w,parent,x,y,width,height)
        call(w,"SetExtent",width,height);call(w,"AddAnchor","TOPLEFT",parent,x,y)
    end
    local function bg(w,x,y,width,height,c)
        local fill=call(w,"CreateColorDrawable",c[1],c[2],c[3],1,"background")
        place(fill,w,x,y,width,height);show(fill,true)
        return fill
    end
    local function make(kind,parent,id,x,y,width,height)
        local w=call(ui,"CreateWidget",kind,"mrf_hover_"..id,parent)
        if not w then dialog.failed=true;return end
        objects[#objects+1]=w
        place(w,parent,x,y,width,height)
        call(w,"EnablePick",kind=="button");call(w,"Clickable",kind=="button")
        show(w,true);return w
    end
    local function style(o,c,size,align)
        local st=b.member(o,"style")
        colour(st,c);call(st,"SetFontSize",size)
        call(st,"SetAlign",b.member(ALIGN,align))
    end
    local function label(parent,id,x,y,width,height,t,size,c)
        local w=make("label",parent,id,x,y,width,height)
        style(w,c or cream,size or 14,"LEFT");text(w,t);return w
    end
    local function position()
        local width,height=b.extent()
        local right,bottom=math.max(0,width-590),math.max(0,height-410)
        posX=math.floor(math.max(0,math.min(posX or right/2,right)))
        posY=math.floor(math.max(0,math.min(posY or bottom/2,bottom)))
        call(root,"RemoveAllAnchors")
        place(root,"UIParent",posX,posY,590,410)
    end
    local function stopMoving()
        if not moving then return end
        moving=false
        call(root,"StopMovingOrSizing")
        local ok,x,y=b.call(root,"GetOffset")
        if not ok or not b.number(x) or not b.number(y) then
            ok,x,y=b.call(root,"GetEffectiveOffset")
            if ok and b.number(x) and b.number(y) then
                local scale=b.scale()
                x,y=x/scale,y/scale
            end
        end
        if ok and b.number(x) and b.number(y) then posX,posY=x,y end
        position()
    end
    local function dragHandle()
        if type(b.member(root,"StartMoving"))~="function" or type(b.member(root,"StopMovingOrSizing"))~="function" then return end
        -- Both pages share this title strip. Leave the close button and
        -- everything below the title available for normal clicks.
        local handle=make("button",root,"drag",5,4,521,36)
        local ok,enabled=b.call(handle,"EnableDrag",true)
        if not ok or enabled==false then show(handle,false);return end
        label(root,"drag_hint",433,10,93,26,"Drag to move",12,muted)
        call(handle,"SetHandler","OnDragStart",function()
            if not h.popup or not alive() or moving then return end
            call(root,"Raise")
            local started,v=b.call(root,"StartMoving")
            moving=started and v~=false
        end)
        call(handle,"SetHandler","OnDragStop",stopMoving)
        call(handle,"SetHandler","OnDragEnd",stopMoving)
    end
    local function paint(v,selected)
        v.selected=selected
        colour(v.edge,selected and gold or {.38,.32,.24})
        colour(v.fill,selected and {.30,.24,.15} or {.19,.16,.135})
        colour(b.member(v.w,"style"),selected and gold or cream)
    end
    local function button(parent,id,x,y,width,height,t,fn)
        local w=make("button",parent,id,x,y,width,height)
        local v={w=w,edge=bg(w,0,0,width,height,gold),fill=bg(w,1,1,width-2,height-2,cream)}
        style(w,cream,14,"CENTER");text(w,t);paint(v,false)
        call(w,"SetHandler","OnEnter",function() colour(v.edge,cream) end)
        call(w,"SetHandler","OnLeave",function() paint(v,v.selected) end)
        local ok,result=b.call(w,"SetHandler","OnClick",function(a,c)
            if not h.popup or not alive() then return end
            local key=type(a)=="string" and a or c
            if key==nil or key=="LeftButton" or key=="leftbutton" or key=="left" then fn() end
        end)
        if not ok or result==false then dialog.failed=true end
        return v
    end
    local function keyName(key)
        -- Shortcuts arrive as SHIFT-5 or Shift+5 depending on the client.
        return (key:gsub("SHIFT%-","Shift+"):gsub("CTRL%-","Ctrl+"):gsub("ALT%-","Alt+"))
    end
    local function render()
        show(picker,false);show(main,true)
        text(heading,first and "Set up hover targeting" or "Hover targeting")
        local linked=p.raid or p.plates
        local key=p.index>0
        local name=keyName(p.key)
        local short=key and #name<=11
        local use=short and "Use "..name or "Use key"
        local ready=key and linked and h.ready()
        text(assigned,key and (name.."     Hotbar slot "..p.index) or "No key selected")
        text(keyHelp,key and "Keep this slot empty so your shortcut works." or
            "In Shortcuts, bind an unused key to an empty hotbar slot. Leave it empty.")
        text(choose.w,key and "Change key" or "Choose key")
        paint(choose,not key or (linked and not ready))
        show(clear.w,key)
        for id,row in pairs(rows) do
            local mode=h.mode(id)
            local on=mode=="on" or (mode=="key" and p.on)
            text(row.key.w,use)
            for option,v in pairs(row) do paint(v,mode==option) end
            text(states[id],on and "Hover is on" or "Hover is off")
            colour(b.member(states[id],"style"),on and teal or muted)
        end
        show(group.w,linked)
        call(message,"SetExtent",linked and 374 or 522,36)
        local both=p.raid and p.plates
        local scope=both and "both" or p.raid and "raid frames" or "overhead bars"
        local action=p.on and "off" or "on"
        text(group.w,both and ("Turn both "..action) or ("Turn "..action.." now"))
        local msg
        if not key then
            msg=linked and "Choose a key to control "..scope.."." or "Choose a key, then select Use key for one or both rows."
        elseif not linked then
            msg="Select "..use.." for one or both rows to activate your shortcut."
        elseif not ready then
            msg="Key paused. Check the slot or choose a new key."
        else
            msg=(short and name or "Your key").." will turn hover "..action.." for "..scope.."."
        end
        text(message,msg)
        local note="Always on and Always off ignore the shortcut."
        if ready then note="Close settings and your bag before pressing the key." end
        if p.plates and not h.barsEnabled() then note="Enable Overhead bars to see player nameplates." end
        if h.saveFailed then note="Changes could not be saved for next time." end
        text(help,note)
        text(done.w,first and not key and "Maybe later" or "Done")
    end
    local function grid()
        local total=math.max(1,math.ceil(#items/15))
        page=math.min(total,math.max(1,page))
        text(pg,"Page "..page.." of "..total)
        text(tip,#items==0 and "No eligible slots. Bind a key to an empty hotbar slot, then rescan." or
            "Only empty slots with a shortcut are listed. Choose the key you want.")
        for i,v in ipairs(choices) do
            local option=items[(page-1)*15+i]
            show(v.w,option~=nil)
            if option then
                text(v.w,"#"..option.index.."    "..keyName(option.key))
                paint(v,option.index==p.index and option.key==p.key)
            end
        end
    end
    local function scan()
        items=h.scan();page=1
        for i,item in ipairs(items) do if item.index==p.index then page=math.ceil(i/15) end end
        show(main,false);show(picker,true);grid()
    end
    local function build()
        root=call(ui,"CreateEmptyWindow","mrf_hover_dialog","UIParent")
        if not root then return false end
        objects[#objects+1]=root;show(root,false)
        call(root,"EnablePick",true);call(root,"Clickable",true)
        bg(root,0,0,590,410,{.43,.34,.21});bg(root,1,1,588,408,{.12,.104,.09})
        bg(root,1,1,588,3,gold)
        main=make("emptywidget",root,"main",0,0,590,410)
        picker=make("emptywidget",root,"picker",0,0,590,410)
        heading=label(main,"title",22,10,477,30,"",22,gold)
        news=make("emptywidget",main,"news",22,40,546,29)
        bg(news,0,0,546,29,{.26,.2,.12})
        bg(news,0,0,3,29,gold)
        label(news,"news_badge",13,0,45,29,"NEW",14,gold)
        label(news,"news_text",62,0,476,29,"Nameplates added! Open Raid Frames settings > Overhead bars.",14,cream)
        instructions=make("emptywidget",main,"instructions",0,47,590,104)
        label(instructions,"intro",22,0,546,20,"Move your cursor over a player's frame or bar to target them.",14,cream)
        label(instructions,"step1",22,21,546,22,"1. Choose a shortcut",16,gold)
        keyHelp=label(instructions,"key_help",22,43,546,19,"",13,muted)
        bg(instructions,22,63,546,41,{.18,.155,.13})
        assigned=label(instructions,"binding",34,67,246,34,"",15,teal)
        call(b.member(assigned,"style"),"SetEllipsis",true)
        clear=button(instructions,"clear",284,67,119,34,"Remove key",function() h.clear();render() end)
        choose=button(instructions,"choose",411,67,149,34,"Choose key",scan)
        label(main,"step2",22,176,546,23,"2. Where should the key work?",16,gold)
        for j,rec in ipairs({{"raid","Raid frames"},{"plates","Overhead bars"}}) do
            local id,y=rec[1],205+(j-1)*46
            rows[id]={}
            label(main,id,22,y,158,20,rec[2],15)
            states[id]=label(main,id.."_state",22,y+20,158,17,"",12,muted)
            for i,pair in ipairs({{"key","Use key"},{"on","Always on"},{"off","Always off"}}) do
                local mode=pair[1]
                rows[id][mode]=button(main,id.."_"..mode,184+(i-1)*130,y,124,37,pair[2],function()
                    h.choose(id,mode);render()
                end)
            end
        end
        bg(main,22,300,546,48,{.12,.17,.16})
        message=label(main,"status",34,306,522,36,"",14,teal)
        group=button(main,"group",416,307,144,34,"",function() h.group();render() end)
        help=label(main,"help",22,358,400,36,"",13,muted)
        done=button(main,"done",436,358,132,36,"Done",h.dismiss)
        paint(done,true)
        label(picker,"picker_heading",22,12,470,34,"Choose an empty slot",22,gold)
        tip=label(picker,"tip",22,51,548,30,"",14,muted)
        for i=1,15 do
            local index=i
            choices[i]=button(picker,"slot_"..i,22+((i-1)%3)*184,96+math.floor((i-1)/3)*48,177,40,"",function()
                local item=items[(page-1)*15+index]
                if item and h.assign(item) then render()
                else text(tip,"Slot changed or unavailable. Check the slot and rescan.") end
            end)
        end
        button(picker,"prev",22,354,96,36,"Previous",function() page=page-1;grid() end)
        pg=label(picker,"page",136,354,104,36,"")
        button(picker,"next",232,354,91,36,"Next",function() page=page+1;grid() end)
        button(picker,"rescan",339,354,111,36,"Rescan",scan)
        button(picker,"back",460,354,108,36,"Back",render)
        dragHandle()
        button(root,"x",535,13,33,30,"X",h.dismiss)
        return not dialog.failed
    end
    function dialog.show(intro,announce)
        if not root and not build() then return false end
        if dialog.failed then return false end
        position()
        show(news,announce==true)
        call(instructions,"RemoveAllAnchors")
        place(instructions,main,0,announce and 71 or 47,590,104)
        first=intro;render();show(root,true);call(root,"Raise")
        return true
    end
    function dialog.hide() stopMoving();show(root,false) end
    function dialog.dispose()
        stopMoving()
        for i=#objects,1,-1 do
            local w=objects[i]
            show(w,false)
            for _,name in ipairs({"OnEnter","OnLeave","OnClick","OnDragStart","OnDragStop","OnDragEnd"}) do call(w,"ReleaseHandler",name) end
            local ok,v=b.call(ui,"Free",w)
            if ok and v~=false then table.remove(objects,i) end
        end
        return #objects==0
    end
    return dialog
end
return D
