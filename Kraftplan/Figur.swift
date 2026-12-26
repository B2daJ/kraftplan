import SwiftUI

// Bewegungsmodell der Übungsfigur: Hüfte, Rumpfwinkel, Hand- und Fußziele werden
// zwischen Schlüsselbildern überblendet, Ellbogen und Knie daraus berechnet.

private enum Laenge {
    static let rumpf = 46.0, hals = 17.0, oberarm = 25.0, unterarm = 24.0
    static let oberschenkel = 40.0, unterschenkel = 40.0, fuss = 13.0
}

struct Glied {
    var mitte: CGPoint
    var ende: CGPoint
    var zeh: CGPoint = .zero
}

struct Pose {
    var hip: CGPoint
    var schulter: CGPoint
    var kopf: CGPoint
    var winkel: Double
    var anteil: Double
    var armR: Glied, armL: Glied, beinR: Glied, beinL: Glied

    func punkt(_ name: String?) -> CGPoint {
        switch name {
        case "handL": return armL.ende
        case "fussR": return beinR.ende
        case "fussL": return beinL.ende
        default: return armR.ende
        }
    }
}

extension Bewegung {
    private func wert(_ i: Int, _ schluessel: [String]) -> (wert: [Double], name: String)? {
        for j in stride(from: i, through: 0, by: -1) {
            for s in schluessel {
                if let w = frames[j].werte[s] { return (w, s) }
            }
        }
        return nil
    }

    private func gelenk(_ a: CGPoint, _ b: CGPoint, _ l1: Double, _ l2: Double, _ vorzeichen: Double) -> Glied {
        let dx = Double(b.x - a.x), dy = Double(b.y - a.y)
        let d = max(hypot(dx, dy), 0.001)
        let z = min(max(d, abs(l1 - l2) + 2), l1 + l2 - 0.2)
        let ux = dx / d, uy = dy / d
        let m = (l1 * l1 - l2 * l2 + z * z) / (2 * z)
        let h = max(0, l1 * l1 - m * m).squareRoot() * vorzeichen
        let ax = Double(a.x), ay = Double(a.y)
        return Glied(mitte: CGPoint(x: ax + ux * m + uy * h, y: ay + uy * m - ux * h),
                     ende: CGPoint(x: ax + ux * z, y: ay + uy * z))
    }

    func pose(_ zeit: Double) -> Pose {
        let rest = zeit.truncatingRemainder(dividingBy: dauer)
        let p = (rest < 0 ? rest + dauer : rest) / dauer
        var i = 0
        while i < frames.count - 2 && frames[i + 1].t <= p { i += 1 }
        let f = frames[i], g = frames[i + 1]
        let roh = min(1, max(0, (p - f.t) / max(g.t - f.t, 0.0001)))
        let q = (1 - cos(Double.pi * roh)) / 2

        func w(_ k: [String], _ standard: [Double]) -> (wert: [Double], name: String) {
            guard let a = wert(i, k), let b = wert(i + 1, k) else { return (standard, k[0]) }
            var neu: [Double] = []
            for n in a.wert.indices { neu.append(a.wert[n] + (b.wert[n] - a.wert[n]) * q) }
            return (neu, a.name)
        }

        let hw = w(["hip"], [100, 101]).wert
        let hip = CGPoint(x: hw[0], y: hw[1])
        let r = w(["r"], [0]).wert[0] * Double.pi / 180
        let k = w(["k"], [0]).wert[0] * Double.pi / 180
        let sch = CGPoint(x: hw[0] + Laenge.rumpf * sin(r), y: hw[1] - Laenge.rumpf * cos(r))
        let kopf = CGPoint(x: Double(sch.x) + Laenge.hals * sin(r + k), y: Double(sch.y) - Laenge.hals * cos(r + k))

        func arm(_ seite: String) -> Glied {
            let x = w(["h" + seite, "h" + seite + "abs", "h", "habs"], [0, 45])
            var ziel = CGPoint(x: x.wert[0], y: x.wert[1])
            if !x.name.hasSuffix("abs") { ziel.x += sch.x; ziel.y += sch.y }
            if seite == "L" && (x.name == "h" || x.name == "habs") { ziel.x += 4; ziel.y -= 1 }
            return gelenk(sch, ziel, Laenge.oberarm, Laenge.unterarm, ellbogen)
        }
        func bein(_ seite: String) -> Glied {
            let x = w(["f" + seite, "f"], [100, 180])
            var ziel = CGPoint(x: x.wert[0], y: x.wert[1])
            if seite == "L" && x.name == "f" { ziel.x += 5; ziel.y -= 1 }
            var g = gelenk(hip, ziel, Laenge.oberschenkel, Laenge.unterschenkel, knie)
            let t = w(["w" + seite, "w"], [0]).wert[0] * Double.pi / 180
            g.zeh = CGPoint(x: Double(g.ende.x) + Laenge.fuss * cos(t), y: Double(g.ende.y) + Laenge.fuss * sin(t))
            return g
        }
        return Pose(hip: hip, schulter: sch, kopf: kopf, winkel: r, anteil: p,
                    armR: arm("R"), armL: arm("L"), beinR: bein("R"), beinL: bein("L"))
    }
}

// MARK: Zeichnen

private struct Stift {
    var c: GraphicsContext

    func strich(_ a: CGPoint, _ b: CGPoint, _ breite: Double, _ farbe: Color) {
        var p = Path()
        p.move(to: a)
        p.addLine(to: b)
        c.stroke(p, with: .color(farbe), style: StrokeStyle(lineWidth: breite, lineCap: .round))
    }

    func kreis(_ m: CGPoint, _ r: Double, _ farbe: Color, rand: Bool = false) {
        if rand { kreis(m, r + 1.2, Farbe.linie) }
        c.fill(Path(ellipseIn: CGRect(x: Double(m.x) - r, y: Double(m.y) - r, width: 2 * r, height: 2 * r)), with: .color(farbe))
    }

    func rechteck(_ x: Double, _ y: Double, _ b: Double, _ h: Double, _ r: Double, _ farbe: Color) {
        c.fill(Path(roundedRect: CGRect(x: x, y: y, width: b, height: h), cornerRadius: r), with: .color(farbe))
    }

    /// Körperteil: zwei Kreise und die Fläche dazwischen.
    func keule(_ p: CGPoint, _ q: CGPoint, _ r1: Double, _ r2: Double, _ farbe: Color) {
        flaeche(p, q, r1 + 1.2, r2 + 1.2, Farbe.linie)
        flaeche(p, q, r1, r2, farbe)
    }

    private func flaeche(_ p: CGPoint, _ q: CGPoint, _ r1: Double, _ r2: Double, _ farbe: Color) {
        let dx = Double(q.x - p.x), dy = Double(q.y - p.y)
        let d = max(hypot(dx, dy), 0.001)
        let w = atan2(dy, dx)
        let b = acos(max(-1, min(1, (r1 - r2) / d)))
        func rand(_ m: CGPoint, _ r: Double, _ winkel: Double) -> CGPoint {
            CGPoint(x: Double(m.x) + r * cos(winkel), y: Double(m.y) + r * sin(winkel))
        }
        var form = Path()
        form.move(to: rand(p, r1, w + b))
        form.addLine(to: rand(q, r2, w + b))
        form.addLine(to: rand(q, r2, w - b))
        form.addLine(to: rand(p, r1, w - b))
        form.closeSubpath()
        c.fill(form, with: .color(farbe))
        kreis(p, r1, farbe)
        kreis(q, r2, farbe)
    }
}

private func punkt(_ a: [Double]?) -> CGPoint {
    guard let a, a.count > 1 else { return .zero }
    return CGPoint(x: a[0], y: a[1])
}

func zeichneFigur(_ kontext: GraphicsContext, _ a: Bewegung, zeit: Double, breite: Double) {
    var c = kontext
    c.scaleBy(x: breite / 240, y: breite / 240)
    let s = Stift(c: c)
    let P = a.pose(zeit)
    func akt(_ n: String) -> Bool { a.aktiv.contains(n) }

    func hantel(_ o: Requisit) {
        let h = P.punkt(o.an)
        let farbe = (o.an ?? "").hasSuffix("L") ? Farbe.geraet : Farbe.geraetHell
        if o.ende == true {
            s.kreis(h, 8, farbe, rand: true)
            s.kreis(h, 2.6, Farbe.linie)
        } else {
            let x = Double(h.x), y = Double(h.y)
            s.strich(CGPoint(x: x - 9, y: y), CGPoint(x: x + 9, y: y), 3, farbe)
            s.rechteck(x - 14.5, y - 7, 7, 14, 2, farbe)
            s.rechteck(x + 7.5, y - 7, 7, 14, 2, farbe)
        }
    }

    // Boden und Geräte
    if !a.requisiten.contains(where: { $0.typ == "laufboden" }) {
        s.strich(CGPoint(x: 14, y: 187), CGPoint(x: 226, y: 187), 2, Farbe.boden)
    }
    for o in a.requisiten {
        switch o.typ {
        case "laufboden":
            var innen = c
            innen.clip(to: Path(CGRect(x: 14, y: 180, width: 212, height: 14)))
            let si = Stift(c: innen)
            for n in -1..<8 {
                let x = Double(n) * 42 - P.anteil * (o.weg ?? 0)
                si.strich(CGPoint(x: x, y: 187), CGPoint(x: x + 30, y: 187), 2, Farbe.boden)
            }
        case "rechteck":
            s.rechteck(o.x ?? 0, o.y ?? 0, o.b ?? 0, o.h ?? 0, o.r ?? 3, Farbe.geraet)
        case "linie":
            s.strich(punkt(o.von), punkt(o.bis), o.breite ?? 4, Farbe.geraet)
        case "polster":
            s.strich(punkt(o.von), punkt(o.bis), o.breite ?? 8, Farbe.geraetHell)
        case "rolle":
            s.kreis(CGPoint(x: o.x ?? 0, y: o.y ?? 0), 5, Farbe.geraetHell, rand: true)
        case "schlitten":
            let h = P.punkt(o.an), w = (o.richtung ?? 0) * Double.pi / 180
            let ux = cos(w), uy = sin(w), nx = -sin(w), ny = cos(w)
            let mx = Double(h.x) + ux * 8 - nx * 4, my = Double(h.y) + uy * 8 - ny * 4
            s.strich(CGPoint(x: mx + nx * 20, y: my + ny * 20), CGPoint(x: mx - nx * 20, y: my - ny * 20), 6, Farbe.geraetHell)
            let g = CGPoint(x: mx + ux * 22 + nx * 6, y: my + uy * 22 + ny * 6)
            s.strich(CGPoint(x: mx, y: my), g, 5, Farbe.geraet)
            s.kreis(g, 16, Farbe.geraetHell, rand: true)
            s.kreis(g, 4, Farbe.linie)
        default:
            break
        }
    }

    func bein(_ b: Glied, _ fern: Bool) {
        let haut = fern ? Farbe.fern : Farbe.haut
        let aktiv = fern ? Farbe.aktivFern : Farbe.koralle
        s.keule(b.ende, b.zeh, 4.6, 3.2, fern ? Farbe.fern : Farbe.schuh)
        s.keule(b.mitte, b.ende, 6.4, 4, akt("waden") ? aktiv : haut)
        s.keule(P.hip, b.mitte, 9.5, 6.8, akt("oberschenkel") || akt("beinbeuger") ? aktiv : haut)
        let e = CGPoint(x: P.hip.x + (b.mitte.x - P.hip.x) * 0.42, y: P.hip.y + (b.mitte.y - P.hip.y) * 0.42)
        s.keule(P.hip, e, 10, 8.9, fern ? Farbe.hoseFern : Farbe.hose)
    }
    func arm(_ b: Glied, _ fern: Bool) {
        let haut = fern ? Farbe.fern : Farbe.haut
        let aktiv = fern ? Farbe.aktivFern : Farbe.koralle
        s.keule(P.schulter, b.mitte, 6.4, 4.8, akt("oberarm") ? aktiv : haut)
        s.keule(b.mitte, b.ende, 4.9, 3.4, akt("unterarm") ? aktiv : haut)
        if akt("schulter") { s.kreis(P.schulter, 6.6, aktiv) }
        s.kreis(b.ende, 4, haut, rand: true)
    }

    // Ferne Seite
    bein(P.beinL, true)
    for o in a.requisiten where o.typ == "hantel" && (o.an ?? "").hasSuffix("L") { hantel(o) }
    arm(P.armL, true)

    // Rumpf und Kopf
    let achse = CGVector(dx: sin(P.winkel), dy: -cos(P.winkel))
    let vorn = CGVector(dx: cos(P.winkel), dy: sin(P.winkel))
    func am(_ t: Double, _ v: Double) -> CGPoint {
        CGPoint(x: Double(P.hip.x) + Double(achse.dx) * Laenge.rumpf * t + Double(vorn.dx) * v,
                y: Double(P.hip.y) + Double(achse.dy) * Laenge.rumpf * t + Double(vorn.dy) * v)
    }
    s.keule(P.schulter, P.kopf, 4.5, 4.5, Farbe.haut)
    s.keule(P.hip, am(0.93, 0), 9.6, 11.6, Farbe.haut)
    if akt("brust") { s.strich(am(0.68, 7), am(0.88, 6), 8, Farbe.koralle) }
    if akt("ruecken") { s.strich(am(0.45, -5), am(0.9, -7), 7.5, Farbe.koralle) }
    if akt("bauch") { s.strich(am(0.2, 5), am(0.62, 6), 7, Farbe.koralle) }
    bein(P.beinR, false)
    if akt("po") { s.kreis(am(0, -4), 7, Farbe.koralle) }
    s.kreis(P.kopf, 10, Farbe.haut, rand: true)

    // Kabel, Gewicht, naher Arm, Griff
    for o in a.requisiten where o.typ == "kabel" { s.strich(punkt(o.von), P.punkt(o.an), 1.6, Farbe.geraetHell) }
    for o in a.requisiten where o.typ == "kettlebell" {
        let h = P.punkt(o.an)
        var ux = 0.0, uy = 1.0
        if o.arm == true {
            let e = P.armR.mitte
            let dx = Double(h.x - e.x), dy = Double(h.y - e.y), d = max(hypot(dx, dy), 0.001)
            ux = dx / d; uy = dy / d
        }
        let weit = o.oben == true ? 5.0 : 12.0
        s.kreis(CGPoint(x: Double(h.x) + ux * 2, y: Double(h.y) + uy * 2), 6, Farbe.geraet)
        s.kreis(CGPoint(x: Double(h.x) + ux * weit, y: Double(h.y) + uy * weit), 9, Farbe.geraetHell, rand: true)
    }
    for o in a.requisiten where o.typ == "hantel" && (o.an ?? "").hasSuffix("R") { hantel(o) }
    arm(P.armR, false)
    for o in a.requisiten where o.typ == "griff" { s.kreis(P.punkt(o.an), 4.6, Farbe.geraetHell, rand: true) }
}

/// Bewegte Figur. Antippen hält an.
struct FigurAnsicht: View {
    let uebung: Uebung
    var bewegt = true
    @Environment(\.accessibilityReduceMotion) private var wenigBewegung
    @State private var gehaltenBei: Double?
    @State private var beginn = Date()

    var body: some View {
        Group {
            if let a = uebung.animation {
                if bewegt {
                    TimelineView(.animation(minimumInterval: 1.0 / 40.0, paused: wenigBewegung || gehaltenBei != nil)) { zeitleiste in
                        let t = gehaltenBei ?? (wenigBewegung ? a.dauer * 0.45 : zeitleiste.date.timeIntervalSince(beginn))
                        bild(a, t)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        gehaltenBei = gehaltenBei == nil ? Date().timeIntervalSince(beginn) : nil
                    }
                } else {
                    bild(a, a.dauer * 0.45)
                }
            } else {
                Image(systemName: "dumbbell.fill")
                    .font(.largeTitle)
                    .foregroundStyle(Farbe.leise)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .aspectRatio(240.0 / 200.0, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("\(uebung.name), Bewegung")
    }

    private func bild(_ a: Bewegung, _ t: Double) -> some View {
        Canvas { kontext, groesse in
            zeichneFigur(kontext, a, zeit: t, breite: Double(groesse.width))
        }
    }
}

// MARK: Muskelkarte

struct KoerperAnsicht: View {
    let koerper: Koerper
    let uebung: Uebung
    let hinten: Bool

    var body: some View {
        Canvas { kontext, groesse in
            var c = kontext
            let s = Double(groesse.width) / koerper.breite
            c.scaleBy(x: s, y: s)
            let m = koerper.breite / 2
            let k = koerper.kopf
            c.fill(Path(ellipseIn: CGRect(x: m - k.rx, y: k.y - k.ry, width: 2 * k.rx, height: 2 * k.ry)), with: .color(Farbe.boden))
            let rechts = koerper.umriss.map { CGPoint(x: m + $0[0], y: $0[1]) }
            let links = koerper.umriss.reversed().map { CGPoint(x: m - $0[0], y: $0[1]) }
            c.fill(glatt(rechts + links), with: .color(Farbe.boden))
            let muskeln = hinten ? koerper.hinten : koerper.vorne
            for (name, punkte) in muskeln {
                let farbe = uebung.primaer.contains(name) ? Farbe.koralle : uebung.sekundaer.contains(name) ? Farbe.himmel : Farbe.geraet
                for v in [1.0, -1.0] {
                    c.fill(glatt(punkte.map { CGPoint(x: m + v * $0[0], y: $0[1]) }), with: .color(farbe))
                }
            }
        }
        .aspectRatio(CGFloat(koerper.breite / koerper.hoehe), contentMode: .fit)
        .accessibilityLabel(hinten ? "Körper von hinten" : "Körper von vorn")
    }

    private func glatt(_ p: [CGPoint]) -> Path {
        var pfad = Path()
        let n = p.count
        guard n > 2 else { return pfad }
        pfad.move(to: p[0])
        for i in 0..<n {
            let a = p[(i + n - 1) % n], b = p[i], d = p[(i + 1) % n], e = p[(i + 2) % n]
            pfad.addCurve(to: d,
                          control1: CGPoint(x: b.x + (d.x - a.x) / 6, y: b.y + (d.y - a.y) / 6),
                          control2: CGPoint(x: d.x - (e.x - b.x) / 6, y: d.y - (e.y - b.y) / 6))
        }
        pfad.closeSubpath()
        return pfad
    }
}
