# Grovekeeper

World of Warcraft: Forever addon. Scans the Auction House and saves prices for the Grovekeeper viewer. The addon collects the data. The viewer shows trends, crafting costs, and deals in a browser.

## Usage

1. Open the Grovekeeper tab at the Auction House and click Sync AH.
2. Run `/reload` or log out.
3. Import `_forever_/WTF/Account` from Settings in the viewer.

## What it saves

- Lowest buyout and market price. Market price averages the cheapest 15 percent of supply.
- Supply, auction count, and the 25 cheapest price levels.
- Up to 400 history points per item.

Each region, ruleset, and faction has its own market, plus Blackwater. Full scans from other addons are saved too if the last scan is over 10 minutes old.

## Commands

| Command | Action |
| --- | --- |
| `/grovekeeper` | Status |
| `/grovekeeper scan` | Start a scan |
| `/grovekeeper clear` | Erase saved data |

## Privacy

Data stays local. Grovekeeper does not buy or sell, makes no network connections, sends no chat or addon messages, and stores no player, guild, or account names. The region, ruleset, factions, and sometimes the map ID are read only to pick a market.

To erase data, run `/grovekeeper clear` and reload, or exit the game and delete `Grovekeeper.lua` and `Grovekeeper.lua.bak`.

## Saved data

`GrovekeeperDB` lives in `<World of Warcraft>/_forever_/WTF/Account/<account>/SavedVariables/Grovekeeper.lua`. Prices are copper per unit. Times are Unix seconds, or 0 when unset.

- `version`: schema version, currently 1.
- `lastScanRequest`, `lastFullScan`: last accepted request and last completed scan.
- `realms`: one record per `<Region> <Ruleset> - <Faction>` key, with `lastScan`, `lastItems`, `lastAuctions`, and `items` keyed by item ID. An unknown region is omitted. Faction can be `Blackwater` or `Neutral`.
- `scanHistory`: last 20 scans, newest first, with `time`, `market`, `items`, `auctions`, `duration` in seconds, and `outcome`, one of `completed`, `failed`, `timeout`, or `cancelled`.
- `scanLog`: last 200 status lines.

Each item record:

- `n`: name, absent when unknown.
- `min`, `qty`, `cnt`, `seen`: lowest price, units listed, auction count, and scan time. Items missing from later scans keep their record.
- `mkt`: average price of the cheapest 15 percent of units, with that count rounded up.
- `d`: up to 25 cheapest tiers as flat price and quantity pairs.
- `h`: comma-separated base-36 triples of time, market price, and quantity. The first time is absolute and later ones are deltas.
- `ht`, `hc`: latest time and point count in `h`. Past 400 points, only the newest 300 stay. History restarts if time moves before `ht`.

## Development

```bash
WOW_DIR="/path/to/World of Warcraft" make install
make package   # writes dist/Grovekeeper-<version>.zip and dist/Grovekeeper.zip
make ci        # lint and test, the default target
make format
make test-lua  # set LUA to pick an interpreter
make test-shell
make clean
```

`WOW_DIR` can also be set in `.env.local`. Keep `VERSION` and `## Version:` in `Grovekeeper/Grovekeeper.toc` equal. `bin/package.sh --help` lists script options.

Needs Bash, either `zip` and `unzip` or `bsdtar`, LuaJIT or Lua 5.1+, `bats`, `shfmt`, `shellcheck`, and `luacheck`.

## License

MIT licensed. See `LICENSE`. World of Warcraft and Blizzard Entertainment are trademarks or registered trademarks of Blizzard Entertainment, Inc. Grovekeeper is not affiliated with or endorsed by Blizzard Entertainment.
