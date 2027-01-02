; ============================================================
;  Records the ring minigame, so misses can be looked at later.
;
;  The recording runs as a second, low-priority copy of this app
;  (started with /record), so it can't hold up the clicking.
;  It only records the Roblox game area, and only while Roblox is
;  the active window. Videos are plain Motion-JPEG .avi files.
;
;  The time on the video is the same clock as in the notes file
;  next to it, which says what the macro saw and did.
; ============================================================

global RecOn := IniRead(IniPath, "Options", "Record", "1") = "1"
global Rec := 0              ; the recording in progress
global RecDir := DataDir "\recordings"
global REC_KEEP := 5, REC_FPS := 30, REC_MAX := 90000

ToggleRecord(*) {
    global RecOn := !RecOn
    IniWrite(RecOn, IniPath, "Options", "Record")
    if !RecOn
        RecStop()
    RefreshUI()
}

RecStart() {
    global Rec
    if (Rec && Now() - Rec.began < REC_MAX)
        return
    if Rec
        RecStop()
    if (!RecOn || !(g := Geometry()))
        return
    try {
        DirCreate(RecDir)
        path := RecDir "\forge " FormatTime(, "yyyy-MM-dd HH.mm.ss")
        ev := "ForgeMacroStop" A_TickCount
        h := DllCall("CreateEvent", "ptr", 0, "int", 1, "int", 0, "str", ev, "ptr")
        me := A_IsCompiled ? '"' A_ScriptFullPath '"' : '"' A_AhkPath '" "' A_ScriptFullPath '"'
        Run(me ' /record "' path '.avi" ' ev " " WinExist(WinMatch) " " g.left " " g.top " " g.cw " " g.ch, , "Hide", &pid)
        KeepFocus(pid)
        Rec := {path: path, event: h, began: Now(), notes: []}
        Note("recording started, version " Version ", lead " Round(LeadMs) " ms, offset " OffsetMs " ms")
    } catch as e
        Log("couldn't record: " e.Message)
}

; Starting a program can take the focus from the game, which would hold back the
; clicks. For the first moments, give it back if the recorder or nothing has it.
KeepFocus(pid) {
    left := 40
    look() {
        left--
        if (left < 1) {
            SetTimer(look, 0)
            return
        }
        if WinActive(WinMatch)
            return
        fg := DllCall("GetForegroundWindow", "ptr"), who := 0
        if fg
            DllCall("GetWindowThreadProcessId", "ptr", fg, "uint*", &who)
        if (!who || who = pid || fg = WinExist("ahk_class Shell_TrayWnd"))
            try WinActivate(WinMatch)
    }
    SetTimer(look, 25)
}

RecStop() {
    global Rec
    if !Rec
        return
    DllCall("SetEvent", "ptr", Rec.event), DllCall("CloseHandle", "ptr", Rec.event)
    txt := ""
    for n in Rec.notes
        txt .= n "`r`n"
    try {
        f := FileOpen(Rec.path ".txt", "w", "UTF-8")
        f.Write(txt), f.Close()
    }
    Rec := 0
}

; One line in the notes, stamped with the clock shown in the video.
Note(msg) {
    if (Rec && Rec.notes.Length < 3000)
        Rec.notes.Push(Format("{:.3f}  {}", Mod(Now() / 1000, 1000), msg))
}

; ---------- the recording process ----------
RecordMain() {
    Suspend(true)                           ; the F keys belong to the main copy
    ; never show an error box: it would take the focus away from the game
    OnError((e, *) => (Log("recorder error: " e.Message " (line " e.Line ") " e.Extra), ExitApp(), 1))
    ProcessSetPriority("BelowNormal")
    DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
    DllCall("winmm\timeBeginPeriod", "uint", 1)
    path := A_Args[2], game := Integer(A_Args[4])
    x := Integer(A_Args[5]), y := Integer(A_Args[6]), w := Integer(A_Args[7]), h := Integer(A_Args[8])
    stop := DllCall("OpenEvent", "uint", 0x100000, "int", 0, "str", A_Args[3], "ptr")
    if !stop
        return
    ow := w // 4 * 2, oh := h // 4 * 2

    DllCall("LoadLibrary", "str", "gdiplus")
    si := Buffer(24, 0), NumPut("uint", 1, si)
    DllCall("gdiplus\GdiplusStartup", "ptr*", &tok := 0, "ptr", si, "ptr", 0)
    clsid := Buffer(16), DllCall("ole32\CLSIDFromString", "str", "{557CF401-1A04-11D3-9A73-0000F81EF32E}", "ptr", clsid)
    ; encoder setting: quality 62
    quality := Buffer(4), NumPut("uint", 62, quality)
    ep := Buffer(8 + 16 + 8 + A_PtrSize, 0)
    NumPut("uint", 1, ep)
    DllCall("ole32\CLSIDFromString", "str", "{1D5BE4B5-FA4A-452D-9CDD-5DB35105E7EB}", "ptr", ep.Ptr + A_PtrSize)
    NumPut("uint", 1, "uint", 4, "ptr", quality.Ptr, ep, A_PtrSize + 16)

    bi := Buffer(40, 0)
    NumPut("uint", 40, "int", ow, "int", -oh, "ushort", 1, "ushort", 32, bi)
    dc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
    bmp := DllCall("CreateDIBSection", "ptr", dc, "ptr", bi, "uint", 0, "ptr*", &bits := 0, "ptr", 0, "uint", 0, "ptr")
    DllCall("SelectObject", "ptr", dc, "ptr", bmp)
    DllCall("SetStretchBltMode", "ptr", dc, "int", 3)
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", ow, "int", oh, "int", ow * 4, "int", 0x22009, "ptr", bits, "ptr*", &img := 0)
    font := DllCall("CreateFont", "int", 20, "int", 0, "int", 0, "int", 0, "int", 700, "uint", 0, "uint", 0, "uint", 0, "uint", 0, "uint", 0, "uint", 0, "uint", 0, "uint", 0, "str", "Consolas", "ptr")
    DllCall("SelectObject", "ptr", dc, "ptr", font)
    DllCall("SetTextColor", "ptr", dc, "uint", 0xFFFFFF), DllCall("SetBkColor", "ptr", dc, "uint", 0)
    hollow := DllCall("GetStockObject", "int", 5, "ptr")
    idle := DllCall("CreatePen", "int", 0, "int", 2, "uint", 0xFFFF00, "ptr")       ; cyan: just the cursor
    press := DllCall("CreatePen", "int", 0, "int", 4, "uint", 0xFF00FF, "ptr")      ; magenta: button down
    DllCall("SelectObject", "ptr", dc, "ptr", hollow)

    f := FileOpen(path, "w")
    AviHead(f, ow, oh, 0, 0, 0)
    index := [], big := 0, began := Now(), frame := 0, held := 0, total := 4
    finish(*) {
        static done := false
        if done
            return
        done := true
        ix := Buffer(index.Length * 16, 0)
        for i, e in index
            NumPut("uint", 0x63643030, "uint", 0x10, "uint", e[1], "uint", e[2], ix, (i - 1) * 16)
        f.Write("idx1"), f.WriteUInt(ix.Size), f.RawWrite(ix)
        f.Pos := 0
        AviHead(f, ow, oh, index.Length, big, total)
        f.Pos := 4, f.WriteUInt(220 + total + ix.Size)
        f.Close()
        KeepNewest()
    }
    OnExit(finish)

    while (DllCall("WaitForSingleObject", "ptr", stop, "uint", 0) != 0 && Now() - began < REC_MAX && WinExist("ahk_id " game)) {
        ; a click is shorter than a frame, so remember it for a moment
        if (DllCall("GetAsyncKeyState", "int", 1, "short") & 0x8001)
            held := Now()
        due := began + frame * 1000 / REC_FPS
        if (Now() < due) {
            Sleep 1
            continue
        }
        size := 0
        if WinActive("ahk_id " game) {
            sdc := DllCall("GetDC", "ptr", 0, "ptr")
            at := Now()
            DllCall("StretchBlt", "ptr", dc, "int", 0, "int", 0, "int", ow, "int", oh, "ptr", sdc, "int", x, "int", y, "int", w, "int", h, "uint", 0x00CC0020)
            DllCall("ReleaseDC", "ptr", 0, "ptr", sdc)
            pt := Buffer(8), DllCall("GetCursorPos", "ptr", pt)
            cx := (NumGet(pt, 0, "int") - x) * ow // w, cy := (NumGet(pt, 4, "int") - y) * oh // h
            r := Now() - held < 60 ? 14 : 8
            DllCall("SelectObject", "ptr", dc, "ptr", r = 14 ? press : idle)
            DllCall("Ellipse", "ptr", dc, "int", cx - r, "int", cy - r, "int", cx + r, "int", cy + r)
            s := Format(" {:.3f} ", Mod(at / 1000, 1000))
            DllCall("TextOut", "ptr", dc, "int", ow // 2 - 40, "int", oh - 24, "str", s, "int", StrLen(s))
            DllCall("GdiFlush")
            DllCall("ole32\CreateStreamOnHGlobal", "ptr", 0, "int", 1, "ptr*", &st := 0)
            DllCall("gdiplus\GdipSaveImageToStream", "ptr", img, "ptr", st, "ptr", clsid, "ptr", ep)
            DllCall("ole32\GetHGlobalFromStream", "ptr", st, "ptr*", &hg := 0)
            DllCall("shlwapi\IStream_Size", "ptr", st, "uint64*", &size := 0)
            p := DllCall("GlobalLock", "ptr", hg, "ptr")
            f.WriteUInt(0x63643030), f.WriteUInt(size)
            f.RawWrite(p, size)
            if (size & 1)
                f.WriteUChar(0)
            DllCall("GlobalUnlock", "ptr", hg)
            ObjRelease(st)
            index.Push([total, size]), total += 8 + size + (size & 1), big := Max(big, size), frame++
        }
        ; empty frames repeat the last picture, which keeps the video in real time
        while (index.Length && began + (frame + 1) * 1000 / REC_FPS < Now()) {
            f.WriteUInt(0x63643030), f.WriteUInt(0)
            index.Push([total, 0]), total += 8, frame++
        }
        if !index.Length
            began := Now()                  ; the video starts with the first real picture
    }
    finish()
}

; File header. movi is the size of the picture list, counting its name.
AviHead(f, w, h, frames, big, movi) {
    f.Write("RIFF"), f.WriteUInt(0), f.Write("AVI ")
    f.Write("LIST"), f.WriteUInt(192), f.Write("hdrl")
    f.Write("avih"), f.WriteUInt(56)
    for v in [1000000 // REC_FPS, big * REC_FPS, 0, 0x10, frames, 0, 1, big, w, h, 0, 0, 0, 0]
        f.WriteUInt(v)
    f.Write("LIST"), f.WriteUInt(116), f.Write("strl")
    f.Write("strh"), f.WriteUInt(56), f.Write("vidsMJPG")
    for v in [0, 0, 0, 1, REC_FPS, 0, frames, big, 0xFFFFFFFF, 0]
        f.WriteUInt(v)
    f.WriteUShort(0), f.WriteUShort(0), f.WriteUShort(w), f.WriteUShort(h)
    f.Write("strf"), f.WriteUInt(40)
    f.WriteUInt(40), f.WriteUInt(w), f.WriteUInt(h), f.WriteUShort(1), f.WriteUShort(24), f.Write("MJPG")
    for v in [w * h * 3, 0, 0, 0, 0]
        f.WriteUInt(v)
    f.Write("LIST"), f.WriteUInt(movi), f.Write("movi")
}

; Deletes the oldest recordings beyond the newest few, with their notes.
KeepNewest() {
    names := ""
    loop files RecDir "\forge *.avi"
        names .= A_LoopFileName "`n"
    list := StrSplit(Sort(Trim(names, "`n"), "R"), "`n")
    for n in list
        if (A_Index > REC_KEEP && n != "") {
            try FileDelete(RecDir "\" n)
            try FileDelete(RecDir "\" SubStr(n, 1, -4) ".txt")
        }
}
