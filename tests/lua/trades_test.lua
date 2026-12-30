package.path = "tests/lua/?.lua;" .. package.path
local test_helper = require("test_helper")
local test, equal = test_helper.test, test_helper.equal
local fire, transactions = test_helper.fire, test_helper.transactions

--- Open a merchant with water for sale and 20 linen cloth in the first bag slot.
-- @return table: Mock world.
local function open_merchant()
  local world = test_helper.load()
  world.merchant = { { link = "item:159", price = 25, stackCount = 5 } }
  world.container = { { hyperlink = "item:2589", itemID = 2589, stackCount = 20 } }
  world.sell_prices[2589] = 13
  world.bags[2589] = 20
  fire(world, "MERCHANT_SHOW")
  return world
end

--- Set an item's bag count and report the change.
-- @param world table: Mock world.
-- @param id number: Item ID.
-- @param count number: New bag count.
local function set_bag(world, id, count)
  world.bags[id] = count
  fire(world, "BAG_UPDATE_DELAYED")
end

--- Accept and complete a player trade.
-- @param world table: Mock world.
-- @param player table: Player's money and items.
-- @param target table: Other player's money and items.
local function complete_trade(world, player, target)
  world.trade = { Player = player, Target = target }
  fire(world, "TRADE_SHOW")
  fire(world, "TRADE_ACCEPT_UPDATE", 1, 1)
  fire(world, "UI_INFO_MESSAGE", world.env.LE_GAME_ERR_TRADE_COMPLETE)
end

test("vendor buys, sales and buybacks are recorded after the bags change", function()
  local world = open_merchant()
  world.env.BuyMerchantItem(1, 10)
  fire(world, "BAG_UPDATE_DELAYED")
  equal(transactions(world), {})
  set_bag(world, 159, 10)

  world.env.C_Container.UseContainerItem(0, 1)
  set_bag(world, 2589, 0)

  world.buyback = { { link = "item:2589", price = 260, qty = 20 } }
  world.env.BuybackItem(1)
  set_bag(world, 2589, 20)

  equal(transactions(world), {
    { channel = "Vendor", kind = "buy", itemId = 159, qty = 10, total = 50, fee = 0, time = world.now },
    { channel = "Vendor", kind = "sale", itemId = 2589, qty = 20, total = 260, fee = 0, time = world.now },
    { channel = "Vendor", kind = "buy", itemId = 2589, qty = 20, total = 260, fee = 0, time = world.now },
  })
end)

test("extended costs and item use away from a merchant are ignored", function()
  local world = open_merchant()
  world.merchant[1].hasExtendedCost = true
  world.env.BuyMerchantItem(1, 10)
  set_bag(world, 159, 10)
  fire(world, "MERCHANT_CLOSED")
  world.env.C_Container.UseContainerItem(0, 1)
  set_bag(world, 2589, 0)
  equal(transactions(world), {})
end)

test("vendor requests expire after five seconds", function()
  local world = open_merchant()
  world.env.BuyMerchantItem(1, 10)
  world.now = world.now + 6
  set_bag(world, 159, 10)
  equal(transactions(world), {})
end)

test("closing the merchant records a sale already visible in the bags", function()
  local world = open_merchant()
  world.env.C_Container.UseContainerItem(0, 1)
  world.bags[2589] = 0
  fire(world, "MERCHANT_CLOSED")
  equal(#transactions(world), 1)
  equal(transactions(world)[1].kind, "sale")
end)

test("a sale in flight is recorded after the merchant closes", function()
  local world = open_merchant()
  world.env.C_Container.UseContainerItem(0, 1)
  fire(world, "MERCHANT_CLOSED")
  equal(transactions(world), {})
  set_bag(world, 2589, 0)
  equal(#transactions(world), 1)
  equal(transactions(world)[1].kind, "sale")
end)

test("a sale and buyback in one bag update are both recorded in order", function()
  local world = open_merchant()
  world.env.C_Container.UseContainerItem(0, 1)
  world.buyback = { { link = "item:2589", price = 260, qty = 20 } }
  world.env.BuybackItem(1)
  fire(world, "BAG_UPDATE_DELAYED")
  local rows = transactions(world)
  equal(#rows, 2)
  equal({ rows[1].kind, rows[2].kind }, { "sale", "buy" })
end)

test("an expired request is not recorded with a later one", function()
  local world = open_merchant()
  world.env.BuyMerchantItem(1, 5)
  world.now = world.now + 6
  world.env.BuyMerchantItem(1, 10)
  set_bag(world, 159, 10)
  equal(#transactions(world), 1)
  equal(transactions(world)[1].qty, 10)
end)

test("trades for gold are recorded only on completion", function()
  local world = test_helper.load()
  world.trade = {
    Player = { money = 0, items = { { id = 2589, count = 10 }, { id = 2589, count = 5 } } },
    Target = { money = 500, items = {} },
  }
  fire(world, "TRADE_SHOW")
  fire(world, "TRADE_ACCEPT_UPDATE", 1, 1)
  fire(world, "UI_INFO_MESSAGE", 1)
  equal(transactions(world), {})
  fire(world, "UI_INFO_MESSAGE", world.env.LE_GAME_ERR_TRADE_COMPLETE)
  complete_trade(world, { money = 300, items = {} }, { money = 0, items = { { id = 159, count = 2 } } })
  equal(transactions(world), {
    { channel = "Trade", kind = "sale", itemId = 2589, qty = 15, total = 500, fee = 0, time = world.now },
    { channel = "Trade", kind = "buy", itemId = 159, qty = 2, total = 300, fee = 0, time = world.now },
  })
end)

test("mixed, barter and enchant trades are ignored", function()
  local cloth = { id = 2589, count = 10 }
  local water = { id = 159, count = 2 }
  local cases = {
    { { cloth, water }, {} },
    { { cloth }, { water } },
    { { cloth }, { [7] = water } },
  }
  for _, case in ipairs(cases) do
    local world = test_helper.load()
    complete_trade(world, { money = 0, items = case[1] }, { money = 500, items = case[2] })
    equal(transactions(world), {})
  end
end)

test_helper.finish()
