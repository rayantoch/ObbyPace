-- Lua 5.4 smoke test of plugin behavior. A small fake Studio sends UI events.
-- This tests logic and connections. Actual layout and input still need Studio.
local function signal()
    local items = {}
    local event = {}
    function event:Connect(fn)
        local link = {}
        items[link] = fn
        function link:Disconnect() items[self] = nil end
        return link
    end
    function event:fire() for _,fn in pairs(items) do fn() end end
    function event:count()
        local total = 0
        for _ in pairs(items) do total=total+1 end
        return total
    end
    return event
end
local byName, picked, delayed = {}, {}, {}
local function instance(kind)
    local data = {ClassName = kind, MouseButton1Click = signal(), AncestryChanged = signal()}
    local changed = {}
    function data:GetPropertyChangedSignal(key)
        changed[key] = changed[key] or signal()
        return changed[key]
    end
    function data:IsA(key) return self.ClassName==key end
    function data:IsDescendantOf(root) return self.Parent==root end
    return setmetatable({}, {
        __index = data,
        __newindex = function(self,key,value)
            local old=data[key]
            data[key]=value
            if key=="Name" then byName[value]=self end
            if changed[key] and value~=old then changed[key]:fire() end
        end,
    })
end
local panel=instance("DockWidgetPluginGui")
local toolbarButton={Click=signal(), SetActive=function(self,v) self.lit=v end}
local function pack(...) return {...} end
local enum=setmetatable({},{__index=function(_,group)
    return setmetatable({},{__index=function(_,key) return group.."."..key end})
end})
local env=setmetatable({
    Instance={new=instance}, Color3={fromHex=function(h) return h end},
    UDim={new=pack}, UDim2={new=pack,fromOffset=pack,fromScale=pack},
    DockWidgetPluginGuiInfo={new=pack}, Enum=enum, workspace={},
    plugin={
        CreateToolbar=function() return {CreateButton=function() return toolbarButton end} end,
        CreateDockWidgetPluginGuiAsync=function() return panel end, Unloading=signal(),
    },
    game={GetService=function(_,k)
        assert(k=="Selection")
        return {Get=function() return picked end}
    end},
    task={delay=function(_,fn) delayed[#delayed+1]=fn end},
},{__index=_G})
local function flush()
    while #delayed>0 do table.remove(delayed,1)() end
end
local function part(x,z,y)
    local obj=instance("BasePart")
    obj.Position={X=x,Y=y or 0,Z=z}
    obj.Parent=env.workspace
    obj.Name="Pad "..x
    return obj
end
local function click(name) byName[name].MouseButton1Click:fire() end
local function show(key,expected)
    local got=byName[key].Text
    assert(got:find(expected,1,true),key.." expected "..expected..", got "..got)
end
assert(loadfile("ObbyPace.luau","t",env))()
toolbarButton.Click:fire()
flush()
assert(panel.Enabled and toolbarButton.lit)
show("Margin","+0.78 s")
show("NextHit","−0.47 s")
show("Suggest","9.5 s")
byName.Timer.Text="8"
show("Status","OUT OF TIME")
byName.Timer.Text="9,5"
show("Status","ON TIME")
byName.Wait.Text="abc"
show("Status","NO ESTIMATE")
click("Demo")
click("Add")
show("Notice","exactly one")
local a,b=part(0,0),part(36,0)
picked={a,b}
click("Add")
show("Mode","EXAMPLE")
picked={a}
click("Add")
show("Mode","1 PART")
click("Add")
show("Notice","different")
picked={b}
click("Add")
show("Total","2.00 s")
click("Retrace")
show("Total","4.00 s")
click("OneWay")
b.Position={X=54,Z=0}
for i=1,10 do b:GetPropertyChangedSignal("CFrame"):fire() end
assert(#delayed==1)
flush()
show("Total","3.00 s")
toolbarButton.Click:fire()
b.Position={X=72,Z=0}
b:GetPropertyChangedSignal("CFrame"):fire()
assert(#delayed==0)
toolbarButton.Click:fire()
flush()
show("Total","4.00 s")
b.Parent=nil
b.AncestryChanged:fire()
flush()
show("Notice","left Workspace")
click("Undo")
assert(b.AncestryChanged:count()==0)
click("Clear")
assert(a.AncestryChanged:count()==0)
show("Mode","0 PARTS")

-- vertical climb warning (issue #3)
local A = part(0,0,0); A.Name="A"
local B = part(0,0,8); B.Name="B"
local C = part(18,0,8); C.Name="C"
picked={A} click("Add")
picked={B} click("Add")
picked={C} click("Add")
byName.Speed.Text="18"
byName.Timer.Text="9"
byName.Penalty.Text="1.25"
byName.Wait.Text="0"
show("Total","18.0 studs")
show("Notice","A -> B")
show("Notice","Horizontal time is unchanged")
B.Position={X=9,Y=8,Z=0}
B:GetPropertyChangedSignal("CFrame"):fire()
flush()
local n = byName.Notice.Text
assert(not n:find("Vertical climb",1,true), "warning should clear: "..n)
show("Total","18.0 studs")

-- entirely vertical route stays an input error
click("Clear")
local V1 = part(0,0,0); V1.Name="V1"
local V2 = part(0,0,8); V2.Name="V2"
picked={V1} click("Add")
picked={V2} click("Add")
show("Status","NO ESTIMATE")
show("Notice","distinct X/Z")
local vn = byName.Notice.Text
assert(not vn:find("Vertical climb",1,true), "warning must not hide input error: "..vn)

picked={a}
click("Add")
click("Demo")
show("Mode","EXAMPLE")
assert(a.AncestryChanged:count()==0)
click("Add")
a:GetPropertyChangedSignal("CFrame"):fire()
env.plugin.Unloading:fire()
flush()
assert(a.AncestryChanged:count()==0)
print("Widget smoke test passed (simulated Studio events)")
