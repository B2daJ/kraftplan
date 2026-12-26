import SwiftUI

struct MehrAnsicht: View {
    @Environment(Speicher.self) private var speicher
    @Environment(Gesundheit.self) private var gesundheit
    @AppStorage("kurzbefehlBereit") private var kurzbefehlBereit = false
    @AppStorage("gesundheitTeilen") private var teilen = false
    @State private var adresse = ""
    @State private var passwort = ""
    @State private var meldung: String?
    @State private var laedt = false

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section {
                    if speicher.verbunden {
                        LabeledContent("Server", value: speicher.adresse)
                        LabeledContent("Letzter Abgleich", value: speicher.letzterAbgleich?.formatted(date: .abbreviated, time: .shortened) ?? "noch keiner")
                        if speicher.offeneAnzahl > 0 { LabeledContent("Noch nicht übertragen", value: "\(speicher.offeneAnzahl)") }
                        if let f = speicher.fehler { Text(f).foregroundStyle(Farbe.koralle) }
                        Button(speicher.gleichtAb ? "Gleicht ab …" : "Jetzt abgleichen") { Task { await speicher.abgleichen() } }.disabled(speicher.gleichtAb)
                        Button("Verbindung trennen", role: .destructive) { speicher.trennen() }
                    } else {
                        TextField("https://training.asbemj.com", text: $adresse)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                        SecureField("Passwort des Trainings-Servers", text: $passwort).textContentType(.password)
                        if let meldung { Text(meldung).foregroundStyle(Farbe.koralle) }
                        Button(laedt ? "Verbindet …" : "Verbinden", action: verbinden).disabled(laedt || passwort.isEmpty)
                    }
                } header: {
                    Text("Claude")
                } footer: {
                    Text("Über deinen Server liest Claude jedes gespeicherte Training und schickt Gewichte und Rückmeldungen zurück.")
                }

                Section {
                    if gesundheit.zugang == .direkt {
                        Label("Direkter Zugriff auf Apple Health", systemImage: "checkmark.circle.fill")
                        Toggle("Schlaf, Ruhepuls und Gewicht mit Claude teilen", isOn: $teilen)
                    } else {
                        Toggle("Kurzbefehl „\(Gesundheit.kurzbefehl)“ ist eingerichtet", isOn: $kurzbefehlBereit)
                        Button("Kurzbefehl testen") { gesundheit.kurzbefehlStarten() }
                        if let p = gesundheit.punkte.last {
                            LabeledContent("Zuletzt empfangen", value: "\(Int(p.wert)) um \(p.zeit.formatted(date: .omitted, time: .shortened))")
                        }
                    }
                } header: {
                    Text("Puls")
                } footer: {
                    Text(gesundheit.zugang == .direkt
                         ? "Starte auf der Apple Watch „Krafttraining“, dann kommen laufend Pulswerte."
                         : "Diese Installation hat kein Recht auf Apple Health. Der Kurzbefehl liest den Puls und gibt ihn an die App weiter. Starte dafür auf der Apple Watch „Krafttraining“.")
                }

                Section("Plan") {
                    LabeledContent("Name", value: speicher.plan.name)
                    LabeledContent("Fassung", value: "\(speicher.plan.version)")
                    if !speicher.plan.hinweis.isEmpty { Text(speicher.plan.hinweis).foregroundStyle(Farbe.leise) }
                }
                }
                .listRowBackground(Farbe.karte)
            }
            .scrollContentBackground(.hidden)
            .grund()
            .navigationTitle("Mehr")
            .onAppear { if adresse.isEmpty { adresse = speicher.adresse } }
        }
    }

    private func verbinden() {
        laedt = true
        meldung = nil
        Task {
            do {
                try await speicher.verbinden(adresse: adresse, passwort: passwort)
                passwort = ""
            } catch {
                meldung = error.localizedDescription
            }
            laedt = false
        }
    }
}
