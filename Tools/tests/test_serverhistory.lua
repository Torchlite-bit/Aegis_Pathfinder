--[[
	The server's quest history (Core.lua). Without pfQuest, quests finished
	before Pathfinder was installed were offered again. They now come from
	ClassicAPI's GetQuestsCompleted and the server's TWQUEST replies.

	Run:  lua5.1 Tools/tests/test_serverhistory.lua
]]

package.path = "Tools/tests/?.lua;" .. package.path
local stub = require("wow_stub")
stub.install(_G)

AegisPathfinder = { db = { char = { completedquestsbyid = { [10] = true } } } }
local A = AegisPathfinder
local printed = {}
function A:Debug() end
function A:Print(m) table.insert(printed, m) end

local timers = {}
C_Timer = { After = function(_, fn) table.insert(timers, fn) end }

do
	local core = io.open("Core.lua"):read("*a")
	local from = "--[[ The server's quest history."
	local to = "function AegisPathfinder:SyncWithPfQuestHistory(force)"
	local a = string.find(core, from, 1, true)
	local b = string.find(core, to, a, true)
	assert(a and b, "server history block not found in Core.lua")
	assert(loadstring(string.sub(core, a, b - 1)))()
end

local failures, checks = {}, 0
local function check(cond, fmt, ...)
	checks = checks + 1
	if not cond then table.insert(failures, string.format(fmt, ...)) end
end
local byid = A.db.char.completedquestsbyid

-- Both table shapes, and no double counting
check(A:ImportCompletedQuestIDs({ [11] = true, [10] = true }) == 1, "an id = true table adds only the new quest")
check(A:ImportCompletedQuestIDs({ "12", 13, "x", 11 }) == 2, "an array of ids adds the new numbers and skips junk")
check(byid[11] and byid[12] and byid[13] and not byid.x, "the ids are stored as numbers")
check(A:ImportCompletedQuestIDs(nil) == 0, "nothing to import is fine")

-- ClassicAPI's list
GetQuestsCompleted = function() return { [20] = true, [21] = true, [10] = true } end
check(A:SyncWithServerHistory() == 2 and byid[20] and byid[21], "GetQuestsCompleted's quests are imported")
GetQuestsCompleted = function() error("not ready") end
check(A:SyncWithServerHistory() == 0, "a failing GetQuestsCompleted is ignored")
GetQuestsCompleted = nil

-- The events
local f = A.serverhistoryframe
local fire = f:GetScript("OnEvent")
local placed, old = 0, 0
A.actions, A.quests, A.current = { "ACCEPT" }, { "q@1@" }, 1
function A:SmartSkipToStep() placed = placed + 1; self.current = 5 end
function A:ForceWaypointUpdate() end
function A:UpdateStatusFrame() end

event, arg1, arg2 = "CHAT_MSG_ADDON", "TWQUEST", "30 31 32"
fire()
check(not byid[30], "nothing is imported before the addon has finished loading")
A.enableDone = true
fire()
check(byid[30] and byid[31] and byid[32], "a TWQUEST reply's ids are imported")
event, arg1, arg2 = "CHAT_MSG_ADDON", "TWQUEST", "33"
fire()
check(table.getn(timers) == 1, "a burst of replies places the guide once (%d timers)", table.getn(timers))
timers[1]()
check(placed == 1 and A.current == 5, "the guide is placed again after new history")
check(printed[1] and string.find(printed[1], "skipped to step 5", 1, true), "and the player is told")
event, arg1, arg2 = "CHAT_MSG_ADDON", "OTHER", "40"
fire()
check(not byid[40], "other addons' messages are ignored")
event, arg1, arg2 = "CHAT_MSG_ADDON", "TWQUEST", "30 31"
timers = {}
fire()
check(table.getn(timers) == 0, "known quests do not re-place the guide")

for _, e in ipairs(stub.report()) do table.insert(failures, "API misuse: " .. e) end
print(string.format("ServerHistory: %d checks", checks))
if table.getn(failures) == 0 then print("All server history checks passed.") os.exit(0) end
print(string.format("\n%d failure(s):", table.getn(failures)))
for _, e in ipairs(failures) do print("  - " .. e) end
os.exit(1)
