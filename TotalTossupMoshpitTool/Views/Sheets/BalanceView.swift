import SwiftUI

/// How the sheet being edited plays, above the rules it breaks: the humans'
/// chance of winning it and how long it takes. Worked out afresh after every
/// change, off the main thread, with the last answer left showing meanwhile.
struct BalanceView: View {
    /// Nil while the sheet cannot be played.
    let setup: SheetBalance.Setup?
    let issues: [LayoutIssue]
    /// Under the grid, the grid shrinks to make room for the figures. Beside
    /// it nothing can, so on a screen too short for everything the figures
    /// are left out and the warnings keep their place.
    var stepsAside = false

    /// A rule being tried out rather than part of any sheet, so it is the
    /// same across all of them.
    @AppStorage("balanceKOsToLose") private var kosToLose = 1
    @State private var balance: SheetBalance?
    /// One line of the warnings list, which grows with the text size.
    @ScaledMetric(relativeTo: .footnote) private var lineHeight = 18.0

    private static let kosChoices = 1...6

    private struct Question: Hashable {
        var setup: SheetBalance.Setup?
        var kosToLose: Int
    }

    var body: some View {
        Group {
            if stepsAside {
                // The first that fits: everything, or the warnings alone.
                ViewThatFits(in: .vertical) {
                    content
                    warnings(sayingWhoWins: true)
                }
            } else {
                content
            }
        }
        .task(id: Question(setup: setup, kosToLose: kosToLose)) {
            guard let setup else {
                balance = nil
                return
            }
            let kos = kosToLose
            let work = Task.detached(priority: .userInitiated) { SheetBalance(setup, kosToLose: kos) }
            let answer = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
            if !Task.isCancelled { balance = answer }
        }
    }

    private var content: some View {
        VStack(spacing: 6) {
            if let balance {
                HStack(spacing: 8) {
                    figure("Humans win", balance.humansWin.formatted(.percent.precision(.fractionLength(1))), flagged: balance.isLopsided)
                    figure("Rounds", balance.rounds.formatted(.number.precision(.fractionLength(1))))
                    kosMenu
                }
                .font(.subheadline)
                // Text that may shrink to fit its width would otherwise be
                // squashed flat when a tall board leaves little room.
                .fixedSize(horizontal: false, vertical: true)
            }
            // Room is kept for the first line to show, and no more is asked for.
            warnings(sayingWhoWins: false).frame(minHeight: lineHeight, idealHeight: lineHeight)
        }
    }

    /// A sheet with nothing to fix says how long it takes instead, and who
    /// wins it when the figures above are left out.
    private func warnings(sayingWhoWins: Bool) -> some View {
        WarningsView(
            issues: issues,
            praise: balance.map { balance in
                let chance = balance.humansWin.formatted(.percent.precision(.fractionLength(1)))
                return (sayingWhoWins ? "Humans win \(chance) · " : "") + summary(balance)
            },
            cautions: balance.flatMap(deadlock).map { [$0] } ?? []
        )
    }

    private func figure(_ title: String, _ value: String, flagged: Bool = false) -> some View {
        HStack(spacing: 6) {
            // Smaller than the figure, so three of these fit across a phone.
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).fontWeight(.semibold).foregroundStyle(flagged ? Color.orange : Color.primary)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemBackground), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(value)\(flagged ? ", lopsided" : "")")
    }

    private var kosMenu: some View {
        Menu {
            Picker("Knockouts to lose", selection: $kosToLose) {
                ForEach(Self.kosChoices, id: \.self) { Text(Self.name(kos: $0)).tag($0) }
            }
        } label: {
            HStack(spacing: 4) {
                Text(Self.name(kos: kosToLose))
                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color(.secondarySystemBackground), in: Capsule())
        }
        .accessibilityLabel("Knockouts to lose, \(kosToLose)")
    }

    private static func name(kos: Int) -> String {
        kos == 1 ? "First KO" : "\(kos) KOs"
    }

    private func summary(_ balance: SheetBalance) -> String {
        let usual = balance.usualRounds
        let rounds = usual.lowerBound == usual.upperBound ? "\(usual.lowerBound)" : "\(usual.lowerBound)–\(usual.upperBound)"
        let seconds = Int(balance.seconds.rounded())
        var parts = ["Usually \(rounds) rounds", "\(seconds / 60):\(String(format: "%02d", seconds % 60))"]
        if kosToLose == 1, let marks = setup?.marksToFirstKO {
            parts.append("\(marks) marks to a KO")
        }
        return parts.joined(separator: " · ")
    }

    private func deadlock(_ balance: SheetBalance) -> String? {
        guard balance.neverEnds > 0 else { return nil }
        // Never "0%" for something that does happen.
        let share = balance.neverEnds < 0.01 ? "Under 1%" : balance.neverEnds.formatted(.percent.precision(.fractionLength(0)))
        return "\(share) of plays reach a tie nobody can break."
    }
}
