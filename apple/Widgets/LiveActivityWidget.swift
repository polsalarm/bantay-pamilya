import ActivityKit
import WidgetKit
import SwiftUI
import AppIntents

/// Lock Screen + Dynamic Island while someone feels unwell. "Lola: masama pakiramdam · Ana is calling…"
struct UnwellLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: UnwellAttributes.self) { ctx in
            LockScreenActivity(ctx: ctx)
                .activityBackgroundTint(Color.ice)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { ctx in
            let a = ctx.attributes, s = ctx.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(a.avatar).font(.system(size: 40)).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if s.responder != nil {
                        Image(systemName: "phone.fill").font(.title).foregroundStyle(Color.mint).padding(.trailing, 4)
                    } else {
                        Text(timerInterval: s.reportedAt...s.deadline, countsDown: true)
                            .font(.title3.monospacedDigit().bold()).foregroundStyle(Color(red: 1, green: 0.82, blue: 0.43))
                            .frame(width: 64).multilineTextAlignment(.trailing)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(headline(a)).font(.headline).lineLimit(2)
                    Text(statusLine(a, s, stale: ctx.isStale)).font(.subheadline)
                        .foregroundStyle(s.responder != nil ? Color.mint : .secondary).lineLimit(2)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if s.responder == nil && !a.viewerIsMember {
                        Button(intent: CallMemberIntent(member: a.memberId, alertId: a.alertId)) {
                            Label("Tatawagan ko si \(a.memberShort)", systemImage: "phone.fill").font(.headline).foregroundStyle(Color.ink).frame(maxWidth: .infinity, minHeight: 42)
                        }
                        .tint(.white)
                        .buttonStyle(.borderedProminent)
                    }
                }
            } compactLeading: {
                Text(a.avatar).font(.caption)
            } compactTrailing: {
                if let r = s.responder {
                    Label(r, systemImage: "phone.fill").font(.caption.bold()).foregroundStyle(Color.mint).labelStyle(.iconOnly)
                } else {
                    Text(timerInterval: s.reportedAt...s.deadline, countsDown: true)
                        .font(.caption.monospacedDigit()).foregroundStyle(Color(red: 1, green: 0.82, blue: 0.43)).frame(width: 40)
                }
            } minimal: {
                Image(systemName: s.responder == nil ? "bell.fill" : "phone.fill")
                    .foregroundStyle(s.responder == nil ? Color(red: 1, green: 0.82, blue: 0.43) : .mint)
            }
            .widgetURL(URL(string: "bantaypamilya://member/\(a.memberId)/alerts"))
            .keylineTint(s.responder == nil ? Color.brand : Color.mint)
        }
    }
}

private func headline(_ a: UnwellAttributes) -> String {
    a.viewerIsMember ? "Ikaw: masama pakiramdam" : "\(a.memberShort): masama pakiramdam"
}

private func statusLine(_ a: UnwellAttributes, _ s: UnwellAttributes.ContentState, stale: Bool) -> String {
    if let r = s.responder { return a.viewerIsMember ? "Tatawag si \(r)" : "\(r) is calling…" }
    if s.consult { return "Teleconsult requested" }
    if stale || Date.now >= s.deadline { return "No response yet: suggest a teleconsult" }
    return a.viewerIsMember ? "Na-abisuhan ang pamilya" : "Waiting for someone to respond"
}

struct LockScreenActivity: View {
    let ctx: ActivityViewContext<UnwellAttributes>
    var body: some View {
        let a = ctx.attributes, s = ctx.state
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(a.avatar).font(.system(size: 36)).frame(width: 54, height: 54)
                    .background(.white.opacity(0.75), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(headline(a)).font(.headline).foregroundStyle(Color.ink)
                    Text(statusLine(a, s, stale: ctx.isStale)).font(.subheadline)
                        .foregroundStyle(s.responder != nil ? Color.okGreen : Color.steel)
                    Text("Reported \(s.reportedAt, style: .time)\(a.hasWatch ? " from their watch ⌚" : "")")
                        .font(.caption).foregroundStyle(Color.steel)
                }
                Spacer()
                if s.responder == nil {
                    VStack(spacing: 0) {
                        Text(timerInterval: s.reportedAt...s.deadline, countsDown: true)
                            .font(.title2.monospacedDigit().bold()).foregroundStyle(Color.warnAmber).frame(width: 70)
                        Text("to suggestion").font(.caption2).foregroundStyle(Color.steel)
                    }
                } else {
                    Image(systemName: "phone.circle.fill").font(.largeTitle).foregroundStyle(Color.okGreen)
                }
            }
            if s.responder == nil && !a.viewerIsMember {
                Button(intent: CallMemberIntent(member: a.memberId, alertId: a.alertId)) {
                    Label("Tatawagan ko si \(a.memberShort)", systemImage: "phone.fill").font(.headline).foregroundStyle(Color.white).frame(maxWidth: .infinity, minHeight: 56)
                }
                .background(Color.ink, in: Capsule())
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background { WidgetGlass() }
    }
}
