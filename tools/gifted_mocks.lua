-- Mock environment + tests for the Gifted Hive logic in atlas.lua.
-- tools/test_gifted.py splices the real methods in at the METHODS marker below and runs this with luau.
-- mocks
local log = {}
logger = { log = function(...) table.insert(log, table.concat(table.pack(...), " ", 1, select("#", ...))) end, warn = function(...) print("WARN", ...) end }
cfg = { gifted = { enabled = true, color = "Blue", keeprarity = "Legendary", keepgiftedtypes = true, targets = false, targetgifted = false, recipe = "Music 3, Baby 4, Frosty rest, Bubble rest", laterrecipe = "Music 3, Tadpole 2, Bubble rest", laterbees = 0, jelly = true, jellyreserve = 0, locked = "", eggs = true, replace = true, startreats = true, treatbees = false, treatreserve = 0 }, webhook = { enabled = false } }
local cellsFolder = { FindFirstChild = function(self, name)
	local x, y = string.match(name, "C(%d+),(%d+)")
	x, y = tonumber(x), tonumber(y)
	return { CellLocked = { Value = y > 5 }, FindFirstChild = function() return nil end }
end }
state = { hive = { Cells = cellsFolder }, bees = 0 }
controls = {}
discord = {}
localPlayer = { SpawnPos = { Value = { Position = 0 } } }
distanceTo = function() return 0 end
goTo = function() end
task = { wait = function() end }
claimHive = function() end
updateAvailableFields = function() end
secureCall = function() return {} end
local used = {}
local fakeHoneycomb
gameApi = { EggTypes = {}, CacheSet = function() end, Event = function(self, name, x, y, key)
	if type(x) ~= "number" then return true end
	table.insert(used, key .. "@" .. x .. "," .. y)
	if key == "RoyalJelly" then fakeHoneycomb["x" .. x]["y" .. y] = { Type = "Lion", Traits = {} } end
	if key == "StarTreat" then fakeHoneycomb["x" .. x]["y" .. y].Traits = { "Gifted" } end
	if key == "MythicEgg" then fakeHoneycomb["x" .. x] = fakeHoneycomb["x" .. x] or {}; fakeHoneycomb["x" .. x]["y" .. y] = { Type = "Tadpole", Traits = {} } end
	return 0, true, fakeHoneycomb, {}, {}
end }
local remoteData = {
--@@METHODS@@
}
local function hive(list)
	local hc = {}
	for _, b in ipairs(list) do
		hc["x" .. b[1]] = hc["x" .. b[1]] or {}
		hc["x" .. b[1]]["y" .. b[2]] = { Type = b[3], Traits = b[4] and { "Gifted" } or {} }
	end
	return hc
end
local function show(cells)
	for _, c in ipairs(cells) do print(string.format("  %d,%d %-9s gifted=%-5s score=%2d keep=%s", c.x, c.y, c.type, tostring(c.gifted), c.score, tostring(c.keep))) end
end
local function run(fn) local ok, err = pcall(fn); return ok and "returned" or tostring(err) end


local function check(title, list)
	print(title)
	fakeHoneycomb = hive(list)
	local cells = remoteData:GiftedCells(fakeHoneycomb); show(cells)
	local w = remoteData:GiftedWorst(cells)
	print("  next jelly:", w and (w.x .. "," .. w.y .. " " .. w.type) or "none (hive done)")
	for k, v in pairs(remoteData.giftedProgress) do print("  progress", k, v[1] .. "/" .. v[2]) end
end
check("A: junk + some filler, Music missing", { {1,1,"Basic"}, {2,1,"Frosty"}, {3,1,"Bubble"}, {4,1,"Rad",true}, {5,1,"Ninja"}, {1,2,"Tabby"}, {2,2,"Music"} })
local full = { {1,1,"Music"},{2,1,"Music"},{3,1,"Music"},{4,1,"Baby"},{5,1,"Baby"},{1,2,"Baby"},{2,2,"Baby"},{3,2,"Frosty"},{4,2,"Bubble"},{5,2,"Tabby"},{1,3,"Baby"} }
check("B: quotas met, extra 5th Baby", full)
check("C: no junk left, Music missing -> rolls filler", { {1,1,"Frosty"}, {2,1,"Bubble"}, {3,1,"Music"}, {4,1,"Frosty",true} })
state.bees = 40; cfg.gifted.laterbees = 35
check("D: later recipe at 40 bees", { {1,1,"Frosty"}, {2,1,"Bubble"}, {3,1,"Music"}, {4,1,"Baby"} })
cfg.gifted.recipe = "Musik 3, Frosty rest"; cfg.gifted.laterbees = 0
local _, _, _, unknown = remoteData:GiftedRecipe(); print("E: unknown names ->", table.concat(unknown, ","))
