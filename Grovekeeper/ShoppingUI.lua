local _, ns = ...

local ROW_HEIGHT = 23
local VIEW_ROWS = 10
local BUY_WIDTH = 80

-- Right offset and width of each column, measured from the right edge.
local COLUMNS = {
  { key = "needed", title = "Needed", right = 480, width = 60 },
  { key = "available", title = "Available", right = 410, width = 64 },
  { key = "estimate", title = "Estimate", right = 255, width = 150 },
  { key = "live", title = "Live total", right = 100, width = 150 },
}

local shop = ns.Shopping
local ui = nil
local offset = 0

--- Format copper with coin icons.
-- @param copper number: Amount in copper.
-- @return string: Formatted amount.
local function money(copper)
  return C_CurrencyInfo.GetCoinTextureString(copper, 12)
end

--- Compare a live price with the viewer's estimate.
-- @param item table: List item.
-- @param qty number: Units priced.
-- @param total number: Price in copper.
-- @return string: Comparison text.
local function compare(item, qty, total)
  if not item.estimate then
    return "No estimate"
  end
  local estimate = item.estimate * qty
  local diff = total - estimate
  if diff == 0 then
    return "Same as estimate"
  end
  local percent = estimate > 0 and string.format(", %d%%", math.floor(math.abs(diff) / estimate * 100 + 0.5)) or ""
  if diff > 0 then
    return "|cffff6655" .. money(diff) .. percent .. " above estimate|r"
  end
  return "|cff66e666" .. money(-diff) .. percent .. " below estimate|r"
end

--- Fill one row from a list item.
-- @param row table: Row widgets.
-- @param item table: List item.
local function fill_row(row, item)
  local offer = shop.live[item.id]
  local buyable = offer ~= nil and (offer.qty or 0) > 0

  row.item = item
  row.name:SetText(ns.ItemName(item.id))
  row.needed:SetText(item.qty > 0 and tostring(item.qty) or "Done")
  row.available:SetText(offer and offer.available and tostring(offer.available) or "-")

  local units = buyable and offer.qty or item.qty
  row.estimate:SetText(item.estimate and units > 0 and money(item.estimate * units) or "-")

  if offer and offer.failed then
    row.live:SetText("Timed out")
  elseif buyable then
    row.live:SetText(money(offer.total))
  else
    row.live:SetText(offer and "None found" or "-")
  end

  row.buy:SetText(buyable and "Buy " .. offer.qty or "Buy")
  row.buy:SetEnabled(buyable and ns.ShoppingIdle())
end

--- Redraw the confirmation area.
local function refresh_order()
  local order = shop.order
  ui.status:SetText(shop.message)
  ui.order:SetShown(order ~= nil)
  ui.confirm:SetShown(order ~= nil)
  ui.cancel:SetShown(order ~= nil)
  if not order then
    return
  end

  local what = order.link or ns.ItemName(order.item.id)
  ui.order_item:SetText(string.format("Buy %dx %s", order.qty, what))
  if order.state == "quoting" then
    ui.order_price:SetText("Waiting for price")
  else
    ui.order_price:SetText(money(order.total) .. "    " .. compare(order.item, order.qty, order.total))
  end

  if order.state ~= "quoting" and order.total > GetMoney() then
    ui.status:SetText("|cffff6655Not enough gold|r")
  end
  ui.confirm:SetEnabled(ns.CanConfirm())
  ui.cancel:SetEnabled(order.state ~= "buying")
end

--- Redraw the shopping view when it is visible.
function ns.UpdateShoppingUI()
  if not (ui and ui.view:IsShown()) then
    return
  end

  local list = GrovekeeperDB.shoppingList
  local items = list and list.items or {}
  local count = #items
  offset = math.max(0, math.min(offset, count - VIEW_ROWS))

  local idle = ns.ShoppingIdle()
  ui.import:SetEnabled(idle)
  ui.check:SetEnabled(idle and list ~= nil)
  if list then
    ui.title:SetText(string.format("%s  %d-%d of %d", list.name, offset + 1, math.min(count, offset + VIEW_ROWS), count))
  else
    ui.title:SetText("No list imported")
  end

  for i, row in ipairs(ui.rows) do
    local item = items[offset + i]
    row.frame:SetShown(item ~= nil)
    if item then
      fill_row(row, item)
    end
  end

  refresh_order()
end

--- Import the pasted text and check its prices.
local function import()
  ui.input:ClearFocus()
  if ns.ShoppingIdle() and ns.ImportShoppingList(ui.input:GetText()) then
    ui.input:SetText("")
    offset = 0
    ns.CheckPrices()
  end
end

--- Take focus off the paste box.
local function blur()
  ui.input:ClearFocus()
end

--- Scroll the list by one row per wheel step.
-- @param _ table: List section.
-- @param delta number: Wheel direction.
local function scroll(_, delta)
  offset = offset - delta
  ns.UpdateShoppingUI()
end

--- Buy the item on the clicked row.
-- @param button table: Clicked Buy button.
local function buy(button)
  ns.BuyItem(button.row.item)
end

--- Show the tooltip for the item being bought.
-- @param frame table: Hovered frame.
local function show_item_tooltip(frame)
  local order = shop.order
  if not order then
    return
  end
  GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
  if order.link then
    GameTooltip:SetHyperlink(order.link)
  else
    GameTooltip:SetItemByID(order.item.id)
  end
  GameTooltip:Show()
end

--- Lay out the name and column labels for one row.
-- @param parent table: Row frame.
-- @param font string: Font object name.
-- @return table: Labels keyed by column, plus name.
local function create_cells(parent, font)
  local cells = { name = parent:CreateFontString(nil, "OVERLAY", font) }
  cells.name:SetPoint("LEFT", parent, "LEFT", 8, 0)
  cells.name:SetPoint("RIGHT", parent, "RIGHT", -(COLUMNS[1].right + COLUMNS[1].width + 6), 0)
  cells.name:SetJustifyH("LEFT")
  cells.name:SetWordWrap(false)

  for _, column in ipairs(COLUMNS) do
    local cell = parent:CreateFontString(nil, "OVERLAY", font)
    cell:SetPoint("RIGHT", parent, "RIGHT", -column.right, 0)
    cell:SetWidth(column.width)
    cell:SetJustifyH("RIGHT")
    cell:SetWordWrap(false)
    cells[column.key] = cell
  end
  return cells
end

--- Make a full-width strip inside the list.
-- @param box table: List section.
-- @param top number: Distance from the top edge in pixels.
-- @return table: Strip frame.
local function create_strip(box, top)
  local strip = CreateFrame("Frame", nil, box)
  strip:SetPoint("TOPLEFT", box, "TOPLEFT", 0, -top)
  strip:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, -top)
  strip:SetHeight(ROW_HEIGHT)
  return strip
end

--- Build the paste box and action buttons.
-- @return table: Import section.
local function build_import()
  local box = ns.CreateInset(ui.view)
  box:SetPoint("TOPLEFT", ui.view, "TOPLEFT", 0, 0)
  box:SetPoint("TOPRIGHT", ui.view, "TOPRIGHT", 0, 0)
  box:SetHeight(56)
  ns.CreateLabel(box, 8):SetText("Click 'Copy for addon' in the Grovekeeper viewer and paste the list here.")

  ui.check = ns.CreateButton(box, "Check prices", 120, 22, ns.CheckPrices)
  ui.check:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 7)
  ui.import = ns.CreateButton(box, "Import", 80, 22, import)
  ui.import:SetPoint("RIGHT", ui.check, "LEFT", -4, 0)

  ui.input = CreateFrame("EditBox", nil, box, "InputBoxTemplate")
  ui.input:SetHeight(20)
  ui.input:SetPoint("LEFT", box, "BOTTOMLEFT", 14, 18)
  ui.input:SetPoint("RIGHT", ui.import, "LEFT", -8, 0)
  ui.input:SetAutoFocus(false)
  ui.input:SetMaxLetters(0)
  ui.input:SetScript("OnEnterPressed", import)
  ui.input:SetScript("OnEscapePressed", blur)
  return box
end

--- Set up the status line and confirmation area.
-- @return table: Confirmation section.
local function build_order()
  local box = ns.CreateInset(ui.view)
  box:SetPoint("BOTTOMLEFT", ui.view, "BOTTOMLEFT", 0, 0)
  box:SetPoint("BOTTOMRIGHT", ui.view, "BOTTOMRIGHT", 0, 0)
  box:SetHeight(92)
  ui.status = ns.CreateLabel(box, 8)

  ui.order = CreateFrame("Frame", nil, box)
  ui.order:SetPoint("TOPLEFT", box, "TOPLEFT", 0, -24)
  ui.order:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, -24)
  ui.order:SetHeight(34)
  ui.order:EnableMouse(true)
  ui.order:SetScript("OnEnter", show_item_tooltip)
  ui.order:SetScript("OnLeave", ns.HideTooltip)
  ui.order_item = ns.CreateLabel(ui.order, 2)
  ui.order_price = ns.CreateLabel(ui.order, 18)

  -- Confirm sits on the left, away from the Buy buttons, so a double click cannot reach it.
  ui.confirm = ns.CreateButton(box, "Confirm", 100, 22, ns.ConfirmPurchase)
  ui.confirm:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 8, 7)
  ui.cancel = ns.CreateButton(box, "Cancel", 100, 22, ns.CancelPurchase)
  ui.cancel:SetPoint("LEFT", ui.confirm, "RIGHT", 6, 0)
  return box
end

--- Build the hidden shopping view below the panel header.
-- @param panel table: Panel frame.
-- @param header table: Panel header.
-- @return table: Shopping view frame.
function ns.BuildShoppingUI(panel, header)
  ui = { rows = {}, view = CreateFrame("Frame", nil, panel) }
  ui.view:Hide()
  ui.view:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
  ui.view:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -6, 6)

  local top = build_import()
  local bottom = build_order()
  local box = ns.CreateInset(ui.view)
  box:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -4)
  box:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT", 0, 4)
  box:EnableMouseWheel(true)
  box:SetScript("OnMouseWheel", scroll)

  local headings = create_cells(create_strip(box, 3), "GameFontNormalSmall")
  ui.title = headings.name
  for _, column in ipairs(COLUMNS) do
    headings[column.key]:SetText(column.title)
  end

  for i = 1, VIEW_ROWS do
    local strip = create_strip(box, 3 + i * ROW_HEIGHT)
    local row = create_cells(strip, "GameFontHighlightSmall")
    row.frame = strip
    row.buy = ns.CreateButton(strip, "Buy", BUY_WIDTH, 20, buy)
    row.buy:SetPoint("RIGHT", strip, "RIGHT", -8, 0)
    row.buy.row = row
    ui.rows[i] = row
  end
  return ui.view
end
