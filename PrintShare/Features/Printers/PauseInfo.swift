import SwiftUI

/// Why the print is paused, right above "Resume" on the printer card (server 0.55.0).
struct PauseInfo: View {
    let reason: PauseReason

    @Environment(AppModel.self) private var app

    var body: some View {
        let t = app.l10n
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warn).accessibilityHidden(true)
                Text(reason.title(t)).font(.headline).foregroundStyle(Theme.text)
                Spacer(minLength: 8)
                if let slot = reason.slot { Text(slot).font(.subheadline).foregroundStyle(Theme.sub) }
            }
            if let hint = reason.hint(t) {
                Text(hint).font(.subheadline).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.warn, lineWidth: 2))
        .padding(.top, 14)
    }
}

/// The pauses of a print on the job screen, newest first: shows whether it is always the same spool.
struct PauseList: View {
    let pauses: [JobPause]

    @Environment(AppModel.self) private var app

    static func detail(_ t: L10n, _ p: JobPause) -> String {
        [Date(timeIntervalSince1970: p.at).formatted(date: .omitted, time: .shortened),
         p.layer.map { "\(t(.layer)) \($0)" }, p.reason.slot].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        let t = app.l10n
        if !pauses.isEmpty {
            PSCard(padding: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(t(.pausesTitle)).font(.headline).foregroundStyle(Theme.text)
                    ForEach(Array(pauses.reversed().enumerated()), id: \.offset) { _, p in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.reason.title(t)).font(.subheadline).foregroundStyle(Theme.text)
                            Text(Self.detail(t, p)).font(.footnote).foregroundStyle(Theme.sub)
                            if p.reason.code == "error", let text = p.reason.text {
                                Text(text).font(.footnote).foregroundStyle(Theme.sub)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.bottom, 12)
        }
    }
}
