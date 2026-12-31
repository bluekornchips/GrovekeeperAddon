local _, ns = ...

local HISTORY_ROW_HEIGHT = 16
local HISTORY_VIEW_ROWS = 5
local TAB_GAP = 3

local INSET_BACKDROP = {
  bgFile = "Interface\\Buttons\\WHITE8X8",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true,
  tileSize = 16,
  edgeSize = 12,
  insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local BUSY_LABELS = {
  waiting = "Waiting",
  reading = "Scanning",
  saving = "Saving",
}

local PROGRESS_LABELS = {
  reading = "Reading auctions",
  saving = "Saving items",
}

local PROGRESS_COLORS = {
  waiting = { 1, 0.82, 0 },
  reading = { 0.3, 0.6, 1 },
  saving = { 0.2, 0.8, 0.3 },
  cooldown = { 1, 0.5, 0.2 },
  ready = { 0.35, 0.7, 0.4 },
}

local OUTCOME_COLORS = {
  completed = { 0.4, 0.9, 0.4 },
  failed = { 1, 0.35, 0.3 },
  timeout = { 1, 0.7, 0.25 },
  cancelled = { 0.7, 0.7, 0.7 },
}

local ui = nil
local history_offset = 0
local ticker_elapsed = 0

--- Addon name with the version from the TOC.
-- @return string: Title such as "Grovekeeper v1.0.0".
function ns.AddonTitle()
  return "Grovekeeper v" .. C_AddOns.GetAddOnMetadata("Grovekeeper", "Version")
end

--- Show the scrolled-up hint while the log is away from the bottom.
local function update_log_hint()
  ui.log_hint:SetShown(not ui.log:AtBottom())
end

--- Print a message to chat and the scan log.
-- @param message string: Message text.
function ns.Print(message)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100Grovekeeper|r: " .. message)
  local line = ns.AppendLog(message)
  if ui then
    ui.log:AddMessage(line)
    update_log_hint()
  end
end

--- Erase the stored and visible scan log.
function ns.ClearLog()
  GrovekeeperDB.scanLog = {}
  if ui then
    ui.log:Clear()
    update_log_hint()
  end
end

--- Work out the scan progress shown on the bar and in the tooltip.
-- @return string: Progress text.
-- @return number: Fill fraction from 0 to 1.
-- @return table: Red, green, and blue fill color.
local function scan_progress()
  local scan = ns.Scan
  if scan.state == "waiting" then
    local waited = math.min(time() - scan.requested, ns.WaitSeconds)
    local text = string.format("Waiting for Auction House: %ds / %ds", waited, ns.WaitSeconds)
    return text, waited / ns.WaitSeconds, PROGRESS_COLORS.waiting
  end

  if scan.state ~= "idle" then
    local fraction = scan.total > 0 and scan.index / scan.total or 0
    local text = string.format(
      "%s: %d / %d %d%%",
      PROGRESS_LABELS[scan.state],
      scan.index,
      scan.total,
      math.floor(fraction * 100)
    )
    return text, fraction, PROGRESS_COLORS[scan.state]
  end

  local left = ns.CooldownLeft()
  if left > 0 then
    local fraction = 1 - left / ns.CooldownSeconds
    local text = string.format("Cooldown: %s remaining %d%%", ns.FormatDuration(left), math.floor(fraction * 100))
    return text, fraction, PROGRESS_COLORS.cooldown
  end

  return "Ready to sync Auction House", 1, PROGRESS_COLORS.ready
end

--- Format one scan history entry.
-- @param entry table: Scan history record.
-- @return string: Display line.
local function format_history_entry(entry)
  return string.format(
    "%s  %s  %d items  %d auctions  %.1fs  %s",
    date("%H:%M:%S", entry.time),
    entry.market,
    entry.items,
    entry.auctions,
    entry.duration,
    entry.outcome
  )
end

--- Redraw the visible window of the scan history.
local function refresh_history()
  local history = GrovekeeperDB.scanHistory
  local count = #history
  history_offset = math.max(0, math.min(history_offset, count - HISTORY_VIEW_ROWS))

  ui.history_empty:SetShown(count == 0)
  if count == 0 then
    ui.history_header:SetText("Scan History")
  else
    local last = math.min(count, history_offset + HISTORY_VIEW_ROWS)
    ui.history_header:SetText(string.format("Scan History  %d-%d of %d", history_offset + 1, last, count))
  end

  for i = 1, HISTORY_VIEW_ROWS do
    local row = ui.history_rows[i]
    local entry = history[history_offset + i]
    row:SetShown(entry ~= nil)
    if entry then
      row:SetText(format_history_entry(entry))
      row:SetTextColor(unpack(OUTCOME_COLORS[entry.outcome]))
    end
  end
end

--- Refresh every panel widget from the scan and saved state.
function ns.UpdateUI()
  if not ui then
    return
  end

  local scan = ns.Scan
  local left = ns.CooldownLeft()
  local market = scan.market or "None"
  local realm = GrovekeeperDB.realms[market]

  local label = BUSY_LABELS[scan.state] or (left > 0 and "Cooldown " .. ns.FormatDuration(left) or "Sync AH")
  ui.sync_button:SetText(label)
  ui.sync_button:SetEnabled(label == "Sync AH")

  ui.summary:SetText(string.format(
    "%s  |  Last sync %s  |  %d items  %d auctions",
    market,
    ns.LastSyncLabel(),
    realm and realm.lastItems or 0,
    realm and realm.lastAuctions or 0
  ))

  local text, fraction, color = scan_progress()
  ui.progress_bar:SetValue(fraction)
  ui.progress_bar:SetStatusBarColor(unpack(color))
  ui.progress_text:SetText(text)

  ui.state_line:SetText(string.format(
    "Market: %s    Saved markets: %d    Next scan: %s",
    market,
    ns.CountMarkets(),
    left > 0 and "in " .. ns.FormatDuration(left) or "Ready"
  ))

  refresh_history()
  ns.UpdateShoppingUI()
end

--- Show the status tooltip for the sync button.
-- @param button table: Hovered button.
local function show_button_tooltip(button)
  local text, _, color = scan_progress()
  GameTooltip:SetOwner(button, "ANCHOR_BOTTOMLEFT")
  GameTooltip:AddLine(ns.AddonTitle())
  GameTooltip:AddLine("Saves Auction House prices on your computer for the Grovekeeper viewer.", 1, 1, 1, true)
  GameTooltip:AddLine(text, color[1], color[2], color[3], true)
  GameTooltip:AddLine("Last sync: " .. ns.LastSyncLabel(), 0.8, 0.8, 0.8)
  GameTooltip:Show()
end

--- Hide GameTooltip.
local function hide_tooltip()
  GameTooltip:Hide()
end

--- Make a dark frame with a border.
-- @param parent table: Parent frame.
-- @return table: Frame with the shared backdrop.
local function create_inset(parent)
  local inset = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  inset:SetBackdrop(INSET_BACKDROP)
  inset:SetBackdropColor(0.05, 0.05, 0.06, 1)
  inset:SetBackdropBorderColor(0.55, 0.55, 0.58, 1)
  return inset
end

--- Stack a fixed-height inset under another section.
-- @param above table: Section to stack under.
-- @param height number: Section height in pixels.
-- @return table: Stacked inset frame.
local function stack_inset(above, height)
  local inset = create_inset(ui.panel)
  inset:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -4)
  inset:SetPoint("TOPRIGHT", above, "BOTTOMRIGHT", 0, -4)
  inset:SetHeight(height)
  return inset
end

--- Add a left-aligned label near the top of a section.
-- @param parent table: Parent section.
-- @param offset_y number: Distance from the top edge in pixels.
-- @return table: Font string.
local function create_label(parent, offset_y)
  local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  label:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, -offset_y)
  label:SetPoint("RIGHT", parent, "RIGHT", -8, 0)
  label:SetJustifyH("LEFT")
  return label
end

--- Create a labeled panel button.
-- @param parent table: Parent section.
-- @param label string: Button text.
-- @param width number: Width in pixels.
-- @param height number: Height in pixels.
-- @param on_click function: Click handler.
-- @return table: Button frame.
local function create_button(parent, label, width, height, on_click)
  local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  button:SetSize(width, height)
  button:SetText(label)
  button:SetScript("OnClick", on_click)
  return button
end

ns.CreateInset = create_inset
ns.CreateLabel = create_label
ns.CreateButton = create_button
ns.HideTooltip = hide_tooltip

--- Switch the panel between the scan and shopping views.
-- @param shopping boolean: True to show the shopping view.
local function show_view(shopping)
  for _, section in ipairs(ui.scan_sections) do
    section:SetShown(not shopping)
  end
  ui.shopping_view:SetShown(shopping)
  ui.scan_view_button:SetEnabled(shopping)
  ui.shopping_view_button:SetEnabled(not shopping)
  ns.UpdateShoppingUI()
end

--- Show the scan view.
local function show_scan_view()
  ns.CancelPurchase()
  show_view(false)
end

--- Open the shopping view.
local function show_shopping_view()
  show_view(true)
end

--- Build the header with the title, view buttons, sync button, and summary.
-- @return table: Header section.
local function build_header()
  local header = create_inset(ui.panel)
  header:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", 6, -6)
  header:SetPoint("TOPRIGHT", ui.panel, "TOPRIGHT", -6, -6)
  header:SetHeight(52)

  local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", header, "TOPLEFT", 8, -6)
  title:SetText(ns.AddonTitle())

  ui.shopping_view_button = create_button(header, "Shopping", 90, 18, show_shopping_view)
  ui.shopping_view_button:SetPoint("TOPRIGHT", header, "TOPRIGHT", -8, -4)
  ui.scan_view_button = create_button(header, "Scan", 70, 18, show_scan_view)
  ui.scan_view_button:SetPoint("RIGHT", ui.shopping_view_button, "LEFT", -4, 0)

  ui.sync_button = create_button(header, "Sync AH", 120, 22, ns.StartScan)
  ui.sync_button:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 8, 6)
  ui.sync_button:SetMotionScriptsWhileDisabled(true)
  ui.sync_button:SetScript("OnEnter", show_button_tooltip)
  ui.sync_button:SetScript("OnLeave", hide_tooltip)

  ui.summary = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ui.summary:SetPoint("LEFT", ui.sync_button, "RIGHT", 10, 0)
  ui.summary:SetPoint("RIGHT", header, "RIGHT", -8, 0)
  ui.summary:SetJustifyH("LEFT")
  return header
end

--- Set up the progress bar and the status card.
-- @param header table: Header section.
-- @return table: Status card section.
local function build_status(header)
  local track = stack_inset(header, 22)
  ui.scan_sections = { track }
  ui.progress_bar = CreateFrame("StatusBar", nil, track)
  ui.progress_bar:SetPoint("TOPLEFT", track, "TOPLEFT", 4, -4)
  ui.progress_bar:SetPoint("BOTTOMRIGHT", track, "BOTTOMRIGHT", -4, 4)
  ui.progress_bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  ui.progress_bar:SetMinMaxValues(0, 1)

  ui.progress_text = ui.progress_bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ui.progress_text:SetPoint("CENTER", ui.progress_bar, "CENTER", 0, 0)

  local card = stack_inset(track, 46)
  ui.state_line = create_label(card, 8)
  create_label(card, 24):SetText("Chat commands: /grovekeeper, /grovekeeper scan, /grovekeeper clear")
  return card
end

--- Scroll the scan history by one row per wheel step.
-- @param _ table: History section.
-- @param delta number: Wheel direction.
local function scroll_history(_, delta)
  history_offset = history_offset - delta
  refresh_history()
end

--- Build the scan history list.
-- @param card table: Status card section.
-- @return table: History section.
local function build_history(card)
  local box = stack_inset(card, 114)
  ui.history_header = create_label(box, 6)
  ui.history_empty = create_label(box, 26)
  ui.history_empty:SetText("No scans recorded yet.")

  ui.history_rows = {}
  for i = 1, HISTORY_VIEW_ROWS do
    ui.history_rows[i] = create_label(box, 24 + (i - 1) * HISTORY_ROW_HEIGHT)
  end

  box:EnableMouseWheel(true)
  box:SetScript("OnMouseWheel", scroll_history)
  return box
end

--- Scroll the scan log with the mouse wheel.
-- @param log table: Log frame.
-- @param delta number: Wheel direction.
local function scroll_log(log, delta)
  if delta > 0 then
    log:ScrollUp()
  else
    log:ScrollDown()
  end
  update_log_hint()
end

--- Jump to the newest scan log line.
local function scroll_log_to_bottom()
  ui.log:ScrollToBottom()
  update_log_hint()
end

--- Build the scan log and restore its stored lines.
-- @param history table: History section.
-- @return table: Log section.
local function build_log(history)
  local box = create_inset(ui.panel)
  box:SetPoint("TOPLEFT", history, "BOTTOMLEFT", 0, -4)
  box:SetPoint("BOTTOMRIGHT", ui.panel, "BOTTOMRIGHT", -6, 6)

  local title = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  title:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -6)
  title:SetText("Scan Log")

  ui.log_hint = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ui.log_hint:SetPoint("LEFT", title, "RIGHT", 8, 0)
  ui.log_hint:SetText("Scrolled up")
  ui.log_hint:Hide()

  local clear_button = create_button(box, "Clear Log", 72, 18, ns.ClearLog)
  clear_button:SetPoint("TOPRIGHT", box, "TOPRIGHT", -6, -4)
  local bottom_button = create_button(box, "Bottom", 60, 18, scroll_log_to_bottom)
  bottom_button:SetPoint("RIGHT", clear_button, "LEFT", -4, 0)

  ui.log = CreateFrame("ScrollingMessageFrame", nil, box)
  ui.log:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -24)
  ui.log:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 8)
  ui.log:SetFontObject(GameFontHighlightSmall)
  ui.log:SetFading(false)
  ui.log:SetJustifyH("LEFT")
  ui.log:SetMaxLines(ns.MaxLogLines)
  ui.log:EnableMouseWheel(true)
  ui.log:SetScript("OnMouseWheel", scroll_log)

  for _, line in ipairs(GrovekeeperDB.scanLog) do
    ui.log:AddMessage(line)
  end
  return box
end

--- Refresh the countdown once per second while the panel is visible.
-- @param _ table: Panel frame.
-- @param elapsed number: Seconds since the last frame.
local function tick(_, elapsed)
  ticker_elapsed = ticker_elapsed + elapsed
  if ticker_elapsed >= 1 then
    ticker_elapsed = 0
    ns.UpdateUI()
  end
end

--- Hide the overlay panel and deselect its tab.
function ns.HidePanel()
  if ui then
    ns.CancelPurchase()
    ui.panel:Hide()
    PanelTemplates_DeselectTab(ui.tab)
  end
end

--- Cover the Auction House content with the panel and select its tab.
local function show_panel()
  -- An empty display mode hides the Blizzard content, and any later Blizzard tab click restores it.
  AuctionHouseFrame:SetDisplayMode({})

  for _, tab in ipairs(AuctionHouseFrame.Tabs) do
    PanelTemplates_DeselectTab(tab)
  end

  PanelTemplates_SelectTab(ui.tab)
  ns.UpdateUI()
  ui.panel:Show()
end

--- Find the rightmost tab other addons placed along the bottom of the Auction House.
-- @param node table: Frame to search.
-- @param depth number: Remaining child levels.
-- @param best table: Rightmost tab found so far.
-- @return table: Rightmost tab.
local function rightmost_tab(node, depth, best)
  for _, child in ipairs({ node:GetChildren() }) do
    if child ~= ui.tab_root and child ~= ui.panel and child:IsShown() then
      local bottom = child:GetBottom()
      if child:IsObjectType("Button") and bottom and bottom < AuctionHouseFrame:GetBottom()
        and child:GetRight() > best:GetRight() then
        best = child
      end
      if depth > 0 then
        best = rightmost_tab(child, depth - 1, best)
      end
    end
  end
  return best
end

--- Create the overlay panel and its tab on AuctionHouseFrame.
local function build_ui()
  ui = {}
  ui.panel = create_inset(AuctionHouseFrame)
  ui.panel:Hide()
  -- Favorite buttons in the browse list draw in HIGH strata, above any MEDIUM frame level.
  ui.panel:SetFrameStrata("HIGH")
  ui.panel:SetFrameLevel(500)
  ui.panel:EnableMouse(true)
  ui.panel:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPLEFT", 4, -26)
  ui.panel:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "BOTTOMRIGHT", -4, 28)
  ui.panel:SetScript("OnUpdate", tick)

  local header = build_header()
  local card = build_status(header)
  local history = build_history(card)
  ui.scan_sections[2] = card
  ui.scan_sections[3] = history
  ui.scan_sections[4] = build_log(history)

  ui.shopping_view = ns.BuildShoppingUI(ui.panel, header)
  show_view(false)

  -- The tab template appends itself to its parent's Tabs array, so keep it off AuctionHouseFrame.Tabs.
  ui.tab_root = CreateFrame("Frame", nil, AuctionHouseFrame)
  ui.tab_root:SetSize(1, 1)
  ui.tab = CreateFrame("Button", nil, ui.tab_root, "AuctionHouseFrameTabTemplate")
  ui.tab:SetText("Grovekeeper")
  PanelTemplates_TabResize(ui.tab, 20, nil, 70)
  ui.tab:SetPoint("TOPLEFT", ui.tab_root, "TOPLEFT", 0, 0)
  ui.tab:SetScript("OnClick", show_panel)
  PanelTemplates_DeselectTab(ui.tab)

  hooksecurefunc(AuctionHouseFrame, "SetDisplayMode", ns.HidePanel)
end

--- Attach the Grovekeeper tab after the last Auction House tab.
function ns.AttachTab()
  if not (ns.Scan.market and AuctionHouseFrame and AuctionHouseFrame:IsShown()) then
    return
  end
  if not ui then
    build_ui()
  end

  local tabs = AuctionHouseFrame.Tabs
  local last = rightmost_tab(AuctionHouseFrame, 1, tabs[#tabs])
  ui.tab_root:ClearAllPoints()
  ui.tab_root:SetPoint("TOPLEFT", last, "TOPRIGHT", TAB_GAP, 0)
end
