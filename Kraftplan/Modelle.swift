import Foundation

// MARK: Übungen

struct Uebung: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let gruppe: String
    let primaer: [String]
    let sekundaer: [String]
    let geraet: String
    let einheit: String
    let proSeite: Bool
    let kurz: String
    let schritte: [String]
    let fehler: [String]
    let atmung: String
    let leichter: String
    let animation: Bewegung?

    var mitGewicht: Bool { einheit.hasPrefix("kg") }
    var mitZeit: Bool { einheit.contains("sek") }

    static func == (a: Uebung, b: Uebung) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct Bewegung: Decodable {
    let dauer: Double
    let aktiv: [String]
    let frames: [Bild]
    let requisiten: [Requisit]
    let knie: Double
    let ellbogen: Double
    let hinweis: String?
}

/// Ein Schlüsselbild. Zahlen werden als Liste mit einem Wert abgelegt.
struct Bild: Decodable {
    let t: Double
    let werte: [String: [Double]]

    private struct Schluessel: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Schluessel.self)
        var zeit = 0.0
        var alle: [String: [Double]] = [:]
        for k in c.allKeys {
            if let zahl = try? c.decode(Double.self, forKey: k) {
                if k.stringValue == "t" { zeit = zahl } else { alle[k.stringValue] = [zahl] }
            } else {
                alle[k.stringValue] = try c.decode([Double].self, forKey: k)
            }
        }
        t = zeit
        werte = alle
    }
}

struct Requisit: Decodable {
    let typ: String
    let x: Double?
    let y: Double?
    let b: Double?
    let h: Double?
    let r: Double?
    let von: [Double]?
    let bis: [Double]?
    let breite: Double?
    let an: String?
    let ende: Bool?
    let oben: Bool?
    let arm: Bool?
    let richtung: Double?
    let weg: Double?
}

struct Koerper: Decodable {
    struct Kopf: Decodable { let y: Double; let rx: Double; let ry: Double }
    let breite: Double
    let hoehe: Double
    let kopf: Kopf
    let umriss: [[Double]]
    let vorne: [String: [[Double]]]
    let hinten: [String: [[Double]]]
    let namen: [String: String]
}

// MARK: Plan

struct Plan: Codable {
    var version: Int
    var name: String
    var hinweis: String
    var trainings: [PlanTraining]
}

struct PlanTraining: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var fokus: String
    var tag: String
    var minuten: Int
    var archiviert: Bool
    var aufwaermen: [String]
    var abkuehlen: [String]
    var uebungen: [PlanUebung]
}

struct PlanUebung: Codable, Hashable {
    var nr: String
    var uebung: String
    var saetze: Int
    var von: Double
    var bis: Double
    var pause: Int
    var gewicht: String?
    var zielKg: Double?
    var hinweis: String?

    /// Übungen mit gleichem Buchstaben werden im Wechsel gemacht.
    var gruppe: String { String(nr.prefix(1)) }
}

// MARK: Eingetragene Trainings

struct Satz: Codable, Hashable, Identifiable {
    var kg: Double?
    var wdh: Int?
    var sek: Int?
    var zeit: Date?
    var puls: Int?

    var id: Date { zeit ?? .distantPast }

    var text: String {
        var teile: [String] = []
        if let kg { teile.append("\(kg.kurz) kg") }
        if let sek { teile.append("\(sek) Sek.") } else { teile.append("\(wdh ?? 0) Wdh.") }
        return teile.joined(separator: " × ")
    }
}

enum Gefuehl: String, Codable, CaseIterable, Identifiable {
    case leicht, passt, schwer
    var id: String { rawValue }
    var titel: String {
        switch self {
        case .leicht: return "Zu leicht"
        case .passt: return "Passt"
        case .schwer: return "Zu schwer"
        }
    }
}

struct EintragUebung: Codable, Hashable {
    var uebung: String
    var gefuehl: Gefuehl?
    var schmerz: String?
    var notiz: String?
    var saetze: [Satz]
}

struct Rueckmeldung: Codable, Hashable {
    struct Zeile: Codable, Hashable { var uebung: String; var text: String }
    var gesamt: String
    var uebungen: [Zeile]
}

struct Eintrag: Codable, Identifiable, Hashable {
    var id: String
    var training: String
    var name: String
    var start: Date
    var ende: Date
    var pulsMittel: Int?
    var pulsMax: Int?
    var kcal: Int?
    var anstrengung: Int?
    var notiz: String?
    var uebungen: [EintragUebung]
    var rueckmeldung: Rueckmeldung?

    var satzZahl: Int { uebungen.reduce(0) { $0 + $1.saetze.count } }
    var volumen: Double {
        uebungen.flatMap(\.saetze).reduce(0) { $0 + ($1.kg ?? 0) * Double($1.wdh ?? 0) }
    }
}

struct Tageswert: Codable {
    var datum: String
    var ruhepuls: Double?
    var hrv: Double?
    var schlaf: Double?
    var gewicht: Double?
}

struct PulsPunkt: Hashable, Identifiable {
    let zeit: Date
    let wert: Double
    var id: Date { zeit }
}

// MARK: Hilfen

extension Double {
    var kurz: String { formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "de_DE"))) }
    /// Liest „12,5“ und „12.5“.
    init?(eingabe: String) {
        guard let z = Double(eingabe.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)), z >= 0, z.isFinite else { return nil }
        self = z
    }
}

func alsUhr(_ sekunden: TimeInterval) -> String {
    let s = max(0, Int(sekunden))
    return String(format: "%d:%02d", s / 60, s % 60)
}

enum Json {
    private static let mitBruch: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let ohneBruch = ISO8601DateFormatter()

    static func datum(_ s: String) -> Date? { mitBruch.date(from: s) ?? ohneBruch.date(from: s) }

    static var leser: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            let s = try c.decode(String.self)
            guard let datum = Json.datum(s) else {
                throw DecodingError.dataCorruptedError(in: c, debugDescription: "Datum unlesbar")
            }
            return datum
        }
        return d
    }

    static var schreiber: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .custom { datum, encoder in
            var c = encoder.singleValueContainer()
            try c.encode(Json.mitBruch.string(from: datum))
        }
        return e
    }
}
