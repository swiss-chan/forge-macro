; ============================================================
;  Auto forge: repeats a recipe, or uses up ores marked as junk.
;  It reads your ores first, and shows what it will use before
;  the first run. It checks the slots before every FORGE!.
; ============================================================

global Junk := Map()         ; ore id -> true
global JunkPer := 3          ; ores to put in each junk forge
global ForgeLimit := 1       ; 0 = as many as the ores allow
global UseJunk := IniRead(IniPath, "Options", "Use", "Recipe") = "Junk"
global Confirmed := ""       ; the plan that was last agreed to

LoadJunk() {
    global Junk := Map(), JunkPer, ForgeLimit
    loop parse IniRead(IniPath, "Junk", "Ores", ""), "|"
        if (A_LoopField != "")
            Junk[A_LoopField] := true
    JunkPer := Max(3, Min(60, Integer(IniRead(IniPath, "Junk", "PerForge", "3"))))
    ForgeLimit := Max(0, Min(99, Integer(IniRead(IniPath, "Options", "ForgeLimit", "1"))))
}

SaveJunk() {
    s := ""
    for id in Junk
        s .= (A_Index > 1 ? "|" : "") id
    IniWrite(s, IniPath, "Junk", "Ores")
    IniWrite(JunkPer, IniPath, "Junk", "PerForge")
}

ToggleMarking(*) {
    Pick.marking := !Pick.marking
    DrawPicker()
}

ToggleJunk(o) {
    if Working
        return
    if Junk.Has(o.id) {
        Junk.Delete(o.id)
    } else {
        why := o.star ? "That ore is starred in the game, so it can't be junk. Unstar it and scan again." : ""
        for r in Recipe
            if (r.id = o.id)
                why := "That ore is in your recipe. Take it out first."
        if (why != "") {
            Pick.info.Text := why
            return
        }
        Junk[o.id] := true
    }
    SaveJunk()
    DrawPicker()
    RefreshUI()
}

ChangeJunkPer(d) {
    global JunkPer := Max(3, Min(60, JunkPer + d)), Aim
    if (Aim != "" && JunkPer != AimCount()) {
        Aim := ""
        IniWrite("", IniPath, "Options", "Aim")
    }
    SaveJunk()
    DrawRecipe()
    RefreshUI()
}

; 1 to 99, and below 1 is "Max": keep going until the ores run out.
ChangeLimit(d) {
    global ForgeLimit := Max(0, Min(99, ForgeLimit + d))
    IniWrite(ForgeLimit, IniPath, "Options", "ForgeLimit")
    RefreshUI()
}

; Picks the ores for one junk forge: small stacks first, so leftovers get used,
; and the biggest stack last, so four types are always enough to fill it.
; stock is [{id, n}]. Returns [] when fewer than 3 ores are left.
JunkMix(stock, per) {
    list := []
    for s in stock {
        if (s.n < 1)
            continue
        i := list.Length + 1
        while (i > 1 && list[i - 1].n > s.n)
            i--
        list.InsertAt(i, s)
    }
    mix := [], need := per
    while (need > 0 && list.Length && mix.Length < 4) {
        s := mix.Length = 3 ? list.Pop() : list.RemoveAt(1)
        q := Min(need, s.n)
        mix.Push({id: s.id, q: q}), need -= q
    }
    return per - need >= 3 ? mix : []
}

JunkStock() {
    out := []
    for o in Ores
        if (Junk.Has(o.id) && !o.star && o.have > 0)
            out.Push({id: o.id, n: o.have})
    return out
}

; How many forges the last scan's counts allow.
CountForges(junk) {
    n := 0
    if !junk {
        n := Recipe.Length ? 9999 : 0
        for r in Recipe
            n := Min(n, (o := OreById(r.id)) ? o.have // r.q : 0)
        return n
    }
    stock := JunkStock()
    while (n < 9999 && (mix := JunkMix(stock, JunkPer)).Length) {
        for m in mix
            for s in stock
                if (s.id = m.id)
                    s.n -= m.q
        n++
    }
    return n
}

SetUseJunk(on) {
    global UseJunk
    if Working
        return
    UseJunk := on
    IniWrite(on ? "Junk" : "Recipe", IniPath, "Options", "Use")
    RefreshUI()
}

; One line for the panel.
PlanText() {
    if UseJunk
        return Junk.Count ? Junk.Count (Junk.Count = 1 ? " junk ore" : " junk ores") ", " JunkPer " per forge" : "No junk marked yet"
    n := RecipeTotal()
    return n ? (RecipeName != "" ? RecipeName ", " : "") n (n = 1 ? " ore" : " ores") : "No recipe yet"
}

; Everything that decides what gets used and what happens to the items.
PlanKey() {
    s := Mode "/" Craft "/" After "/" ForgeLimit "/" (UseJunk ? "junk " JunkPer : "recipe " RecipeText(Recipe))
    if UseJunk
        for id in Junk
            s .= "|" id
    return s
}

StartCrafting() {
    if (UseJunk ? !Junk.Count : !Recipe.Length)
        return Status(UseJunk ? "Mark some junk first, under Choose ores." : "Choose a recipe first, under Choose ores.")
    if (!UseJunk && RecipeTotal() < 3)
        return Status("Forging needs at least 3 ores.")
    StartJob(CraftJob)
}

CraftJob() {
    global Confirmed
    junk := UseJunk
    g := FocusGame()
    if (!g || !MenuOpen(g))
        return "Open the forge menu first, so the ore list is showing."
    if ((err := SelectCraft(g)) != "")
        return err
    if (Now() - LastScan > 60000) {
        seen := LastScan, msg := ScanOres()
        if !Working
            return ""
        if (LastScan = seen)
            return msg
    }
    can := CountForges(junk), names := ""
    if junk {
        for s in JunkStock()
            names .= "`n   " OreLabel(OreById(s.id), s.id) " (" s.n ")"
    } else {
        for r in Recipe
            names .= "`n   " r.q " " OreLabel(OreById(r.id), r.id)
    }
    if !can
        return junk ? "There isn't enough junk left to forge." : "You don't have enough ores for that recipe."
    times := ForgeLimit ? Min(ForgeLimit, can) : can
    if (Confirmed != PlanKey()) {
        item := After = "Delete" ? "Every finished item will be DELETED." : After = "Keep" ? "Every finished item will be kept." : "It will wait for you to choose what happens to each item."
        text := "Craft: " Craft (AimCount() ? ", aiming for " Aim : "") "`n`nForge " (times = 1 ? "once" : "up to " times " times") (junk ? ", using up " JunkPer " junk ores at a time from:" : ", each time using:") names
            . "`n`n" item "`n`nThe ores can't be recovered. Fast Forge must be on. F6 stops it."
        if (MsgBox(text, "Forge Macro", "OKCancel Icon? Default2 262144") != "OK")
            return "Nothing was forged."
        if !Working
            return ""
        Confirmed := PlanKey()
    }
    return AutoForge(junk, times)
}

AutoForge(junk, times) {
    g := FocusGame()
    if (!g || !MenuOpen(g))
        return "Open the forge menu first, so the ore list is showing."
    if ((err := SelectCraft(g)) != "")
        return err
    made := 0, retries := 0
    while (made < times && Working) {
        items := junk ? JunkMix(JunkStock(), JunkPer) : Recipe
        if !items.Length
            break
        short := 0
        err := SelectCraft(g)               ; the menu may come back on another tab
        if (err = "")
            err := FillSlots(g, items, &short)
        if !Working
            return ""
        if (err != "") {
            ; the scan was out of date: plan again, but only while the slots are still empty
            if (junk && short && ++retries < 20 && !ReadSlots(g).Length)
                continue
            return AutoSummary(made) " " err
        }
        err := ForgeOnce(g, made + 1, times)
        if (err != "") {
            if !Working
                return ""
            return AutoSummary(made) " " err
        }
        made++, retries := 0
        for m in items
            if (o := OreById(m.id))
                o.have := Max(0, o.have - m.q)
        SaveOres()
        if Pick
            DrawPicker()
        Log("auto forge " made " of " times " done")
        if !(g := Geometry())
            g := FocusGame()
    }
    return Working ? AutoSummary(made) (made < times ? " No more ores to use." : " All done.") : ""
}

AutoSummary(n) => "Forged " n (n = 1 ? " time." : " times.")

; Presses FORGE!, plays the minigame, deals with the item, and waits for the
; menu to come back. Returns "" when all of that worked.
ForgeOnce(g, nth, times) {
    global RingsNow, MoldDone
    tag := "Forge " nth " of " times ": "
    menu := MenuPrint(g)
    MoveTo(g.cx, Round(g.top + 1180 * g.s))
    Sleep 180
    if (!Working || !WinActive(WinMatch))
        return "Stopped before pressing FORGE!."
    RingsNow := 0
    ClickHere(65)
    t := Now()
    while SameView(menu, MenuPrint(g)) {
        if (Now() - t > 4000)
            return Fail(g, "FORGE! didn't start. Is Fast Forge on?")
        if !Working
            return "Stopped."
        Sleep 80
    }
    Status(tag "waiting for the mold.")
    Sleep 1200
    a := MenuPrint(g)
    while (Working && Now() - t < 8000) {
        Sleep 150
        b := MenuPrint(g)
        if SameView(a, b, 1.5)
            break
        a := b
    }
    if BreakMold
        HammerMold("auto")
    Status(tag "clicking the rings.")
    target := RefTarget * g.s, t := Now()
    loop {
        if !Working
            return "Stopped."
        if (Now() - t > 60000)
            return Fail(g, RingsNow ? "The results screen didn't show up." : "No rings showed up. Is Fast Forge on?")
        if !(g := Geometry()) {
            Status("Paused: click into Roblox to continue.")
            Sleep 200
            g := {s: 1, cx: 0, top: 0}
            continue
        }
        if (ring := FindRing(g)) {
            target := TrackRing(g, ring, target)
            continue
        }
        if (BreakMold && !RingsNow && MoldDone && Now() - MoldDone > 8000) {
            HammerMold("no rings yet")
            MoldDone := 0
        }
        if (RingsNow && Now() - LastRing > 3000) {
            if (After = "Ask") {
                if ResultButtons(g) {
                    Sleep 600
                    SaveItem(g)
                    Status(tag "choose what to do with the item.")
                    t0 := Now()
                    while (Working && After = "Ask" && (!(g := Geometry()) || ResultButtons(g))) {
                        if (Now() - t0 > 300000)
                            return "It waited 5 minutes for you to choose."
                        Sleep 200
                    }
                    if (After = "Ask")
                        break
                    t := Now()
                    continue
                }
            } else if FinishItem(g)
                break
        }
        Sleep 5
    }
    Status(tag "waiting for the forge menu.")
    t := Now()
    while (Working && Now() - t < 25000) {
        Sleep 250
        if ((g := Geometry()) && MenuOpen(g) && !ReadSlots(g).Length) {
            Sleep 500
            if (MenuOpen(g) && !ReadSlots(g).Length)
                return ""
        }
    }
    if !Working
        return "Stopped."
    g := FocusGame()
    return g ? Fail(g, "The forge menu didn't come back.") : "The forge menu didn't come back."
}
