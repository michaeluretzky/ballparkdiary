import Foundation

/// A single MLB game the user attended, derived from a parsed email ticket.
struct AttendedGame: Identifiable, Hashable, Codable {
    let id: UUID
    let date: Date
    let ballparkId: String
    let homeTeamId: String
    let awayTeamId: String
    let homeScore: Int
    let awayScore: Int
    /// true = rooted for home, false = rooted for away, nil = neutral observer.
    let userRootedForHome: Bool?
    let section: String
    let row: String
    let seat: String
    /// Order / confirmation number pulled from the real ticket — proof this is a
    /// purchased seat, not a random schedule match. Optional for backward-
    /// compatible decoding of diaries saved before this field existed.
    let confirmation: String?
    let weather: Weather
    let firstPitchTempF: Int
    let attendance: Int
    let durationMinutes: Int
    let highlights: [Highlight]
    let milestones: [PlayerMilestone]
    let pitching: [PitchingLine]
    /// Full batter box score, merged from the MLB live feed. Optional for
    /// backward-compatible decoding of diaries saved before this field existed.
    let batting: [BattingLine]?
    /// Who the user went to the game with (e.g. "Dad", "Sarah and Mike").
    let companions: String
    /// Free-form notes about the day — memories, moments, anything worth keeping.
    let memory: String
    let emailSubject: String   // surfaced during import (shared ticket / manual note)
    let source: String         // ticketing platform / receipt source
    /// Whether the game has been played (real final score) or is still upcoming
    /// (ticket for a future game — no score yet). Optional for backward-compatible
    /// decoding of diaries saved before this field existed (treated as completed).
    let status: Status?
    /// Whether this game was confirmed against the real MLB box score.
    /// nil for backward-compatible decoding of older saves (treated as verified).
    let isVerified: Bool?
    /// MLB game id — pins the exact game (doubleheaders share a date).
    var gamePk: Int?
    /// MLB's own "day" / "night" flag for the game.
    var dayNight: String?
    /// MLB game type: "R" regular season, postseason codes, "S" spring.
    var gameType: String?
    /// Innings played (from the linescore), 0/nil when unknown.
    var innings: Int?
    /// Version of the detail parser that last enriched this game.
    var detailsVersion: Int?

    /// Bump when `enriched(with:)` learns new facts so saved games re-fetch.
    static let currentDetailsVersion = 2

    /// Memberwise initializer with `batting` defaulted so existing call sites
    /// and older construction paths keep working unchanged.
    init(
        id: UUID, date: Date, ballparkId: String,
        homeTeamId: String, awayTeamId: String,
        homeScore: Int, awayScore: Int,
        userRootedForHome: Bool?,
        section: String, row: String, seat: String, confirmation: String?,
        weather: Weather, firstPitchTempF: Int,
        attendance: Int, durationMinutes: Int,
        highlights: [Highlight], milestones: [PlayerMilestone], pitching: [PitchingLine],
        batting: [BattingLine]? = nil,
        companions: String, memory: String,
        emailSubject: String, source: String, status: Status?,
        isVerified: Bool?,
        gamePk: Int? = nil,
        dayNight: String? = nil,
        gameType: String? = nil,
        innings: Int? = nil,
        detailsVersion: Int? = nil
    ) {
        self.id = id
        self.date = date
        self.ballparkId = ballparkId
        self.homeTeamId = homeTeamId
        self.awayTeamId = awayTeamId
        self.homeScore = homeScore
        self.awayScore = awayScore
        self.userRootedForHome = userRootedForHome
        self.section = section
        self.row = row
        self.seat = seat
        self.confirmation = confirmation
        self.weather = weather
        self.firstPitchTempF = firstPitchTempF
        self.attendance = attendance
        self.durationMinutes = durationMinutes
        self.highlights = highlights
        self.milestones = milestones
        self.pitching = pitching
        self.batting = batting
        self.companions = companions
        self.memory = memory
        self.emailSubject = emailSubject
        self.source = source
        self.status = status
        self.isVerified = isVerified
        self.gamePk = gamePk
        self.dayNight = dayNight
        self.gameType = gameType
        self.innings = innings
        self.detailsVersion = detailsVersion
    }

    /// Carry the MLB metadata fields over onto a rebuilt copy.
    private func keepingMetadata(_ copy: AttendedGame) -> AttendedGame {
        var copy = copy
        copy.gamePk = gamePk
        copy.dayNight = dayNight
        copy.gameType = gameType
        copy.innings = innings
        copy.detailsVersion = detailsVersion
        return copy
    }

    /// Resolved status, defaulting older saved games to `.completed`.
    var gameStatus: Status { status ?? .completed }
    /// Whether verified against the real box score. Legacy saves default to true.
    var verified: Bool { isVerified ?? true }
    /// A ticket for a game that hasn't been played yet — no real score exists.
    var isUpcoming: Bool { gameStatus == .upcoming }

    var ballpark: Ballpark { Ballpark.by(id: ballparkId) ?? Ballpark.unknown }
    var homeTeam: Team { Team.by(id: homeTeamId) ?? .unknown }
    var awayTeam: Team { Team.by(id: awayTeamId) ?? .unknown }
    var totalRuns: Int { homeScore + awayScore }
    var winnerTeam: Team { homeScore > awayScore ? homeTeam : awayTeam }
    /// A finished game with level scores (suspended / called) — neither side won.
    var isTie: Bool { homeScore == awayScore }
    /// The user's team won outright. Ties are never wins.
    var userWon: Bool {
        guard let rootedForHome = userRootedForHome, !isTie else { return false }
        let homeWon = homeScore > awayScore
        return rootedForHome ? homeWon : !homeWon
    }
    /// The user's team lost outright. Ties are never losses.
    var userLost: Bool {
        guard userRootedForHome != nil, !isTie else { return false }
        return !userWon
    }
    /// True when the score is trustworthy enough for stats: finished and
    /// confirmed against MLB (manual, unverified entries count as visits only).
    var hasTrustedScore: Bool { !isUpcoming && verified }
    /// Night game per MLB's flag. Legacy saves fall back to the weather only
    /// where it was derived from that same flag; otherwise unknown (nil).
    var isNightGame: Bool? {
        if let dayNight, !dayNight.isEmpty {
            return dayNight.lowercased() == "night"
        }
        switch weather {
        case .night: return true
        case .clear: return false
        default: return nil
        }
    }
    /// The team the user was rooting for, if any.
    var rootedTeam: Team? {
        guard let rootedForHome = userRootedForHome else { return nil }
        return rootedForHome ? homeTeam : awayTeam
    }
    var scoreString: String { isUpcoming ? "vs" : "\(awayScore) – \(homeScore)" }
    /// Batter box score lines, empty for older saves that predate the field.
    var battingLines: [BattingLine] { batting ?? [] }

    /// Confirmation number to surface, if the ticket carried one.
    var confirmationNumber: String? {
        guard let confirmation, !confirmation.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return confirmation
    }
    /// Whether we have any real seat location from the ticket.
    var hasSeatInfo: Bool {
        [section, row, seat].contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty && $0 != "—" }
    }

    /// Whether the user has added personal memories to this game.
    var hasMemory: Bool {
        !companions.trimmingCharacters(in: .whitespaces).isEmpty
        || !memory.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// True once verified box-score facts have been merged in. Used to decide
    /// whether a pull-to-refresh should re-fetch a game's details.
    var isEnriched: Bool { durationMinutes > 0 || !highlights.isEmpty || !milestones.isEmpty }

    /// True when a finished game still needs a detail fetch — either it was
    /// never enriched, or it was enriched before batter box scores existed
    /// (`batting == nil` on legacy saves) and needs a one-time backfill.
    var needsDetailBackfill: Bool {
        !isUpcoming
            && (!isEnriched || batting == nil || (detailsVersion ?? 0) < AttendedGame.currentDetailsVersion)
    }

    /// Return a copy with updated seat information.
    func withSeat(section: String, row: String, seat: String) -> AttendedGame {
        keepingMetadata(AttendedGame(
            id: id, date: date, ballparkId: ballparkId,
            homeTeamId: homeTeamId, awayTeamId: awayTeamId,
            homeScore: homeScore, awayScore: awayScore,
            userRootedForHome: userRootedForHome,
            section: section, row: row, seat: seat, confirmation: confirmation,
            weather: weather, firstPitchTempF: firstPitchTempF,
            attendance: attendance, durationMinutes: durationMinutes,
            highlights: highlights, milestones: milestones, pitching: pitching,
            batting: batting,
            companions: companions, memory: memory,
            emailSubject: emailSubject, source: source, status: status,
            isVerified: isVerified
        ))
    }

    /// Return a copy filed under a different ballpark (data corrections).
    func movedTo(ballparkId newParkId: String) -> AttendedGame {
        keepingMetadata(AttendedGame(
            id: id, date: date, ballparkId: newParkId,
            homeTeamId: homeTeamId, awayTeamId: awayTeamId,
            homeScore: homeScore, awayScore: awayScore,
            userRootedForHome: userRootedForHome,
            section: section, row: row, seat: seat, confirmation: confirmation,
            weather: weather, firstPitchTempF: firstPitchTempF,
            attendance: attendance, durationMinutes: durationMinutes,
            highlights: highlights, milestones: milestones, pitching: pitching,
            batting: batting,
            companions: companions, memory: memory,
            emailSubject: emailSubject, source: source, status: status,
            isVerified: isVerified
        ))
    }

    /// Return a copy with updated memory fields.
    func withMemory(companions: String, memory: String) -> AttendedGame {
        keepingMetadata(AttendedGame(
            id: id, date: date, ballparkId: ballparkId,
            homeTeamId: homeTeamId, awayTeamId: awayTeamId,
            homeScore: homeScore, awayScore: awayScore,
            userRootedForHome: userRootedForHome,
            section: section, row: row, seat: seat, confirmation: confirmation,
            weather: weather, firstPitchTempF: firstPitchTempF,
            attendance: attendance, durationMinutes: durationMinutes,
            highlights: highlights, milestones: milestones, pitching: pitching,
            batting: batting,
            companions: companions, memory: memory,
            emailSubject: emailSubject, source: source, status: status,
            isVerified: isVerified
        ))
    }

    /// Return a copy with the user's rooting interest changed to the given side.
    /// Pass nil to indicate neutral (rooting for neither team).
    func rooting(forHome rootedForHome: Bool?) -> AttendedGame {
        keepingMetadata(AttendedGame(
            id: id, date: date, ballparkId: ballparkId,
            homeTeamId: homeTeamId, awayTeamId: awayTeamId,
            homeScore: homeScore, awayScore: awayScore,
            userRootedForHome: rootedForHome,
            section: section, row: row, seat: seat, confirmation: confirmation,
            weather: weather, firstPitchTempF: firstPitchTempF,
            attendance: attendance, durationMinutes: durationMinutes,
            highlights: highlights, milestones: milestones, pitching: pitching,
            batting: batting,
            companions: companions, memory: memory,
            emailSubject: emailSubject, source: source, status: status,
            isVerified: isVerified
        ))
    }

    /// Promote an upcoming game to completed once its real final score is known.
    func completed(homeScore: Int, awayScore: Int) -> AttendedGame {
        keepingMetadata(AttendedGame(
            id: id, date: date, ballparkId: ballparkId,
            homeTeamId: homeTeamId, awayTeamId: awayTeamId,
            homeScore: homeScore, awayScore: awayScore,
            userRootedForHome: userRootedForHome,
            section: section, row: row, seat: seat, confirmation: confirmation,
            weather: weather, firstPitchTempF: firstPitchTempF,
            attendance: attendance, durationMinutes: durationMinutes,
            highlights: highlights, milestones: milestones, pitching: pitching,
            batting: batting,
            companions: companions, memory: memory,
            emailSubject: emailSubject, source: source, status: .completed,
            isVerified: true
        ))
    }

    /// Merge verified facts, scoring-play highlights and detected milestones from
    /// the MLB live feed into this game. Only applies to finished games.
    func enriched(with details: GameDetails) -> AttendedGame {
        guard !isUpcoming else { return self }
        let resolvedWeather = AttendedGame.weather(
            condition: details.weatherCondition,
            dayNight: details.dayNight,
            roof: ballpark.roof
        )
        return AttendedGame(
            id: id, date: date, ballparkId: ballparkId,
            homeTeamId: homeTeamId, awayTeamId: awayTeamId,
            homeScore: homeScore, awayScore: awayScore,
            userRootedForHome: userRootedForHome,
            section: section, row: row, seat: seat, confirmation: confirmation,
            weather: resolvedWeather ?? weather,
            firstPitchTempF: details.tempF > 0 ? details.tempF : firstPitchTempF,
            attendance: details.attendance > 0 ? details.attendance : attendance,
            durationMinutes: details.durationMinutes > 0 ? details.durationMinutes : durationMinutes,
            highlights: AttendedGame.highlights(from: details),
            milestones: AttendedGame.milestones(from: details),
            pitching: details.pitching,
            batting: details.batting.isEmpty ? (batting ?? []) : details.batting,
            companions: companions, memory: memory,
            emailSubject: emailSubject, source: source, status: .completed,
            isVerified: true,
            gamePk: gamePk,
            dayNight: details.dayNight.isEmpty ? dayNight : details.dayNight.lowercased(),
            gameType: details.gameType.isEmpty ? gameType : details.gameType,
            innings: details.innings > 0 ? details.innings : innings,
            detailsVersion: AttendedGame.currentDetailsVersion
        )
    }

    /// Copy pinned to an exact MLB game (id + MLB's day/night flag).
    func pinned(to result: MLBGameResult) -> AttendedGame {
        var copy = self
        copy.gamePk = result.gamePk
        if !result.dayNight.isEmpty { copy.dayNight = result.dayNight.lowercased() }
        return copy
    }

    enum Status: String, Codable { case completed, upcoming }

    enum Weather: String, CaseIterable, Codable {
        case clear = "Clear"
        case partlyCloudy = "Partly Cloudy"
        case cloudy = "Cloudy"
        case rain = "Rain Delay"
        case dome = "Dome"
        case night = "Night Clear"

        var symbol: String {
            switch self {
            case .clear: return "sun.max.fill"
            case .partlyCloudy: return "cloud.sun.fill"
            case .cloudy: return "cloud.fill"
            case .rain: return "cloud.rain.fill"
            case .dome: return "building.columns.fill"
            case .night: return "moon.stars.fill"
            }
        }
    }

    struct Highlight: Hashable, Codable {
        let inning: String      // "T7", "B9"
        let description: String // "Judge solo HR to deep CF (412 ft)"
        let kind: Kind
        enum Kind: String, Codable { case homeRun, hit, pitching, defense, walkoff }

        var symbol: String {
            switch kind {
            case .homeRun: return "baseball.fill"
            case .hit: return "figure.baseball"
            case .pitching: return "flame.fill"
            case .defense: return "shield.lefthalf.filled"
            case .walkoff: return "star.circle.fill"
            }
        }
    }
}

/// A career milestone reached by an MLB player during a game the user
/// attended. Sourced (in a future version) from the MLB Stats API; for now
/// surfaced from confirmed game data. Tapping a milestone opens a detail screen.
struct PlayerMilestone: Identifiable, Hashable, Codable {
    let id: UUID
    let playerName: String
    let teamId: String
    let title: String       // e.g. "300th Career Home Run"
    let category: Category
    let stat: String        // e.g. "HR #300"
    let detail: String      // longer description
    let context: String     // historical context ("Joined a club of 154 players...")
    let inning: String?     // optional inning marker

    var team: Team { Team.by(id: teamId) ?? .unknown }

    enum Category: String, Codable {
        case homeRun
        case hits
        case strikeouts
        case wins
        case steals
        case debut
        case noHitter
        case cycle
        case milestone

        var symbol: String {
            switch self {
            case .homeRun: return "baseball.fill"
            case .hits: return "figure.baseball"
            case .strikeouts: return "flame.fill"
            case .wins: return "trophy.fill"
            case .steals: return "figure.run"
            case .debut: return "sparkles"
            case .noHitter: return "hand.raised.fill"
            case .cycle: return "arrow.triangle.2.circlepath"
            case .milestone: return "rosette"
            }
        }

        var label: String {
            switch self {
            case .homeRun: return "Home Run"
            case .hits: return "Hits"
            case .strikeouts: return "Strikeouts"
            case .wins: return "Wins"
            case .steals: return "Stolen Bases"
            case .debut: return "Debut"
            case .noHitter: return "No-Hitter"
            case .cycle: return "Cycle"
            case .milestone: return "Milestone"
            }
        }
    }
}

// MARK: - Deriving highlights & milestones from the live feed

extension AttendedGame {
    /// Career home-run totals worth flagging — every century mark plus historic
    /// milestones (660 Mays, 700, 714 Ruth, 755 Aaron, 762 Bonds). Lower
    /// thresholds catch early-career and mid-career achievements too.
    private static let famousHomeRunMarks: [Int] = [
        100, 200, 300, 400, 500, 600, 660, 700, 714, 755, 762, 800
    ]
    /// Career hits milestones worth flagging.
    private static let famousHitMarks: [Int] = [2000, 3000, 4000]
    /// Career wins milestones for pitchers.
    private static let famousWinMarks: [Int] = [100, 200, 300, 400]
    /// Career saves milestones for closers.
    private static let famousSaveMarks: [Int] = [200, 300, 400, 500, 600]
    /// Career strikeout milestones.
    private static let famousStrikeoutMarks: [Int] = [2000, 3000, 4000, 5000]

    static func weather(condition: String, dayNight: String, roof: Ballpark.RoofType) -> Weather? {
        if roof == .dome { return .dome }
        let c = condition.lowercased()
        if c.contains("roof closed") || c.contains("dome") { return .dome }
        if c.contains("rain") || c.contains("drizzle") || c.contains("shower") { return .rain }
        if c.contains("cloud") || c.contains("overcast") {
            return c.contains("partly") ? .partlyCloudy : .cloudy
        }
        // Clear / sunny / fair
        return dayNight.lowercased() == "day" ? .clear : .night
    }

    private static func inningLabel(half: String, inning: Int) -> String {
        (half == "bottom" ? "B" : "T") + "\(inning)"
    }

    static func highlights(from details: GameDetails) -> [Highlight] {
        var result: [Highlight] = []
        for play in details.scoringPlays {
            let isHR = play.event.lowercased().contains("home run")
            result.append(Highlight(
                inning: inningLabel(half: play.halfInning, inning: play.inning),
                description: play.description,
                kind: isHR ? .homeRun : .hit
            ))
        }
        // Surface dominant pitching lines (complete games or 10+ strikeouts).
        for line in details.pitching where line.completeGames >= 1 || line.strikeOuts >= 10 {
            let summary = "\(line.name): \(line.inningsPitched) IP, \(line.hits) H, \(line.runs) R, \(line.strikeOuts) K on \(line.pitches) pitches"
            result.append(Highlight(inning: "P", description: summary, kind: .pitching))
        }
        if let walkOff = details.walkOff {
            let text = walkOff.description.isEmpty ? "Walk-off win in the \(ordinal(walkOff.inning))" : walkOff.description
            result.append(Highlight(inning: "B\(walkOff.inning)", description: text, kind: .walkoff))
        }
        return result
    }

    /// Outs recorded from an innings-pitched string ("8.2" → 26).
    static func outs(fromInningsPitched ip: String) -> Int {
        let parts = ip.split(separator: ".")
        let whole = Int(parts.first ?? "") ?? 0
        let partial = parts.count > 1 ? (Int(parts[1]) ?? 0) : 0
        return whole * 3 + min(partial, 2)
    }

    /// First mark crossed by going from `before` (exclusive) to `after` (inclusive).
    private static func crossedMark(_ marks: [Int], before: Int, after: Int) -> Int? {
        marks.first { before < $0 && $0 <= after }
    }

    static func milestones(from details: GameDetails) -> [PlayerMilestone] {
        var result: [PlayerMilestone] = []
        // Career totals only exist for regular-season games; the service leaves
        // them nil otherwise, and this guard keeps older data honest too.
        let careerEligible = details.gameType.isEmpty || details.gameType == "R"

        // Career home-run milestones (exact total through each homer).
        for hr in details.homeRuns where careerEligible {
            guard let total = hr.careerHomeRunTotal, total > 0 else { continue }
            let teamId = Team.by(mlbId: hr.battingTeamMlbId)?.id ?? ""
            let inning = inningLabel(half: hr.halfInning, inning: hr.inning)
            let grandSlamNote = hr.rbi >= 4 ? " (grand slam)" : ""

            if famousHomeRunMarks.contains(total) {
                result.append(PlayerMilestone(
                    id: UUID(), playerName: hr.batter, teamId: teamId,
                    title: "\(ordinal(total)) Career Home Run",
                    category: .homeRun, stat: "HR #\(total)",
                    detail: hr.description + grandSlamNote,
                    context: "You were there for \(hr.batter)'s \(ordinal(total)) career home run.",
                    inning: inning
                ))
            } else if let mark = famousHomeRunMarks.first(where: { $0 > total && $0 - total <= 10 }) {
                let away = mark - total
                result.append(PlayerMilestone(
                    id: UUID(), playerName: hr.batter, teamId: teamId,
                    title: "Career HR #\(total) — Chasing \(mark)",
                    category: .homeRun, stat: "HR #\(total)",
                    detail: hr.description + grandSlamNote,
                    context: "\(hr.batter)'s \(ordinal(total)) career home run — now just \(away) away from \(mark). You saw the chase live.",
                    inning: inning
                ))
            }
        }

        // Career hit marks (2,000 / 3,000 / 4,000), counted through this game.
        if careerEligible {
            for line in details.batting where line.hits > 0 {
                guard let after = details.careerHits[line.playerMlbId], after > 0 else { continue }
                let before = after - line.hits
                guard let mark = crossedMark(famousHitMarks, before: before, after: after) else { continue }
                let teamId = Team.by(mlbId: line.teamMlbId)?.id ?? ""
                result.append(PlayerMilestone(
                    id: UUID(), playerName: line.name, teamId: teamId,
                    title: "\(ordinal(mark)) Career Hit",
                    category: .hits, stat: "Hit #\(mark)",
                    detail: "\(line.name) went \(line.hits)-for-\(line.atBats) and collected career hit #\(mark).",
                    context: "You were in the building for \(line.name)'s \(ordinal(mark)) career hit.",
                    inning: nil
                ))
            }
        }

        // Hit for the cycle — single, double, triple and homer in one game.
        for line in details.batting {
            let singles = line.hits - line.doubles - line.triples - line.homeRuns
            guard singles >= 1, line.doubles >= 1, line.triples >= 1, line.homeRuns >= 1 else { continue }
            let teamId = Team.by(mlbId: line.teamMlbId)?.id ?? ""
            result.append(PlayerMilestone(
                id: UUID(), playerName: line.name, teamId: teamId,
                title: "Hit for the Cycle",
                category: .cycle,
                stat: "\(line.hits)-for-\(line.atBats), \(line.rbi) RBI",
                detail: "\(line.name) singled, doubled, tripled and homered.",
                context: "The cycle is rarer than a no-hitter. You saw all four.",
                inning: nil
            ))
        }

        // Team-level pitching feats: no-hitters (solo or combined), perfect games.
        var noHitPitchers = Set<Int>()
        let teams = Dictionary(grouping: details.pitching, by: \.teamMlbId)
        for (teamMlbId, lines) in teams.sorted(by: { $0.key < $1.key }) {
            let totalOuts = lines.reduce(0) { $0 + outs(fromInningsPitched: $1.inningsPitched) }
            let hits = lines.reduce(0) { $0 + $1.hits }
            guard totalOuts >= 27, hits == 0, !lines.isEmpty else { continue }
            let walks = lines.reduce(0) { $0 + $1.walks }
            let hbp = lines.reduce(0) { $0 + $1.hitBatsmen }
            let faced = lines.reduce(0) { $0 + $1.battersFaced }
            let errors = teamMlbId == details.homeMlbId ? details.homeErrors : details.awayErrors
            let perfect = walks == 0 && hbp == 0 && errors == 0 && faced == totalOuts
            let teamId = Team.by(mlbId: teamMlbId)?.id ?? ""
            let strikeOuts = lines.reduce(0) { $0 + $1.strikeOuts }
            let innings = totalOuts / 3
            for line in lines { noHitPitchers.insert(line.playerMlbId) }

            if lines.count == 1, let line = lines.first {
                let pieces = "\(line.inningsPitched) IP, 0 H, \(line.walks) BB, \(line.strikeOuts) K on \(line.pitches) pitches"
                result.append(PlayerMilestone(
                    id: UUID(), playerName: line.name, teamId: teamId,
                    title: perfect ? "Perfect Game" : "No-Hitter",
                    category: .noHitter,
                    stat: pieces,
                    detail: perfect
                        ? "\(line.name) retired all \(totalOuts) batters he faced."
                        : "\(line.name) held the opposition hitless: \(pieces).",
                    context: perfect
                        ? "No hits, no walks, no errors — nobody reached base. You saw a perfect game."
                        : "A no-hitter, start to finish. You were there for every out.",
                    inning: nil
                ))
            } else {
                let names = lines.map(\.name).joined(separator: ", ")
                result.append(PlayerMilestone(
                    id: UUID(), playerName: names, teamId: teamId,
                    title: perfect ? "Combined Perfect Game" : "Combined No-Hitter",
                    category: .noHitter,
                    stat: "\(lines.count) pitchers, \(innings) IP, 0 H, \(walks) BB, \(strikeOuts) K",
                    detail: "\(lines.count) pitchers combined to hold the opposition hitless.",
                    context: "A combined no-hitter: \(names).",
                    inning: nil
                ))
            }
        }

        // Individual pitching gems and career milestones (wins, saves, strikeouts).
        for line in details.pitching {
            let teamId = Team.by(mlbId: line.teamMlbId)?.id ?? ""
            let isCompleteGame = line.completeGames >= 1
            let isShutout = line.shutouts >= 1 || (isCompleteGame && line.runs == 0)
            let lineOuts = outs(fromInningsPitched: line.inningsPitched)
            let soloOnStaff = (teams[line.teamMlbId]?.count ?? 0) == 1

            if isCompleteGame, !noHitPitchers.contains(line.playerMlbId) {
                let maddux = isShutout && soloOnStaff && lineOuts >= 27 && (1..<100).contains(line.pitches)
                let title: String
                if maddux {
                    title = "Maddux — Sub-100-Pitch Shutout"
                } else if isShutout {
                    title = "Complete-Game Shutout"
                } else {
                    title = "\(line.hits)-Hit Complete Game"
                }
                let pieces = "\(line.inningsPitched) IP, \(line.hits) H, \(line.runs) R, \(line.walks) BB, \(line.strikeOuts) K on \(line.pitches) pitches"
                result.append(PlayerMilestone(
                    id: UUID(), playerName: line.name, teamId: teamId,
                    title: title, category: .milestone,
                    stat: pieces,
                    detail: "\(line.name) went the distance: \(pieces).",
                    context: maddux
                        ? "A Maddux: a nine-inning shutout on under 100 pitches. One of the rarest feats in baseball."
                        : "A complete game is rare these days. You saw every pitch.",
                    inning: nil
                ))
            } else if !isCompleteGame, line.strikeOuts >= 12 {
                let elite = line.strikeOuts >= 15
                result.append(PlayerMilestone(
                    id: UUID(), playerName: line.name, teamId: teamId,
                    title: "\(line.strikeOuts)-Strikeout Game",
                    category: .strikeouts,
                    stat: "\(line.strikeOuts) K in \(line.inningsPitched) IP",
                    detail: "\(line.name) racked up \(line.strikeOuts) strikeouts.",
                    context: elite
                        ? "15 strikeouts in a single game is elite. You were in the building."
                        : "\(line.strikeOuts) strikeouts in one game is a night to remember.",
                    inning: nil
                ))
            }

            guard careerEligible else { continue }

            // Career totals are counted THROUGH this game; a mark counts only
            // when this game's own contribution carried him across it.
            if let careerW = line.careerWins, careerW > 0 {
                let before = careerW - (line.isWinner ? 1 : 0)
                if let mark = crossedMark(famousWinMarks, before: before, after: careerW) {
                    result.append(PlayerMilestone(
                        id: UUID(), playerName: line.name, teamId: teamId,
                        title: "\(ordinal(mark)) Career Win",
                        category: .wins,
                        stat: "Win #\(mark)",
                        detail: "\(line.name) earned his \(ordinal(mark)) career win — \(line.inningsPitched) IP, \(line.hits) H, \(line.earnedRuns) ER.",
                        context: "You were there for career win #\(mark).",
                        inning: nil
                    ))
                } else if line.isWinner, let mark = famousWinMarks.first(where: { $0 > careerW && $0 - careerW <= 5 }) {
                    result.append(PlayerMilestone(
                        id: UUID(), playerName: line.name, teamId: teamId,
                        title: "Career Win #\(careerW) — \(mark - careerW) to \(mark)",
                        category: .wins,
                        stat: "Win #\(careerW)",
                        detail: "\(line.name) is closing in on \(mark) career wins.",
                        context: "\(line.name) now has \(careerW) wins. You saw the journey.",
                        inning: nil
                    ))
                }
            }
            if let careerSv = line.careerSaves, careerSv > 0 {
                let before = careerSv - line.saves
                if let mark = crossedMark(famousSaveMarks, before: before, after: careerSv) {
                    result.append(PlayerMilestone(
                        id: UUID(), playerName: line.name, teamId: teamId,
                        title: "\(ordinal(mark)) Career Save",
                        category: .milestone,
                        stat: "Save #\(mark)",
                        detail: "\(line.name) notched his \(ordinal(mark)) career save.",
                        context: "The save became an official stat in 1969. Only a select group reaches \(mark).",
                        inning: nil
                    ))
                } else if line.saves > 0, let mark = famousSaveMarks.first(where: { $0 > careerSv && $0 - careerSv <= 5 }) {
                    result.append(PlayerMilestone(
                        id: UUID(), playerName: line.name, teamId: teamId,
                        title: "Save #\(careerSv) — \(mark - careerSv) to \(mark)",
                        category: .milestone,
                        stat: "Save #\(careerSv)",
                        detail: "\(line.name) is \(mark - careerSv) saves from the \(mark)-save club.",
                        context: "\(line.name) is chasing the elite \(mark)-save milestone.",
                        inning: nil
                    ))
                }
            }
            if let careerK = line.careerStrikeouts, careerK > 0 {
                let before = careerK - line.strikeOuts
                if let mark = crossedMark(famousStrikeoutMarks, before: before, after: careerK) {
                    result.append(PlayerMilestone(
                        id: UUID(), playerName: line.name, teamId: teamId,
                        title: "\(ordinal(mark)) Career Strikeout",
                        category: .strikeouts,
                        stat: "K #\(mark)",
                        detail: "\(line.name) recorded his \(ordinal(mark)) career strikeout.",
                        context: "\(mark)+ strikeouts puts \(line.name) among the game's all-time greats.",
                        inning: nil
                    ))
                } else if line.strikeOuts > 0, let mark = famousStrikeoutMarks.first(where: { $0 > careerK && $0 - careerK <= 10 }) {
                    result.append(PlayerMilestone(
                        id: UUID(), playerName: line.name, teamId: teamId,
                        title: "Strikeout #\(careerK) — \(mark - careerK) to \(mark)",
                        category: .strikeouts,
                        stat: "K #\(careerK)",
                        detail: "\(line.name) is \(mark - careerK) Ks from \(mark) career strikeouts.",
                        context: "\(line.name) is on the doorstep of the \(mark)-K club.",
                        inning: nil
                    ))
                }
            }
        }

        return result
    }

    static func ordinal(_ n: Int) -> String {
        let suffix: String
        let ones = n % 10, tens = (n / 10) % 10
        if tens == 1 { suffix = "th" }
        else {
            switch ones { case 1: suffix = "st"; case 2: suffix = "nd"; case 3: suffix = "rd"; default: suffix = "th" }
        }
        return "\(n)\(suffix)"
    }
}

// MARK: - Building attended games from real data

extension AttendedGame {
    /// Build an attended game from a confirmed MLB Stats API result with an
    /// explicitly known ballpark — used by the photo locator, where GPS pins
    /// the exact stadium (including neutral / international venues that aren't a
    /// home team's regular park, e.g. London Stadium or Tokyo Dome).
    static func from(
        result: MLBGameResult,
        ballpark: Ballpark,
        source: String,
        emailSubject: String,
        favoriteTeamId: String?
    ) -> AttendedGame? {
        guard
            let homeTeam = Team.by(mlbId: result.homeMlbId),
            let awayTeam = Team.by(mlbId: result.awayMlbId)
        else { return nil }

        let rootedForHome: Bool?
        if favoriteTeamId == homeTeam.id {
            rootedForHome = true
        } else if favoriteTeamId == awayTeam.id {
            rootedForHome = false
        } else {
            rootedForHome = nil
        }

        let weather: Weather = {
            switch ballpark.roof {
            case .dome: return .dome
            case .retractable, .open:
                return result.dayNight.lowercased() == "day" ? .clear : .night
            }
        }()

        let isFinal = result.isFinal
        return AttendedGame(
            id: UUID(),
            date: result.date,
            ballparkId: ballpark.id,
            homeTeamId: homeTeam.id,
            awayTeamId: awayTeam.id,
            homeScore: isFinal ? result.homeScore : 0,
            awayScore: isFinal ? result.awayScore : 0,
            userRootedForHome: rootedForHome,
            section: "", row: "", seat: "",
            confirmation: nil,
            weather: weather,
            firstPitchTempF: 0,
            attendance: 0,
            durationMinutes: 0,
            highlights: [],
            milestones: [],
            pitching: [],
            companions: "",
            memory: "",
            emailSubject: emailSubject,
            source: source,
            status: isFinal ? .completed : .upcoming,
            isVerified: true,
            gamePk: result.gamePk,
            dayNight: result.dayNight.isEmpty ? nil : result.dayNight.lowercased()
        )
    }

    /// Build an attended game from a confirmed MLB Stats API result plus the
    /// originating ticket email. Score, teams, venue and date are real; seat
    /// details and rooting interest are best-effort from the user's profile.
    static func from(
        result: MLBGameResult,
        source: String,
        emailSubject: String,
        favoriteTeamId: String?,
        section: String = "",
        row: String = "",
        seat: String = "",
        confirmation: String? = nil
    ) -> AttendedGame? {
        guard
            let homeTeam = Team.by(mlbId: result.homeMlbId),
            let awayTeam = Team.by(mlbId: result.awayMlbId),
            let ballpark = Ballpark.by(venueName: result.venueName)
                ?? Ballpark.home(teamId: homeTeam.id, on: result.date)
        else { return nil }

        let rootedForHome: Bool?
        if favoriteTeamId == homeTeam.id {
            rootedForHome = true
        } else if favoriteTeamId == awayTeam.id {
            rootedForHome = false
        } else {
            rootedForHome = nil  // neutral — neither team is the user's favorite
        }

        let weather: Weather = {
            switch ballpark.roof {
            case .dome: return .dome
            case .retractable, .open:
                return result.dayNight.lowercased() == "day" ? .clear : .night
            }
        }()

        // Only a finished game has a real score; an upcoming ticket has none yet.
        let isFinal = result.isFinal
        return AttendedGame(
            id: UUID(),
            date: result.date,
            ballparkId: ballpark.id,
            homeTeamId: homeTeam.id,
            awayTeamId: awayTeam.id,
            homeScore: isFinal ? result.homeScore : 0,
            awayScore: isFinal ? result.awayScore : 0,
            userRootedForHome: rootedForHome,
            section: section,
            row: row,
            seat: seat,
            confirmation: confirmation,
            weather: weather,
            firstPitchTempF: 0,
            attendance: 0,
            durationMinutes: 0,
            highlights: [],
            milestones: [],
            pitching: [],
            companions: "",
            memory: "",
            emailSubject: emailSubject,
            source: source,
            status: isFinal ? .completed : .upcoming,
            isVerified: true,
            gamePk: result.gamePk,
            dayNight: result.dayNight.isEmpty ? nil : result.dayNight.lowercased()
        )
    }
}
