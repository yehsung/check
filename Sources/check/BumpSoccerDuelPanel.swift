import AppKit
import CheckCore
import SwiftUI

// MARK: - 아잉 박치기 축구 1:1 화면 (지도 duel-1v1 §5.3 · 계약 CONTRACT-bump-soccer §6 · 언덕 맥 0e7a0174 꼴)
//
// 같은 창(888×470) 안에서 연습과 자리를 나눈다:
//  · 로비 — 왼쪽 344 칸이 1:1(서버 문 `BumpSoccerDuelSlot.isOpen` 이 열렸을 때만) · 오른쪽은 연습 카드 그대로.
//    1:1 칸: 안내 줄 · 받은 신청(수락 · 거절) · 보낸 신청(취소) · [대기방 | 사람] 탭(`DuelRoomsLobbyColumn`) · 판돈(서버가 둘 이상 줄 때만) · 내 전적.
//  · 판 — 연습 판과 같은 세 열 [나 | 캔버스 | 상대]. 캔버스는 해질녘 · 밤(`BumpSoccerBackdrop.duel(seed:)` — 판 씨앗이라 두 기기 같다).
//    준비(핑 · 상대 준비) · 느린 연결 카드 · 3-2-1 · 판 · 가림막(두 화면 같이 멈춤 — 되감기 세션 `waitLevel`) · 결과 확인 중 · 결과 카드.
//    '골!' 은 확정된 골에서만(`BumpSoccerDuelPicture.goal`) · 점수판 · 옆 카드 골 숫자도 확정 값만.
// 얼굴 규칙(12-06): 목록 · 대기방 · 신청 줄은 **사진**(CheckAvatarView), 판 무대(옆 카드 · 판 위 아잉)는 **캐릭터**.

private struct BumpSoccerClipsListKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// 스냅샷 전용: 1:1 로비 사람 목록을 ScrollView 없이 잘라 그린다(오프스크린 그림은 ScrollView 안을 비워 그린다 — 언덕
    /// `clipsListInsteadOfScroll` 과 같은 사정). 앱은 언제나 false.
    var bumpSoccerClipsListInsteadOfScroll: Bool {
        get { self[BumpSoccerClipsListKey.self] }
        set { self[BumpSoccerClipsListKey.self] = newValue }
    }
}

/// 1:1 로비 칸(왼쪽 344 × 판 높이).
struct BumpSoccerDuelLobbyColumn: View {
    @Bindable var store: BumpSoccerDuelStore
    @Environment(\.bumpSoccerClipsListInsteadOfScroll) private var clipsListInsteadOfScroll
    /// 렌더 시험 전용 — 대기방 탭 처음 값 · 방 조회 끄기.
    var initialTab: DuelLobbyTab = .people
    var loadsRooms = true

    /// 〔GGL〕 내 그룹이 박치기 축구를 막았으면 까닭 한 줄(고리가 앱의 막힘 한 값을 읽는다 — 고리가 없거나 꺼짐이면 nil = 지금과 같다).
    /// 사람 칸 머리 아래 자물쇠 + 까닭을 세우고 [신청] · [수락]을 끈다(거절 · 취소는 늘 된다 — 계약 §4-2). 판 화면에는 띄우지 않는다(§4-3).
    var myLockReason: String? { store.gameBlockHook?.localBlock(GameBlockKey.bumpSoccer) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(BumpSoccerDuelText.duelHeading)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(CheckTheme.primaryText)
                Text(BumpSoccerDuelText.tagline)
                    .font(.system(size: 10.5))
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            if let notice = store.notice {
                Text(notice)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(CheckTheme.pending)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(store.visibleInvites) { row in incomingRow(row) }
            if let out = store.outgoing { outgoingRow(out) }
            DuelRoomsLobbyColumn(game: .bumpSoccer, initialTab: initialTab, loadsRooms: loadsRooms) {
                peopleList
            }
            .frame(maxHeight: .infinity, alignment: .top)
            if store.stakes.count > 1 {
                BumpSoccerDuelStakeRow(options: store.stakes, selection: $store.selectedStake)
            }
            recordLine
        }
        .padding(14)
        .frame(width: BumpSoccerWindowLayout.canvasSize.width, height: BumpSoccerWindowLayout.bodyHeight, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(CheckTheme.border, lineWidth: 1))
    }

    private var peopleList: some View {
        let people = store.visibleUsers
        return VStack(alignment: .leading, spacing: 6) {
            Text(BumpSoccerDuelText.peopleHeading)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(CheckTheme.secondaryText)
            // 〔GGL〕 내가 막혔으면 사람 칸 머리 아래 자물쇠 + 까닭 한 줄(언덕 1:1 로비와 같은 자리 · 새 카드를 세우지 않는다 — 칸 높이 예산).
            if let lock = myLockReason {
                BumpSoccerDuelLockLine(reason: lock)
            }
            if people.isEmpty {
                Text(store.lobbyLoadFailed ? BumpSoccerDuelText.checkConnection : BumpSoccerDuelText.noPeople)
                    .font(.system(size: 11.5))
                    .foregroundStyle(CheckTheme.secondaryText)
            }
            if clipsListInsteadOfScroll {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(people) { person in personRow(person) }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .clipped()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(people) { person in personRow(person) }
                    }
                }
            }
        }
    }

    private func personRow(_ person: BumpSoccerDuelUserRow) -> some View {
        HStack(spacing: 8) {
            CheckAvatarView(name: person.name, userID: person.id, avatarURL: person.avatarUrl.flatMap(URL.init(string:)), size: 24,
                            characterHint: person.character)
            Text(person.name)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
            if let tag = Self.tag(for: person) {
                Text(tag)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(CheckTheme.secondaryText)
                    .padding(.horizontal, 5).frame(height: 16)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            smallButton(BumpSoccerDuelText.challenge, prominent: true,
                        enabled: Self.canChallenge(person, store: store, myLock: myLockReason)) {
                Task { await store.challenge(userID: person.id) }
            }
        }
        .frame(height: 28)
        // 〔GGL §6-1〕 이 게임을 못 하는 사람 줄은 흐리게(다른 게임 로비 · 아이폰과 같은 0.55). 스토어가 이미 맨 뒤로 보냈다.
        .opacity(Self.rowOpacity(person))
    }

    /// [신청]이 켜지는가 — 사람(`canBeChallenged` — 〔GGL〕 '이 게임 못 함'은 거짓) · 보낸 신청 없음 · 일 없음 · 판 맞음 · 〔GGL〕 내가 막히지 않음.
    static func canChallenge(_ person: BumpSoccerDuelUserRow, store: BumpSoccerDuelStore, myLock: String?) -> Bool {
        person.canBeChallenged && store.outgoing == nil && !store.isWorking && !store.updateRequired && myLock == nil
    }

    /// 〔GGL §6-1〕 줄 불투명도 — 막힌 사람 0.55(`MiniGameLockBadge.lockedOpacity`), 그 밖 1.
    static func rowOpacity(_ person: BumpSoccerDuelUserRow) -> Double { person.isGameBlocked ? MiniGameLockBadge.lockedOpacity : 1 }

    /// 〔GGL §4-3〕 받은 신청 카드의 까닭 — 수락이 `game_blocked` 로 거절됐거나(코어 `inviteBlockReason`) 내 그룹이 막았으면 한 줄.
    /// 있으면 그 카드는 자물쇠 + 까닭을 보이고 [수락]을 빼 [거절]만 남긴다. nil 이면 지금과 같다.
    static func inviteBlockReason(_ row: BumpSoccerDuelInviteRow, store: BumpSoccerDuelStore, myLock: String?) -> String? {
        store.inviteBlockReason(row.matchId) ?? myLock
    }

    /// 사람 줄 꼬리표(못 하는 까닭 하나). 〔GGL §6-1〕 그룹 게임 막기로 못 하는 사람이 맨 앞 — 그룹 이름 · 까닭 없이 '이 게임 못 함'
    /// (공용 글표 — 언덕 1:1 로비 · 아이폰 · 안드로이드와 같은 글).
    static func tag(for person: BumpSoccerDuelUserRow) -> String? {
        if person.isGameBlocked { return BumpSoccerDuelText.cannotPlay }
        if !(person.capable ?? false) { return BumpSoccerDuelText.outdated }
        if person.inMatch == true { return BumpSoccerDuelText.inMatch }
        if person.focusMode == true { return BumpSoccerDuelText.focused }
        if person.isWorking == true { return BumpSoccerDuelText.working }
        return nil
    }

    private func incomingRow(_ row: BumpSoccerDuelInviteRow) -> some View {
        let blockReason = Self.inviteBlockReason(row, store: store, myLock: myLockReason)
        return HStack(spacing: 8) {
            CheckAvatarView(name: BumpSoccerDuelText.displayName(row.from?.displayName), userID: row.from?.id,
                            avatarURL: row.from?.avatarUrl.flatMap(URL.init(string:)), size: 26, characterHint: row.from?.character)
            VStack(alignment: .leading, spacing: 1) {
                Text(BumpSoccerDuelText.displayName(row.from?.displayName))
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                if let blockReason {
                    // 〔GGL §4-3〕 둘째 줄이 자물쇠 + 까닭(카드 높이 그대로 — 로비 칸 높이 예산) · 단추는 [거절]만.
                    BumpSoccerDuelLockLine(reason: blockReason, fontSize: 10)
                } else {
                    Text(BumpSoccerDuelText.incomingHeading + " · " + BumpSoccerDuelText.stake(row.stake))
                        .font(.system(size: 10))
                        .foregroundStyle(CheckTheme.secondaryText)
                }
            }
            Spacer(minLength: 0)
            if blockReason == nil {
                if row.matchesThisApp {
                    smallButton(BumpSoccerDuelText.accept, prominent: true, enabled: !store.isWorking && !store.updateRequired) {
                        Task { await store.respond(matchID: row.matchId, accept: true) }
                    }
                } else {
                    Text(BumpSoccerDuelText.outdated).font(.system(size: 10)).foregroundStyle(CheckTheme.pending)
                }
            }
            smallButton(BumpSoccerDuelText.decline, prominent: false, enabled: !store.isWorking) {
                Task { await store.respond(matchID: row.matchId, accept: false) }
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(BumpSoccerInk.me.opacity(0.14)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(BumpSoccerInk.me.opacity(0.45), lineWidth: 1))
    }

    private func outgoingRow(_ out: BumpSoccerDuelInviteRow) -> some View {
        HStack(spacing: 8) {
            CheckAvatarView(name: BumpSoccerDuelText.displayName(out.to?.displayName), userID: out.to?.id,
                            avatarURL: out.to?.avatarUrl.flatMap(URL.init(string:)), size: 24, characterHint: out.to?.character)
            Text(BumpSoccerDuelText.waitingFor(BumpSoccerDuelText.displayName(out.to?.displayName)))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
            Spacer(minLength: 0)
            smallButton(BumpSoccerDuelText.cancel, prominent: false, enabled: !store.isWorking) {
                Task { await store.cancelChallenge() }
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.05)))
    }

    private var recordLine: some View {
        HStack {
            Text(BumpSoccerDuelText.recordHeading)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(CheckTheme.secondaryText)
            Spacer(minLength: 0)
            if let me = store.lobby?.me, let wins = me.wins {
                Text(BumpSoccerDuelText.record(wins: wins, losses: me.losses ?? 0, draws: me.draws ?? 0)
                     + (store.ranking?.me?.rank.map { " · \($0)등" } ?? ""))
                    .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(CheckTheme.primaryText)
            }
        }
        .task { await store.loadRanking() }
    }

    private func smallButton(_ title: String, prominent: Bool, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(prominent ? Color.white : CheckTheme.primaryText)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Capsule().fill(prominent ? BumpSoccerInk.me.opacity(enabled ? 0.9 : 0.35) : Color.white.opacity(0.10)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// 〔GGL〕 자물쇠 + 까닭 한 줄(로비 사람 칸 머리 아래 · 받은 신청 카드 둘째 줄). 색은 `CheckTheme` 만 — 어두운 · 밝은 모드가 색만 다르다.
struct BumpSoccerDuelLockLine: View {
    let reason: String
    var fontSize: CGFloat = 11

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "lock.fill").font(.system(size: fontSize - 1, weight: .bold))
            Text(reason).font(.system(size: fontSize, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.85)
        }
        .foregroundStyle(CheckTheme.secondaryText)
        .accessibilityElement(children: .combine)
    }
}

/// 판돈 고르기 줄(서버가 둘 이상 줄 때만 — 처음엔 [0] 하나라 안 보인다).
struct BumpSoccerDuelStakeRow: View {
    let options: [Int]
    @Binding var selection: Int

    var body: some View {
        HStack(spacing: 6) {
            Text(BumpSoccerDuelText.stakeHeading).font(.system(size: 11, weight: .semibold)).foregroundStyle(CheckTheme.secondaryText)
            ForEach(options, id: \.self) { option in
                let picked = option == selection
                Button { selection = option } label: {
                    Text(BumpSoccerDuelText.stake(option))
                        .font(.system(size: 11, weight: picked ? .bold : .medium))
                        .foregroundStyle(picked ? Color.white : CheckTheme.secondaryText)
                        .frame(maxWidth: .infinity).frame(height: 24)
                        .background(Capsule().fill(picked ? BumpSoccerInk.me.opacity(0.85) : Color.white.opacity(0.07)))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 판 화면

struct BumpSoccerDuelMatchView: View {
    @Bindable var store: BumpSoccerDuelStore
    let me: ChessPlayerFace
    let art: BumpSoccerArt
    let players: BumpSoccerPlayers
    var frameRateMonitor: MiniGameFrameRateMonitor?
    @State private var confirmsResign = false

    var body: some View {
        let layout = BumpSoccerWindowLayout.self
        let match = store.match
        let finished = match?.isFinished ?? false
        let unknown = store.scoreUnknown
        HStack(alignment: .top, spacing: layout.columnSpacing) {
            VStack(spacing: layout.sideSpacing) {
                BumpSoccerSideCard(caption: BumpSoccerDuelText.me, badge: nil,
                                   face: CheckMascotAssets.image(for: .neutral, characterID: me.characterID),
                                   name: me.name, ink: BumpSoccerInk.me,
                                   goals: unknown ? nil : finished ? (match?.myFinalGoals ?? store.myGoals) : store.myGoals, art: art)
                leftAction
            }
            .frame(width: layout.sideColumnWidth)
            VStack(spacing: 0) {
                BumpSoccerDuelStage(store: store, art: art, players: players, frameRateMonitor: frameRateMonitor)
                // 판 아래 줄은 비운다 — 조작 안내는 오른쪽 아래 칸 하나(12-07 K5 · 같은 글 두 번 금지). 캔버스 자리는 연습과 같다.
                Color.clear.frame(width: layout.canvasSize.width, height: layout.controlRowHeight)
            }
            VStack(spacing: layout.sideSpacing) {
                // 상대 카드 작은 글자 = 상대 기기(RULES §2.10). '1:1' 은 머리 칩 · 캔버스 칩에 이미 있다.
                BumpSoccerSideCard(caption: BumpSoccerDuelText.opponentHeading, badge: BumpSoccerDuelText.platformBadge(match?.opponentPlatform),
                                   face: CheckMascotAssets.image(for: .neutral,
                                                                  characterID: match?.opponentCharacter ?? CharacterCatalog.builtInAingID),
                                   name: match?.opponentName ?? BumpSoccerDuelText.someone, ink: BumpSoccerInk.opponent,
                                   goals: unknown ? nil : finished ? (match?.theirFinalGoals ?? store.theirGoals) : store.theirGoals, art: art)
                rightAction
            }
            .frame(width: layout.sideColumnWidth)
        }
        .alert(BumpSoccerDuelText.resignConfirm, isPresented: $confirmsResign) {
            Button(BumpSoccerDuelText.resign, role: .destructive) { Task { await store.resign() } }
            Button(BumpSoccerDuelText.cancel, role: .cancel) {}
        }
    }

    @ViewBuilder
    private var leftAction: some View {
        if store.match?.isFinished == true {
            BumpSoccerActionButton(title: BumpSoccerDuelText.rematch, systemImage: "arrow.counterclockwise",
                                   tint: CheckTheme.accent, prominent: true,
                                   enabled: store.resultUnlocked && !(store.match?.opponentID.isEmpty ?? true)) {
                Task { await store.rematch() }
            }
        } else {
            // 결승 보고 뒤(결과 기다림) · 다른 기기 판에서는 기권을 끈다.
            BumpSoccerActionButton(title: BumpSoccerDuelText.resign, systemImage: "flag.fill",
                                   tint: CheckTheme.offWork, prominent: false,
                                   enabled: store.canResign) {
                confirmsResign = true
            }
        }
    }

    @ViewBuilder
    private var rightAction: some View {
        if store.match?.isFinished == true {
            BumpSoccerActionButton(title: BumpSoccerDuelText.backToLobby, systemImage: "chevron.left",
                                   tint: CheckTheme.offWork, prominent: false, enabled: store.resultUnlocked) {
                store.leaveResult()
            }
        } else {
            BumpSoccerDuelControlBox()
        }
    }
}

/// 1:1 판 중 오른쪽 아래 칸 — 연습 판과 같은 조작 안내(키 모양 · 정지 없음, 12-07 K5). 판돈 · '1:1' 은 머리 칩에만 있다.
struct BumpSoccerDuelControlBox: View {
    var body: some View {
        BumpSoccerKeyGuide(showsPause: false, spacing: 4)
            .frame(maxWidth: .infinity)
            .frame(height: BumpSoccerWindowLayout.actionRowHeight)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.03)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(CheckTheme.border, lineWidth: 1))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(BumpSoccerDuelText.controlsLine)
    }
}

/// 판 캔버스(344×356) — 단계마다 그림 + 덮개. **잎 뷰**: 판 루프(`store.pump`)를 화면 틱에서 부르는 곳은 여기 하나다.
struct BumpSoccerDuelStage: View {
    let store: BumpSoccerDuelStore
    let art: BumpSoccerArt
    let players: BumpSoccerPlayers
    var frameRateMonitor: MiniGameFrameRateMonitor?

    var body: some View {
        let screen = store.screen
        let live = screen == .countdown || screen == .playing
        let backdrop = store.match?.backdrop ?? .dusk
        let sprites = art.sprites(for: backdrop)
        let hz = (frameRateMonitor ?? MiniGameFrameRateMonitor.shared).refreshHz
        TimelineView(.animation(minimumInterval: MiniGameFrameRate.minimumInterval(forRefreshRate: hz), paused: !live)) { context in
            Canvas(rendersAsynchronously: false) { ctx, size in
                BumpSoccerPainter.paint(Self.scene(store: store, now: store.uptime()), sprites: sprites, players: players, in: ctx, size: size)
            }
            .onChange(of: context.date) { _, _ in
                if live { store.pump(now: store.uptime()) }
            }
        }
        .frame(width: BumpSoccerWindowLayout.canvasSize.width, height: BumpSoccerWindowLayout.canvasSize.height)
        .overlay { BumpSoccerDuelCover(store: store) }
        .bumpSoccerCanvasFrame()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(BumpSoccerPracticeText.canvasAccessibility)
    }

    /// 지금 그릴 장면 한 장(시험 · 렌더도 이것을 부른다).
    @MainActor
    static func scene(store: BumpSoccerDuelStore, now: TimeInterval) -> BumpSoccerScene {
        guard let match = store.match else { return BumpSoccerScene(backdrop: .dusk, pose: kickoffPose) }
        var scene: BumpSoccerScene
        if let picture = store.picture(at: now) {
            scene = BumpSoccerScene(duel: picture, opponentName: match.opponentName)
        } else {
            scene = BumpSoccerScene(backdrop: match.backdrop, pose: kickoffPose)
            scene.chipText = BumpSoccerNoticeText.duelChip
            scene.phase = .live
            // 판이 서기 전 시계 = 그 판 규칙의 판 시간(12-08 · 검토: 늘 '1:00' 이었다). 머리 글(`rulesLine`)과 같은 판 행 규칙 값에서,
            // 킥오프 엔진이 걸음 0 에 보일 시계 그대로 — 서버가 판 시간을 바꾸면 두 숫자가 같이 바뀐다.
            scene.clockText = BumpSoccerScene.clock(seconds: kickoffSecondsLeft(match.rules?.engineRules ?? .duel), golden: false)
            if store.scoreUnknown {
                // 최종 보고 뒤 다시 켠 앱 · 다른 기기 판 — 판은 시작됐는데 점수 · 남은 시간을 모른다(12-07 K5: '0:0 · 1:00' 대신 '—').
                scene.scoreUnknown = true
                scene.clockText = BumpSoccerDuelText.unknownScore
            } else if match.isFinished, match.startAtServerMs != nil, let mine = match.myFinalGoals, let theirs = match.theirFinalGoals {
                // 세션 없이 받은 결과(다시 켠 앱 · 다른 기기 판) — 점수판은 서버 점수, 남은 시간은 모른다(검토 12-07: '0:0 · 1:00' 으로 돌아갔다).
                scene.myGoals = mine
                scene.theirGoals = theirs
                scene.clockText = BumpSoccerDuelText.unknownScore
            }
        }
        if match.isFinished {
            scene.goal = nil
            scene.countdownDigit = nil
            scene.showsMeMarker = false
            let outcome = match.outcome ?? .draw
            let reason = BumpSoccerNoticeText.endReason(match.endReason, outcome: match.outcome, meReady: match.meReady,
                                                         opponentReady: match.opponentReady, stake: match.stake,
                                                         resignReason: match.endNote, rules: match.rules?.engineRules ?? .duel)
            let mine = match.myFinalGoals ?? store.myGoals
            let theirs = match.theirFinalGoals ?? store.theirGoals
            let delta = match.rubyDelta ?? 0
            let footnote = BumpSoccerDuelText.resultFootnote(isVoid: match.isVoid, stake: match.stake, delta: delta)
            // 판이 열리지 않은 끝(준비 안 함 · 느린 연결)은 점수 줄을 숨긴다(12-08 · 아이폰 `hidesScore` 와 같다 — RULES §2.13
            // '준비 안 함이면 점수 줄을 숨긴다'). 0 : 0 은 둔 적 없는 판의 점수다.
            scene.result = BumpSoccerScene.Result(outcome: outcome, mine: mine, theirs: theirs, reason: reason, footnote: footnote,
                                                  headline: match.isVoid ? BumpSoccerDuelText.voidHeadline : nil,
                                                  theirsCaption: BumpSoccerDuelText.opponentShort, scoreUnknown: store.scoreUnknown,
                                                  hidesScore: Self.hidesScore(match.endReason))
        }
        return scene
    }

    /// 결과 카드 점수 줄을 숨기는 끝 — 판이 열리지 않았다(준비 안 함 `no_show` · 느린 연결 `slow_link`). 아이폰
    /// `GamesSoccerMatchModel.hidesScore` 와 같은 둘.
    static func hidesScore(_ reason: BumpSoccerEndReason?) -> Bool {
        reason == .noShow || reason == .slowLink
    }

    /// 킥오프 자리(판이 서기 전 · 판 없이 끝난 판의 배경).
    static var kickoffPose: BumpSoccerPose { BumpSoccerPose(BumpSoccerGame(rules: .practice)) }

    /// 그 규칙으로 막 선 판(걸음 0)의 남은 초 — 판 중 시계와 같은 셈(올림).
    static func kickoffSecondsLeft(_ rules: BumpSoccerRules) -> Int64 { BumpSoccerGame(rules: rules).secondsLeft }
}

/// 작은 돌아가는 고리 — `ProgressView` 는 오프스크린 그림(ImageRenderer)에 금지 표시로 그려져 렌더 확인이 안 된다. 기다림 카드가
/// 떠 있는 몇 초 동안만 30Hz 로 돈다.
struct BumpSoccerDuelSpinner: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1)
            Circle()
                .trim(from: 0.08, to: 0.78)
                .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                .frame(width: 16, height: 16)
                .rotationEffect(.degrees(turn * 360))
        }
        .frame(width: 20, height: 20)
    }
}

/// 캔버스 위 덮개 — 준비 · 느린 연결 · 가림막 · 결과 확인 중 · 다른 기기.
struct BumpSoccerDuelCover: View {
    @Bindable var store: BumpSoccerDuelStore

    var body: some View {
        switch store.screen {
        case .lobby, .finished:
            EmptyView()
        case .waiting:
            centerCard {
                BumpSoccerDuelSpinner()
                Text(waitingLine)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.white)
                if let subline = BumpSoccerDuelText.waitingSubline(store.match) {
                    Text(subline)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.7))
                }
            }
        case .slowLink:
            BumpSoccerDuelSlowCard(store: store)
        case .countdown, .playing:
            ZStack {
                if store.waitLevel == .curtain {
                    BumpSoccerDuelCurtain(store: store)
                } else if store.waitLevel == .hint {
                    VStack {
                        Text(BumpSoccerDuelText.curtainHint)
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 10).frame(height: 22)
                            .background(Capsule().fill(Color.black.opacity(0.55)))
                            .padding(.top, 52)
                        Spacer()
                    }
                }
                if store.finalSent, store.match?.isFinished == false {
                    VStack {
                        Spacer()
                        Text(BumpSoccerDuelText.resultChecking)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 14).frame(height: 28)
                            .background(Capsule().fill(Color.black.opacity(0.6)))
                            .padding(.bottom, 26)
                    }
                }
            }
        }
    }

    private var waitingLine: String { BumpSoccerDuelText.waitingLine(store.match) }

    private func centerCard(@ViewBuilder _ content: () -> some View) -> some View {
        ZStack {
            Rectangle().fill(BumpSoccerInk.dim.opacity(0.55))
            VStack(spacing: 8, content: content)
                .padding(.horizontal, 20).padding(.vertical, 16)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(BumpSoccerInk.navy.opacity(0.92)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(BumpSoccerInk.me.opacity(0.5), lineWidth: 1))
        }
    }
}

/// 두 화면 같이 멈춤 가림막(되감기 세션이 1.5초 넘게 상대 장을 못 받음 — NET §2.9). 'N초' 는 남은 자리 비움(서버 `away_left_ms` 와
/// 세션 어림 중 작은 쪽) · 0 이면 '판정 중…'. 불투명에 가깝게 — 멈춘 판을 보며 키를 누르지 않게(누름은 L1 이 버린다).
struct BumpSoccerDuelCurtain: View {
    let store: BumpSoccerDuelStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let seconds = store.curtainSeconds(at: store.uptime())
            ZStack {
                Rectangle().fill(CheckTheme.panel.opacity(0.92))
                VStack(spacing: 8) {
                    Image(systemName: store.curtainIsMine ? "wifi.exclamationmark" : "hourglass")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(CheckTheme.pending)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(CheckTheme.pending.opacity(0.16)))
                    if seconds > 0 {
                        Text(BumpSoccerDuelText.curtainTitle(mine: store.curtainIsMine))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(CheckTheme.primaryText)
                        Text("\(seconds)")
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(CheckTheme.pending)
                        Text(BumpSoccerDuelText.curtainBudget)
                            .font(.system(size: 10.5))
                            .foregroundStyle(CheckTheme.secondaryText)
                    } else {
                        Text(BumpSoccerDuelText.judging)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(CheckTheme.primaryText)
                    }
                    Text("\(store.myGoals) : \(store.theirGoals)")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(CheckTheme.secondaryText)
                }
            }
        }
    }
}

/// 느린 연결 카드(계약 §6-3) — 둘 다 [계속]이어야 시작. 마감까지 세고, 상대 칸은 '고르는 중' · '계속을 눌렀어요'.
struct BumpSoccerDuelSlowCard: View {
    @Bindable var store: BumpSoccerDuelStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let slow = store.match?.slowLink
            let answered = slow?.me != nil || store.slowAnswer != nil
            ZStack {
                Rectangle().fill(BumpSoccerInk.dim.opacity(0.6))
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "tortoise.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(CheckTheme.pending)
                        Text(BumpSoccerDuelText.slowTitle).font(.system(size: 16, weight: .heavy)).foregroundStyle(Color.white)
                        Spacer(minLength: 0)
                        // 잰 왕복이 있을 때만 'ms' · 메아리가 한 번도 없었으면 '응답이 없어요'(12-08).
                        if let rtt = BumpSoccerDuelText.slowRTTLine(slow?.rttMs ?? store.readyRTTMs) {
                            Text(rtt).font(.system(size: 10, weight: .semibold).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.65))
                        }
                    }
                    Text(BumpSoccerDuelText.slowBody)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Text(BumpSoccerDuelText.opponentHeading).font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.6))
                        Text(opponentLine(slow?.opponent))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(slow?.opponent == "ok" ? BumpSoccerInk.win : Color.white.opacity(0.85))
                    }
                    if answered {
                        Text(myLine(slow?.me, pending: store.slowAnswer))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(BumpSoccerInk.me)
                            .frame(maxWidth: .infinity).frame(height: 30)
                    } else {
                        HStack(spacing: 8) {
                            button(BumpSoccerDuelText.slowQuit, prominent: false) { store.answerSlowLink(continuePlay: false) }
                            button(BumpSoccerDuelText.slowContinue, prominent: true) { store.answerSlowLink(continuePlay: true) }
                        }
                    }
                    if let deadline = slow?.deadlineMs {
                        let left = Int(((deadline - store.estimatedServerNowMs) / 1000).rounded(.up))
                        Text(BumpSoccerDuelText.slowDeadline(left))
                            .font(.system(size: 10.5).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(0.6))
                    }
                }
                .padding(16)
                .frame(width: 296)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(BumpSoccerInk.navy.opacity(0.95)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(CheckTheme.pending.opacity(0.6), lineWidth: 1))
            }
        }
    }

    private func opponentLine(_ value: String?) -> String {
        switch value {
        case "ok": BumpSoccerDuelText.slowOpponentContinued
        case "no": BumpSoccerDuelText.slowOpponentQuit
        default: BumpSoccerDuelText.slowOpponentPicking
        }
    }

    private func myLine(_ server: String?, pending: Bool?) -> String {
        if server == "no" || pending == false { return BumpSoccerDuelText.slowQuit }
        return BumpSoccerDuelText.slowMineContinued
    }

    private func button(_ title: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(prominent ? Color.white : CheckTheme.primaryText)
                .frame(maxWidth: .infinity).frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(prominent ? BumpSoccerInk.me.opacity(0.9) : Color.white.opacity(0.10)))
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 장면(1:1)

extension BumpSoccerScene {
    /// 1:1 그림 재료 → 그릴 거리. 칩 '1:1' · 시작 연출 띠 '○○님과 1:1'.
    init(duel picture: BumpSoccerDuelPicture, opponentName: String) {
        self.init(backdrop: picture.backdrop, pose: picture.pose)
        ballVX = picture.ballVX
        ballVY = picture.ballVY
        leftKicking = picture.leftKicking
        rightKicking = picture.rightKicking
        leftAirborne = picture.leftAirborne
        rightAirborne = picture.rightAirborne
        tick = picture.tick
        phase = picture.phase
        phaseLeft = picture.phaseLeft
        introTicks = picture.introTicks
        goal = picture.goal.map { Goal(scorer: $0.scorer, own: $0.own, since: $0.since) }
        goldenSince = picture.goldenSince
        effects = picture.effects
        myGoals = picture.myGoals
        theirGoals = picture.theirGoals
        clockIsGolden = picture.golden
        clockText = Self.clock(seconds: picture.secondsLeft, golden: picture.golden)
        chipText = BumpSoccerNoticeText.duelChip
        introCaption = BumpSoccerDuelText.introCaption(opponentName)
        showsMeMarker = picture.showsMeMarker
        countdownDigit = picture.countdownDigit
    }
}

// MARK: - 키(1:1)

extension BumpSoccerDuelStore {
    /// 키 명령 하나(`BumpSoccerKeyRule`) → 1:1 입력. esc 는 1:1 에 없다(정지 없음 — 삼키기만).
    func apply(_ command: BumpSoccerKeyRule.Command) {
        switch command {
        case .press(let control, let code):
            switch control {
            case .left: setHeld(left: true, keyCode: code, down: true)
            case .right: setHeld(left: false, keyCode: code, down: true)
            case .jump: pressJump()
            case .kick: pressKick()
            case .escape: break
            }
        case .release(let control, let code):
            switch control {
            case .left: setHeld(left: true, keyCode: code, down: false)
            case .right: setHeld(left: false, keyCode: code, down: false)
            case .jump, .kick, .escape: break
            }
        }
    }
}
