import SwiftUI
import CheckCore

// MARK: - 1:1 알까기 창 루트(SPEC v1.1 §5 · 맥 0.4.7 대기창 한 모양)
//
// `CheckAlkkagiWindowController` 가 담는 화면이다. 두 단계다(`.duelWindowStage` — 판이 서면 창이 판 크기로 바뀐다):
//   · **대기창**(0.4.7 — 820×600 · 머리 52 · 두 칸, 인계 `HANDOFF-0407-lobby.md` §3 · §10): 왼쪽 칸 = 나(그림 띠 · 받은 신청 ·
//     보낸 신청 · 연습하기), 오른쪽 칸 = 상대(기다리는 방 · 상대 고르기 · 지금 대결 중 · 알까기 순위). 판돈 · 규칙 · 방 만들기는 머리
//     아래로 내려오는 시트 하나(§5-1 · §5-2), 안내 · 거절 글은 창 아래 알림 하나(§4 알림)다.
//   · **판**(지금 화면 · 지금 크기 1240×700 그대로): 판(`AlkkagiGameView` — 판 그림·손맛 그대로, 오른쪽 열은 §5.5) → 결과(§5.6),
//     남의 판 관전(§5.7 — 판 머리글 + 관전 화면), 그리고 연습 판(한 맥 둘이).
// 상태·동작은 전부 `AlkkagiOnlineStore`(CheckCore)에 있고 여기는 **그리기와 탭 전달**만 한다.
//
// 이 화면이 지키는 약속(뒤집기 `ReversiPanel` 과 같다):
//   · **보임 통지는 창 컨트롤러만 한다**(DF#46). 패널이 `onAppear`/`onDisappear` 로 `windowDidShow`/`windowDidHide` 를 부르면
//     로비↔판 전환마다 불려 `isWindowVisible` 이 거짓으로 남을 수 있다 — 그 일은 창의 show/최소화/되살림/닫기 통지가 한다.
//   · Picker/Menu/TextField 를 쓰지 않는다(ImageRenderer 가 못 그린다). 시트 · 덮개는 **한 번에 하나**(규칙 → 판돈 → 방 만들기).
//   · 창 루트 짝: 말풍선 층(`.checkTooltipLayer()`) + 사람 아바타 캐릭터 표(`.appUserAvatarCharacters(from: safety)`).
//   · 독립 실행기(§5.10)는 이 파일을 빌드하지 않는다(로컬 연습만).

struct AlkkagiOnlinePanel: View {
    @Bindable var store: AlkkagiOnlineStore
    /// 사람 아바타의 캐릭터 한 표를 읽는 곳(앱 배선이 `WorkTimerStore` 를 넘긴다 — T).
    var safety: WorkTimerStore? = nil
    /// 창 컨트롤러가 넣는 주사율 감시 — 판 화면(`AlkkagiGameView`)에 그대로 넘긴다.
    var frameRateMonitor: MiniGameFrameRateMonitor?
    /// 스냅샷 전용: 목록을 ScrollView 대신 클립으로 그린다(ImageRenderer 는 ScrollView 안을 못 그린다). 앱은 false.
    /// 대기창에서는 칸 · 시트를 잘라 그리고, 창 단계를 창에 알리지 않으며(창이 없다), 렌더 그림에 신호등 세 점을 그린다.
    var clipsOverflowInsteadOfScroll: Bool = false
    /// 스냅샷 전용: 판돈 시트를 이 상대에게 띄운 채로 그린다. 앱은 nil.
    var previewStakeTarget: AlkkagiLobbyUser? = nil
    /// 스냅샷 전용: 규칙 시트(대기창) · 규칙 덮개(관전 판)를 띄운 채로 그린다. 앱은 false.
    var previewRules: Bool = false
    /// 스냅샷 전용: 판 [기권] 자리를 확인 상태로 그린다. 앱은 false.
    var previewConfirmResign: Bool = false
    /// 스냅샷 전용: 판 화면 모델(렌더 시험이 `attachOnline` 을 미리 붙여 넣는다 — ImageRenderer 는 onAppear 를 믿을 수 없다).
    var previewModel: AlkkagiLocalModel? = nil
    /// 스냅샷 전용: 사람 아바타 캐릭터 표(길건너 `previewCharacters` 꼴). 앱은 nil — `.appUserAvatarCharacters(from: safety)` 가 표를 건다.
    var previewCharacters: AppUserCharacterDirectory? = nil
    /// 처음 한 번 따라 하기 · 손 안내 횟수를 기억할 곳(앱 = `.standard`). 시험은 시험 전용 스위트를 넣는다.
    var guideDefaults: UserDefaults? = .standard
    /// 스냅샷 전용: 따라 하기 카드를 띄운 채(true) · 안 띄운 채(false)로 그린다. nil = 앱 규칙(처음 한 번).
    /// 스냅숏(`clipsOverflowInsteadOfScroll`)은 nil 이어도 띄우지 않는다 — 기존 로비 렌더가 카드에 가리지 않게.
    var previewCoach: Bool? = nil

    @State private var showsPractice = false
    @State private var rulesVisible = false
    /// 따라 하기를 이 창에서 닫았다(저장은 `guideDefaults` 에도 — 다음 창부터는 안 뜬다).
    @State private var coachDismissed = false
    /// 규칙 시트의 '처음 하는 알까기'로 따라 하기를 다시 열었다(책 단추에서 — 인계 §5-2 '알까기 코치는 이 단추에서').
    @State private var coachRequested = false
    /// [도전]을 누른 상대 — 판돈 시트가 이 값으로 열린다. nil 이면 닫혀 있다.
    @State private var stakeTarget: AlkkagiLobbyUser?
    /// 기다리는 방 '+ 방 만들기' 시트.
    @State private var creatingRoom = false

    private var activeStakeTarget: AlkkagiLobbyUser? { stakeTarget ?? previewStakeTarget }

    /// 대기창 단계인가 — 판 · 연습 · 관전이 아니면 대기창이다(`board` 와 같은 갈래).
    private var showsLobby: Bool { store.state == nil && !showsPractice && store.watched == nil }

    /// 처음 한 번 따라 하기(대표 #d_cjxnVZpLHWw5 C안): 로비가 보일 때만(판 · 연습 · 관전 중엔 시간이 흐르니 안 띄운다).
    /// 책 단추 → 규칙 시트 → '처음 하는 알까기'로 다시 열 수도 있다.
    private var showsCoach: Bool {
        if coachRequested && showsLobby { return true }
        return AlkkagiFirstTimeCoach.shows(lobbyVisible: showsLobby,
                                           preview: previewCoach, snapshot: clipsOverflowInsteadOfScroll,
                                           dismissed: coachDismissed, defaults: guideDefaults)
    }

    private func dismissCoach() {
        coachDismissed = true
        coachRequested = false
        if let guideDefaults { AlkkagiFirstTimeCoach.markSeen(guideDefaults) }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Group { if showsLobby { lobby } else { board } }
                .modifier(AlkkagiPreviewCharacters(directory: previewCharacters))
            // 따라 하기는 대기창 위 창 전체에 한 장(지금 그대로 — 시간이 흐르지 않는 곳).
            if showsCoach {
                AlkkagiFirstTimeCoachCard(onDone: dismissCoach)
                    .frame(width: DuelLobbyLayout.contentSize.width, height: DuelLobbyLayout.contentSize.height)
            }
        }
        // 창 단계 — 대기창 820×600 ↔ 판 1240×700(인계 §2). 렌더 시험(클립 갈래)은 창이 없으니 알리지 않는다.
        .duelWindowStage(showsLobby ? .lobby : .board(BoardGameLayout.contentSize), isActive: !clipsOverflowInsteadOfScroll)
        // 툴팁 말풍선 레이어 — 창 루트 하나(두 단계 모두의 바깥 · 어느 칸 클립에도 안 잘린다).
        .checkTooltipLayer()
        // 사람 아바타의 캐릭터 한 표. nil 이면 빈 표 = 모르는 사람은 착용값·그마저 없으면 이니셜.
        .appUserAvatarCharacters(from: safety)
        .onChange(of: store.state?.id) { _, id in
            // 판이 시작되면 로비가 사라진다 — 열려 있던 시트를 들고 있으면 로비로 돌아올 때 되살아난다.
            stakeTarget = nil
            creatingRoom = false
            if id != nil { showsPractice = false }
        }
    }

    // MARK: 대기창

    private var lobby: some View {
        let clips = clipsOverflowInsteadOfScroll
        return DuelLobbyFrame(
            title: AlkkagiText.title,
            onRules: { rulesVisible = true },
            notice: lobbyNotice,
            sheet: lobbySheet,
            onDismissSheet: dismissLobbySheet,
            scrolls: !clips,
            drawsWindowDots: clips,
            noticeStays: clips
        ) {
            AlkkagiLobbyMine(store: store, onPractice: { showsPractice = true })
        } right: {
            AlkkagiLobbyOthers(store: store, loadsRooms: !clips,
                               onChallenge: { stakeTarget = $0 }, onCreateRoom: { creatingRoom = true })
        }
    }

    /// 창 아래 알림 하나 — 알까기 안내 먼저(같은 그룹 막힘은 경고), 없으면 방 칸 안내(인계 §4 알림 · §6).
    private var lobbyNotice: DuelLobbyNotice? {
        if let text = store.notice {
            return DuelLobbyNotice(text: text, kind: AlkkagiText.isGameBlockedNotice(text) ? .warning : .info)
        }
        return DuelRoomsSection.notice()
    }

    /// 떠 있는 시트 하나 — 규칙 · 판돈 · 방 만들기(한 번에 하나 · 규칙이 앞 — 옛 덮개 차례 그대로).
    private var lobbySheet: AnyView? {
        let scrolls = !clipsOverflowInsteadOfScroll
        if rulesVisible || previewRules {
            return AnyView(AlkkagiRulesSheet(scrolls: scrolls, onClose: { rulesVisible = false }, onCoach: {
                rulesVisible = false
                coachRequested = true
            }))
        }
        if let target = activeStakeTarget {
            return AnyView(AlkkagiStakeSheet(store: store, target: target, scrolls: scrolls, onClose: { stakeTarget = nil }))
        }
        if creatingRoom, let rooms = DuelRoomsHub.store {
            return AnyView(DuelCreateRoomSheet(store: rooms, game: .alkkagi, scrolls: scrolls, onClose: { creatingRoom = false }))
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

    // MARK: 판(대국 · 결과 · 관전 · 연습)

    /// 판 화면 — 0.4.7 대기창 범위 밖이라 지금 화면 · 지금 크기(1240×700) 그대로다.
    private var board: some View {
        ZStack(alignment: .topLeading) {
            boardContent
            // 관전 판 머리 [규칙] 덮개(지금 그대로). 대기창의 규칙은 시트다.
            if rulesVisible || previewRules {
                AlkkagiRulesPrompt(onClose: { rulesVisible = false })
            }
        }
        .frame(width: BoardGameLayout.contentSize.width, height: BoardGameLayout.contentSize.height,
               alignment: .topLeading)
        .background(CheckTheme.background)
        .foregroundStyle(CheckTheme.primaryText)
    }

    @ViewBuilder
    private var boardContent: some View {
        if showsPractice {
            paced(AlkkagiGameView(onReturn: { showsPractice = false }))
        } else if store.state != nil {
            paced(gameView)
        } else if let watched = store.watched {
            // 관전은 판 단계다 — 판 머리글 아래 관전 화면(다수 4/4 — §5.7).
            VStack(alignment: .leading, spacing: ReversiWindowLayout.headerSpacing) {
                AlkkagiBoardHeader(store: store, onRules: { rulesVisible = true })
                    .frame(height: ReversiWindowLayout.headerHeight)
                AlkkagiSpectateView(store: store, watch: watched)
                    .frame(width: ReversiWindowLayout.innerSize.width, height: ReversiWindowLayout.bodyHeight,
                           alignment: .topLeading)
            }
            .padding(ReversiWindowLayout.contentPadding)
        }
    }

    private var gameView: AlkkagiGameView {
        var view = previewModel.map { AlkkagiGameView(onlineStore: store, model: $0) } ?? AlkkagiGameView(onlineStore: store)
        view.previewConfirmResign = previewConfirmResign
        return view
    }

    private func paced(_ view: AlkkagiGameView) -> AlkkagiGameView {
        var view = view
        view.frameRateMonitor = frameRateMonitor
        // 손 안내 횟수 — 앱만(스냅숏은 표준 스위트를 읽지도 쓰지도 않는다).
        if !clipsOverflowInsteadOfScroll { view.guideDefaults = guideDefaults }
        return view
    }
}

/// 스냅샷 전용 캐릭터 표(있을 때만 — 안쪽 환경이 창 루트의 표를 덮는다).
private struct AlkkagiPreviewCharacters: ViewModifier {
    let directory: AppUserCharacterDirectory?

    func body(content: Content) -> some View {
        if let directory {
            content.environment(\.appUserCharacters, directory)
        } else {
            content
        }
    }
}

// MARK: - 판 머리글(관전 — §5.2, 높이 40)

/// 관전 판 머리글 — 지금 그대로(38pt 원 아이콘 · 제목 · 부제 · 전적 캡슐 · 루비 칩(large) · [규칙]). 관전 중엔 [연습하기] 가 없었다.
/// [새로고침] · [게임 목록] 은 없다(닫기는 빨간 점 — DF#4). 대기창은 `DuelLobbyFrame` 머리(이름 + 책)를 쓴다.
private struct AlkkagiBoardHeader: View {
    let store: AlkkagiOnlineStore
    var onRules: () -> Void = {}

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(CheckTheme.accent.opacity(0.18))
                Image(systemName: AlkkagiEntryIcon.resolved)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(CheckTheme.accent)
            }
            .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(AlkkagiText.title).font(.title3.weight(.bold))
                Text(AlkkagiText.subtitle)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
            }
            Spacer(minLength: 12)
            HStack(spacing: 5) {
                Image(systemName: "flag.checkered")
                Text(AlkkagiRecordSource.headerLine(store)).monospacedDigit()
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(Capsule().fill(Color.white.opacity(0.06)))
            .overlay(Capsule().stroke(CheckTheme.border, lineWidth: 1))
            .checkTooltip(AlkkagiText.rankHelp)
            RubyBalanceChip(balance: store.rubyBalance, large: true)
                .checkTooltip(AlkkagiText.myRubyHelp)
            ChessActionButton(title: AlkkagiText.rulesButton, icon: "book.fill", style: .outline, height: 30,
                              action: onRules)
                .checkTooltip(AlkkagiText.rulesHelp)
        }
    }
}
