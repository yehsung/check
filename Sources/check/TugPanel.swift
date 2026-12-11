import AppKit
import SwiftUI
import CheckCore

// 아잉 줄다리기 창 안(tug/SPEC.md §3): 로비(연습 · 판돈 · 받은 신청 · 보낸 신청 · 신청할 사람 · 순위 · 전적) · 판(줄 · 리본 · 두 아잉이 ·
// '영차' 원 · 당기기 단추) · 결과. 판 화면은 스토어 `snapshot(at:)` 한 장만 그린다(TimelineView). 문구는 코어 `TugNoticeText` 한 곳.
// 대표 결정 #d_xuZ8pQuBpRUh 의 초안 그림(줄 · 리본 · 내 선 · 상대 선 · 영차 원 · 큰 단추) 그대로. '생존' · 다리 무대 연출 없음.

/// 색 — 두 모드는 색만 다르고 구성은 같다(대표 #r_HxsSbcUerv2o · 디자인 확정 #d_GyLV4nDDYMBE). 맥 창은 늘 어둡게(#d_OXH1glyynva3) — 밝은 값은 폰과 같은 색표로 남겨 둔다.
enum TugPalette {
    static func dyn(_ light: UInt32, _ dark: UInt32, alpha: CGFloat = 1, darkAlpha: CGFloat? = nil) -> Color {
        func ns(_ hex: UInt32, _ a: CGFloat) -> NSColor {
            NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
        }
        return Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? ns(dark, darkAlpha ?? alpha) : ns(light, alpha)
        })
    }

    static let window = dyn(0xEEEAF7, 0x1A1C26)
    static let card = dyn(0xFFFFFF, 0xFFFFFF, alpha: 0.72, darkAlpha: 0.06)
    static let label = dyn(0x241F30, 0xFFFFFF, alpha: 1, darkAlpha: 0.94)
    static let label2 = dyn(0x241F30, 0xFFFFFF, alpha: 0.62, darkAlpha: 0.6)
    static let stroke = dyn(0x241F30, 0xFFFFFF, alpha: 0.10, darkAlpha: 0.10)
    static let sky = dyn(0xF6F3FE, 0x2C2B48)
    static let track = dyn(0xDCD7EA, 0x3A3C49)
    static let ground = dyn(0xC9C2DD, 0x3A3C49)
    static let rope = Color(red: 0.85, green: 0.70, blue: 0.48)
    static let ribbon = Color(red: 0.90, green: 0.22, blue: 0.25)
    static let myLine = dyn(0x5CC79E, 0x6FD4A6)
    static let myZone = dyn(0x8FDDBF, 0x5CC79E)
    static let opponentLine = dyn(0xF07C84, 0xFF8A8A)
    static let opponentZone = dyn(0xF2A6AC, 0xB9676B)
    static let beat = dyn(0xA996F5, 0xB7A6FF)
    /// 이긴 결과 제목 — 밝은 모드는 짙게(흰 카드 위 대비) · 폰 결과 카드와 같은 초록.
    static let won = dyn(0x2FA97A, 0x6BD6A8)
    static let beatFill = dyn(0xE6DEFF, 0x47406E)
    static let dotMissed = dyn(0xC9C2DD, 0x5A5870)
    static let dotUpcoming = dyn(0xE2DDF0, 0x34343F)
    static let button = dyn(0xC6B6FF, 0xC3B2FF)
    static let buttonInk = dyn(0x2A2244, 0x221C38)
    static let woodTop = Color(red: 0.66, green: 0.47, blue: 0.29)
    static let woodBottom = Color(red: 0.49, green: 0.33, blue: 0.20)
    static let me = Color(red: 0.73, green: 0.64, blue: 1.0)
    static let opponent = Color(red: 1.0, green: 0.72, blue: 0.47)
    static let highlight = dyn(0xB7791F, 0xFFD673)
    static let eyes = Color(white: 0.15)

    static func grade(_ grade: TugRules.Grade?) -> Color {
        switch grade {
        case .great: return dyn(0x2FA97A, 0x6BD6A8)
        case .good, .ok: return dyn(0xE07A3E, 0xF0A15E)
        case .slip, .miss: return dyn(0xD9555D, 0xF08088)
        case nil: return label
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
                if store.match == nil {
                    // 〔새 로비 12-11〕 머리 = 이름 + 책(규칙 — 옛 '하는 법' 카드가 여기로). 판 화면 머리는 확인받은 그대로.
                    YutTugLobbyHeader(title: TugNoticeText.title, rulesTitle: YutTugLobbyText.tugRulesTitle,
                                      rules: YutTugLobbyText.tugRules(pull: YutTugLobbyText.tugPullMac), notice: store.notice)
                } else {
                    header
                }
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
        .foregroundStyle(TugPalette.label)
        .onAppear {
            if let url = store.host?.service.projectURL { GamesYutTugArt.shared.refreshIfNeeded(projectURL: url, isDemo: false) }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            TugAingFigure(color: TugPalette.me, size: 24, lean: 0)
            Text(TugNoticeText.title).font(.system(size: 20, weight: .bold, design: .rounded))
            Text(TugNoticeText.oneOnOne).font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Capsule().fill(TugPalette.stroke))
            Spacer()
            if let notice = store.notice {
                Text(notice).font(.system(size: 13, weight: .medium)).foregroundStyle(TugPalette.highlight).lineLimit(1)
            }
        }
        .frame(height: 28)
    }
}

// MARK: - 로비

/// 〔새 로비 12-11 · 대표 결재 #d_SsvLtxgNl7Wz〕 폰과 같은 부품 · 같은 순서를 두 열로: 왼쪽 = 그림 띠(전적 · 내 루비) · 받은 신청 · 보낸 신청 · 연습(난이도 셋)
/// / 오른쪽 = 상대 고르기 · 줄다리기 순위. 판돈은 [신청]을 누른 뒤 고른다(옛 로비의 판돈 줄은 없앴다 — 폰과 같은 흐름).
struct TugLobbyView: View {
    @Bindable var store: TugStore
    var clipsListInsteadOfScroll = false
    @State private var stakeTarget: TugUserRow?

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            YutTugColumn(clips: clipsListInsteadOfScroll) {
                YutTugLobbyBand(art: .hubTug, backdrop: 0x224D49, record: record, ruby: store.lobby?.me?.rubyBalance)
                if store.updateRequired {
                    Text(TugNoticeText.updateRequired).font(.system(size: 12.5, weight: .medium)).foregroundStyle(TugPalette.highlight)
                }
                let invites = store.visibleInvites
                if !invites.isEmpty {
                    YutTugSectionHead(TugNoticeText.incomingHeading, note: nil).padding(.top, 4)
                    YutTugCard {
                        ForEach(Array(invites.enumerated()), id: \.element.id) { index, row in
                            let name = TugNoticeText.displayName(row.from?.displayName)
                            YutTugPersonRow(name: name, userID: row.from?.id, avatarURL: photo(row.from?.id), character: row.from?.character,
                                            line: stakeLine(row.stake, tail: row.stake > 0 ? YutTugLobbyText.tugWinLine(stake: row.stake) : nil,
                                                            expiresAtMs: row.expiresAtMs), stake: row.stake) {
                                HStack(spacing: 6) {
                                    YutTugPill(title: TugNoticeText.decline, kind: .gray, enabled: !store.isWorking) {
                                        Task { await store.respond(matchID: row.matchId, accept: false) }
                                    }
                                    YutTugPill(title: TugNoticeText.accept, kind: .primary, enabled: !store.isWorking && !store.updateRequired) {
                                        Task { await store.respond(matchID: row.matchId, accept: true) }
                                    }
                                }
                            }
                            if index < invites.count - 1 { YutTugRowDivider() }
                        }
                    }
                }
                if let out = store.outgoing {
                    YutTugSectionHead(TugNoticeText.outgoingHeading, note: nil).padding(.top, 4)
                    YutTugCard {
                        YutTugPersonRow(name: TugNoticeText.displayName(out.to?.displayName), userID: out.to?.id, avatarURL: photo(out.to?.id),
                                        character: out.to?.character,
                                        line: stakeLine(out.stake, tail: YutTugLobbyText.tugWaitingAnswer, expiresAtMs: out.expiresAtMs), stake: out.stake) {
                            YutTugPill(title: TugNoticeText.cancel, kind: .gray, enabled: !store.isWorking) { Task { await store.cancelChallenge() } }
                        }
                    }
                }
                YutTugSectionHead(YutTugLobbyText.practiceHeading, note: nil).padding(.top, 4)
                YutTugCard { practice }
            }
            .frame(width: 350)

            YutTugColumn(clips: clipsListInsteadOfScroll) {
                let people = store.visibleUsers
                YutTugSectionHead(YutTugLobbyText.tugPeopleHeading, note: people.isEmpty ? nil : YutTugLobbyText.peopleCount(people.count))
                YutTugCard {
                    if people.isEmpty {
                        Text(store.lobby == nil ? "상대 목록을 불러오고 있어요" : TugNoticeText.noPeople)
                            .font(.system(size: 12.5)).foregroundStyle(YutTugLobbyColors.label2).padding(14)
                    }
                    ForEach(Array(people.enumerated()), id: \.element.id) { index, person in
                        let enabled = person.canBeChallenged && store.outgoing == nil && !store.isWorking && !store.updateRequired
                            // 〔GGL〕 내 그룹이 줄다리기를 막았으면 모든 [신청]을 끈다(못 하는 상대는 `canBeChallenged` 가 뺀다).
                            && store.gameBlockHook?.localBlock(GameBlockKey.tug) == nil
                        YutTugPersonRow(name: person.name, userID: person.id, avatarURL: person.avatarUrl.flatMap(URL.init(string:)),
                                        character: person.character, line: YutTugLobbyText.tugUserStatus(person),
                                        working: person.isWorking == true && person.canBeChallenged,
                                        // 〔GGL〕 못 하는 사람 줄은 흐리게 0.55(맨 뒤는 스토어 `visibleUsers`).
                                        dimmed: person.gameBlocked == true) {
                            YutTugPill(title: TugNoticeText.challenge, kind: .tinted, enabled: enabled) { stakeTarget = person }
                                .popover(isPresented: Binding(get: { stakeTarget?.id == person.id }, set: { if !$0 { stakeTarget = nil } }),
                                         arrowEdge: .leading) { TugStakePopover(store: store, target: person) { stakeTarget = nil } }
                        }
                        if index < people.count - 1 { YutTugRowDivider() }
                    }
                }
                YutTugSectionHead(YutTugLobbyText.tugRankingHeading, note: YutTugLobbyText.tugRankingRule).padding(.top, 4)
                YutTugCard {
                    if let rows = store.ranking?.rows, !rows.isEmpty {
                        let shown = Array(rows.prefix(10))
                        ForEach(Array(shown.enumerated()), id: \.element.id) { index, row in
                            YutTugRankRow(rank: row.rank, name: row.name, userID: row.id, avatarURL: row.avatarUrl.flatMap(URL.init(string:)),
                                          character: row.character, isMe: row.id.lowercased() == store.myUserID,
                                          detail: TugNoticeText.record(wins: row.wins, losses: row.losses, draws: row.draws),
                                          value: row.points > 0 ? "+\(row.points)" : (row.points < 0 ? "−\(-row.points)" : "0"))
                            if index < shown.count - 1 { YutTugRowDivider(inset: 14 + 22 + 12 + 36 + 12) }
                        }
                    } else {
                        Text(store.ranking == nil ? YutTugLobbyText.rankLoading : YutTugLobbyText.rankEmpty)
                            .font(.system(size: 12.5)).foregroundStyle(YutTugLobbyColors.label2).padding(14)
                    }
                }
            }
        }
        .task { await store.loadRanking() }
    }

    /// 신청 줄 얼굴 사진 — 신청 행에는 사진 주소가 없어 로비 사람 목록에서 찾는다(없으면 캐릭터 · 첫 글자).
    private func photo(_ userID: String?) -> URL? {
        guard let userID = userID?.lowercased() else { return nil }
        return store.lobby?.users?.first { $0.id.lowercased() == userID }?.avatarUrl.flatMap(URL.init(string:))
    }

    private var record: String? {
        guard let me = store.lobby?.me, let wins = me.wins else { return nil }
        return TugNoticeText.record(wins: wins, losses: me.losses ?? 0, draws: me.draws ?? 0)
    }

    /// 판돈 뒤 글 '이기면 +5 · 42초'(판돈 숫자 · 루비 그림은 줄이 앞에 붙인다 — 폰과 같은 꼴) · 판돈 없으면 '판돈 없이 · …'.
    /// 남은 초는 서버 시각 추정으로(줄이 다시 그려질 때마다).
    private func stakeLine(_ stake: Int, tail: String?, expiresAtMs: Double?) -> String {
        var parts = stake > 0 ? [] : [TugNoticeText.stake(stake)]
        if let tail { parts.append(tail) }
        if let expiresAtMs { parts.append("\(max(0, Int(((expiresAtMs - store.estimatedServerNowMs) / 1000).rounded(.up))))초") }
        return parts.joined(separator: " · ")
    }

    private var practice: some View {
        let lock = store.gameBlockHook?.localBlock(GameBlockKey.tug)
        return VStack(alignment: .leading, spacing: 12) {
            YutTugPracticeLine(title: YutTugLobbyText.tugPracticeTitle, line: YutTugLobbyText.tugPracticeLine, lock: lock)
            YutTugLevelPicker(options: TugBotLevel.allCases, selection: $store.practiceLevel,
                              name: { TugNoticeText.levelName($0) }, hint: { YutTugLobbyText.tugLevelHint($0) })
            YutTugPill(title: YutTugLobbyText.tugPracticeStart, kind: .gray, enabled: lock == nil, wide: true, height: 40) { store.startPractice() }
        }
        .padding(14)
    }
}

/// [신청] 뒤 판돈 고르기(폰 판돈 시트와 같은 흐름 — 서버가 준 판돈 · 그룹 모드면 '판돈 없이' 포함) → [N루비 걸고 신청하기].
struct TugStakePopover: View {
    @Bindable var store: TugStore
    let target: TugUserRow
    let onDone: () -> Void
    @State private var selected: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(TugNoticeText.displayName(target.displayName))님에게 신청").font(.system(size: 15, weight: .bold))
            Text("판돈을 고르세요").font(.system(size: 12.5)).foregroundStyle(YutTugLobbyColors.label2)
            HStack(spacing: 8) {
                ForEach(store.stakes, id: \.self) { stake in
                    let picked = selected == stake
                    Button { selected = stake } label: {
                        Text(TugNoticeText.stake(stake)).font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(picked ? YutTugLobbyColors.accent : YutTugLobbyColors.label)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(RoundedRectangle(cornerRadius: 12).fill(picked ? YutTugLobbyColors.tint : YutTugLobbyColors.fill))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(picked ? YutTugLobbyColors.accent : .clear, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("이기면 건 만큼 더 받고, 비기면 돌려받아요").font(.system(size: 11.5)).foregroundStyle(YutTugLobbyColors.label2)
            YutTugPill(title: selected.map { $0 <= 0 ? "판돈 없이 신청하기" : "\($0)루비 걸고 신청하기" } ?? "판돈을 고르세요",
                       kind: .primary, enabled: selected != nil && !store.isWorking, wide: true, height: 38) {
                guard let stake = selected else { return }
                store.selectedStake = stake
                onDone()
                Task { await store.challenge(userID: target.id) }
            }
        }
        .padding(16)
        .frame(width: 300)
    }
}

// MARK: - 판(새 디자인 12-11 — 대표 확정 #d_GyLV4nDDYMBE ⑦ ⑧ · 세 판 두 판 #d_kH9fVK4xqz7l)
// 위에서부터: 점수 줄(나 ●○ · 세 판 중 n판 · 남은 시간 · 상대 ○○) → 위 막대(빨간 점 = 리본 자리) → 판(하늘 · '영차' 원 · 머리 위 힘 글 ·
// 끝에서 끝까지 밧줄 · 양 끝 아잉이 · 원목 마루 세 선) → 박자 점 줄 → [기권] · 큰 [당기기 (스페이스)]. 판 사이 쉼 = 판 위 '1 : 0' + 3초 세기.
// 배치 계산 · 그림은 폰과 같은 한 벌(CheckCore `GamesTugLayout` · `GamesYutTugArt`). 그림이 없으면 벡터.

struct TugMatchView: View {
    @Bindable var store: TugStore
    let shot: TugSnapshot

    var body: some View {
        let match = store.match
        let art = GamesYutTugArt.shared.sprites()
        VStack(spacing: 10) {
            TugScoreRow(shot: shot, opponentName: match?.opponentName ?? TugNoticeText.someone)
            TugTopBar(position: shot.position)
            ZStack {
                TugField(shot: shot, art: art)
                overlay
            }
            .frame(height: 262)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(TugPalette.stroke))
            if shot.screen != .finished {
                TugBeatDotsRow(grades: shot.beatGrades)
            }
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                if shot.screen != .finished {
                    Button { Task { await store.resign() } } label: {
                        Text(TugNoticeText.resign)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(TugPalette.label2)
                            .padding(.horizontal, 16).padding(.vertical, 7)
                            .overlay(Capsule().strokeBorder(TugPalette.stroke, lineWidth: 1.2))
                    }
                    .buttonStyle(.plain)
                    .disabled(match?.isFinished != false)
                } else {
                    Color.clear.frame(width: 60, height: 1)
                }
                Spacer()
                if shot.screen != .finished {
                    Button {
                        store.press()
                    } label: {
                        Text("\(TugNoticeText.pull) (\(TugNoticeText.pullHint))")
                            .font(.system(size: 17, weight: .heavy))
                            .foregroundStyle(TugPalette.buttonInk)
                            .frame(width: 320, height: 50)
                            .background(Capsule().fill(TugPalette.button))
                            .shadow(color: TugPalette.button.opacity(0.4), radius: 10, y: 4)
                    }
                    .buttonStyle(.plain)
                    .disabled(shot.screen != .playing)
                    .opacity(shot.screen == .playing && !shot.waitingForResult ? 1 : 0.5)
                }
                Spacer()
                if store.connectionTrouble {
                    Text(TugNoticeText.connectionTrouble).font(.caption).foregroundStyle(TugPalette.highlight)
                } else {
                    Color.clear.frame(width: 60, height: 1)
                }
            }
            .frame(height: 50)
        }
    }

    @ViewBuilder
    private var overlay: some View {
        switch shot.screen {
        case .waiting:
            banner(TugNoticeText.waitingReady, sub: store.match?.otherDevice == true ? TugNoticeText.otherDevice : nil)
        case .countdown:
            TugCountdownBadge(shot: shot)
        case .playing:
            if shot.waitingForResult { banner(TugNoticeText.judging, sub: nil) }
        case .finished:
            TugResultCard(store: store)
        case .lobby:
            EmptyView()
        }
    }

    private func banner(_ title: String, sub: String?) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
            if let sub { Text(sub).font(.callout).foregroundStyle(.white.opacity(0.75)) }
        }
        .padding(.horizontal, 22).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.black.opacity(0.55)))
        .offset(y: -50)
    }
}

/// 나 ●○ │ 세 판 중 n판 · 0:12 │ 상대 ○○ (점 = 이긴 판).
struct TugScoreRow: View {
    let shot: TugSnapshot
    let opponentName: String

    var body: some View {
        HStack(alignment: .center) {
            side(name: TugNoticeText.me, wins: shot.myRoundWins, leading: true)
            Spacer()
            VStack(spacing: 1) {
                Text(TugNoticeText.roundOf(shot.roundNo, rounds: shot.rounds))
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(TugPalette.label2)
                Text(timerText).font(.system(size: 26, weight: .bold).monospacedDigit())
            }
            Spacer()
            side(name: opponentName, wins: shot.opponentRoundWins, leading: false)
        }
    }

    private var timerText: String {
        if shot.screen == .finished { return "0:00" }
        if let left = shot.remainingSeconds { return "0:" + String(format: "%02d", max(0, left)) }
        return "0:\(TugRules.durationMs / 1000)"
    }

    private func side(name: String, wins: Int, leading: Bool) -> some View {
        VStack(alignment: leading ? .leading : .trailing, spacing: 5) {
            Text(name).font(.system(size: 15, weight: .bold)).lineLimit(1)
            if shot.rounds > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<(shot.rounds / 2 + 1), id: \.self) { i in
                        Circle().strokeBorder(TugPalette.beat, lineWidth: 1.5)
                            .background(Circle().fill(i < wins ? TugPalette.beat : .clear))
                            .frame(width: 11, height: 11)
                    }
                }
            }
        }
        .frame(width: 180, alignment: leading ? .leading : .trailing)
    }
}

/// 위 막대 — 양 끝 띠(내 선 너머 초록 · 상대 선 너머 빨강) · 가운데 눈금 · 빨간 점(리본 자리) · 아래 한 줄.
struct TugTopBar: View {
    let position: Int

    var body: some View {
        VStack(spacing: 5) {
            GeometryReader { geo in
                let bar = GamesTugBarLayout(width: geo.size.width)
                ZStack(alignment: .leading) {
                    Capsule().fill(TugPalette.track).frame(height: 6)
                    Capsule().fill(TugPalette.myZone).frame(width: bar.zoneWidth, height: 6)
                    Capsule().fill(TugPalette.opponentZone).frame(width: bar.zoneWidth, height: 6).offset(x: geo.size.width - bar.zoneWidth)
                    Rectangle().fill(TugPalette.label2).frame(width: 1.5, height: 14).offset(x: geo.size.width / 2 - 0.75)
                    Circle().fill(TugPalette.ribbon)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 2.5))
                        .frame(width: 18, height: 18)
                        .offset(x: bar.dotX(position) - 9)
                        .animation(.easeOut(duration: 0.25), value: position)
                }
                .frame(height: 18)
            }
            .frame(height: 18)
            Text(TugNoticeText.ribbonHint).font(.system(size: 11)).foregroundStyle(TugPalette.label2)
        }
    }
}

/// 박자 점 12개 + '박자 맞춤 n/k'.
struct TugBeatDotsRow: View {
    let grades: [TugRules.Grade]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(GamesTugBeatDots.dots(grades).enumerated()), id: \.offset) { _, dot in
                Circle()
                    .fill(dot == .hit ? TugPalette.beat : (dot == .missed ? TugPalette.dotMissed : TugPalette.dotUpcoming))
                    .frame(width: 11, height: 11)
            }
            Spacer()
            Text(TugNoticeText.beatsHit(GamesTugBeatDots.hitCount(grades), of: grades.count))
                .font(.system(size: 12).monospacedDigit()).foregroundStyle(TugPalette.label2)
        }
    }
}

/// 하늘 · '영차' 원 · 머리 위 힘 글 · 밧줄 · 리본 · 양 끝 아잉이 · 원목 마루 세 선(폰과 같은 배치 — 맥은 아잉이가 더 크다).
struct TugField: View {
    let shot: TugSnapshot
    let art: GamesYutTugSprites

    var body: some View {
        GeometryReader { geo in
            let layout = GamesTugLayout(width: geo.size.width, height: geo.size.height, figureRatio: 0.44)
            let position = shot.position
            ZStack(alignment: .topLeading) {
                TugPalette.sky
                floor(layout)
                if shot.screen == .playing || (shot.screen == .countdown && !shot.isRoundBreak) {
                    TugBeatCircle(closeness: shot.beatCloseness, grade: shot.lastGrade, live: shot.screen == .playing && !shot.waitingForResult)
                        .position(x: layout.centerX, y: layout.height * 0.17)
                }
                if shot.screen == .playing {
                    Group {
                        powerLabel(shot.myLastLabel, grade: shot.lastGrade)
                            .position(x: max(40, layout.myFigureX(position)), y: max(16, layout.labelY))
                        powerLabel(shot.opponentLastLabel, grade: shot.opponentLastGrade)
                            .position(x: min(layout.width - 40, layout.opponentFigureX(position)), y: max(16, layout.labelY))
                    }
                    .animation(.easeOut(duration: 0.25), value: position)
                }
                Group {
                    rope(layout, position: position)
                    ribbon(layout, position: position)
                    figure(art[.tugMe], color: TugPalette.me, size: layout.figure, lean: -1)
                        .position(x: layout.myFigureX(position), y: layout.ropeY - layout.figure * 0.05)
                    figure(art[.tugBot], color: TugPalette.opponent, size: layout.figure, lean: 1)
                        .position(x: layout.opponentFigureX(position), y: layout.ropeY - layout.figure * 0.05)
                }
                .animation(.easeOut(duration: 0.25), value: position)
            }
        }
    }

    private func floor(_ layout: GamesTugLayout) -> some View {
        let height = layout.height - layout.floorTop
        return ZStack(alignment: .top) {
            if let wood = art[.tugFloor] {
                wood.image.resizable().aspectRatio(contentMode: .fill).frame(width: layout.width, height: height).clipped()
            } else {
                LinearGradient(colors: [TugPalette.woodTop, TugPalette.woodBottom], startPoint: .top, endPoint: .bottom)
            }
            line(x: layout.myLineX, color: TugPalette.myZone, label: TugNoticeText.myLine, height: height)
            line(x: layout.centerX, color: .white.opacity(0.85), label: TugNoticeText.center, height: height)
            line(x: layout.opponentLineX, color: TugPalette.opponentLine, label: TugNoticeText.opponentLine, height: height)
        }
        .frame(width: layout.width, height: height)
        .offset(y: layout.floorTop)
    }

    private func line(x: CGFloat, color: Color, label: String, height: CGFloat) -> some View {
        VStack(spacing: 4) {
            Rectangle().fill(color).frame(width: 3, height: height * 0.62)
            Text(label).font(.system(size: 11, weight: .bold)).foregroundStyle(.white).shadow(color: .black.opacity(0.5), radius: 1.5, y: 1)
        }
        .padding(.top, height * 0.08)
        .position(x: x, y: height * 0.5)
    }

    private func rope(_ layout: GamesTugLayout, position: Int) -> some View {
        let width = layout.width + CGFloat(TugRules.line) * layout.unit * 2
        return Group {
            if let rope = art[.tugRope] {
                rope.image.resizable(resizingMode: .tile).frame(width: width, height: 13)
            } else {
                Capsule().fill(TugPalette.rope).frame(width: width, height: 9)
            }
        }
        .position(x: layout.centerX - layout.shift(position), y: layout.ropeY)
    }

    private func ribbon(_ layout: GamesTugLayout, position: Int) -> some View {
        Group {
            if let ribbon = art[.tugRibbon] {
                ribbon.image.resizable().aspectRatio(contentMode: .fit).frame(width: 40, height: 40)
            } else {
                RoundedRectangle(cornerRadius: 3).fill(TugPalette.ribbon).frame(width: 16, height: 30)
            }
        }
        .position(x: layout.ribbonX(position), y: layout.ropeY + 12)
    }

    @ViewBuilder
    private func figure(_ sprite: GamesYutTugSprite?, color: Color, size: CGFloat, lean: CGFloat) -> some View {
        if let sprite {
            sprite.image.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
        } else {
            TugAingFigure(color: color, size: size * 0.8, lean: lean * 0.3)
        }
    }

    @ViewBuilder
    private func powerLabel(_ text: String?, grade: TugRules.Grade?) -> some View {
        if let text {
            Text(text).font(.system(size: 15, weight: .heavy)).foregroundStyle(TugPalette.grade(grade))
                .shadow(color: .black.opacity(0.2), radius: 1, y: 1)
        }
    }
}

/// 카운트다운 · 판 사이 쉼(1 : 0 · 이번 판 결과 · n판째 · 남은 초).
struct TugCountdownBadge: View {
    let shot: TugSnapshot

    var body: some View {
        let n = Int((shot.countdown ?? 0).rounded(.up))
        VStack(spacing: 5) {
            if shot.isRoundBreak {
                Text(TugNoticeText.roundScore(my: shot.myRoundWins, opponent: shot.opponentRoundWins))
                    .font(.system(size: 40, weight: .heavy).monospacedDigit())
                Text(TugNoticeText.roundBreakLine(shot.lastRoundOutcome)).font(.system(size: 15, weight: .semibold))
                Text(TugNoticeText.roundLabel(shot.roundNo) + " · \(min(n, TugRules.countdownMs / 1000))")
                    .font(.system(size: 12).monospacedDigit())
                    .opacity(n <= TugRules.countdownMs / 1000 ? 1 : 0)
            } else {
                Text(n > 0 ? "\(n)" : TugNoticeText.go).font(.system(size: 56, weight: .heavy, design: .rounded))
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 26).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.black.opacity(0.55)))
        .offset(y: -50)
    }
}

/// '영차' 원 — 박자 정각에 가까울수록 차오른다. 끝난 박자의 이름표를 가운데에 쓴다.
struct TugBeatCircle: View {
    let closeness: Double
    let grade: TugRules.Grade?
    let live: Bool

    var body: some View {
        ZStack {
            Circle().fill(TugPalette.beatFill.opacity(0.55 + 0.45 * closeness))
            Circle().strokeBorder(TugPalette.beat, lineWidth: 2.5)
            Text(live ? (grade.map(TugNoticeText.gradeText) ?? "영차!") : "영차!")
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(live ? TugPalette.grade(grade) : TugPalette.label)
        }
        .frame(width: 62 + 8 * closeness, height: 62 + 8 * closeness)
    }
}

/// 아잉이 한 마리(그림이 없을 때 — 동그란 몸 · 눈 둘 · 볼). `lean` 은 −1…1(왼쪽 · 오른쪽으로 기울기).
struct TugAingFigure: View {
    let color: Color
    let size: CGFloat
    let lean: CGFloat

    var body: some View {
        ZStack {
            Ellipse().fill(color).frame(width: size * 0.9, height: size)
            HStack(spacing: size * 0.18) {
                Circle().fill(TugPalette.eyes).frame(width: size * 0.13)
                Circle().fill(TugPalette.eyes).frame(width: size * 0.13)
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

/// 결과 카드(판 화면 위) — 제목 · 까닭 · 세 판 점수 · 루비 · 단추.
struct TugResultCard: View {
    @Bindable var store: TugStore

    var body: some View {
        let match = store.match
        let won: Bool? = match?.outcome == .win ? true : (match?.outcome == .loss ? false : nil)
        VStack(spacing: 8) {
            Text(title(match?.outcome)).font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(match?.outcome == .win ? TugPalette.won : TugPalette.label)
            if let reason = match?.endReason {
                Text(TugNoticeText.reasonText(reason, won: won)).font(.callout).foregroundStyle(TugPalette.label2)
            }
            if let match, match.rounds > 1 {
                Text(TugNoticeText.roundScore(my: match.myRoundWins, opponent: match.opponentRoundWins))
                    .font(.system(size: 20, weight: .bold).monospacedDigit())
            }
            if let delta = match?.rubyDelta, delta != 0 {
                Text(TugNoticeText.rubyDelta(delta)).font(.headline.monospacedDigit())
                    .foregroundStyle(delta > 0 ? TugPalette.myLine : TugPalette.opponentLine)
            }
            HStack(spacing: 10) {
                Button(TugNoticeText.backToLobby) { store.backToLobby() }
                if match?.isPractice == true {
                    Button(TugNoticeText.againPractice) { store.startPractice() }.buttonStyle(.borderedProminent).tint(TugPalette.beat)
                }
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 34).padding(.vertical, 18)
        .background(RoundedRectangle(cornerRadius: 18).fill(TugPalette.window.opacity(0.94)))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(TugPalette.stroke))
        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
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
                        .foregroundStyle(picked ? TugPalette.buttonInk : TugPalette.label2)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(Capsule().fill(picked ? TugPalette.button : TugPalette.stroke))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
