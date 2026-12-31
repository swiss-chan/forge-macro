# Forge Macro

Plays the hammering part of Fast Forge in Roblox's *The Forge*: it breaks the mold, clicks each ring as it lines up, and can keep or delete the finished item.

It only looks at the screen and moves and clicks the mouse. It doesn't read the game's memory or inject code.

## Install

1. Download [ForgeMacro.exe](https://github.com/swiss-chan/forge-macro/raw/main/ForgeMacro.exe) and put it in its own folder.
2. Open it. Windows may warn you because the app isn't signed.

You don't need AutoHotkey. Each time it opens, the app checks this repo and updates itself if there's a newer version. Settings are kept.

Everything it saves goes in a **ForgeMacro data** folder next to the app: settings, recipes, scanned ores and the log. If you move the app, move that folder with it.

## Use

1. Turn on **Fast Forge** in the game.
2. Press **F6** to start the macro.
3. Choose your ores and press **FORGE!** yourself.

| Key | Action |
|---|---|
| F6 | Start or stop |
| F7 | Click 5 ms earlier |
| F8 | Click 5 ms later |
| F9 | Add your recipe to the forge slots |
| F10 | Quit |

If you get "Great" instead of "Perfect", press F7 two or three times.

### Choosing ores

1. Open the forge menu in the game, press **Choose ores**, then **Scan my ores**. The macro scrolls through your ore list and reads the names and counts.
2. Click ores to build a recipe of up to four types. You can save recipes and load them later.
3. With the forge slots empty, press **F9** to add the ores. Then press **FORGE!** yourself.

F6 stops a scan or an add. Scan again when you have new ores.

### Auto forge

Auto forge fills the slots, presses **FORGE!**, plays the minigame, deals with the item, and starts over. Before it begins, it shows what it will use and asks you to confirm. The ores can't be recovered.

- **Auto forge count** is the most forges it will do. Go below 1 for **Max**, which keeps going until the ores run out.
- **Repeat recipe** uses your chosen recipe each time.
- **Use up junk** only uses ores you marked. To mark them, press **Choose ores**, then **Mark junk**, and click the ores. Ores starred in the game are never used as junk.

It stops if the slots don't show the right amounts, an ore runs out, or a screen doesn't appear. F6 stops it at any time.

It reads best with Roblox maximized on a 2560 x 1440 screen. At other sizes, some counts can be wrong.

**Finished item** decides what happens on the results screen:

- **Ask me** leaves it to you.
- **Keep** presses Accept.
- **Delete** presses the trash button for every item, rare ones included. It switches off when you close the app.

Only one copy runs at a time. Opening it again closes the old one.

## If something goes wrong

`ForgeMacro.log`, in the **ForgeMacro data** folder, records each mold, ring and item. If adding ores fails, `ForgeMacro-debug.bmp` is a picture of the game window at that moment. Keep the panel off the anvil, because it hides the rings from the macro.

## Releasing a new version

The app compares its own version with line 1 of `version.txt`, then checks the download against the SHA-256 on line 2.

1. Change the version in both places at the top of `ForgeMacro.ahk`.
2. Compile it with [Ahk2Exe](https://github.com/AutoHotkey/Ahk2Exe), using the 64-bit AutoHotkey v2 base file.
3. Put the new version and the exe's SHA-256 in `version.txt`.
4. Push the scripts, the exe and `version.txt` together to `main`.

Ore names, rarities and multipliers in `ores.ahk` come from the [Bloxinformer wiki](https://bloxinformer.com/wikis/the-forge/ores/).
