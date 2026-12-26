import Foundation
import HealthKit
import Observation
import UIKit

/// Puls und Tageswerte. Zwei Wege:
/// 1. direkt über Apple Health, wenn die Signatur das Health-Recht enthält,
/// 2. sonst über den Kurzbefehl „Kraftplan Puls“, der die Werte per Adresse kraftplan://puls übergibt.
@MainActor
@Observable
final class Gesundheit {
    enum Zugang { case unbekannt, direkt, kurzbefehl }

    static let kurzbefehl = "Kraftplan Puls"

    private(set) var zugang: Zugang = .unbekannt
    private(set) var punkte: [PulsPunkt] = []
    private let speicher = HKHealthStore()
    private var abfrage: HKAnchoredObjectQuery?
    private let pulsEinheit = HKUnit.count().unitDivided(by: .minute())

    /// Neuester Wert, höchstens zehn Minuten alt.
    var puls: PulsPunkt? {
        guard let p = punkte.last, p.zeit > Date().addingTimeInterval(-600) else { return nil }
        return p
    }

    func vorbereiten() async {
        guard zugang != .direkt, HKHealthStore.isHealthDataAvailable() else {
            if zugang == .unbekannt { zugang = .kurzbefehl }
            return
        }
        let lesen: Set<HKObjectType> = [
            HKQuantityType(.heartRate), HKQuantityType(.restingHeartRate), HKQuantityType(.heartRateVariabilitySDNN),
            HKQuantityType(.bodyMass), HKQuantityType(.activeEnergyBurned), HKCategoryType(.sleepAnalysis)
        ]
        do {
            try await speicher.requestAuthorization(toShare: [], read: lesen)
            zugang = .direkt
        } catch {
            // Ohne Health-Recht in der Signatur, z. B. nach Installation über BariStore.
            zugang = .kurzbefehl
        }
    }

    // MARK: Live während des Trainings

    func beginnen(seit start: Date) {
        punkte = []
        guard zugang == .direkt else { return }
        beenden()
        let bereich = HKQuery.predicateForSamples(withStart: start, end: nil, options: .strictStartDate)
        let q = HKAnchoredObjectQuery(type: HKQuantityType(.heartRate), predicate: bereich, anchor: nil, limit: HKObjectQueryNoLimit) { @Sendable [weak self] _, neu, _, _, _ in
            self?.uebernehmen(neu)
        }
        q.updateHandler = { @Sendable [weak self] _, neu, _, _, _ in self?.uebernehmen(neu) }
        speicher.execute(q)
        abfrage = q
    }

    func beenden() {
        if let abfrage { speicher.stop(abfrage) }
        abfrage = nil
    }

    private nonisolated func uebernehmen(_ proben: [HKSample]?) {
        let einheit = HKUnit.count().unitDivided(by: .minute())
        let neu = (proben as? [HKQuantitySample] ?? []).map { PulsPunkt(zeit: $0.endDate, wert: $0.quantity.doubleValue(for: einheit)) }
        guard !neu.isEmpty else { return }
        Task { @MainActor in self.hinzufuegen(neu) }
    }

    private func hinzufuegen(_ neu: [PulsPunkt]) {
        punkte = Array(Set(punkte).union(neu)).sorted { $0.zeit < $1.zeit }
    }

    func werte(von: Date, bis: Date) -> [PulsPunkt] { punkte.filter { $0.zeit >= von && $0.zeit <= bis } }

    // MARK: Kurzbefehl

    func kurzbefehlStarten() {
        var c = URLComponents()
        c.scheme = "shortcuts"
        c.host = "run-shortcut"
        c.queryItems = [URLQueryItem(name: "name", value: Self.kurzbefehl)]
        if let url = c.url { UIApplication.shared.open(url) }
    }

    /// Liest kraftplan://puls?d=2026-12-26T17:01:05+01:00;118|…
    func empfangen(_ url: URL) -> [PulsPunkt] {
        guard url.scheme == "kraftplan", url.host() == "puls",
              let text = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "d" })?.value else { return [] }
        let neu = Self.lesen(text)
        hinzufuegen(neu)
        return neu
    }

    nonisolated static func lesen(_ text: String) -> [PulsPunkt] {
        text.split(whereSeparator: { $0 == "|" || $0.isNewline }).prefix(3000).compactMap { zeile in
            let teile = zeile.split(separator: ";", maxSplits: 1)
            guard teile.count == 2 else { return nil }
            // Ein „+“ in der Zeitzone kommt aus einer Adresse als Leerzeichen an.
            let zeit = teile[0].trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "+")
            let zahl = teile[1].trimmingCharacters(in: .whitespaces).prefix { $0.isNumber || $0 == "." || $0 == "," }
            guard let d = Json.datum(zeit), let w = Double(eingabe: String(zahl)), (25...240).contains(w) else { return nil }
            return PulsPunkt(zeit: d, wert: w)
        }
    }

    // MARK: Tageswerte (nur mit direktem Zugang)

    func tageswerte(tage: Int = 14) async -> [Tageswert] {
        guard zugang == .direkt else { return [] }
        let kalender = Calendar.current
        let ende = Date()
        guard let start = kalender.date(byAdding: .day, value: -tage, to: kalender.startOfDay(for: ende)) else { return [] }
        let format = DateFormatter()
        format.calendar = Calendar(identifier: .gregorian)
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        var tag: [String: Tageswert] = [:]

        func mittel(_ typ: HKQuantityTypeIdentifier, _ einheit: HKUnit, _ setzen: (inout Tageswert, Double) -> Void) async {
            let bereich = HKQuery.predicateForSamples(withStart: start, end: ende)
            let d = HKStatisticsCollectionQueryDescriptor(
                predicate: HKSamplePredicate.quantitySample(type: HKQuantityType(typ), predicate: bereich),
                options: .discreteAverage, anchorDate: start, intervalComponents: DateComponents(day: 1))
            guard let sammlung = try? await d.result(for: speicher) else { return }
            for s in sammlung.statistics() {
                guard let w = s.averageQuantity()?.doubleValue(for: einheit) else { continue }
                let k = format.string(from: s.startDate)
                var t = tag[k] ?? Tageswert(datum: k)
                setzen(&t, (w * 10).rounded() / 10)
                tag[k] = t
            }
        }
        await mittel(.restingHeartRate, pulsEinheit) { $0.ruhepuls = $1 }
        await mittel(.heartRateVariabilitySDNN, .secondUnit(with: .milli)) { $0.hrv = $1 }
        await mittel(.bodyMass, .gramUnit(with: .kilo)) { $0.gewicht = $1 }

        let schlaf = HKSampleQueryDescriptor(
            predicates: [HKSamplePredicate.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: HKQuery.predicateForSamples(withStart: start, end: ende))],
            sortDescriptors: [SortDescriptor(\.startDate)])
        if let proben = try? await schlaf.result(for: speicher) {
            let schlafend = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
            var bisher = Date.distantPast
            var stunden: [String: Double] = [:]
            for p in proben where schlafend.contains(p.value) {
                let von = max(p.startDate, bisher)
                guard p.endDate > von else { continue }
                bisher = p.endDate
                // Ab 18 Uhr zählt der Schlaf zum nächsten Tag.
                stunden[format.string(from: p.startDate.addingTimeInterval(6 * 3600)), default: 0] += p.endDate.timeIntervalSince(von) / 3600
            }
            for (k, h) in stunden {
                var t = tag[k] ?? Tageswert(datum: k)
                t.schlaf = (h * 10).rounded() / 10
                tag[k] = t
            }
        }
        return tag.values.sorted { $0.datum < $1.datum }
    }
}
