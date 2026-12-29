# Privacy Policy

Grovekeeper keeps Auction House data on the local computer. It never reads or stores seller, bidder, character, guild, or account names. It makes no network connections and sends no chat or addon messages.

To pick a market, it reads the region, ruleset, player and auctioneer factions, and sometimes the map ID. Only the resulting market key, such as `US PvP - Horde`, is saved.

`GrovekeeperDB` in `WTF/Account/<account>/SavedVariables/Grovekeeper.lua` holds item prices, supply, and history per market, scan times, the last 20 scan outcomes, and the last 200 status messages. Those messages can include error text from a failed scan. The separate Grovekeeper viewer reads this file when it is imported.

## Erasing data

- In game, run `/grovekeeper clear`, then reload or log out. One confirmation message stays in the scan log.
- Outside the game, exit the game and delete `Grovekeeper.lua` and `Grovekeeper.lua.bak` from that folder.
