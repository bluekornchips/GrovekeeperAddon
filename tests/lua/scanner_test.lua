package.path = "tests/lua/?.lua;" .. package.path
local test_helper = require("test_helper")
local test, equal, contains = test_helper.test, test_helper.equal, test_helper.contains

local MARKET = "US Normal - Horde"

--- Create a world at an open Auction House with sample auctions.
-- @param count number or nil: Number of distinct items to list.
-- @return table: Mock world.
-- @return table: GrovekeeperDB.
local function open_world(count)
  local world = test_helper.load()
  for i = 1, count or 2 do
    world.auctions[i] = { id = i, name = "Item " .. i, count = 2, buyout = 200 }
  end
  test_helper.open(world)
  return world, world.env.GrovekeeperDB
end

--- Deliver the replicate list event.
-- @param world table: Mock world.
local function deliver(world)
  test_helper.fire(world, "REPLICATE_ITEM_LIST_UPDATE")
end

test("can't scan while closed, busy, or on cooldown", function()
  local closed = test_helper.load()
  equal(closed.ns.StartScan(), false)
  contains(test_helper.last_chat(closed), "Open the Auction House")

  local world, db = open_world()
  equal(world.ns.StartScan(), true)
  equal(db.lastScanRequest, world.now)
  equal(world.ns.StartScan(), false)
  contains(test_helper.last_chat(world), "already in progress")

  deliver(world)
  test_helper.drain(world)
  equal(world.ns.StartScan(), false)
  contains(test_helper.last_chat(world), "Next full sync available in 15m")
  world.now = world.now + 900
  equal(world.ns.CooldownLeft(), 0)
  equal(world.ns.StartScan(), true)
end)

test("rejected scan requests are recorded", function()
  local world, db = open_world()
  world.replicate_error = "nope"
  equal(world.ns.StartScan(), false)
  equal(world.ns.Scan.state, "idle")
  equal(db.scanHistory[1].outcome, "failed")
  equal(db.lastScanRequest, 0)
end)

test("scans save item totals without owner or bidder names", function()
  local world, db = open_world(1)
  world.auctions[2] = { id = 1, name = "Item 1", count = 1, buyout = 100 }
  world.auctions[3] = { id = 9, name = "Bid only", count = 1, buyout = 0 }
  world.ns.StartScan()
  deliver(world)
  equal(world.timer.cancelled, true)
  equal(world.ns.Scan.state, "reading")
  test_helper.frame(world)
  equal(world.ns.Scan.state, "saving")
  equal(db.realms, {})
  test_helper.drain(world)

  local realm = db.realms[MARKET]
  equal(realm.lastItems, 1)
  equal(realm.lastAuctions, 2)
  equal(realm.lastScan, world.now)
  equal(realm.items[1], {
    n = "Item 1", mkt = 100, min = 100, qty = 3, cnt = 2, seen = world.now,
    d = { 100, 3 }, h = world.ns.EncodeBase36(world.now) .. ",2s,3", ht = world.now, hc = 1,
  })
  equal(db.scanHistory[1].outcome, "completed")
  equal(test_helper.show(db):find("Owner"), nil)
  equal(test_helper.show(db):find("Bidder"), nil)
  contains(test_helper.last_chat(world), "Reload UI")
end)

test("missing item names fall back to cached or older ones", function()
  local world, db = open_world(1)
  world.auctions[1].name = nil
  world.item_names[1] = "Cached"
  deliver(world)
  test_helper.drain(world)
  equal(db.realms[MARKET].items[1].n, "Cached")

  world.item_names[1] = nil
  world.now = world.now + 900
  deliver(world)
  test_helper.drain(world)
  equal(db.realms[MARKET].items[1].n, "Cached")
  equal(db.realms[MARKET].items[1].hc, 2)
end)

test("long scans spread work across frames", function()
  local world = open_world(450)
  world.in_combat = true
  world.clock_step = 10
  deliver(world)
  test_helper.frame(world)
  equal(world.ns.Scan.index, 200)
  test_helper.frame(world)
  test_helper.frame(world)
  equal(world.ns.Scan.state, "saving")
  test_helper.frame(world)
  equal(world.ns.Scan.index, 1)
end)

test("an error during a scan leaves saved data alone", function()
  local world, db = open_world()
  world.auctions[2].name = nil
  world.env.C_Item.GetItemNameByID = function() error("boom") end
  deliver(world)
  test_helper.drain(world)
  equal(db.realms, {})
  equal(db.scanHistory[1].outcome, "failed")
  contains(test_helper.last_chat(world), "boom")
end)

test("late results are accepted after a timeout", function()
  local world, db = open_world()
  world.ns.StartScan()
  equal(world.timer.seconds, 15)
  for _ = 1, 3 do
    world.timer.callback()
  end
  contains(test_helper.last_chat(world), "45s of 60s")
  equal(world.ns.Scan.state, "waiting")
  world.timer.callback()
  equal(world.timer.cancelled, true)
  equal(db.scanHistory[1].outcome, "timeout")
  deliver(world)
  equal(world.ns.Scan.state, "reading")
end)

test("passive scans skip recent and empty results", function()
  local world, db = open_world()
  db.lastFullScan = world.now - 600
  deliver(world)
  equal(world.ns.Scan.state, "idle")
  world.now = world.now + 1
  deliver(world)
  equal(world.ns.Scan.state, "reading")
  deliver(world)
  test_helper.drain(world)
  equal(#db.scanHistory, 1)

  local empty = open_world(0)
  deliver(empty)
  equal(empty.ns.Scan.state, "idle")
end)

test("closing the AH cancels a scan unless it's saving", function()
  local world, db = open_world()
  world.ns.StartScan()
  test_helper.fire(world, "AUCTION_HOUSE_CLOSED")
  equal(world.timer.cancelled, true)
  equal(db.scanHistory[1].outcome, "cancelled")

  test_helper.open(world)
  deliver(world)
  test_helper.fire(world, "AUCTION_HOUSE_CLOSED")
  equal(#db.scanHistory, 2)
  equal(world.ns.Scan.state, "idle")

  test_helper.open(world)
  deliver(world)
  test_helper.frame(world)
  test_helper.fire(world, "AUCTION_HOUSE_CLOSED")
  test_helper.drain(world)
  equal(db.scanHistory[1].outcome, "completed")
end)

test("clearing data stops an active scan", function()
  local world = open_world()
  world.ns.StartScan()
  world.ns.ClearData()
  equal(world.timer.cancelled, true)
  equal(world.ns.Scan.state, "idle")
  equal(world.env.GrovekeeperDB.lastScanRequest, 0)
  equal(#world.env.GrovekeeperDB.scanLog, 1)
  contains(test_helper.last_chat(world), "Cleared scans, trades, recipes and your shopping list.")
end)

test_helper.finish()
