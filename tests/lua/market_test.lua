package.path = "tests/lua/?.lua;" .. package.path
local test_helper = require("test_helper")
local test, equal = test_helper.test, test_helper.equal

test("ResolveMarketKey:: maps game rules to rulesets", function()
  local cases = {
    { {}, "Normal" },
    { { [213] = true }, "PvP" },
    { { [214] = true }, "Roleplay" },
    { { [213] = true, [214] = true }, "Roleplay PvP" },
    { { [10] = true, [213] = true }, "Hardcore" },
  }
  local world = test_helper.load()
  for _, case in ipairs(cases) do
    world.rules = case[1]
    equal(world.ns.ResolveMarketKey(), "US " .. case[2] .. " - Horde")
  end
end)

test("ResolveMarketKey:: omits an unknown region", function()
  local world = test_helper.load()
  world.region = 3
  equal(world.ns.ResolveMarketKey(), "EU Normal - Horde")
  world.region = 90
  equal(world.ns.ResolveMarketKey(), "Normal - Horde")
end)

test("ResolveMarketKey:: detects Blackwater from the auctioneer or the map", function()
  local world = test_helper.load()
  world.units.npc = false
  equal(world.ns.ResolveMarketKey(), "US Normal - Blackwater")
  world.units.npc = nil
  equal(world.ns.ResolveMarketKey(), "US Normal - Horde")
  world.map = 1446
  equal(world.ns.ResolveMarketKey(), "US Normal - Blackwater")
end)

test("ADDON_LOADED:: keeps saved data and ResetDB empties it", function()
  local saved = { version = 1, lastFullScan = 5, realms = {}, scanHistory = {}, scanLog = {} }
  local world = test_helper.load(saved)
  equal(world.env.GrovekeeperDB == saved, true)
  world.ns.ResetDB()
  equal(world.env.GrovekeeperDB.lastFullScan, 0)
end)

test("EnsureRealm:: creates once and CountMarkets counts", function()
  local ns = test_helper.load().ns
  local realm = ns.EnsureRealm("US PvP - Horde")
  equal(realm, { items = {}, lastScan = 0, lastItems = 0, lastAuctions = 0 })
  equal(ns.EnsureRealm("US PvP - Horde") == realm, true)
  equal(ns.CountMarkets(), 1)
end)

test("LastSyncLabel:: reports never or elapsed time", function()
  local world = test_helper.load()
  equal(world.ns.LastSyncLabel(), "never")
  world.env.GrovekeeperDB.lastFullScan = world.now - 30
  equal(world.ns.LastSyncLabel(), "30s ago")
end)

test("RecordScan:: keeps the newest 20 entries", function()
  local world = test_helper.load()
  for i = 1, 25 do
    world.ns.RecordScan("m", i, i, 1, "completed")
  end
  local history = world.env.GrovekeeperDB.scanHistory
  equal(#history, 20)
  equal(history[1].items, 25)
end)

test("AppendLog:: stamps, caps, and ClearLog empties", function()
  local world = test_helper.load()
  equal(world.ns.AppendLog("hello"), "[22:13:20] hello")
  for i = 1, 205 do
    world.ns.AppendLog(tostring(i))
  end
  equal(#world.env.GrovekeeperDB.scanLog, 200)
  equal(world.env.GrovekeeperDB.scanLog[200], "[22:13:20] 205")
  world.ns.ClearLog()
  equal(world.env.GrovekeeperDB.scanLog, {})
end)

test_helper.finish()
