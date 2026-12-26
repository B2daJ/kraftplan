import Foundation
import Observation
import Security

struct Meldung: LocalizedError {
    let text: String
    var errorDescription: String? { text }
}

/// Plan, Trainings und Abgleich mit dem Server. Alles liegt auch auf dem iPhone,
/// die App funktioniert also ohne Netz und ohne Server.
@MainActor
@Observable
final class Speicher {
    private struct Ablage: Codable {
        var trainings: [Eintrag] = []
        var offen: Set<String> = []
        var geloescht: Set<String> = []
    }
    private struct Stand: Decodable {
        let plan: Plan
        let eigeneUebungen: [Uebung]
        let trainings: [Eintrag]
    }

    private(set) var plan: Plan
    private(set) var uebungen: [Uebung]
    let koerper: Koerper
    private var ablage = Ablage()

    private(set) var letzterAbgleich: Date?
    private(set) var gleichtAb = false
    var fehler: String?
    private(set) var adresse: String
    private(set) var verbunden: Bool

    var trainings: [Eintrag] { ablage.trainings.sorted { $0.start > $1.start } }
    var offeneAnzahl: Int { ablage.offen.count + ablage.geloescht.count }

    init() {
        let grund: [Uebung] = Self.beigelegt("uebungen")
        uebungen = grund
        plan = Self.beigelegt("plan")
        koerper = Self.beigelegt("koerper")
        adresse = UserDefaults.standard.string(forKey: "adresse") ?? "https://training.asbemj.com"
        verbunden = Schluesselbund.lesen() != nil
        letzterAbgleich = UserDefaults.standard.object(forKey: "abgleich") as? Date
        if let d = try? Data(contentsOf: Self.datei("trainings.json")), let a = try? Json.leser.decode(Ablage.self, from: d) { ablage = a }
        if let d = try? Data(contentsOf: Self.datei("stand.json")), let s = try? Json.leser.decode(Stand.self, from: d) {
            plan = s.plan
            uebungen = grund + s.eigeneUebungen
        }
    }

    func uebung(_ id: String) -> Uebung? { uebungen.first { $0.id == id } }

    /// Das Training nach dem zuletzt gemachten.
    var naechstes: PlanTraining? {
        let aktiv = plan.trainings.filter { !$0.archiviert }
        guard let letztes = trainings.first, let i = aktiv.firstIndex(where: { $0.id == letztes.training }) else { return aktiv.first }
        return aktiv[(i + 1) % aktiv.count]
    }

    func letzterEintrag(_ uebung: String) -> EintragUebung? {
        for t in trainings {
            if let u = t.uebungen.first(where: { $0.uebung == uebung && !$0.saetze.isEmpty }) { return u }
        }
        return nil
    }

    /// Neuester Hinweis von Claude zu einer Übung.
    func hinweis(_ uebung: String) -> String? {
        for t in trainings {
            if let z = t.rueckmeldung?.uebungen.first(where: { $0.uebung == uebung }) { return z.text }
        }
        return nil
    }

    // MARK: Ändern

    func sichern(_ e: Eintrag) {
        if let i = ablage.trainings.firstIndex(where: { $0.id == e.id }) { ablage.trainings[i] = e } else { ablage.trainings.append(e) }
        ablage.offen.insert(e.id)
        schreiben()
        Task { await abgleichen() }
    }

    func loeschen(_ e: Eintrag) {
        ablage.trainings.removeAll { $0.id == e.id }
        ablage.offen.remove(e.id)
        ablage.geloescht.insert(e.id)
        schreiben()
        Task { await abgleichen() }
    }

    /// Ergänzt Pulswerte aus dem Kurzbefehl bei allen Trainings, in deren Zeitraum sie fallen.
    @discardableResult
    func pulsErgaenzen(_ punkte: [PulsPunkt]) -> Int {
        var anzahl = 0
        for i in ablage.trainings.indices {
            let t = ablage.trainings[i]
            let w = punkte.filter { $0.zeit >= t.start && $0.zeit <= t.ende }.map(\.wert)
            guard !w.isEmpty else { continue }
            let mittel = Int((w.reduce(0, +) / Double(w.count)).rounded()), hoch = Int((w.max() ?? 0).rounded())
            if t.pulsMittel == mittel && t.pulsMax == hoch { continue }
            ablage.trainings[i].pulsMittel = mittel
            ablage.trainings[i].pulsMax = hoch
            ablage.offen.insert(t.id)
            anzahl += 1
        }
        if anzahl > 0 {
            schreiben()
            Task { await abgleichen() }
        }
        return anzahl
    }

    // MARK: Server

    func verbinden(adresse neu: String, passwort: String) async throws {
        var a = neu.trimmingCharacters(in: .whitespacesAndNewlines)
        while a.hasSuffix("/") { a.removeLast() }
        guard let url = URL(string: a), let host = url.host(), !host.isEmpty else { throw Meldung(text: "Die Adresse ist ungültig.") }
        guard url.scheme == "https" else { throw Meldung(text: "Die Adresse muss mit https:// beginnen.") }
        struct Antwort: Decodable { let token: String }
        let d = try await Self.senden(url.appending(path: "api/anmelden"), JSONEncoder().encode(["passwort": passwort]), token: nil)
        let antwort = try JSONDecoder().decode(Antwort.self, from: d)
        Schluesselbund.schreiben(antwort.token)
        UserDefaults.standard.set(a, forKey: "adresse")
        adresse = a
        verbunden = true
        ablage.offen = Set(ablage.trainings.map(\.id))
        schreiben()
        await abgleichen()
    }

    func trennen() {
        Schluesselbund.loeschen()
        verbunden = false
        fehler = nil
    }

    func abgleichen(gesundheit: [Tageswert] = []) async {
        guard !gleichtAb, let token = Schluesselbund.lesen(), let basis = URL(string: adresse) else { return }
        gleichtAb = true
        defer { gleichtAb = false }
        struct Paket: Encodable { let trainings: [Eintrag]; let geloescht: [String]; let gesundheit: [Tageswert] }
        let gesendet = ablage.trainings.filter { ablage.offen.contains($0.id) }
        let weg = ablage.geloescht
        do {
            let inhalt = try Json.schreiber.encode(Paket(trainings: gesendet, geloescht: Array(weg), gesundheit: gesundheit))
            let d = try await Self.senden(basis.appending(path: "api/abgleich"), inhalt, token: token)
            let s = try Json.leser.decode(Stand.self, from: d)
            // Was während des Abgleichs geändert wurde, bleibt für das nächste Mal offen.
            for e in gesendet where ablage.trainings.first(where: { $0.id == e.id }) == e { ablage.offen.remove(e.id) }
            ablage.geloescht.subtract(weg)
            let lokal = ablage.trainings.filter { ablage.offen.contains($0.id) }
            let sperre = ablage.offen.union(ablage.geloescht)
            ablage.trainings = lokal + s.trainings.filter { !sperre.contains($0.id) }
            plan = s.plan
            let grund: [Uebung] = Self.beigelegt("uebungen")
            uebungen = grund + s.eigeneUebungen
            try? d.write(to: Self.datei("stand.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            schreiben()
            letzterAbgleich = Date()
            UserDefaults.standard.set(letzterAbgleich, forKey: "abgleich")
            fehler = nil
        } catch {
            fehler = error.localizedDescription
        }
    }

    private static func senden(_ url: URL, _ inhalt: Data, token: String?) async throws -> Data {
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.httpMethod = "POST"
        r.httpBody = inhalt
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (d, antwort) = try await URLSession.shared.data(for: r)
        let status = (antwort as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            struct F: Decodable { let fehler: String }
            throw Meldung(text: (try? JSONDecoder().decode(F.self, from: d))?.fehler ?? "Der Server antwortet mit Fehler \(status).")
        }
        return d
    }

    // MARK: Dateien

    private func schreiben() {
        guard let d = try? Json.schreiber.encode(ablage) else { return }
        try? d.write(to: Self.datei("trainings.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func datei(_ name: String) -> URL {
        let ordner = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        return ordner.appending(path: name)
    }

    private static func beigelegt<T: Decodable>(_ name: String) -> T {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
              let d = try? Data(contentsOf: url),
              let w = try? Json.leser.decode(T.self, from: d) else { fatalError("\(name).json fehlt oder ist beschädigt") }
        return w
    }
}

enum Schluesselbund {
    private static let grund: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "kraftplan",
        kSecAttrAccount as String: "server"
    ]

    static func lesen() -> String? {
        var q = grund
        q[kSecReturnData as String] = true
        var ergebnis: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &ergebnis) == errSecSuccess, let d = ergebnis as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func schreiben(_ wert: String) {
        loeschen()
        var q = grund
        q[kSecValueData as String] = Data(wert.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }

    static func loeschen() { SecItemDelete(grund as CFDictionary) }
}
