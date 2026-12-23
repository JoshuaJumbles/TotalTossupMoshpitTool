import Foundation

/// How a sheet plays: each team's chance of winning it and how many rounds
/// it takes, worked out exactly rather than sampled.
///
/// A round is four flips landing on one cell, whose entity attacks with its
/// strength. The rules played here are the original ones:
///
/// - The marks land on the other team's squares in the attacker's room. A
///   square takes two wounds and is knocked out by the third.
/// - Every square in the room is wounded twice before any is knocked out,
///   and the weakest are knocked out first.
/// - A knocked-out cell that the flips land on is a strength 1 attack by the
///   other team instead.
/// - A team loses once `kosToLose` of its squares are knocked out. At 1 the
///   first knockout ends the sheet.
///
/// Those rules mean the only thing that matters about a position is how many
/// marks each team has taken in each room: who is wounded follows from the
/// count. So the answer does not depend on which enemy an attacker chooses
/// to mark, and the positions are few enough to walk through every one.
struct SheetBalance: Hashable, Sendable {
    /// One square of an entity. A square hanging off the grid adds health
    /// but is never the result of the flips.
    struct Square: Hashable, Sendable {
        var strength: Int
        var isOnGrid: Bool = true
    }

    /// One team's squares in one room.
    struct Group: Hashable, Sendable {
        var team: Team
        var room: Int
        var squares: [Square]
    }

    /// Everything about a layout the calculation needs.
    struct Setup: Hashable, Sendable {
        var groups: [Group]

        /// The fewest marks any one team can take in a room before a
        /// square of theirs is knocked out.
        var marksToFirstKO: Int? {
            groups.filter { !$0.squares.isEmpty }.map { $0.squares.count * SheetBalance.woundsPerSquare + 1 }.min()
        }
    }

    /// Wounds a square takes before the mark that knocks it out.
    static let woundsPerSquare = 2
    /// How long a round takes on Total Tossup Live: four flips of two
    /// seconds and a three second pause for the marks.
    static let secondsPerRound = 11.0
    /// A sheet leaning further than this many points from even is flagged.
    static let acceptedLean = 5.0
    /// More rounds than any sheet that can end needs.
    private static let roundLimit = 1000

    /// The share of sheets the humans win, of those that end.
    let humansWin: Double
    /// The average number of rounds, of those that end.
    let rounds: Double
    /// The rounds nine sheets in ten finish within.
    let usualRounds: ClosedRange<Int>
    /// The share of sheets that reach a position neither team can lose
    /// from. Only possible with two rooms and several knockouts to lose.
    let neverEnds: Double

    /// Points away from even, positive when the humans are favoured.
    var lean: Double { (humansWin - 0.5) * 100 }
    var isLopsided: Bool { abs(lean) > Self.acceptedLean }
    var seconds: Double { rounds * Self.secondsPerRound }

    /// Nil if the task is cancelled before it finishes, or if nothing on the
    /// sheet can ever be knocked out.
    init?(_ setup: Setup, kosToLose: Int) {
        // Weakest first. Between equals, a square off the grid goes first:
        // nothing lands there, so losing it changes nothing else.
        let groups = setup.groups.filter { !$0.squares.isEmpty }.map { group in
            var group = group
            group.squares.sort { ($0.strength, $0.isOnGrid ? 1 : 0) < ($1.strength, $1.isOnGrid ? 1 : 0) }
            return group
        }
        guard !groups.isEmpty, kosToLose >= 1 else { return nil }

        // A position is the marks each group has taken, packed into one number.
        let sizes = groups.map { $0.squares.count * 3 + 1 }
        var place = [Int](repeating: 1, count: groups.count)
        for index in 1..<groups.count { place[index] = place[index - 1] * sizes[index - 1] }
        let positions = place[groups.count - 1] * sizes[groups.count - 1]

        func knockedOut(_ marks: Int, in group: Int) -> Int {
            let count = groups[group].squares.count
            return max(0, min(count, marks - count * Self.woundsPerSquare))
        }

        /// What can happen in a round, as a group hit, how hard, and how
        /// many of the sixteen cells do it. `nil` is a round nothing comes of.
        struct Attack { var target: Int?; var marks: Int; var cells: Int }
        // For each group, and each number of its squares knocked out, what
        // landing on its cells does.
        let attacks: [[[Attack]]] = groups.indices.map { index in
            let group = groups[index]
            let enemy = groups.firstIndex { $0.room == group.room && $0.team != group.team }
            return (0...group.squares.count).map { down in
                var byStrength: [Int: Int] = [:]
                var turned = 0
                for (order, square) in group.squares.enumerated() where square.isOnGrid {
                    if order < down { turned += 1 } else { byStrength[square.strength, default: 0] += 1 }
                }
                var list = byStrength.map { Attack(target: enemy, marks: $0.key, cells: $0.value) }
                if turned > 0 { list.append(Attack(target: index, marks: 1, cells: turned)) }
                return list
            }
        }
        let cellCount = groups.reduce(0) { $0 + $1.squares.filter(\.isOnGrid).count }
        guard cellCount > 0 else { return nil }

        var chance = [Double](repeating: 0, count: positions)
        var live = [0]
        chance[0] = 1
        var humans = 0.0
        var ended: [Double] = []
        var marks = [Int](repeating: 0, count: groups.count)

        while !live.isEmpty, ended.count < Self.roundLimit {
            if Task.isCancelled { return nil }
            var next: [Int: Double] = [:]
            var endedNow = 0.0
            // Whether anything this round changed a position.
            var moved = false
            for position in live {
                let weight = chance[position]
                chance[position] = 0
                for index in groups.indices { marks[index] = position / place[index] % sizes[index] }
                for index in groups.indices {
                    for attack in attacks[index][knockedOut(marks[index], in: index)] {
                        let share = weight * Double(attack.cells) / Double(cellCount)
                        guard let target = attack.target else {
                            next[position, default: 0] += share
                            continue
                        }
                        // Marks past a room with nobody left standing are lost.
                        let landed = min(sizes[target] - 1, marks[target] + attack.marks)
                        let team = groups[target].team
                        var down = 0
                        for other in groups.indices where groups[other].team == team {
                            down += knockedOut(other == target ? landed : marks[other], in: other)
                        }
                        if down >= kosToLose {
                            endedNow += share
                            if team == .demon { humans += share }
                            moved = true
                        } else {
                            if landed != marks[target] { moved = true }
                            next[position + (landed - marks[target]) * place[target], default: 0] += share
                        }
                    }
                }
            }
            // Every position left is one no attack can change: a deadlock.
            if !moved { break }
            ended.append(endedNow)
            // What is left is so unlikely it would not show in the figures.
            live = next.filter { $0.value > 1e-13 }.map(\.key)
            for position in live { chance[position] = next[position]! }
        }

        let finished = ended.reduce(0, +)
        guard finished > 0 else { return nil }
        humansWin = humans / finished
        rounds = zip(1..., ended).reduce(0) { $0 + Double($1.0) * $1.1 } / finished
        neverEnds = max(0, 1 - finished) < 1e-6 ? 0 : 1 - finished

        var soFar = 0.0
        var low: Int?
        var high = ended.count
        for (round, share) in zip(1..., ended) {
            soFar += share / finished
            if low == nil, soFar >= 0.05 { low = round }
            if soFar >= 0.95 {
                high = round
                break
            }
        }
        usualRounds = (low ?? high)...high
    }
}

extension SheetAnalysis {
    /// The layout as the balance calculation sees it, or nil while cells
    /// are empty, doubly covered or hold a missing entity: flips could then
    /// land on a cell with no answer.
    var balanceSetup: SheetBalance.Setup? {
        let unplayable = issues.contains { issue in
            switch issue {
            case .missingEntity, .overlap, .emptyCells: true
            default: false
            }
        }
        return unplayable ? nil : SheetBalance.Setup(groups: balanceGroups)
    }
}
