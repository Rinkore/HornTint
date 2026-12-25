-- Run from the source root with Lua 5.4. No game files or network are used.
local entry = "reframework/autorun/HornTint.lua"
local checks = 0
local function check(value, name)
    assert(value, name)
    checks = checks + 1
end
local function near(x,y) return math.abs(x-y)<0.001 end
local function object(t)
    t=t or {}
    function t:get_field(name) return self[name] end
    function t:call(method,...)
        local fn=self[method]
        if type(fn)=="function" then return fn(self,...) end
        if method:sub(1,4)=="get_" then return self[method:sub(5)] end
        if method:sub(1,4)=="set_" then error("unexpected write: "..method) end
    end
    return t
end
local function array(n)
    return {get_size=function() return n end, get_element=function(a,i)
        assert(i>=0 and i<n,"array bounds")
        return a[i]
    end}
end
local function panel() return object{Visible=true,ActualVisible=true} end
local function fixture(config,noFont)
    local f={time=0, saved=nil, hooks={}, menu={}, writes={}, scale=1}
    local slots,left,cap=array(10),array(59),array(59)
    local ids={1,13,39,40,47,48,50}
    local names={"自我强化","属性攻击力提升","全属性异常无效","高周波","锋利度回复","响周波","鸣响之曲"}
    for i=0,9 do
        local label=object{Message=names[i+1],Visible=true,ActualVisible=i<7,
            Parent=panel(),ForceInvisible=false,
            get_ActualVisible=function(t) return t.ActualVisible and not t.ForceInvisible end,
            set_ForceInvisible=function(t,b) t.ForceInvisible=b end}
        slots[i]=object{_Text_Music=label,_PNL_MusicNotes=panel(),_PNL_MusicStatus=panel(),
            MusicDataParam=object{MusicSkillID=ids[i+1]}}
    end
    left[1],left[13],left[39]=225,165,0
    cap[1],cap[13],cap[39]=object{m_value=450},object{mValue=330},360
    local skill=object{_SkillTimer=left,_SkillMaxTimer=cap,
        isOverlap=function(_,id) return id==1 end}
    local sig="(app.Wp05Def.WP05_MUSIC_SKILL_TYPE)"
    skill["getSkillTimer"..sig]=function(_,id) return left[id] end
    skill["isEnable"..sig]=function(_,id) return left[id]~=nil and left[id]~=0 end
    local hunter=object{WeaponType=5,HunterSkill=object{_Wp05MusicSkill=skill}}
    local player=object{Character=hunter}
    local pm=object{getMasterPlayer=function() return player end}
    local guide=object{_CurrentGuideDispState=7,_PNL_Scale=panel(),_MusicLinePanel=slots,
        isHudVisible=function() return not f.hide end}
    local gm=object{HudDisplayManager=object{findDisplayControl=function(_,id)
        assert(id==59)
        if not f.noGuide then return object{Owner=guide} end
    end}, CurrencyCtrl=object{isSingleDisp=function(_,id) return id==f.currency end},
        isOpenFullScreenUI=function() return f.full end,
        isMouseCursorAvailable=function() return f.cursor end}
    f.slots,f.left,f.cap,f.player,f.hunter,f.guide=slots,left,cap,player,hunter,guide
    local env=setmetatable({os={clock=function() return f.time end}},{__index=_G})
    env.json={
        load_file=function(name) assert(name=="HornTint.json") return config end,
        dump_file=function(name,settings)
            f.writes[#f.writes+1]=name
            f.saved={}
            for k,v in pairs(settings) do f.saved[k]=v end
            return true
        end
    }
    env.sdk={
        get_managed_singleton=function(name) return ({["app.PlayerManager"]=pm,["app.GUIManager"]=gm})[name] end,
        find_type_definition=function(name)
            return {get_field=function() end,get_method=function(_,method) return name.."."..method end}
        end,
        hook=function(method,pre,post) f.hooks[method]=function()
            assert(pre({})==nil and post(42)==42,"hook changed call")
        end end
    }
    env.re={
        on_application_entry=function(name,cb) assert(name=="UpdateBehavior") f.tick=cb end,
        on_frame=function(cb) f.frame=cb end,on_script_reset=function(cb) f.reset=cb end,
        on_config_save=function(cb) f.save=cb end,on_draw_ui=function(cb) f.ui=cb end
    }
    local list={}
    function list:add_text(pos,color,text)
        if f.clip then
            if f.fail then error("simulated draw failure") end
            f.output[text]={x=pos[1],y=pos[2],l=f.clip[1],r=f.clip[2],color=color}
        end
    end
    function list:push_clip_rect(a,b) assert(not f.clip) f.clip={a[1],b[1]} end
    function list:pop_clip_rect() assert(f.clip) f.clip=nil end
    env.draw={filled_rect=function(x,y,w,h,c)
        f.lines[#f.lines+1]={x=x,y=y,w=w,h=h,color=c}
    end}
    local function option(name,old)
        f.menu[name]=true
        if name==f.choice then return true,f.value end
        return false,old
    end
    env.imgui={
        load_font=function() if not noFont then return 1 end end,
        get_display_size=function() return {x=1920*f.scale,y=1080*f.scale} end,
        get_background_draw_list=function() return list end,
        push_font=function(_,size) assert(not f.font) f.font=size end,
        pop_font=function() assert(f.font) f.font=nil end,
        calc_text_size=function(s) return {x=utf8.len(s)*18*f.font/26,y=f.font} end,
        tree_node=function() return true end,tree_pop=function() end,
        text=function(t) f.menu[t]=true end,checkbox=option,slider_int=option,button=option
    }
    function f:click(name,v)
        self.choice,self.value=name,v
        self.ui()
        self.choice=nil
        assert(not self.font)
    end
    function f:step(delta,noUpdate)
        self.time=self.time+(delta or .08)
        self.output,self.lines={},{}
        if not noUpdate then self.tick() end
        self.frame()
        assert(not self.font and not self.clip,"unbalanced draw stack")
    end
    function f:blank()
        if next(self.output) or #self.lines>0 then return false end
        for i=0,9 do if slots[i]._Text_Music.ForceInvisible then return false end end
        return true
    end
    assert(loadfile(entry,"t",env))()
    return f
end

local f=fixture({renderer=2,mode=4,mapping=3,priority=2,gray=140})
local first=f.slots[0]._Text_Music
f:step()
check(near(f.output["自我强化"].r,1441) and near(f.output["属性攻击力提升"].r,1414),"half fills")
check(not f.output["全属性异常无效"] and #f.lines==0,"inactive row and transparent background")
check(not first.ForceInvisible,"no mask before first successful frame")
f:step()
check(first.ForceInvisible,"suppress only painted native label")
f.left[1]=315
f:step()
check(near(f.output["自我强化"].r,1455.4),"extension")
f:step(5)
check(near(f.output["自我强化"].r,1455.4),"paused timer")
f.left[1]=0
f:step()
check(not first.ForceInvisible and not f.output["自我强化"] and f.output["属性攻击力提升"].y==64,"expiry preserves slots")
f.left[1]=315
f.left[39]=220
f:step()
f:step()
check(f.output["全属性异常无效"]~=nil,"third melody")
for _,pair in ipairs({
    {"GUI030000.onOpen","GUI030000.onClose"},
    {"GUI030212.onOpen","GUI030212.guiShutdown"},
    {"cGUISkillListPartsBase.activate","cGUISkillListPartsBase.deactivate"},
    {"GUI600101.openSkillPanel","GUI600101.closeSkillPanel"}
}) do
    f.hooks["app."..pair[1]]()
    f:step(.001,true)
    check(not next(f.output),pair[1].." before update")
    f:step(.001)
    check(f:blank(),pair[1].." restores labels")
    f.hooks["app."..pair[2]]()
    f:step()
    check(f.output["自我强化"],pair[2].." returns")
end
for k,v in pairs({cursor=true,full=true,hide=true,noGuide=true,currency=0}) do
    f[k]=v
    f:step(.001)
    check(f:blank(),k)
    f[k]=nil
    f:step()
end
f.hunter.WeaponType=2
f:step(.001)
check(f:blank(),"different weapon")
f.hunter.WeaponType=5
first.ActualVisible=false
f:step()
check(not f.output["自我强化"] and f.output["属性攻击力提升"],"actual overrides local visibility")
first.ActualVisible=true
f:step()
f:step()
f.fail=true
f:step()
check(not first.ForceInvisible and #f.lines==6,"draw error restores originals and uses lines")
f.fail=false
f:click("右侧保留原色",true)
f:step()
check(near(f.output["自我强化"].l,1426.6),"right fill")
f.scale=2
f:step()
check(near(f.output["自我强化"].l,2853.2),"4K")
f:click("改用名称下方细线",true)
f:step()
check(#f.lines==6 and not first.ForceInvisible,"underline does not replace labels")
f:click("启用",false)
f:step()
check(f:blank(),"disabled")
f:click("English##htLanguage")
check(f.saved.chinese==false and f.saved.enabled==false,"English persists")
f:click("Reset defaults")
check(not f.saved.chinese and f.saved.enabled and f.saved.renderer==1,"defaults keep language")
f:click("中文 / Chinese##htLanguage")
check(f.saved.chinese and not f.saved.mapping and not f.saved.mode and not f.saved.priority,"config migration")
f:step()
f:step()
f.reset()
check(not first.ForceInvisible,"reset restores originals")
for _,name in ipairs(f.writes) do assert(name=="HornTint.json","unexpected export") end
for label in pairs(f.menu) do
    assert(not label:find("诊断") and not label:find("测试") and not label:lower():find("debug"),"unexpected menu")
end
local fallback=fixture(nil,true)
fallback:step()
check(#fallback.lines==4 and not next(fallback.output),"no font")
local saved=fixture({renderer=3})
saved:step()
check(#saved.lines==4,"legacy underline")
local stale=fixture()
stale:step()
stale:step()
stale:step(.4,true)
check(stale:blank(),"stale callbacks")
local readOnly=fixture()
readOnly:step(1.2,true)
readOnly:step(.1,true)
check(readOnly.output["自我强化"] and not readOnly.slots[0]._Text_Music.ForceInvisible,"frame-only mode")
print(("PASS: %d Horn Tint checks"):format(checks))
