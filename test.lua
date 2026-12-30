-- Run with Lua 5.4 from the repository root. No Roblox session or dependencies.
local Pace = dofile("ObbyPace.luau")
local count = 0

local function test(name, fn)
    local ok, err = pcall(fn)
    if not ok then error(name.." - "..tostring(err)) end
    count = count + 1
    print("ok  "..name)
end

local function near(a,b)
    assert(math.abs(a-b) < 1e-7, tostring(a).." differs from "..tostring(b))
end

local function opts()
    return {speed = 2, timer = 6, wait = 0, penalty = 1}
end
local course = {{x=0,z=0},{x=3,z=4},{x=6,z=0}}
local function calc(o) return assert(Pace.measure(course, o or opts())) end
local function rejected(route, settings)
    local r,reason = Pace.measure(route, settings)
    assert(not r and type(reason) == "string" and #reason > 0)
end

test("Example is possible but one hit ends the run", function()
    local route,settings = Pace.example()
    local result = assert(Pace.measure(route,settings))
    near(result.distance,148)
    near(result.seconds,148/18)
    near(result.margin,7/9)
    near(result.afterHit,-17/36)
    near(result.suggested,9.5)
    assert(result.status=="tight" and result.maxHits==0)
end)
test("Moving in both axes uses Euclidean distance", function()
    local r=calc()
    near(r.legs[1].distance,5)
    near(r.legs[2].elapsed,5)
    near(r.movement,5)
    near(r.legs[2].seconds,2.5)
end)
test("A finish exactly at zero loses", function()
    local o=opts()
    o.timer=5
    local r=calc(o)
    assert(r.status=="late" and r.maxHits==0)
end)
test("A hit exactly at zero also loses", function()
    local r=calc()
    assert(r.status=="tight" and r.maxHits==0)
    near(r.suggested,6.1)
end)
test("Partial seconds allow whole penalties only", function()
    local o=opts()
    o.timer=6.01
    assert(calc(o).maxHits==1 and calc(o).status=="clear")
    o.timer=7
    assert(calc(o).maxHits==1)
    o.timer=7.1
    assert(calc(o).maxHits==2)
end)
test("No penalty has no finite hit limit", function()
    local r=calc({speed=2,timer=6})
    assert(r.maxHits==nil and r.status=="clear")
    near(r.suggested,5.1)
end)
test("Route retraces in order and includes total wait once", function()
    local o=opts()
    o.retrace,o.wait=true,0.5
    local r=calc(o)
    assert(#r.legs==4 and r.legs[3].from==3 and r.legs[4].to==1)
    near(r.legs[4].elapsed,10)
    near(r.seconds,10.5)
    near(r.distance,20)
    assert(r.status=="late")
end)
test("Repeated coordinates are allowed within a real route", function()
    local a,b=course[1],course[2]
    near(assert(Pace.measure({a,b,b,a},opts())).distance,10)
    rejected({a,a},opts())
end)
test("Reject empty, short and oversized routes", function()
    rejected(nil,opts())
    rejected({},opts())
    rejected({course[1]},opts())
    local big={}
    for i=1,100 do big[i]={x=i,z=1} end
    assert(#Pace.measure(big,opts()).legs==99)
    big[101]={x=101,z=1}
    rejected(big,opts())
end)
test("Reject missing, zero and fractional checkpoint numbers", function()
    for _,key in ipairs({10, 1e15, 0, -1, 2.5}) do
        local pts={course[1],course[2],[key]=course[3]}
        local r,reason=Pace.measure(pts,opts())
        assert(not r and reason:find("no gaps",1,true))
        assert(pts[1]==course[1] and pts[2]==course[2] and pts[key]==course[3])
    end
    rejected({[2]=course[1],[3]=course[2]},opts())
    local two,o={course[1],course[2]},opts()
    o.retrace=true
    assert(#calc(o).legs==4 and #assert(Pace.measure(two,o)).legs==2)
    local full={}
    for i=1,100 do full[i]={x=i,z=1} end
    assert(#assert(Pace.measure(full,o)).legs==198)
end)
test("Bad coordinates return messages", function()
    for _,p in ipairs({false, {}, {x="1",z=1},{x=1,z=math.huge},{x=0/0,z=2},{x=1e8,z=1}}) do
        rejected({course[1],p},opts())
    end
end)
test("Invalid inputs never silently pick a new timer", function()
    rejected(course,nil)
    rejected(course,{})
    for _,k in ipairs({"speed","timer","wait","penalty"}) do
        for _,v in ipairs({-1,math.huge,0/0,"9",true,1e12}) do
            local o=opts()
            o[k]=v
            rejected(course,o)
        end
    end
    rejected(course,{speed=0,timer=10})
    rejected(course,{speed=1,timer=0})
    rejected(course,{speed=1,timer=5,retrace="false"})
end)
test("Estimates do not modify inputs or later results", function()
    local pts,o=Pace.example()
    local r=Pace.measure(pts,o)
    r.legs[1].seconds=-1
    assert(Pace.measure(pts,o).legs[1].seconds>0)
    assert(#pts==3 and pts[1].x==0 and o.timer==9)
    pts[2].x=0
    assert(Pace.example()[2].x==37)
end)
test("Suggested tenth is sufficient and minimal across 800 settings", function()
    for i=1,800 do
        local o={speed=1+i%67,timer=0.1+i%17,penalty=(i%21)/10,wait=(i%19)/5,retrace=i%2==0}
        local r=calc(o)
        local need=r.seconds+o.penalty
        assert(r.suggested>need+1e-8 and r.suggested-0.1<=need+1e-8)
        if r.status~="late" and o.penalty>0 then
            assert(r.margin-r.maxHits*o.penalty>1e-8)
            assert(r.margin-(r.maxHits+1)*o.penalty<=1e-8)
        end
    end
end)
test("Measured runs are compared by their median", function()
    local runs={11,7,9}
    local odd=assert(Pace.compareRuns(8,runs))
    near(odd.median,9)
    near(odd.delta,1)
    assert(odd.count==3 and runs[1]==11 and runs[2]==7 and runs[3]==9)
    local even=assert(Pace.compareRuns(8,{6,9,7,8}))
    near(even.median,7.5)
    near(even.delta,-0.5)
    assert(even.count==4)
    local one=assert(Pace.compareRuns(8,{10}))
    assert(one.median==10 and one.delta==2 and one.count==1)
end)
test("Bad runs or estimates return messages", function()
    local function refused(estimate, runs)
        local r,reason=Pace.compareRuns(estimate,runs)
        assert(not r and type(reason)=="string" and #reason>0)
    end
    refused(8,{})
    refused(8,nil)
    for _,v in ipairs({0,-1,"9",true,math.huge,0/0}) do
        refused(8,{7,v,9})
        refused(v,{7})
    end
end)
print(count.." timing checks passed")
