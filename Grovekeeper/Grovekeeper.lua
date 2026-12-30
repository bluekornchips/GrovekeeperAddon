local _, ns = ...

-- Other addons add their Auction House tabs on the same event, so attach after them.
local ATTACH_DELAY_SECONDS = 0.2

local event_frame = CreateFrame("Frame")

--- Create GrovekeeperDB when Grovekeeper loads without one.
-- @param addon_name string: Name of the loaded addon.
local function on_addon_loaded(addon_name)
  if addon_name == "Grovekeeper" then
    if not GrovekeeperDB then
      ns.ResetDB()
    end
    event_frame:UnregisterEvent("ADDON_LOADED")
  end
end

--- Start listening for scans and attach the tab when the Auction House opens.
local function on_show()
  ns.Scan.market = ns.ResolveMarketKey()
  event_frame:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE")
  for event in pairs(ns.ShoppingEvents) do
    event_frame:RegisterEvent(event)
  end
  C_Timer.After(ATTACH_DELAY_SECONDS, ns.AttachTab)
end

--- Stop listening for scans and close the panel when the Auction House closes.
local function on_closed()
  event_frame:UnregisterEvent("REPLICATE_ITEM_LIST_UPDATE")
  for event in pairs(ns.ShoppingEvents) do
    event_frame:UnregisterEvent(event)
  end
  ns.StopShopping()
  ns.CloseMarket()
  ns.HidePanel()
end

local handlers = {
  ADDON_LOADED = on_addon_loaded,
  AUCTION_HOUSE_SHOW = on_show,
  AUCTION_HOUSE_CLOSED = on_closed,
  REPLICATE_ITEM_LIST_UPDATE = ns.CaptureReplicateList,
}

for event, handler in pairs(ns.ShoppingEvents) do
  handlers[event] = handler
end

for event, handler in pairs(ns.PersonalEvents) do
  handlers[event] = handler
  event_frame:RegisterEvent(event)
end

--- Dispatch a registered game event to its handler.
-- @param _ table: Event frame.
-- @param event string: Event name.
-- @param ... any: Event arguments.
local function on_event(_, event, ...)
  handlers[event](...)
end

event_frame:RegisterEvent("ADDON_LOADED")
event_frame:RegisterEvent("AUCTION_HOUSE_SHOW")
event_frame:RegisterEvent("AUCTION_HOUSE_CLOSED")
event_frame:SetScript("OnEvent", on_event)

--- Handle the /grovekeeper scan, clear, and status commands.
-- @param msg string: Text after /grovekeeper.
local function handle_slash(msg)
  local cmd = msg:lower():match("^%s*(%S*)")
  if cmd == "scan" then
    ns.StartScan()
  elseif cmd == "clear" then
    ns.ClearData()
  else
    local left = ns.CooldownLeft()
    local status = left > 0 and "cooldown " .. ns.FormatDuration(left) or "ready"
    ns.Print(string.format(
      "%s | Status: %s | Last sync: %s | Commands: /grovekeeper scan, /grovekeeper clear",
      ns.AddonTitle(),
      status,
      ns.LastSyncLabel()
    ))
  end
end

SLASH_GROVEKEEPER1 = "/grovekeeper"
SlashCmdList.GROVEKEEPER = handle_slash
