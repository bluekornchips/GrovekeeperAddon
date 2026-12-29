local _, ns = ...

local RETRY_SECONDS = 0.2
local TIMEOUT_SECONDS = 8
local LOCK_SECONDS = 1
local MAX_SEARCHES_PER_MINUTE = 100

-- The default order puts the cheapest listings first.
local DEFAULT_SORT = {}

local shop = {
  live = {},
  queue = {},
  search = nil,
  order = nil,
  message = "",
}
ns.Shopping = shop

local timer = nil
local search_times = {}

--- Look up an item's name, falling back to the last scan.
-- @param item_id number: Item ID.
-- @return string: Item name, or a numbered placeholder while it loads.
function ns.ItemName(item_id)
  local name = C_Item.GetItemNameByID(item_id)
  if name then
    return name
  end

  local realm = ns.Scan.market and GrovekeeperDB.realms[ns.Scan.market]
  local record = realm and realm.items[item_id]
  if record and record.n then
    return record.n
  end

  C_Item.RequestLoadItemDataByID(item_id)
  return "Item #" .. item_id
end

--- Swap the pending timer for a new one.
-- @param seconds number: Delay in seconds.
-- @param callback function or nil: Function to run, or nil to only cancel.
local function schedule(seconds, callback)
  if timer then
    timer:Cancel()
    timer = nil
  end
  if callback then
    timer = C_Timer.NewTimer(seconds, callback)
  end
end

--- Set the status line and redraw the shopping view.
-- @param message string: Status text.
local function report(message)
  shop.message = message
  ns.UpdateShoppingUI()
end

--- Parse one item entry of an import string.
-- @param entry string: Text of the form itemId:qty:unitCopper.
-- @return table or nil: Item record, or nil if the entry is invalid.
local function parse_item(entry)
  local id, qty, estimate = entry:match("^(%d+):(%d+):(%d*)$")
  id = tonumber(id)
  qty = tonumber(qty)
  if not id or id < 1 or qty < 1 then
    return nil
  end
  return { id = id, qty = qty, estimate = tonumber(estimate) }
end

--- Parse shopping list text copied from the viewer.
-- @param text string: Import text.
-- @return table or nil: List with name and items.
-- @return string or nil: Reason the text was rejected.
local function parse_list(text)
  local name, rest = text:match("^%s*GK1%^([^%^|\r\n]+)%^(%S+)%s*$")
  if not name then
    return nil, "That doesn't look like a Grovekeeper list. Click 'Copy for addon' in the viewer."
  end

  local items = {}
  local seen = {}
  for entry in (rest .. "^"):gmatch("([^%^]*)%^") do
    local item = parse_item(entry)
    if not item then
      return nil, string.format("Couldn't read item %d in that list. Try copying it again.", #items + 1)
    end
    if seen[item.id] then
      return nil, string.format("Item ID %d is in that list twice.", item.id)
    end
    seen[item.id] = true
    items[#items + 1] = item
  end

  return { name = name, items = items }
end

--- Drop any search and order, releasing an open commodity quote.
local function reset()
  schedule(0)
  if shop.order and not shop.order.auction_id then
    C_AuctionHouse.CancelCommoditiesPurchase()
  end
  shop.live = {}
  shop.queue = {}
  shop.search = nil
  shop.order = nil
end

--- Save a pasted shopping list over the current one.
-- @param text string: Import text.
-- @return boolean: True when the list was saved.
function ns.ImportShoppingList(text)
  local list, problem = parse_list(text)
  if not list then
    report(problem)
    return false
  end

  reset()
  GrovekeeperDB.shoppingList = list
  report(string.format("Imported %s with %d items.", list.name, #list.items))
  return true
end

--- Stop all shopping activity and forget live prices.
function ns.StopShopping()
  if shop.order and shop.order.state == "buying" then
    ns.Print("A purchase was still going through. Check your mail before buying again.")
  end
  reset()
  report("")
end

--- Price the cheapest commodity units for an item, skipping owned units.
-- @param item table: List item.
-- @return table: Live offer with available, qty, and total.
local function read_commodities(item)
  local offer = { available = 0, qty = 0, total = 0 }

  for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(item.id) do
    local result = C_AuctionHouse.GetCommoditySearchResultInfo(item.id, i)
    local free = result.quantity - result.numOwnerItems
    local take = math.min(free, item.qty - offer.qty)
    offer.available = offer.available + free
    offer.qty = offer.qty + take
    offer.total = offer.total + take * result.unitPrice
  end

  return offer
end

--- Find the cheapest buyout among item auctions, skipping owned auctions.
-- @param key table: Item key of the search results.
-- @return table: Live offer with available, qty, total, auction_id, and link.
local function read_auctions(key)
  local offer = { available = 0, qty = 0, total = 0 }

  for i = 1, C_AuctionHouse.GetNumItemSearchResults(key) do
    local result = C_AuctionHouse.GetItemSearchResultInfo(key, i)
    local buyout = result.buyoutAmount or 0
    if buyout > 0 and not result.containsOwnerItem and not result.containsAccountItem then
      offer.available = offer.available + result.quantity
      if offer.qty == 0 or buyout < offer.total then
        offer.qty = 1
        offer.total = buyout
        offer.auction_id = result.auctionID
        offer.link = result.itemLink
      end
    end
  end

  return offer
end

--- Put a final price on the open order and briefly lock Confirm if it changed.
-- @param total number: Final price in copper.
-- @param changed boolean: True when the offer differs from the one last shown.
local function set_price(total, changed)
  local order = shop.order
  order.total = total
  order.state = changed and "locked" or "ready"

  if changed then
    schedule(LOCK_SECONDS, function()
      order.state = "ready"
      ns.UpdateShoppingUI()
    end)
  else
    schedule(0)
  end

  report(changed and "Price changed! Check the new total before you confirm." or "Click Confirm to buy")
end

local next_search

--- Store the outcome of the active search and move on.
-- @param offer table or nil: Live offer, or nil when the search failed.
local function finish_search(offer)
  local search = shop.search
  schedule(0)
  shop.search = nil
  shop.live[search.item.id] = offer or { failed = true }

  if not search.quote then
    next_search()
  elseif offer and offer.auction_id then
    shop.order = {
      item = search.item,
      qty = 1,
      total = search.quote,
      auction_id = offer.auction_id,
      link = offer.link,
    }
    set_price(offer.total, offer.total ~= search.quote)
  else
    report("No buyouts left for " .. ns.ItemName(search.item.id))
  end
end

--- Give up on the active search, keeping any partial results.
local function search_timeout()
  finish_search(shop.search.partial)
end

--- Count the searches sent in the last minute.
-- @return number: Recent search count.
local function recent_searches()
  local now = time()
  while search_times[1] and now - search_times[1] >= 60 do
    table.remove(search_times, 1)
  end
  return #search_times
end

--- Send the active search once item data and the Auction House are ready.
local function send_search()
  local search = shop.search
  local info = C_AuctionHouse.GetItemKeyInfo(search.key)

  if recent_searches() >= MAX_SEARCHES_PER_MINUTE then
    schedule(1, send_search)
    report("Hit the search limit, waiting a bit")
    return
  end

  if not (info and C_AuctionHouse.IsThrottledMessageSystemReady()) then
    search.waited = search.waited + RETRY_SECONDS
    if search.waited >= TIMEOUT_SECONDS then
      search_timeout()
    else
      schedule(RETRY_SECONDS, send_search)
    end
    return
  end

  search_times[#search_times + 1] = time()
  search.sent = true
  schedule(TIMEOUT_SECONDS, search_timeout)

  if info.isCommodity then
    C_AuctionHouse.SendSearchQuery(search.key, DEFAULT_SORT, true)
  else
    -- A sell search with no item level returns every variant of the item.
    search.key.itemLevel = 0
    C_AuctionHouse.SendSellSearchQuery(search.key, DEFAULT_SORT, true)
  end
end

--- Start searching for the next queued item.
next_search = function()
  local item = table.remove(shop.queue, 1)
  if not item then
    report(shop.done_message)
    return
  end

  shop.search = {
    item = item,
    key = C_AuctionHouse.MakeItemKey(item.id, 0, 0, 0),
    waited = 0,
    quote = shop.quote,
  }
  ns.UpdateShoppingUI()
  send_search()
end

--- Search the given items one at a time.
-- @param items table: List items to search.
-- @param done_message string: Status text shown afterward.
-- @param quote number or nil: Last shown gear price when the search should open a quote.
local function start_search(items, done_message, quote)
  shop.queue = items
  shop.quote = quote
  shop.done_message = done_message
  next_search()
end

--- True if there's no search or order in progress.
-- @return boolean: True when idle.
function ns.ShoppingIdle()
  return shop.search == nil and shop.order == nil
end

--- Fetch live prices for every item still needed.
function ns.CheckPrices()
  if not ns.ShoppingIdle() then
    return
  end
  if ns.Scan.state ~= "idle" then
    report("Wait for the scan to finish first")
    return
  end

  local items = {}
  for _, item in ipairs(GrovekeeperDB.shoppingList.items) do
    if item.qty > 0 then
      items[#items + 1] = item
    end
  end

  shop.live = {}
  shop.message = "Checking prices"
  start_search(items, "Prices updated")
end

--- Close the open order and refresh its item.
-- @param message string: Status text.
local function close_order(message)
  local order = shop.order
  schedule(0)
  shop.order = nil
  shop.live[order.item.id] = nil
  if not order.auction_id then
    C_AuctionHouse.CancelCommoditiesPurchase()
  end

  shop.message = message
  start_search(order.item.qty > 0 and { order.item } or {}, message)
end

--- Close an order whose quote never arrived.
local function quote_timeout()
  close_order("Auction House timed out, try again")
end

--- Close an order whose purchase result is unknown.
local function purchase_timeout()
  close_order("Purchase timed out. Check your mail before buying again.")
end

--- Request a final price for an item. Must run from a click.
-- @param item table: List item.
function ns.BuyItem(item)
  local offer = shop.live[item.id]
  if not (ns.ShoppingIdle() and offer and (offer.qty or 0) > 0) then
    return
  end

  if offer.auction_id then
    shop.message = "Checking latest price"
    start_search({ item }, "", offer.total)
    return
  end

  shop.order = { item = item, qty = offer.qty, total = offer.total, state = "quoting" }
  schedule(TIMEOUT_SECONDS, quote_timeout)
  report("Getting final price")
  C_AuctionHouse.StartCommoditiesPurchase(item.id, offer.qty, math.ceil(offer.total / offer.qty))
end

--- Can the player confirm the open order right now?
-- @return boolean: True when a price is ready and affordable.
function ns.CanConfirm()
  local order = shop.order
  return order ~= nil and order.state == "ready" and order.total <= GetMoney()
end

--- Buy at the confirmed price. Must run from a click.
function ns.ConfirmPurchase()
  if not ns.CanConfirm() then
    return
  end

  local order = shop.order
  if not order.auction_id and C_AuctionHouse.GetQuoteDurationRemaining() == 0 then
    close_order("That quote expired. Click Buy to get a new one.")
    return
  end

  order.state = "buying"
  schedule(TIMEOUT_SECONDS, purchase_timeout)
  report("Buying")

  if order.auction_id then
    C_AuctionHouse.PlaceBid(order.auction_id, order.total)
  else
    C_AuctionHouse.ConfirmCommoditiesPurchase(order.item.id, order.qty)
  end
end

--- Drop an order that has not been confirmed.
function ns.CancelPurchase()
  if shop.search and shop.search.quote then
    shop.search.quote = nil
    shop.done_message = "Purchase cancelled"
  end
  if shop.order and shop.order.state ~= "buying" then
    close_order("Purchase cancelled")
  end
end

--- Find the active search if it's waiting on results for this item.
-- @param item_id number: Item ID from a result event.
-- @return table or nil: Matching search.
local function awaiting(item_id)
  local search = shop.search
  return search and search.sent and search.item.id == item_id and search or nil
end

--- Ask for more results, or finish the search when none are coming.
-- @param search table: Active search.
-- @param offer table: Results read so far.
-- @param has_full function: API that tells whether all results are loaded.
-- @param request function: Paging API that returns true when nothing more is coming.
-- @param target number or table: Item ID or item key.
local function request_more(search, offer, has_full, request, target)
  search.partial = offer
  schedule(TIMEOUT_SECONDS, search_timeout)
  if has_full(target) or request(target) then
    finish_search(offer)
  end
end

--- Read incoming commodity search results.
-- @param item_id number: Item ID.
local function on_commodities(item_id)
  local search = awaiting(item_id)
  if not search then
    return
  end

  local offer = read_commodities(search.item)
  if offer.qty < search.item.qty then
    request_more(
      search,
      offer,
      C_AuctionHouse.HasFullCommoditySearchResults,
      C_AuctionHouse.RequestMoreCommoditySearchResults,
      item_id
    )
  else
    finish_search(offer)
  end
end

--- Read incoming item auction results and keep an open gear quote current.
-- @param key table: Item key.
local function on_auctions(key)
  local search = awaiting(key.itemID)
  if search then
    local offer = read_auctions(key)
    if offer.qty == 0 then
      request_more(
        search,
        offer,
        C_AuctionHouse.HasFullItemSearchResults,
        C_AuctionHouse.RequestMoreItemSearchResults,
        key
      )
    else
      finish_search(offer)
    end
    return
  end

  local order = shop.order
  if order and order.auction_id and order.state ~= "buying" and order.item.id == key.itemID and key.itemSuffix == 0 then
    local offer = read_auctions(key)
    if not offer.auction_id then
      close_order("That auction's gone")
    elseif offer.auction_id ~= order.auction_id or offer.total ~= order.total then
      shop.live[key.itemID] = offer
      order.auction_id = offer.auction_id
      order.link = offer.link
      set_price(offer.total, true)
    end
  end
end

--- Get the open order if it's for commodities.
-- @return table or nil: Commodity order.
local function commodity_order()
  return shop.order and not shop.order.auction_id and shop.order or nil
end

--- Apply a commodity quote from the server.
-- @param _ number: Unit price in copper.
-- @param total number: Total price in copper.
local function on_price(_, total)
  local order = commodity_order()
  if order and order.state ~= "buying" and (order.state == "quoting" or total ~= order.total) then
    set_price(total, total ~= order.total)
  end
end

--- Record a successful purchase.
local function succeed()
  local order = shop.order
  order.item.qty = order.item.qty - order.qty
  local message = string.format("Bought %d %s.", order.qty, ns.ItemName(order.item.id))
  ns.Print(message)
  close_order(message)
end

--- Tell if a confirmed order of this kind is still waiting on its result.
-- @param gear boolean: True for a gear order, false for commodities.
-- @return boolean: True while buying.
local function buying(gear)
  local order = shop.order
  return order ~= nil and order.state == "buying" and (order.auction_id ~= nil) == gear
end

ns.ShoppingEvents = {
  COMMODITY_SEARCH_RESULTS_UPDATED = on_commodities,
  COMMODITY_SEARCH_RESULTS_ADDED = on_commodities,
  ITEM_SEARCH_RESULTS_UPDATED = on_auctions,
  ITEM_SEARCH_RESULTS_ADDED = on_auctions,
  COMMODITY_PRICE_UPDATED = on_price,
  COMMODITY_PRICE_UNAVAILABLE = function()
    if commodity_order() then
      close_order("Not enough left to fill that order")
    end
  end,
  COMMODITY_PURCHASE_SUCCEEDED = function()
    if buying(false) then
      succeed()
    end
  end,
  COMMODITY_PURCHASE_FAILED = function()
    if buying(false) then
      close_order("Purchase failed")
    end
  end,
  AUCTION_HOUSE_PURCHASE_COMPLETED = function(auction_id)
    if buying(true) and auction_id == shop.order.auction_id then
      succeed()
    end
  end,
  AUCTION_HOUSE_SHOW_ERROR = function(code)
    if buying(true) then
      close_order("Purchase failed. " .. AuctionHouseUtil.GetErrorText(code))
    end
  end,
}
