local _, ns = ...

local MAX_DEPTH_TIERS = 25
local MARKET_SUPPLY_FRACTION = 0.15
local MAX_HISTORY_POINTS = 400
local TRIM_HISTORY_TARGET = 300
local BASE36_DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"

--- Encode a non-negative whole number in base 36.
-- @param value number: Whole number to encode.
-- @return string: Base-36 token.
function ns.EncodeBase36(value)
  if value == 0 then
    return "0"
  end

  local out = ""
  while value > 0 do
    local digit = value % 36
    out = BASE36_DIGITS:sub(digit + 1, digit + 1) .. out
    value = (value - digit) / 36
  end
  return out
end

--- Join three whole numbers as one base-36 history point.
-- @param stamp number: Unix timestamp for the first point, or seconds since the previous point.
-- @param market_copper number: Market price in copper.
-- @param total_qty number: Total listed units.
-- @return string: Comma-separated history point.
local function format_history_point(stamp, market_copper, total_qty)
  return ns.EncodeBase36(stamp) .. "," .. ns.EncodeBase36(market_copper) .. "," .. ns.EncodeBase36(total_qty)
end

--- Drop the oldest points of a packed history and re-anchor the first kept timestamp.
-- @param history string: Packed history string.
-- @param drop_points number: Number of leading points to drop.
-- @return string: Trimmed history string.
local function trim_history(history, drop_points)
  local timestamp = 0
  local pos = 1
  for _ = 1, drop_points do
    local delta, next_pos = history:match("^([^,]+),[^,]+,[^,]+,()", pos)
    timestamp = timestamp + tonumber(delta, 36)
    pos = next_pos
  end

  local delta, rest = history:match("^([^,]+)(,.*)$", pos)
  return ns.EncodeBase36(timestamp + tonumber(delta, 36)) .. rest
end

--- Append one price and quantity observation to an item's packed history.
-- @param item table: Saved item record, updated in place.
-- @param now number: Unix timestamp in seconds.
-- @param market_copper number: Market price in copper.
-- @param total_qty number: Total listed units.
function ns.AppendHistory(item, now, market_copper, total_qty)
  if not item.h or now < item.ht then
    item.h = format_history_point(now, market_copper, total_qty)
    item.ht = now
    item.hc = 1
    return
  end

  item.h = item.h .. "," .. format_history_point(now - item.ht, market_copper, total_qty)
  item.ht = now
  item.hc = item.hc + 1

  if item.hc > MAX_HISTORY_POINTS then
    item.h = trim_history(item.h, item.hc - TRIM_HISTORY_TARGET)
    item.hc = TRIM_HISTORY_TARGET
  end
end

--- Compute prices and depth tiers from a per-item price map.
-- @param tiers table: Map from unit copper price to quantity.
-- @param total_qty number: Total units across all tiers.
-- @return number: Lowest unit price in copper.
-- @return number: Weighted average copper price of the cheapest 15 percent of supply.
-- @return table: Flat price and quantity array of up to 25 tiers.
function ns.SummarizeTiers(tiers, total_qty)
  local prices = {}
  for price in pairs(tiers) do
    prices[#prices + 1] = price
  end
  table.sort(prices)

  local target_qty = math.max(1, math.ceil(total_qty * MARKET_SUPPLY_FRACTION))
  local taken = 0
  local weighted_sum = 0
  local depth = {}

  for i = 1, #prices do
    local price = prices[i]
    local tier_qty = tiers[price]
    if i <= MAX_DEPTH_TIERS then
      depth[#depth + 1] = price
      depth[#depth + 1] = tier_qty
    end
    if taken < target_qty then
      local slice = math.min(tier_qty, target_qty - taken)
      weighted_sum = weighted_sum + price * slice
      taken = taken + slice
    end
  end

  return prices[1], math.floor(weighted_sum / taken + 0.5), depth
end

--- Format seconds as a compact duration.
-- @param seconds number: Duration in seconds.
-- @return string: Label such as "45s", "3m 05s", or "12m".
function ns.FormatDuration(seconds)
  seconds = math.max(0, math.floor(seconds))
  if seconds < 60 then
    return string.format("%ds", seconds)
  end
  local mins = math.floor(seconds / 60)
  local secs = seconds % 60
  if mins < 10 and secs > 0 then
    return string.format("%dm %02ds", mins, secs)
  end
  return string.format("%dm", mins)
end
