# Forge Macro

Plays the hammering part of Fast Forge in Roblox's *The Forge*: it breaks the mold, clicks each ring as it lines up, and can keep or delete the finished item.

It only looks at the screen and moves and clicks the mouse. It doesn't read the game's memory or inject code.

## Install

1. Download [ForgeMacro.exe](https://github.com/swiss-chan/forge-macro/raw/main/ForgeMacro.exe) and put it in its own folder.
2. Open it. Windows may warn you because the app isn't signed.

You don't need AutoHotkey. Each time it opens, the app checks this repo and updates itself if there's a newer version. Settings are kept.

## Use

1. Turn on **Fast Forge** in the game.
2. Press **F6** to start the macro.
3. Choose your ores and press **FORGE!** yourself.

| Key | Action |
|---|---|
| F6 | Start or stop |
| F7 | Click 5 ms earlier |
| F8 | Click 5 ms later |
| F10 | Quit |

If you get "Great" instead of "Perfect", press F7 two or three times.

**Finished item** decides what happens on the results screen:

- **Ask me** leaves it to you.
- **Keep** presses Accept.
- **Delete** presses the trash button for every item, rare ones included. It switches off when you close the app.

Only one copy runs at a time. Opening it again closes the old one.

## If something goes wrong

`ForgeMacro.log`, next to the app, records each mold, ring and item. Keep the panel off the anvil, because it hides the rings from the macro.

## Releasing a new version

The app compares its own version with line 1 of `version.txt`, then checks the download against the SHA-256 on line 2.

1. Change the version in both places at the top of `ForgeMacro.ahk`.
2. Compile it with [Ahk2Exe](https://github.com/AutoHotkey/Ahk2Exe), using the 64-bit AutoHotkey v2 base file.
3. Put the new version and the exe's SHA-256 in `version.txt`.
4. Push the script, the exe and `version.txt` together to `main`.
