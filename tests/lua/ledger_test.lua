package.path = "tests/lua/?.lua;" .. package.path
local test_helper = require("test_helper")
local test, equal, contains = test_helper.test, test_helper.equal, test_helper.contains
local fire, transactions = test_helper.fire, test_helper.transactions

--- Request a pickup from the first mail, then apply the server's change.
-- @param world table: Mock world.
-- @param call string: Loot API name.
-- @param changes table: Mail fields after the pickup.
local function loot(world, call, changes)
  world.env[call](1)
  for key, value in pairs(changes) do
    world.inbox[1][key] = value
  end
  fire(world, "MAIL_SUCCESS")
end

--- Send a COD parcel for 500 copper.
-- @param world table: Mock world.
-- @param items table: Attachments by slot.
local function send_cod(world, items)
  world.outbox = { cod = 500, items = items }
  world.env.SendMail("Recipient", "Herb order")
  fire(world, "MAIL_SEND_SUCCESS")
end

--- Collect the payment for a COD parcel.
-- @param world table: Mock world.
local function collect_payment(world)
  world.inbox = { { sender = "Recipient", subject = "COD Payment: Herb order", money = 500 } }
  loot(world, "TakeInboxMoney", { money = 0 })
end

test("auction sales record the bid and the cut", function()
  local world = test_helper.load()
  world.inbox = { {
    subject = "Auction successful: Copper Ore",
    money = 970,
    invoice = { kind = "seller", name = "Copper Ore", bid = 1000, cut = 50, count = 20 },
  } }
  loot(world, "TakeInboxMoney", { money = 0 })
  equal(transactions(world), {
    { channel = "Auction", kind = "sale", name = "Copper Ore", qty = 20, total = 1000, fee = 50, time = world.now },
  })
end)

test("auction purchases record the item, quantity and total", function()
  local world = test_helper.load()
  world.inbox = { {
    subject = "Auction won: Copper Ore",
    invoice = { kind = "buyer", name = "Copper Ore", bid = 1000, count = 20 },
    items = { { id = 2770, count = 20 } },
  } }
  loot(world, "AutoLootMailItem", { items = {} })
  equal(transactions(world), {
    { channel = "Auction", kind = "buy", itemId = 2770, name = "Copper Ore", qty = 20, total = 1000, fee = 0, time = world.now },
  })
end)

test("partial pickups split the price without losing copper", function()
  local world = test_helper.load()
  world.inbox = { {
    subject = "Auction won: Copper Ore",
    invoice = { kind = "buyer", name = "Copper Ore", bid = 100, count = 3 },
    items = { { id = 2770, count = 2 }, { id = 2770, count = 1 } },
  } }
  loot(world, "TakeInboxItem", { items = { [2] = { id = 2770, count = 1 } } })
  local rows = transactions(world)
  equal(#rows, 1)
  equal({ rows[1].qty, rows[1].total }, { 2, 67 })
  loot(world, "TakeInboxItem", { items = {} })
  equal(#rows, 2)
  equal({ rows[2].qty, rows[2].total }, { 1, 33 })
end)

test("one loot call records attachments that settle separately", function()
  local world = test_helper.load()
  world.inbox = { {
    subject = "Auction won: Copper Ore",
    invoice = { kind = "buyer", name = "Copper Ore", bid = 100, count = 3 },
    items = { { id = 2770, count = 2 }, { id = 2770, count = 1 } },
  } }
  loot(world, "AutoLootMailItem", { items = { [2] = { id = 2770, count = 1 } } })
  world.inbox = {}
  fire(world, "MAIL_SUCCESS")
  fire(world, "MAIL_INBOX_UPDATE")
  local rows = transactions(world)
  equal(#rows, 2)
  equal({ rows[1].qty, rows[1].total }, { 2, 67 })
  equal({ rows[2].qty, rows[2].total }, { 1, 33 })
end)

test("mail requests in flight survive closing the mailbox", function()
  local world = test_helper.load()
  world.outbox = { cod = 500, items = { { id = 765, count = 5 } } }
  world.env.SendMail("Recipient", "Herb order")
  fire(world, "MAIL_CLOSED")
  fire(world, "MAIL_SEND_SUCCESS")

  world.inbox = { { subject = "COD Payment: Herb order", money = 500 } }
  world.env.TakeInboxMoney(1)
  fire(world, "MAIL_CLOSED")
  world.inbox = {}
  fire(world, "MAIL_SUCCESS")
  equal(#transactions(world), 1)
  equal(transactions(world)[1].kind, "sale")
end)

test("reopening the mailbox drops an unsettled pickup", function()
  local world = test_helper.load()
  world.inbox = { { subject = "Herb order", cod = 500, items = { { id = 765, count = 5 } } } }
  world.env.TakeInboxItem(1)
  fire(world, "MAIL_CLOSED")
  fire(world, "MAIL_SHOW")
  world.inbox = {}
  fire(world, "MAIL_INBOX_UPDATE")
  equal(transactions(world), {})
end)

test("COD purchases are recorded when the attachments are taken", function()
  local world = test_helper.load()
  world.item_names[765] = "Silverleaf"
  world.inbox = { { subject = "Herb order", cod = 500, items = { { id = 765, count = 5 } } } }
  loot(world, "TakeInboxItem", { cod = 0, items = {} })
  equal(transactions(world), {
    { channel = "COD", kind = "buy", itemId = 765, name = "Silverleaf", qty = 5, total = 500, fee = 0, time = world.now },
  })
end)

test("a COD payment is matched to its parcel once", function()
  local world = test_helper.load()
  send_cod(world, { { id = 765, count = 5 } })
  collect_payment(world)
  local expected = {
    { channel = "COD", kind = "sale", itemId = 765, qty = 5, total = 500, fee = 0, time = world.now },
  }
  equal(transactions(world), expected)
  collect_payment(world)
  equal(transactions(world), expected)
end)

test("ambiguous COD payments are skipped", function()
  local duplicate = test_helper.load()
  send_cod(duplicate, { { id = 765, count = 5 } })
  send_cod(duplicate, { { id = 765, count = 5 } })
  collect_payment(duplicate)
  equal(transactions(duplicate), {})

  local mixed = test_helper.load()
  send_cod(mixed, { { id = 765, count = 5 }, { id = 2447, count = 5 } })
  collect_payment(mixed)
  equal(transactions(mixed), {})
end)

test("a failed pickup is discarded", function()
  local world = test_helper.load()
  world.inbox = { { subject = "Herb order", cod = 500, items = { { id = 765, count = 5 } } } }
  world.env.TakeInboxItem(1)
  fire(world, "MAIL_FAILED")
  world.inbox = {}
  fire(world, "MAIL_INBOX_UPDATE")
  equal(transactions(world), {})
end)

test("a full ledger drops new entries and warns once", function()
  local world = test_helper.load()
  world.env.GrovekeeperDB.transactionCount = 19999
  for i = 1, 3 do
    world.ns.RecordTrade({ kind = "buy", channel = "Vendor", itemId = 159, qty = i, total = 1 })
  end
  equal(#transactions(world), 1)
  equal(world.env.GrovekeeperDB.transactionCount, 20000)
  equal(#world.env.DEFAULT_CHAT_FRAME.messages, 1)
  contains(test_helper.last_chat(world), "Ledger full")
end)

test("mail names and subjects are not saved", function()
  local world = test_helper.load()
  send_cod(world, { { id = 765, count = 5 } })
  world.inbox = { {
    sender = "Sender",
    subject = "Auction won: Copper Ore",
    invoice = { kind = "buyer", name = "Copper Ore", bid = 1000, count = 20 },
    items = { { id = 2770, count = 20 } },
  } }
  loot(world, "TakeInboxItem", { items = {} })
  equal(#transactions(world), 1)
  local saved = test_helper.show(world.env.GrovekeeperDB)
  for _, text in ipairs({ "Recipient", "Herb order", "Sender", "Auction won", "Counterparty" }) do
    equal(saved:find(text, 1, true), nil)
  end
end)

test_helper.finish()
