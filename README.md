# Gondor Coin Exchange

A WoW Forever 1.60.1 investment addon for **Gondor Calls For Raid**. It uses earned Gondor PvP coins to trade virtual shares whose prices follow WoW's Auction House. The shares settle immediately in the player's in-game portfolio.

## Install and play

Copy the two addon folders, `Gondor_Coin` and `Gondor_Coin_Exchange`, into Forever's `Interface/AddOns`, or run `Install.ps1 -AddOns <path>`. Enable both and Gondor PvP at character selection. Auctionator is optional. Use `/gc` for the market or `/gc ranks` for Guild Standings.

1. Visit your faction's capital-city AH. Click **Gondor Coin Full Scan** in the Auction House window, or run Auctionator’s **Full Scan** if you have Auctionator installed. **Sync at AH** in `/gc` also starts the scan. Leave the AH window open until the chat reports that prices synced. Full scans share WoW's cooldown. The exchange also receives guildmates’ completed observations.
2. Select a commodity or an index. If a commodity did not appear after a full scan, open its listings at your faction AH to import its quote once the results are complete. Use **Candles**, **Line** or **Supply** to inspect its history. Hover over a plotted bar to inspect its timestamp, quote and listed units.
3. Enter a share count, choose **Buy shares** or **Sell shares**, and review the total before confirming. Both directions close when there are fewer than 101 listed units or the completed scan reaches 24 hours old.

Gondor Coin imports both of Auctionator’s scan modes. A chat message shows how many commodities were imported and how many can trade. The trading quote is the lowest positive unit buyout, rounded to copper precision. One gold of AH value equals one $GC. The Metals, Herbs and Cloth indexes each price one unit of each ingredient from the same snapshot. One ineligible ingredient pauses the basket. Charts retain 30 days of timestamped observations and optionally overlay Auctionator’s separately labeled daily high/low prices. Older charts can include quotes based on the cheapest 100 units. Version 0.1.2 requires a new quote before trading and shares quotes with guildmates on the updated version.

The wallet comes from the character's Gondor PvP earnings and trade journal. Guild Standings shows descending cash plus holdings valued when that member last reported. Older valuations remain visible while members are offline. Equivalent totals share a rank. Standings shares totals and an opaque alt grouping ID with current guildmates. Clients use guild members’ reported data and locally persisted trade records.

## Discord

Use `/war link` for each character in Discord. Paste the private code into `/gc link` in WoW. Link codes from the earlier PvP sync still work for uploads. Generate fresh codes with the updated bot to combine linked alts in Guild Standings. Open `/gc sync` and paste each chunk using `/war sync`. View the latest private upload with `/war portfolio`. PvP receipt sync and portfolio sync each retain their own data and upload progress.

For the operator, `python -B tools/install_bot.py <Bot_of_War checkout> --check` checks the expected local coin integration. Run the same command without `--check` to install the receiver. Run the bot's type check and tests, then restart its existing instance to register `/war portfolio` in its already configured guild channels.

## Verification

Run `python -B tests/run.py` with Python and Lupa's Lua 5.1 runtime. The runner also understands the adjacent PetMaxxing test runtime. Live checks should cover two members syncing from a capital-city auction house, both with and without Auctionator; an online to offline standings transition; a linked alt; and a login or reload in a battleground. Enter combat while the exchange is open and confirm that it closes and resumes only after combat ends. Confirm the Discord link, upload and private portfolio reply in a configured guild channel.
