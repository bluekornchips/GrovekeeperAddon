local _, ns = ...

local WAIT_TICK_SECONDS = 15
local PASSIVE_GUARD_SECONDS = 600
local SLICE_MS = 4
local COMBAT_SLICE_MS = 3
local READ_CLOCK_STRIDE = 200

ns.CooldownSeconds = 900
ns.WaitSeconds = 60
ns.Scan = {
  state = "idle",
  market = nil,
  requested = 0,
  index = 0,
  total = 0,
}

local scan = ns.Scan
local job = nil
local wait_ticker = nil
local worker_frame = CreateFrame("Frame")
worker_frame:Hide()

--- Return the seconds left on the shared 15-minute full scan cooldown.
-- @return number: Remaining seconds, or 0 when ready.
function ns.CooldownLeft()
  local last = math.max(GrovekeeperDB.lastScanRequest, GrovekeeperDB.lastFullScan)
  return math.max(0, last + ns.CooldownSeconds - time())
end

--- Move the scan to a new state and refresh the panel.
-- @param state string: idle, waiting, reading, or saving.
-- @param total number: Units of work in the new state.
local function set_state(state, total)
  scan.state = state
  scan.index = 0
  scan.total = total
  ns.UpdateUI()
end

--- Stop the active job and return the scanner to idle.
local function stop_job()
  if wait_ticker then
    wait_ticker:Cancel()
    wait_ticker = nil
  end
  job = nil
  worker_frame:Hide()
  set_state("idle", 0)
end

--- Record the outcome of the active job and return the scanner to idle.
-- @param outcome string: completed, failed, timeout, or cancelled.
-- @param items number: Saved item count.
-- @param auctions number: Saved auction count.
local function finish_job(outcome, items, auctions)
  local duration = math.max(0, (debugprofilestop() - job.started_ms) / 1000)
  ns.RecordScan(job.market, items, auctions, duration, outcome)
  stop_job()
end

--- Return the frame work deadline in milliseconds.
-- @return number: Deadline on the debugprofilestop clock.
local function slice_deadline()
  return debugprofilestop() + (InCombatLockdown() and COMBAT_SLICE_MS or SLICE_MS)
end

--- Add one replicate auction to the job totals when it has a usable buyout.
-- @param index number: Zero-based replicate index.
local function read_auction(index)
  -- Positions 12 to 15 hold bidder and owner names and stay unbound.
  local name, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, item_id = C_AuctionHouse.GetReplicateItemInfo(index)
  if not (item_id and item_id > 0 and count > 0 and buyout > 0) then
    return
  end
  local unit_copper = math.floor(buyout / count + 0.5)
  if unit_copper == 0 then
    return
  end

  local entry = job.acc[item_id]
  if not entry then
    entry = { tiers = {}, qty = 0, cnt = 0 }
    job.acc[item_id] = entry
    job.ids[#job.ids + 1] = item_id
  end
  if not entry.name and name ~= "" then
    entry.name = name
  end
  entry.tiers[unit_copper] = (entry.tiers[unit_copper] or 0) + count
  entry.qty = entry.qty + count
  entry.cnt = entry.cnt + 1
  job.auctions = job.auctions + 1
end

--- Read replicate auctions until the frame budget runs out.
local function step_read()
  local deadline = slice_deadline()
  while scan.index < scan.total do
    read_auction(scan.index)
    scan.index = scan.index + 1
    if scan.index % READ_CLOCK_STRIDE == 0 and debugprofilestop() >= deadline then
      break
    end
  end

  if scan.index < scan.total then
    local quarter = math.floor(scan.index / scan.total * 4)
    if quarter > job.quarter then
      job.quarter = quarter
      ns.Print(string.format("Read %d%% of %d auctions.", quarter * 25, scan.total))
    end
    ns.UpdateUI()
    return
  end
  set_state("saving", #job.ids)
  ns.Print(string.format("Saving %d items.", #job.ids))
end

--- Build the next saved record for one item without touching GrovekeeperDB.
-- @param item_id number: Item ID.
-- @param previous table: Currently saved record, or an empty table.
-- @return table: Staged item record.
local function stage_item(item_id, previous)
  local entry = job.acc[item_id]
  local min_copper, market_copper, depth = ns.SummarizeTiers(entry.tiers, entry.qty)
  local record = {
    n = entry.name or C_Item.GetItemNameByID(item_id) or previous.n,
    mkt = market_copper,
    min = min_copper,
    qty = entry.qty,
    cnt = entry.cnt,
    seen = job.now,
    d = depth,
    h = previous.h,
    ht = previous.ht,
    hc = previous.hc,
  }
  ns.AppendHistory(record, job.now, market_copper, entry.qty)
  return record
end

--- Commit the staged records and finish the scan.
local function commit_job()
  local realm = ns.EnsureRealm(job.market)
  for item_id, record in pairs(job.staged) do
    realm.items[item_id] = record
  end
  realm.lastScan = job.now
  realm.lastItems = scan.total
  realm.lastAuctions = job.auctions
  GrovekeeperDB.lastFullScan = job.now

  local message = string.format("Synced %d items from %d auctions on %s.", scan.total, job.auctions, job.market)
  finish_job("completed", scan.total, job.auctions)
  ns.Print(message)
  ns.Print("Reload UI with /reload so the Grovekeeper viewer can pick up this scan.")
end

--- Stage item records until the frame budget runs out.
local function step_save()
  local realm = GrovekeeperDB.realms[job.market]
  local items = realm and realm.items or {}
  local deadline = slice_deadline()
  while scan.index < scan.total do
    scan.index = scan.index + 1
    local item_id = job.ids[scan.index]
    job.staged[item_id] = stage_item(item_id, items[item_id] or {})
    job.acc[item_id] = nil
    if debugprofilestop() >= deadline then
      break
    end
  end

  if scan.index < scan.total then
    ns.UpdateUI()
    return
  end
  commit_job()
end

--- Run one slice of the active job, stopping the job on a runtime error.
local function step_job()
  local ok, err = pcall(scan.state == "reading" and step_read or step_save)
  if not ok then
    finish_job("failed", 0, 0)
    ns.Print("Scan failed: " .. tostring(err))
  end
end

worker_frame:SetScript("OnUpdate", step_job)

--- Create a job for the open market.
-- @return table: New scan job.
local function new_job()
  return {
    market = scan.market,
    started_ms = debugprofilestop(),
    now = 0,
    waited = 0,
    quarter = 0,
    acc = {},
    ids = {},
    staged = {},
    auctions = 0,
  }
end

--- Log the wait for an Auction House response and give up after ns.WaitSeconds.
local function on_wait_tick()
  job.waited = job.waited + WAIT_TICK_SECONDS
  if job.waited < ns.WaitSeconds then
    ns.Print(string.format("Still waiting for the Auction House: %ds of %ds.", job.waited, ns.WaitSeconds))
    return
  end

  finish_job("timeout", 0, 0)
  ns.Print(string.format(
    "The Auction House did not answer within %ds. Another addon may have used the shared full scan.",
    ns.WaitSeconds
  ))
  ns.Print(string.format(
    "Next full sync available in %s. Keep the Auction House open and late results will still be saved.",
    ns.FormatDuration(ns.CooldownLeft())
  ))
end

--- Request a full Auction House scan when one is open and off cooldown.
-- @return boolean: True when the request was sent.
function ns.StartScan()
  if job then
    ns.Print("A sync is already in progress.")
    return false
  end
  if not scan.market then
    ns.Print("Open the Auction House to sync.")
    return false
  end
  local left = ns.CooldownLeft()
  if left > 0 then
    ns.Print("Next full sync available in " .. ns.FormatDuration(left) .. ".")
    return false
  end

  job = new_job()
  scan.requested = time()
  set_state("waiting", 0)
  ns.Print("Starting Auction House scan.")

  local ok, err = pcall(C_AuctionHouse.ReplicateItems)
  if not ok then
    finish_job("failed", 0, 0)
    ns.Print("Couldn't start the scan: " .. tostring(err))
    return false
  end

  GrovekeeperDB.lastScanRequest = scan.requested
  wait_ticker = C_Timer.NewTicker(WAIT_TICK_SECONDS, on_wait_tick)
  return true
end

--- Start reading replicate data from a requested scan or a passive capture.
function ns.CaptureReplicateList()
  if not scan.market or scan.state == "reading" or scan.state == "saving" then
    return
  end
  local total = C_AuctionHouse.GetNumReplicateItems()
  if total == 0 then
    return
  end

  if job then
    wait_ticker:Cancel()
    wait_ticker = nil
  elseif time() - GrovekeeperDB.lastFullScan > PASSIVE_GUARD_SECONDS then
    job = new_job()
  else
    return
  end

  job.now = time()
  set_state("reading", total)
  worker_frame:Show()
  ns.Print(string.format("Scanning %d auctions for %s.", total, job.market))
end

--- Release the open market and cancel any job that still needs the client.
function ns.CloseMarket()
  scan.market = nil
  if scan.state == "waiting" or scan.state == "reading" then
    finish_job("cancelled", 0, 0)
    ns.Print("Scan cancelled because the Auction House closed.")
  end
end

--- Stop any active job and reset GrovekeeperDB.
function ns.ClearData()
  ns.StopShopping()
  ns.ResetDB()
  stop_job()
  ns.ClearLog()
  ns.Print("Cleared scans, trades, recipes and your shopping list.")
end
