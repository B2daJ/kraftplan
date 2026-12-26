import Charts
import SwiftUI

struct UebungenAnsicht: View {
    @Environment(Speicher.self) private var speicher
    @State private var suche = ""

    private struct Gruppe: Identifiable {
        let name: String
        let liste: [Uebung]
        var id: String { name }
    }

    private var gruppen: [Gruppe] {
        let treffer = speicher.uebungen.filter { suche.isEmpty || $0.name.localizedStandardContains(suche) || $0.gruppe.localizedStandardContains(suche) }
        let sortiert = Dictionary(grouping: treffer, by: \.gruppe).map { eintrag in
            Gruppe(name: eintrag.key, liste: eintrag.value.sorted { $0.name < $1.name })
        }
        return sortiert.sorted { $0.name < $1.name }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(gruppen) { g in
                        Bereich(titel: g.name) {
                            ForEach(g.liste) { u in
                                NavigationLink { UebungAnsicht(uebung: u) } label: { UebungsZeile(uebung: u, info: u.geraet) }
                                    .buttonStyle(.plain)
                                Divider()
                            }
                        }
                    }
                    if gruppen.isEmpty { Text("Keine Übung gefunden.").foregroundStyle(Farbe.leise) }
                }
                .padding(16)
            }
            .grund()
            .navigationTitle("Übungen")
            .searchable(text: $suche, prompt: "Übung oder Muskelgruppe")
        }
    }
}

struct UebungAnsicht: View {
    enum Sicht: String, CaseIterable, Identifiable {
        case bewegung = "Bewegung", muskeln = "Muskeln", text = "Ausführung", verlauf = "Verlauf"
        var id: String { rawValue }
    }
    let uebung: Uebung
    @Environment(Speicher.self) private var speicher
    @State private var sicht: Sicht = .bewegung

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !uebung.geraet.isEmpty { Text(uebung.geraet).foregroundStyle(Farbe.leise) }
                Picker("Ansicht", selection: $sicht) {
                    ForEach(Sicht.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                switch sicht {
                case .bewegung: bewegung
                case .muskeln: muskeln
                case .text: ausfuehrung
                case .verlauf: VerlaufEinerUebung(uebung: uebung)
                }
            }
            .padding(16)
        }
        .grund()
        .navigationTitle(uebung.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var bewegung: some View {
        VStack(alignment: .leading, spacing: 12) {
            UebungsBild(uebung: uebung).background(Farbe.karte).clipShape(.rect(cornerRadius: 24))
            Text(uebung.video == nil ? "Antippen hält die Bewegung an. \(uebung.animation?.hinweis ?? "")" : "Antippen hält das Video an. Die arbeitenden Muskeln sind rötlich hervorgehoben.").font(.subheadline).foregroundStyle(Farbe.leise)
            Text(uebung.kurz)
            if let h = speicher.hinweis(uebung.id) { ClaudeHinweis(text: h) }
        }
    }

    private var muskeln: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                KoerperAnsicht(koerper: speicher.koerper, uebung: uebung, hinten: false)
                KoerperAnsicht(koerper: speicher.koerper, uebung: uebung, hinten: true)
            }
            namen("Hauptmuskeln", uebung.primaer, Farbe.koralle)
            namen("Arbeiten mit", uebung.sekundaer, Farbe.himmel)
        }
    }

    @ViewBuilder
    private func namen(_ titel: String, _ liste: [String], _ farbe: Color) -> some View {
        if !liste.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(titel).font(.headline).foregroundStyle(farbe)
                Text(liste.map { speicher.koerper.namen[$0] ?? $0 }.joined(separator: ", "))
            }
        }
    }

    private var ausfuehrung: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(uebung.schritte.enumerated()), id: \.offset) { i, s in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(i + 1)").font(.headline).foregroundStyle(Farbe.koralle)
                        Text(s)
                    }
                }
            }
            if !uebung.fehler.isEmpty {
                Bereich(titel: "Darauf achten") {
                    ForEach(uebung.fehler, id: \.self) { Label($0, systemImage: "exclamationmark.triangle") }
                }
            }
            if !uebung.atmung.isEmpty { Bereich(titel: "Atmung") { Text(uebung.atmung) } }
            if !uebung.leichter.isEmpty { Bereich(titel: "Leichter") { Text(uebung.leichter) } }
        }
    }
}

struct VerlaufEinerUebung: View {
    let uebung: Uebung
    @Environment(Speicher.self) private var speicher

    private struct Punkt: Identifiable { let id: String; let datum: Date; let wert: Double; let saetze: [Satz] }

    private var punkte: [Punkt] {
        speicher.trainings.reversed().compactMap { t in
            guard let u = t.uebungen.first(where: { $0.uebung == uebung.id }), !u.saetze.isEmpty else { return nil }
            let werte = u.saetze.map { s -> Double in
                if uebung.mitGewicht { return s.kg ?? 0 }
                return Double(uebung.mitZeit ? (s.sek ?? 0) : (s.wdh ?? 0))
            }
            return Punkt(id: t.id, datum: t.start, wert: werte.max() ?? 0, saetze: u.saetze)
        }
    }

    var body: some View {
        let p = punkte
        if p.isEmpty {
            Text("Noch nichts eingetragen.").foregroundStyle(Farbe.leise)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                Text(uebung.mitGewicht ? "Höchstes Gewicht in kg" : uebung.mitZeit ? "Längster Satz in Sekunden" : "Meiste Wiederholungen").font(.headline)
                Chart(p) { x in
                    LineMark(x: .value("Datum", x.datum), y: .value("Wert", x.wert)).foregroundStyle(Farbe.koralle)
                    PointMark(x: .value("Datum", x.datum), y: .value("Wert", x.wert)).foregroundStyle(Farbe.koralle)
                }
                .frame(height: 200)
                ForEach(p.reversed()) { x in
                    HStack(alignment: .top) {
                        Text(x.datum.formatted(date: .abbreviated, time: .omitted))
                        Spacer()
                        Text(x.saetze.map(\.text).joined(separator: "\n")).multilineTextAlignment(.trailing).foregroundStyle(Farbe.leise)
                    }
                    Divider()
                }
            }
        }
    }
}
