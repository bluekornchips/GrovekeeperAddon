# Grovekeeper

Grovekeeper saves full Auction House scans in World of Warcraft: Forever for the Grovekeeper viewer. It never buys or sells.

## Use

1. Extract the `Grovekeeper` folder into `<World of Warcraft>/_forever_/Interface/AddOns/`.
2. Open the Auction House, click the `Grovekeeper` tab, then `Sync AH`. Keep the window open until saving starts.
3. Run `/reload` or log out so the game writes the data to disk.
4. In the Grovekeeper viewer, import `<World of Warcraft>/_forever_/WTF/Account` from Settings.

All addons share one full scan every 15 minutes. A scan times out after 3 minutes. Grovekeeper also captures late results and scans from other addons when its last scan is over 10 minutes old.

For each item, Grovekeeper saves the lowest unit buyout, a market price averaged over the cheapest 15 percent of units, supply, the 25 cheapest price levels, and up to 400 history points. Data is split by region, ruleset, and faction, such as `US PvP - Horde`. Neutral goblin auction houses use `Blackwater`.

## Commands

- `/grovekeeper`: show cooldown status and time since the last scan.
- `/grovekeeper scan`: start a full scan.
- `/grovekeeper clear`: stop any scan and erase all saved data.

## Privacy and disclaimer

See `PRIVACY.md`. World of Warcraft and Blizzard Entertainment are trademarks or registered trademarks of Blizzard Entertainment, Inc. Grovekeeper is not affiliated with or endorsed by Blizzard Entertainment.
