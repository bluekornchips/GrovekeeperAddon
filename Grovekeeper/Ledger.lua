local _, ns = ...

local pending
local outgoing
local limit_reported = false
local MAX_TRANSACTIONS = 20000

--- Save one completed exchange without a counterparty or mail subject.
-- @param row table: Kind, channel, item ID or name, quantity, total and optional fee in copper.
function ns.RecordTrade(row)
  local db = GrovekeeperDB
  local count = db.transactionCount or 0
  if count >= MAX_TRANSACTIONS then
    if not limit_reported then
      ns.Print("Ledger full. Back up Grovekeeper.lua before clearing saved data.")
      limit_reported = true
    end
    return
  end
  local rows = ns.Character().transactions
  row.time = time()
  row.fee = row.fee or 0
  if row.itemId and not row.name then
    row.name = C_Item.GetItemNameByID(row.itemId)
  end
  rows[#rows + 1] = row
  db.transactionCount = count + 1
end

--- Count one item type across a received or outgoing message.
-- @param index number or nil: Inbox position, or nil for the outgoing parcel.
-- @return number or nil: Item ID when all attachments match.
-- @return number: Remaining units.
local function attachments(index)
  local item_id
  local qty = 0
  for slot = 1, index and ATTACHMENTS_MAX_RECEIVE or ATTACHMENTS_MAX_SEND do
    local name, id, icon, count
    if index then
      name, id, icon, count = GetInboxItem(index, slot)
    else
      name, id, icon, count = GetSendMailItem(slot)
    end
    if name or id or icon then
      if not id or id <= 0 or not count or count <= 0 or (item_id and item_id ~= id) then
        return nil, 0
      end
      item_id = id
      qty = qty + count
    end
  end
  return item_id, qty
end

--- Match payment subjects across reloads without saving mail text.
-- @param subject string: Localized payment subject.
-- @return number: Subject checksum.
local function subject_key(subject)
  local key = 0
  for i = 1, #subject do
    key = (key * 131 + subject:byte(i)) % 4294967296
  end
  return key
end

--- Stage the contents of a COD parcel until sending succeeds.
-- @param _ string: Unused recipient.
-- @param subject string: Subject that will appear on the payment.
local function send(_, subject)
  outgoing = nil
  local amount = GetSendMailCOD()
  if not amount or amount <= 0 or not subject or subject == "" then
    return
  end
  local id, qty = attachments()
  local payment = COD_PAYMENT:gsub("%%1%$s", "%%s"):format(subject)
  outgoing = { key = subject_key(payment), total = amount, itemId = id, qty = qty, sent = time() }
end

--- Retain sent parcels through the COD and payment mail lifetimes.
-- @return table: Unexpired parcels for the current character.
local function parcels()
  local character = ns.Character()
  local list = character.parcels or {}
  character.parcels = list
  local cutoff = time() - 34 * 86400
  for i = #list, 1, -1 do
    if list[i].sent < cutoff then
      table.remove(list, i)
    end
  end
  return list
end

--- Remember a successful COD send, including mixed parcels that make payment matching ambiguous.
local function sent()
  if outgoing then
    table.insert(parcels(), outgoing)
    outgoing = nil
  end
end

--- Find a unique parcel matching a payment without allocating money across item types.
-- @param subject string: Payment subject.
-- @param money number: Amount paid in copper.
-- @return table or nil: Receipt referencing the matching parcel.
local function payment_receipt(subject, money)
  local key = subject_key(subject)
  local match
  for _, parcel in ipairs(parcels()) do
    if parcel.key == key and parcel.total == money then
      if match or not parcel.itemId then
        return
      end
      match = parcel
    end
  end
  if match then
    local row = { channel = "COD", kind = "sale", itemId = match.itemId, qty = match.qty, total = money }
    return { row = row, subject = subject, money = money, parcel = match }
  end
end

--- Read the invoice before the server removes money or attachments.
-- @param index number: Inbox position.
-- @return table or nil: Pending transaction and remaining units.
local function receipt(index)
  local _, _, _, subject, money, cod = GetInboxHeaderInfo(index)
  local kind, name, _, bid, _, _, cut, _, _, _, count = GetInboxInvoiceInfo(index)
  if not subject then
    return
  end
  if cod and cod > 0 then
    local id, qty = attachments(index)
    if id and qty > 0 then
      local row = { channel = "COD", kind = "buy", itemId = id, qty = qty, total = cod }
      return { row = row, subject = subject }
    end
    return
  end
  if not kind and money and money > 0 then
    return payment_receipt(subject, money)
  end
  if not count or count <= 0 or not bid or bid <= 0 then
    return
  end
  local row = { channel = "Auction", total = bid, qty = count, name = name }
  if kind == "seller" and name and name ~= "" and money and money > 0 and cut and cut >= 0 and cut <= bid then
    row.kind = "sale"
    row.fee = cut
    return { row = row, subject = subject, money = money }
  elseif kind == "buyer" then
    local id, qty = attachments(index)
    if id and qty > 0 and qty <= count then
      row.kind = "buy"
      row.itemId = id
      return { row = row, subject = subject, remaining = qty }
    end
  end
end

--- Count matching cash receipts or units so identical messages can shift inbox positions.
-- @param mail table: Pending receipt.
-- @return number: Uncollected amount across matching messages.
local function outstanding(mail)
  local total = 0
  for index = 1, GetInboxNumItems() do
    local _, _, _, subject, money = GetInboxHeaderInfo(index)
    if subject == mail.subject then
      if mail.money then
        if money == mail.money then
          total = total + 1
        end
      else
        local id, qty = attachments(index)
        if id == mail.row.itemId then
          total = total + qty
        end
      end
    end
  end
  return total
end

--- Drop the current request on failure or when the mailbox opens again.
local function clear()
  pending = nil
  outgoing = nil
end

--- Book only the collected portion and keep the request until every unit is taken.
local function confirm()
  local mail = pending
  if not mail then
    return
  end
  local taken = mail.before - outstanding(mail)
  if taken <= 0 then
    return
  end
  pending = nil
  local row = mail.row
  if mail.parcel then
    local list = parcels()
    for i, parcel in ipairs(list) do
      if parcel == mail.parcel then
        table.remove(list, i)
        break
      end
    end
  elseif mail.remaining then
    local left = mail.remaining - taken
    if left < 0 then
      return
    end
    local total = math.floor(row.total * mail.remaining / row.qty) - math.floor(row.total * left / row.qty)
    row = { channel = row.channel, kind = row.kind, name = row.name, itemId = row.itemId, qty = taken, total = total }
    if left > 0 then
      mail.before = mail.before - taken
      mail.remaining = left
      pending = mail
    end
  end
  ns.RecordTrade(row)
end

--- Check the previous pickup before a bulk mail handler starts the next request.
-- @param index number: Inbox position passed to the loot API.
local function collect(index)
  confirm()
  pending = receipt(index)
  if pending then
    pending.before = outstanding(pending)
  end
end

--- Observe mail and merchant calls without replacing other addons' handlers.
local function hook_actions()
  ns.HookMerchant()
  hooksecurefunc("SendMail", send)
  hooksecurefunc("TakeInboxMoney", collect)
  hooksecurefunc("TakeInboxItem", collect)
  hooksecurefunc("AutoLootMailItem", collect)
end

ns.PersonalEvents = {
  PLAYER_LOGIN = hook_actions,
  MAIL_SEND_SUCCESS = sent,
  MAIL_INBOX_UPDATE = confirm,
  MAIL_SUCCESS = confirm,
  MAIL_SHOW = clear,
  MAIL_FAILED = clear,
}
