import SwiftUI

enum Farbe {
    static let grund = hex(0x0C1D22), karte = hex(0x143037), karteHell = hex(0x1C3F48)
    static let text = hex(0xF4EDE4), leise = hex(0xA3BABF)
    static let koralle = hex(0xFF6B4A), aufKoralle = hex(0x260B04), himmel = hex(0x7CC4FF), mint = hex(0x86E3B8)
    static let haut = hex(0xF4EDE4), fern = hex(0x93A5A8), hose = hex(0x2F5964), hoseFern = hex(0x234550), schuh = hex(0xD6CFC4)
    static let aktivFern = hex(0xB0503C), geraet = hex(0x3F6670), geraetHell = hex(0x8FB0B8), linie = hex(0x0C1D22), boden = hex(0x24434B)

    private static func hex(_ h: Int) -> Color {
        Color(red: Double((h >> 16) & 255) / 255, green: Double((h >> 8) & 255) / 255, blue: Double(h & 255) / 255)
    }
}

extension Font {
    static let titelGross = Font.system(.largeTitle, weight: .heavy).width(.expanded)
    static let titelMittel = Font.system(.title2, weight: .bold).width(.expanded)
    static let ziffern = Font.system(size: 32, weight: .bold).width(.expanded).monospacedDigit()
}

struct GrosserKnopf: ButtonStyle {
    var still = false
    @Environment(\.isEnabled) private var aktiv

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(still ? Farbe.text : Farbe.aufKoralle)
            .background(still ? Farbe.karteHell : Farbe.koralle, in: .rect(cornerRadius: 16))
            .opacity(aktiv ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

extension View {
    func grund() -> some View {
        self.background(Farbe.grund.ignoresSafeArea()).foregroundStyle(Farbe.text)
    }
}

struct Bereich<Inhalt: View>: View {
    let titel: String
    @ViewBuilder var inhalt: Inhalt

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(titel).font(.titelMittel)
            inhalt
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Zahl mit Plus und Minus, die man auch eintippen kann.
struct WertFeld: View {
    let titel: String
    @Binding var wert: Double
    let schritt: Double
    @State private var text = ""
    @FocusState private var tippt: Bool

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                taste("minus", -schritt)
                TextField("0", text: $text)
                    .font(.ziffern)
                    .minimumScaleFactor(0.6)
                    .multilineTextAlignment(.center)
                    .keyboardType(.decimalPad)
                    .focused($tippt)
                    .accessibilityLabel(titel)
                taste("plus", schritt)
            }
            Text(titel).font(.subheadline).foregroundStyle(Farbe.leise)
        }
        .padding(8)
        .background(Farbe.karte, in: .rect(cornerRadius: 18))
        .sensoryFeedback(.selection, trigger: wert)
        .onAppear { text = wert.kurz }
        .onChange(of: text) { _, neu in if tippt, let w = Double(eingabe: neu) { wert = w } }
        .onChange(of: wert) { _, neu in if !tippt { text = neu.kurz } }
        .onChange(of: tippt) { _, an in if !an { text = wert.kurz } }
        .toolbar {
            if tippt {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fertig") { tippt = false }
                }
            }
        }
    }

    private func taste(_ bild: String, _ delta: Double) -> some View {
        Button {
            tippt = false
            wert = max(0, wert + delta)
            text = wert.kurz
        } label: {
            Image(systemName: bild)
                .font(.headline)
                .frame(width: 44, height: 44)
                .background(Farbe.karteHell, in: .rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(delta > 0 ? "\(titel) mehr" : "\(titel) weniger")
    }
}

struct UebungsZeile: View {
    let uebung: Uebung
    var nr: String?
    let info: String

    var body: some View {
        HStack(spacing: 12) {
            UebungsBild(uebung: uebung, bewegt: false)
                .frame(width: 84, height: 70)
                .background(Farbe.karte)
                .clipShape(.rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                (Text(nr.map { $0 + " " } ?? "").foregroundStyle(Farbe.koralle) + Text(uebung.name))
                    .font(.headline)
                Text(info).font(.subheadline).foregroundStyle(Farbe.leise)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

struct ClaudeHinweis: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "bubble.left.fill").foregroundStyle(Farbe.himmel)
            VStack(alignment: .leading, spacing: 2) {
                Text("Claude").font(.subheadline.bold()).foregroundStyle(Farbe.himmel)
                Text(text)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color(red: 0.106, green: 0.231, blue: 0.341), in: .rect(cornerRadius: 18))
    }
}

extension PlanUebung {
    /// Hinweis von Claude, falls es wirklich einen gibt.
    var hinweisText: String? { (hinweis ?? "").isEmpty ? nil : hinweis }

    func ziel(_ u: Uebung) -> String {
        let bereich = von == bis ? von.kurz : "\(von.kurz)–\(bis.kurz)"
        return bereich + (u.mitZeit ? " Sek." : " Wdh.") + (u.proSeite ? " je Seite" : "")
    }
}
