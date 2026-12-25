#if os(iOS)
import ActivityKit
import SwiftUI
import WidgetKit

/// What an agent does, on the lock screen and in the Dynamic Island. Apple brings it sealed; it is opened here, while it is drawn, with a key that only this phone
/// has. When the key can't be read, before the phone's first unlock since it started or after the person has turned this off, it says that an agent is at work,
/// and nothing more. Nothing in it can be pressed but the whole: a tap opens what it shows.
struct RunActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RunAttributes.self) { its in
            let shown = Self.shown(its)
            RunOnLockScreen(shown: shown).widgetURL(shown.opens)
        } dynamicIsland: { its in
            let shown = Self.shown(its)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Group { if shown.tone == .turn { LiveHeron(.night, 40) } else { LiveMark().foregroundStyle(.ink) } }.padding(.leading, 2).night().accessibilityHidden(true)
                }
                DynamicIslandExpandedRegion(.trailing) { RunOpenedTail(shown: shown).padding(.trailing, 2).night() }
                DynamicIslandExpandedRegion(.bottom) { RunOpened(shown: shown).night() }
            } compactLeading: { RunLead(shown: shown).night() } compactTrailing: { RunTail(shown: shown).night() } minimal: { RunLead(shown: shown).night() }
                .contentMargins(.horizontal, 20, for: .expanded).keylineTint(shown.tone == .turn ? Paint.you : Paint.work).widgetURL(shown.opens)
        }
    }

    private static func shown(_ its: ActivityViewContext<RunAttributes>) -> RunShown {
        RunShown(LiveFolder.shared?.keys?.open(its.state.sealed, .run, its.attributes.run), isStale: its.isStale)
    }
}

private struct RunOnLockScreen: View {
    let shown: RunShown
    @Environment(\.isActivityFullscreen) private var isAlone
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        RunCard(shown: shown, isAlone: isAlone).environment(\.colorScheme, isAlone ? .dark : scheme)
            .activityBackgroundTint(isAlone ? .black : .paper).activitySystemActionForegroundColor(.ink)
    }
}

private extension View {
    func night() -> some View { environment(\.colorScheme, .dark) }
}
#endif
