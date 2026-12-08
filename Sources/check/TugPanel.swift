import AppKit
import SwiftUI
import CheckCore

// 아잉 줄다리기 창 안(tug/SPEC.md §3): 로비(연습 · 판돈 · 받은 신청 · 보낸 신청 · 신청할 사람 · 순위 · 전적) · 판(줄 · 리본 · 두 아잉이 ·
// '영차' 원 · 당기기 단추) · 결과. 판 화면은 스토어 `snapshot(at:)` 한 장만 그린다(TimelineView). 문구는 코어 `TugNoticeText` 한 곳.
// 대표 결정 #d_xuZ8pQuBpRUh 의 초안 그림(줄 · 리본 · 내 선 · 상대 선 · 영차 원 · 큰 단추) 그대로. '생존' · 다리 무대 연출 없음.

enum TugPalette {
    static let window = Color(red: 0.12, green: 0.14, blue: 0.19)
    static let card = Color.white.opacity(0.06)
    static let ground = Color(red: 0.23, green: 0.25, blue: 0.32)
    static let rope = Color(red: 0.85, green: 0.70, blue: 0.48)
    static let ribbon = Color(red: 1.0, green: 0.36, blue: 0.56)
    static let myLine = Color(red: 0.44, green: 0.83, blue: 0.64)
    static let opponentLine = Color(red: 1.0, green: 0.54, blue: 0.54)
    static let beat = Color(red: 0.62, green: 0.71, blue: 1.0)
    static let button = Color(red: 0.42, green: 0.55, blue: 1.0)
    static let me = Color(red: 0.73, green: 0.64, blue: 1.0)
    static let opponent = Color(red: 1.0, green: 0.79, blue: 0.47)
    static let highlight = Color(red: 1.0, green: 0.84, blue: 0.45)

    static func grade(_ grade: TugRules.Grade?) -> Color {
        switch grade {
        case .great: return myLine
        case .good: return beat
        case .ok: return highlight
        case .slip, .miss: return opponentLine
        case nil: return .white
        }
    }
}

struct TugPanel: View {
    @Bindable var store: TugStore
    /// 렌더 시험이 판 화면을 고정한다.
    var fixedSnapshot: TugSnapshot? = nil
    /// 스냅샷 전용: 신청할 사람 목록을 ScrollView 대신 클립으로 그린다(ImageRenderer 는 ScrollView 안쪽을 못 그린다). 앱은 언제나 false.
    var clipsListInsteadOfScroll = false

    var body: some View {
        ZStack {
            TugPalette.window.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                header
                if store.match == nil {
                    TugLobbyView(store: store, clipsListInsteadOfScroll: clipsListInsteadOfScroll)
                } else if let fixedSnapshot {
                    TugMatchView(store: store, shot: fixedSnapshot)
                } else {
                    TimelineView(.animation) { _ in
                        TugMatchView(store: store, shot: store.snapshot(at: store.uptime()))
                    }
                }
            }
            .padding(TugWindowLayout.padding)
        }
        .frame(width: TugWindowLayout.contentSize.width, height: TugWindowLayout.contentSize.height)
        .foregroundStyle(Color.white)
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 10) {
            TugAingFigure(color: TugPalette.me, size: 24, lean: 0)
            Text(TugNoticeText.title).font(.system(size: 20, weight: .bold, design: .rounded))
            Text(TugNoticeText.oneOnOne).font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Capsule().fill(Color.white.opacity(0.12)))
            Spacer()
            if let notice = store.notice {
                Text(notice).font(.system(size: 13, weight: .medium)).foregroundStyle(TugPalette.highlight).lineLimit(1)
            }
        }
        .frame(height: 28)
    }
}

// MARK: - 로비

struct TugLobbyView: View {
    @Bindable var store: TugStore
    var clipsListInsteadOfScroll = false

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                card {
                    Text(TugNoticeText.practiceHeading).font(.headline)
                    Text(TugNoticeText.practiceNote).font(.callout).foregroundStyle(.secondary)
                    TugChoiceRow(options: TugBotLevel.allCases, selection: $store.practiceLevel) { TugNoticeText.levelName($0) }
                    Button("연습 시작") { store.startPractice() }
                        .buttonStyle(.borderedProminent)
                        .tint(TugPalette.button)
                }
                card {
                    Text(TugNoticeText.stakeHeading).font(.headline)
                    TugChoiceRow(options: store.stakes, selection: $store.selectedStake) { TugNoticeText.stake($0) }
                    Text("이기면 건 만큼 더 받고, 비기면 돌려받아요").font(.caption).foregroundStyle(.secondary)
                }
                card {
                    Text(TugNoticeText.howTo).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let me = store.lobby?.me, let wins = me.wins {
                    card {
                        Text("내 전적").font(.headline)
                        Text(TugNoticeText.record(wins: wins, losses: me.losses ?? 0, draws: me.draws ?? 0)
                             + (store.ranking?.me?.rank.map { " · \($0)등" } ?? ""))
                            .font(.title3.monospacedDigit())
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(width: 290)

            VStack(alignment: .leading, spacing: 12) {
                if !store.visibleInvites.isEmpty {
                    card {
                        Text(TugNoticeText.incomingHeading).font(.headline)
                        ForEach(store.visibleInvites) { row in
                            HStack(spacing: 8) {
                                TugAingFigure(color: TugPalette.opponent, size: 20, lean: 0)
                                Text(TugNoticeText.displayName(row.from?.displayName)).fontWeight(.semibold).lineLimit(1)
                                Text(TugNoticeText.stake(row.stake)).font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Button(TugNoticeText.accept) { Task { await store.respond(matchID: row.matchId, accept: true) } }
                                    .buttonStyle(.borderedProminent).tint(TugPalette.button)
                                    .disabled(store.isWorking || store.updateRequired)
                                Button(TugNoticeText.decline) { Task { await store.respond(matchID: row.matchId, accept: false) } }
                                    .disabled(store.isWorking)
                            }
                        }
                    }
                }
                if let out = store.outgoing {
                    card {
                        Text(TugNoticeText.outgoingHeading).font(.headline)
                        HStack {
                            Text(TugNoticeText.waitingFor(TugNoticeText.displayName(out.to?.displayName))).lineLimit(1)
                            Text(TugNoticeText.stake(out.stake)).font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Button(TugNoticeText.cancel) { Task { await store.cancelChallenge() } }.disabled(store.isWorking)
                        }
                    }
                }
                card {
                    Text(TugNoticeText.peopleHeading).font(.headline)
                    let people = store.visibleUsers
                    if people.isEmpty {
                        Text(TugNoticeText.noPeople).foregroundStyle(.secondary)
                    }
                    peopleList {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(people) { person in
                                HStack(spacing: 8) {
                                    TugAingFigure(color: TugPalette.opponent, size: 18, lean: 0)
                                    Text(person.name).lineLimit(1)
                                    if let tag = tag(for: person) {
                                        Text(tag).font(.caption2).padding(.horizontal, 5).padding(.vertical, 1)
                                            .background(Capsule().fill(Color.white.opacity(0.1)))
                                    }
                                    Spacer()
                                    Button(TugNoticeText.challenge) { Task { await store.challenge(userID: person.id) } }
                                        .disabled(!person.canBeChallenged || store.outgoing != nil || store.isWorking
                                                  || store.updateRequired
                                                  // 〔GGL〕 내 그룹이 줄다리기를 막았으면 모든 [신청]을 끈다(못 하는 상대는 `canBeChallenged` 가 뺀다).
                                                  || store.gameBlockHook?.localBlock(GameBlockKey.tug) != nil)
                                }
                                // 〔GGL〕 못 하는 사람 줄은 흐리게 0.55(맨 뒤는 스토어 `visibleUsers`).
                                .opacity(person.gameBlocked == true ? MiniGameLockBadge.lockedOpacity : 1)
                            }
                        }
                    }
                }
                if let rows = store.ranking?.rows, !rows.isEmpty {
                    card {
                        HStack {
                            Text(TugNoticeText.rankingHeading).font(.headline)
                            Spacer()
                            Text(TugNoticeText.rankingRule).font(.caption).foregroundStyle(.secondary)
                        }
                        ForEach(rows.prefix(5)) { row in
                            HStack {
                                Text("\(row.rank)").frame(width: 22, alignment: .trailing).monospacedDigit()
                                Text(row.name).fontWeight(row.id.lowercased() == store.myUserID ? .bold : .regular).lineLimit(1)
                                Spacer()
                                Text("\(row.points)점 · \(row.wins)승 \(row.losses)패").monospacedDigit().foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .task { await store.loadRanking() }
    }

    @ViewBuilder
    private func peopleList(@ViewBuilder _ content: () -> some View) -> some View {
        if clipsListInsteadOfScroll {
            content().frame(maxHeight: 150, alignment: .top).clipped()
        } else {
            ScrollView { content() }.frame(maxHeight: 150)
        }
    }

    private func tag(for person: TugUserRow) -> String? {
        if person.gameBlocked == true { return GameBlockText.lobbyUserBlocked }   // 〔GGL〕 안드로이드 판 14 줄다리기 부제
        if !(person.capable ?? false) { return TugNoticeText.outdated }
        if person.inMatch == true { return TugNoticeText.inMatch }
        if person.focusMode == true { return TugNoticeText.focused }
        if person.isWorking == true { return TugNoticeText.working }
        return nil
    }

    @ViewBuilder
    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(TugPalette.card))
    }
}

// MARK: - 판

struct TugMatchView: View {
    @Bindable var store: TugStore
    let shot: TugSnapshot

    var body: some View {
        let match = store.match
        VStack(spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(TugNoticeText.me).font(.system(size: 17, weight: .bold))
                    Text(TugNoticeText.pullCount(shot.myPower)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                Spacer()
                Text(timerText).font(.system(size: 20, weight: .bold).monospacedDigit()).foregroundStyle(TugPalette.beat)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(match?.opponentName ?? TugNoticeText.someone).font(.system(size: 17, weight: .bold)).lineLimit(1)
                    Text(TugNoticeText.pullCount(shot.opponentPower)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            ZStack {
                TugField(position: shot.position)
                if shot.screen == .playing || shot.screen == .countdown {
                    TugBeatCircle(closeness: shot.beatCloseness, grade: shot.lastGrade,
                                  live: shot.screen == .playing && !shot.waitingForResult)
                        .offset(y: -118)
                }
                overlay
            }
            .frame(height: 340)
            HStack(spacing: 12) {
                if shot.screen != .finished {
                    Button(TugNoticeText.resign) { Task { await store.resign() } }
                        .disabled(match?.isFinished != false)
                }
                Spacer()
                if store.connectionTrouble {
                    Text(TugNoticeText.connectionTrouble).font(.caption).foregroundStyle(TugPalette.highlight)
                }
                Spacer()
                Button {
                    store.press()
                } label: {
                    Text("\(TugNoticeText.pull) (\(TugNoticeText.pullHint))")
                        .font(.system(size: 17, weight: .bold))
                        .frame(width: 220, height: 48)
                        .background(RoundedRectangle(cornerRadius: 14).fill(TugPalette.button))
                }
                .buttonStyle(.plain)
                .disabled(shot.screen != .playing)
                .opacity(shot.screen == .playing ? 1 : 0.45)
                Spacer()
                Color.clear.frame(width: 60, height: 1)
            }
        }
    }

    private var timerText: String {
        if shot.screen == .finished { return "0:00" }
        if let left = shot.remainingSeconds { return "0:" + String(format: "%02d", left) }
        return "0:\(TugRules.durationMs / 1000)"
    }

    @ViewBuilder
    private var overlay: some View {
        switch shot.screen {
        case .waiting:
            banner(TugNoticeText.waitingReady, sub: store.match?.otherDevice == true ? TugNoticeText.otherDevice : nil)
        case .countdown:
            let n = Int((shot.countdown ?? 0).rounded(.up))
            Text(n > 0 ? "\(n)" : TugNoticeText.go)
                .font(.system(size: 72, weight: .heavy, design: .rounded))
                .shadow(radius: 8)
                .offset(y: -40)   // 줄 · 리본 위에 겹치지 않게
        case .playing:
            if shot.waitingForResult {
                banner(TugNoticeText.judging, sub: nil)
            }
        case .finished:
            TugResultCard(store: store)
        case .lobby:
            EmptyView()
        }
    }

    private func banner(_ title: String, sub: String?) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 22, weight: .bold))
            if let sub { Text(sub).font(.callout).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 22).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.black.opacity(0.55)))
    }
}

/// 줄 · 리본 · 두 선 · 두 아잉이. 리본은 가운데에서 `position` 칸만큼 **내 쪽(왼쪽)** 으로 간다.
struct TugField: View {
    let position: Int

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let centerX = w / 2
            let unit = (w * 0.32) / CGFloat(TugRules.line)
            let groundY = h * 0.68
            let ropeY = groundY - 34
            let ribbonX = centerX - CGFloat(position) * unit
            let lean = CGFloat(position) / CGFloat(TugRules.line)
            ZStack {
                RoundedRectangle(cornerRadius: 4).fill(TugPalette.ground)
                    .frame(width: w - 8, height: 8).position(x: centerX, y: groundY)
                line(x: centerX - CGFloat(TugRules.line) * unit, color: TugPalette.myLine, label: TugNoticeText.myLine, y: groundY)
                line(x: centerX + CGFloat(TugRules.line) * unit, color: TugPalette.opponentLine, label: TugNoticeText.opponentLine,
                     y: groundY)
                Path { p in
                    p.move(to: CGPoint(x: 76, y: ropeY))
                    p.addQuadCurve(to: CGPoint(x: w - 76, y: ropeY), control: CGPoint(x: centerX, y: ropeY + 10))
                }
                .stroke(TugPalette.rope, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                Path { p in
                    p.move(to: CGPoint(x: centerX, y: ropeY - 30))
                    p.addLine(to: CGPoint(x: centerX, y: groundY))
                }
                .stroke(Color.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                RoundedRectangle(cornerRadius: 3).fill(TugPalette.ribbon)
                    .frame(width: 16, height: 32)
                    .position(x: ribbonX, y: ropeY + 4)
                    .animation(.easeOut(duration: 0.25), value: position)
                TugAingFigure(color: TugPalette.me, size: 76, lean: -0.25 - max(0, lean) * 0.2)
                    .position(x: 44, y: ropeY - 4)
                TugAingFigure(color: TugPalette.opponent, size: 76, lean: 0.25 + max(0, -lean) * 0.2)
                    .position(x: w - 44, y: ropeY - 4)
            }
        }
    }

    private func line(x: CGFloat, color: Color, label: String, y: CGFloat) -> some View {
        ZStack {
            Rectangle().fill(color).frame(width: 6, height: 80).position(x: x, y: y - 30)
            Text(label).font(.caption).foregroundStyle(color).position(x: x, y: y + 18)
        }
    }
}

/// '영차' 원 — 박자 정각에 가까울수록 커지고 밝아진다. 끝난 박자의 이름표를 가운데에 쓴다.
struct TugBeatCircle: View {
    let closeness: Double
    let grade: TugRules.Grade?
    let live: Bool

    var body: some View {
        ZStack {
            Circle().stroke(TugPalette.beat, lineWidth: 4).frame(width: 64, height: 64)
            Circle().fill(TugPalette.beat.opacity(0.2 + 0.5 * closeness))
                .frame(width: 30 + 34 * closeness, height: 30 + 34 * closeness)
            Text(live ? (grade.map(TugNoticeText.gradeText) ?? "영차!") : "영차!")
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(live ? TugPalette.grade(grade) : .white)
        }
        .frame(width: 90, height: 90)
    }
}

/// 아잉이 한 마리(초안 그림 그대로 — 동그란 몸 · 눈 둘 · 볼). `lean` 은 −1…1(왼쪽 · 오른쪽으로 기울기).
struct TugAingFigure: View {
    let color: Color
    let size: CGFloat
    let lean: CGFloat

    var body: some View {
        ZStack {
            Ellipse().fill(color).frame(width: size * 0.9, height: size)
            HStack(spacing: size * 0.18) {
                Circle().fill(TugPalette.window).frame(width: size * 0.13)
                Circle().fill(TugPalette.window).frame(width: size * 0.13)
            }
            .offset(y: -size * 0.12)
            HStack(spacing: size * 0.36) {
                Ellipse().fill(Color(red: 1, green: 0.56, blue: 0.7)).frame(width: size * 0.18, height: size * 0.1)
                Ellipse().fill(Color(red: 1, green: 0.56, blue: 0.7)).frame(width: size * 0.18, height: size * 0.1)
            }
            .offset(y: size * 0.08)
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(Double(lean) * 18))
    }
}

/// 결과 카드(판 화면 위).
struct TugResultCard: View {
    @Bindable var store: TugStore

    var body: some View {
        let match = store.match
        let won: Bool? = match?.outcome == .win ? true : (match?.outcome == .loss ? false : nil)
        VStack(spacing: 10) {
            Text(title(match?.outcome)).font(.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundStyle(match?.outcome == .win ? TugPalette.highlight : .white)
            if let reason = match?.endReason {
                Text(TugNoticeText.reasonText(reason, won: won)).font(.callout).foregroundStyle(.secondary)
            }
            if let delta = match?.rubyDelta, delta != 0 {
                Text(TugNoticeText.rubyDelta(delta)).font(.headline.monospacedDigit())
                    .foregroundStyle(delta > 0 ? TugPalette.myLine : TugPalette.opponentLine)
            }
            HStack(spacing: 10) {
                if match?.isPractice == true {
                    Button(TugNoticeText.againPractice) { store.startPractice() }.buttonStyle(.borderedProminent).tint(TugPalette.button)
                }
                Button(TugNoticeText.backToLobby) { store.backToLobby() }
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 30).padding(.vertical, 20)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.black.opacity(0.62)))
    }

    private func title(_ outcome: TugOutcome?) -> String {
        switch outcome {
        case .win: return TugNoticeText.won
        case .loss: return TugNoticeText.lost
        case .draw, nil: return TugNoticeText.drew
        }
    }
}

/// 고르기 줄(캡슐 단추) — 연습 세기 · 판돈. 시스템 분할 단추 대신 쓴다(그림 뜨기에도 같게 그려진다).
struct TugChoiceRow<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.self) { option in
                let picked = option == selection
                Button { selection = option } label: {
                    Text(label(option))
                        .font(.system(size: 13, weight: picked ? .bold : .medium))
                        .foregroundStyle(picked ? Color.white : Color.white.opacity(0.75))
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(Capsule().fill(picked ? TugPalette.button : Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
