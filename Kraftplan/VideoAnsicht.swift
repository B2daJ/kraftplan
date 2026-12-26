import AVFoundation
import SwiftUI

/// Stummes Übungsvideo in Endlosschleife. Laufende Musik wird nicht unterbrochen.
struct VideoSchleife: UIViewRepresentable {
    let url: URL
    let laeuft: Bool

    func makeUIView(context: Context) -> SpielerFlaeche {
        let v = SpielerFlaeche()
        v.laden(url)
        return v
    }

    func updateUIView(_ v: SpielerFlaeche, context: Context) {
        v.laeuft = laeuft
    }

    static func dismantleUIView(_ v: SpielerFlaeche, coordinator: ()) {
        v.beenden()
    }
}

final class SpielerFlaeche: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    private let spieler = AVQueuePlayer()
    private var schleife: AVPlayerLooper?
    private var beobachter: NSObjectProtocol?

    var laeuft = false {
        didSet { if laeuft { spieler.play() } else { spieler.pause() } }
    }

    func laden(_ url: URL) {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        spieler.isMuted = true
        spieler.allowsExternalPlayback = false
        spieler.preventsDisplaySleepDuringVideoPlayback = false
        schleife = AVPlayerLooper(player: spieler, templateItem: AVPlayerItem(url: url))
        if let ebene = layer as? AVPlayerLayer {
            ebene.player = spieler
            ebene.videoGravity = .resizeAspectFill
        }
        beobachter = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.laeuft else { return }
                self.spieler.play()
            }
        }
    }

    func beenden() {
        spieler.pause()
        schleife?.disableLooping()
        if let beobachter { NotificationCenter.default.removeObserver(beobachter) }
        beobachter = nil
    }
}

extension Uebung {
    var video: URL? { Bundle.main.url(forResource: id, withExtension: "mp4") }
    var standbild: UIImage? { Bundle.main.url(forResource: id, withExtension: "jpg").flatMap { UIImage(contentsOfFile: $0.path()) } }
}

/// Übung als Video, sonst als gezeichnete Figur. Antippen hält an.
struct UebungsBild: View {
    let uebung: Uebung
    var bewegt = true
    @Environment(\.accessibilityReduceMotion) private var wenigBewegung
    @State private var angehalten: Bool?

    var body: some View {
        if bewegt, let url = uebung.video {
            let steht = angehalten ?? wenigBewegung
            ZStack {
                if let bild = uebung.standbild { Image(uiImage: bild).resizable().scaledToFill() }
                VideoSchleife(url: url, laeuft: !steht)
                if steht {
                    Image(systemName: "play.fill")
                        .font(.title)
                        .foregroundStyle(Farbe.text)
                        .padding(18)
                        .background(.black.opacity(0.45), in: .circle)
                }
            }
            .aspectRatio(240.0 / 200.0, contentMode: .fit)
            .clipped()
            .contentShape(Rectangle())
            .onTapGesture { angehalten = !steht }
            .accessibilityElement()
            .accessibilityLabel("Video: \(uebung.name)")
            .accessibilityAddTraits(.isButton)
        } else if !bewegt, let bild = uebung.standbild {
            Image(uiImage: bild)
                .resizable()
                .aspectRatio(240.0 / 200.0, contentMode: .fill)
                .clipped()
                .accessibilityHidden(true)
        } else {
            FigurAnsicht(uebung: uebung, bewegt: bewegt)
        }
    }
}
