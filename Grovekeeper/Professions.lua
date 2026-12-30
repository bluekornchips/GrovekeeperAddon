local _, ns = ...

local skills = C_TradeSkillUI
local queued = false

--- Read the base profession name shared by its recipe categories.
-- @param info table or nil: Profession info from the open book or a recipe.
-- @return string or nil: Profession name.
local function profession_name(info)
  return info and (info.parentProfessionName or info.professionName)
end

--- Collect required materials and the average yield for a learned recipe.
-- @param id number: Spell ID.
-- @param name string: Recipe label.
-- @return table or nil: Recipe when all required reagents have item IDs.
local function recipe(id, name)
  local schematic = skills.GetRecipeSchematic(id, false)
  if not schematic or not schematic.reagentSlotSchematics then
    return
  end
  local mats = {}
  for _, slot in ipairs(schematic.reagentSlotSchematics) do
    if slot.required ~= false then
      local reagent = slot.reagents and slot.reagents[1]
      local qty = slot.quantityRequired
      if not reagent or not reagent.itemID or not qty or qty <= 0 then
        return
      end
      local key = "i:" .. reagent.itemID
      mats[key] = (mats[key] or 0) + qty
    end
  end
  if not next(mats) then
    return
  end
  local output = schematic.outputItemID
  if not output or output <= 0 then
    local link = skills.GetRecipeItemLink(id)
    output = link and tonumber(link:match("item:(%d+)"))
  end
  local minimum = schematic.quantityMin or 1
  return {
    name = name,
    itemId = output,
    numResult = math.max(1, (minimum + (schematic.quantityMax or minimum)) / 2),
    mats = mats,
  }
end

--- Replace only the open personal profession after the recipe list is ready.
local function scan()
  queued = false
  if not skills.IsTradeSkillReady() or skills.IsDataSourceChanging() or skills.IsTradeSkillLinked()
    or skills.IsTradeSkillGuild() or skills.IsNPCCrafting() then
    return
  end
  local profession = profession_name(skills.GetBaseProfessionInfo())
  if not profession or profession == "" then
    return
  end
  local crafts = {}
  for _, id in ipairs(skills.GetAllRecipeIDs() or {}) do
    local info = skills.GetRecipeInfo(id)
    if info and info.learned and info.name then
      local owner = skills.GetProfessionInfoByRecipeID and profession_name(skills.GetProfessionInfoByRecipeID(id))
      if not owner or owner == profession then
        crafts["c:" .. id] = recipe(id, info.name)
      end
    end
  end
  if next(crafts) then
    ns.Character().professions[profession] = crafts
  end
end

--- Combine profession updates that arrive in the same frame.
local function schedule_scan()
  if not queued then
    queued = true
    C_Timer.After(0, scan)
  end
end

ns.PersonalEvents.TRADE_SKILL_SHOW = schedule_scan
ns.PersonalEvents.TRADE_SKILL_DATA_SOURCE_CHANGED = schedule_scan
ns.PersonalEvents.TRADE_SKILL_LIST_UPDATE = schedule_scan
