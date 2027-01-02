# Forge Macro

Plays the hammering part of Fast Forge in Roblox's *The Forge*: it breaks the mold, clicks each ring as it lines up, and can keep or delete the finished item.

It only looks at the screen and moves and clicks the mouse. It doesn't read the game's memory or inject code.

## Install

1. Download [ForgeMacro.exe](https://github.com/swiss-chan/forge-macro/raw/main/ForgeMacro.exe) and put it in its own folder.
2. Open it. Windows may warn you because the app isn't signed.

You don't need AutoHotkey. Each time it opens, the app checks this repo and updates itself if there's a newer version. Settings are kept.

Everything it saves goes in a **ForgeMacro data** folder next to the app: settings, recipes, scanned ores and the log. If you move the app, move that folder with it.

## Use

Turn on **Fast Forge** in the game, then pick a mode on the panel:

- **Auto minigame**: you choose the ores and press **FORGE!**. The macro breaks the mold and clicks the rings. Press **F6** before you forge.
- **Auto crafting**: the macro does all of it and repeats. Open the forge menu and press **F6**.

| Key | Action |
|---|---|
| F6 | Start or stop |
| F7 | Click 5 ms earlier |
| F8 | Click 5 ms later |
| F9 | Add your recipe to the forge slots |
| F10 | Quit |

The macro learns your computer's delay from where its clicks land, so the timing settles over the first few rings. F7 and F8 are only needed if it keeps being early or late. The panel counts how many rings were Perfect, Great or anything else.

You can minimize the panel. The keys still work, and its taskbar button brings it back.

### Choosing ores

Open the forge menu in the game, then press **Choose ores**. The macro scrolls through your list and reads the names and counts by itself. Auto crafting also reads them again when it starts, if the last read is over a minute old.

Click ores to build a recipe of up to four types. You can save recipes and load them later. **F9** adds the recipe to the forge slots without forging.

It reads best with Roblox maximized on a 2560 x 1440 screen. At other sizes, some counts can be wrong.

### Choosing what to craft

**Craft** on the panel picks **Weapon**, **Armor** or **Golem**. The macro switches the forge menu to that tab before it adds any ores.

The kind of weapon or armor depends on how many ores go in. In **Choose ores**, press the **Weapon: anything** button to aim for one, such as a Great Axe. That sets the ores per junk forge, and shows how many more your recipe needs. More ores only improve the odds, so you can still get something else.

### Auto crafting

Each time it fills the slots, presses **FORGE!**, plays the minigame, deals with the item, and starts over. The first time you use a plan, it shows what it will use and asks you to confirm. The ores can't be recovered.

- **Using** switches between your **Recipe** and your **Junk**. To mark junk, press **Choose ores**, then **Mark junk**, and click the ores. Ores starred in the game are never used as junk.
- **How many forges** is the most it will do. Go below 1 for **Max**, which keeps going until the ores run out.

It stops if the slots don't show the right amounts, an ore runs out, or a screen doesn't appear. F6 stops it at any time.

### Finished item

- **Ask me** leaves the results screen to you.
- **Keep** presses Accept.
- **Delete** presses the trash button for every item, rare ones included. It switches off when you close the app.

Only one copy runs at a time. Opening it again closes the old one.

## Recordings

With **Record the rings** on, each minigame is recorded from the mold to the results screen. The video and a text file of notes go in `ForgeMacro data\recordings`, and the newest five are kept. Each video is usually 40 to 80 MB. Nothing is uploaded.

In the video, a cyan circle is the cursor and a magenta one is a click. The clock at the bottom matches the times in the notes. Only the game area is recorded, and only while Roblox is the active window.

## If something goes wrong

`ForgeMacro.log`, in the **ForgeMacro data** folder, records each mold, ring and item. `last rings.bmp` shows each hit of the last forge with its rating, and `last item.bmp` shows the results window with its Craft Quality. If adding ores fails, `ForgeMacro-debug.bmp` is a picture of the game window at that moment. Keep the panel off the anvil, because it hides the rings from the macro.

## Releasing a new version

The app compares its own version with line 1 of `version.txt`, then checks the download against the SHA-256 on line 2.

1. Change the version in both places at the top of `ForgeMacro.ahk`.
2. Compile it with [Ahk2Exe](https://github.com/AutoHotkey/Ahk2Exe), using the 64-bit AutoHotkey v2 base file.
3. Put the new version and the exe's SHA-256 in `version.txt`.
4. Push the scripts, the exe and `version.txt` together to `main`.

Ore names, rarities and multipliers in `ores.ahk` come from the [Bloxinformer wiki](https://bloxinformer.com/wikis/the-forge/ores/).
