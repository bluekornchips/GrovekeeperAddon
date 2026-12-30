# Grovekeeper

Grovekeeper is a World of Warcraft: Forever addon that scans the Auction House and saves the prices for the Grovekeeper viewer. The viewer runs in your browser and shows price trends, crafting costs, and deals. You can also put together a shopping list there and buy from it in game.

## Getting started

1. Open the Grovekeeper tab at the Auction House and click Sync AH.
2. Collect auction mail and open each profession on the characters you play.
3. Type `/reload` or log out. In the viewer, open Settings > Choose Lua files and select the account-level `SavedVariables/Grovekeeper.lua`.

## Shopping lists

1. Open a shopping list in the viewer and click Copy for addon.
2. In the Grovekeeper tab, switch to Shopping, paste the list, and click Import.
3. Click Buy next to an item. You'll see the final price and how it compares to the estimate before you click Confirm.

Grovekeeper won't buy anything until you confirm it. Stackable items are bought in one go, up to however many are listed. For gear it picks the cheapest buyout of any variant, one at a time. Your own auctions are skipped.

Your list and whatever's left on it stick around after a reload. Importing a new list replaces the old one.

## What's tracked

Each scan saves the lowest buyout, the market price, how many units and auctions are up, and the 25 cheapest price levels for every item. Market price is the average of the cheapest 15% of supply, and up to 400 history points are kept per item.

Prices are split by region, ruleset, and faction, with Blackwater auction houses tracked separately. If another addon does a full scan and your last one was more than 10 minutes ago, Grovekeeper saves those results too.

The ledger starts when the addon is active. Auction purchases and sales are recorded when you collect the mail, even if you used another addon to shop. Sale totals exclude returned deposits and list the auction cut separately. The ledger also tracks vendor purchases, sales and buybacks, completed trades for gold, and COD payments that match a single parcel. Mixed-item trades and ambiguous COD payments are skipped.

Opening a profession saves learned recipes, required materials and yields. Characters have numbered labels. The account file contains the records for all characters. The character file only stores the label and its generation.

The ledger stops at 20,000 trades. After that, new entries are dropped, with one warning per session. Back up the account file before clearing it. Account sync replaces the saved Grovekeeper records, including trades and recipes.

## Commands

| Command | What it does |
| --- | --- |
| `/grovekeeper` | Show scan status |
| `/grovekeeper scan` | Start a scan |
| `/grovekeeper clear` | Wipe saved data |

## Privacy

The addon saves everything on your computer. It doesn't connect to the internet, send chat or addon messages, or save anyone's name. It never sells anything and only buys what you confirm.

## Saved data

Scans are stored in `GrovekeeperDB` at `<World of Warcraft>/_forever_/WTF/Account/<account>/SavedVariables/Grovekeeper.lua`. Item prices, history, and each character's trades and recipes live under `realms`, keyed by market. The rest holds scan times, ledger and character counters, recent scans in `scanHistory`, status messages in `scanLog`, and your current list in `shoppingList`.

To wipe it, run `/grovekeeper clear` and reload, or close the game and delete that file along with its `.bak` copy.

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

You can put `WOW_DIR` in `.env.local` instead of passing it each time. Run `bin/package.sh --help` for the other script options.

You'll need Bash, `zip` and `unzip` or `bsdtar`, LuaJIT or Lua 5.1+, `bats`, `shfmt`, `shellcheck`, and `luacheck`.

For a release, bump `## Version` in `Grovekeeper/Grovekeeper.toc` on `main` and run `make release`. It runs `make ci`, then commits, tags, and pushes to the `tk` remote. The tag starts the workflow that attaches `Grovekeeper.zip` to the GitHub release.

## License

MIT, see `LICENSE`. World of Warcraft is a trademark of Blizzard Entertainment, and this addon isn't affiliated with Blizzard.
