import Foundation
import ActivityKit
import AppIntents
import WidgetKit

/// Live Activity shown when a family member taps "Masama pakiramdam ko".
struct UnwellAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var responder: String?  // who is calling, once someone responds
        var reportedAt: Date
        var deadline: Date      // after this, suggest a teleconsult (fixed rule)
        var consult: Bool
    }
    var memberId: String
    var memberShort: String
    var avatar: String
    var alertId: String
    var viewerIsMember: Bool
    var hasWatch: Bool
}

enum LiveActivities {
    /// Starts, updates or ends Live Activities to match the family's alerts. Called after each refresh.
    static func sync(_ fam: FamilyResponse) async {
        let running = Activity<UnwellAttributes>.activities
        var wanted = Set<String>()
        for m in fam.members where !m.hidden.alerts {
            let d = Derived(m)
            // The latest alert today, for 30 minutes after it was raised.
            guard let a = d.alerts.first(where: { m.calendar.isDateInToday($0.event.date) }),
                  Date.now.timeIntervalSince(a.event.date) < 30 * 60 else { continue }
            wanted.insert(a.id)
            let state = UnwellAttributes.ContentState(
                responder: a.ack.map { $0.by.isEmpty ? "Pamilya" : $0.by },
                reportedAt: a.event.date, deadline: a.deadline, consult: a.consult != nil)
            let content = ActivityContent(state: state, staleDate: a.ack == nil ? a.deadline : nil)
            if let act = running.first(where: { $0.attributes.alertId == a.id }) {
                if act.content.state != state { await act.update(content) }
            } else if a.ack == nil, ActivityAuthorizationInfo().areActivitiesEnabled {
                let attrs = UnwellAttributes(memberId: m.id, memberShort: m.short, avatar: m.avatar, alertId: a.id,
                                             viewerIsMember: m.isSelf, hasWatch: m.hasWatch)
                do { _ = try Activity.request(attributes: attrs, content: content, pushType: nil) }
                catch { print("Live Activity request failed: \(error)") }
            }
        }
        for act in running where !wanted.contains(act.attributes.alertId) {
            await act.end(nil, dismissalPolicy: .immediate)
        }
    }

    static func markCalling(alertId: String, by name: String) async {
        for act in Activity<UnwellAttributes>.activities where act.attributes.alertId == alertId {
            var s = act.content.state
            s.responder = name
            await act.update(ActivityContent(state: s, staleDate: nil))
        }
    }
}

// MARK: - App Intents (run from widgets and the Live Activity)

/// Interactive widget button: log the doses for one schedule time.
struct TakeDoseIntent: AppIntent {
    static var title: LocalizedStringResource = "Nainom ko na"
    static var description = IntentDescription("Log that the medicines for this time were taken.")
    static var isDiscoverable = false

    @Parameter(title: "Member ID") var member: String
    @Parameter(title: "Time (HH:MM)") var time: String

    init() {}
    init(member: String, time: String) { self.member = member; self.time = time }

    func perform() async throws -> some IntentResult {
        try await API.event(member: member, type: "dose", detail: time, source: "widget")
        // iOS reloads the widget that was tapped once perform() returns. Reloading it here as well
        // (reloadAllTimelines) races that reload and leaves the tapped widget stuck in its grey
        // "pending" state, so only refresh the other kinds.
        for kind in ["family", "nextmed"] { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
        return .result()
    }
}

/// Live Activity / Dynamic Island button: "Tatawagan ko" acknowledges the alert.
/// Lola's watch then shows "Tatawag si <name>".
struct CallMemberIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Tatawagan ko"
    static var isDiscoverable = false

    @Parameter(title: "Member ID") var member: String
    @Parameter(title: "Alert ID") var alertId: String

    init() {}
    init(member: String, alertId: String) { self.member = member; self.alertId = alertId }

    func perform() async throws -> some IntentResult {
        try await API.event(member: member, type: "ack", detail: alertId)
        await LiveActivities.markCalling(alertId: alertId, by: Shared.viewerShort)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
