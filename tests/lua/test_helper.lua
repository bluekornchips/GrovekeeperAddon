local test_helper = {}

local unpack = unpack or rawget(table, "unpack")
local passed = 0
local failed = 0

local STD_GLOBALS = {
  "assert", "error", "ipairs", "math", "next", "pairs", "pcall", "select",
  "string", "table", "tonumber", "tostring", "type",
}

local IGNORED_METHODS = {
  "ClearFocus", "EnableMouse", "EnableMouseWheel", "SetAutoFocus", "SetBackdrop", "SetBackdropBorderColor",
  "SetBackdropColor", "SetFading", "SetFontObject", "SetFrameLevel", "SetFrameStrata", "SetHeight",
  "SetHyperlink", "SetItemByID", "SetJustifyH", "SetMaxLetters", "SetMaxLines", "SetMinMaxValues",
  "SetMotionScriptsWhileDisabled", "SetOwner", "SetSize", "SetStatusBarColor", "SetStatusBarTexture",
  "SetTextColor", "SetValue", "SetWidth", "SetWordWrap",
}

local Widget = {}
Widget.__index = Widget

--- Accept and ignore a call.
local function ignore()
  return nil
end

for _, method in ipairs(IGNORED_METHODS) do
  Widget[method] = ignore
end

--- Record the enabled state.
-- @param enabled boolean: New state.
function Widget:SetEnabled(enabled)
  self.enabled = enabled
end

--- Record the shown state.
-- @param shown boolean: New state.
function Widget:SetShown(shown)
  self.shown = shown
end

--- Record the text.
-- @param text string: New text.
function Widget:SetText(text)
  self.text = text
end

--- Get the stored text.
-- @return string: Current text.
function Widget:GetText()
  return self.text or ""
end

--- Is the widget shown?
-- @return boolean: Shown state.
function Widget:IsShown()
  return self.shown
end

--- Bottom edge of the widget.
-- @return number or nil: Bottom edge.
function Widget:GetBottom()
  return self.bottom
end

--- Right edge of the widget.
-- @return number or nil: Right edge.
function Widget:GetRight()
  return self.right
end

--- Compare two values, recursing into tables.
-- @param a any: First value.
-- @param b any: Second value.
-- @return boolean: True when both values match.
local function deep_equal(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then
    return a == b
  end
  for key, value in pairs(a) do
    if not deep_equal(value, b[key]) then
      return false
    end
  end
  for key in pairs(b) do
    if a[key] == nil then
      return false
    end
  end
  return true
end

--- Render a value for a failure message.
-- @param value any: Value to render.
-- @return string: Readable text.
function test_helper.show(value)
  if type(value) ~= "table" then
    return tostring(value)
  end
  local parts = {}
  for key, item in pairs(value) do
    parts[#parts + 1] = tostring(key) .. "=" .. test_helper.show(item)
  end
  table.sort(parts)
  return "{" .. table.concat(parts, ", ") .. "}"
end

--- Fail the current test unless two values match.
-- @param actual any: Observed value.
-- @param expected any: Expected value.
function test_helper.equal(actual, expected)
  if not deep_equal(actual, expected) then
    error("expected " .. test_helper.show(expected) .. ", got " .. test_helper.show(actual), 2)
  end
end

--- Fail the current test unless text contains a substring.
-- @param text string: Observed text.
-- @param part string: Expected substring.
function test_helper.contains(text, part)
  if not (text and text:find(part, 1, true)) then
    error("expected '" .. tostring(text) .. "' to contain '" .. part .. "'", 2)
  end
end

--- Run one test and record its result.
-- @param name string: Test name.
-- @param body function: Test body.
function test_helper.test(name, body)
  local ok, err = pcall(body)
  if ok then
    passed = passed + 1
    print("ok " .. (passed + failed) .. " - " .. name)
  else
    failed = failed + 1
    print("not ok " .. (passed + failed) .. " - " .. name .. "\n  " .. tostring(err))
  end
end

--- Print the totals and exit nonzero after any failure.
function test_helper.finish()
  print(string.format("%d passed, %d failed", passed, failed))
  os.exit(failed == 0 and 0 or 1)
end

--- Make a mock widget.
-- @param world table: Mock world that tracks the widget.
-- @param kind string: Widget type.
-- @param parent table or nil: Parent widget.
-- @return table: New widget.
local function new_widget(world, kind, parent)
  local widget = setmetatable({
    world = world,
    kind = kind,
    parent = parent,
    children = {},
    scripts = {},
    events = {},
    messages = {},
    points = {},
    shown = true,
    enabled = true,
    at_bottom = true,
  }, Widget)
  if parent then
    parent.children[#parent.children + 1] = widget
  end
  world.widgets[#world.widgets + 1] = widget
  return widget
end

--- Add a child font string.
-- @return table: New font string.
function Widget:CreateFontString()
  return new_widget(self.world, "FontString", self)
end

--- Show the widget.
function Widget:Show()
  self.shown = true
end

--- Hide the widget.
function Widget:Hide()
  self.shown = false
end

--- Record an anchor.
-- @param point string: Anchor point.
-- @param target table: Anchor target.
function Widget:SetPoint(point, target)
  self.points[#self.points + 1] = { point = point, target = target }
end

--- Drop all anchors.
function Widget:ClearAllPoints()
  self.points = {}
end

--- Attach a script handler.
-- @param script string: Script name.
-- @param handler function: Handler.
function Widget:SetScript(script, handler)
  self.scripts[script] = handler
end

--- Run a script handler.
-- @param script string: Script name.
-- @param ... any: Handler arguments.
function Widget:fire(script, ...)
  self.scripts[script](self, ...)
end

--- Register an event.
-- @param event string: Event name.
function Widget:RegisterEvent(event)
  self.events[event] = true
end

--- Unregister an event.
-- @param event string: Event name.
function Widget:UnregisterEvent(event)
  self.events[event] = nil
end

--- List the child widgets.
-- @return ...: Child widgets.
function Widget:GetChildren()
  return unpack(self.children)
end

--- Check the widget type.
-- @param kind string: Type to compare.
-- @return boolean: True on a match.
function Widget:IsObjectType(kind)
  return self.kind == kind
end

--- Append a message.
-- @param message string: Message text.
function Widget:AddMessage(message)
  self.messages[#self.messages + 1] = message
end

Widget.AddLine = Widget.AddMessage

--- Clear messages.
function Widget:Clear()
  self.messages = {}
  self.at_bottom = true
end

--- True if the log is scrolled to the bottom.
-- @return boolean: True at the bottom.
function Widget:AtBottom()
  return self.at_bottom
end

--- Scroll away from the bottom.
function Widget:ScrollUp()
  self.at_bottom = false
end

--- Scroll back to the bottom.
function Widget:ScrollToBottom()
  self.at_bottom = true
end

Widget.ScrollDown = Widget.ScrollToBottom

--- Load a Lua chunk bound to an environment on Lua 5.1 and later.
-- @param path string: File path.
-- @param env table: Chunk environment.
-- @return function: Loaded chunk.
local function load_chunk(path, env)
  if setfenv then
    return setfenv(assert(loadfile(path)), env)
  end
  return assert(loadfile(path, "t", env))
end

--- List the Lua files named in the TOC.
-- @return table: File names in load order.
local function toc_files()
  local files = {}
  for line in io.lines("Grovekeeper/Grovekeeper.toc") do
    if line:match("%.lua$") then
      files[#files + 1] = line
    end
  end
  return files
end

--- Add the search and purchase calls to the mock Auction House.
-- @param world table: Mock world.
-- @param api table: Mock C_AuctionHouse table.
local function add_shopping_api(world, api)
  for _, name in ipairs({
    "SendSearchQuery", "SendSellSearchQuery", "StartCommoditiesPurchase",
    "ConfirmCommoditiesPurchase", "CancelCommoditiesPurchase", "PlaceBid",
  }) do
    api[name] = function(...)
      world.calls[#world.calls + 1] = { name, ... }
    end
  end
  api.MakeItemKey = function(id) return { itemID = id, itemLevel = 0, itemSuffix = 0 } end
  api.GetItemKeyInfo = function(key) return { isCommodity = world.gear[key.itemID] == nil } end
  api.IsThrottledMessageSystemReady = function() return true end
  api.GetQuoteDurationRemaining = function() return 30 end
  api.RequestMoreCommoditySearchResults = function() return true end
  api.RequestMoreItemSearchResults = api.RequestMoreCommoditySearchResults
  api.HasFullCommoditySearchResults = api.RequestMoreCommoditySearchResults
  api.HasFullItemSearchResults = api.RequestMoreCommoditySearchResults
  api.GetNumCommoditySearchResults = function(id) return #(world.commodities[id] or {}) end
  api.GetCommoditySearchResultInfo = function(id, i) return world.commodities[id][i] end
  api.GetNumItemSearchResults = function(key) return #world.gear[key.itemID] end
  api.GetItemSearchResultInfo = function(key, i) return world.gear[key.itemID][i] end
end

--- Add the mailbox calls.
-- @param world table: Mock world.
-- @param env table: Global environment.
local function add_mail_api(world, env)
  env.ATTACHMENTS_MAX_RECEIVE = 16
  env.ATTACHMENTS_MAX_SEND = 12
  env.COD_PAYMENT = "COD Payment: %s"
  for _, name in ipairs({ "SendMail", "TakeInboxMoney", "TakeInboxItem", "AutoLootMailItem" }) do
    env[name] = ignore
  end
  env.GetInboxNumItems = function() return #world.inbox end
  env.GetInboxHeaderInfo = function(index)
    local mail = world.inbox[index]
    return nil, nil, mail.sender, mail.subject, mail.money or 0, mail.cod or 0
  end
  env.GetInboxInvoiceInfo = function(index)
    local invoice = world.inbox[index].invoice
    if invoice then
      return invoice.kind, invoice.name, "Counterparty", invoice.bid, 0, 0, invoice.cut, nil, nil, nil, invoice.count
    end
  end
  env.GetInboxItem = function(index, slot)
    local item = (world.inbox[index].items or {})[slot]
    if item then
      return "Item", item.id, 1, item.count
    end
  end
  env.GetSendMailCOD = function() return world.outbox.cod end
  env.GetSendMailItem = function(slot)
    local item = world.outbox.items[slot]
    if item then
      return "Item", item.id, 1, item.count
    end
  end
end

--- Add the bag and merchant calls.
-- @param world table: Mock world.
-- @param env table: Global environment.
local function add_merchant_api(world, env)
  env.BuyMerchantItem = ignore
  env.BuybackItem = ignore
  env.C_Container = {
    UseContainerItem = ignore,
    GetContainerItemInfo = function(_, slot) return world.container[slot] end,
  }
  env.C_MerchantFrame = { GetItemInfo = function(index) return world.merchant[index] end }
  env.GetMerchantItemLink = function(index) return world.merchant[index].link end
  env.GetBuybackItemLink = function(index) return world.buyback[index].link end
  env.GetBuybackItemInfo = function(index)
    return "Item", 1, world.buyback[index].price, world.buyback[index].qty
  end
  env.C_Item.GetItemCount = function(id) return world.bags[id] or 0 end
  env.C_Item.GetItemInfoInstant = function(link) return tonumber(link:match("item:(%d+)")) end
  env.C_Item.GetItemInfo = function(link)
    return "Item", link, 1, 1, 1, "", "", 20, "", 1, world.sell_prices[env.C_Item.GetItemInfoInstant(link)]
  end
end

--- Add the player trade calls.
-- @param world table: Mock world.
-- @param env table: Global environment.
local function add_trade_api(world, env)
  env.LE_GAME_ERR_TRADE_COMPLETE = 226
  for _, side in ipairs({ "Player", "Target" }) do
    env["Get" .. side .. "TradeMoney"] = function() return world.trade[side].money end
    env["GetTrade" .. side .. "ItemInfo"] = function(slot)
      local item = world.trade[side].items[slot]
      if item then
        return "Item", 1, item.count
      end
    end
    env["GetTrade" .. side .. "ItemLink"] = function(slot)
      local item = world.trade[side].items[slot]
      return item and "item:" .. item.id
    end
  end
end

--- Add the profession calls.
-- @param world table: Mock world.
-- @param env table: Global environment.
local function add_profession_api(world, env)
  env.C_TradeSkillUI = {
    IsTradeSkillReady = function() return true end,
    IsDataSourceChanging = function() return false end,
    IsTradeSkillLinked = function() return world.skill_window == "linked" end,
    IsTradeSkillGuild = function() return world.skill_window == "guild" end,
    IsNPCCrafting = function() return world.skill_window == "npc" end,
    GetBaseProfessionInfo = function() return { professionName = world.profession } end,
    GetProfessionInfoByRecipeID = function(id) return { professionName = world.recipes[id].profession } end,
    GetAllRecipeIDs = function()
      local ids = {}
      for id in pairs(world.recipes) do
        ids[#ids + 1] = id
      end
      return ids
    end,
    GetRecipeInfo = function(id) return world.recipes[id] end,
    GetRecipeSchematic = function(id) return world.recipes[id].schematic end,
    GetRecipeItemLink = function(id) return world.recipes[id].link end,
  }
end

--- Build the mock client API table.
-- @param world table: Mock world.
-- @return table: Global environment.
local function build_env(world)
  local env = {}
  for _, name in ipairs(STD_GLOBALS) do
    env[name] = _G[name]
  end
  env.unpack = unpack
  env.SlashCmdList = {}
  env.GameFontHighlightSmall = {}
  env.DEFAULT_CHAT_FRAME = new_widget(world, "Chat", nil)
  env.GameTooltip = new_widget(world, "Tooltip", nil)

  env.time = function() return world.now end
  env.date = function(format, stamp) return os.date("!" .. format, stamp or world.now) end
  env.debugprofilestop = function()
    world.clock = world.clock + world.clock_step
    return world.clock
  end
  env.InCombatLockdown = function() return world.in_combat end
  env.GetCurrentRegion = function() return world.region end
  env.UnitExists = function(unit) return world.units[unit] ~= nil end
  env.UnitFactionGroup = function(unit) return world.units[unit] or nil end

  env.Enum = { GameRule = { HardcoreRuleset = 10, PvPRuleset = 213, RPRuleset = 214 } }
  env.C_GameRules = { IsGameRuleActive = function(rule) return world.rules[rule] == true end }
  env.C_Map = { GetBestMapForUnit = function() return world.map end }
  env.C_Item = {
    GetItemNameByID = function(id) return world.item_names[id] end,
    RequestLoadItemDataByID = ignore,
  }
  env.C_CurrencyInfo = { GetCoinTextureString = function(copper) return copper .. "c" end }
  env.GetMoney = function() return world.money end
  env.AuctionHouseUtil = { GetErrorText = function() return "Auction error" end }
  env.C_AddOns = { GetAddOnMetadata = function() return "1.0.0" end }

  env.C_Timer = {
    After = function(_, callback)
      world.after[#world.after + 1] = callback
    end,
    NewTimer = function(seconds, callback)
      local timer = { seconds = seconds, callback = callback }
      timer.Cancel = function(self)
        self.cancelled = true
      end
      world.timer = timer
      return timer
    end,
  }
  env.C_Timer.NewTicker = env.C_Timer.NewTimer

  env.C_AuctionHouse = {
    ReplicateItems = function()
      if world.replicate_error then
        error(world.replicate_error)
      end
      world.requests = world.requests + 1
    end,
    GetNumReplicateItems = function() return #world.auctions end,
    GetReplicateItemInfo = function(index)
      local auction = world.auctions[index + 1]
      return auction.name, 0, auction.count, 1, true, 1, "", 0, 0, auction.buyout, 0,
        "Bidder", "Bidder Full", "Owner", "Owner Full", 0, auction.id, true
    end,
  }
  add_shopping_api(world, env.C_AuctionHouse)
  add_mail_api(world, env)
  add_merchant_api(world, env)
  add_trade_api(world, env)
  add_profession_api(world, env)

  env.CreateFrame = function(kind, name, parent)
    local widget = new_widget(world, kind, parent)
    if name then
      env[name] = widget
    end
    return widget
  end
  env.PanelTemplates_TabResize = ignore
  env.PanelTemplates_SelectTab = function(tab)
    tab.selected = true
    tab.enabled = false
  end
  env.PanelTemplates_DeselectTab = function(tab)
    tab.selected = false
    tab.enabled = true
  end
  env.hooksecurefunc = function(target, method, hook)
    if type(target) == "string" then
      target, method, hook = env, target, method
    end
    local original = target[method]
    target[method] = function(...)
      original(...)
      hook(...)
    end
  end

  return env
end

--- Add a mock AuctionHouseFrame with three bottom tabs.
-- @param world table: Mock world.
-- @return table: The AuctionHouseFrame mock.
function test_helper.add_auction_frame(world)
  local frame = new_widget(world, "Frame", nil)
  frame.bottom = 100
  frame.Tabs = {}
  frame.SetDisplayMode = ignore
  for i = 1, 3 do
    frame.Tabs[i] = test_helper.add_tab(world, frame, 100 * i)
  end
  world.env.AuctionHouseFrame = frame
  return frame
end

--- Add a bottom tab below the Auction House.
-- @param world table: Mock world.
-- @param parent table: Parent widget.
-- @param right number: Right edge.
-- @return table: The tab mock.
function test_helper.add_tab(world, parent, right)
  local tab = new_widget(world, "Button", parent)
  tab.bottom = 72
  tab.right = right
  return tab
end

--- Create a mock world and load the addon in TOC order.
-- @param saved table or nil: GrovekeeperDB contents present at load.
-- @return table: Mock world with env and ns.
function test_helper.load(saved)
  local world = {
    ns = {},
    widgets = {},
    after = {},
    auctions = {},
    item_names = {},
    calls = {},
    commodities = {},
    gear = {},
    inbox = {},
    outbox = { cod = 0, items = {} },
    bags = {},
    container = {},
    merchant = {},
    buyback = {},
    sell_prices = {},
    recipes = {},
    money = 100000,
    rules = {},
    units = { player = "Horde", npc = "Horde" },
    now = 1700000000,
    clock = 0,
    clock_step = 0,
    region = 1,
    map = 1454,
    requests = 0,
    in_combat = false,
  }
  world.env = build_env(world)
  world.env.GrovekeeperDB = saved

  world.known_globals = { GrovekeeperCharacter = true, GrovekeeperDB = true, SLASH_GROVEKEEPER1 = true }
  for name in pairs(world.env) do
    world.known_globals[name] = true
  end
  world.known_globals.AuctionHouseFrame = true

  for _, file in ipairs(toc_files()) do
    load_chunk("Grovekeeper/" .. file, world.env)("Grovekeeper", world.ns)
  end
  test_helper.fire(world, "ADDON_LOADED", "Grovekeeper")
  test_helper.fire(world, "PLAYER_LOGIN")
  return world
end

--- Deliver a game event to every registered widget.
-- @param world table: Mock world.
-- @param event string: Event name.
-- @param ... any: Event arguments.
function test_helper.fire(world, event, ...)
  for _, widget in ipairs(world.widgets) do
    if widget.events[event] then
      widget:fire("OnEvent", event, ...)
    end
  end
end

--- Run one frame for every visible OnUpdate handler.
-- @param world table: Mock world.
-- @param elapsed number or nil: Seconds since the last frame.
function test_helper.frame(world, elapsed)
  for _, widget in ipairs(world.widgets) do
    if widget.shown and widget.scripts.OnUpdate then
      widget:fire("OnUpdate", elapsed or 0)
    end
  end
end

--- Run frames until the scanner is idle.
-- @param world table: Mock world.
function test_helper.drain(world)
  while world.ns.Scan.state ~= "idle" do
    test_helper.frame(world)
  end
end

--- Run deferred callbacks.
-- @param world table: Mock world.
function test_helper.run_after(world)
  local pending = world.after
  world.after = {}
  for _, callback in ipairs(pending) do
    callback()
  end
end

--- Open the Auction House and run deferred callbacks.
-- @param world table: Mock world.
function test_helper.open(world)
  test_helper.fire(world, "AUCTION_HOUSE_SHOW")
  test_helper.run_after(world)
end

--- Get the ledger rows saved for the current character.
-- @param world table: Mock world.
-- @return table: Saved transactions.
function test_helper.transactions(world)
  return world.ns.Character().transactions
end

--- Get the newest chat line.
-- @param world table: Mock world.
-- @return string: Last chat message.
function test_helper.last_chat(world)
  local messages = world.env.DEFAULT_CHAT_FRAME.messages
  return messages[#messages]
end

--- Find the first widget whose text contains a substring.
-- @param world table: Mock world.
-- @param part string: Substring.
-- @return table or nil: Matching widget.
function test_helper.find_text(world, part)
  for _, widget in ipairs(world.widgets) do
    if widget.text and widget.text:find(part, 1, true) then
      return widget
    end
  end
  return nil
end

--- Find the first widget of a type.
-- @param world table: Mock world.
-- @param kind string: Widget type.
-- @return table or nil: Matching widget.
function test_helper.find_kind(world, kind)
  for _, widget in ipairs(world.widgets) do
    if widget.kind == kind then
      return widget
    end
  end
  return nil
end

--- List globals the addon created beyond the allowed ones.
-- @param world table: Mock world.
-- @return table: Unexpected global names.
function test_helper.leaked_globals(world)
  local leaked = {}
  for name in pairs(world.env) do
    if not world.known_globals[name] then
      leaked[#leaked + 1] = name
    end
  end
  return leaked
end

return test_helper
