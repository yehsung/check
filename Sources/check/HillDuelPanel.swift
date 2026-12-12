import AppKit
import SwiftUI
import CheckCore

// 언덕 드라이브 1:1 창 안(계약 §6 · 설계서 §9 · 시안 mock/duel.png). 두 단계다(`.duelWindowStage` — 판이 서면 창이 판 크기로 바뀐다):
//   · **대기창**(맥 0.4.7 한 모양 · 대표 결재 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로") — 820×600 · 머리 52 ·
//     두 칸. 틀 · 부품은 공용 `DuelLobbyKit.swift` · `DuelLobbySheets.swift` · `DuelLobbyRooms.swift` 의 것이고, 시안
//     `.claude/mac-lobby-audit-1211/mock/shots/m-hill.png` · 인계 `HANDOFF-0407-lobby.md` §3 · §10 의 칸을 세운다:
//       왼쪽 칸(나) = 그림 띠('4승 2패 1무 · 3등' · 내 루비) → 받은 신청(있을 때만) → 보낸 신청(있을 때만). 연습은 이 창에 없다.
//       오른쪽 칸(상대) = 기다리는 방(문이 열렸을 때만) → 상대 고르기 [신청]. 관전 · 순위는 이 게임에 없다(칸째 뺀다).
//     판돈은 [신청] 뒤 머리 아래로 내려오는 시트(옛 로비 안 판돈 칩), '이기는 법' · 키 안내 · 머리 한 줄 규칙은 머리 책 단추 → 규칙 시트,
//     머리 오른쪽 안내 글은 창 아래 알림 하나(§4 · §5). 대기창 색은 공용 토큰(`DuelLobbyTheme`)뿐 — `HillDuelPalette` 단추 파랑은 걷었다.
//   · **판**(지금 화면 · 지금 크기 660×504 그대로): 위 진행 막대 두 점 · 판 그림에 내 차 + 상대 유령 · 오른쪽 상대 카드 · 넘어진 횟수 ·
//     조작 · 기권 · 결과 카드.
// 판 화면은 스토어 `snapshot(at:)` 한 장 + 엔진(`store.game`) + 유령(`store.ghost`)만 그린다(TimelineView). 문구는 코어 `HillDuelNoticeText`
// (대기창에만 있는 글은 맥 `HillDuelPanelText`).
// 얼굴 규칙(12-06): 목록 · 로비는 **사진**(공용 `DuelLobbyFace` — 안에서 CheckAvatarView), 판 무대(진행 막대 점 · 상대 카드 · 유령)는 **캐릭터**.
// 판 화면은 반복 애니메이션 · 흐림 · 레이어 그리기 없음(MiniGameHill 머리말과 같은 규약) — 흐리게는 불투명도로만.

/// 판 화면 색(계약 §7). 대기창 · 시트 · 단추는 이 팔레트를 쓰지 않는다(공용 `DuelLobbyTheme` — 인계 §7 게임별 단추 색 걷기).
enum HillDuelPalette {
    static let window = Color(red: 0.118, green: 0.125, blue: 0.161)
    static let card = Color.white.opacity(0.045)
    static let cardLine = Color.white.opacity(0.10)
    /// 내 차 · 내 막대(계약 §7 `#BAA3FF`) — 막대는 시안처럼 파랑 쪽(#54ABFF)으로 내 점만 구분한다.
    static let me = HillRGB(hex: 0xBAA3FF).color
    static let myBar = HillRGB(hex: 0x54ABFF).color
    /// 상대 유령(계약 §7 `#FFC978`, 불투명도 0.38).
    static let ghost = HillRGB(hex: 0xFFC978)
    static let ghostOpacity: Double = 0.38
    static let ghostStaleOpacity: Double = 0.2
    static let running = HillRGB(hex: 0x5EE0A0).color
    static let warning = HillRGB(hex: 0xFF7375).color
    static let secondary = Color.white.opacity(0.62)
    static let chip = Color.white.opacity(0.08)
}

/// 맥 창 안에만 있는 글 — 아이폰 `GamesHillDuelText` 의 같은 자리 글을 글자 그대로 옮겼다(코어는 그대로).
enum HillDuelPanelText {
    /// 로비를 아직 한 번도 못 받은 동안 '상대 고르기' 칸(아이폰 `loadingUsers`).
    static let loadingUsers = "상대 목록을 불러오고 있어요"
    /// [기권] 확인 카드 제목(아이폰 `resignWarning`) — 판돈 없는 판은 '기권하면 이 판은 져요'.
    static func resignWarning(stake: Int?) -> String {
        guard let stake, stake > 0 else { return "기권하면 이 판은 져요" }
        return "기권하면 이 판은 지고 판돈 \(stake)루비를 잃어요"
    }
    static let confirmResign = "기권하기"
    static let keepPlaying = "계속하기"

    // MARK: 대기창(0.4.7)

    /// 판돈 시트 도움 줄 — 옛 로비 판돈 칸 아래 글 그대로(인계 §5-1 '언덕 · 줄다리기').
    static let stakeHelp = "이기면 건 만큼 더 받고, 비기면 돌려받아요"
    /// 판돈 시트 확인 단추 — [신청] 게임의 같은 꼴('5 걸고 신청하기' · '판돈 없이 신청하기' — 1:1 테트리스 · 길건너와 같은 글, 인계 §5-1).
    static func challengeWithStake(_ stake: Int) -> String {
        stake <= 0 ? "\(HillDuelNoticeText.noStake) 신청하기" : "\(stake) 걸고 신청하기"
    }
    /// 보낸 신청 줄 가운데 글(인계 §4 ③ '💎10 · 답을 기다려요 · 31초').
    static let outgoingWaiting = "답을 기다려요"

    /// 신청 만료까지 남은 초(서버 보정 시계 기준 · 올림 · 0 아래로 안 내려간다 — 옛 카드 '42초 남음'과 같은 셈).
    static func secondsLeft(expiresAtMs: Double, serverNowMs: Double) -> Int {
        max(0, Int(((expiresAtMs - serverNowMs) / 1000).rounded(.up)))
    }

    /// 줄 둘째 글의 판돈 마디 — 루비 그림 옆 숫자('5'), 판돈 없으면 '판돈 없이'.
    private static func stakeMark(_ stake: Int) -> String { stake > 0 ? "\(stake)" : HillDuelNoticeText.noStake }

    /// 받은 신청 줄 둘째 글(인계 §4 ② · §9) — '3 · 이기면 +3 · 50초', 판돈 없으면 '판돈 없이 · 50초'. 만료 시각을 모르면 판돈 마디만.
    static func incomingLine(stake: Int, secondsLeft: Int?) -> String {
        var parts = [stakeMark(stake)]
        if stake > 0 { parts.append("이기면 +\(stake)") }
        if let secondsLeft { parts.append(DuelLobbyText.remaining(seconds: secondsLeft)) }
        return parts.joined(separator: " · ")
    }

    /// 보낸 신청 줄 둘째 글(인계 §4 ③ · §9) — '5 · 답을 기다려요 · 38초', 판돈 없으면 '판돈 없이 · 답을 기다려요 · 38초'.
    static func outgoingLine(stake: Int, secondsLeft: Int?) -> String {
        var parts = [stakeMark(stake), outgoingWaiting]
        if let secondsLeft { parts.append(DuelLobbyText.remaining(seconds: secondsLeft)) }
        return parts.joined(separator: " · ")
    }

    /// 그림 띠 왼쪽 아래 '내 전적' 딱지 — 옛 '내 전적' 카드 글 그대로('4승 2패 1무' + 순위를 알면 ' · 3등'). 전적이 아직 없으면 nil(딱지 없음).
    static func bandRecord(me: HillDuelLobbyMe?, rank: Int?) -> String? {
        guard let me, let wins = me.wins else { return nil }
        return HillDuelNoticeText.record(wins: wins, losses: me.losses ?? 0, draws: me.draws ?? 0) + (rank.map { " · \($0)등" } ?? "")
    }

    /// 규칙 시트 키 줄 — 옛 '이기는 법' 칸의 조작 한 줄(`HillDuelNoticeText.controlsLine` '→ · D 가속 · ← · A 브레이크')을 키 · 뜻 두 줄로.
    static let controlKeys: [HillDuelControlKey] = [
        HillDuelControlKey(keys: "→ · D", meaning: "가속"),
        HillDuelControlKey(keys: "← · A", meaning: "브레이크"),
    ]

    /// 같은 그룹 막힘 거절 글인가(알림을 경고로 — 인계 §6). 그룹 이름 붙은 글 · 이름 없는 글 모두 같은 꼬리다.
    static func isGameBlockedNotice(_ text: String) -> Bool {
        text == GameBlockText.blockedFallback || text.hasSuffix("사람끼리는 할 수 없는 게임이에요")
    }
}

/// 규칙 시트 키 줄 하나('→ · D' · '가속').
struct HillDuelControlKey: Hashable {
    let keys: String
    let meaning: String
}

struct HillDuelPanel: View {
    @Bindable var store: HillDuelStore
    /// 렌더 시험이 판 화면을 고정한다(시각 하나 — 엔진 · 유령 · 한 장을 그 시각으로 읽는다).
    var fixedNow: TimeInterval? = nil
    /// 스냅샷 전용: 칸 · 시트를 ScrollView 대신 잘라 그린다(ImageRenderer 는 ScrollView 안쪽을 못 그린다). 앱은 언제나 false.
    /// 대기창에서는 창 단계를 창에 알리지 않고(창이 없다) 렌더 그림에 신호등 세 점을 그린다.
    var clipsListInsteadOfScroll = false
    /// 스냅샷 전용: 판돈 시트를 이 상대에게 띄운 채로 그린다. 앱은 nil.
    var previewStakeTarget: HillDuelUserRow? = nil
    /// 스냅샷 전용: 규칙 시트를 띄운 채로 그린다. 앱은 false.
    var previewRules = false

    /// [신청]을 누른 상대 — 판돈 시트가 이 값으로 열린다. nil 이면 닫혀 있다.
    @State private var stakeTarget: HillDuelUserRow?
    /// 머리 책 단추 → 규칙 시트.
    @State private var rulesVisible = false
    /// 기다리는 방 '+ 방 만들기' 시트.
    @State private var creatingRoom = false

    private var showsLobby: Bool { store.match == nil }

    var body: some View {
        Group {
            if showsLobby { lobby } else { board }
        }
        // 창 단계 — 대기창 820×600 ↔ 판 660×504(인계 §2). 렌더 시험(클립 갈래)은 창이 없으니 알리지 않는다.
        .duelWindowStage(showsLobby ? .lobby : .board(HillDuelWindowLayout.contentSize), isActive: !clipsListInsteadOfScroll)
        // 툴팁 말풍선 레이어 — 창 루트 하나(공용 책 단추 · 그림 띠 딱지의 말풍선).
        .checkTooltipLayer()
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        .onChange(of: store.match?.id) { _, _ in
            // 판이 시작되면 로비가 사라진다 — 열려 있던 시트를 들고 있으면 로비로 돌아올 때 되살아난다.
            stakeTarget = nil
            creatingRoom = false
            rulesVisible = false
        }
    }

    // MARK: 대기창

    private var lobby: some View {
        let clips = clipsListInsteadOfScroll
        return DuelLobbyFrame(
            title: HillDuelNoticeText.title,
            onRules: { rulesVisible = true },
            notice: lobbyNotice,
            sheet: lobbySheet,
            onDismissSheet: dismissLobbySheet,
            scrolls: !clips,
            drawsWindowDots: clips,
            noticeStays: clips
        ) {
            HillDuelLobbyMine(store: store)
        } right: {
            HillDuelLobbyOthers(store: store, loadsRooms: !clips,
                                onChallenge: { stakeTarget = $0 }, onCreateRoom: { creatingRoom = true })
        }
        // 순위는 그림 띠 '내 전적' 딱지의 ' · N등' 에만 쓴다(옛 로비와 같다 — 순위 칸은 없다).
        .task { await store.loadRanking() }
    }

    /// 창 아래 알림 하나 — 언덕 안내 먼저(같은 그룹 막힘은 경고), 없으면 방 칸 안내(인계 §4 알림 · §6). 옛 머리 오른쪽 주황 글 자리.
    private var lobbyNotice: DuelLobbyNotice? {
        if let text = store.notice {
            return DuelLobbyNotice(text: text, kind: HillDuelPanelText.isGameBlockedNotice(text) ? .warning : .info)
        }
        return DuelRoomsSection.notice()
    }

    /// 떠 있는 시트 하나 — 규칙 · 판돈 · 방 만들기(한 번에 하나 · 규칙이 앞).
    private var lobbySheet: AnyView? {
        let scrolls = !clipsListInsteadOfScroll
        if rulesVisible || previewRules {
            return AnyView(HillDuelRulesSheet(scrolls: scrolls, onClose: { rulesVisible = false }))
        }
        if let target = stakeTarget ?? previewStakeTarget {
            return AnyView(HillDuelStakeSheet(store: store, target: target, scrolls: scrolls, onClose: { stakeTarget = nil }))
        }
        if creatingRoom, let rooms = DuelRoomsHub.store {
            return AnyView(DuelCreateRoomSheet(store: rooms, game: .hillDuel, scrolls: scrolls, onClose: { creatingRoom = false }))
        }
        return nil
    }

    /// 시트 뒤 덮개를 누르면 위의 시트 하나를 닫는다.
    private func dismissLobbySheet() {
        if rulesVisible {
            rulesVisible = false
        } else if stakeTarget != nil {
            stakeTarget = nil
        } else {
            creatingRoom = false
        }
    }

    // MARK: 판

    /// 판 화면 — 0.4.7 대기창 범위 밖이라 지금 화면 · 지금 크기(660×504) 그대로다.
    private var board: some View {
        ZStack {
            HillDuelPalette.window.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 13) {
                if let fixedNow {
                    HillDuelMatchView(store: store, now: fixedNow)
                } else {
                    // 끝난 판은 그림이 멈춰 있다(G1 — 코어가 엔진 · 유령을 더 안 민다) — 매 화면 주사로 다시 그리지 않는다(폰과 같다).
                    TimelineView(.animation(minimumInterval: nil, paused: store.match?.isFinished == true)) { context in
                        HillDuelMatchView(store: store, now: store.uptime(), tick: context.date)
                    }
                }
            }
            .padding(HillDuelWindowLayout.padding)
        }
        .frame(width: HillDuelWindowLayout.contentSize.width, height: HillDuelWindowLayout.contentSize.height)
        .foregroundStyle(Color.white)
    }
}

/// 머리 — 동그란 차 아이콘 · 이름 · 한 줄 규칙 · 판돈 칩 · 안내 줄(판 화면 — 지금 그대로). 대기창 머리는 공용 `DuelLobbyFrame` 머리(이름 + 책)다.
struct HillDuelHeader: View {
    @Bindable var store: HillDuelStore
    let stake: Int?

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(HillDuelPalette.running.opacity(0.16))
                Image(systemName: MiniGameKind.hill.icon)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(HillDuelPalette.running)
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(HillDuelNoticeText.title).font(.system(size: 19, weight: .heavy, design: .rounded))
                Text(HillDuelNoticeText.tagline).font(.system(size: 11)).foregroundStyle(HillDuelPalette.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if let notice = store.notice {
                Text(notice).font(.system(size: 12, weight: .medium)).foregroundStyle(HillDuelPalette.ghost.color)
                    .lineLimit(2).multilineTextAlignment(.trailing).frame(maxWidth: 210, alignment: .trailing)
            } else if let stake {
                stakeChip(stake)
            }
        }
        .frame(height: 40)
    }

    private func stakeChip(_ stake: Int) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "diamond.fill").font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color(red: 0.86, green: 0.47, blue: 1))
            if stake == 0 {
                Text(HillDuelNoticeText.noStake).font(.system(size: 12, weight: .semibold))
            } else {
                Text("판돈 \(stake) · 이기면").font(.system(size: 12, weight: .semibold))
                Text("+\(stake)").font(.system(size: 12, weight: .heavy)).foregroundStyle(HillDuelPalette.ghost.color)
            }
        }
        .padding(.horizontal, 13).frame(height: 30)
        .background(Capsule().fill(HillDuelPalette.chip).overlay(Capsule().stroke(HillDuelPalette.cardLine, lineWidth: 1)))
    }
}

// MARK: - 대기창: 왼쪽 칸(나)

/// ① 그림 띠(내 전적 · 내 루비) → ② 받은 신청 → ③ 보낸 신청. 받은 · 보낸 칸은 있을 때만 선다(§3). 연습은 이 게임에 없다.
struct HillDuelLobbyMine: View {
    let store: HillDuelStore

    /// 내 루비 — 앱 한 값(호스트 `rubyBalance` — 다른 창 · 상점과 같은 값), 아직 모르면 로비 응답 값.
    @MainActor
    static func rubyBalance(_ store: HillDuelStore) -> Int? { store.host?.rubyBalance ?? store.lobby?.me?.rubyBalance }

    var body: some View {
        let invites = store.visibleInvites
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbyHeroBand(art: .hill,
                              record: HillDuelPanelText.bandRecord(me: store.lobby?.me, rank: store.ranking?.me?.rank),
                              trailing: .ruby(Self.rubyBalance(store)))
            if !invites.isEmpty {
                // 여러 건이면 한 카드에 줄로 · 머리 오른쪽 'N건'(인계 §4 ②).
                DuelLobbySectionHeader(title: HillDuelNoticeText.incomingHeading,
                                       trailing: invites.count > 1 ? .caption(DuelLobbyText.count(items: invites.count)) : .none)
                DuelLobbyCard {
                    ForEach(Array(invites.enumerated()), id: \.element.id) { index, row in
                        if index > 0 { DuelLobbyRowDivider() }
                        HillDuelIncomingRow(store: store, row: row, blockReason: store.inviteBlockReason(row.matchId))
                    }
                }
            }
            if let out = store.outgoing {
                DuelLobbySectionHeader(title: HillDuelNoticeText.outgoingHeading)
                DuelLobbyCard { HillDuelOutgoingRow(store: store, row: out) }
            }
        }
    }
}

/// ② 받은 신청 줄 — 얼굴 · 이름 · '3 · 이기면 +3 · 50초' · [거절] [수락]. 받은 신청은 60초를 산다 — 남은 초를 1초마다 다시 쓴다.
/// 〔GGL §6 · v2〕 수락이 `game_blocked`(같은 그룹 사람끼리)로 거절된 신청(`HillDuelStore.inviteBlockReason`)은 [거절]만 남기고 줄 아래
/// 자물쇠 + 까닭. 이 앱 엔진으로 받을 수 없는 신청(판 번호가 다름)도 [수락] 대신 같은 자리에 '앱 업데이트가 필요해요'.
struct HillDuelIncomingRow: View {
    let store: HillDuelStore
    let row: HillDuelInviteRow
    /// 서버가 거절한 받은 신청의 까닭(그룹 이름 — 지금 스토어 값). nil 이면 받을 수 있다.
    var blockReason: String? = nil
    /// 렌더 시험이 시각을 고정한다. 앱은 nil(서버 보정 시계).
    var serverNowMs: Double? = nil

    var name: String { HillDuelNoticeText.displayName(row.from?.displayName) }

    /// 둘째 글 — 판돈 마디 · 이기면 · 남은 초(인계 §9 '42초').
    func line(serverNowMs now: Double) -> String {
        HillDuelPanelText.incomingLine(
            stake: row.stake,
            secondsLeft: row.expiresAtMs.map { HillDuelPanelText.secondsLeft(expiresAtMs: $0, serverNowMs: now) })
    }

    /// [수락] 자리를 막는 까닭 — 서버가 거절한 신청(그룹) > 이 앱이 못 받는 판 번호. nil 이면 [수락]이 선다.
    var lockReason: String? {
        if let blockReason { return blockReason }
        return row.matchesThisApp ? nil : DuelLobbyText.updateRequired
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let now = serverNowMs ?? store.estimatedServerNowMs
            VStack(alignment: .leading, spacing: 0) {
                DuelLobbyRow(
                    title: name,
                    line: .ruby(stake: row.stake, text: line(serverNowMs: now)),
                    face: {
                        DuelLobbyFace(name: name, userID: row.from?.id, avatarURL: row.from?.avatarUrl.flatMap(URL.init(string:)),
                                      characterHint: row.from?.character)
                    }
                ) {
                    HStack(spacing: 6) {
                        DuelLobbyButton(title: HillDuelNoticeText.decline, kind: .secondary, isEnabled: !store.isWorking) {
                            Task { await store.respond(matchID: row.matchId, accept: false) }
                        }
                        // [수락] 없음 — 서버가 수락을 거절한다(신청은 만료로 사라진다) · 또는 이 앱 판 번호로는 못 받는다.
                        if lockReason == nil {
                            DuelLobbyButton(title: HillDuelNoticeText.accept, kind: .primary,
                                            isEnabled: !store.isWorking && !store.updateRequired) {
                                Task { await store.respond(matchID: row.matchId, accept: true) }
                            }
                        }
                    }
                }
                if let lockReason {
                    DuelLobbyBlockedReasonLine(text: lockReason)
                }
            }
        }
    }
}

/// ③ 보낸 신청 줄 — 얼굴 · 이름 · '5 · 답을 기다려요 · 38초' · [취소]. 보낸 신청도 60초를 산다 — 남은 초를 1초마다 다시 쓴다.
struct HillDuelOutgoingRow: View {
    let store: HillDuelStore
    let row: HillDuelInviteRow
    /// 렌더 시험이 시각을 고정한다. 앱은 nil(서버 보정 시계).
    var serverNowMs: Double? = nil

    var name: String { HillDuelNoticeText.displayName(row.to?.displayName) }

    func line(serverNowMs now: Double) -> String {
        HillDuelPanelText.outgoingLine(
            stake: row.stake,
            secondsLeft: row.expiresAtMs.map { HillDuelPanelText.secondsLeft(expiresAtMs: $0, serverNowMs: now) })
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let now = serverNowMs ?? store.estimatedServerNowMs
            DuelLobbyRow(
                title: name,
                line: .ruby(stake: row.stake, text: line(serverNowMs: now)),
                face: {
                    DuelLobbyFace(name: name, userID: row.to?.id, avatarURL: row.to?.avatarUrl.flatMap(URL.init(string:)),
                                  characterHint: row.to?.character)
                }
            ) {
                DuelLobbyButton(title: HillDuelNoticeText.cancel, kind: .secondary, isEnabled: !store.isWorking) {
                    Task { await store.cancelChallenge() }
                }
            }
        }
    }
}

// MARK: - 대기창: 오른쪽 칸(상대)

/// ⑤ 기다리는 방(문이 열렸을 때만) → ⑥ 상대 고르기. 지금 대결 중 · 순위 칸은 이 게임에 없다(인계 §3 · §10).
struct HillDuelLobbyOthers: View {
    let store: HillDuelStore
    let loadsRooms: Bool
    /// [신청]을 누른 상대를 창 루트로 올린다 — 판돈 시트는 창 머리 아래에 서야 해서 줄이 직접 못 띄운다.
    let onChallenge: (HillDuelUserRow) -> Void
    let onCreateRoom: () -> Void

    var body: some View {
        let roomsShown = DuelRoomsSection.isAvailable()
        VStack(alignment: .leading, spacing: 0) {
            DuelRoomsSection(game: .hillDuel, onCreate: onCreateRoom, loadsRooms: loadsRooms, isFirst: true)
            HillDuelOpponentList(store: store, isFirst: !roomsShown, onChallenge: onChallenge)
        }
    }
}

/// ⑥ 상대 고르기 — 줄 순서는 스토어 한 곳(`visibleUsers` — 차단한 사람 빼고 같이 못 하는 사람은 맨 뒤 · §6). 빈 글은 지금 글 세 갈래.
struct HillDuelOpponentList: View {
    let store: HillDuelStore
    var isFirst = false
    let onChallenge: (HillDuelUserRow) -> Void

    /// 칸이 빌 때의 한 줄 — 로비를 못 받았으면 '연결을 확인해 주세요', 아직 한 번도 안 왔으면 '상대 목록을 불러오고 있어요'
    /// (아이폰과 같은 글 — 창을 막 연 1초 동안 '지금 신청할 수 있는 사람이 없어요'가 먼저 비쳤다), 받은 로비에 사람이 없을 때만 noPeople.
    @MainActor
    static func emptyText(_ store: HillDuelStore) -> String {
        if store.lobbyLoadFailed { return HillDuelNoticeText.checkConnection }
        if store.lobby == nil { return HillDuelPanelText.loadingUsers }
        return HillDuelNoticeText.noPeople
    }

    /// [신청]이 켜지는가 — 사람(`canBeChallenged` — 〔GGL v2〕 같은 그룹이라 '이 게임 못 함'이면 거짓) · 보낸 신청 없음 · 일 없음 · 판 맞음.
    @MainActor
    static func canChallenge(_ person: HillDuelUserRow, store: HillDuelStore) -> Bool {
        person.canBeChallenged && store.outgoing == nil && !store.isWorking && !store.updateRequired
    }

    var body: some View {
        let people = store.visibleUsers
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: DuelLobbyText.opponents,
                                   trailing: people.isEmpty ? .none : .caption(DuelLobbyText.count(people: people.count)),
                                   isFirst: isFirst)
            DuelLobbyCard {
                if people.isEmpty {
                    DuelLobbyEmptyRow(text: Self.emptyText(store))
                } else {
                    ForEach(Array(people.enumerated()), id: \.element.id) { index, person in
                        if index > 0 { DuelLobbyRowDivider() }
                        HillDuelOpponentRow(person: person, canChallenge: Self.canChallenge(person, store: store),
                                            onChallenge: { onChallenge(person) })
                    }
                }
            }
            // 〔GGL v2〕 같이 못 하는 사람이 하나라도 있으면 목록 아래 풀이 한 줄(§6).
            if people.contains(where: \.isGameBlocked) {
                DuelLobbyNoteLine(text: DuelLobbyText.blockedLegend)
            }
        }
    }
}

/// 상대 줄 60 — 얼굴(+ 근무 점) · 이름 · 상태 글 · [신청] 틴트(못 거는 줄은 같은 단추 꺼진 꼴 — 글은 '신청' 그대로).
struct HillDuelOpponentRow: View {
    let person: HillDuelUserRow
    let canChallenge: Bool
    let onChallenge: () -> Void

    /// 상태 글(옛 이름 옆 꼬리표 자리 — 첫 맞는 것 하나): 이 게임 못 함 > 앱 업데이트가 필요해요(`capable` 거짓 **또는 nil**) > 대결 중 >
    /// 집중 모드 > 근무 중 > 근무 안 함(0.4.6 #d_aDb0JFlIefFq — 옛 '없음'). '앱 업데이트 필요'는 인계 §9 같은 글로.
    static func statusText(_ person: HillDuelUserRow) -> String? {
        if person.isGameBlocked { return DuelLobbyText.blockedStatus }
        if !(person.capable ?? false) { return DuelLobbyText.updateRequired }
        if person.inMatch == true { return HillDuelNoticeText.inMatch }
        if person.focusMode == true { return HillDuelNoticeText.focused }
        if person.isWorking == true { return HillDuelNoticeText.working }
        return DuelLobbyText.notWorking
    }

    /// 상태 글의 꼴 — 같이 못 하는 사람은 흐린 글, 근무 중은 초록 점 + 글(뜻 색), 나머지는 글 2. 글이 없으면 줄도 없다(옛 줄과 같다).
    static func rowLine(_ person: HillDuelUserRow) -> DuelLobbyRowLine? {
        guard let text = statusText(person) else { return nil }
        if person.isGameBlocked { return .muted(text) }
        if text == HillDuelNoticeText.working { return .working(text) }
        return .plain(text)
    }

    /// 〔GGL §6〕 이 게임을 못 하는 사람 줄은 흐리게(`DuelLobbyRow` 의 `dimmed` — 다른 게임 · 아이폰과 같은 0.55). 바쁜 줄은 흐리지 않는다.
    static func isDimmed(_ person: HillDuelUserRow) -> Bool { person.isGameBlocked }

    var body: some View {
        DuelLobbyRow(title: person.name, line: Self.rowLine(person), dimmed: Self.isDimmed(person),
                     face: {
                         DuelLobbyFace(name: person.name, userID: person.id, avatarURL: person.avatarUrl.flatMap(URL.init(string:)),
                                       characterHint: person.character, isWorking: person.isWorking == true)
                     }) {
            // 〔GGL v2〕 같이 못 하는 사람도 단추 글은 '신청' 그대로 꺼짐 — 까닭은 상태 글 자리에(인계 §6).
            DuelLobbyButton(title: HillDuelNoticeText.challenge, kind: .tint, isEnabled: canChallenge,
                            accessibilityLabel: "\(person.name)님에게 \(HillDuelNoticeText.title) \(HillDuelNoticeText.challenge)",
                            action: onChallenge)
        }
    }
}

// MARK: - 대기창: 시트

/// 판돈 시트(인계 §5-1) — '<이름>님에게 신청' · '판돈을 고르세요' · 서버 판돈 그대로(0 이 오면 '판돈 없이') · 요약 '판돈 5 · 이기면 +5' ·
/// 도움 줄(옛 로비 판돈 칸 글) · [취소] + ['5 걸고 신청하기']. 옛 로비 안 판돈 칩을 이것으로 — 고른 값은 지금처럼 `store.selectedStake` 에
/// 남고(다음 시트가 그 값을 골라 둔 채 열린다) 신청은 확인 단추 한 곳에서만 나간다(`store.challenge` 가 그 값을 보낸다).
/// 루비가 모자란지는 앞에서 막지 않는다(지금 그대로 — 서버가 `insufficient` '루비가 모자라요'로 거절하면 알림으로 보인다).
struct HillDuelStakeSheet: View {
    let store: HillDuelStore
    let target: HillDuelUserRow
    var scrolls = true
    let onClose: () -> Void

    @State private var selection: Int?

    /// 시트가 열릴 때 골라 둘 판돈 — 지난번 고른 값(`store.selectedStake`)이 서버 목록에 있을 때만, 아니면 고르지 않은 채.
    @MainActor
    static func initialStake(_ store: HillDuelStore) -> Int? {
        store.stakes.contains(store.selectedStake) ? store.selectedStake : nil
    }

    private var chosen: Int? { selection ?? Self.initialStake(store) }

    /// 시트가 떠 있는 사이 바뀐 그 사람 줄(대결 중이 됨 등) — 목록에서 사라졌으면 누른 때의 줄.
    private var current: HillDuelUserRow { store.visibleUsers.first { $0.id == target.id } ?? target }

    var body: some View {
        DuelStakeSheet(
            title: DuelLobbyText.challengeTitle(target.name),
            options: store.stakes.map { DuelStakeOption(stake: $0) },
            selection: Binding(get: { chosen }, set: { selection = $0 }),
            help: HillDuelPanelText.stakeHelp,
            summary: { HillDuelNoticeText.stakeChip($0) },
            confirmTitle: { $0.map(HillDuelPanelText.challengeWithStake) ?? HillDuelNoticeText.challenge },
            isConfirmEnabled: HillDuelOpponentList.canChallenge(current, store: store),
            scrolls: scrolls,
            onCancel: onClose,
            onConfirm: { stake in
                store.selectedStake = stake
                onClose()
                Task { await store.challenge(userID: target.id) }
            }
        )
    }
}

/// 규칙 시트(인계 §5-2) — 머리 책 단추에서. 제목 '이기는 법'(옛 로비 칸 제목) · 대기창에서 뺀 머리 한 줄 규칙 · 옛 '이기는 법' 글 ·
/// 키 줄 둘(옛 조작 한 줄 '→ · D 가속 · ← · A 브레이크').
struct HillDuelRulesSheet: View {
    var scrolls = true
    let onClose: () -> Void

    var body: some View {
        DuelRulesSheet(title: HillDuelNoticeText.howToHeading, scrolls: scrolls, content: {
            DuelRulesParagraph(text: HillDuelNoticeText.tagline)
            DuelRulesParagraph(text: HillDuelNoticeText.howTo)
            ForEach(HillDuelPanelText.controlKeys, id: \.self) { key in
                DuelRulesKeyLine(keys: key.keys, meaning: key.meaning)
            }
        }, onClose: onClose)
    }
}

// MARK: - 판

struct HillDuelMatchView: View {
    @Bindable var store: HillDuelStore
    let now: TimeInterval
    /// TimelineView 의 틱(화면을 매 프레임 다시 그리게 하는 값 — 그리기에는 안 쓴다).
    var tick: Date? = nil
    /// [기권] 확인 카드를 띄웠는가. 오른쪽 열 [기권]은 바로 기권하지 않고 이것만 켠다 — 카드의 [기권하기]만 `store.resign()`
    /// (아이폰 판 화면의 기권 확인과 같은 글 · 같은 두 단추 · 창 안 카드 — 새 창 · NSAlert 아님).
    @State private var confirmingResign: Bool

    /// `confirmingResign` 은 렌더 시험이 카드를 그리려고만 넘긴다(앱은 언제나 false 로 연다).
    init(store: HillDuelStore, now: TimeInterval, tick: Date? = nil, confirmingResign: Bool = false) {
        self.store = store
        self.now = now
        self.tick = tick
        _confirmingResign = State(initialValue: confirmingResign)
    }

    /// 확인 카드를 그리는가 — 띄웠고, 판이 아직 살아 있고(끝 · 결과 기다림이 아니고), 이 기기가 두는 판일 때만.
    /// 판이 끝나거나 결과를 기다리거나 다른 기기 판이면 [기권] 단추와 같이 숨는다(누를 수 없는 확인을 세우지 않는다).
    static func showsResignConfirm(requested: Bool, match: HillDuelMatch?, shot: HillDuelSnapshot) -> Bool {
        guard requested, let match else { return false }
        return !match.isFinished && !match.otherDevice && shot.screen != .finished && !shot.waitingForResult
    }

    var body: some View {
        // 그리기 전에 엔진 · 유령을 지금으로 민다(관찰 대상이 아닌 장부만 바뀐다 — 그리기 중 불러도 된다).
        store.catchUpEngine(at: now)
        store.advanceGhost(at: now)
        let shot = store.snapshot(at: now)
        let match = store.match
        let showsConfirm = Self.showsResignConfirm(requested: confirmingResign, match: match, shot: shot)
        return ZStack {
            VStack(alignment: .leading, spacing: 13) {
                HillDuelHeader(store: store, stake: match?.stake)
                HillDuelProgressCard(shot: shot, opponentName: match?.opponentName ?? HillDuelNoticeText.someone,
                                     opponentCharacter: match?.opponentCharacter)
                HStack(alignment: .top, spacing: 21) {
                    HillDuelStage(store: store, shot: shot, now: now)
                        .frame(width: HillDuelWindowLayout.canvasSize.width, height: HillDuelWindowLayout.canvasSize.height)
                    HillDuelSideColumn(store: store, shot: shot, onResign: { confirmingResign = true })
                        .frame(width: HillDuelWindowLayout.sideWidth, height: HillDuelWindowLayout.canvasSize.height)
                }
            }
            if shot.screen == .finished {
                Color.black.opacity(0.38).clipShape(RoundedRectangle(cornerRadius: 16)).allowsHitTesting(false)
                HillDuelResultCard(store: store, shot: shot)
            } else if showsConfirm {
                // 판은 멈추지 않는다(1:1 — 상대 차는 계속 간다). 흐린 막은 뒤 판을 누르지 못하게만 받는다.
                Color.black.opacity(0.38).clipShape(RoundedRectangle(cornerRadius: 16))
                HillDuelResignConfirmCard(stake: match?.stake, isWorking: store.isWorking,
                                          onConfirm: {
                                              confirmingResign = false
                                              Task { await store.resign() }
                                          },
                                          onCancel: { confirmingResign = false })
            }
        }
        // 판이 바뀌면(다시 하기 · 새 판) 띄워 둔 확인은 접는다 — 옛 판의 확인이 새 판 위에 서지 않게.
        .onChange(of: match?.id) { _, _ in confirmingResign = false }
    }
}

/// [기권] 확인 카드(판 화면 위 · 창 안) — 제목 '기권하면 이 판은 지고 판돈 5루비를 잃어요'(판돈 없으면 '기권하면 이 판은 져요') ·
/// [기권하기] [계속하기]. 아이폰 판 화면의 기권 확인과 같은 글 · 같은 차례.
struct HillDuelResignConfirmCard: View {
    let stake: Int?
    var isWorking = false
    let onConfirm: () -> Void
    let onCancel: () -> Void

    static let width: CGFloat = 340
    var title: String { HillDuelPanelText.resignWarning(stake: stake) }

    var body: some View {
        VStack(spacing: 16) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button(action: onConfirm) {
                    Text(HillDuelPanelText.confirmResign).font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(HillDuelPalette.warning)
                        .frame(maxWidth: .infinity).frame(height: 33)
                        .background(RoundedRectangle(cornerRadius: 10).stroke(HillDuelPalette.warning.opacity(0.7), lineWidth: 1.2))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isWorking)
                Button(action: onCancel) {
                    Text(HillDuelPanelText.keepPlaying).font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity).frame(height: 33)
                        .background(RoundedRectangle(cornerRadius: 10).fill(HillDuelPalette.myBar))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 20)
        .frame(width: Self.width)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color(red: 0.09, green: 0.10, blue: 0.13))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(HillDuelPalette.cardLine, lineWidth: 1)))
    }
}

/// 위 진행 카드 — 0~결승 막대 두 줄(나 · 상대) + 체크 깃발 + 거리 둘 + 차이 칩 + 남은 시간.
struct HillDuelProgressCard: View {
    let shot: HillDuelSnapshot
    let opponentName: String
    let opponentCharacter: String?

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 9) {
                Text(HillDuelNoticeText.me).font(.system(size: 11, weight: .bold)).foregroundStyle(HillDuelPalette.myBar)
                Text(opponentName).font(.system(size: 11, weight: .bold)).foregroundStyle(HillDuelPalette.ghost.color)
                    .lineLimit(1)
            }
            .frame(width: 40, alignment: .leading)
            GeometryReader { geo in
                let width = geo.size.width - 12
                VStack(spacing: 9) {
                    bar(fraction: fraction(shot.myDistance), color: HillDuelPalette.myBar, width: width,
                        face: CharacterCatalog.builtInAingID)
                    bar(fraction: fraction(shot.opponentDistance), color: HillDuelPalette.ghost.color, width: width,
                        face: opponentCharacter ?? CharacterCatalog.builtInAingID)
                }
                .frame(maxHeight: .infinity)
                HillDuelFinishFlag().frame(width: 8, height: 34).position(x: width + 6, y: geo.size.height / 2)
            }
            .frame(height: 36)
            VStack(alignment: .leading, spacing: 9) {
                Text(HillDuelNoticeText.meters(shot.myDistance)).foregroundStyle(HillDuelPalette.myBar)
                Text(HillDuelNoticeText.meters(shot.opponentDistance)).foregroundStyle(HillDuelPalette.ghost.color)
            }
            .font(.system(size: 11, weight: .heavy).monospacedDigit())
            .frame(width: 62, alignment: .leading)
            Text(HillDuelNoticeText.gap(shot.gap))
                .font(.system(size: 11, weight: .heavy)).foregroundStyle(HillDuelPalette.ghost.color)
                .padding(.horizontal, 9).frame(height: 18)
                .background(Capsule().fill(HillDuelPalette.ghost.color(0.14)))
            VStack(alignment: .trailing, spacing: 0) {
                Text("남은 시간").font(.system(size: 9)).foregroundStyle(HillDuelPalette.secondary)
                Text(clock).font(.system(size: 22, weight: .heavy, design: .rounded).monospacedDigit())
            }
            .frame(width: 62, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 12).fill(HillDuelPalette.card)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(HillDuelPalette.cardLine, lineWidth: 1)))
    }

    private var clock: String {
        // 판 시계(12-07 결정 H3 — 코어 `matchClockSeconds`): 서버 출발 시각 + 3분. 내 판이 먼저 끝나도 · 다시 켠 판도 상대가 달리는 동안
        // 흐르고, 끝난 판은 판이 끝난 시각의 값(결승에 먼저 닿으면 그때 남았던 시간 · 3분이면 0)으로 선다. 출발 시각을 모르면 3:00.
        let left = shot.remainingSeconds ?? (shot.screen == .finished ? 0 : 180)
        return "\(left / 60):" + String(format: "%02d", left % 60)
    }

    private func fraction(_ meters: Int) -> CGFloat {
        CGFloat(min(max(meters, 0), shot.goal)) / CGFloat(max(shot.goal, 1))
    }

    private func bar(fraction: CGFloat, color: Color, width: CGFloat, face: String) -> some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Color.white.opacity(0.08)).frame(width: width, height: 6)
            Capsule().fill(color).frame(width: max(6, width * fraction), height: 6)
            HillDuelCharacterFace(characterID: face, size: 15, ring: color)
                .offset(x: max(0, width * fraction - 7.5))
        }
        .frame(width: width, height: 15, alignment: .leading)
    }
}

/// 결승 체크 깃발(세로 띠).
struct HillDuelFinishFlag: View {
    var body: some View {
        Canvas { c, size in
            let cell = size.width / 2
            let rows = Int(size.height / cell)
            for row in 0..<rows {
                for col in 0..<2 where (row + col) % 2 == 0 {
                    c.fill(Path(CGRect(x: CGFloat(col) * cell, y: CGFloat(row) * cell, width: cell, height: cell)), with: .color(.white))
                }
            }
            c.stroke(Path(CGRect(origin: .zero, size: size)), with: .color(.white.opacity(0.6)), lineWidth: 0.5)
        }
    }
}

/// 판 무대의 얼굴 = **캐릭터**(얼굴 규칙 12-06). 모르면 아잉이.
struct HillDuelCharacterFace: View {
    let characterID: String
    let size: CGFloat
    let ring: Color

    var body: some View {
        ZStack {
            Circle().fill(ring.opacity(0.25))
            if let image = CheckMascotAssets.image(for: .neutral, characterID: characterID) {
                Image(nsImage: image).resizable().interpolation(.high).scaledToFit().padding(size * 0.08)
            }
            Circle().stroke(ring, lineWidth: max(1, size * 0.07))
        }
        .frame(width: size, height: size)
    }
}

/// 판 그림 칸 — Canvas(하늘 · 땅 · 표지 · 커피 · 결승 · 유령 · 내 차 · 위 화면) + 글자 겹(3-2-1 · 넘어짐 멈춤 · 연결 확인 중 · 판정 중).
struct HillDuelStage: View {
    @Bindable var store: HillDuelStore
    let shot: HillDuelSnapshot
    let now: TimeInterval

    var body: some View {
        let mascotSource = MiniGameMascot.sideProfile()
            ?? CheckMascotAssets.image(for: .neutral, characterID: CharacterCatalog.builtInAingID)
        let mascot = mascotSource.map { Image(nsImage: $0).interpolation(.high) }
        let game = store.game ?? HillGame(seed: store.match?.seed ?? 1, mode: .duelStandard)
        let ghostPose = store.ghost.pose()
        let name = store.match?.opponentName ?? HillDuelNoticeText.someone
        let stale = shot.ghostStale
        let shown = shot.myDistance
        return ZStack {
            Canvas(rendersAsynchronously: false) { context, size in
                // 큰 거리 숫자 = 진행 막대 · 결과 카드와 같은 내 거리(서버 거리와 엔진 거리 중 큰 쪽 · 결과면 서버 최종 — 12-07 결정).
                HillDuelDrawing.draw(&context, size: size, game: game, goal: shot.goal, ghost: ghostPose, ghostName: name,
                                     ghostStale: stale, ghostStatus: shot.opponentStatus, mascot: mascot, shownDistance: shown)
            }
            overlay
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(HillDuelPalette.cardLine, lineWidth: 1))
    }

    @ViewBuilder
    private var overlay: some View {
        switch shot.screen {
        case .waiting:
            // 다른 기기 판은 제목만(12-07 결정 H2 · 아이폰 7cc8be12 — 이 기기엔 엔진이 없어 판 내내 이 겹이라 '곧 출발해요'는 거짓말이 된다).
            let otherDevice = store.match?.otherDevice == true
            centerCard(HillDuelNoticeText.waitingTitle(otherDevice: otherDevice),
                       sub: HillDuelNoticeText.waitingSubtitle(otherDevice: otherDevice))
        case .countdown:
            let n = Int((shot.countdown ?? 0).rounded(.up))
            Text(n > 0 ? "\(n)" : HillDuelNoticeText.go)
                .font(.system(size: 76, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 6)
                // 출발선의 차 위로 올린다(가운데면 숫자가 아잉이 얼굴을 덮었다 — 12-06 렌더 03).
                .offset(y: -HillDuelWindowLayout.countdownLift)
        case .playing:
            VStack(spacing: 8) {
                Spacer()
                if let seconds = shot.respawnSeconds {
                    pill(HillDuelNoticeText.respawnIn(seconds), sub: HillDuelNoticeText.crashPause, tint: HillDuelPalette.ghost.color)
                } else if shot.waitingForResult {
                    pill(waitingLine, sub: HillDuelNoticeText.judging, tint: .white)
                }
                if shot.hasGhost, shot.ghostStale, !shot.waitingForResult {
                    pill(HillDuelNoticeText.connectionTrouble, sub: nil, tint: HillDuelPalette.warning)
                } else if store.connectionTrouble {
                    pill(HillDuelNoticeText.connectionTrouble, sub: nil, tint: HillDuelPalette.warning)
                }
            }
            .padding(.bottom, 16)
        case .finished, .lobby:
            EmptyView()
        }
    }

    /// 다시 켠 자리에서 멈춘 판이면 커피 글 대신 '앱을 다시 켜서 이 판은 여기서 멈췄어요'(G2), 3분이 지나 다시 켠 앱이면 3분 끝 글(H4) —
    /// 코어 한 곳(`HillDuelNoticeText.endLine(_:)`) · 폰과 같은 글.
    private var waitingLine: String { HillDuelNoticeText.endLine(shot) }

    private func centerCard(_ title: String, sub: String?) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 17, weight: .bold))
            if let sub { Text(sub).font(.callout).foregroundStyle(HillDuelPalette.secondary) }
        }
        .padding(.horizontal, 20).padding(.vertical, 13)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.58)))
    }

    private func pill(_ title: String, sub: String?, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 13, weight: .heavy)).foregroundStyle(tint)
            if let sub { Text(sub).font(.system(size: 10.5)).foregroundStyle(Color.white.opacity(0.8)) }
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(Capsule().fill(Color.black.opacity(0.55)))
    }
}

/// 오른쪽 열 — 상대 카드(캐릭터 · 이름 · 상태) · 넘어진 횟수 · 이기는 법 · 조작 · 기권.
struct HillDuelSideColumn: View {
    @Bindable var store: HillDuelStore
    let shot: HillDuelSnapshot
    /// [기권]을 눌렀을 때 — 판 화면(`HillDuelMatchView`)이 확인 카드를 띄운다. 이 열은 스스로 기권하지 않는다.
    let onResign: () -> Void

    /// [기권] 단추 — 바로 기권하지 않고 확인 카드만 연다(카드의 [기권하기]만 `store.resign()`).
    func resignTapped() { onResign() }

    var body: some View {
        let match = store.match
        let name = match?.opponentName ?? HillDuelNoticeText.someone
        VStack(alignment: .leading, spacing: 13) {
            card {
                Text(HillDuelNoticeText.opponentHeading).font(.system(size: 10.5)).foregroundStyle(HillDuelPalette.secondary)
                HStack(spacing: 12) {
                    HillDuelCharacterFace(characterID: match?.opponentCharacter ?? CharacterCatalog.builtInAingID, size: 46,
                                          ring: HillDuelPalette.ghost.color)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name).font(.system(size: 16, weight: .heavy)).lineLimit(1)
                        HStack(spacing: 5) {
                            Circle().fill(statusColor).frame(width: 7, height: 7)
                            Text(shot.screen == .finished
                                 ? HillDuelNoticeText.opponentFinal(shot.opponentDistance)
                                 : HillDuelNoticeText.opponentStatus(shot.opponentStatus,
                                                                     gap: shot.screen == .playing ? shot.gap : nil))
                                .font(.system(size: 11.5)).foregroundStyle(Color.white.opacity(0.85)).lineLimit(1)
                        }
                    }
                }
            }
            card {
                row(HillDuelNoticeText.crashesHeading, "\(HillDuelNoticeText.me) \(shot.myCrashes) · \(name) \(shot.opponentCrashes)")
                row(HillDuelNoticeText.howToHeading, HillDuelNoticeText.winRuleGoal)
                row("3분이 지나면", "더 멀리 간 사람")
            }
            card {
                Text(HillDuelNoticeText.controlsLine).font(.system(size: 11.5))
                Text(HillDuelNoticeText.controlsNote).font(.system(size: 11.5)).foregroundStyle(Color.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            // 다른 기기가 두는 판을 지켜보는 창에는 [기권]이 없다(12-07 결정 H8 · 아이폰 판 화면과 같다 — 이 기기는 쓰기 0 이고
            // 서버도 `other_device` 로 거절한다. 누를 수 없는 단추를 세우지 않는다).
            if shot.screen != .finished, match?.otherDevice != true {
                Button { resignTapped() } label: {
                    Text(HillDuelNoticeText.resign).font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(HillDuelPalette.warning)
                        .frame(maxWidth: .infinity).frame(height: 33)
                        .background(RoundedRectangle(cornerRadius: 10).stroke(HillDuelPalette.warning.opacity(0.7), lineWidth: 1.2))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // 내 판이 끝나 결과를 기다리는 동안(결승 · 커피 끝 · 3분)은 끈다 — 누르면 상대 승으로 닫힌다(결승하고도 지는 실수).
                // 창 닫기는 기권이 아니니 기다리기 싫으면 창을 닫으면 된다.
                .disabled(match?.isFinished != false || store.isWorking || shot.waitingForResult)
                .opacity(shot.waitingForResult ? 0.4 : 1)
            }
        }
    }

    private var statusColor: Color {
        // 끝난 판은 '끝 · 거리' 줄이라 달림 초록을 쓰지 않는다.
        if shot.screen == .finished { return HillDuelPalette.secondary }
        return switch shot.opponentStatus {
        case .respawning?: HillDuelPalette.ghost.color
        case .outOfCoffee?: HillDuelPalette.warning
        case .finished?: HillDuelPalette.myBar
        case .running?, nil: HillDuelPalette.running
        }
    }

    private func row(_ left: String, _ right: String) -> some View {
        HStack {
            Text(left).font(.system(size: 11.5)).foregroundStyle(HillDuelPalette.secondary)
            Spacer(minLength: 6)
            Text(right).font(.system(size: 11.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    @ViewBuilder
    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 9, content: content)
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(HillDuelPalette.card)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(HillDuelPalette.cardLine, lineWidth: 1)))
    }
}

/// 결과 카드(판 화면 위).
struct HillDuelResultCard: View {
    @Bindable var store: HillDuelStore
    let shot: HillDuelSnapshot

    var body: some View {
        let match = store.match
        let won: Bool? = match?.outcome == .win ? true : (match?.outcome == .loss ? false : nil)
        VStack(spacing: 10) {
            Text(title(match?.outcome)).font(.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundStyle(match?.outcome == .win ? HillDuelPalette.ghost.color : .white)
            if let reason = match?.endReason {
                Text(HillDuelNoticeText.reasonText(reason, won: won, stoppedByRelaunch: shot.stoppedByRelaunch))
                    .font(.callout).foregroundStyle(HillDuelPalette.secondary)
            }
            HStack(spacing: 18) {
                meters(HillDuelNoticeText.me, shot.myDistance, color: HillDuelPalette.myBar)
                meters(match?.opponentName ?? HillDuelNoticeText.someone, shot.opponentDistance, color: HillDuelPalette.ghost.color)
            }
            if let delta = match?.rubyDelta, delta != 0 {
                Text(HillDuelNoticeText.rubyDelta(delta)).font(.headline.monospacedDigit())
                    .foregroundStyle(delta > 0 ? HillDuelPalette.running : HillDuelPalette.warning)
            }
            Button(HillDuelNoticeText.backToLobby) { store.backToLobby() }
                .buttonStyle(.borderedProminent).tint(HillDuelPalette.myBar)
                .padding(.top, 4)
        }
        .padding(.horizontal, 34).padding(.vertical, 22)
        // 불투명 — 뒤 판 그림의 큰 거리 글자가 결과 제목 뒤로 비쳐 보였다(12-06 렌더 07).
        .background(RoundedRectangle(cornerRadius: 18).fill(Color(red: 0.09, green: 0.10, blue: 0.13))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(HillDuelPalette.cardLine, lineWidth: 1)))
    }

    private func meters(_ who: String, _ value: Int, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(who).font(.caption).foregroundStyle(color).lineLimit(1)
            Text(HillDuelNoticeText.meters(value)).font(.system(size: 17, weight: .heavy).monospacedDigit())
        }
    }

    private func title(_ outcome: HillDuelOutcome?) -> String {
        switch outcome {
        case .win: return HillDuelNoticeText.won
        case .loss: return HillDuelNoticeText.lost
        case .draw, nil: return HillDuelNoticeText.drew
        }
    }
}

// MARK: - 그림

/// 1:1 판 그림. 혼자 판 그림(`HillDrawing`)의 조각을 그대로 쓰고 결승 깃발 · 상대 유령만 더한다.
/// 순서: 하늘 → 땅 → 표지 → 커피 → 결승 → **유령**(내 차 뒤) → 내 차 → 위 화면.
/// 큰 거리 숫자(12-07 결정 · 안드로이드 ece57fd4 와 같은 뜻): `shownDistance` = 진행 막대 · 결과 카드와 같은 '내 거리'(한 장의
/// `myDistance` — 서버 거리와 엔진 거리 중 큰 쪽 · 결과면 서버 최종). 판 중 앱을 다시 켜면 새 엔진은 출발선부터라 엔진 거리(16 m)가
/// 막대(38 m)보다 작게 찍혔다.
enum HillDuelDrawing {
    static let finishPoleHeight: CGFloat = 2.6

    static func draw(_ context: inout GraphicsContext, size: CGSize, game: HillGame, goal: Int, ghost: HillDuelGhost.Pose?,
                     ghostName: String, ghostStale: Bool, ghostStatus: HillGame.DuelStatus? = nil, mascot: Image?,
                     shownDistance: Int) {
        let palette = HillPalette.forDistance(Double(game.score))
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(palette.skyTop.color))
        let t = MiniGameProjection(container: size, logicalSize: MiniGameCanvas.logicalSize)
        var c = context
        c.translateBy(x: t.origin.x, y: t.origin.y)
        c.scaleBy(x: t.scale, y: t.scale)

        let frame = HillFrame(game: game)
        HillDrawing.drawSky(&c, palette: palette, frame: frame)
        HillDrawing.drawGround(&c, palette: palette, frame: frame, game: game)
        HillDrawing.drawMarkers(&c, frame: frame, game: game, bestScore: 0)
        HillDrawing.drawCoffeeCups(&c, frame: frame, game: game)
        drawFinish(&c, frame: frame, game: game, goal: goal)
        if let ghost {
            drawGhost(&c, frame: frame, pose: ghost, name: ghostName, stale: ghostStale, status: ghostStatus, mascot: mascot)
        }
        HillDrawing.drawCar(&c, frame: frame, game: game, mascot: mascot)
        HillDrawing.drawHUD(&c, palette: palette, game: game, reduceMotion: true, meters: shownDistance)
    }

    /// 결승(출발 + 결승 m) — 체크 깃발 기둥.
    static func drawFinish(_ c: inout GraphicsContext, frame: HillFrame, game: HillGame, goal: Int) {
        let rawX = game.car.originX + Int64(goal) * HillFixed.one
        let x = CGFloat(Double(rawX) / HillFrame.q)
        let sx = frame.sx(x)
        guard sx > -40, sx < HillDrawing.logicalWidth + 40 else { return }
        let ground = CGFloat(Double(game.terrain.ground(at: rawX)) / HillFrame.q)
        let ppm = frame.ppm
        let base = frame.point(x, ground)
        let cell = max(2, 0.22 * ppm)
        // 결승 자리에는 혼자 판의 100 m 큰 깃발(높이 46 · 거리 글자)도 선다 — 체크 칸이 그 글자를 덮지 않게 깃발 위로 올린다
        // (멀리 보기로 ppm 이 작아지면 2.6 m 가 46 px 아래로 내려와 두 깃발이 겹쳤다 — 12-06 렌더).
        let lift = max(finishPoleHeight * ppm, 46 + 3 * cell + 4)
        let top = CGPoint(x: base.x, y: base.y - lift)
        var pole = Path()
        pole.move(to: base)
        pole.addLine(to: top)
        c.stroke(pole, with: .color(.white), style: StrokeStyle(lineWidth: max(1.2, 0.08 * ppm), lineCap: .round))
        for row in 0..<3 {
            for col in 0..<5 where (row + col) % 2 == 0 {
                c.fill(Path(CGRect(x: top.x + CGFloat(col) * cell, y: top.y + CGFloat(row) * cell, width: cell, height: cell)),
                       with: .color(.white))
            }
            for col in 0..<5 where (row + col) % 2 == 1 {
                c.fill(Path(CGRect(x: top.x + CGFloat(col) * cell, y: top.y + CGFloat(row) * cell, width: cell, height: cell)),
                       with: .color(Color(red: 0.13, green: 0.14, blue: 0.18)))
            }
        }
    }

    /// 상대 유령(계약 §7 — `#FFC978` · 0.38, 1초 넘게 안 오면 0.2). 바퀴는 서스펜션 없이 고정 자리. 이름표는 차 위.
    /// 상대 판이 끝났으면(결승 · 커피 끝) 이름표 오른쪽에 그 칩(`HillDuelNoticeText.ghostChip` — 유령 색 바탕 · 어두운 글자)을 붙인다.
    static func drawGhost(_ c: inout GraphicsContext, frame: HillFrame, pose: HillDuelGhost.Pose, name: String, stale: Bool,
                          status: HillGame.DuelStatus? = nil, mascot: Image?) {
        let ppm = frame.ppm
        let x = CGFloat(pose.x)
        let y = CGFloat(pose.y)
        let sx = frame.sx(x)
        guard sx > -60, sx < HillDrawing.logicalWidth + 60 else { return }
        let alpha = stale ? HillDuelPalette.ghostStaleOpacity : HillDuelPalette.ghostOpacity
        let tint = HillDuelPalette.ghost
        var g = c
        g.opacity = alpha
        var b = g
        b.translateBy(x: sx, y: frame.sy(y))
        b.rotate(by: .radians(-pose.angle))
        b.scaleBy(x: ppm, y: -ppm)
        // 바퀴(차체 로컬 고정 자리 — 출발 자세의 바퀴 자리).
        let q = HillFrame.q
        let wheelY = CGFloat(Double(HillCar.wheelRadius + HillCar.startWheelGap - HillCar.startBodyLift) / q)
        let r = HillDrawing.wheelRadius
        for wx in [CGFloat(Double(HillCar.rearAnchorX) / q), CGFloat(Double(HillCar.frontAnchorX) / q)] {
            var axle = Path()
            axle.move(to: CGPoint(x: wx, y: HillDrawing.anchorY))
            axle.addLine(to: CGPoint(x: wx, y: wheelY))
            b.stroke(axle, with: .color(tint.color), lineWidth: 0.09)
            let disc = Path(ellipseIn: CGRect(x: wx - r, y: wheelY - r, width: r * 2, height: r * 2))
            b.fill(disc, with: .color(tint.color(0.35)))
            b.stroke(disc, with: .color(tint.color), lineWidth: 0.07)
            b.fill(Path(ellipseIn: CGRect(x: wx - r * 0.3, y: wheelY - r * 0.3, width: r * 0.6, height: r * 0.6)),
                   with: .color(tint.color))
        }
        if let mascot {
            var a = b
            a.scaleBy(x: 1, y: -1)
            a.draw(mascot, in: CGRect(x: HillDrawing.mascotBox.minX, y: -HillDrawing.mascotBox.maxY,
                                      width: HillDrawing.mascotBox.width, height: HillDrawing.mascotBox.height))
        }
        b.fill(HillDrawing.bodyOutline, with: .color(tint.color(0.85)))
        b.stroke(HillDrawing.bodyOutline, with: .color(tint.color), style: StrokeStyle(lineWidth: 0.07, lineJoin: .round))

        // 이름표(유령보다 진하게 — 누구인지는 흐려도 읽혀야 한다).
        let label = c.resolve(Text(name).font(.system(size: 9.5, weight: .heavy)).foregroundStyle(tint.color))
        let w = label.measure(in: CGSize(width: 120, height: 20)).width + 14
        let ink = Color(red: 0.07, green: 0.08, blue: 0.11)
        let chip = HillDuelNoticeText.ghostChip(status).map {
            c.resolve(Text($0).font(.system(size: 9.5, weight: .heavy)).foregroundStyle(ink))
        }
        let chipWidth = chip.map { $0.measure(in: CGSize(width: 120, height: 20)).width + 12 } ?? 0
        let gap: CGFloat = chip == nil ? 0 : 4
        let group = w + gap + chipWidth
        // 유령이 판 가장자리에 걸려도 이름표(+ 칩)는 판 안에 온전히 선다(12-06 렌더 05 — 왼쪽 끝에서 이름이 잘렸다).
        let groupX = min(max(sx, group / 2 + 4), HillDrawing.logicalWidth - group / 2 - 4)
        let center = CGPoint(x: groupX - group / 2 + w / 2, y: frame.sy(y) - 1.85 * ppm)
        var tag = c
        tag.opacity = stale ? 0.45 : 0.95
        let pill = Path(roundedRect: CGRect(x: center.x - w / 2, y: center.y - 8, width: w, height: 16), cornerRadius: 8)
        tag.fill(pill, with: .color(ink.opacity(0.75)))
        tag.stroke(pill, with: .color(tint.color), lineWidth: 1)
        tag.draw(label, at: center, anchor: .center)
        if let chip {
            let chipCenter = CGPoint(x: groupX + group / 2 - chipWidth / 2, y: center.y)
            tag.fill(Path(roundedRect: CGRect(x: chipCenter.x - chipWidth / 2, y: chipCenter.y - 8, width: chipWidth, height: 16),
                          cornerRadius: 8), with: .color(tint.color))
            tag.draw(chip, at: chipCenter, anchor: .center)
        }
    }
}
