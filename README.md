# Grovekeeper Addon

World of Warcraft: Forever addon that saves Auction House scans for the Grovekeeper viewer. See `Grovekeeper/README.md` for usage.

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

MIT licensed. See `LICENSE`.
