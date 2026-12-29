package.path = "tests/lua/?.lua;" .. package.path
local test_helper = require("test_helper")
local test, equal = test_helper.test, test_helper.equal
local ns = test_helper.load().ns

test("EncodeBase36:: encodes zero and larger values", function()
  equal(ns.EncodeBase36(0), "0")
  equal(ns.EncodeBase36(35), "z")
  equal(ns.EncodeBase36(36), "10")
  equal(tonumber(ns.EncodeBase36(1700000000), 36), 1700000000)
end)

test("AppendHistory:: anchors the first point and stores later deltas", function()
  local item = {}
  ns.AppendHistory(item, 36, 72, 5)
  equal(item, { h = "10,20,5", ht = 36, hc = 1 })
  ns.AppendHistory(item, 46, 72, 6)
  equal(item, { h = "10,20,5,a,20,6", ht = 46, hc = 2 })
end)

test("AppendHistory:: restarts when time moves backwards", function()
  local item = {}
  ns.AppendHistory(item, 100, 1, 1)
  ns.AppendHistory(item, 36, 1, 1)
  equal(item, { h = "10,1,1", ht = 36, hc = 1 })
end)

test("AppendHistory:: trims to 300 points and re-anchors the timestamp", function()
  local item = {}
  for i = 1, 401 do
    ns.AppendHistory(item, 1000 + i * 10, i, 1)
  end
  equal(item.hc, 300)
  local tokens = {}
  for token in item.h:gmatch("[^,]+") do
    tokens[#tokens + 1] = tonumber(token, 36)
  end
  equal(#tokens, 900)
  equal(tokens[1], 1000 + 102 * 10)
  equal(tokens[2], 102)
  local stamp = 0
  for i = 1, #tokens, 3 do
    stamp = stamp + tokens[i]
  end
  equal(stamp, item.ht)
end)

test("SummarizeTiers:: weights the cheapest 15 percent of supply", function()
  local low, market, depth = ns.SummarizeTiers({ [300] = 80, [100] = 10, [200] = 10 }, 100)
  equal(low, 100)
  equal(market, 133)
  equal(depth, { 100, 10, 200, 10, 300, 80 })
end)

test("SummarizeTiers:: caps depth at 25 tiers", function()
  local tiers = {}
  for i = 1, 30 do
    tiers[i] = 1
  end
  local _, _, depth = ns.SummarizeTiers(tiers, 30)
  equal(#depth, 50)
  equal(depth[49], 25)
end)

test("FormatDuration:: picks a compact unit", function()
  equal(ns.FormatDuration(-5), "0s")
  equal(ns.FormatDuration(45.9), "45s")
  equal(ns.FormatDuration(120), "2m")
  equal(ns.FormatDuration(185), "3m 05s")
  equal(ns.FormatDuration(725), "12m")
end)

test_helper.finish()
