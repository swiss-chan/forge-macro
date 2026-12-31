; ============================================================
;  Rings: finds them anywhere on screen, follows several at
;  once, and clicks each one as it reaches the inner circle.
;
;  A ring disappears the moment a hit counts. The size it had
;  just before that shows how early or late the click landed,
;  so LeadMs learns this computer's delay by itself.
; ============================================================

global LeadMs := Number(IniRead(IniPath, "Timing", "LeadMs", "15"))
global Score := {perfect: 0, great: 0, other: 0}
global IgnoreSpots := []     ; round things that turned out not to be rings

; Brightness test shared by the walkers below.
WhiteAt(p, lim) => ((c := NumGet(p, "uint")) & 0xFF) >= lim && ((c >> 8) & 0xFF) >= lim && ((c >> 16) & 0xFF) >= lim

; Every ring on screen that is at least minR wide: [{x, y, r}].
FindRings(g, minR) {
    Grab(g.x0, g.y0, g.w, g.h)
    out := [], step := Max(10, Round(40 * g.s)), lim := WhiteMin
    y := g.y0 + step // 2
    while (y < g.y0 + g.h) {
        ; white marks along this row
        marks := [], last := -99, p := Cap.bits + (y - Cap.y) * Cap.w * 4, i := 0
        while (i < g.w) {
            c := NumGet(p + i * 4, "uint")
            if ((c & 0xFF) >= lim && ((c >> 8) & 0xFF) >= lim && ((c >> 16) & 0xFF) >= lim) {
                if (i - last > 9)
                    marks.Push(g.x0 + i)
                last := i
            }
            i += 3
        }
        if (marks.Length > 1 && marks.Length < 40) {
            for n, a in marks {
                loop Min(5, marks.Length - n) {
                    d := marks[n + A_Index] - a
                    if (d < minR * 0.8 || d > 345 * g.s)
                        continue
                    ring := RingFromChord(g, a + d // 2, y, d / 2, minR)
                    if !ring
                        continue
                    known := false
                    for q in out
                        known := known || (Abs(q.x - ring.x) < 12 && Abs(q.y - ring.y) < 12)
                    if !known
                        out.Push(ring)
                }
            }
        }
        y += step
    }
    return out
}

; Two marks on one row may be the two sides of a ring. Look up and down from
; the point between them for its top and bottom, then check all around.
RingFromChord(g, cx, y, half, minR) {
    far := Round(340 * g.s)
    up := Walk(cx, y, 0, -1, Min(far, y - g.y0))
    dn := Walk(cx, y, 0, 1, Min(far, g.y0 + g.h - 1 - y))
    if (up < 0 && dn < 0)
        return 0
    ; one of the two is enough: r follows from the half chord
    for v in [up, -dn] {
        if (up >= 0 && dn >= 0) {
            if (A_Index = 2)
                break
            cy := y + (dn - up) / 2, r := (up + dn) / 2
        } else {
            if ((v = up && up < 0) || (v = -dn && dn < 0) || Abs(v) < 4)
                continue
            r := (half * half + v * v) / (2 * Abs(v)), cy := y - (v > 0 ? v - r : v + r)
        }
        if (r < minR - 6 || r > 172 * g.s)
            continue
        if (Abs(Sqrt(half * half + (y - cy) ** 2) - r) > 9 * g.s)
            continue
        m := RingAt(g, cx, Round(cy), r + 14 * g.s, r - 14 * g.s)
        if (m && m.r >= minR)
            return m
    }
    return 0
}

; Size of the ring around a known center: walks in from rMax in eight
; directions and keeps the ones that agree, so sparks and other rings
; crossing it don't matter. Uses the current grab.
RingAt(g, cx, cy, rMax, rMin) {
    static dirs := [[1, 0, 1], [-1, 0, 1], [0, 1, 1], [0, -1, 1], [1, 1, 1.41421], [-1, 1, 1.41421], [1, -1, 1.41421], [-1, -1, 1.41421]]
    lim := WhiteMin, rs := [], hit := []
    for d in dirs {
        n := Round(rMax / d[3]), stop := Max(4, Round(rMin / d[3])), found := -1
        while (n >= stop) {
            x := cx + d[1] * n - Cap.x, y := cy + d[2] * n - Cap.y
            if (x >= 0 && y >= 0 && x < Cap.gw && y < Cap.gh) {
                c := NumGet(Cap.bits + (y * Cap.w + x) * 4, "uint")
                if ((c & 0xFF) >= lim && ((c >> 8) & 0xFF) >= lim && ((c >> 16) & 0xFF) >= lim) {
                    found := n * d[3]
                    break
                }
            }
            n--
        }
        hit.Push(found)
        if (found >= 0)
            rs.Push(found)
    }
    if (rs.Length < 5)
        return 0
    ; the size most directions agree on
    best := 0, mid := 0
    for a in rs {
        n := 0
        for b in rs
            n += Abs(a - b) <= 5 * g.s
        if (n > best)
            best := n, mid := a
    }
    if (best < 5)
        return 0
    sum := 0, n := 0
    for a in rs
        if (Abs(a - mid) <= 5 * g.s)
            sum += a, n++
    ; opposite sides show how far off the center is
    ok(i) => hit[i] >= 0 && Abs(hit[i] - mid) <= 12 * g.s
    dx := ok(1) && ok(2) ? (hit[1] - hit[2]) / 2 : 0, dy := ok(3) && ok(4) ? (hit[3] - hit[4]) / 2 : 0
    return {x: Round(cx + dx), y: Round(cy + dy), r: sum / n}
}

; A new ring starts big. Smaller circles are something else.
FindRing(g) {
    list := FreshRings(g, FindRings(g, 88 * g.s), [])
    return list.Length ? list[1] : 0
}

; Drops the ones already being followed, and known false ones.
FreshRings(g, found, tracks) {
    out := [], t := Now()
    while (IgnoreSpots.Length && t - IgnoreSpots[1].t > 6000)
        IgnoreSpots.RemoveAt(1)
    for f in found {
        skip := false
        for q in tracks
            skip := skip || (Abs(q.x - f.x) < 14 * g.s && Abs(q.y - f.y) < 14 * g.s && !(q.done && f.r > q.last + 30 * g.s))
        for q in IgnoreSpots
            skip := skip || (Abs(q.x - f.x) < 14 * g.s && Abs(q.y - f.y) < 14 * g.s)
        if !skip
            out.Push(f)
    }
    return out
}

NewTrack(f) => {x: f.x, y: f.y, last: f.r, peak: f.r, ts: [], rs: [], due: 0, speed: 0, miss: 0, green: 0
              , born: Now(), done: false, clicked: 0, landed: 0, rated: false}

; Plays rings until none are left. Returns the target size, refined.
TrackRing(g, ring, target) {
    global RingsNow, LastRing, IgnoreSpots
    tracks := [NewTrack(ring)], lastFind := Now(), aimed := 0, quiet := Now()
    while Active() {
        next := 0
        for q in tracks
            if (!q.done && q.due && (!next || q.due < next.due))
                next := q
        ; rest the cursor on whichever ring is due first
        aim := next
        if !aim
            for q in tracks
                if !q.done {
                    aim := q
                    break
                }
        if (aim && aim != aimed)
            MoveTo(aim.x, aim.y), aimed := aim

        wait := next ? next.due - LeadMs + OffsetMs - Now() : 9999
        if (wait < 20) {
            at := next.due - LeadMs + OffsetMs
            while (Now() < at)
                continue
            next.late := Now() - at, next.clicked := Now()
            ClickHere(18)
            next.done := true
            RingsNow++, LastRing := Now()
            UI.count.Text := ++UI.rings
            continue
        }

        i := tracks.Length
        while (i >= 1) {
            q := tracks[i]
            if (!next || next = q || wait > 34)
                FollowRing(g, q, &target)
            if RingFinished(g, q, wait)
                tracks.RemoveAt(i)
            i--
        }

        if (Now() - lastFind > 80 && wait > 70) {
            for f in FreshRings(g, FindRings(g, 88 * g.s), tracks)
                tracks.Push(NewTrack(f))
            lastFind := Now()
        }
        if tracks.Length
            quiet := Now()
        else if (Now() - quiet > 250)
            break
    }
    return target
}

; Measures one ring again and updates when it is due.
FollowRing(g, q, &target) {
    if q.landed
        return
    reach := q.last + (q.ts.Length ? 6 : 26) * g.s, m := Round(reach) + 2
    t0 := Now()
    Grab(q.x - m, q.y - m, m * 2 + 1, m * 2 + 1)
    t := (t0 + Now()) / 2
    r := RingAt(g, q.x, q.y, reach, Max(20 * g.s, q.last - 40 * g.s))
    if !r {
        if !q.miss++
            q.goneAt := t
        if (q.done && q.miss >= 2 && !q.landed)
            q.landed := q.goneAt
        return
    }
    q.miss := 0, q.last := r.r, q.lastAt := t
    if q.done
        return
    if (r.r >= q.peak - 1) {                    ; still popping in
        q.peak := Max(q.peak, r.r), q.x := r.x, q.y := r.y
        q.ts := [], q.rs := []
        return
    }
    if (Abs(r.x - q.x) > 1 || Abs(r.y - q.y) > 1) {      ; the center was a little off: fix it
        q.x := r.x, q.y := r.y
        q.ts := [], q.rs := []
        return
    }
    n := q.rs.Length
    if (!n || q.rs[n] - r.r > 0.4 * g.s) {
        q.ts.Push(t), q.rs.Push(r.r)
        if (q.rs.Length > 16)
            q.ts.RemoveAt(1), q.rs.RemoveAt(1)
    }
    if (r.r < target * 1.3 && (e := GreenEdge(g, q.x, q.y)) > q.green) {
        q.green := e, est := e * RefTarget / 78
        if (est > 0.6 * target && est < 1.6 * target)
            target := est
    }
    if (q.rs.Length >= 4) {
        k := Slope(q.ts, q.rs)
        if (k < -0.03 * g.s && k > -0.6 * g.s && (p := Predict(q.ts, q.rs, target)))
            q.due := p, q.speed := -k * 1000, q.goal := target
    }
}

; Closes the books on a ring: true when it can be forgotten.
RingFinished(g, q, wait) {
    global LeadMs, IgnoreSpots
    age := Now() - q.born
    if !q.done {
        if (q.miss > 5)
            return true
        if (age > 1500 && !q.due) {             ; a circle that never shrinks isn't a ring
            IgnoreSpots.Push({x: q.x, y: q.y, t: Now()})
            return true
        }
        return age > 5000
    }
    since := Now() - q.clicked
    if (!q.rated && since > 160 && since < 340 && wait > 45) {
        q.rated := ReadRating(g, q)
        if (q.rated = "Perfect")
            Score.perfect++
        else if (q.rated = "Great")
            Score.great++
    }
    if (since < 200 || (!q.rated && since < 340))
        return false
    ; the ring kept shrinking from the last look until the frame that took it away
    off := q.landed ? (q.goal - q.last) / q.speed * 1000 + (q.landed - q.lastAt) : ""
    if (q.rated && off != "" && Abs(off) < 90 && q.late < 8 && q.landed - q.lastAt < 32) {     ; only from a clear look
        LeadMs := Max(-40, Min(90, LeadMs + 0.3 * Max(-40, Min(40, off))))
        IniWrite(Format("{:.1f}", LeadMs), IniPath, "Timing", "LeadMs")
    }
    if !q.rated
        Score.other++
    UI.speed.Text := Score.perfect " / " Score.great " / " Score.other
    Log(Format("ring at {},{}  {:.0f} px/s  landed {}  {}  lead {:.0f} ms{}", q.x, q.y, q.speed
        , off = "" ? "?" : Format("{:+.0f} ms", off), q.rated ? q.rated : "no rating seen", LeadMs
        , q.late > 3 ? Format("  clicked {:.0f} ms late", q.late) : ""))
    return true
}

; "Perfect" fades from yellow to pale cyan, "Great" is plain blue.
ReadRating(g, q) {
    x0 := Max(g.left, q.x - Round(270 * g.s)), y0 := Max(g.top, q.y - Round(230 * g.s))
    x1 := Min(g.left + g.cw, q.x + Round(270 * g.s)), y1 := Min(g.top + g.ch, q.y + Round(90 * g.s))
    Grab(x0, y0, x1 - x0, y1 - y0)
    blue := 0, pale := 0, y := 0
    while (y < y1 - y0) {
        p := Cap.bits + y * Cap.w * 4, x := 0
        while (x < x1 - x0) {
            c := NumGet(p + x * 4, "uint"), gr := (c >> 8) & 0xFF
            if (gr > 130) {
                b := c & 0xFF, r := (c >> 16) & 0xFF
                if (b > 190 && gr < 200 && r < 95)
                    blue++
                else if (gr > 185 && b > 110 && b < 228 && r > 95 && r < 238 && gr >= r && gr - r < 110 && Abs(gr - b) < 100 && (gr - b > 18 || gr - r > 25))
                    pale++
            }
            x += 3
        }
        y += 3
    }
    need := 25 * g.s * g.s
    return blue > need ? "Great" : pale > need ? "Perfect" : ""      ; impact sparks can look pale too
}
