package.path = "tests/lua/?.lua;" .. package.path
local test_helper = require("test_helper")
local test, equal, contains = test_helper.test, test_helper.equal, test_helper.contains
local find_text = test_helper.find_text

--- Create a world with the Grovekeeper tab attached.
-- @return table: Mock world.
-- @return table: Grovekeeper tab.
-- @return table: Grovekeeper panel.
local function attached_world()
  local world = test_helper.load()
  local frame = test_helper.add_auction_frame(world)
  world.auctions = { { id = 1, name = "Linen", count = 1, buyout = 50 } }
  test_helper.open(world)
  return world, frame.children[5].children[1], frame.children[4]
end

--- Run a /grovekeeper command.
-- @param world table: Mock world.
-- @param msg string: Command text.
local function slash(world, msg)
  world.env.SlashCmdList.GROVEKEEPER(msg)
end

test("AttachTab:: anchors after the last tab and reuses widgets", function()
  local world, tab = attached_world()
  local frame = world.env.AuctionHouseFrame
  equal(tab.parent.points[1].target == frame.Tabs[3], true)

  local root = world.env.CreateFrame("Frame", nil, frame)
  local other = test_helper.add_tab(world, root, 500)
  local count = #world.widgets
  test_helper.fire(world, "AUCTION_HOUSE_CLOSED")
  test_helper.open(world)
  equal(#world.widgets, count)
  equal(tab.parent.points[1].target == other, true)
end)

test("AttachTab:: skips a missing frame", function()
  local world = test_helper.load()
  test_helper.open(world)
  equal(find_text(world, "Grovekeeper"), nil)
end)

test("tab:: takes over from the Blizzard tabs until the display mode changes", function()
  local world, tab, panel = attached_world()
  local frame = world.env.AuctionHouseFrame
  world.env.PanelTemplates_SelectTab(frame.Tabs[1])
  equal(panel.shown, false)
  tab:fire("OnClick")
  equal(panel.shown, true)
  equal(tab.selected, true)
  equal(frame.Tabs[1].selected, false)
  equal(frame.Tabs[1].enabled, true)

  frame:SetDisplayMode()
  equal(panel.shown, false)
  equal(tab.selected, false)
end)

test("panel:: follows a scan from click to cooldown", function()
  local world, tab, panel = attached_world()
  tab:fire("OnClick")
  local button = find_text(world, "Sync AH")
  local bar = test_helper.find_kind(world, "StatusBar")
  equal(find_text(world, "No scans recorded yet.").shown, true)

  button:fire("OnClick")
  equal(button.text, "Starting")
  equal(button.enabled, false)
  test_helper.fire(world, "REPLICATE_ITEM_LIST_UPDATE")
  equal(button.text, "Scanning")
  equal(bar.children[1].text, "Reading auctions: 0 / 1 0%")
  test_helper.frame(world)
  equal(button.text, "Saving")
  equal(bar.children[1].text, "Saving items: 0 / 1 0%")
  test_helper.drain(world)

  equal(button.text, "Cooldown 15m")
  contains(find_text(world, "Last sync").text, "1 items  1 auctions")
  contains(find_text(world, "State:").text, "Tracked: 1")
  contains(find_text(world, "completed").text, "US Normal - Horde")

  world.now = world.now + 900
  panel:fire("OnUpdate", 1)
  equal(button.text, "Sync AH")
  equal(button.enabled, true)
end)

test("tooltip:: shows scan status on hover", function()
  local world = attached_world()
  local button = find_text(world, "Sync AH")
  local tooltip = world.env.GameTooltip
  button:fire("OnEnter")
  equal(tooltip.messages[1], "Grovekeeper v1.0.0")
  equal(tooltip.messages[3], "Ready to sync Auction House")
  button:fire("OnLeave")
  equal(tooltip.shown, false)
end)

test("history:: scrolls within bounds", function()
  local world = attached_world()
  for i = 1, 7 do
    world.ns.RecordScan("m", i, i, 1, "failed")
  end
  world.ns.UpdateUI()
  local header = find_text(world, "Scan History")
  equal(header.text, "Scan History  1-5 of 7")
  header.parent:fire("OnMouseWheel", -10)
  equal(header.text, "Scan History  3-7 of 7")
  header.parent:fire("OnMouseWheel", 10)
  equal(header.text, "Scan History  1-5 of 7")
end)

test("log:: restores, scrolls, and clears", function()
  local world = test_helper.load()
  world.ns.Print("before")
  test_helper.add_auction_frame(world)
  test_helper.open(world)
  local log = test_helper.find_kind(world, "ScrollingMessageFrame")
  local hint = find_text(world, "Scrolled up")
  contains(log.messages[1], "before")

  log:fire("OnMouseWheel", 1)
  equal(hint.shown, true)
  log:fire("OnMouseWheel", -1)
  equal(hint.shown, false)
  log:fire("OnMouseWheel", 1)
  find_text(world, "Bottom"):fire("OnClick")
  equal(hint.shown, false)

  find_text(world, "Clear Log"):fire("OnClick")
  equal(log.messages, {})
  equal(world.env.GrovekeeperDB.scanLog, {})
end)

test("slash:: reports status, scans, and clears", function()
  local world = attached_world()
  equal(world.env.SLASH_GROVEKEEPER1, "/grovekeeper")
  slash(world, "")
  contains(test_helper.last_chat(world), "Status: ready | Last sync: never")
  slash(world, " SCAN ")
  equal(world.requests, 1)
  slash(world, "")
  contains(test_helper.last_chat(world), "Status: cooldown 15m")
  slash(world, "clear")
  equal(#test_helper.find_kind(world, "ScrollingMessageFrame").messages, 1)
end)

test("globals:: the addon creates only its allowed globals", function()
  local world, tab = attached_world()
  tab:fire("OnClick")
  slash(world, "scan")
  test_helper.fire(world, "REPLICATE_ITEM_LIST_UPDATE")
  test_helper.drain(world)
  test_helper.fire(world, "AUCTION_HOUSE_CLOSED")
  equal(test_helper.leaked_globals(world), {})
end)

test_helper.finish()
