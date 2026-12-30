package.path = "tests/lua/?.lua;" .. package.path
local test_helper = require("test_helper")
local test, equal = test_helper.test, test_helper.equal
local fire, run_after = test_helper.fire, test_helper.run_after

local SAVED = {
  Alchemy = {
    ["c:100"] = { name = "Healing Potion", itemId = 118, numResult = 2, mats = { ["i:2447"] = 1, ["i:765"] = 2 } },
  },
}

--- Build a potion recipe that yields one to three items.
-- @param learned boolean: Whether the character knows the recipe.
-- @param profession string: Profession that owns the recipe.
-- @return table: Mock recipe.
local function potion(learned, profession)
  return {
    name = "Healing Potion",
    learned = learned,
    profession = profession,
    schematic = {
      outputItemID = 118,
      quantityMin = 1,
      quantityMax = 3,
      reagentSlotSchematics = {
        { required = true, quantityRequired = 1, reagents = { { itemID = 2447 } } },
        { required = true, quantityRequired = 2, reagents = { { itemID = 765 } } },
        { required = false, quantityRequired = 1, reagents = { { itemID = 159 } } },
      },
    },
  }
end

--- Load a world with one learned Alchemy recipe.
-- @return table: Mock world.
local function load_alchemy()
  local world = test_helper.load()
  world.profession = "Alchemy"
  world.recipes = { [100] = potion(true, "Alchemy") }
  return world
end

--- Open the profession and run its scan.
-- @param world table: Mock world.
local function open_profession(world)
  fire(world, "TRADE_SKILL_SHOW")
  run_after(world)
end

test("learned recipes save materials, output and average yield", function()
  local world = load_alchemy()
  world.recipes[101] = potion(false, "Alchemy")
  world.recipes[102] = potion(true, "Cooking")
  open_profession(world)
  equal(world.ns.Character().professions, SAVED)
end)

test("linked, guild and NPC professions are ignored", function()
  for _, window in ipairs({ "linked", "guild", "npc" }) do
    local world = load_alchemy()
    world.skill_window = window
    open_profession(world)
    equal(world.ns.Character().professions, {})
  end
end)

test("events in one frame share a scan", function()
  local world = load_alchemy()
  fire(world, "TRADE_SKILL_SHOW")
  fire(world, "TRADE_SKILL_DATA_SOURCE_CHANGED")
  fire(world, "TRADE_SKILL_LIST_UPDATE")
  equal(#world.after, 1)
  run_after(world)
  fire(world, "TRADE_SKILL_LIST_UPDATE")
  equal(#world.after, 1)
end)

test("an empty recipe list keeps the saved profession", function()
  local world = load_alchemy()
  open_profession(world)
  world.recipes = {}
  open_profession(world)
  equal(world.ns.Character().professions, SAVED)
end)

test_helper.finish()
