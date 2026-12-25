-- Horn Tint | Monster Hunter Wilds, REFramework
local VERSION = "0.3.0"
local CONFIG = "HornTint.json"
local FONT = "HornTint/SourceHanSansCN-Medium.otf"
local defaults = { enabled=true, chinese=true, right=false, gray=140, renderer=1,
                   x=0, y=0, size=100, pitch=315 }
local ranges = { gray={40,240}, x={-650,350}, y={-40,450}, size={55,160}, pitch={160,500} }
local function clamp(n, low, high) return math.max(low, math.min(high, n)) end
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function settings(t)
    local out = {}
    for k, default in pairs(defaults) do
        local v = t[k]
        if type(v)~=type(default) or (type(v)=="number" and not finite(v)) then v=default end
        local r = ranges[k]
        out[k] = r and clamp(math.floor(v), r[1], r[2]) or v
    end
    -- Preserve the old underline setting. Obsolete renderer 2 now uses split text.
    out.renderer = out.renderer==3 and 3 or 1
    return out
end
local loaded, previous = pcall(json.load_file, CONFIG)
local cfg = settings(loaded and type(previous)=="table" and previous or {})
local function save() pcall(json.dump_file, CONFIG, cfg) end

-- Missing controls during scene transitions are normal.
local function call(obj, method, ...)
    if not obj then return nil end
    local ok, v = pcall(obj.call, obj, method, ...)
    if ok then return v end
    return nil
end
local function field(obj, key)
    if not obj then return nil end
    local ok, v = pcall(obj.get_field, obj, key)
    if ok and v~=nil then return v end
    return call(obj, "get_"..key)
end
local function number(v)
    if finite(v) then return v end
    if type(v)=="userdata" or type(v)=="table" then
        local n = field(v,"m_value") or field(v,"mValue") or field(v,"value__")
        if finite(n) then return n end
    end
    return nil
end
local function count(a)
    if not a then return 0 end
    local ok, n = pcall(a.get_size, a)
    if not ok or not finite(n) then n=call(a,"get_Count") or call(a,"get_Length") end
    return finite(n) and n or 0
end
local function at(a, i)
    if i<0 or i>=count(a) then return nil end
    local ok, item = pcall(a.get_element, a, i)
    if ok and item~=nil then return item end
    return call(a,"get_Item",i) or call(a,"Get",i)
end
local function enum(name, key, fallback)
    local ok, value = pcall(function()
        return number(sdk.find_type_definition(name):get_field(key):get_data(nil))
    end)
    return ok and value or fallback
end
local GUIDE = enum("app.GUIID.ID","UI020014",59)
local HORN = enum("app.WeaponDef.TYPE","WHISTLE",5)
local MONEY = enum("app.cGUICurrencyController.TYPE","MONEY",0)
local POINT = enum("app.cGUICurrencyController.TYPE","POINT",1)
local TYPE = "app.Wp05Def.WP05_MUSIC_SKILL_TYPE"
local LIMIT = clamp(enum(TYPE,"MAX",52),52,256)
local MUSIC = "("..TYPE..")"

-- The skill screen can cover a still-visible guide. Track it independently.
local menus, nextTick = {}, 0
local function watchMenu(key, class, enter, leave, shutdown)
    local td = sdk.find_type_definition(class)
    if not td then return end
    local open, close = td:get_method(enter), td:get_method(leave)
    if not open or not close or open==close then return end
    local function pass(v) return v end
    local function stop()
        menus[key] = nil
        if key~="skills" then menus.skills=nil end
        nextTick = 0
    end
    -- Install the exit first so a missing exit never leaves a permanent flag.
    sdk.hook(close,stop,pass)
    if shutdown then
        local exit = td:get_method(shutdown)
        if exit and exit~=close then pcall(sdk.hook,exit,stop,pass) end
    end
    sdk.hook(open,function() menus[key]=true nextTick=0 end,pass)
end
pcall(watchMenu,"start","app.GUI030000","onOpen","onClose","onShutdownApp")
pcall(watchMenu,"status","app.GUI030212","onOpen","onClose","guiShutdown")
pcall(watchMenu,"skills","app.cGUISkillListPartsBase","activate","deactivate")
pcall(watchMenu,"training","app.GUI600101","openSkillPanel","closeSkillPanel","onShutdownApp")

local function getGuide(gm)
    local hud = call(gm,"get_HudDisplayManager") or field(gm,"_HudDisplayManager")
    local ctrl = call(hud,"findDisplayControl",GUIDE)
    return call(ctrl,"get_Owner") or field(ctrl,"_Owner")
        or call(field(gm,"_AccessorForGUIFlow"),"getGUI",GUIDE)
end
local function panelShown(p)
    if not p then return nil end
    if call(p,"get_Visible")==false or call(p,"get_ForceInvisible")==true then return false end
    local c = call(p,"get_ColorScaleMixed")
    if c and finite(c.w) and c.w<=0.001 then return false end
    return call(p,"get_ActualVisible")
end
local function guideShown(gm, guide)
    if next(menus) or call(guide,"isHudVisible")~=true then return false end
    if call(gm,"isOpenFullScreenUI") or call(gm,"isMouseCursorAvailable") then return false end
    local currency = call(gm,"get_CurrencyCtrl")
    if call(currency,"isSingleDisp",MONEY) or call(currency,"isSingleDisp",POINT) then return false end
    local flow = number(field(guide,"_CurrentGuideDispState"))
    if flow==4 or flow==5 then return false end
    local scale = field(guide,"_PNL_Scale")
    local component = call(scale,"get_Component")
    return panelShown(scale)~=false and call(component,"get_Enabled")~=false
       and call(call(component,"get_GameObject"),"get_Draw")~=false
end

-- Hide only a label we successfully drew. Never unhide another mod's label.
local masked, batch = {}, nil
local function restore(slot)
    local label = masked[slot]
    masked[slot] = nil
    if label then call(label,"set_ForceInvisible",false) end
end
local function clear()
    for slot in pairs(masked) do restore(slot) end
    batch = nil
end
local function lineShown(r)
    if call(r.label,"get_Visible")~=true then return false end
    if panelShown(r.parent)==false or panelShown(r.status)==false
        or panelShown(r.folder)==false or panelShown(r.layout)==false then return false end
    if call(r.label,"get_ForceInvisible") then
        return masked[r.slot]==r.label and panelShown(r.witness)==true
    end
    return call(r.label,"get_ActualVisible")==true
end
local function syncLabels(rows)
    for slot,label in pairs(masked) do
        local r = rows[slot]
        if not r or r.label~=label or not r.replace then restore(slot) end
    end
    for slot,r in pairs(rows) do
        if r.replace and call(r.label,"get_ForceInvisible")==false then
            call(r.label,"set_ForceInvisible",true)
            if call(r.label,"get_ForceInvisible")==true then
                masked[slot] = r.label
                if call(r.label,"get_Visible")~=true then restore(slot) end
            end
        end
    end
end

-- Use in-game remaining time, including extensions, pauses and recitals.
local peaks = {}
local function ratio(skill, id, left, maximum)
    local remaining = number(call(skill,"getSkillTimer"..MUSIC,id))
    if not remaining or remaining<=0 then remaining=number(at(left,id)) end
    if not remaining or remaining<=0 or call(skill,"isEnable"..MUSIC,id)==false then
        peaks[id] = nil
        return nil
    end
    local cap = number(at(maximum,id))
    peaks[id] = math.max(peaks[id] or 0, remaining)
    if not cap or cap<=0 then cap=peaks[id] end
    return clamp(remaining/cap,0,1)
end
local function songId(song)
    local id = number(call(song,"get_MusicSkillID"))
    if not id or id<=0 or id>=LIMIT then id=number(field(song,"_MusicSkillID")) end
    if id and id>0 and id<LIMIT and id%1==0 then return id end
end
local function plain(s)
    if type(s)~="string" then return nil end
    s = s:gsub("<[^>]*>", ""):gsub("^%s+",""):gsub("%s+$","")
    if s~="" and #s<=256 and not s:find("#Rejected#",1,true) and not s:find("[\r\n]") then return s end
end
local names = {}
local function gameName(id)
    if names[id] then return names[id] end
    local ok, text = pcall(function()
        local td = sdk.find_type_definition("app.Wp05Def")
        local fn = td:get_method("MusicSkillName"..MUSIC)
        local guid
        if fn then guid=fn:call(nil,id)
        else
            fn=td:get_method("MusicSkillName("..TYPE..", app.Wp05Def.WP05_MUSIC_SKILL_HIGH_FREQ_TYPE)")
            guid=fn:call(nil,id,0)
        end
        if guid then
            return plain(sdk.find_type_definition("via.gui.message"):get_method("get(System.Guid)"):call(nil,guid))
        end
    end)
    if ok then names[id]=text end
    return names[id]
end
local function tint(label, skill, id)
    local color = call(label,"get_ColorMixed") or call(label,"get_Color")
    local r,g,b = field(color,"r"),field(color,"g"),field(color,"b")
    if finite(r) and finite(g) and finite(b) and math.max(r,g,b)-math.min(r,g,b)>24 then
        return 0xff000000 | (math.floor(b)<<16) | (math.floor(g)<<8) | math.floor(r)
    end
    return call(skill,"isOverlap",id) and 0xffff9dcc or 0xff62e7fb
end

-- Zero-based slots stay in place when an intermediate melody expires.
local function sample()
    local player = call(sdk.get_managed_singleton("app.PlayerManager"),"getMasterPlayer")
    local hunter = call(player,"get_Character")
    if not hunter then menus,peaks={},{} return nil end
    if number(call(hunter,"get_WeaponType"))~=HORN then peaks={} return nil end
    local gm = sdk.get_managed_singleton("app.GUIManager")
    local guide = getGuide(gm)
    if not guideShown(gm,guide) then return nil end
    local panels = field(guide,"_MusicLinePanel")
    local hs = call(hunter,"get_HunterSkill")
    local skill = call(hs,"get_Wp05MusicSkill") or field(hs,"_Wp05MusicSkill")
    if not panels or not skill then return nil end
    local left, maximum = field(skill,"_SkillTimer"),field(skill,"_SkillMaxTimer")
    local rows, pending, confirmed = {}, false, false
    for slot=0,math.min(10,count(panels))-1 do
        local line = at(panels,slot)
        local label = field(line,"_Text_Music")
        local id = songId(call(line,"get_MusicDataParam")) or songId(field(line,"_MusicDataParam"))
        local msg = plain(call(label,"get_Message"))
        -- Only recover a missing ID if the actual on-screen name agrees.
        if not id and msg and call(label,"get_ActualVisible")==true then
            local handling = call(hunter,"get_WeaponHandling")
            local songs = call(handling,"get_MusicDatas") or field(handling,"_MusicDatas")
            local alt = songId(at(songs,slot))
            if alt and msg==gameName(alt) then id=alt end
        end
        if label and id then
            local status = field(line,"_PNL_MusicStatus")
            local folder = call(call(status,"get_Parent"),"get_Parent")
            local r = {slot=slot,id=id,label=label,parent=call(label,"get_Parent"),status=status,
                       folder=folder,layout=call(folder,"get_Parent"),witness=field(line,"_PNL_MusicNotes") or status}
            local shown = lineShown(r)
            if masked[slot]~=label then
                pending=true
                confirmed=confirmed or shown
            end
            local fraction = ratio(skill,id,left,maximum)
            if shown and fraction then
                r.fraction,r.name,r.color = fraction,msg or gameName(id),tint(label,skill,id)
                local old = batch and batch.rows[slot]
                r.replace = cfg.renderer==1 and old and old.painted and old.label==label
                    and old.id==id and old.name==r.name and panelShown(r.witness)==true
                rows[slot] = r
            end
        end
    end
    if not next(rows) or (pending and not confirmed) then return nil end
    return {rows=rows,gm=gm,guide=guide,panels=panels,hunter=hunter}
end

local glyphs = {0x0020,0x00ff,0x2000,0x206f,0x3000,0x30ff,0x4e00,0x9fff,0xff00,0xffef,0}
local loadedFont, font = pcall(imgui.load_font, FONT, 26, glyphs)
if not loadedFont or type(font)~="number" or font<0 then font=nil end
local function withFont(px, fn)
    if not font then return fn() end
    imgui.push_font(font, px)
    local ok, result=pcall(fn)
    imgui.pop_font()
    if not ok then error(result) end
    return result
end

local function anchors(slot,w,h)
    -- 1920x1080 reference. The first five melodies fill the left guide column.
    local u=math.min(w/1920,h/1080)
    local scale=u*cfg.size/100
    local column=math.floor(slot/5)
    local x=w + cfg.x*u - (443 - column*288)*scale
    local y=cfg.y*u+(45+(slot%5)*cfg.pitch/10)*scale
    return math.floor(x+.5),math.floor(y+.5),scale
end
local function underline(row,x,y,s)
    local width=math.max(8,math.floor(68*s+0.5))
    local height=math.max(1,math.floor(2*s+0.5))
    local fill=clamp(math.floor(width*row.fraction+0.5),1,width)
    local top=math.floor(y+11*s)
    draw.filled_rect(x-width,top,width,height,0xff595655)
    draw.filled_rect(cfg.right and x-fill or x-width,top,fill,height,row.color)
end
local function paintLabel(list,row,x,y,s)
    local text=row.name
    local dim=imgui.calc_text_size(text)
    local w,h=dim.x,dim.y
    if not finite(w) or not finite(h) or w<=0 or w>290*s or h>42*s then return false end
    local left=x-w
    local pos={left,math.floor(y-h/2+0.5)}
    local pad=math.max(1,math.floor(2*s+0.5))
    local half=math.floor(11.5*s+0.5)
    local fraction=cfg.right and 1-row.fraction or row.fraction
    local cut=left+w*fraction
    local x1,x2=left-pad,x+pad
    if cfg.right then x1=cut else x2=cut end
    local gray=0xff000000 | (cfg.gray*0x010101)
    -- Transparent outside glyphs. A one-pixel contour keeps the name
    -- legible on bright terrain without a rectangular backing plate.
    local edge=math.max(1,math.floor(s+0.5))
    for dx=-1,1 do
        for dy=-1,1 do
            if dx~=0 or dy~=0 then
                list:add_text({pos[1]+dx*edge,pos[2]+dy*edge},0xbe100e0b,text)
            end
        end
    end
    list:add_text(pos,gray,text)
    if x2>x1 then
        list:push_clip_rect({x1,y-half-2},{x2,y+half+2},true)
        local good,err=pcall(list.add_text,list,pos,row.color,text)
        list:pop_clip_rect()
        if not good then error(err) end
    end
    return true
end
local function render(rows)
    local res = imgui.get_display_size()
    if not res or res.x<=0 or res.y<=0 then return false end
    local list = font and cfg.renderer==1 and imgui.get_background_draw_list and imgui.get_background_draw_list()
    local function show()
        local success = true
        for slot,row in pairs(rows) do
            local x,y,s = anchors(slot,res.x,res.y)
            local ok, drawn = false,false
            if row.name and list and list.push_clip_rect and list.pop_clip_rect and list.add_text then
                ok,drawn = pcall(paintLabel,list,row,x,y,s)
            end
            row.painted = ok and drawn
            if not row.painted then
                underline(row,x,y,s)
                if masked[slot] then success=false end
            end
        end
        return success
    end
    if not list then return show() end
    local _,_,scale = anchors(0,res.x,res.y)
    local px = math.max(8,math.floor(26*scale+0.5))
    local advance = withFont(px,function() return imgui.calc_text_size("自我强化").x/4 end)
    if advance>0 then px=clamp(px*18*scale/advance,8,110) end
    return withFont(px,show)
end

-- Sample timers at 16 Hz. Check visibility between samples to avoid stale frames.
local function stillShown()
    local guide = getGuide(batch.gm)
    if guide~=batch.guide or not guideShown(batch.gm,guide) then return false end
    if field(guide,"_MusicLinePanel")~=batch.panels or call(batch.hunter,"get_WeaponType")~=HORN then return false end
    for _,row in pairs(batch.rows) do if not lineShown(row) then return false end end
    return true
end
local function update(readOnly)
    if not cfg.enabled then clear() return end
    local now = os.clock()
    if now<nextTick and (not batch or stillShown()) then return end
    nextTick = now+1/16
    local fresh = sample()
    if not fresh then clear() return end
    if not readOnly then syncLabels(fresh.rows) end
    batch = fresh
end
local started,lastUpdate = os.clock(),nil
re.on_application_entry("UpdateBehavior",function()
    lastUpdate = os.clock()
    if not pcall(update,false) then clear() end
end)
re.on_frame(function()
    local now = os.clock()
    if not lastUpdate and now-started>1 then
        if not pcall(update,true) then clear() end
    elseif lastUpdate and now-lastUpdate>0.25 then
        clear()
        nextTick = 0
    end
    if batch and cfg.enabled and not next(menus) then
        local ok, success = pcall(render,batch.rows)
        if not ok or not success then clear() nextTick=0 end
    end
end)
re.on_script_reset(clear)
re.on_config_save(save)

local function tr(zh,en)
    if cfg.chinese and font then return zh end
    return en
end
local function menu()
    local changed = false
    if font and imgui.button(cfg.chinese and "English##htLanguage" or "中文 / Chinese##htLanguage") then
        cfg.chinese,changed = not cfg.chinese,true
    end
    if not font then imgui.text("Install the bundled font to enable Chinese and split labels.") end
    local function option(key, did, value)
        if did then cfg[key],changed=value,true end
    end
    local function slider(key,zh,en)
        local range = ranges[key]
        option(key,imgui.slider_int(tr(zh,en),cfg[key],range[1],range[2]))
    end
    option("enabled",imgui.checkbox(tr("启用","Enabled"),cfg.enabled))
    local did,under = imgui.checkbox(tr("改用名称下方细线","Use thin underline"),cfg.renderer==3)
    option("renderer",did,under and 3 or 1)
    option("right",imgui.checkbox(tr("右侧保留原色","Keep color on the right"),cfg.right))
    if cfg.renderer==1 then slider("gray","已消耗部分亮度","Elapsed brightness") end
    if imgui.tree_node(tr("位置与大小","Layout")) then
        slider("x","左右位置","Horizontal offset")
        slider("y","上下位置","Vertical offset")
        slider("size","整体缩放","Scale")
        slider("pitch","行距（十分之一像素）","Spacing (tenths of px)")
        imgui.tree_pop()
    end
    if imgui.button(tr("恢复默认设置","Reset defaults")) then
        cfg,changed=settings({chinese=cfg.chinese}),true
    end
    if changed then nextTick=0 save() end
end
re.on_draw_ui(function()
    if not imgui.tree_node("Horn Tint "..VERSION) then return end
    local size = imgui.get_default_font_size and imgui.get_default_font_size() or 18
    pcall(withFont,clamp(size*1.18,19,36),menu)
    imgui.tree_pop()
end)


