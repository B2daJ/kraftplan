import AudioToolbox
import Foundation
import Observation
import UIKit
import UserNotifications

/// Das laufende Training. Wird nach jeder Änderung gesichert und überlebt einen Neustart der App.
@MainActor
@Observable
final class Sitzung {
    struct Pause: Codable, Equatable { var beginn: Date; var bis: Date; var ziel: Int }
    struct Daten: Codable {
        var training: PlanTraining
        var start: Date
        var index = 0
        var uebungen: [EintragUebung]
        var pause: Pause?
        var haltSeit: Date?
    }

    private(set) var daten: Daten?
    /// Übung, zu der gerade nach Rückmeldung gefragt wird.
    var frage: Int?
    var abschluss = false

    init() {
        if let d = try? Data(contentsOf: Self.datei), let s = try? Json.leser.decode(Daten.self, from: d),
           s.start > Date().addingTimeInterval(-12 * 3600) { daten = s }
    }

    var laeuft: Bool { daten != nil }
    var plan: PlanUebung? { daten.map { $0.training.uebungen[$0.index] } }

    func starten(_ t: PlanTraining) {
        daten = Daten(training: t, start: Date(), uebungen: t.uebungen.map { EintragUebung(uebung: $0.uebung, saetze: []) })
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { @Sendable _, _ in }
        sichern()
    }

    func springen(_ i: Int) {
        guard let d = daten, d.training.uebungen.indices.contains(i) else { return }
        daten?.index = i
        daten?.haltSeit = nil
        sichern()
    }

    // MARK: Sätze

    func eintragen(_ satz: Satz) {
        guard let i = daten?.index else { return }
        daten?.uebungen[i].saetze.append(satz)
        daten?.haltSeit = nil
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        sichern()
        if !offen(i) && daten?.uebungen[i].gefuehl == nil { frage = i } else { weiter(nach: i) }
    }

    func loeschen(satz: Satz) {
        guard let i = daten?.index else { return }
        daten?.uebungen[i].saetze.removeAll { $0 == satz }
        sichern()
    }

    func rueckmeldung(_ i: Int, _ g: Gefuehl, schmerz: String, notiz: String) {
        daten?.uebungen[i].gefuehl = g
        daten?.uebungen[i].schmerz = schmerz.isEmpty ? nil : schmerz
        daten?.uebungen[i].notiz = notiz.isEmpty ? nil : notiz
        frage = nil
        sichern()
        weiter(nach: i)
    }

    private func offen(_ i: Int) -> Bool {
        guard let d = daten else { return false }
        return d.uebungen[i].saetze.count < d.training.uebungen[i].saetze
    }

    /// Supersatz: erst der Partner ohne Pause, danach Pause und von vorn.
    private func weiter(nach i: Int) {
        guard let d = daten else { return }
        let liste = d.training.uebungen
        let gruppe = liste.indices.filter { liste[$0].gruppe == liste[i].gruppe }
        if let partner = gruppe.first(where: { $0 > i && offen($0) && d.uebungen[$0].saetze.count < d.uebungen[i].saetze.count }) {
            springen(partner)
            return
        }
        guard let ziel = gruppe.first(where: offen) ?? liste.indices.first(where: offen) else {
            abschluss = true
            return
        }
        if liste[i].pause > 0 { pauseStarten(liste[i].pause, ziel: ziel) } else { springen(ziel) }
    }

    // MARK: Pause

    private func pauseStarten(_ sekunden: Int, ziel: Int) {
        let jetzt = Date()
        daten?.pause = Pause(beginn: jetzt, bis: jetzt.addingTimeInterval(Double(sekunden)), ziel: ziel)
        sichern()
        erinnern()
    }

    func pauseAendern(_ sekunden: Double) {
        guard let p = daten?.pause else { return }
        daten?.pause?.bis = max(Date(), p.bis.addingTimeInterval(sekunden))
        sichern()
        erinnern()
    }

    func pauseBeenden(signal: Bool) {
        guard let p = daten?.pause else { return }
        daten?.pause = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["pause"])
        if signal {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            AudioServicesPlaySystemSound(1013)
        }
        springen(p.ziel)
    }

    private func erinnern() {
        let zentrale = UNUserNotificationCenter.current()
        zentrale.removePendingNotificationRequests(withIdentifiers: ["pause"])
        guard let p = daten?.pause, let d = daten, p.bis.timeIntervalSinceNow > 1 else { return }
        let inhalt = UNMutableNotificationContent()
        inhalt.title = "Pause vorbei"
        inhalt.body = "Weiter mit \(d.training.uebungen[p.ziel].nr), Satz \(d.uebungen[p.ziel].saetze.count + 1)."
        inhalt.sound = .default
        zentrale.add(UNNotificationRequest(identifier: "pause", content: inhalt,
                                           trigger: UNTimeIntervalNotificationTrigger(timeInterval: p.bis.timeIntervalSinceNow, repeats: false)))
    }

    // MARK: Halteübungen

    func haltStarten() {
        daten?.haltSeit = Date()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        sichern()
    }

    // MARK: Ende

    func eintrag(anstrengung: Int, notiz: String, punkte: [PulsPunkt]) -> Eintrag? {
        guard let d = daten else { return nil }
        let w = punkte.map(\.wert)
        return Eintrag(id: UUID().uuidString, training: d.training.id, name: d.training.name, start: d.start, ende: Date(),
                       pulsMittel: w.isEmpty ? nil : Int((w.reduce(0, +) / Double(w.count)).rounded()),
                       pulsMax: w.max().map { Int($0.rounded()) }, anstrengung: anstrengung, notiz: notiz.isEmpty ? nil : notiz,
                       uebungen: d.uebungen.filter { !$0.saetze.isEmpty || $0.schmerz != nil })
    }

    func verwerfen() {
        daten = nil
        frage = nil
        abschluss = false
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["pause"])
        try? FileManager.default.removeItem(at: Self.datei)
    }

    private static var datei: URL { Speicher.datei("laufend.json") }
    private func sichern() {
        guard let daten, let d = try? Json.schreiber.encode(daten) else { return }
        try? d.write(to: Self.datei, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
