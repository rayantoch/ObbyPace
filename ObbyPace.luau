-- ObbyPace | MIT License | Copyright (c) 2026 ObbyPace contributors
-- One file for Studio. As a ModuleScript (or in plain Lua), this returns the calculator.
-- Positions use horizontal studs. A player must finish strictly before the deadline.

local Pace = {}
local EPS = 1e-8 -- treat near-equality at the finish line consistently
local MAX_POINTS = 100

local function finite(n)
    return type(n) == "number" and n == n and math.abs(n) < math.huge
end

local function checkPoint(point)
    return type(point) == "table" and finite(point.x) and finite(point.z)
        and math.abs(point.x) <= 1e7 and math.abs(point.z) <= 1e7
end

-- Point 10 after points 1 and 2 must not be dropped, and # can stop at a gap. So count the keys.
local function numbered(route)
    local count, highest = 0, 0
    for key in pairs(route) do
        if type(key) == "number" then
            if key < 1 or key % 1 ~= 0 then return false end
            count = count + 1
            highest = math.max(highest, key)
        end
    end
    return count == highest
end

local function gapStatus(gap, penalty)
    if gap <= EPS then return "late" end
    if penalty > 0 and gap - penalty <= EPS then return "tight" end
    return "clear"
end

-- Returns a fresh result, or nil and a message suitable for displaying in Studio.
-- route is a dense list of {x = number, z = number, name = optional string}.
-- wait is the total planned delay for the entire run, including any return.
function Pace.measure(route, settings)
    if type(route) == "table" and not numbered(route) then
        return nil, "Number the checkpoints 1, 2, 3 and so on, with no gaps."
    end
    if type(route) ~= "table" or #route < 2 or #route > MAX_POINTS then
        return nil, "Choose 2 to 100 checkpoints."
    end
    if type(settings) ~= "table" then return nil, "Missing timing settings." end
    local speed, timer = settings.speed, settings.timer
    local penalty, waitTime = settings.penalty, settings.wait
    if penalty == nil then penalty = 0 end
    if waitTime == nil then waitTime = 0 end
    if not finite(speed) or speed < 0.01 or speed > 1e5 then
        return nil, "Speed must be 0.01 to 100,000 studs/s."
    end
    if not finite(timer) or timer <= 0 or timer > 1e6 then
        return nil, "Enter a positive timer up to 1,000,000 s."
    end
    if not finite(penalty) or penalty < 0 or penalty > 1e6 then
        return nil, "Hit cost must be 0 to 1,000,000 s."
    end
    if not finite(waitTime) or waitTime < 0 or waitTime > 1e6 then
        return nil, "Total wait must be 0 to 1,000,000 s."
    end
    if settings.retrace ~= nil and type(settings.retrace) ~= "boolean" then
        return nil, "Retrace must be true or false."
    end
    for i = 1, #route do
        if not checkPoint(route[i]) then
            return nil, string.format("Invalid position at checkpoint %d.", i)
        end
    end

    local distance, legs = 0, {}
    local function step(from, to)
        local a, b = route[from], route[to]
        local dx, dz = b.x - a.x, b.z - a.z
        local length = math.sqrt(dx * dx + dz * dz)
        distance = distance + length
        legs[#legs + 1] = {
            from = from, to = to, distance = length,
            seconds = length / speed, elapsed = distance / speed,
        }
    end
    for i = 2, #route do step(i - 1, i) end
    if settings.retrace then
        for i = #route, 2, -1 do step(i, i - 1) end
    end
    if distance == 0 then return nil, "The route needs distinct X/Z positions." end

    local total = distance / speed + waitTime
    local margin = timer - total
    local hits
    if margin <= EPS then
        hits = 0
    elseif penalty > 0 then
        hits = math.ceil((margin - EPS) / penalty) - 1
    end
    return {
        legs = legs, distance = distance, movement = distance / speed,
        seconds = total, margin = margin, afterHit = margin - penalty,
        status = gapStatus(margin, penalty), maxHits = hits,
        -- Strict finish. An exact tie needs one additional tenth.
        suggested = (math.floor((total + penalty + EPS) * 10) + 1) / 10,
    }
end

function Pace.example()
    return {
        {x = 0, z = 0, name = "Crystal"},
        {x = 37, z = 0, name = "Gold"},
        {x = -74, z = 0, name = "Home"},
    }, {speed = 18, timer = 9, penalty = 1.25, wait = 0, retrace = false}
end

-- Compares an estimate with the median of measured runs, so that one slow run does not decide.
-- A positive delta means players took longer than expected. Returns nil and a message for bad input.
function Pace.compareRuns(estimatedSeconds, samples)
    if not finite(estimatedSeconds) or estimatedSeconds <= 0 then
        return nil, "The estimate must be a positive time in seconds."
    end
    if type(samples) ~= "table" or #samples == 0 then return nil, "Enter at least one measured run." end
    local sorted = {}
    for i = 1, #samples do
        if not finite(samples[i]) or samples[i] <= 0 then
            return nil, string.format("Run %d must be a positive time in seconds.", i)
        end
        sorted[i] = samples[i]
    end
    table.sort(sorted)
    local low, high = math.floor((#sorted + 1) / 2), math.floor(#sorted / 2) + 1
    local median = (sorted[low] + sorted[high]) / 2
    return {median = median, delta = median - estimatedSeconds, count = #sorted}
end

-- The test runner and ModuleScripts stop here. The plugin never edits Workspace.
if not plugin then return Pace end

local selection = game:GetService("Selection")
local button = plugin:CreateToolbar("ObbyPace"):CreateButton(
    "ObbyPacePanel", "Estimate checkpoint times and hit penalties", "", "ObbyPace"
)
button.ClickableWhenViewportHidden = true
local info = DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, false, 366, 660, 300, 385)
local panel = plugin:CreateDockWidgetPluginGuiAsync("ObbyPace.Timing.v1", info)
panel.Title = "ObbyPace"
local function syncButton() button:SetActive(panel.Enabled) end
button.Click:Connect(function() panel.Enabled = not panel.Enabled end)
panel:GetPropertyChangedSignal("Enabled"):Connect(syncButton)
syncButton()

local function rgb(hex) return Color3.fromHex(hex) end
local ink, slab, tile = rgb("101521"), rgb("1A2334"), rgb("28354B")
local white, dim = rgb("F3F6FB"), rgb("B6C5DA")
local lime, gold, red = rgb("B9F677"), rgb("FFD36A"), rgb("FF8989")
local FM, FB, FT = Enum.Font.GothamMedium, Enum.Font.GothamBold, Enum.Font.Code
local function new(kind, parent, props)
    local obj = Instance.new(kind)
    for k,v in pairs(props) do obj[k] = v end
    obj.Parent = parent
    return obj
end
local function round(obj, radius)
    new("UICorner", obj, {CornerRadius = UDim.new(0, radius or 7)})
end

local scroll = new("ScrollingFrame", panel, {
    Name = "Scroll", BackgroundColor3 = ink, BorderSizePixel = 0, ScrollBarThickness = 4,
    ScrollBarImageColor3 = dim, Size = UDim2.fromScale(1,1), CanvasSize = UDim2.fromOffset(0,0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
})
local root = new("Frame", scroll, {
    Name = "Content", BackgroundTransparency = 1,
    Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -32, 0, 0),
})
local function frame(name, parent, y, h, color)
    local obj = new("Frame", parent, {Name = name, BorderSizePixel = 0, BackgroundColor3 = color,
        Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, h)})
    round(obj, 10)
    return obj
end
local function label(parent, name, text, y, h, size, color, font, pad)
    pad = pad or 0
    return new("TextLabel", parent, {
        Name = name, Text = text, TextSize = size, Font = font or FM, TextColor3 = color,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
        BackgroundTransparency = 1, Position = UDim2.fromOffset(pad,y), Size = UDim2.new(1,-pad*2,0,h),
    })
end
local function action(name, text, x, width, y, accent)
    local obj = new("TextButton", root, {
        Name = name, Text = text, Font = FB, TextSize = 13, TextColor3 = accent and ink or white,
        BackgroundColor3 = accent and lime or tile, BorderSizePixel = 0,
        Position = UDim2.new(x, x == 0 and 0 or 4, 0, y),
        Size = UDim2.new(width, -4, 0, 34),
    })
    round(obj)
    return obj
end
local function field(name, text, col, y)
    local cap = label(root, name.."Caption", text, y, 18, 12, dim)
    cap.Position = UDim2.new(col/2, col*5, 0, y)
    cap.Size = UDim2.new(0.5,-5,0,18)
    local obj = new("TextBox", root, {
        Name = name, Text = "", TextSize = 18, Font = FT, TextColor3 = white,
        BackgroundColor3 = slab, BorderSizePixel = 0, ClearTextOnFocus = false,
        Size = UDim2.new(0.5, -5, 0, 34), Position = UDim2.new(col/2, col*5, 0, y+21),
    })
    round(obj)
    return obj
end

label(root, "Title", "ObbyPace", 8, 29, 21, white, FB)
local mode = label(root, "Mode", "", 10, 25, 12, lime, FB)
mode.TextXAlignment = Enum.TextXAlignment.Right
mode.Size = UDim2.new(0.58,0,0,25)
mode.Position = UDim2.new(0.42,0,0,10)
local card = frame("Summary", root, 46, 148, slab)
local status = label(card, "Status", "", 9, 19, 12, dim, FB, 12)
local margin = label(card, "Margin", "", 30, 36, 27, gold, FB, 12)
local total = label(card, "Total", "", 70, 18, 13, white, FM, 12)
local bar = frame("Track", card, 96, 5, tile)
bar.Size = UDim2.new(1, -24, 0, 5)
bar.Position = UDim2.fromOffset(12,96)
local fill = frame("Fill", bar, 0, 5, lime)
local nextHit = label(card, "NextHit", "", 108, 16, 12, dim, FM, 12)
local suggest = label(card, "Suggest", "", 125, 17, 12, dim, FM, 12)

local fields = {
    speed = field("Speed", "Speed (studs/s)", 0, 206),
    timer = field("Timer", "Time limit (s)", 1, 206),
    penalty = field("Penalty", "Cost per hit (s)", 0, 271),
    wait = field("Wait", "Total wait (s)", 1, 271),
}
local direct = action("OneWay", "One way", 0, 0.5, 338)
local retrace = action("Retrace", "Out and back", 0.5, 0.5, 338)
local add = action("Add", "+ Add selected part", 0, 0.62, 385, true)
local undo = action("Undo", "Undo last", 0.62, 0.38, 385)
local clear = action("Clear", "Clear route", 0, 0.5, 427)
local demo = action("Demo", "Load example", 0.5, 0.5, 427)
local notice = label(root, "Notice", "", 467, 40, 12, dim)
notice.TextWrapped = true
notice.TextTruncate = Enum.TextTruncate.None
label(root, "Splits", "ROUTE   /   movement time", 516, 18, 12, dim, FB)
local rows = new("Frame", root, {Name = "Legs", BackgroundTransparency = 1,
    Position = UDim2.fromOffset(0,539), Size = UDim2.new(1,0,0,0)})

local parts, watchers, splitViews = {}, {}, {}
local example, back, changing = true, false, false
local function setMode(choice, active)
    choice.BackgroundColor3 = active and white or tile
    choice.TextColor3 = active and ink or white
end
local function number(text)
    local cleaned = text:match("^%s*(.-)%s*$"):gsub(",", ".")
    if not cleaned:match("^%d*%.?%d*$") then return nil end
    return tonumber(cleaned)
end
local function signed(value)
    if math.abs(value) <= EPS then return "0.00 s" end
    local sign = value > 0 and "+" or "−"
    if math.abs(value) < 0.01 then return sign.."<0.01 s" end
    return sign..string.format("%.2f s", math.abs(value))
end
local function message(text, color)
    notice.Text, notice.TextColor3 = text, color or dim
end
local function failed(reason)
    status.Text, margin.Text, margin.TextColor3 = "NO ESTIMATE", "Check route", dim
    total.Text, nextHit.Text, suggest.Text = "", "", ""
    fill.Size = UDim2.fromScale(0,1)
    message(reason, gold)
end
local function getSplit(index)
    if splitViews[index] then return splitViews[index] end
    local holder = frame("Split"..index, rows, (index-1)*32, 28, slab)
    local name = label(holder, "Leg", "", 0,28,12,white,FM,8)
    name.Size = UDim2.new(1,-92,0,28)
    local clock = label(holder, "Seconds", "", 0,28,14,lime,FT,8)
    clock.TextXAlignment = Enum.TextXAlignment.Right
    clock.Position = UDim2.new(1,-88,0,0)
    clock.Size = UDim2.fromOffset(80,28)
    local view = {holder = holder, name = name, clock = clock}
    splitViews[index] = view
    return view
end
local function render()
    if changing then return end
    for _,view in ipairs(splitViews) do view.holder.Visible = false end
    rows.Size = UDim2.new(1,0,0,0)
    root.Size = UDim2.new(1,-32,0,550)
    setMode(direct, not back)
    setMode(retrace, back)
    local route, opts = {}, {retrace = back}
    mode.Text = example and "EXAMPLE" or (#parts..(#parts == 1 and " PART" or " PARTS"))
    if example then
        route = Pace.example()
    else
        for i,part in ipairs(parts) do
            if not part:IsDescendantOf(workspace) then
                return failed("Checkpoint "..i.." left Workspace. Restore it or undo the route.")
            end
            route[i] = {x = part.Position.X, z = part.Position.Z, name = part.Name}
        end
        if #route < 2 then
            return failed(#route == 0 and "Select one start part and click Add selected part."
                or "Start added. Select the next part and add it to the route.")
        end
    end
    for key,box in pairs(fields) do
        opts[key] = number(box.Text)
        if not opts[key] then return failed("Use a decimal number for "..box.Name..".") end
    end
    local r, err = Pace.measure(route, opts)
    if not r then return failed(err) end
    local color = ({clear = lime, tight = gold, late = red})[r.status]
    status.Text = ({clear = "ON TIME", tight = "ONE HIT TOO MANY", late = "OUT OF TIME"})[r.status]
    margin.Text, margin.TextColor3 = signed(r.margin).." margin", color
    total.Text = string.format("%.2f s needed   /   %.1f studs", r.seconds, r.distance)
    fill.Size = UDim2.fromScale(math.min(1, r.seconds / opts.timer),1)
    fill.BackgroundColor3 = color
    if opts.penalty == 0 then
        nextHit.Text = "No hit penalty"
    elseif r.status == "late" then
        nextHit.Text = "Even a clean run misses the clock."
    else
        nextHit.Text = "After one hit  "..signed(r.afterHit).."   /   "..string.format("%.0f",r.maxHits)..(r.maxHits == 1 and " safe hit" or " safe hits")
    end
    suggest.Text = string.format(opts.penalty > 0 and "Timer for one hit   %.1f s" or "Minimum timer   %.1f s",r.suggested)
    message(example and "Example route. Add a part to start your own. The clock stops at zero."
        or "Part centers on X/Z. Budget extra time for jumps, turns and moving obstacles.")
    for i,leg in ipairs(r.legs) do
        local view = getSplit(i)
        view.name.Text = string.format("%02d   %s → %s", i, route[leg.from].name, route[leg.to].name)
        view.clock.Text = string.format("%.2f s",leg.seconds)
        view.holder.Visible = true
    end
    rows.Size = UDim2.new(1,0,0,#r.legs*32)
    root.Size = UDim2.new(1,-32,0,554+#r.legs*32)
end

-- Moving several parts together produces bursts of property events.
local queued, alive = false, true
local function refreshSoon()
    if queued or not panel.Enabled or not alive then return end
    queued = true
    task.delay(0.08, function()
        queued = false
        if alive and panel.Enabled then render() end
    end)
end
panel:GetPropertyChangedSignal("Enabled"):Connect(refreshSoon)
local function disconnect()
    for _,conn in ipairs(watchers) do conn:Disconnect() end
    watchers = {}
end
local function watch()
    disconnect()
    local seen = {}
    for _,part in ipairs(parts) do
        if not seen[part] then
            seen[part] = true
            for _,signal in ipairs({part:GetPropertyChangedSignal("CFrame"),
                part:GetPropertyChangedSignal("Name"), part.AncestryChanged}) do
                watchers[#watchers+1] = signal:Connect(refreshSoon)
            end
        end
    end
    render()
end
local function loadSample()
    local _, preset = Pace.example()
    changing, parts, example, back = true, {}, true, false
    for k,box in pairs(fields) do box.Text = tostring(preset[k]) end
    changing = false
    watch()
end
local function onClick(obj, callback) obj.MouseButton1Click:Connect(callback) end
onClick(add, function()
    local picks = selection:Get()
    if #picks ~= 1 or not picks[1]:IsA("BasePart") or not picks[1]:IsDescendantOf(workspace) then
        return message("Select exactly one part in Workspace, then click Add.", gold)
    end
    if #parts >= MAX_POINTS then return message("The route limit is 100 points.", gold) end
    if parts[#parts] == picks[1] then return message("Choose a different next part.", gold) end
    example = false
    parts[#parts+1] = picks[1]
    watch()
end)
onClick(undo, function()
    if #parts == 0 then return message("No custom checkpoint to undo.", gold) end
    table.remove(parts)
    watch()
end)
onClick(clear, function()
    example, parts = false, {}
    watch()
end)
onClick(demo, loadSample)
onClick(direct, function() back = false render() end)
onClick(retrace, function() back = true render() end)
for _,box in pairs(fields) do box:GetPropertyChangedSignal("Text"):Connect(render) end
plugin.Unloading:Connect(function()
    alive = false
    disconnect()
end)
loadSample()
