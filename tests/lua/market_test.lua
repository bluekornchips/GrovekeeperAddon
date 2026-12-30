package.path = "tests/lua/?.lua;" .. package.path
local test_helper = require("test_helper")
local test, equal = test_helper.test, test_helper.equal

test("game rules map to ruleset names", function()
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

test("unknown regions are left out of the market key", function()
  local world = test_helper.load()
  world.region = 3
  equal(world.ns.ResolveMarketKey(), "EU Normal - Horde")
  world.region = 90
  equal(world.ns.ResolveMarketKey(), "Normal - Horde")
end)

test("Blackwater is detected from the auctioneer or the map", function()
  local world = test_helper.load()
  world.units.npc = false
  equal(world.ns.ResolveMarketKey(), "US Normal - Blackwater")
  world.units.npc = nil
  equal(world.ns.ResolveMarketKey(), "US Normal - Horde")
  world.map = 1446
  equal(world.ns.ResolveMarketKey(), "US Normal - Blackwater")
end)

test("loading keeps saved data and resetting clears it", function()
  local saved = { version = 1, lastFullScan = 5, realms = {}, scanHistory = {}, scanLog = {} }
  local world = test_helper.load(saved)
  equal(world.env.GrovekeeperDB == saved, true)
  world.ns.ResetDB()
  equal(world.env.GrovekeeperDB.lastFullScan, 0)
end)

test("realm records are created once and counted after a scan", function()
  local world = test_helper.load()
  local ns = world.ns
  local realm = ns.EnsureRealm("US PvP - Horde")
  equal(realm, { items = {}, lastScan = 0, lastItems = 0, lastAuctions = 0 })
  equal(ns.EnsureRealm("US PvP - Horde") == realm, true)
  ns.Character()
  equal(ns.CountMarkets(), 0)
  realm.lastScan = world.now
  equal(ns.CountMarkets(), 1)
end)

test("characters keep numbered labels until a reset", function()
  local world = test_helper.load()
  local env, ns = world.env, world.ns
  local first = ns.Character()
  local first_label = env.GrovekeeperCharacter
  equal(first_label.label, "Character 1")

  env.GrovekeeperCharacter = nil
  equal(ns.Character() == first, false)
  local second_label = env.GrovekeeperCharacter
  equal(second_label.label, "Character 2")

  env.GrovekeeperCharacter = first_label
  equal(ns.Character() == first, true)

  env.GrovekeeperCharacter = second_label
  ns.ResetDB()
  world.now = world.now + 1
  ns.Character()
  equal(env.GrovekeeperCharacter.label, "Character 1")
end)

test("last sync label shows never or time elapsed", function()
  local world = test_helper.load()
  equal(world.ns.LastSyncLabel(), "never")
  world.env.GrovekeeperDB.lastFullScan = world.now - 30
  equal(world.ns.LastSyncLabel(), "30s ago")
end)

test("only the newest 20 scans are kept", function()
  local world = test_helper.load()
  for i = 1, 25 do
    world.ns.RecordScan("m", i, i, 1, "completed")
  end
  local history = world.env.GrovekeeperDB.scanHistory
  equal(#history, 20)
  equal(history[1].items, 25)
end)

test("scan log adds timestamps, caps its size, and clears", function()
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
