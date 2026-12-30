local _, ns = ...

local merchant_open = false
local pending = {}
local exchange

--- Hold a vendor action until the bag count moves in the expected direction.
-- @param id number: Item ID.
-- @param change number: Signed unit count.
-- @param total number: Price for all units in copper.
local function expect_change(id, change, total)
  if not merchant_open or not id or change == 0 or total <= 0 then
    return
  end
  local count = C_Item.GetItemCount(id)
  local now = time()
  for _, entry in ipairs(pending) do
    if entry.id == id and entry.expires >= now then
      count = entry.before + entry.change
    end
  end
  pending[#pending + 1] = { id = id, before = count, change = change, total = total, expires = now + 5 }
end

--- Record vendor transactions confirmed by inventory and discard expired requests.
local function check_bags()
  local active = {}
  local settled = {}
  for _, entry in ipairs(pending) do
    if entry.expires >= time() then
      active[#active + 1] = entry
      local delta = C_Item.GetItemCount(entry.id) - entry.before
      local change = entry.change
      if (change > 0 and delta >= change) or (change < 0 and delta <= change) then
        settled[entry.id] = #active
      end
    end
  end
  pending = {}
  for i, entry in ipairs(active) do
    -- Each baseline includes earlier requests for the item, so a settled request settles those too.
    if i <= (settled[entry.id] or 0) then
      ns.RecordTrade({
        kind = entry.change > 0 and "buy" or "sale",
        channel = "Vendor",
        itemId = entry.id,
        qty = math.abs(entry.change),
        total = entry.total,
      })
    else
      pending[#pending + 1] = entry
    end
  end
end

--- Read the gold cost of a vendor purchase, excluding currency and barter offers.
-- @param index number: Merchant slot.
-- @param qty number or nil: Units requested.
local function buy(index, qty)
  local info = C_MerchantFrame.GetItemInfo(index)
  local link = GetMerchantItemLink(index)
  if not link or not info or info.hasExtendedCost or not info.price or not info.stackCount or info.stackCount <= 0 then
    return
  end
  qty = qty or info.stackCount
  expect_change(C_Item.GetItemInfoInstant(link), qty, math.floor(info.price * qty / info.stackCount + 0.5))
end

--- Read the exact cost of a vendor buyback.
-- @param index number: Buyback slot.
local function buyback(index)
  local link = GetBuybackItemLink(index)
  local _, _, price, qty = GetBuybackItemInfo(index)
  if link and price and qty then
    expect_change(C_Item.GetItemInfoInstant(link), qty, price)
  end
end

--- Stage a stack sold from the player's bags.
-- @param bag number: Bag index.
-- @param slot number: Slot in the bag.
-- @param on_self boolean: Whether the item is being used on the player.
local function sell(bag, slot, on_self)
  if not merchant_open or on_self then
    return
  end
  local item = C_Container.GetContainerItemInfo(bag, slot)
  if item and item.hyperlink then
    local price = select(11, C_Item.GetItemInfo(item.hyperlink))
    if price then
      expect_change(item.itemID, -item.stackCount, price * item.stackCount)
    end
  end
end

--- Observe merchant calls after the game has loaded.
function ns.HookMerchant()
  hooksecurefunc("BuyMerchantItem", buy)
  hooksecurefunc("BuybackItem", buyback)
  hooksecurefunc(C_Container, "UseContainerItem", sell)
end

--- Start tracking merchant transactions.
local function open_merchant()
  merchant_open = true
end

--- Record visible bag changes and stop accepting requests, leaving those in flight to settle or expire.
local function close_merchant()
  check_bags()
  merchant_open = false
end

--- Clear the offer before a new trade.
local function reset_trade()
  exchange = nil
end

--- Capture only a single item type exchanged for gold with no enchant or barter.
-- @param player number: Player acceptance flag.
-- @param target number: Other player's acceptance flag.
local function accept(player, target)
  exchange = nil
  if (player ~= 1 and target ~= 1) or GetTradePlayerItemLink(7) or GetTradeTargetItemLink(7) then
    return
  end
  local paid = tonumber(GetPlayerTradeMoney()) or 0
  local received = tonumber(GetTargetTradeMoney()) or 0
  if (paid > 0) == (received > 0) then
    return
  end
  local buying = paid > 0
  local read_item = buying and GetTradeTargetItemInfo or GetTradePlayerItemInfo
  local read_link = buying and GetTradeTargetItemLink or GetTradePlayerItemLink
  local other_item = buying and GetTradePlayerItemInfo or GetTradeTargetItemInfo
  local id
  local qty = 0
  for slot = 1, 6 do
    if other_item(slot) then
      return
    end
    local name, _, count = read_item(slot)
    if name then
      local link = read_link(slot)
      local item_id = link and C_Item.GetItemInfoInstant(link)
      if not item_id or not count or count <= 0 or (id and id ~= item_id) then
        return
      end
      id = item_id
      qty = qty + count
    end
  end
  if id then
    exchange = { kind = buying and "buy" or "sale", channel = "Trade", itemId = id, qty = qty, total = paid + received }
  end
end

--- Commit a trade only when the server confirms completion.
-- @param message number: UI information code.
local function complete(message)
  if exchange and message == LE_GAME_ERR_TRADE_COMPLETE then
    ns.RecordTrade(exchange)
    exchange = nil
  end
end

ns.PersonalEvents.MERCHANT_SHOW = open_merchant
ns.PersonalEvents.MERCHANT_CLOSED = close_merchant
ns.PersonalEvents.BAG_UPDATE_DELAYED = check_bags
ns.PersonalEvents.TRADE_SHOW = reset_trade
ns.PersonalEvents.TRADE_ACCEPT_UPDATE = accept
ns.PersonalEvents.UI_INFO_MESSAGE = complete
