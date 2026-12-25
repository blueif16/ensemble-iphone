import AVFoundation
import SwiftUI

// Where a film is drawn, and what only an iPhone has for it.

#if os(iOS)
import UIKit

/// A film is heard also when the phone is silent, as in any player
func aloud() { Sounds.play() }

/// The film's own picture, whole in the room it is given
struct FilmLayer: UIViewRepresentable {
    let player: AVPlayer

    final class Screen: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var film: AVPlayerLayer { layer as! AVPlayerLayer }
    }
    func makeUIView(context: Context) -> Screen {
        let its = Screen()
        its.film.player = player
        its.isUserInteractionEnabled = false
        return its
    }
    func updateUIView(_ its: Screen, context: Context) { if its.film.player !== player { its.film.player = player } }
}

extension View {
    /// Over everything, grown out of the thing with this name (`grows`)
    func cover<Over: View>(_ on: Binding<Bool>, from name: String, in space: Namespace.ID, @ViewBuilder _ over: @escaping () -> Over) -> some View {
        fullScreenCover(isPresented: on) { over().navigationTransition(.zoom(sourceID: name, in: space)).givesWayToOther { on.wrappedValue = false } }
    }
    /// The page at `way` comes out of the picture that says it grows into it, and goes back into it; without a space it is pushed as any other
    @ViewBuilder func grown(_ way: Way, in space: Namespace.ID?) -> some View {
        if let space { navigationTransition(.zoom(sourceID: way, in: space)) } else { self }
    }
}
#else
func aloud() {}

struct FilmLayer: NSViewRepresentable {
    let player: AVPlayer

    final class Screen: NSView {
        let film = AVPlayerLayer()
        override init(frame: NSRect) {
            super.init(frame: frame)
            layer = film
            wantsLayer = true
        }
        required init?(coder: NSCoder) { nil }
    }
    func makeNSView(context: Context) -> Screen {
        let its = Screen()
        its.film.player = player
        return its
    }
    func updateNSView(_ its: Screen, context: Context) { if its.film.player !== player { its.film.player = player } }
}

extension View {
    func cover<Over: View>(_ on: Binding<Bool>, from name: String, in space: Namespace.ID, @ViewBuilder _ over: @escaping () -> Over) -> some View {
        overlay { if on.wrappedValue { over() } }
    }
    func grown(_ way: Way, in space: Namespace.ID?) -> some View { self }
}
#endif

extension View {
    func grows(_ name: String, in space: Namespace.ID) -> some View { matchedTransitionSource(id: name, in: space) }
}
