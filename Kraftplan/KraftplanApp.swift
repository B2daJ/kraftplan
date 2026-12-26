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
            Hauptansicht()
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
