#Requires AutoHotkey v2.0
#SingleInstance Force
;@Ahk2Exe-SetName Forge Macro
;@Ahk2Exe-SetDescription Forge Macro
;@Ahk2Exe-SetVersion 1.3.0
;@Ahk2Exe-SetMainIcon icon.ico
; ============================================================
;  The Forge - hammering minigame macro (Fast Forge)
;
;  F6   start / stop
;  F7   click 5 ms earlier   (use if you hit too late)
;  F8   click 5 ms later     (use if you hit too early)
;  F9   add the chosen recipe to the forge slots
;  F10  quit (or close the panel)
;
;  It only reads the screen and moves/clicks the mouse.
;  It only presses FORGE! during an auto forge that you start and
;  confirm. It only presses Accept or the trash
;  button if you pick Keep or Delete under "Finished item".
;  It only clicks while Roblox is the active window.
; ============================================================

global Version    := "1.3.0"   ; keep in step with SetVersion above and version.txt
global UpdateUrl  := "https://raw.githubusercontent.com/swiss-chan/forge-macro/main/"

; ---------- settings ----------
global WinMatch   := "ahk_exe RobloxPlayerBeta.exe"
global RefHeight  := 1408     ; window height the numbers below were measured at
global RefTarget  := 75       ; ring radius (px) when it overlaps the inner circle
global WhiteMin   := 225      ; how white a pixel must be to count as the ring
global DataDir    := A_ScriptDir "\ForgeMacro data"      ; everything the app saves
global IniPath    := DataDir "\ForgeMacro.ini"
global LogPath    := DataDir "\ForgeMacro.log"
; ------------------------------

CloseOtherCopies()
PrepareDataDir()

DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
DllCall("winmm\timeBeginPeriod", "uint", 1)
ProcessSetPriority "High"
CoordMode "Mouse", "Screen"
CoordMode "ToolTip", "Screen"
SendMode "Event"
SetMouseDelay -1
SetDefaultMouseSpeed 0

global Running := false
global OffsetMs := Integer(IniRead(IniPath, "Timing", "OffsetMs", "0"))
global BreakMold := IniRead(IniPath, "Options", "BreakMold", "1") = "1"
global UI := 0
#Include ores.ahk
#Include picker.ahk
#Include auto.ahk
; What to do with the finished item: Ask, Keep or Delete. Delete is never
; remembered, so it can't still be on by accident the next time you start.
global After := IniRead(IniPath, "Options", "After", "Ask") = "Keep" ? "Keep" : "Ask"
global RingsNow := 0, LastRing := 0
; Minigame: you forge, the macro plays the hammering part.
; Crafting: the macro adds ores, forges, plays, and repeats.
global Mode := IniRead(IniPath, "Options", "Mode", "Minigame") = "Crafting" ? "Crafting" : "Minigame"
global ForgeAt := 0         ; when FORGE! was last pressed
global Cap := {dc: 0, bmp: 0, bits: 0, w: 0, h: 0, x: 0, y: 0, gw: 0, gh: 0}

LoadOres()
BuildUI()
CheckForUpdate()

F6::Toggle()
F7::Nudge(-5)
F8::Nudge(5)
F9::StartJob(AddOres)
F10::ExitApp

; Notice (without blocking) when you press the FORGE! button.
#HotIf Running && BreakMold
~LButton:: {
    global ForgeAt
    if !(g := Geometry())
        return
    MouseGetPos(&mx, &my)
    if (Abs(mx - g.cx) < 300 * g.s && my > g.top + 1105 * g.s && my < g.top + 1255 * g.s)
        ForgeAt := Now()
}
#HotIf

; True while the macro should keep playing: normal mode, or an auto forge.
Active() => Running || Working

Toggle(*) {
    global Running, Working
    if Working {                    ; stop a scan or add instead
        Working := false
        return
    }
    if (Mode = "Crafting" && !Running) {
        StartCrafting()
        return
    }
    Running := !Running
    if Running {
        if WinExist(WinMatch)
            WinActivate(WinMatch)
        SetTimer(MainLoop, -10)
    }
    RefreshUI()
}

ModeFn(m) => (*) => SetMode(m)

SetMode(m) {
    global Mode, Running
    if (Working || Mode = m)
        return
    Running := false, Mode := m
    IniWrite(Mode, IniPath, "Options", "Mode")
    RefreshUI()
}

Nudge(d) {
    global OffsetMs := Max(-150, Min(150, OffsetMs + d))
    IniWrite(OffsetMs, IniPath, "Timing", "OffsetMs")
    RefreshUI()
}

SetAfter(mode) {
    global After := mode
    IniWrite(mode = "Keep" ? "Keep" : "Ask", IniPath, "Options", "After")
    RefreshUI()
}

ToggleMold(*) {
    global BreakMold := !BreakMold
    IniWrite(BreakMold, IniPath, "Options", "BreakMold")
    RefreshUI()
}

; ---------- updates ----------
; Only the .exe updates itself. version.txt in the repo holds the newest version
; on line 1 and the SHA-256 of ForgeMacro.exe on line 2.
CheckForUpdate() {
    if !A_IsCompiled
        return
    old := DataDir "\previous version.exe"
    for left in [old, A_ScriptFullPath ".old"] {    ; left behind by the last update
        loop 10 {
            if !FileExist(left)
                break
            try FileDelete(left)
            catch
                Sleep 200
        }
    }
    if (A_Args.Length && A_Args[1] = "/updated") {
        Status("Updated to version " Version ".")
        return
    }
    Status("Checking for updates.")
    new := DataDir "\download.tmp"
    try {
        info := StrSplit(Trim(Fetch("version.txt", 4000).ResponseText, " `r`n`t"), "`n", " `r`t")
        if (info.Length < 2 || !RegExMatch(info[1], "^\d+(\.\d+)+$") || VerCompare(info[1], Version) <= 0) {
            RefreshUI()
            return
        }
        Status("Downloading version " info[1] ".")
        body := Fetch("ForgeMacro.exe", 30000).ResponseBody
        size := body.MaxIndex() + 1
        data := NumGet(ComObjValue(body), 8 + A_PtrSize, "ptr")
        if (Sha256(data, size) != StrLower(info[2]))
            throw Error("the download didn't match")
        f := FileOpen(new, "w")
        f.RawWrite(data, size)
        f.Close()
        SavePos()
        FileMove(A_ScriptFullPath, old, true)   ; Windows lets a running exe be renamed
        try {
            FileMove(new, A_ScriptFullPath, true)
            Run('"' A_ScriptFullPath '" /updated')
        } catch as e {
            FileMove(old, A_ScriptFullPath, true)
            throw e
        }
        ExitApp
    } catch as e {
        try FileDelete(new)
        Log("update check failed: " e.Message)
        RefreshUI()
        Status("Couldn't check for updates. Still works as normal.")
    }
}

Fetch(name, timeout) {
    q := ComObject("WinHttp.WinHttpRequest.5.1")
    q.SetTimeouts(3000, 3000, 3000, timeout)
    q.Open("GET", UpdateUrl name "?t=" A_NowUTC, false)
    q.SetRequestHeader("Cache-Control", "no-cache")
    q.Send()
    if (q.Status != 200)
        throw Error("server answered " q.Status)
    return q
}

Sha256(ptr, size) {
    DllCall("bcrypt\BCryptOpenAlgorithmProvider", "ptr*", &alg := 0, "str", "SHA256", "ptr", 0, "uint", 0)
    DllCall("bcrypt\BCryptCreateHash", "ptr", alg, "ptr*", &h := 0, "ptr", 0, "uint", 0, "ptr", 0, "uint", 0, "uint", 0)
    DllCall("bcrypt\BCryptHashData", "ptr", h, "ptr", ptr, "uint", size, "uint", 0)
    out := Buffer(32), hex := ""
    DllCall("bcrypt\BCryptFinishHash", "ptr", h, "ptr", out, "uint", 32, "uint", 0)
    DllCall("bcrypt\BCryptDestroyHash", "ptr", h)
    DllCall("bcrypt\BCryptCloseAlgorithmProvider", "ptr", alg, "uint", 0)
    loop 32
        hex .= Format("{:02x}", NumGet(out, A_Index - 1, "uchar"))
    return hex
}

; Makes the data folder and moves in files that versions up to 1.2.0 kept
; beside the app.
PrepareDataDir() {
    try DirCreate(DataDir)
    for name in ["ForgeMacro.ini", "ForgeMacro.log", "ForgeMacro-debug.bmp"] {
        from := A_ScriptDir "\" name
        if !FileExist(from)
            continue
        try {
            if FileExist(DataDir "\" name)
                FileDelete(from)            ; an old copy, already moved once
            else
                FileMove(from, DataDir "\" name)
        }
    }
    ; only a folder this app made has a list.txt in it
    if (FileExist(A_ScriptDir "\ores\list.txt") && !DirExist(DataDir "\ores"))
        try DirMove(A_ScriptDir "\ores", DataDir "\ores")
}

; #SingleInstance only covers the same file. This also closes copies that were
; renamed or run from another folder, so the newest one is always the only one.
CloseOtherCopies() {
    DetectHiddenWindows true
    pids := Map()
    for id in WinGetList("ahk_class AutoHotkey")
        try if RegExMatch(WinGetTitle(id), "i)\\ForgeMacro[^\\]*\.(ahk|exe)\b")
            pids[WinGetPID(id)] := 1
    for id in WinGetList("Forge Macro ahk_class AutoHotkeyGUI")
        try pids[WinGetPID(id)] := 1
    me := DllCall("GetCurrentProcessId", "uint")
    for pid in pids {
        if (pid = me)
            continue
        try PostMessage(0x10, 0, 0, , "ahk_class AutoHotkey ahk_pid " pid)   ; ask it to close
        if ProcessWaitClose(pid, 2) {
            MsgBox("Another copy of Forge Macro is still open and couldn't be closed.`n`nClose it, then run this one again.", "Forge Macro", "Icon!")
            ExitApp
        }
    }
    DetectHiddenWindows false
}

; ---------- control panel ----------
BuildUI() {
    global UI := {status: "", rings: 0}
    ; E0x08000000 = clicking the panel does not take focus from Roblox
    w := Gui("+AlwaysOnTop -MaximizeBox -MinimizeBox +E0x08000000", "Forge Macro " Version)
    w.BackColor := "1B1918"
    w.MarginX := 14, w.MarginY := 12
    UI.win := w

    w.SetFont("s12 bold cF2EDE8", "Segoe UI")
    UI.state := w.AddText("x14 y12 w232", "Stopped")
    w.SetFont("s9 norm cA79F98")
    UI.detail := w.AddText("x14 y+2 w232 h32", "")

    UI.mode := Map()
    UI.mode["Minigame"] := Btn(w, "x14 y+6 w112 h32", "Auto minigame", "35302D", "s9 bold cF2EDE8", ModeFn("Minigame"))
    UI.mode["Crafting"] := Btn(w, "x134 yp w112 h32", "Auto crafting", "35302D", "s9 bold cF2EDE8", ModeFn("Crafting"))
    UI.start := Btn(w, "x14 y+8 w232 h34", "Start  (F6)", "D9681D", "s10 bold cFFFFFF", Toggle)

    w.SetFont("s9 norm cA79F98")
    w.AddText("x14 y+14 w120", "Click timing")
    w.SetFont("s9 bold cF2EDE8")
    UI.offset := w.AddText("x134 yp w112 Right", "")
    Btn(w, "x14 y+6 w112 h28", "Earlier  (F7)", "35302D", "s9 norm cF2EDE8", (*) => Nudge(-5))
    Btn(w, "x134 yp w112 h28", "Later  (F8)", "35302D", "s9 norm cF2EDE8", (*) => Nudge(5))

    w.SetFont("s9 norm cA79F98")
    w.AddText("x14 y+14 w120 h26 +0x200", "Break the mold")
    UI.mold := Btn(w, "x174 yp w72 h26", "", "35302D", "s9 bold cF2EDE8", ToggleMold)

    w.SetFont("s9 norm cA79F98")
    w.AddText("x14 y+12 w232", "Finished item")
    UI.after := Map()
    for m, x in Map("Ask", 14, "Keep", 93, "Delete", 172)
        UI.after[m] := Btn(w, "x" x (A_Index = 1 ? " y+6" : " yp") " w74 h28", m = "Ask" ? "Ask me" : m, "35302D", "s9 bold cF2EDE8", SetAfterFn(m))

    w.SetFont("s9 norm cA79F98")
    w.AddText("x14 y+14 w120", "Rings clicked")
    w.SetFont("s9 bold cF2EDE8")
    UI.count := w.AddText("x134 yp w112 Right", "0")
    w.SetFont("s9 norm cA79F98")
    w.AddText("x14 y+6 w120", "Last ring speed")
    w.SetFont("s9 bold cF2EDE8")
    UI.speed := w.AddText("x134 yp w112 Right", "-")

    ; only shown for auto crafting
    before := []
    for c in w
        before.Push(c)
    w.SetFont("s9 norm cA79F98")
    w.AddText("x14 y+14 w232 h1 Background4A423D")
    w.AddText("x14 y+10 w232", "Craft")
    UI.craft := Map()
    for m, x in Map("Armor", 14, "Golem", 172, "Weapon", 93)
        UI.craft[m] := Btn(w, "x" x (A_Index = 1 ? " y+6" : " yp") " w74 h28", m, "35302D", "s9 bold cF2EDE8", CraftFn(m))
    w.SetFont("s9 norm cA79F98")
    w.AddText("x14 y+12 w232", "Using")
    UI.use := Map()
    UI.use[false] := Btn(w, "x14 y+6 w112 h28", "Recipe", "35302D", "s9 bold cF2EDE8", (*) => SetUseJunk(false))
    UI.use[true] := Btn(w, "x134 yp w112 h28", "Junk", "35302D", "s9 bold cF2EDE8", (*) => SetUseJunk(true))
    w.SetFont("s9 norm cF2EDE8")
    UI.recipe := w.AddText("x14 y+8 w232 h18", "")
    Btn(w, "x14 y+4 w112 h28", "Choose ores", "35302D", "s9 norm cF2EDE8", OpenPicker)
    Btn(w, "x134 yp w112 h28", "Add ores  (F9)", "35302D", "s9 norm cF2EDE8", (*) => StartJob(AddOres))
    w.SetFont("s9 norm cA79F98")
    w.AddText("x14 y+12 w104 h28 +0x200", "How many forges")
    Btn(w, "x120 yp w34 h28", "−", "35302D", "s11 norm cF2EDE8", (*) => ChangeLimit(-1))
    w.SetFont("s9 bold cF2EDE8")
    UI.limit := w.AddText("x156 yp w54 h28 Center +0x200", "")
    Btn(w, "x212 yp w34 h28", "+", "35302D", "s11 norm cF2EDE8", (*) => ChangeLimit(1))
    UI.crafting := [], UI.shown := ""
    for c in w
        if (A_Index > before.Length)
            UI.crafting.Push(c)

    w.OnEvent("Close", (*) => ExitApp())
    OnExit(SavePos)
    DllCall("dwmapi\DwmSetWindowAttribute", "ptr", w.Hwnd, "int", 20, "int*", 1, "int", 4)  ; dark title bar

    x := IniRead(IniPath, "Window", "X", "20"), y := IniRead(IniPath, "Window", "Y", "60")
    if !(IsInteger(x) && IsInteger(y) && OnScreen(Integer(x), Integer(y)))
        x := 20, y := 60
    w.Show("x" x " y" y " AutoSize NoActivate")
    RefreshUI()
}

SetAfterFn(m) => (*) => SetAfter(m)

; Flat button. Fast clicks arrive as double-clicks, so both are handled.
Btn(w, opts, label, bg, font, fn) {
    w.SetFont(font)
    c := w.AddText(opts " Center +0x200 Background" bg, label)
    c.OnEvent("Click", fn)
    c.OnEvent("DoubleClick", fn)
    return c
}

OnScreen(x, y) {
    loop MonitorGetCount() {
        MonitorGetWorkArea(A_Index, &l, &t, &r, &b)
        if (x >= l && x < r - 100 && y >= t && y < b - 50)
            return true
    }
    return false
}

SavePos(why := "", *) {
    if (why != "")
        Log("closed (" why ")")
    try {
        UI.win.GetPos(&x, &y)
        IniWrite(x, IniPath, "Window", "X")
        IniWrite(y, IniPath, "Window", "Y")
    }
}

RefreshUI() {
    UI.state.Text := Working ? "Working" : Running ? "Running" : "Stopped"
    for m, c in UI.mode {
        c.Opt("Background" (Mode = m ? "6A5F58" : "35302D"))
        c.Redraw()
    }
    for k, c in UI.use {
        c.Opt("Background" (UseJunk = k ? "6A5F58" : "35302D"))
        c.Redraw()
    }
    if (UI.shown != Mode) {                 ; the panel only grows for auto crafting
        UI.shown := Mode
        for c in UI.crafting
            c.Visible := Mode = "Crafting"
        UI.win.Show("AutoSize NoActivate")
    }
    UI.recipe.Text := PlanText()
    UI.state.SetFont(Running || Working ? "c5FCB6B" : "cF2EDE8")
    UI.start.Text := Running || Working ? "Stop  (F6)" : "Start  (F6)"
    UI.start.Opt("Background" (Running || Working ? "A33A2E" : "D9681D"))
    UI.start.Redraw()
    UI.offset.Text := OffsetMs = 0 ? "0 ms" : Abs(OffsetMs) " ms " (OffsetMs < 0 ? "earlier" : "later")
    UI.mold.Text := BreakMold ? "On" : "Off"
    UI.mold.Opt("Background" (BreakMold ? "3C7A45" : "35302D"))
    UI.mold.Redraw()
    for m, c in UI.craft {
        c.Opt("Background" (Craft = m ? "6A5F58" : "35302D"))
        c.Redraw()
    }
    UI.limit.Text := ForgeLimit ? ForgeLimit : "Max"
    for m, c in UI.after {
        c.Opt("Background" (After != m ? "35302D" : m = "Delete" ? "A33A2E" : m = "Keep" ? "3C7A45" : "6A5F58"))
        c.Redraw()
    }
    if (!Running && !Working && Mode = "Crafting")
        Status("Open the forge menu, then press F6.")
    else if (!Running && !Working)
        Status("Press F6, then start a Fast Forge.")
}

Status(msg) {
    if (UI.status != msg) {
        UI.status := msg
        UI.detail.Text := msg
    }
}

; The panel must not sit on top of the area where rings appear.
PanelInWay(g) {
    try {
        UI.win.GetPos(&x, &y, &w, &h)
        return x < g.x0 + g.w && x + w > g.x0 && y < g.y0 + g.h && y + h > g.y0
    }
    return false
}

Log(msg) {
    try FileAppend(FormatTime(, "HH:mm:ss") "  " msg "`n", LogPath)
}

Now() {
    static f := 0
    if !f
        DllCall("QueryPerformanceFrequency", "int64*", &f)
    DllCall("QueryPerformanceCounter", "int64*", &c := 0)
    return c * 1000.0 / f
}

; ---------- screen capture ----------
Grab(x, y, w, h) {
    global Cap
    if (w > Cap.w || h > Cap.h) {
        if Cap.dc {
            DllCall("DeleteDC", "ptr", Cap.dc)
            DllCall("DeleteObject", "ptr", Cap.bmp)
        }
        bi := Buffer(40, 0)
        NumPut("uint", 40, "int", w, "int", -h, "ushort", 1, "ushort", 32, bi)
        Cap.dc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
        Cap.bmp := DllCall("CreateDIBSection", "ptr", Cap.dc, "ptr", bi, "uint", 0, "ptr*", &bits := 0, "ptr", 0, "uint", 0, "ptr")
        DllCall("SelectObject", "ptr", Cap.dc, "ptr", Cap.bmp)
        Cap.bits := bits, Cap.w := w, Cap.h := h
    }
    Cap.x := x, Cap.y := y, Cap.gw := w, Cap.gh := h
    sdc := DllCall("GetDC", "ptr", 0, "ptr")
    DllCall("BitBlt", "ptr", Cap.dc, "int", 0, "int", 0, "int", w, "int", h, "ptr", sdc, "int", x, "int", y, "uint", 0x00CC0020)
    DllCall("ReleaseDC", "ptr", 0, "ptr", sdc)
    DllCall("GdiFlush")
}

; Coordinates below are screen coordinates inside the last grab.
; Anything outside the grab reads as black instead of touching other memory.
Px(x, y) {
    x -= Cap.x, y -= Cap.y
    if (x < 0 || y < 0 || x >= Cap.gw || y >= Cap.gh)
        return 0
    return NumGet(Cap.bits, (y * Cap.w + x) * 4, "uint") & 0xFFFFFF
}

IsWhite(c) => (c & 0xFF) >= WhiteMin && ((c >> 8) & 0xFF) >= WhiteMin && (c >> 16) >= WhiteMin

; Walk from (x,y) in direction (dx,dy) for up to n pixels.
; Returns how many steps it took to reach a white pixel, or -1.
Walk(x, y, dx, dy, n) {
    p := Cap.bits + ((y - Cap.y) * Cap.w + (x - Cap.x)) * 4
    st := (dy * Cap.w + dx) * 4
    lim := WhiteMin
    loop n {
        c := NumGet(p, "uint")
        if ((c & 0xFF) >= lim && ((c >> 8) & 0xFF) >= lim && ((c >> 16) & 0xFF) >= lim)
            return A_Index - 1
        p += st
    }
    return -1
}

; ---------- ring detection ----------
; First sighting: find a horizontal chord of the ring, then its center.
FindRing(g) {
    Grab(g.x0, g.y0, g.w, g.h)
    rowStep := Max(8, Round(24 * g.s))
    y := g.y0
    while (y < g.y0 + g.h) {
        left := CoarseEdge(g.x0, y, g.w, 1)
        if (left >= 0) {
            right := CoarseEdge(g.x0 + g.w - 1, y, g.w, -1)
            if (right - left > 20 * g.s) {
                cx := (left + right) // 2
                a := Walk(cx, g.y0, 0, 1, g.h)
                b := Walk(cx, g.y0 + g.h - 1, 0, -1, g.h)
                if (a >= 0 && b >= 0) {
                    top := g.y0 + a, bot := g.y0 + g.h - 1 - b
                    cy := (top + bot) // 2, r := (bot - top) / 2
                    if (r > 60 * g.s && r < 175 * g.s) {
                        m := Measure(g, cx, cy, false)
                        if (m && Abs(m.r - r) <= 5 * g.s)
                            return {x: m.x, y: m.y, r: m.r}
                    }
                }
            }
        }
        y += rowStep
    }
    return 0
}

CoarseEdge(x, y, n, dir) {
    p := Cap.bits + ((y - Cap.y) * Cap.w + (x - Cap.x)) * 4
    lim := WhiteMin
    loop n // 3 {
        c := NumGet(p, "uint")
        if ((c & 0xFF) >= lim && ((c >> 8) & 0xFF) >= lim && ((c >> 16) & 0xFF) >= lim)
            return x + (A_Index - 1) * 3 * dir
        p += 12 * dir
    }
    return -1
}

; Known center: walk in from outside on four sides and check they agree.
Measure(g, cx, cy, doGrab := true) {
    m := Round(178 * g.s)
    x0 := Max(g.x0, cx - m), x1 := Min(g.x0 + g.w - 1, cx + m)
    y0 := Max(g.y0, cy - m), y1 := Min(g.y0 + g.h - 1, cy + m)
    if (cx <= x0 || cx >= x1 || cy <= y0 || cy >= y1)
        return 0
    if doGrab
        Grab(x0, y0, x1 - x0 + 1, y1 - y0 + 1)
    l := Walk(x0, cy, 1, 0, cx - x0), r := Walk(x1, cy, -1, 0, x1 - cx)
    t := Walk(cx, y0, 0, 1, cy - y0), b := Walk(cx, y1, 0, -1, y1 - cy)
    if (l < 0 || r < 0 || t < 0 || b < 0)
        return 0
    L_ := x0 + l, R_ := x1 - r, T_ := y0 + t, B_ := y1 - b
    rh := (R_ - L_) / 2, rv := (B_ - T_) / 2
    tol := Max(3, 5 * g.s)
    if (Abs(rh - rv) > tol || Abs((L_ + R_) / 2 - cx) > tol || Abs((T_ + B_) / 2 - cy) > tol)
        return 0
    return {x: Round((L_ + R_) / 2), y: Round((T_ + B_) / 2), r: (rh + rv) / 2}
}

; The inner circle turns green shortly before the overlap. Its outer edge
; gives the true target size, so other window sizes calibrate themselves.
GreenEdge(g, cx, cy) {
    r := Round(110 * g.s)
    while (r > 45 * g.s) {
        if (cx + r < Cap.x + Cap.w) {
            c := Px(cx + r, cy)
            gr := (c >> 8) & 0xFF
            if (gr > (c >> 16) + 50 && gr > (c & 0xFF) + 50)
                return r
        }
        r -= 1
    }
    return 0
}

; ---------- mold detection ----------
; The mold is a wide bluish slab with brown/dark anvil above and below it.
Tint(x0, x1, y0, y1, st) {
    sum := 0, blue := 0, n := 0, y := y0
    while (y < y1) {
        x := x0
        while (x < x1) {
            c := Px(x, y), d := (c & 0xFF) - (c >> 16)
            sum += d, blue += (d >= 0), n++
            x += st
        }
        y += st
    }
    return {avg: sum / n, blue: blue / n}
}

MoldVisible(g) {
    X(v) => Round(g.cx + (v - 1280) * g.s)
    Y(v) => Round(g.top + v * g.s)
    Grab(X(860), Y(480), X(1800) - X(860), Y(880) - Y(480))     ; never rely on an earlier grab
    st := Max(4, Round(24 * g.s))
    a := Tint(X(860), X(1800), Y(590), Y(770), st)
    if !(a.avg > 3 && a.blue > 0.75)
        return false
    return Tint(X(1100), X(1600), Y(480), Y(530), st).avg < 0
        && Tint(X(1100), X(1600), Y(830), Y(880), st).avg < 0
}

; Small sample of the ore list on the right, to tell whether the menu closed.
MenuPrint(g) {
    x0 := Round(g.cx + 600 * g.s), y0 := Round(g.top + 400 * g.s)
    w := Round(580 * g.s), h := Round(560 * g.s), st := Max(6, Round(40 * g.s))
    Grab(x0, y0, w, h)
    out := [], y := y0
    while (y < y0 + h) {
        x := x0
        while (x < x0 + w) {
            c := Px(x, y)
            out.Push(((c >> 16) + ((c >> 8) & 0xFF) + (c & 0xFF)) / 3)
            x += st
        }
        y += st
    }
    return out
}

SameView(a, b, limit := 8) {
    if (a.Length != b.Length)
        return false
    d := 0
    for i, v in a
        d += Abs(v - b[i])
    return d / a.Length < limit
}

; True once the picture has stopped moving (or after 7 s, whatever it shows).
ViewStill(g, menu) {
    a := MenuPrint(g)
    if (Now() - ForgeAt > 7000)
        return true
    if SameView(menu, a)
        return Now() - ForgeAt > 4000       ; menu never closed
    Sleep 150
    return SameView(a, MenuPrint(g), 1.5)
}

; Once the mold breaks, red-hot metal shows under it. Only very bright, strongly
; orange pixels count, because some forges light the whole scene orange.
MetalShowing(g) {
    x0 := Round(g.cx - 420 * g.s), x1 := Round(g.cx + 520 * g.s)
    y0 := Round(g.top + 590 * g.s), y1 := Round(g.top + 770 * g.s)
    Grab(x0, y0, x1 - x0, y1 - y0)
    st := Max(3, Round(12 * g.s)), hot := 0, n := 0, y := y0
    while (y < y1) {
        x := x0
        while (x < x1) {
            c := Px(x, y), r := c >> 16
            hot += r > 190 && r - (c & 0xFF) > 120, n++
            x += st
        }
        y += st
    }
    return hot / n > 0.03
}

; Click the mold until the metal stays visible or a ring appears.
; Each click rests on the mold first: the game can ignore a click that lands
; in the same moment the cursor arrives.
HammerMold(why) {
    spots := [[1560, 660], [1280, 680], [1060, 690]]
    t0 := Now(), n := 0, metal := 0, at := 0, end := "gave up"
    Status("Breaking the mold.")
    while (Active() && BreakMold && Now() - t0 < 10000) {
        if !(g := Geometry()) {
            end := "Roblox not active"
            break
        }
        if FindRing(g) {
            end := "ring appeared"
            break
        }
        ; Lava looks like hot metal while the camera moves, so it has to stay.
        metal := n >= 3 && MetalShowing(g) ? metal + 1 : 0
        if (metal >= 4) {
            end := "mold broken"
            break
        }
        k := Mod(n // 6, 3) + 1
        if (k != at) {
            at := k
            mx := Round(g.cx + (spots[k][1] - 1280) * g.s), my := Round(g.top + spots[k][2] * g.s)
            MoveTo(mx, my)
            Sleep 150
        }
        if !metal {
            MouseMove(mx + (Mod(n, 2) ? 0 : 1), my, 0)
            Sleep 70
            ClickHere(65), n++
        }
        Sleep 90
    }
    Log("mold (" why "): " n " clicks, " end)
}

; ---------- finished item ----------
; Finds the green Accept button and the red trash button beside it.
ResultButtons(g) {
    X(v) => Round(g.cx + (v - 1280) * g.s)
    Y(v) => Round(g.top + v * g.s)
    Grab(X(1070), Y(780), X(1450) - X(1070), Y(1270) - Y(780))
    run := 0, best := 0, last := 0, v := 800
    while (v < 1250) {
        n := 0
        for c in [1175, 1190, 1205, 1405, 1420, 1435] {
            p := Px(X(c), Y(v)), gr := (p >> 8) & 0xFF
            n += gr > (p >> 16) + 12 && gr > (p & 0xFF) + 8
        }
        run := n >= 5 ? run + 1 : 0
        if (run > best)
            best := run, last := v
        v += 6
    }
    if (best < 6 || best > 12)
        return 0
    mid := last - (best - 1) * 3, red := 0, n := 0, dy := -20
    while (dy <= 20) {
        dx := -24
        while (dx <= 24) {
            p := Px(X(1104 + dx), Y(mid + dy))
            red += (p >> 16) - ((p >> 8) & 0xFF), n++
            dx += 6
        }
        dy += 5
    }
    if (red / n < 28)
        return 0
    return {y: Y(mid), keep: X(1304), trash: X(1104)}
}

FinishItem(g) {
    global RingsNow
    ; The buttons slide in, so wait until they have been still for a moment.
    b := ResultButtons(g)
    if !b
        return false
    loop 6 {
        Sleep 100
        c := ResultButtons(g)
        if (!c || Abs(c.y - b.y) > 3 * g.s)
            return false
    }
    mode := After
    if (!Active() || mode = "Ask" || !WinActive(WinMatch))
        return false
    RingsNow := 0
    Status(mode = "Delete" ? "Deleting the item." : "Keeping the item.")
    loop 2 {
        MoveTo(mode = "Delete" ? c.trash : c.keep, c.y)
        Sleep 180
        if (!Active() || After != mode)
            return true
        ClickHere(65)
        Sleep 1200
        if !(g := Geometry()) || !(c := ResultButtons(g)) {
            Log("item: " mode ", window closed")
            return true
        }
    }
    Log("item: " mode ", window still open after 2 clicks")
    return true
}

; ---------- input ----------
MoveTo(x, y) {
    MouseMove(x - 2, y, 0)
    Sleep 8
    MouseMove(x, y, 0)      ; the second small move makes Roblox register it
}

ClickHere(hold := 25) {
    if !WinActive(WinMatch)
        return
    Send "{LButton down}"
    Sleep hold
    Send "{LButton up}"
}

Geometry() {
    if !WinActive(WinMatch)
        return 0
    try WinGetClientPos(&wx, &wy, &ww, &wh, WinMatch)
    catch
        return 0
    if (ww < 600 || wh < 400)
        return 0
    s := wh / RefHeight
    return {s: s, k: wh / 1417, cx: wx + ww // 2, top: wy, left: wx, cw: ww, ch: wh
          , x0: wx + Round(ww * 0.20), y0: wy + Round(wh * 0.10)
          , w: Round(ww * 0.60), h: Round(wh * 0.75)}
}

; ---------- main ----------
MainLoop() {
    global LoopOn := true
    try
        WatchForge()
    finally
        LoopOn := false
}

WatchForge() {
    global Running, ForgeAt
    global RingsNow := 0
    ForgeAt := 0, menu := 0, moldSeen := 0, target := 0, lastH := 0
    Log("--- started, offset " OffsetMs " ms")
    while Running {
        g := Geometry()
        if !g {
            Status(WinExist(WinMatch) ? "Paused: click into Roblox to continue." : "Waiting for Roblox to open.")
            Sleep 100
            continue
        }
        if (lastH != g.s)
            target := RefTarget * g.s, lastH := g.s

        Status(PanelInWay(g) ? "Move this panel to the side. It's covering the ring area." : "Watching for the mold and rings.")

        ring := FindRing(g)
        if ring {
            moldSeen := 0
            target := TrackRing(g, ring, target)
            continue
        }
        if (RingsNow && Now() - LastRing > 60000)
            RingsNow := 0
        if (After != "Ask" && RingsNow && Now() - LastRing > 3000 && FinishItem(g))
            continue

        if ForgeAt {
            if !menu {
                RingsNow := 0
                menu := MenuPrint(g)            ; taken right after the press
            } else if (Now() - ForgeAt > 1600 && ViewStill(g, menu)) {
                ForgeAt := 0
                closed := !SameView(menu, MenuPrint(g))
                menu := 0
                if closed
                    HammerMold("FORGE! pressed")
                else
                    Log("FORGE! pressed but the menu stayed open")
                moldSeen := 0
                continue
            }
        } else if (BreakMold && MoldVisible(g)) {
            if (++moldSeen >= 12) {     ; steady view, not a camera pan
                HammerMold("seen on screen")
                moldSeen := 0
            }
        } else
            moldSeen := 0
        Sleep 1
    }
    Log("--- stopped")
}

TrackRing(g, ring, target) {
    cx := ring.x, cy := ring.y
    ts := [], rs := [], green := 0, misses := 0, peak := ring.r
    start := Now(), due := 0, moved := false
    MoveTo(cx, cy)

    while (Active() && Now() - start < 4000) {
        t0 := Now()
        m := Measure(g, cx, cy)
        t := (t0 + Now()) / 2
        if !m {
            if (++misses > 6 && !due)
                return target
        } else {
            misses := 0
            if (m.r >= peak - 1) {              ; still popping in: start over
                peak := Max(peak, m.r)
                ts := [], rs := []
            } else if (!rs.Length || rs[rs.Length] - m.r > 0.4 * g.s) {
                ts.Push(t), rs.Push(m.r)
                if (rs.Length > 14)
                    ts.RemoveAt(1), rs.RemoveAt(1)
            }
            if (m.r < target * 1.3) {
                e := GreenEdge(g, cx, cy)
                if (e > green) {
                    green := e
                    est := e * RefTarget / 78
                    if (est > 0.6 * target && est < 1.6 * target)
                        target := est
                }
            }
            if (rs.Length >= 5) {
                p := Predict(ts, rs, target)
                if p
                    due := p
            }
        }
        if (due && Now() + 22 >= due + OffsetMs)
            break
    }
    if (!Active() || !due)
        return target

    while (Now() < due + OffsetMs)
        continue
    late := Now() - due - OffsetMs
    ClickHere()
    Log(Format("ring at {},{}  speed {:.0f} px/s  target {:.1f}  late {:.1f} ms"
        , cx, cy, Slope(ts, rs) * -1000, target, late))

    global RingsNow, LastRing
    RingsNow++, LastRing := Now()
    UI.count.Text := ++UI.rings
    UI.speed.Text := Format("{:.0f} px/s", Slope(ts, rs) * -1000)

    ; Wait for this ring to go away, or for a new one to grow in its place.
    t1 := Now(), gone := 0, low := target
    while (Active() && Now() - t1 < 600) {
        m := Measure(g, cx, cy)
        if !m {
            if (++gone >= 3)
                break
        } else {
            gone := 0
            if (m.r > low + 15 * g.s)
                break
            low := Min(low, m.r)
        }
        Sleep 1
    }
    return target
}

Slope(ts, rs) {
    n := ts.Length, mt := 0, mr := 0
    for i, v in ts
        mt += v / n, mr += rs[i] / n
    a := 0, b := 0
    for i, v in ts
        a += (v - mt) * (rs[i] - mr), b += (v - mt) ** 2
    return b ? a / b : 0
}

; Straight-line fit of radius over time -> moment it reaches the target.
Predict(ts, rs, target) {
    k := Slope(ts, rs)
    if (k >= -0.01)
        return 0
    n := ts.Length, mt := 0, mr := 0
    for i, v in ts
        mt += v / n, mr += rs[i] / n
    return mt + (target - mr) / k
}
