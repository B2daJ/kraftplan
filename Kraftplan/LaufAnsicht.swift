import SwiftUI

struct LaufAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @Environment(Speicher.self) private var speicher
    @Environment(Gesundheit.self) private var gesundheit
    @State private var beendenFragen = false
    @State private var hilfe: Uebung?

    var body: some View {
        ZStack {
            Farbe.grund.ignoresSafeArea()
            if let d = sitzung.daten {
                VStack(spacing: 12) {
                    kopf(d)
                    fortschritt(d)
                    if let u = speicher.uebung(d.training.uebungen[d.index].uebung) {
                        SatzAnsicht(plan: d.training.uebungen[d.index], uebung: u, stand: d.uebungen[d.index])
                            .id(d.index)
                            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                    } else {
                        Spacer()
                        Text("Diese Übung fehlt auf dem iPhone. Bitte einmal abgleichen.").foregroundStyle(Farbe.leise)
                        Spacer()
                    }
                    fuss(d)
                }
                .padding(.horizontal, 16)
                .animation(.snappy, value: d.index)

                if let p = d.pause {
                    PausenAnsicht(pause: p, daten: d).transition(.opacity).zIndex(1)
                }
            }
        }
        .foregroundStyle(Farbe.text)
        .animation(.snappy, value: sitzung.daten?.pause)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .sheet(item: Binding(get: { blatt }, set: { if $0 == nil { sitzung.abschluss = false } })) { b in
            switch b {
            case .frage(let i): RueckmeldungAnsicht(index: i).interactiveDismissDisabled()
            case .abschluss: AbschlussAnsicht()
            }
        }
        .sheet(item: $hilfe) { u in NavigationStack { UebungAnsicht(uebung: u) } }
        .confirmationDialog("Training beenden?", isPresented: $beendenFragen, titleVisibility: .visible) {
            if sitzung.daten?.uebungen.contains(where: { !$0.saetze.isEmpty }) == true {
                Button("Beenden und speichern") { sitzung.abschluss = true }
            }
            Button("Verwerfen", role: .destructive) { gesundheit.beenden(); sitzung.verwerfen() }
            Button("Weiter trainieren", role: .cancel) {}
        }
    }

    /// Ein einziges Blatt, damit Rückmeldung und Abschluss sich nicht in die Quere kommen.
    private enum Blatt: Identifiable {
        case frage(Int), abschluss
        var id: Int {
            switch self {
            case .frage(let i): return i
            case .abschluss: return -1
            }
        }
    }

    private var blatt: Blatt? {
        if let i = sitzung.frage { return .frage(i) }
        return sitzung.abschluss ? .abschluss : nil
    }

    private func kopf(_ d: Sitzung.Daten) -> some View {
        HStack {
            rund("xmark", "Training beenden") { beendenFragen = true }
            Spacer()
            HStack(spacing: 16) {
                Text(d.start, style: .timer).font(.headline.monospacedDigit())
                PulsAnzeige()
            }
            Spacer()
            rund("questionmark", "Ausführung ansehen") { hilfe = speicher.uebung(d.training.uebungen[d.index].uebung) }
        }
        .padding(.top, 8)
    }

    private func rund(_ bild: String, _ name: String, _ tun: @escaping () -> Void) -> some View {
        Button(action: tun) {
            Image(systemName: bild).font(.headline).frame(width: 44, height: 44).background(Farbe.karte, in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }

    private func fortschritt(_ d: Sitzung.Daten) -> some View {
        HStack(spacing: 6) {
            ForEach(d.training.uebungen.indices, id: \.self) { i in
                let fertig = d.uebungen[i].saetze.count >= d.training.uebungen[i].saetze
                Capsule()
                    .fill(i == d.index ? Farbe.koralle : fertig ? Farbe.mint : Farbe.karteHell)
                    .frame(height: 5)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Übung \(d.index + 1) von \(d.training.uebungen.count)")
    }

    private func fuss(_ d: Sitzung.Daten) -> some View {
        HStack(spacing: 8) {
            Button("Zurück") { sitzung.springen(d.index - 1) }
                .buttonStyle(GrosserKnopf(still: true))
                .disabled(d.index == 0)
            if d.index < d.training.uebungen.count - 1 {
                Button("Weiter") { sitzung.springen(d.index + 1) }.buttonStyle(GrosserKnopf(still: true))
            } else {
                Button("Abschließen") { sitzung.abschluss = true }.buttonStyle(GrosserKnopf(still: true))
            }
        }
        .padding(.bottom, 8)
    }
}

/// Aktueller Puls. Ohne direkten Health-Zugang startet Antippen den Kurzbefehl.
struct PulsAnzeige: View {
    @Environment(Gesundheit.self) private var gesundheit

    var body: some View {
        if gesundheit.zugang == .direkt {
            inhalt.accessibilityLabel(gesundheit.puls.map { "Puls \(Int($0.wert))" } ?? "Noch kein Puls")
        } else {
            Button { gesundheit.kurzbefehlStarten() } label: { inhalt }
                .buttonStyle(.plain)
                .accessibilityLabel("Puls holen")
        }
    }

    private var inhalt: some View {
        HStack(spacing: 5) {
            Image(systemName: "heart.fill")
                .foregroundStyle(Farbe.koralle)
                .symbolEffect(.pulse, isActive: gesundheit.puls != nil)
            if let p = gesundheit.puls {
                Text("\(Int(p.wert.rounded()))").font(.headline.monospacedDigit()).contentTransition(.numericText())
            } else {
                Text(gesundheit.zugang == .direkt ? "–" : "holen").foregroundStyle(Farbe.leise)
            }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

struct SatzAnsicht: View {
    let plan: PlanUebung
    let uebung: Uebung
    let stand: EintragUebung
    @Environment(Sitzung.self) private var sitzung
    @Environment(Speicher.self) private var speicher
    @Environment(Gesundheit.self) private var gesundheit
    @State private var kg = 0.0
    @State private var wdh = 0.0
    @State private var bereit = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                UebungsBild(uebung: uebung)
                    .frame(maxWidth: .infinity, maxHeight: 250)
                    .background(Farbe.karte)
                    .clipShape(.rect(cornerRadius: 24))
                (Text(plan.nr + " ").foregroundStyle(Farbe.koralle) + Text(uebung.name)).font(.titelMittel)
                Text(zielText).foregroundStyle(Farbe.leise)
                if let l = speicher.letzterEintrag(uebung.id) {
                    Text("Letztes Mal: " + l.saetze.map(\.text).joined(separator: ", ")).foregroundStyle(Farbe.leise)
                }
                if let h = plan.hinweisText ?? speicher.hinweis(uebung.id) { ClaudeHinweis(text: h) }

                if bereit {
                    HStack(spacing: 10) {
                        if uebung.mitGewicht { WertFeld(titel: "kg", wert: $kg, schritt: 1) }
                        if uebung.mitZeit { halten } else {
                            WertFeld(titel: uebung.proSeite ? "Wdh. je Seite" : "Wiederholungen", wert: $wdh, schritt: 1)
                        }
                    }
                }
                if !uebung.mitZeit {
                    Button("Satz fertig") { eintragen(sek: nil) }.buttonStyle(GrosserKnopf())
                }
                ForEach(Array(stand.saetze.enumerated()), id: \.offset) { i, s in
                    HStack {
                        Text("Satz \(i + 1)")
                        Spacer()
                        Text(s.text).font(.headline.monospacedDigit())
                        Button { sitzung.loeschen(satz: s) } label: { Image(systemName: "trash").frame(width: 44, height: 44) }
                            .buttonStyle(.plain)
                            .foregroundStyle(Farbe.leise)
                            .accessibilityLabel("Satz \(i + 1) löschen")
                    }
                    Divider()
                }
            }
            .padding(.bottom, 12)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .onAppear(perform: vorbelegen)
    }

    private var zielText: String {
        let nr = min(stand.saetze.count + 1, max(plan.saetze, stand.saetze.count))
        var t = "Satz \(nr) von \(plan.saetze), Ziel \(plan.ziel(uebung))"
        if let z = plan.zielKg { t += ", \(z.kurz) kg" } else if let g = plan.gewicht { t += ", \(g)" }
        return t
    }

    private var halten: some View {
        Button {
            if let seit = sitzung.daten?.haltSeit {
                eintragen(sek: max(1, Int(Date().timeIntervalSince(seit))))
            } else {
                sitzung.haltStarten()
            }
        } label: {
            VStack(spacing: 4) {
                if let seit = sitzung.daten?.haltSeit {
                    TimelineView(.periodic(from: seit, by: 1)) { z in
                        Text(alsUhr(z.date.timeIntervalSince(seit))).font(.ziffern)
                    }
                    Text("Stoppen und speichern").font(.subheadline)
                } else {
                    Image(systemName: "stopwatch.fill").font(.title)
                    Text("Zeit starten").font(.headline)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 82)
            .foregroundStyle(Farbe.aufKoralle)
            .background(Farbe.koralle, in: .rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }

    private func vorbelegen() {
        let letzter = speicher.letzterEintrag(uebung.id)
        let i = stand.saetze.count
        let alt = letzter.flatMap { $0.saetze.indices.contains(i) ? $0.saetze[i] : $0.saetze.last }
        let richtwert = plan.gewicht.flatMap { Double(eingabe: String($0.prefix { $0.isNumber || $0 == "," })) }
        kg = stand.saetze.last?.kg ?? plan.zielKg ?? alt?.kg ?? richtwert ?? 0
        wdh = Double(stand.saetze.last?.wdh ?? alt?.wdh ?? Int(plan.bis))
        bereit = true
    }

    private func eintragen(sek: Int?) {
        sitzung.eintragen(Satz(kg: uebung.mitGewicht ? kg : nil, wdh: sek == nil ? Int(wdh) : nil, sek: sek, zeit: Date(),
                               puls: gesundheit.puls.map { Int($0.wert.rounded()) }))
    }
}

struct PausenAnsicht: View {
    let pause: Sitzung.Pause
    let daten: Sitzung.Daten
    @Environment(Sitzung.self) private var sitzung
    @Environment(Speicher.self) private var speicher

    var body: some View {
        TimelineView(.periodic(from: pause.beginn, by: 0.1)) { z in
            let rest = pause.bis.timeIntervalSince(z.date)
            let gesamt = max(pause.bis.timeIntervalSince(pause.beginn), 1)
            VStack(spacing: 24) {
                Text("Pause").font(.titelMittel)
                ZStack {
                    Circle().stroke(Farbe.karteHell, lineWidth: 18)
                    Circle()
                        .trim(from: 0, to: min(1, max(0, rest / gesamt)))
                        .stroke(rest < 10 ? Farbe.mint : Farbe.koralle, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text(alsUhr(rest.rounded(.up)))
                            .font(.system(size: 76, weight: .bold).width(.expanded).monospacedDigit())
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                        PulsAnzeige()
                    }
                    .padding(30)
                }
                .frame(maxWidth: 300)
                HStack(spacing: 8) {
                    Button("−15 Sek.") { sitzung.pauseAendern(-15) }.buttonStyle(GrosserKnopf(still: true))
                    Button("+15 Sek.") { sitzung.pauseAendern(15) }.buttonStyle(GrosserKnopf(still: true))
                    Button("Weiter") { sitzung.pauseBeenden(signal: false) }.buttonStyle(GrosserKnopf())
                }
                danach
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Farbe.grund.ignoresSafeArea())
            .onChange(of: rest <= 0, initial: true) { _, vorbei in
                if vorbei { sitzung.pauseBeenden(signal: true) }
            }
        }
    }

    @ViewBuilder
    private var danach: some View {
        let e = daten.training.uebungen[pause.ziel]
        if let u = speicher.uebung(e.uebung) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Danach").foregroundStyle(Farbe.leise)
                UebungsZeile(uebung: u, nr: e.nr, info: "Satz \(daten.uebungen[pause.ziel].saetze.count + 1) von \(e.saetze)")
            }
        }
    }
}

struct RueckmeldungAnsicht: View {
    let index: Int
    @Environment(Sitzung.self) private var sitzung
    @Environment(Speicher.self) private var speicher
    @State private var gefuehl: Gefuehl = .passt
    @State private var schmerzt = false
    @State private var schmerz = ""
    @State private var notiz = ""

    private var name: String {
        guard let d = sitzung.daten else { return "die Übung" }
        return speicher.uebung(d.uebungen[index].uebung)?.name ?? "die Übung"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Wie war \(name)?").font(.titelMittel)
                Text("Danach plant Claude dein nächstes Gewicht.").foregroundStyle(Farbe.leise)
                HStack(spacing: 8) {
                    ForEach(Gefuehl.allCases) { g in
                        Button(g.titel) { gefuehl = g }
                            .buttonStyle(GrosserKnopf(still: gefuehl != g))
                            .accessibilityAddTraits(gefuehl == g ? .isSelected : [])
                    }
                }
                .sensoryFeedback(.selection, trigger: gefuehl)
                Toggle("Ich hatte Schmerzen", isOn: $schmerzt.animation())
                if schmerzt { feld("Wo und wie? Zum Beispiel: Schulter links, ziehend", $schmerz) }
                feld("Notiz (freiwillig)", $notiz)
                Button("Speichern") {
                    sitzung.rueckmeldung(index, gefuehl, schmerz: schmerzt ? (schmerz.isEmpty ? "ja, ohne nähere Angabe" : schmerz) : "", notiz: notiz)
                }
                .buttonStyle(GrosserKnopf())
            }
            .padding(20)
        }
        .grund()
        .presentationDetents([.medium, .large])
    }

    private func feld(_ hinweis: String, _ text: Binding<String>) -> some View {
        TextField(hinweis, text: text, axis: .vertical)
            .padding(14)
            .background(Farbe.karte, in: .rect(cornerRadius: 14))
    }
}

struct AbschlussAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @Environment(Speicher.self) private var speicher
    @Environment(Gesundheit.self) private var gesundheit
    @State private var anstrengung = 6.0
    @State private var notiz = ""
    @State private var gespeichert = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Training geschafft").font(.titelGross)
                if let d = sitzung.daten {
                    let saetze = d.uebungen.flatMap(\.saetze)
                    let volumen = saetze.reduce(0.0) { $0 + ($1.kg ?? 0) * Double($1.wdh ?? 0) }
                    HStack {
                        zahl("\(saetze.count)", "Sätze")
                        zahl(volumen.formatted(.number.precision(.fractionLength(0))), "kg bewegt")
                        zahl("\(max(1, Int(Date().timeIntervalSince(d.start) / 60)))", "Minuten")
                    }
                    ForEach(Array(d.uebungen.enumerated()), id: \.offset) { _, u in
                        if !u.saetze.isEmpty {
                            HStack(alignment: .top) {
                                Text(speicher.uebung(u.uebung)?.name ?? u.uebung)
                                Spacer()
                                Text(u.gefuehl?.titel ?? "").foregroundStyle(Farbe.leise)
                            }
                            Divider()
                        }
                    }
                }
                VStack(alignment: .leading) {
                    Text("Wie anstrengend war es? \(Int(anstrengung)) von 10").font(.headline)
                    Slider(value: $anstrengung, in: 1...10, step: 1) { Text("Anstrengung") }
                        .sensoryFeedback(.selection, trigger: anstrengung)
                }
                TextField("Notiz (freiwillig)", text: $notiz, axis: .vertical)
                    .padding(14)
                    .background(Farbe.karte, in: .rect(cornerRadius: 14))
                Button("Training speichern", action: speichern).buttonStyle(GrosserKnopf()).disabled(gespeichert)
                if gesundheit.zugang != .direkt {
                    Text("Danach holt der Kurzbefehl den Puls für das ganze Training.").font(.subheadline).foregroundStyle(Farbe.leise)
                }
            }
            .padding(20)
        }
        .grund()
        .sensoryFeedback(.success, trigger: gespeichert)
    }

    private func zahl(_ wert: String, _ name: String) -> some View {
        VStack(alignment: .leading) {
            Text(wert).font(.ziffern).minimumScaleFactor(0.5).lineLimit(1)
            Text(name).font(.subheadline).foregroundStyle(Farbe.leise)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func speichern() {
        guard !gespeichert, let start = sitzung.daten?.start else { return }
        let punkte = gesundheit.werte(von: start, bis: Date())
        guard let e = sitzung.eintrag(anstrengung: Int(anstrengung), notiz: notiz, punkte: punkte) else { return }
        gespeichert = true
        if !e.uebungen.isEmpty { speicher.sichern(e) }
        gesundheit.beenden()
        sitzung.verwerfen()
        if gesundheit.zugang != .direkt && UserDefaults.standard.bool(forKey: "kurzbefehlBereit") { gesundheit.kurzbefehlStarten() }
    }
}
