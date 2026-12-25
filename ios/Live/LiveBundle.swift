#if os(iOS)
import SwiftUI
import WidgetKit

/// All that this app has outside its pages while nobody has opened it: what an agent does, on the lock screen and in the Dynamic Island, what waits, as a
/// widget, and a control for a new chat. It is a program of its own, which reads what the app has put into the folder of both (Ensemble/Live/LiveFolder.swift)
/// and never asks a computer for anything.
@main
struct LiveBundle: WidgetBundle {
    var body: some Widget {
        RunActivity()
        WaitsWidget()
        NewChatControl()
    }
}
#endif
