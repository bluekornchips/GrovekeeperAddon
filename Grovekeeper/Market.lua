local _, ns = ...

local REGIONS = {
  [1] = "US",
  [2] = "KR",
  [3] = "EU",
  [4] = "TW",
  [5] = "CN",
}

-- Stranglethorn Vale, Tanaris, and Winterspring host the goblin auction houses.
local NEUTRAL_MAPS = {
  [1434] = true,
  [1446] = true,
  [1452] = true,
}

local MAX_SCAN_HISTORY = 20

ns.MaxLogLines = 200

--- Resolve the active ruleset from the client's game rules.
-- @return string: Ruleset name.
local function resolve_ruleset()
  local rules = Enum.GameRule
  local is_active = C_GameRules.IsGameRuleActive
  if is_active(rules.HardcoreRuleset) then
    return "Hardcore"
  end
  local is_pvp = is_active(rules.PvPRuleset)
  if is_active(rules.RPRuleset) then
    return is_pvp and "Roleplay PvP" or "Roleplay"
  end
  return is_pvp and "PvP" or "Normal"
end

--- Is the open Auction House a neutral Blackwater one?
-- @return boolean: True for a neutral auctioneer, or a neutral zone when there is no auctioneer interaction.
local function is_neutral_ah()
  if UnitExists("npc") then
    local faction = UnitFactionGroup("npc")
    return faction ~= "Alliance" and faction ~= "Horde"
  end
  return NEUTRAL_MAPS[C_Map.GetBestMapForUnit("player")] == true
end

--- Build a market key for the current region and ruleset.
-- @param faction string: Auction House or player faction.
-- @return string: Region, ruleset and faction.
local function market_key_for(faction)
  local region = REGIONS[GetCurrentRegion()]
  local ruleset = resolve_ruleset()
  local prefix = region and region .. " " .. ruleset or ruleset
  return prefix .. " - " .. faction
end

--- Resolve the market key for the open Auction House.
-- @return string: Market key such as "US PvP - Horde" or "EU Normal - Blackwater".
function ns.ResolveMarketKey()
  return market_key_for(is_neutral_ah() and "Blackwater" or UnitFactionGroup("player") or "Neutral")
end

--- Replace GrovekeeperDB with an empty database.
function ns.ResetDB()
  GrovekeeperDB = {
    version = 1,
    lastScanRequest = 0,
    lastFullScan = 0,
    realms = {},
    scanHistory = {},
    scanLog = {},
  }
end

--- Get the saved realm record for a market, or make a new one.
-- @param market_key string: Market key.
-- @return table: Realm record in GrovekeeperDB.realms.
function ns.EnsureRealm(market_key)
  local realm = GrovekeeperDB.realms[market_key]
  if not realm then
    realm = {
      items = {},
      lastScan = 0,
      lastItems = 0,
      lastAuctions = 0,
    }
    GrovekeeperDB.realms[market_key] = realm
  end
  return realm
end

--- Allocate a local number per character and keep personal records in the player's faction.
-- @return table: Saved ledger and professions for the current character.
function ns.Character()
  local db = GrovekeeperDB
  db.generation = db.generation or time()
  if not GrovekeeperCharacter or GrovekeeperCharacter.generation ~= db.generation then
    db.lastCharacter = (db.lastCharacter or 0) + 1
    GrovekeeperCharacter = { generation = db.generation, label = "Character " .. db.lastCharacter }
  end
  local realm = ns.EnsureRealm(market_key_for(UnitFactionGroup("player") or "Neutral"))
  realm.characters = realm.characters or {}
  local label = GrovekeeperCharacter.label
  realm.characters[label] = realm.characters[label] or { transactions = {}, professions = {} }
  return realm.characters[label]
end

--- Count the scanned markets in GrovekeeperDB.
-- @return number: Number of realm records with a saved scan.
function ns.CountMarkets()
  local count = 0
  for _, realm in pairs(GrovekeeperDB.realms) do
    if realm.lastScan > 0 then
      count = count + 1
    end
  end
  return count
end

--- How long ago the last full scan finished.
-- @return string: Label such as "5m ago", or "never".
function ns.LastSyncLabel()
  local last = GrovekeeperDB.lastFullScan
  if last == 0 then
    return "never"
  end
  return ns.FormatDuration(time() - last) .. " ago"
end

--- Insert a scan outcome at the front of the capped scan history.
-- @param market_key string: Market key for the scan.
-- @param items number: Saved item count.
-- @param auctions number: Saved auction count.
-- @param duration number: Scan duration in seconds.
-- @param outcome string: completed, failed, timeout, or cancelled.
function ns.RecordScan(market_key, items, auctions, duration, outcome)
  local history = GrovekeeperDB.scanHistory
  table.insert(history, 1, {
    time = time(),
    market = market_key,
    items = items,
    auctions = auctions,
    duration = duration,
    outcome = outcome,
  })
  history[MAX_SCAN_HISTORY + 1] = nil
end

--- Append a timestamped line to the capped scan log.
-- @param message string: Message text.
-- @return string: The stored line.
function ns.AppendLog(message)
  local log = GrovekeeperDB.scanLog
  local line = "[" .. date("%H:%M:%S") .. "] " .. message
  log[#log + 1] = line
  if #log > ns.MaxLogLines then
    table.remove(log, 1)
  end
  return line
end
