import AppKit
import SwiftUI
import CheckCore

// 언덕 드라이브 1:1 창 안(계약 §6 · 설계서 §9 · 시안 mock/duel.png): 로비(대기방 · 신청할 사람 · 받은 신청 · 보낸 신청 · 판돈 · 순위 · 전적) ·
// 판(위 진행 막대 두 점 · 판 그림에 내 차 + 상대 유령 · 오른쪽 상대 카드 · 넘어진 횟수 · 조작 · 기권) · 결과 카드.
// 판 화면은 스토어 `snapshot(at:)` 한 장 + 엔진(`store.game`) + 유령(`store.ghost`)만 그린다(TimelineView). 문구는 코어 `HillDuelNoticeText`.
// 얼굴 규칙(12-06): 목록 · 순위 · 로비는 **사진**(CheckAvatarView), 판 무대(진행 막대 점 · 상대 카드 · 유령)는 **캐릭터**.
// 반복 애니메이션 · 흐림 · 레이어 그리기 없음(MiniGameHill 머리말과 같은 규약) — 흐리게는 불투명도로만.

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
    /// 로비를 아직 한 번도 못 받은 동안 '신청할 사람' 칸(아이폰 `loadingUsers`).
    static let loadingUsers = "상대 목록을 불러오고 있어요"
    /// [기권] 확인 카드 제목(아이폰 `resignWarning`) — 판돈 없는 판은 '기권하면 이 판은 져요'.
    static func resignWarning(stake: Int?) -> String {
        guard let stake, stake > 0 else { return "기권하면 이 판은 져요" }
        return "기권하면 이 판은 지고 판돈 \(stake)루비를 잃어요"
    }
    static let confirmResign = "기권하기"
    static let keepPlaying = "계속하기"
}

struct HillDuelPanel: View {
    @Bindable var store: HillDuelStore
    /// 렌더 시험이 판 화면을 고정한다(시각 하나 — 엔진 · 유령 · 한 장을 그 시각으로 읽는다).
    var fixedNow: TimeInterval? = nil
    /// 스냅샷 전용: 목록을 ScrollView 대신 클립으로 그린다(ImageRenderer 는 ScrollView 안쪽을 못 그린다). 앱은 언제나 false.
    var clipsListInsteadOfScroll = false

    var body: some View {
        ZStack {
            HillDuelPalette.window.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 13) {
                if store.match == nil {
                    HillDuelHeader(store: store, stake: nil)
                    HillDuelLobbyView(store: store, clipsListInsteadOfScroll: clipsListInsteadOfScroll)
                } else if let fixedNow {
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
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
    }
}

/// 머리 — 동그란 차 아이콘 · 이름 · 한 줄 규칙 · (판 중) 판돈 칩 · (로비) 안내 줄.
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

// MARK: - 로비

struct HillDuelLobbyView: View {
    @Bindable var store: HillDuelStore
    var clipsListInsteadOfScroll = false

    /// '신청할 사람' 칸이 빌 때의 한 줄 — 로비를 못 받았으면 '연결을 확인해 주세요', 아직 한 번도 안 왔으면 '상대 목록을 불러오고 있어요'
    /// (아이폰과 같은 글 — 창을 막 연 1초 동안 '지금 신청할 수 있는 사람이 없어요'가 먼저 비쳤다), 받은 로비에 사람이 없을 때만 noPeople.
    var emptyPeopleText: String {
        if store.lobbyLoadFailed { return HillDuelNoticeText.checkConnection }
        if store.lobby == nil { return HillDuelPanelText.loadingUsers }
        return HillDuelNoticeText.noPeople
    }

    /// 〔GGL〕 내 그룹이 언덕을 막았으면 까닭 한 줄(고리가 앱의 막힘 한 값을 읽는다 — 고리가 없거나 꺼짐이면 nil = 지금과 같다).
    /// 로비 위에 자물쇠 + 까닭을 세우고 [신청] · [수락]을 끈다(거절 · 취소는 늘 된다 — 계약 §4-2). 판 화면에는 띄우지 않는다(§4-3).
    var myLockReason: String? { store.gameBlockHook?.localBlock(GameBlockKey.hill) }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            DuelRoomsLobbyColumn(game: .hillDuel) {
                card {
                    Text(HillDuelNoticeText.peopleHeading).font(.headline)
                    // 〔GGL〕 내가 막혔으면 사람 칸 머리 아래 자물쇠 + 까닭 한 줄(오른쪽 열은 높이 예산이 꽉 차 있다 — 새 카드를 세우면 창이 넘친다).
                    if let lock = myLockReason {
                        HillDuelLockLine(reason: lock)
                    }
                    let people = store.visibleUsers
                    if people.isEmpty {
                        Text(emptyPeopleText)
                            .font(.callout).foregroundStyle(HillDuelPalette.secondary)
                    }
                    peopleList {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(people) { person in personRow(person) }
                        }
                    }
                }
            }
            .frame(width: 300)

            VStack(alignment: .leading, spacing: 11) {
                if !store.visibleInvites.isEmpty {
                    card {
                        Text(HillDuelNoticeText.incomingHeading).font(.headline)
                        // 받은 신청은 60초를 산다 — 남은 초를 1초마다 다시 쓴다(폰 로비와 같은 박자 · 같은 글).
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            let serverNowMs = store.estimatedServerNowMs
                            VStack(alignment: .leading, spacing: 10) {
                                ForEach(store.visibleInvites) { row in
                                    HillDuelIncomingCard(store: store, row: row, serverNowMs: serverNowMs,
                                                         blockReason: store.inviteBlockReason(row.matchId) ?? myLockReason)
                                }
                            }
                        }
                    }
                }
                if let out = store.outgoing {
                    card {
                        Text(HillDuelNoticeText.outgoingHeading).font(.headline)
                        // 보낸 신청도 60초를 산다 — 받은 신청 카드처럼 남은 초를 1초마다 다시 쓴다(폰 보낸 신청 줄과 같은 박자 · 같은 글).
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            HillDuelOutgoingRow(store: store, row: out, serverNowMs: store.estimatedServerNowMs)
                        }
                    }
                }
                card {
                    Text(HillDuelNoticeText.stakeHeading).font(.headline)
                    HillDuelChoiceRow(options: store.stakes, selection: $store.selectedStake) { HillDuelNoticeText.stake($0) }
                    Text("이기면 건 만큼 더 받고, 비기면 돌려받아요").font(.caption).foregroundStyle(HillDuelPalette.secondary)
                }
                card {
                    Text(HillDuelNoticeText.howToHeading).font(.headline)
                    Text(HillDuelNoticeText.howTo).font(.callout).foregroundStyle(HillDuelPalette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(HillDuelNoticeText.controlsLine).font(.caption.weight(.semibold))
                }
                if let me = store.lobby?.me, let wins = me.wins {
                    card {
                        HStack {
                            Text("내 전적").font(.headline)
                            Spacer()
                            Text(HillDuelNoticeText.record(wins: wins, losses: me.losses ?? 0, draws: me.draws ?? 0)
                                 + (store.ranking?.me?.rank.map { " · \($0)등" } ?? ""))
                                .font(.callout.monospacedDigit())
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .task { await store.loadRanking() }
    }

    private func personRow(_ person: HillDuelUserRow) -> some View {
        HStack(spacing: 8) {
            CheckAvatarView(name: person.name, userID: person.id, avatarURL: person.avatarUrl.flatMap(URL.init(string:)), size: 26,
                            characterHint: person.character)
            Text(person.name).lineLimit(1)
            if let tag = Self.tag(for: person) {
                Text(tag).font(.caption2).padding(.horizontal, 5).padding(.vertical, 1)
                    .background(Capsule().fill(HillDuelPalette.chip))
            }
            Spacer()
            Button(HillDuelNoticeText.challenge) { Task { await store.challenge(userID: person.id) } }
                .disabled(!Self.canChallenge(person, store: store, myLock: myLockReason))
        }
        // 〔GGL §6-1〕 이 게임을 못 하는 사람 줄은 흐리게(다른 게임 로비 · 아이폰과 같은 0.55). 스토어가 이미 맨 뒤로 보냈다.
        .opacity(Self.rowOpacity(person))
    }

    /// [신청]이 켜지는가 — 사람(`canBeChallenged` — 〔GGL〕 '이 게임 못 함'은 거짓) · 보낸 신청 없음 · 일 없음 · 판 맞음 · 〔GGL〕 내가 막히지 않음.
    static func canChallenge(_ person: HillDuelUserRow, store: HillDuelStore, myLock: String?) -> Bool {
        person.canBeChallenged && store.outgoing == nil && !store.isWorking && !store.updateRequired && myLock == nil
    }

    /// 〔GGL §6-1〕 줄 불투명도 — 막힌 사람 0.55(`MiniGameLockBadge.lockedOpacity`), 그 밖 1.
    static func rowOpacity(_ person: HillDuelUserRow) -> Double { person.isGameBlocked ? MiniGameLockBadge.lockedOpacity : 1 }

    @ViewBuilder
    private func peopleList(@ViewBuilder _ content: () -> some View) -> some View {
        if clipsListInsteadOfScroll {
            content().frame(maxHeight: 300, alignment: .top).clipped()
        } else {
            ScrollView { content() }.frame(maxHeight: 300)
        }
    }

    /// 이름 옆 짧은 부제. 〔GGL §6-1〕 '이 게임 못 함'이 맨 앞(그룹 이름 · 까닭 없이 — 1:1 길건너 · 아이폰 `userStatus` 와 같은 자리).
    static func tag(for person: HillDuelUserRow) -> String? {
        if person.isGameBlocked { return GameBlockText.lobbyUserBlocked }
        if !(person.capable ?? false) { return HillDuelNoticeText.outdated }
        if person.inMatch == true { return HillDuelNoticeText.inMatch }
        if person.focusMode == true { return HillDuelNoticeText.focused }
        if person.isWorking == true { return HillDuelNoticeText.working }
        return nil
    }

    @ViewBuilder
    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(HillDuelPalette.card)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(HillDuelPalette.cardLine, lineWidth: 1)))
    }
}

/// 받은 신청 한 장 — 사진 · '구름빵님의 신청' / '판돈 5루비 · 이기면 +5 · 42초 남음'(판돈 없는 신청은 '판돈 없이 · 42초 남음') · [거절] [수락].
/// 글은 코어 한 곳(`HillDuelNoticeText.incomingTitle` · `inviteDetail`)이라 아이폰 카드와 같다(12-07 결정 H1 · H5). 글 두 줄이 단추 둘과
/// 한 줄에 서기엔 로비 오른쪽 열(302pt)이 좁아 단추는 아래 줄에 선다(폰 카드와 같은 차례).
struct HillDuelIncomingCard: View {
    @Bindable var store: HillDuelStore
    let row: HillDuelInviteRow
    let serverNowMs: Double
    /// 〔GGL §4-3〕 수락이 `game_blocked` 로 거절됐거나(`HillDuelStore.inviteBlockReason`) 내 그룹이 언덕을 막았으면 까닭 —
    /// 그 카드는 자물쇠 + 까닭 한 줄을 보이고 [수락]을 빼 [거절]만 남긴다(아이폰 받은 신청 카드와 같은 꼴). nil 이면 지금과 같다.
    var blockReason: String? = nil

    var title: String { HillDuelNoticeText.incomingTitle(row.from?.displayName) }
    var detail: String { HillDuelNoticeText.inviteDetail(stake: row.stake, expiresAtMs: row.expiresAtMs, serverNowMs: serverNowMs) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 9) {
                CheckAvatarView(name: HillDuelNoticeText.displayName(row.from?.displayName), userID: row.from?.id,
                                avatarURL: row.from?.avatarUrl.flatMap(URL.init(string:)), size: 30, characterHint: row.from?.character)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).fontWeight(.semibold).lineLimit(1)
                    Text(detail).font(.caption.monospacedDigit()).foregroundStyle(HillDuelPalette.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                if let blockReason {
                    // 〔GGL §4-3〕 단추 줄 왼쪽에 자물쇠 + 까닭(카드 높이 그대로 — 로비 오른쪽 열 높이 예산) · [거절]만.
                    HillDuelLockLine(reason: blockReason).lineLimit(2)
                }
                Spacer(minLength: 0)
                Button(HillDuelNoticeText.decline) { Task { await store.respond(matchID: row.matchId, accept: false) } }
                    .disabled(store.isWorking)
                if blockReason != nil {
                    // [수락] 없음 — 서버가 수락을 거절한다(신청은 만료로 사라진다).
                } else if row.matchesThisApp {
                    Button(HillDuelNoticeText.accept) { Task { await store.respond(matchID: row.matchId, accept: true) } }
                        .buttonStyle(.borderedProminent).tint(HillDuelPalette.myBar)
                        .disabled(store.isWorking || store.updateRequired)
                } else {
                    Text(HillDuelNoticeText.outdated).font(.caption).foregroundStyle(HillDuelPalette.ghost.color)
                }
            }
        }
    }
}

/// 〔GGL〕 자물쇠 + 까닭 한 줄(로비 위 · 받은 신청 카드). 글은 코어 `GameBlockText.reason` 이 지은 그대로.
struct HillDuelLockLine: View {
    let reason: String

    var body: some View {
        Label {
            Text(reason).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "lock.fill")
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(HillDuelPalette.secondary)
    }
}

/// 보낸 신청 한 줄 — 사진 · '구름빵님의 대답을 기다려요' / '판돈 3루비 · 이기면 +3 · 51초 남음'(판돈 없으면 '판돈 없이 · 51초 남음') · [취소].
/// 둘째 줄은 받은 신청 카드와 같은 코어 한 줄(`HillDuelNoticeText.inviteDetail`)이라 아이폰 · 안드로이드 보낸 신청 줄과 같은 글(12-07 결정 H7 —
/// 옛 맥 줄은 '3루비' 하나였다). 글 두 줄 옆에 [취소] — 폰 줄과 같은 차례.
struct HillDuelOutgoingRow: View {
    @Bindable var store: HillDuelStore
    let row: HillDuelInviteRow
    let serverNowMs: Double

    var title: String { HillDuelNoticeText.waitingFor(HillDuelNoticeText.displayName(row.to?.displayName)) }
    var detail: String { HillDuelNoticeText.inviteDetail(stake: row.stake, expiresAtMs: row.expiresAtMs, serverNowMs: serverNowMs) }

    var body: some View {
        HStack(spacing: 9) {
            CheckAvatarView(name: HillDuelNoticeText.displayName(row.to?.displayName), userID: row.to?.id,
                            avatarURL: row.to?.avatarUrl.flatMap(URL.init(string:)), size: 30, characterHint: row.to?.character)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).fontWeight(.semibold).lineLimit(1)
                Text(detail).font(.caption.monospacedDigit()).foregroundStyle(HillDuelPalette.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            Button(HillDuelNoticeText.cancel) { Task { await store.cancelChallenge() } }.disabled(store.isWorking)
        }
    }
}

/// 고르기 줄(캡슐 단추) — 판돈. 시스템 분할 단추 대신 쓴다(그림 뜨기에도 같게 그려진다).
struct HillDuelChoiceRow<Option: Hashable>: View {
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
                        .background(Capsule().fill(picked ? HillDuelPalette.myBar : HillDuelPalette.chip))
                }
                .buttonStyle(.plain)
            }
        }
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
