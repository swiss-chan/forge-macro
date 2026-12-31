; ============================================================
;  Ore picker: reads the forge menu, lets you build a recipe,
;  and adds those ores to the forge slots.
;
;  Screen positions here are pixels in a 2560 x 1417 game area
;  (a maximized window on a 1440p screen). RefGrab converts them
;  for other sizes, using g.k.
; ============================================================

global Ores := []            ; what the last scan found
global Recipe := []          ; [{id, q}], at most 4
global RecipeName := ""
global Working := false      ; a scan or add is running
global LoopOn := false       ; MainLoop is running
global OreDir := DataDir "\ores"
global Pick := 0
global LastScan := -1.0e9     ; when the ores were last read

global TILE_W := 102, TILE_H := 102, COL_STEP := 113, ROW_STEP := 117
global LIST_X := 1885, LIST_Y := 460, LIST_W := 562, LIST_H := 539
global VIEW_TOP := 11        ; the list itself starts this far down
global RARITIES := ["Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical", "Relic", "Divine", "Exotic"]

; What gets crafted. The number is how many ores the game shows as the target
; for each kind (weapons), or the count with the best odds (armor, from Game8).
global CRAFTS := Map(
    "Weapon", [["Dagger", 3], ["Straight Sword", 9], ["Axe", 18], ["Katana", 18], ["Sword and Shield", 18], ["Great Sword", 24], ["Spear", 24], ["Great Axe", 31]],
    "Armor", [["Light Helmet", 3], ["Light Leggings", 8], ["Light Chestplate", 10], ["Medium Helmet", 13], ["Medium Leggings", 17], ["Medium Chestplate", 21], ["Heavy Helmet", 26], ["Heavy Leggings", 30], ["Heavy Chestplate", 40]],
    "Golem", [])
global TAB_X := Map("Armor", 1985, "Weapon", 2178, "Golem", 2372), TAB_Y := 1058
global Craft := IniRead(IniPath, "Options", "Craft", "Weapon")
global Aim := IniRead(IniPath, "Options", "Aim", "")
if !CRAFTS.Has(Craft)
    Craft := "Weapon"

; ---------- reading the menu ----------
RefGrab(g, x, y, w, h) {
    x0 := Round(g.cx + (x - 1280) * g.k), y0 := Round(g.top + y * g.k)
    pw := Ceil(w * g.k) + 1, ph := Ceil(h * g.k) + 1
    Grab(x0, y0, pw, ph)
    p := Buffer(w * h * 4)
    if (g.k = 1) {
        loop h
            DllCall("RtlMoveMemory", "ptr", p.Ptr + (A_Index - 1) * w * 4, "ptr", Cap.bits + (A_Index - 1) * Cap.w * 4, "uptr", w * 4)
    } else {
        o := 0
        loop h {
            row := Cap.bits + Min(ph - 1, Round((A_Index - 1) * g.k)) * Cap.w * 4
            loop w {
                NumPut("uint", NumGet(row, Min(pw - 1, Round((A_Index - 1) * g.k)) * 4, "uint"), p, o)
                o += 4
            }
        }
    }
    return {p: p, w: w, h: h, x: x, y: y}
}

Hi(c) => Max(c & 0xFF, (c >> 8) & 0xFF, (c >> 16) & 0xFF)
Lo(c) => Min(c & 0xFF, (c >> 8) & 0xFF, (c >> 16) & 0xFF)

; The menu is open when tiles with readable amounts are where the list should be.
MenuOpen(g) {
    b := GrabList(g), tiles := FindTiles(b), ok := 0
    for t in tiles
        if (A_Index <= 10)
            ok += TileCount(b, t) > 0
    return ok >= 1 && ok * 2 >= Min(10, tiles.Length)
}

GrabList(g) => RefGrab(g, LIST_X, LIST_Y, LIST_W, LIST_H)

; Finds the tiles that are fully visible. Rows repeat at a fixed step, so look
; for the offset where bright borders sit right under dark gaps.
FindTiles(b) {
    c := []
    loop b.h {
        o := (A_Index - 1) * b.w, t := 0
        loop 5 {
            k := 8 + (A_Index - 1) * COL_STEP
            loop 4
                t += Hi(NumGet(b.p, (o + k + A_Index - 1) * 4, "uint"))
        }
        c.Push(t / 20)
    }
    best := 0, at := 0
    loop 117 {
        off := A_Index - 1, sum := 0, n := 0
        loop 6 {
            y := Round(off + ROW_STEP * (A_Index - 1))
            if (y < 12 || y + 4 > b.h)
                continue
            a := 0, d := 0
            loop 4
                a += c[y + A_Index] / 4
            loop 10
                d += c[y - 12 + A_Index] / 10
            sum += a - d, n++
        }
        if (n && sum / n > best)
            best := sum / n, at := off
    }
    out := []
    if (best < 30)
        return out
    loop 5 {
        y0 := Round(at + ROW_STEP * (A_Index - 1)), y := y0, jump := 0
        loop 7 {                                ; snap to the exact top edge
            k := y0 - 4 + A_Index
            if (k > 0 && k < b.h && c[k + 1] - c[k] > jump)
                jump := c[k + 1] - c[k], y := k
        }
        if (y + TILE_H > b.h)
            break
        if (y < VIEW_TOP)
            continue
        loop 5 {
            x := 4 + (A_Index - 1) * COL_STEP, t := 0
            loop 5 {
                yy := y + 36 + A_Index * 4
                loop 5
                    t += Hi(NumGet(b.p, (yy * b.w + x + 3 + A_Index) * 4, "uint"))
            }
            if (t / 25 > 23)
                out.Push({x: x, y: y})
        }
    }
    return out
}

; A coarse color picture of the ore itself, without its name, star or count.
Fingerprint(b, t) {
    f := []
    loop 7 {
        y := t.y + 24 + A_Index * 6
        loop 10
            f.Push(NumGet(b.p, (y * b.w + t.x + 1 + A_Index * 9) * 4, "uint") & 0xFFFFFF)
    }
    return f
}

FpDist(a, b) {
    d := 0
    for i, c in a {
        e := b[i]
        d += Abs((c & 0xFF) - (e & 0xFF)) + Abs(((c >> 8) & 0xFF) - ((e >> 8) & 0xFF)) + Abs((c >> 16) - (e >> 16))
    }
    return d / (a.Length * 3)
}

SameOre(a, b) => FpDist(a, b) < 9

TileRarity(b, t) {
    static known := Map("Epic", [113, 79, 137], "Legendary", [144, 112, 59], "Rare", [80, 113, 140], "Mythical", [116, 47, 48], "Uncommon", [79, 103, 74], "Relic", [149, 144, 42], "Divine", [74, 22, 140])
    r := 0, gr := 0, bl := 0
    loop 2 {
        y := t.y + A_Index - 1
        loop 7 {
            c := NumGet(b.p, (y * b.w + t.x + A_Index) * 4, "uint")
            r += (c >> 16) & 0xFF, gr += (c >> 8) & 0xFF, bl += c & 0xFF
        }
    }
    best := 60, name := ""
    for k, v in known {
        d := Abs(r / 14 - v[1]) + Abs(gr / 14 - v[2]) + Abs(bl / 14 - v[3])
        if (d < best)
            best := d, name := k
    }
    return name
}

; Brightness of the name area, 60 x 18, kept to recognise a tile again.
NamePixels(b, t) {
    v := []
    loop 18 {
        y := t.y + 5 + A_Index
        loop 60
            v.Push(Hi(NumGet(b.p, (y * b.w + t.x + 15 + A_Index) * 4, "uint")))
    }
    return v
}

SameName(a, b) {
    best := 0
    for dy in [0, -1, 1] {
        sa := sb := aa := bb := ab := n := 0
        loop 16 {
            i := A_Index * 60, j := (A_Index + dy) * 60
            loop 60 {
                p := a[i + A_Index], q := b[j + A_Index]
                sa += p, sb += q, aa += p * p, bb += q * q, ab += p * q, n++
            }
        }
        d := Sqrt(Max(1, aa - sa * sa / n) * Max(1, bb - sb * sb / n))
        best := Max(best, (ab - sa * sb / n) / d)
        if (best > 0.85)
            return true
    }
    return false
}

; The same pixels for a saved ore, read back from its picture file.
OreNamePixels(o) {
    if !o.HasOwnProp("np") {
        o.np := []
        f := FileRead(o.file, "RAW"), line := (TILE_W * 3 + 3) // 4 * 4
        loop 18 {
            y := 5 + A_Index
            loop 60 {
                k := 54 + (TILE_H - 1 - y) * line + (15 + A_Index) * 3
                o.np.Push(Max(NumGet(f, k, "uchar"), NumGet(f, k + 1, "uchar"), NumGet(f, k + 2, "uchar")))
            }
        }
    }
    return o.np
}

; A favorite's star covers the end of the name. Its middle is solid gold, which
; lettering never is.
HasStar(b, t) {
    n := 0
    loop 8 {
        y := t.y + 12 + A_Index
        loop 12 {
            c := NumGet(b.p, (y * b.w + t.x + 78 + A_Index) * 4, "uint")
            r := (c >> 16) & 0xFF, gr := (c >> 8) & 0xFF, bl := c & 0xFF
            n += r > 170 && r - gr > 25 && r - gr < 100 && gr - bl > 45
        }
    }
    return n >= 72          ; of 96
}

NameShapes() {
    static list := 0
    if list
        return list
    list := []
    for raw in OreRaw {
        f := StrSplit(raw, "|"), runs := []
        loop StrLen(f[4]) // 2
            runs.Push(Integer("0x" SubStr(f[4], A_Index * 2 - 1, 2)))
        list.Push({name: f[1], rarity: f[2], mult: f[3], runs: runs})
    }
    return list
}

; Compares the name on the tile with every known ore name.
ReadName(b, t, rarity) {
    edge := HasStar(b, t) ? 75 : 98
    strips := Map()
    score(shape, dx, dy) {
        key := dx "," dy
        if !strips.Has(key)
            strips[key] := NameStrip(b, t, dx, dy, edge)
        s := strips[key], ink := 0, n := 0, r := shape.runs, i := 1, sums := s.sums
        while (i < r.Length) {
            x0 := Max(4, r[i + 1]), x1 := Min(edge, r[i + 2])
            if (x1 > x0) {
                o := r[i] * 103
                ink += sums[o + x1 + 1] - sums[o + x0 + 1], n += x1 - x0
            }
            i += 3
        }
        return n && s.dev ? (ink - n * s.mean) / (Sqrt(n * (1 - n / s.n)) * s.dev) : 0
    }
    top := []
    for shape in NameShapes() {
        fine := (rarity = "") ? !(shape.rarity ~= "^(Uncommon|Rare|Epic|Legendary|Mythical|Relic|Divine)$") : shape.rarity = rarity
        v := Max(score(shape, 0, -1), score(shape, 0, 0), score(shape, 0, 1)) - (fine ? 0 : 0.12)
        i := top.Length + 1
        while (i > 1 && top[i - 1].v < v)
            i--
        if (i <= 30) {
            top.InsertAt(i, {v: v, shape: shape, off: fine ? 0 : 0.12})
            if (top.Length > 30)
                top.Pop()
        }
    }
    best := {v: 0, shape: 0}, second := 0
    for c in top {
        loop 9 {
            v := score(c.shape, Mod(A_Index - 1, 3) - 1, (A_Index - 1) // 3 - 1) - c.off
            c.v := Max(c.v, v)
        }
    }
    for c in top {
        if (c.v > best.v) {
            if (best.shape && best.shape.name != c.shape.name)
                second := best.v
            best := c
        } else if (!best.shape || c.shape.name != best.shape.name)
            second := Max(second, c.v)
    }
    return (best.v >= 0.42 && best.v - second >= 0.02) ? best.shape : 0
}

NameStrip(b, t, dx, dy, edge) {
    v := [], hist := []
    loop 256
        hist.Push(0)
    loop 18 {
        y := t.y + 5 + A_Index + dy
        loop TILE_W {
            x := A_Index - 1, k := Min(TILE_W - 1, Max(0, x + dx))
            h := (y >= 0 && y < b.h) ? Hi(NumGet(b.p, (y * b.w + t.x + k) * 4, "uint")) : 0
            v.Push(h)
            if (x >= 4 && x < edge)
                hist[h + 1]++
        }
    }
    n := 18 * (edge - 4), cut := 0, left := n * 0.03
    loop 256 {
        cut := 256 - A_Index, left -= hist[cut + 1]
        if (left <= 0)
            break
    }
    sums := [], total := 0, sq := 0, i := 1
    loop 18 {
        run := 0
        sums.Push(0)
        loop TILE_W {
            h := Min(v[i], cut), x := A_Index - 1, i++
            run += h
            sums.Push(run)
            if (x >= 4 && x < edge)
                total += h, sq += h * h
        }
    }
    mean := total / n
    return {sums: sums, mean: mean, dev: Sqrt(Max(0, sq - n * mean * mean)), n: n}
}

; ---------- reading numbers ----------
GlyphShapes() {
    static list := 0
    if !list {
        list := []
        for raw in GlyphRaw {
            f := StrSplit(raw, "|"), px := []
            loop 140
                px.Push(Integer("0x" SubStr(f[3], A_Index, 1)) / 15)
            list.Push({ch: f[1], ar: Number(f[2]), px: px})
        }
    }
    return list
}

; Finds every "x12" style number in a grab, from left to right.
ReadNumbers(b, x0, y0, w, h) {
    m := Buffer(w * h, 0)
    loop h {
        y := A_Index - 1
        loop w {
            x := A_Index - 1
            c := NumGet(b.p, ((y0 + y) * b.w + x0 + x) * 4, "uint"), lo_ := Lo(c)
            if (lo_ > 130 && Hi(c) - lo_ < 45)
                NumPut("uchar", 1, m, y * w + x)
        }
    }
    marks := []
    loop w {
        x := A_Index - 1
        loop h {
            y := A_Index - 1
            if (NumGet(m, y * w + x, "uchar") != 1)
                continue
            for blob in SplitWide(Blob_(m, w, h, x, y)) {
                bw := blob.x1 - blob.x0 + 1, bh := blob.y1 - blob.y0 + 1
                if (bh < 8 || bh > 21 || bw < 4 || bw > 16)
                    continue
                z := {x0: blob.x0, x1: blob.x1, y1: blob.y1, ch: ReadGlyph(blob, bw, bh)}
                i := marks.Length + 1
                while (i > 1 && marks[i - 1].x0 > z.x0)
                    i--
                marks.InsertAt(i, z)
            }
        }
    }
    nums := [], i := 1
    while (i <= marks.Length) {
        a := marks[i], i++
        if (a.ch != "x")
            continue
        s := "", e := a.x1
        while (i <= marks.Length && marks[i].ch != "x" && marks[i].x0 - e <= 7 && Abs(marks[i].y1 - a.y1) <= 4)
            s .= marks[i].ch, e := marks[i].x1, i++
        if (s != "")
            nums.Push(Integer(s))
    }
    return nums
}

; Digits that touch come out as one wide mark. Cut it at its thinnest column.
SplitWide(b) {
    wide := b.x1 - b.x0 + 1, tall := b.y1 - b.y0 + 1
    if (wide <= 16 || wide > 60 || tall < 8 || tall > 21)
        return [b]
    cols := Map()
    for o in b.pts
        x := Mod(o, b.w), cols[x] := cols.Get(x, 0) + 1
    cut := 0, least := 999, x := b.x0 + 7
    while (x <= b.x1 - 7) {
        n := cols.Get(x, 0)
        if (n < least)
            least := n, cut := x
        x++
    }
    a := [[], []]
    for o in b.pts
        a[Mod(o, b.w) <= cut ? 1 : 2].Push(o)
    out := []
    for pts in a {
        z := {pts: pts, w: b.w, x0: 9999, x1: 0, y0: 9999, y1: 0}
        for o in pts
            x := Mod(o, b.w), y := o // b.w, z.x0 := Min(z.x0, x), z.x1 := Max(z.x1, x), z.y0 := Min(z.y0, y), z.y1 := Max(z.y1, y)
        if pts.Length
            for q in SplitWide(z)
                out.Push(q)
    }
    return out
}

Blob_(m, w, h, sx, sy) {
    st := [sy * w + sx], pts := [], x0 := sx, x1 := sx, y0 := sy, y1 := sy
    NumPut("uchar", 2, m, sy * w + sx)
    while st.Length {
        o := st.Pop(), x := Mod(o, w), y := o // w
        pts.Push(o)
        x0 := Min(x0, x), x1 := Max(x1, x), y0 := Min(y0, y), y1 := Max(y1, y)
        loop 9 {
            nx := x + Mod(A_Index - 1, 3) - 1, ny := y + (A_Index - 1) // 3 - 1
            if (nx < 0 || ny < 0 || nx >= w || ny >= h)
                continue
            q := ny * w + nx
            if (NumGet(m, q, "uchar") = 1) {
                NumPut("uchar", 2, m, q)
                st.Push(q)
            }
        }
    }
    return {pts: pts, w: w, x0: x0, x1: x1, y0: y0, y1: y1}
}

; Stretches the mark onto a 10 x 14 grid and picks the closest character.
ReadGlyph(blob, bw, bh) {
    on := Map()
    for o in blob.pts
        on[o] := 1
    grid := []
    loop 14 {
        ya := (A_Index - 1) * bh / 14, yb := A_Index * bh / 14
        loop 10 {
            xa := (A_Index - 1) * bw / 10, xb := A_Index * bw / 10, t := 0
            y := Floor(ya)
            while (y < yb && y < bh) {
                hy := Min(yb, y + 1) - Max(ya, y), x := Floor(xa)
                while (x < xb && x < bw) {
                    if on.Has((blob.y0 + y) * blob.w + blob.x0 + x)
                        t += hy * (Min(xb, x + 1) - Max(xa, x))
                    x++
                }
                y++
            }
            grid.Push(t / ((yb - ya) * (xb - xa)))
        }
    }
    best := 9, ch := "?", ar := bw / bh
    for s in GlyphShapes() {
        d := 0
        for i, v in s.px
            d += Abs(v - grid[i])
        d := d / 140 + 0.25 * Abs(ar - s.ar)
        if (d < best)
            best := d, ch := s.ch
    }
    return ch
}

TileCount(b, t) {
    n := ReadNumbers(b, t.x + 38, t.y + 72, 62, 25)
    return n.Length ? n[n.Length] : 0
}

ReadSlots(g) {
    b := RefGrab(g, 935, 1032, 545, 44)
    return ReadNumbers(b, 0, 0, b.w, b.h)
}

; ---------- jobs: one at a time, never alongside the ring loop ----------
StartJob(fn) {
    global Working, Running
    if Working {
        Working := false          ; pressing it again cancels
        return
    }
    resume := Running
    Running := false, Working := true
    RefreshUI()
    go() {
        global Working, Running
        if LoopOn {                          ; let the ring loop finish first
            SetTimer(go, -30)
            return
        }
        msg := ""
        try
            msg := fn()
        catch as e {
            msg := "Something went wrong. It's in ForgeMacro.log."
            Log("job failed: " e.Message " (" e.What ", line " e.Line ")")
            try SavePicture()
        }
        if !Working
            msg := "Cancelled."
        Working := false
        if msg
            Log("finished: " msg)
        if (resume && !Running) {
            Running := true
            SetTimer(MainLoop, -10)
        }
        RefreshUI()
        if msg
            Status(msg)
    }
    SetTimer(go, -10)
}

FocusGame() {
    if !WinExist(WinMatch)
        throw Error("Roblox isn't open")
    WinActivate(WinMatch)
    WinWaitActive(WinMatch, , 2)
    Sleep 150
    return Geometry()
}

ListPrint(b) {
    out := [], y := 6
    while (y < b.h) {
        x := 7
        while (x < 450) {                   ; not the last column: the cursor can light it up
            out.Push(Hi(NumGet(b.p, (y * b.w + x) * 4, "uint")))
            x += 19
        }
        y += 11
    }
    return out
}

CraftFn(m) => (*) => SetCraft(m)

SetCraft(m) {
    global Craft, Aim
    if Working
        return
    if (Craft != m)
        Craft := m, Aim := ""
    IniWrite(Craft, IniPath, "Options", "Craft"), IniWrite(Aim, IniPath, "Options", "Aim")
    RefreshUI()
    if Pick
        DrawRecipe()
}

; Ores needed for the kind being aimed for, or 0.
AimCount() {
    for t in CRAFTS[Craft]
        if (t[1] = Aim)
            return t[2]
    return 0
}

AimMenu(*) {
    m := Menu()
    choose(name, count, *) {
        global Aim := name, JunkPer
        if Working
            return
        if count
            JunkPer := count
        IniWrite(Aim, IniPath, "Options", "Aim")
        SaveJunk()
        DrawRecipe()
        RefreshUI()
    }
    if !CRAFTS[Craft].Length {
        m.Add("No ore amounts known for golems yet", (*) => 0)
        m.Disable("1&")
    } else {
        m.Add("Anything", (*) => choose("", 0))
        for t in CRAFTS[Craft]
            m.Add(t[1] "`t" t[2] " ores", ChooseFn(choose, t[1], t[2]))
    }
    m.Show()
}

ChooseFn(f, name, count) => (*) => f(name, count)

; Which tab is lit in the forge menu, or "" when it can't tell.
CurrentTab(g) {
    best := "", top := 0, next := 0
    for name, x in TAB_X {
        b := RefGrab(g, x - 80, TAB_Y - 22, 160, 44), sum := 0, n := 0, i := 0
        while (i < b.w * b.h) {
            sum += Hi(NumGet(b.p, i * 4, "uint")), n++
            i += 7
        }
        v := sum / n
        if (v > top)
            next := top, top := v, best := name
        else
            next := Max(next, v)
    }
    return top > next * 1.5 ? best : ""
}

; Switches the forge menu to what should be crafted. Returns "" when it's on.
SelectCraft(g) {
    if (CurrentTab(g) = Craft)
        return ""
    ; ores already in the slots belong to the other tab
    Status("Switching to " Craft ".")
    loop 3 {
        MoveTo(Round(g.cx + (TAB_X[Craft] - 1280) * g.k), Round(g.top + TAB_Y * g.k))
        Sleep 180
        if (!Working || !WinActive(WinMatch))
            return "Stopped."
        ClickHere(65)
        t := Now()
        while (Now() - t < 1500) {
            Sleep 60
            if (CurrentTab(g) = Craft) {
                ParkCursor(g)
                Sleep 300
                StillList(g)
                return ""
            }
        }
    }
    return Fail(g, "Couldn't switch the forge to " Craft ". Is it unlocked?")
}

; Waits until the list stops moving.
StillList(g) {
    a := GrabList(g), pa := ListPrint(a)
    loop 25 {
        Sleep 60
        b := GrabList(g), pb := ListPrint(b)
        if SameView(pa, pb, 0.8)
            return b
        a := b, pa := pb
    }
    return b
}

; Rests in the gap between two columns, so no tile is highlighted.
ParkCursor(g) => MoveTo(Round(g.cx + (2222 - 1280) * g.k), Round(g.top + 739 * g.k))

; One wheel notch. False when the list didn't move, which means it hit the end.
; The game sometimes ignores the wheel until the mouse has moved over the list,
; so it nudges the cursor first, and tries again from on top of an ore.
Scroll(g, dir) {
    static onTile := false
    before := ListPrint(GrabList(g))
    loop 4 {
        if (A_Index = 3)
            onTile := !onTile           ; remember which spot works
        x := Round(g.cx + ((onTile ? 2392 : 2222) - 1280) * g.k), y := Round(g.top + 739 * g.k)
        MouseMove(x - 3, y, 0)
        Sleep 25
        MouseMove(x, y, 0)
        Sleep 35
        Send(dir > 0 ? "{WheelDown}" : "{WheelUp}")
        t := Now()
        while (Now() - t < 350) {
            Sleep 40
            if !SameView(before, ListPrint(GrabList(g)), 1.5) {
                if onTile
                    ParkCursor(g)
                return true
            }
        }
        if !Working
            break
    }
    ParkCursor(g)
    return false
}

; True when a row is still cut off at the bottom, so there is more to scroll to.
MoreBelow(b, tiles) {
    if !tiles.Length
        return false
    y := tiles[tiles.Length].y + ROW_STEP, t := 0
    if (y + 8 > b.h)
        return false
    loop 3 {
        yy := y + A_Index - 1
        loop 7
            t += Hi(NumGet(b.p, (yy * b.w + 4 + A_Index) * 4, "uint"))
    }
    return t / 21 > 80
}

ScrollTop(g) {
    ParkCursor(g)
    loop 80 {
        if (!Working || !Scroll(g, -1))
            break
    }
}

ScanOres() {
    global Ores, LastScan
    g := FocusGame()
    if (!g || !MenuOpen(g))
        return "Open the forge menu first, so the ore list is showing."
    Log("scan started, game area " g.cw " x " g.ch)
    Status("Scanning your ores.")
    ScrollTop(g)
    found := [], molds := [], stuck := false, skipped := false, first := true
    loop 120 {
        if (!Working || !(g := Geometry()))
            return "The scan was interrupted."
        b := StillList(g), overlap := false, fresh := []
        for t in FindTiles(b) {
            fp := Fingerprint(b, t), np := NamePixels(b, t), seen := false
            for o in found {
                ; two ores can share nearly the same art, so the name has to match too
                if (SameOre(o.fp, fp) && SameName(o.np, np)) {
                    seen := overlap := true
                    break
                }
            }
            for o in molds
                seen := seen || (SameOre(o.fp, fp) && SameName(o.np, np))
            if seen
                continue
            rar := TileRarity(b, t), shape := ReadName(b, t, rar)
            if (shape && shape.rarity = "None") {       ; a mold, not an ore
                molds.Push({fp: fp, np: np, name: shape.name})
                continue
            }
            fresh.Push({fp: fp, np: np, name: shape ? shape.name : "", rarity: shape ? shape.rarity : rar
                      , mult: shape ? shape.mult : "", have: TileCount(b, t), star: HasStar(b, t), pic: TilePicture(b, t)})
        }
        if (!first && fresh.Length && !overlap)
            skipped := true
        for o in fresh
            found.Push(o)
        first := false
        Status("Scanning your ores: " found.Length " found.")
        if !Scroll(g, 1) {
            stuck := MoreBelow(b, FindTiles(b))
            break
        }
    }
    if !Working
        return ""
    ; keep the ids of ores that were already known, so saved recipes still fit
    for o in found {
        o.id := o.name
        if (o.id = "") {
            for p in Ores
                if SameOre(p.fp, o.fp)
                    o.id := p.id
            if (o.id = "")
                o.id := "#" Format("{:06X}{:06X}", o.fp[24], o.fp[37])
        }
    }
    Ores := found, LastScan := Now()
    SaveOres()
    if stuck {
        Log("the list wouldn't scroll")
        try SavePicture()
    }
    Log("scan: " found.Length " ores" (skipped ? ", list jumped too far, some may be missing" : ""))
    ScrollTop(g)
    if Pick
        DrawPicker()
    return "Found " found.Length " ores." (stuck ? " The list wouldn't scroll, so some are missing." : skipped ? " Some may be missing." : "")
}

; Shows tile t's position in the current view, or scrolls until it turns up.
LocateOre(g, ore) {
    look() {
        b := StillList(g)
        for t in FindTiles(b) {
            if (SameOre(Fingerprint(b, t), ore.fp) && SameName(NamePixels(b, t), OreNamePixels(ore)))
                return {b: b, t: t}
        }
        return 0
    }
    ParkCursor(g)
    if (hit := look())
        return hit
    ScrollTop(g)
    loop 120 {
        if !Working
            return 0
        if (hit := look())
            return hit
        if !Scroll(g, 1)
            return 0
    }
    return 0
}

AddOres() {
    if !Recipe.Length
        return "Choose a recipe first."
    g := FocusGame()
    if (!g || !MenuOpen(g))
        return "Open the forge menu first, so the ore list is showing."
    err := SelectCraft(g)
    if (err = "")
        err := FillSlots(g, Recipe)
    return err != "" ? err : Working ? "Ores added. Press FORGE! when you're ready." : ""
}

; Puts the given ores into empty forge slots. Returns "" when the slots show
; exactly those amounts, otherwise what went wrong. short is set to the ore
; that ran out, if that's why it stopped before adding any of it.
FillSlots(g, items, &short := 0) {
    if ReadSlots(g).Length
        return "Take the ores out of the forge slots first, then try again."
    done := []
    for item in items {
        ore := OreById(item.id), label := OreLabel(ore, item.id)
        if !ore
            return Fail(g, label " isn't in your last scan.")
        Status("Looking for " label ".")
        hit := LocateOre(g, ore)
        if !Working
            return "Stopped."
        if !hit {
            short := ore, ore.have := 0
            return Fail(g, "Couldn't find " label " in your ore list.")
        }
        if (Junk.Has(item.id) && HasStar(hit.b, hit.t)) {      ; starred since the last scan
            short := ore, ore.star := true
            return Fail(g, label " is starred now, so it was left alone.")
        }
        have := TileCount(hit.b, hit.t)
        ; counts are only read reliably at the size this was measured at
        if (Abs(g.k - 1) < 0.01 && have) {
            ore.have := have
            if (have < item.q) {
                short := ore
                return Fail(g, "Not enough " label ". You need " item.q " and have " have ".")
            }
        }
        MoveTo(Round(g.cx + (LIST_X + hit.t.x + 51 - 1280) * g.k), Round(g.top + (LIST_Y + hit.t.y + 50) * g.k))
        Sleep 180
        done.Push(0)
        n := 0, tries := 0
        while (n < item.q) {
            if (!Working || !WinActive(WinMatch))
                return "Stopped. Check the slots before you forge."
            before := Join(ReadSlots(g))
            ClickHere(45)
            now_ := WaitSlots(g, before)
            if !now_ {
                if (++tries > 1)
                    return Fail(g, "Clicking " label " didn't add it.")
                continue
            }
            tries := 0, n++, done[done.Length] := n
            if (Sum(now_) != Sum(done) && n = 1) {
                Sleep 250
                if ((k := Sum(ReadSlots(g)) - Sum(done) + 1) > 1)
                    return Fail(g, "One click added " k " " label ", so it stopped.")
            }
            Status(label ": " n " of " item.q " added.")
        }
    }
    ParkCursor(g)
    Sleep 200
    nums := ReadSlots(g)
    Log("added: " Join(done) "  slots read: " Join(nums))
    return Join(nums) = Join(done) ? "" : "The slots don't show the right amounts. Check them before you forge."
}

; Waits for the slot numbers to change and settle.
WaitSlots(g, before) {
    t := Now(), last := ""
    while (Now() - t < 1000) {
        Sleep 30
        nums := ReadSlots(g), s := Join(nums)
        if (s != before && s = last)
            return nums
        last := s
    }
    return 0
}

Join(a) {
    s := ""
    for v in a
        s .= (A_Index > 1 ? "," : "") v
    return s
}

Sum(a) {
    s := 0
    for v in a
        s += v
    return s
}

; Stops an add and keeps a picture of the game window, to see what went wrong.
Fail(g, msg) {
    Log("add stopped: " msg "  slots: " Join(ReadSlots(g)))
    try SavePicture()
    return msg
}

; The game area exactly as it is on screen.
SavePicture() {
    if !(g := Geometry())
        return
    Grab(g.left, g.top, g.cw, g.ch)
    p := Buffer(g.cw * g.ch * 4)
    loop g.ch
        DllCall("RtlMoveMemory", "ptr", p.Ptr + (A_Index - 1) * g.cw * 4, "ptr", Cap.bits + (A_Index - 1) * Cap.w * 4, "uptr", g.cw * 4)
    SaveBmp(DataDir "\ForgeMacro-debug.bmp", p, g.cw, g.ch)
}

; ---------- pictures and files ----------
TilePicture(b, t) {
    p := Buffer(TILE_W * TILE_H * 4)
    loop TILE_H
        DllCall("RtlMoveMemory", "ptr", p.Ptr + (A_Index - 1) * TILE_W * 4, "ptr", b.p.Ptr + ((t.y + A_Index - 1) * b.w + t.x) * 4, "uptr", TILE_W * 4)
    return p
}

; Plain 24-bit bitmap. Screen grabs have no usable alpha, which some viewers
; would show as solid black.
SaveBmp(path, p, w, h) {
    line := (w * 3 + 3) // 4 * 4
    out := Buffer(54 + line * h, 0)
    NumPut("ushort", 0x4D42, "uint", out.Size, out)
    NumPut("uint", 54, out, 10)
    NumPut("uint", 40, "int", w, "int", h, "ushort", 1, "ushort", 24, out, 14)
    loop h {
        i := (A_Index - 1) * w * 4, o := 54 + (h - A_Index) * line
        loop w {
            c := NumGet(p, i, "uint")
            NumPut("ushort", c & 0xFFFF, "uchar", (c >> 16) & 0xFF, out, o)
            i += 4, o += 3
        }
    }
    f := FileOpen(path, "w")
    f.RawWrite(out)
    f.Close()
}

SaveOres() {
    DirCreate(OreDir)
    txt := ""
    for o in Ores {
        o.file := OreDir "\" A_Index ".bmp"
        if o.HasOwnProp("pic")
            SaveBmp(o.file, o.pic, TILE_W, TILE_H), o.DeleteProp("pic")
        hex := ""
        for c in o.fp
            hex .= Format("{:06X}", c)
        txt .= o.id "`t" o.name "`t" o.rarity "`t" o.mult "`t" o.have "`t" hex "`t" o.star "`n"
    }
    f := FileOpen(OreDir "\list.txt", "w", "UTF-8")
    f.Write(txt), f.Close()
}

LoadOres() {
    global Ores := [], Recipe, RecipeName
    if FileExist(OreDir "\list.txt") {
        loop parse FileRead(OreDir "\list.txt", "UTF-8"), "`n", "`r" {
            f := StrSplit(A_LoopField, "`t")
            if (f.Length < 6 || StrLen(f[6]) != 420)
                continue
            fp := []
            loop 70
                fp.Push(Integer("0x" SubStr(f[6], A_Index * 6 - 5, 6)))
            Ores.Push({id: f[1], name: f[2], rarity: f[3], mult: f[4], have: Integer(f[5]), fp: fp, star: f.Length > 6 && f[7] = "1", file: OreDir "\" A_Index ".bmp"})
        }
    }
    Recipe := ParseRecipe(IniRead(IniPath, "Recipe", "Now", ""))
    RecipeName := IniRead(IniPath, "Recipe", "Name", "")
    LoadJunk()
}

OreById(id) {
    for o in Ores
        if (o.id = id)
            return o
    return 0
}

OreLabel(o, id := "") => o ? (o.name != "" ? o.name : "Unnamed ore") : (SubStr(id, 1, 1) = "#" ? "Unnamed ore" : id)

ParseRecipe(s) {
    r := []
    loop parse s, "|"
        if RegExMatch(A_LoopField, "^(.+)\*(\d+)$", &m) && r.Length < 4
            r.Push({id: m[1], q: Integer(m[2])})
    return r
}

RecipeText(r) {
    s := ""
    for x in r
        s .= (A_Index > 1 ? "|" : "") x.id "*" x.q
    return s
}

RecipeTotal() {
    n := 0
    for x in Recipe
        n += x.q
    return n
}

KeepRecipe() {
    IniWrite(RecipeText(Recipe), IniPath, "Recipe", "Now")
    IniWrite(RecipeName, IniPath, "Recipe", "Name")
    RefreshUI()
}

SavedRecipes() {
    out := []
    loop 50 {
        s := IniRead(IniPath, "Recipes", "R" A_Index, "")
        if (s != "" && (p := InStr(s, ";")))
            out.Push({name: SubStr(s, 1, p - 1), text: SubStr(s, p + 1)})
    }
    return out
}

WriteSaved(list) {
    try IniDelete(IniPath, "Recipes")
    for r in list
        IniWrite(r.name ";" r.text, IniPath, "Recipes", "R" A_Index)
}

; ---------- picker window ----------
; Opening it with the forge menu on screen reads the ores right away.
OpenPicker(*) {
    global Pick
    detect := false
    if !Working
        try detect := (Now() - LastScan > 60000) && (g := Geometry()) && !LoopOn && MenuOpen(g)
    if Pick {
        Pick.win.Show()
        if detect
            DetectOres()
        return
    }
    w := Gui("-MaximizeBox", "Forge Macro: choose ores")
    w.BackColor := "1B1918"
    Pick := {win: w, row: 0, query: "", rarity: "", cells: [], slots: [], shown: [], marking: false}

    w.SetFont("s10 norm cF2EDE8", "Segoe UI")
    Pick.search := w.AddEdit("x16 y14 w230 h30 Background110F0E cF2EDE8")
    DllCall("SendMessage", "ptr", Pick.search.Hwnd, "uint", 0x1501, "ptr", 1, "wstr", "Search ores")   ; hint text
    Pick.search.OnEvent("Change", (c, *) => (Pick.query := c.Value, Pick.row := 0, DrawTiles()))
    Pick.rarBtn := Btn(w, "x254 y14 w130 h30", "Any rarity", "35302D", "s10 norm cF2EDE8", RarityMenu)
    Pick.scan := Btn(w, "x392 y14 w170 h30", "Detect again", "35302D", "s10 norm cF2EDE8", DetectOres)
    w.SetFont("s9 norm cB8AFA8")
    Pick.info := w.AddText("x16 y54 w546 h18", "")

    loop 20 {
        i := A_Index, x := 16 + Mod(i - 1, 5) * 111, y := 78 + (i - 1) // 5 * 128
        pic := w.AddPicture("x" x " y" y " w102 h100 Background262220")
        w.SetFont("s9 norm cC9C1BA")
        a := w.AddText("x" x " y" (y + 102) " w40 h18", "")
        w.SetFont("s9 bold cF0904F")
        q := w.AddText("x" (x + 40) " y" (y + 102) " w62 h18 Right", "")
        f := AddFn(i, 1)
        pic.OnEvent("Click", f), pic.OnEvent("DoubleClick", f)
        Pick.cells.Push({pic: pic, mult: a, q: q})
    }
    Btn(w, "x16 y594 w80 h30", "Up", "35302D", "s10 norm cF2EDE8", (*) => MoveRows(-4))
    Btn(w, "x102 y594 w80 h30", "Down", "35302D", "s10 norm cF2EDE8", (*) => MoveRows(4))
    w.SetFont("s9 norm cB8AFA8")
    Pick.rows := w.AddText("x194 y594 w368 h30 +0x200", "")

    x := 590
    w.SetFont("s14 bold cF2EDE8")
    w.AddText("x" x " y12 w90 h30", "Recipe")
    Pick.name := Btn(w, "x" (x + 90) " y14 w170 h30", "", "35302D", "s10 norm cF2EDE8", RecipeMenu)
    Btn(w, "x" (x + 268) " y14 w62 h30", "Clear", "35302D", "s10 norm cF2EDE8", (*) => SetRecipe([], ""))
    loop 4 {
        i := A_Index, y := 60 + (i - 1) * 66
        pic := w.AddPicture("x" x " y" y " w58 h57 Background262220")
        w.SetFont("s10 bold cF2EDE8")
        n := w.AddText("x" (x + 68) " y" (y + 8) " w136 h20", "")
        w.SetFont("s9 norm cC9C1BA")
        d := w.AddText("x" (x + 68) " y" (y + 29) " w136 h20", "")
        m := Btn(w, "x" (x + 208) " y" (y + 11) " w36 h36", "−", "35302D", "s13 norm cF2EDE8", SlotFn(i, -1))
        w.SetFont("s12 bold cF2EDE8")
        q := w.AddText("x" (x + 246) " y" (y + 11) " w46 h36 Center +0x200", "")
        p := Btn(w, "x" (x + 294) " y" (y + 11) " w36 h36", "+", "35302D", "s13 norm cF2EDE8", SlotFn(i, 1))
        Pick.slots.Push({pic: pic, name: n, note: d, q: q, plus: p, minus: m})
    }
    w.SetFont("s18 bold cF2EDE8")
    Pick.total := w.AddText("x" x " y334 w90 h34", "0")
    Pick.avg := w.AddText("x" (x + 100) " y334 w230 h34", "")
    w.SetFont("s9 norm cB8AFA8")
    w.AddText("x" x " y368 w90 h18", "ores")
    w.AddText("x" (x + 100) " y368 w230 h18", "multiplier (estimate)")
    w.SetFont("s10 norm cF2EDE8")
Pick.aim := Btn(w, "x" x " y398 w330 h28", "", "35302D", "s10 norm cF2EDE8", AimMenu)
    w.SetFont("s10 norm cF2EDE8")
    Pick.weapon := w.AddText("x" x " y432 w330 h20", "")
    Pick.stock := w.AddText("x" x " y454 w330 h22", "")

    w.SetFont("s10 norm cF2EDE8")
    Pick.junk := w.AddText("x" x " y484 w200 h30 +0x200", "")
    Pick.mark := Btn(w, "x" (x + 208) " y484 w122 h30", "Mark junk", "35302D", "s10 norm cF2EDE8", ToggleMarking)
    w.SetFont("s10 norm cF2EDE8")
    w.AddText("x" x " y524 w200 h30 +0x200", "Junk ores per forge")
    Btn(w, "x" (x + 208) " y524 w36 h30", "−", "35302D", "s13 norm cF2EDE8", (*) => ChangeJunkPer(-1))
    w.SetFont("s12 bold cF2EDE8")
    Pick.per := w.AddText("x" (x + 246) " y524 w46 h30 Center +0x200", "")
    Btn(w, "x" (x + 294) " y524 w36 h30", "+", "35302D", "s13 norm cF2EDE8", (*) => ChangeJunkPer(1))

    Btn(w, "x" x " y578 w130 h46", "Save recipe", "35302D", "s10 norm cF2EDE8", SaveRecipe)
    Btn(w, "x" (x + 138) " y578 w192 h46", "Use this recipe", "D9681D", "s10 bold cFFFFFF", (*) => Pick.win.Hide())
    w.OnEvent("Close", (*) => Pick.win.Hide())
    w.OnEvent("Escape", (*) => Pick.win.Hide())
    OnMessage(0x20A, PickWheel)
    DllCall("dwmapi\DwmSetWindowAttribute", "ptr", w.Hwnd, "int", 20, "int*", 1, "int", 4)
    DrawPicker()
    w.Show("w936 h640")
    if detect
        DetectOres()
}

; Reads the ores, then brings the picker back to the front.
DetectOres(*) {
    StartJob(DetectJob)
}

DetectJob() {
    msg := ScanOres()
    if Pick {
        Pick.win.Show()
        if (msg != "")
            Pick.info.Text := msg
    }
    return msg
}

AddFn(i, d) => (*) => ClickTile(i, d)
SlotFn(i, d) => (*) => (i <= Recipe.Length ? ChangeQty(Recipe[i].id, d) : 0)

PickWheel(wp, lp, msg, hwnd) {
    if (Pick && WinActive(Pick.win))
        MoveRows((wp << 32 >> 48) > 0 ? -1 : 1)
}

MoveRows(d) {
    last := Max(0, Ceil(Pick.shown.Length / 5) - 4), r := Max(0, Min(last, Pick.row + d))
    if (r != Pick.row) {
        Pick.row := r
        DrawTiles()
    }
}

ClickTile(i, d) {
    k := Pick.row * 5 + i
    if (k > Pick.shown.Length)
        return
    if Pick.marking
        ToggleJunk(Pick.shown[k])
    else
        ChangeQty(Pick.shown[k].id, d)
}

ChangeQty(id, d) {
    global RecipeName
    if Working
        return
    for i, r in Recipe {
        if (r.id = id) {
            r.q += d
            if (r.q < 1)
                Recipe.RemoveAt(i)
            RecipeName := "", KeepRecipe(), DrawPicker()
            return
        }
    }
    if (d < 1)
        return
    if Junk.Has(id) {
        Pick.info.Text := "That ore is marked as junk. Unmark it first."
        return
    }
    if (Recipe.Length >= 4) {
        Pick.info.Text := "A recipe can use up to 4 different ores."
        return
    }
    Recipe.Push({id: id, q: 1})
    RecipeName := "", KeepRecipe(), DrawPicker()
}

SetRecipe(r, name) {
    global Recipe, RecipeName
    if Working
        return
    Recipe := r, RecipeName := name
    KeepRecipe()
    DrawPicker()
}

RarityMenu(*) {
    m := Menu()
    pickOne(name, *) {
        Pick.rarity := name = "Any rarity" ? "" : name, Pick.row := 0
        Pick.rarBtn.Text := name
        DrawTiles()
    }
    m.Add("Any rarity", pickOne)
    for r in RARITIES
        m.Add(r, pickOne)
    m.Show()
}

RecipeMenu(*) {
    list := SavedRecipes(), m := Menu()
    if !list.Length {
        m.Add("No saved recipes yet", (*) => 0)
        m.Disable("No saved recipes yet")
    }
    for r in list
        m.Add(r.name, LoadFn(r))
    if (RecipeName != "") {
        m.Add()
        m.Add("Delete saved recipe: " RecipeName, (*) => ForgetRecipe(RecipeName))
    }
    m.Show()
}

LoadFn(r) => (*) => SetRecipe(ParseRecipe(r.text), r.name)

ForgetRecipe(name) {
    global RecipeName
    keep := []
    for r in SavedRecipes()
        if (r.name != name)
            keep.Push(r)
    WriteSaved(keep)
    RecipeName := ""
    KeepRecipe(), DrawPicker()
}

SaveRecipe(*) {
    global RecipeName
    if !Recipe.Length {
        Pick.info.Text := "Add some ores before saving."
        return
    }
    Pick.win.Opt("+OwnDialogs")
    a := InputBox("Name this recipe:", "Save recipe", "w300 h110", RecipeName)
    name := Trim(RegExReplace(a.Value, "[;|=\r\n]", " "))
    if (a.Result != "OK" || name = "")
        return
    list := []
    for r in SavedRecipes()
        if (r.name != name)
            list.Push(r)
    list.Push({name: name, text: RecipeText(Recipe)})
    WriteSaved(list)
    RecipeName := name
    KeepRecipe(), DrawPicker()
}

DrawPicker() {
    DrawTiles()
    DrawRecipe()
}

DrawTiles() {
    shown := []
    for o in Ores
        if ((Pick.rarity = "" || o.rarity = Pick.rarity) && (Pick.query = "" || InStr(o.name, Pick.query)))
            shown.Push(o)
    Pick.shown := shown
    Pick.row := Max(0, Min(Pick.row, Ceil(shown.Length / 5) - 4))
    for i, c in Pick.cells {
        k := Pick.row * 5 + i
        if (k > shown.Length) {
            c.pic.Visible := false, c.mult.Text := "", c.q.Text := ""
            continue
        }
        o := shown[k], n := 0
        for r in Recipe
            if (r.id = o.id)
                n := r.q
        try c.pic.Value := "*w102 *h100 " o.file
        c.pic.Visible := true
        c.mult.Text := o.mult = "" ? "" : o.mult = "mix" ? "mix" : o.mult "x"
        c.q.SetFont(Junk.Has(o.id) ? "cFF9A8A" : "cF0904F")
        c.q.Text := Junk.Has(o.id) ? "junk" : n ? "using " n : ""
    }
    Pick.info.Text := Pick.marking ? "Click ores to mark or unmark them as junk." : Ores.Length ? "Click an ore to add one. Counts are from your last scan." : "Open the forge menu in Roblox, then press Detect again."
    total := Ceil(shown.Length / 5)
    Pick.rows.Text := !Ores.Length ? "" : !shown.Length ? "No ores match." : shown.Length " ores, rows " (Pick.row + 1) " to " Min(total, Pick.row + 4) " of " total
}

DrawRecipe() {
    kinds := 0, left := 0
    for o in Ores
        if Junk.Has(o.id)
            kinds++, left += o.have
    Pick.junk.Text := kinds ? "Junk: " kinds (kinds = 1 ? " ore type, " : " ore types, ") left " left" : "No junk marked"
    Pick.per.Text := JunkPer
    Pick.mark.Text := Pick.marking ? "Done" : "Mark junk"
    Pick.mark.Opt("Background" (Pick.marking ? "A33A2E" : "35302D"))
    Pick.mark.Redraw()
    total := RecipeTotal(), sum := 0, known := 0, unread := false, forges := 9999
    for i, s in Pick.slots {
        on := i <= Recipe.Length
        for c in [s.pic, s.plus, s.minus, s.q]
            c.Visible := on
        if !on {
            s.name.Text := "Empty slot", s.note.Text := ""
            continue
        }
        r := Recipe[i], o := OreById(r.id), have := o ? o.have : 0
        if o
            try s.pic.Value := "*w58 *h57 " o.file
        s.name.Text := OreLabel(o, r.id)
        s.q.Text := r.q
        s.note.Text := Round(r.q / total * 100) "%, you have " have
        s.note.SetFont(have < r.q ? "cFF9A8A" : "cC9C1BA")
        forges := Min(forges, have // r.q)
        if (o && IsNumber(o.mult))
            sum += r.q * o.mult, known += r.q
        else
            unread := true
    }
    Pick.name.Text := RecipeName != "" ? RecipeName : "Saved recipes"
    Pick.total.Text := total
    Pick.avg.Text := total && !unread ? Format("{:.2f}x", sum / known) : "-"
    Pick.aim.Text := Craft ": " (AimCount() ? Aim ", " AimCount() " ores" : "anything") "  (change)"
    need := AimCount(), best := "", next := ""
    for t in CRAFTS[Craft] {
        if (total >= t[2])
            best := t[1]
        else if (next = "")
            next := t[1] " at " t[2] "."
    }
    Pick.weapon.Text := need ? (total >= need ? "Enough ores for that." : "Your recipe has " total " of " need " ores.")
        : total < 3 ? "Forging needs at least 3 ores." : best = "" ? "" : "Best odds up to " best ". " (next != "" ? "Next: " next : "")
    Pick.stock.Text := total < 3 ? "" : forges ? "Your ores cover " forges (forges = 1 ? " forge." : " forges.") : "You don't have enough ores for this."
    Pick.stock.SetFont(forges ? "c8FD79A" : "cFFB27D")
}
