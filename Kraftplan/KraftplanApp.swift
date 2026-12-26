import SwiftUI

@main
struct KraftplanApp: App {
    @State private var speicher = Speicher()
    @State private var gesundheit = Gesundheit()
    @State private var sitzung = Sitzung()
    @AppStorage("gesundheitTeilen") private var teilen = false
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Pruefansicht()
                .environment(speicher)
                .environment(gesundheit)
                .environment(sitzung)
                .preferredColorScheme(.dark)
                .tint(Farbe.koralle)
                .task {
                    await gesundheit.vorbereiten()
                    if let start = sitzung.daten?.start { gesundheit.beginnen(seit: start) }
                    await abgleichen()
                }
                .onOpenURL { url in
                    speicher.pulsErgaenzen(gesundheit.empfangen(url))
                }
                .onChange(of: phase) { _, neu in
                    if neu == .active { Task { await abgleichen() } }
                }
        }
    }

    private func abgleichen() async {
        guard speicher.verbunden else { return }
        var werte: [Tageswert] = []
        if teilen { werte = await gesundheit.tageswerte() }
        await speicher.abgleichen(gesundheit: werte)
    }
}

struct Hauptansicht: View {
    @Environment(Sitzung.self) private var sitzung

    var body: some View {
        TabView {
            TrainingsAnsicht()
                .tabItem { Label("Trainings", systemImage: "list.clipboard.fill") }
            UebungenAnsicht()
                .tabItem { Label("Übungen", systemImage: "dumbbell.fill") }
            VerlaufAnsicht()
                .tabItem { Label("Verlauf", systemImage: "calendar") }
            MehrAnsicht()
                .tabItem { Label("Mehr", systemImage: "ellipsis") }
        }
        .fullScreenCover(isPresented: Binding(get: { sitzung.laeuft }, set: { _ in })) {
            LaufAnsicht()
        }
    }
}

struct Pruefansicht: View {
    @Environment(Speicher.self) private var speicher
    @Environment(Sitzung.self) private var sitzung
    @Environment(Gesundheit.self) private var gesundheit
    private let zeige = UserDefaults.standard.string(forKey: "zeige") ?? ""
    var body: some View {
        Group {
            switch zeige {
            case "training": NavigationStack { TrainingAnsicht(training: speicher.plan.trainings[0]) }
            case "uebung": NavigationStack { UebungAnsicht(uebung: speicher.uebung("beinpresse")!) }
            case "uebungen": UebungenAnsicht()
            case "verlauf": VerlaufAnsicht()
            case "eintrag": if let e = speicher.trainings.first { NavigationStack { EintragAnsicht(eintrag: e) } }
            case "mehr": MehrAnsicht()
            default: Hauptansicht()
            }
        }
        .task {
            guard ["lauf", "pause", "frage", "ende", "halten", "speichern"].contains(zeige) else { return }
            sitzung.verwerfen()
            try? await Task.sleep(for: .seconds(1))
            sitzung.starten(speicher.plan.trainings[0])
            let a = "2026-01-01T10:00:00+01:00;118"
            print("PULS", Gesundheit.lesen(a + "|" + a.replacingOccurrences(of: "+", with: " ") + "|x;y").count)
            _ = gesundheit.empfangen(URL(string: "kraftplan://puls?d=" + (Json.jetzt + ";131").addingPercentEncoding(withAllowedCharacters: .alphanumerics)!)!)
            try? await Task.sleep(for: .seconds(1))
            @MainActor func satz() { sitzung.eintragen(Satz(kg: 12, wdh: 12, zeit: Date(), puls: 131)) }
            if zeige == "halten" { sitzung.springen(5); sitzung.haltStarten() }
            if ["pause", "frage", "ende", "speichern"].contains(zeige) { satz(); try? await Task.sleep(for: .milliseconds(300)); satz() }
            if zeige == "frage" { sitzung.pauseBeenden(signal: false); satz() }
            if ["ende", "speichern"].contains(zeige) {
                for _ in 0..<40 where !sitzung.abschluss {
                    if sitzung.daten?.pause != nil { sitzung.pauseBeenden(signal: false) }
                    if let f = sitzung.frage { sitzung.rueckmeldung(f, .passt, schmerz: f == 2 ? "Schulter links" : "", notiz: "") } else { satz() }
                    try? await Task.sleep(for: .milliseconds(150))
                }
                print("SAETZE", sitzung.daten?.uebungen.map(\.saetze.count) ?? [])
            }
            if zeige == "speichern" {
                try? await Task.sleep(for: .seconds(1))
                if var e = sitzung.eintrag(anstrengung: 7, notiz: "", punkte: gesundheit.werte(von: Date().addingTimeInterval(-600), bis: Date())) {
                    e.rueckmeldung = Rueckmeldung(gesamt: "Starkes Training.", uebungen: [.init(uebung: "goblet-squat", text: "Nächstes Mal 14 kg.")])
                    speicher.sichern(e)
                }
                sitzung.verwerfen()
            }
        }
    }
}
extension Json { static var jetzt: String { ISO8601DateFormatter().string(from: Date()) } }
