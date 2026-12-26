import SwiftUI

struct VerlaufAnsicht: View {
    @Environment(Speicher.self) private var speicher

    private var dieseWoche: Int {
        speicher.trainings.filter { Calendar.current.isDate($0.start, equalTo: Date(), toGranularity: .weekOfYear) }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if speicher.trainings.isEmpty {
                        Text("Noch kein Training eingetragen. Hier siehst du später jeden Satz, deinen Puls und die Rückmeldung von Claude.").foregroundStyle(Farbe.leise)
                    } else {
                        Text(dieseWoche == 1 ? "1 Training in dieser Woche" : "\(dieseWoche) Trainings in dieser Woche").font(.titelMittel)
                        ForEach(speicher.trainings) { e in
                            NavigationLink(value: e) { zeile(e) }.buttonStyle(.plain)
                            Divider()
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
            .grund()
            .navigationTitle("Verlauf")
            .refreshable { await speicher.abgleichen() }
            .navigationDestination(for: Eintrag.self) { EintragAnsicht(eintrag: $0) }
        }
    }

    private func zeile(_ e: Eintrag) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(e.name).font(.headline)
                Text("\(e.start.formatted(.dateTime.weekday(.wide).day().month(.wide))), \(e.satzZahl) Sätze").font(.subheadline).foregroundStyle(Farbe.leise)
            }
            Spacer()
            if e.rueckmeldung != nil { Image(systemName: "bubble.left.fill").foregroundStyle(Farbe.himmel).accessibilityLabel("Rückmeldung von Claude") }
            Image(systemName: "chevron.right").foregroundStyle(Farbe.leise)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}

struct EintragAnsicht: View {
    let eintrag: Eintrag
    @Environment(Speicher.self) private var speicher
    @Environment(Gesundheit.self) private var gesundheit
    @Environment(\.dismiss) private var schliessen
    @State private var loeschen = false

    private var e: Eintrag { speicher.trainings.first { $0.id == eintrag.id } ?? eintrag }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(e.start.formatted(date: .complete, time: .shortened)).foregroundStyle(Farbe.leise)
                if let r = e.rueckmeldung { ClaudeHinweis(text: r.gesamt) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)], alignment: .leading, spacing: 14) {
                    wert("\(max(1, Int(e.ende.timeIntervalSince(e.start) / 60)))", "Minuten")
                    if e.volumen > 0 { wert(e.volumen.formatted(.number.precision(.fractionLength(0))), "kg bewegt") }
                    if let p = e.pulsMittel { wert("\(p)", "Puls im Mittel") }
                    if let p = e.pulsMax { wert("\(p)", "Höchster Puls") }
                    if let a = e.anstrengung { wert("\(a)", "Anstrengung von 10") }
                }
                if e.pulsMittel == nil && gesundheit.zugang != .direkt {
                    Button("Puls nachtragen") { gesundheit.kurzbefehlStarten() }.buttonStyle(GrosserKnopf(still: true))
                }
                ForEach(Array(e.uebungen.enumerated()), id: \.offset) { _, u in uebung(u) }
                if let n = e.notiz { Bereich(titel: "Notiz") { Text(n) } }
                Button("Training löschen", role: .destructive) { loeschen = true }.frame(minHeight: 44)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
        .grund()
        .navigationTitle(e.name)
        .confirmationDialog("Dieses Training endgültig löschen?", isPresented: $loeschen, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) { speicher.loeschen(e); schliessen() }
        }
    }

    private func wert(_ zahl: String, _ name: String) -> some View {
        VStack(alignment: .leading) {
            Text(zahl).font(.ziffern)
            Text(name).font(.subheadline).foregroundStyle(Farbe.leise)
        }
    }

    private func uebung(_ u: EintragUebung) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(speicher.uebung(u.uebung)?.name ?? u.uebung).font(.headline)
                Spacer()
                Text(u.gefuehl?.titel ?? "").font(.subheadline).foregroundStyle(Farbe.leise)
            }
            ForEach(Array(u.saetze.enumerated()), id: \.offset) { _, s in
                HStack {
                    Text(s.text)
                    Spacer()
                    if let p = s.puls { Label("\(p)", systemImage: "heart.fill").font(.subheadline).foregroundStyle(Farbe.leise) }
                }
            }
            if let s = u.schmerz { Label(s, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Farbe.koralle) }
            if let n = u.notiz { Text(n).foregroundStyle(Farbe.leise) }
            if let z = e.rueckmeldung?.uebungen.first(where: { $0.uebung == u.uebung }) { ClaudeHinweis(text: z.text) }
            Divider().padding(.top, 6)
        }
    }
}
