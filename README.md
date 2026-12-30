# ObbyPace

![ObbyPace timing example. In a nine-second race, one hit changes an 8.22-second win into a 9.47-second loss.](timing.svg)

**Would you give a player nine seconds for this run?** On a 148-stud route at 18 studs per second, a perfect run finishes with 0.78 seconds left. Touch one laser and the same player loses by 0.47 seconds.

ObbyPace is a local Roblox Studio plugin for tuning timed obstacle courses. Pick parts in order, move a checkpoint, and see how the finish time changes. The panel shows each split and the smallest timer, in tenths of a second, that leaves room for one hit.

**Help test the estimate.** Does it match a real run on your course? Try the example below, then share a measured split or [pick a feature to build](CONTRIBUTING.md). You can keep your place file private.

## Try it in Studio

1. Download [ObbyPace.rbxlx](ObbyPace.rbxlx) using **Download raw file** and open the file in Roblox Studio. This is a practice place. Stay in edit mode.
2. In Explorer, expand **ServerStorage** and select the **ObbyPace** script. You can inspect the complete [source](ObbyPace.luau) first.
3. Choose **Plugins → Save as Local Plugin** and save. Click **ObbyPace** in the toolbar. The panel starts with the example already loaded.
4. In **Workspace → Route**, select **01 Crystal**, then click **+ Add selected part**. Repeat for **02 Gold** and **03 Home**. Keep **One way** selected since the last part already marks the finish.
5. Change **Time limit** from **9** to **9.5**. The first hit should now leave about **0.03 s**. Move the gold part and watch the margin change.

You can close the practice place without saving. The plugin stays installed locally. To install from source instead, paste the contents of [ObbyPace.luau](ObbyPace.luau) into a Script in ServerStorage, then follow step 3. See the [Studio plugin guide](https://create.roblox.com/docs/studio/plugins#save-plugin-script) for the local installation flow.

## Use your own course

- Add 2–100 parts one at a time in travel order. The first addition replaces the example. **Undo last** removes a point. **Load example** resets the route and settings.
- Choose **Out and back** to retrace every leg in reverse. For a route A → B → C this produces A → B → C → B → A.
- Set horizontal speed in studs per second, the time limit, the cost of each hit and any fixed waiting time for the entire run. Use zero penalty for a plain race.
- Moving or renaming a part refreshes the panel. Selecting a part never changes the place. Routes live only in the current plugin session.

| Time limit | Clean margin | After one 1.25 s hit | Result |
| ---: | ---: | ---: | --- |
| 8.0 s | −0.22 s | −1.47 s | Too short even at full speed |
| 9.0 s | +0.78 s | −0.47 s | A clean run fits |
| 9.5 s | +1.28 s | +0.03 s | One hit fits, barely |

### What the estimate means

The calculator sums straight horizontal distances between part centers, divides by speed and adds total waiting time once. It treats finishing exactly at zero as a loss. The suggestion rounds up to the **next** tenth after travel, waiting and one penalty. Split rows show movement only.

Height, acceleration, detours, moving platforms and network delay can change real times. The estimate assumes a constant speed and a fixed layout. A timer that works on paper still needs a playtest.

## Use the calculator separately

Copy the source into a ModuleScript named ObbyPace beside your script in a regular experience.

```lua
local Pace = require(script.Parent.ObbyPace)
local route = {{x = 0, z = 0}, {x = 30, z = 40}}
local result, reason = Pace.measure(route, {
    speed = 16, timer = 8, penalty = 1, wait = 0, retrace = true,
})
assert(result, reason)
print(result.distance, result.seconds, result.suggested) -- 100, 6.25, 7.3
```

After a few playtests, compare the estimate with a typical run. The median keeps one slow run from deciding.

```lua
local runs = assert(Pace.compareRuns(result.seconds, {7.5, 6.5, 7}))
print(runs.median, runs.delta, runs.count) -- 7, 0.75, 3: players took 0.75 s longer than expected
```

On invalid input, both functions return `nil` and an explanation. See [test.lua](test.lua) for examples and [CONTRIBUTING.md](CONTRIBUTING.md) to run the test suite.

## Project status

Early preview. The calculation tests and simulated widget checks run in Lua 5.4. The plugin still needs a hands-on Studio test. No network calls, telemetry, external packages or place edits.

[MIT license](LICENSE) · Independent community project.
