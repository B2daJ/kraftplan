import SwiftUI

struct TrainingsAnsicht: View {
    @Environment(Speicher.self) private var speicher
    @State private var archiv = false

    private var liste: [PlanTraining] { speicher.plan.trainings.filter { $0.archiviert == archiv } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Picker("Ansicht", selection: $archiv) {
                        Text("Trainings").tag(false)
                        Text("Archiv").tag(true)
                    }
                    .pickerStyle(.segmented)

                    if !archiv, let t = speicher.naechstes { NavigationLink(value: t) { held(t) }.buttonStyle(.plain) }

                    if liste.isEmpty {
                        Text(archiv ? "Hier landen Trainings, die Claude aus deinem Plan nimmt." : "Kein Training im Plan.")
                            .foregroundStyle(Farbe.leise)
                    } else {
                        Bereich(titel: archiv ? "Archiv" : "Alle Trainings") {
                            ForEach(liste) { t in
                                NavigationLink(value: t) { zeile(t) }.buttonStyle(.plain)
                                Divider()
                            }
                        }
                    }
                }
                .padding(16)
            }
            .grund()
            .navigationTitle("Dein Training")
            .refreshable { await speicher.abgleichen() }
            .navigationDestination(for: PlanTraining.self) { TrainingAnsicht(training: $0) }
        }
    }

    private func held(_ t: PlanTraining) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let e = t.uebungen.first, let u = speicher.uebung(e.uebung) {
                UebungsBild(uebung: u).allowsHitTesting(false).clipShape(.rect(cornerRadius: 16))
            }
            Text("Als Nächstes").foregroundStyle(Farbe.leise)
            Text(t.name).font(.titelMittel)
            Text("\(t.fokus), \(t.uebungen.count) Übungen, etwa \(t.minuten) Min.").foregroundStyle(Farbe.leise)
            Text("Ansehen")
                .font(.headline)
                .foregroundStyle(Farbe.aufKoralle)
                .padding(.horizontal, 20)
                .frame(minHeight: 44)
                .background(Farbe.koralle, in: .rect(cornerRadius: 12))
                .padding(.top, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Farbe.karteHell, in: .rect(cornerRadius: 24))
    }

    private func zeile(_ t: PlanTraining) -> some View {
        let letztes = speicher.trainings.first { $0.training == t.id }
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(t.name).font(.headline)
                Text([t.tag, t.fokus].filter { !$0.isEmpty }.joined(separator: ", ")).font(.subheadline).foregroundStyle(Farbe.leise)
            }
            Spacer()
            if let letztes {
                Text("zuletzt \(letztes.start.formatted(.dateTime.day().month(.twoDigits)))").font(.subheadline).foregroundStyle(Farbe.leise)
            }
            Image(systemName: "chevron.right").foregroundStyle(Farbe.leise)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

struct TrainingAnsicht: View {
    let training: PlanTraining
    @Environment(Speicher.self) private var speicher
    @Environment(Gesundheit.self) private var gesundheit
    @Environment(Sitzung.self) private var sitzung

    /// Nach einem Abgleich gilt die neue Fassung.
    private var t: PlanTraining { speicher.plan.trainings.first { $0.id == training.id } ?? training }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("\(t.fokus). Gleicher Buchstabe heißt: Übungen im Wechsel.").foregroundStyle(Farbe.leise)
                liste("Aufwärmen", t.aufwaermen)
                ForEach(Array(t.uebungen.enumerated()), id: \.offset) { _, e in
                    if let u = speicher.uebung(e.uebung) {
                        NavigationLink { UebungAnsicht(uebung: u) } label: {
                            UebungsZeile(uebung: u, nr: e.nr, info: "\(e.saetze) × \(e.ziel(u)), \(e.pause) Sek. Pause")
                        }
                        .buttonStyle(.plain)
                        if let h = e.hinweisText { ClaudeHinweis(text: h) }
                        Divider()
                    }
                }
                liste("Abkühlen", t.abkuehlen)
            }
            .padding(16)
        }
        .grund()
        .navigationTitle(t.name)
        .safeAreaInset(edge: .bottom) {
            Button("Training starten") {
                sitzung.starten(t)
                if let start = sitzung.daten?.start { gesundheit.beginnen(seit: start) }
            }
            .buttonStyle(GrosserKnopf())
            .padding(16)
            .sensoryFeedback(.success, trigger: sitzung.laeuft)
        }
    }

    @ViewBuilder
    private func liste(_ titel: String, _ zeilen: [String]) -> some View {
        if !zeilen.isEmpty {
            DisclosureGroup(titel) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(zeilen, id: \.self) { Text($0) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
            }
            .padding(14)
            .background(Farbe.karte, in: .rect(cornerRadius: 16))
        }
    }
}
