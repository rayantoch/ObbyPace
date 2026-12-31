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
local function part(x,z)
    local obj=instance("BasePart")
    obj.Position={X=x,Z=z}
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

-- invalid timing field points to field and hides stale results (issue #4)
byName.Speed.Text="0"
show("Status","NO ESTIMATE")
show("Margin","Check speed")
show("Notice","Speed must be")
show("Total","")
byName.Speed.Text="18"

byName.Wait.Text="-1"
show("Margin","Check wait")
show("Notice","Total wait must be")
byName.Wait.Text="0"

byName.Timer.Text="abc"
show("Margin","Check timer")
show("Notice","Use a decimal number for Timer")
byName.Timer.Text="9.5"
show("Status","ON TIME")
show("Margin","margin")

click("Demo")
click("Clear")
show("Notice","Select one start part")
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
