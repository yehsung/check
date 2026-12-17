import CheckCore
import CheckMobileShared
import Foundation
import Observation

/// 탭 스토어 · 푸시 코디네이터가 받는 **기반 묶음**(SPEC-ios-build §1-5). 모든 탭 스토어는 `init(context: MobileContext)` 하나로 만든다.
///
/// 쓰는 법(탭 작업자)
/// - 서버 호출: 세션 가드 → 세대 캡처 → `context.withMobileSessionRetry { session in try await context.service.… }` → 세대 가드.
///   `context.generation` 이 캡처 때와 다르면 응답을 버린다(로그아웃·계정 전환 뒤 늦게 온 응답).
/// - 시각: `context.clock.now()` 만(데모는 고정 시계, 테스트는 주입 시계).
/// - 딥링크: `context.router.open(.message(peerID:))` · 탭 경로 push 는 `context.router.push(_:on:)`.
/// - 위젯: 지금 탭만 `context.widgetSnapshots.update { $0.me = … }`.
/// - 실시간: `context.onMessageActivity { … }` · `context.onMessageRead { … }`(1초 합치기 — 등록 증표를 스토어가 쥔다).
///   오목 신호는 기반이 `context.gomoku.handleSignal()` 로 이미 배선했다.
/// - 다른 스토어·푸시: `context.links.messages` 등(약참조 — 앱 모델이 모두 만든 뒤 채운다. init 안에서는 아직 nil).
/// - **금지**: 서비스의 맥 전용 쓰기(iOS 에서 컴파일되지 않는다), `WorkTimerStore` 참조, 직접 `Date()`.
@MainActor
package struct MobileContext {
    package let service: SupabaseWorkService
    package let session: MobileSessionStore
    package let clock: MobileClock
    package let router: MobileRouter
    package let realtime: MobileRealtimeRunner
    package let widgetSnapshots: WidgetSnapshotWriter
    /// 코어 오목 스토어(host = `MobileGomokuHost`). 게임 탭이 화면을, 기반이 실시간 신호를 맡는다.
    package let gomoku: GomokuStore
    /// 코어 체스 스토어(host = **같은** `MobileGomokuHost` — `ChessStoreHost` 는 `GomokuStoreHost` 의 별명이다,
    /// `ChessStore.swift:43`). 오목과 **같은 자리**에 둔 것이 계약이다: 체스 화면 넷(로비·대국·순위·관전)이
    /// 전부 `store.context.chess` 로 닿고, 루비 미러도 두 게임이 한 칸을 함께 읽는다.
    package let chess: ChessStore
    /// 코어 1:1 테트리스 스토어(host = **같은** `MobileGomokuHost` — `TetrisDuelStoreHost` 도
    /// `GomokuStoreHost` 의 별명이다, `TetrisDuelStore.swift:33`). 오목·체스와 **같은 자리**에 둔 것이 계약이다:
    /// 루비 미러를 셋이 한 칸으로 읽어야 정산이 탭마다 다른 잔액을 그리지 않는다.
    package let tetris: TetrisDuelStore
    /// 코어 아잉 큐브 스토어(host = **같은** `MobileGomokuHost` — `RummyStoreHost` 도 `GomokuStoreHost` 의 별명이다,
    /// `RummyStore.swift`). 루비 미러를 넷이 한 칸으로 읽는다(위 테트리스 주석과 같은 까닭).
    package let rummy: RummyStore
    /// 코어 아잉 뒤집기 스토어(host = **같은** `MobileGomokuHost` — `ReversiStoreHost` 도 `GomokuStoreHost` 의 별명이다,
    /// `ReversiStore.swift:37`). 폰 1.0.17 부터. 루비 미러를 다섯이 한 칸으로 읽는다(위 테트리스 주석과 같은 까닭).
    package let reversi: ReversiStore
    /// 코어 1:1 길건너 스토어(host = 같은 `MobileGomokuHost` — `CrossyDuelStoreHost` 도 `GomokuStoreHost` 의 별명이다). 폰 1.0.18 부터.
    package let crossyDuel: CrossyDuelStore
    /// 코어 1:1 알까기 스토어(host = 같은 `MobileGomokuHost` — `AlkkagiOnlineStore.attach(host:)` 가 `GomokuStoreHost` 를 받는다). 폰 1.0.18 부터.
    package let alkkagi: AlkkagiOnlineStore
    /// 코어 아잉 마작 스토어(host = 같은 `MobileGomokuHost` — `MahjongStoreHost` 도 `GomokuStoreHost` 의 별명이다). 폰 1.0.18 부터.
    package let mahjong: MahjongStore
    /// 코어 아잉 언덕 드라이브 1:1 스토어(host = 같은 `MobileGomokuHost` — `HillDuelStoreHost` 도 `GomokuStoreHost` 의 별명이다).
    /// 맥 0e7a0174 와 같은 스토어 · 폰은 문 RPC 만 아이폰 문(`hill_duel_ios_min_build`)으로 바꿔 끼운다.
    package let hillDuel: HillDuelStore
    /// 코어 아잉 윷놀이 스토어(host = 같은 `MobileGomokuHost` — `YutStoreHost` 도 `GomokuStoreHost` 의 별명이다).
    package let yut: YutStore
    /// 코어 아잉 줄다리기 스토어(host = 같은 `MobileGomokuHost` — `TugStoreHost` 도 `GomokuStoreHost` 의 별명이다).
    package let tug: TugStore
    /// 코어 아잉 박치기 축구 1:1 스토어(host = 같은 `MobileGomokuHost` — `BumpSoccerDuelStoreHost` 도 `GomokuStoreHost` 의 별명이다).
    /// 맥 68919eac 와 같은 스토어 · 폰은 문 RPC(`bump_soccer_ios_min_build`) · 기기 이름(`ios`)만 바꿔 끼운다.
    package let bumpSoccer: BumpSoccerDuelStore
    /// 아잉 탱크 1:1(12-18 · 맥과 같은 코어 스토어).
    package let tankDuel: TankDuelStore
    /// 오목·체스·테트리스 스토어의 호스트(루비 미러 `rubyBalance` 를 나 탭·게임 탭이 함께 읽는다).
    package let gomokuHost: MobileGomokuHost
    /// App Group 저장소(할 일 파일 `storage.todoFileURL(userID:)` · 공용 suite).
    package let storage: AingSharedStorage
    package let appInfo: MobileAppInfo
    /// 데모 모드인가(DEBUG 빌드의 `-AingCheckDemo YES`). 스토어는 이 값으로 동작을 바꾸지 않는다 — 스텁 서버가 다를 뿐이다.
    package let isDemo: Bool
    package let links: MobileStoreLinks
    /// 화면 모드(기기 설정 — 세대 · 로그아웃과 무관하게 앱 실행 동안 하나). 나 → 설정이 고르고, iOS 창 적용기가 모든 창에 건다.
    package let appearance: MobileAppearanceStore
    /// 캐릭터 한 표(사람 아바타 = 사진 → 착용 캐릭터 → 이니셜). 나 탭이 내 착용을 바꾸면 `noteMyEquipped` 로 내 칸을 바로 고치고,
    /// 지금 탭이 위젯 근무 중 얼굴에 캐릭터를 싣는다. 화면은 환경값 `\.appUserCharacters` 로 읽는다.
    package let characters: AppUserCharacterStore
    /// 1:1 대기방(폰 1.0.19 — 맥과 같은 코어 `DuelRoomStore`). 앱에 하나 — 여섯 게임 로비가 같은 스토어를 본다(내 방은 어느 게임이든 하나).
    package let duelRooms: DuelRoomStore
    /// 〔게임 스위치 12-12 · 계약 CONTRACT-game-switch〕 서버가 지금 끈 게임(앱에 하나 — `MobileAppModel` 이 만든다). 게임 탭이 꺼진 칸을 숨기고
    /// (`GamesStore.hubTiles`) · 링크 · 알림 · 혼자 판 시작이 읽는다. 값이 바뀌면 앱 조립이 열두 게임 스토어의 `isSwitchedOff` 를 맞춘다.
    package let gameSwitches: GameSwitchStore

    package init(
        service: SupabaseWorkService,
        session: MobileSessionStore,
        clock: MobileClock,
        router: MobileRouter,
        realtime: MobileRealtimeRunner,
        widgetSnapshots: WidgetSnapshotWriter,
        gomoku: GomokuStore,
        chess: ChessStore,
        tetris: TetrisDuelStore,
        rummy: RummyStore,
        reversi: ReversiStore,
        crossyDuel: CrossyDuelStore,
        alkkagi: AlkkagiOnlineStore,
        mahjong: MahjongStore,
        hillDuel: HillDuelStore,
        yut: YutStore,
        tug: TugStore,
        bumpSoccer: BumpSoccerDuelStore,
        gomokuHost: MobileGomokuHost,
        storage: AingSharedStorage,
        appInfo: MobileAppInfo,
        isDemo: Bool,
        links: MobileStoreLinks,
        appearance: MobileAppearanceStore,
        characters: AppUserCharacterStore,
        duelRooms: DuelRoomStore = DuelRoomStore(),
        gameSwitches: GameSwitchStore,
        tankDuel: TankDuelStore = TankDuelStore()
    ) {
        self.service = service
        self.session = session
        self.clock = clock
        self.router = router
        self.realtime = realtime
        self.widgetSnapshots = widgetSnapshots
        self.gomoku = gomoku
        self.chess = chess
        self.tetris = tetris
        self.rummy = rummy
        self.reversi = reversi
        self.crossyDuel = crossyDuel
        self.alkkagi = alkkagi
        self.mahjong = mahjong
        self.hillDuel = hillDuel
        self.yut = yut
        self.tug = tug
        self.bumpSoccer = bumpSoccer
        self.tankDuel = tankDuel
        self.gomokuHost = gomokuHost
        self.storage = storage
        self.appInfo = appInfo
        self.isDemo = isDemo
        self.links = links
        self.appearance = appearance
        self.characters = characters
        self.duelRooms = duelRooms
        self.gameSwitches = gameSwitches
    }

    /// 지금 세션 세대. 응답 적용 전에 캡처값과 비교한다.
    package var generation: Int { session.generation }

    /// 401 → 조정자 경유 갱신 1회 → 재시도. 치명 실패만 로그아웃(`MobileSessionStore.withMobileSessionRetry`).
    package func withMobileSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        try await session.withMobileSessionRetry(operation)
    }

    /// 새 메시지 신호(`.drain`) · 조인 따라잡기(`.catchUp`) 핸들러.
    @discardableResult
    package func onMessageActivity(_ handler: @escaping @MainActor () -> Void) -> MobileRealtimeRegistration {
        realtime.onMessageActivity(handler)
    }

    /// 읽음 신호(`message_read`) 핸들러.
    @discardableResult
    package func onMessageRead(_ handler: @escaping @MainActor () -> Void) -> MobileRealtimeRegistration {
        realtime.onMessageRead(handler)
    }

    /// 〔1.0.25 · 반응〕 1:1 반응 신호(`message_reaction`) 핸들러.
    @discardableResult
    package func onMessageReaction(_ handler: @escaping @MainActor () -> Void) -> MobileRealtimeRegistration {
        realtime.onMessageReaction(handler)
    }

    /// 〔1.0.27 · A11〕 서버 예약이 내 집중을 바꿈(`focus_update`) 핸들러.
    @discardableResult
    package func onFocusUpdate(_ handler: @escaping @MainActor () -> Void) -> MobileRealtimeRegistration {
        realtime.onFocusUpdate(handler)
    }
}

/// 스토어끼리의 약참조 묶음. 앱 모델이 스토어를 모두 만든 **뒤** 채운다 — 스토어 init 안에서 읽으면 nil 이다.
/// 순환 참조를 만들지 않으려고 전부 weak 다(주인은 `MobileAppModel`).
@MainActor
package final class MobileStoreLinks {
    package weak var now: NowStore?
    package weak var messages: MessagesStore?
    package weak var rankings: RankingsStore?
    package weak var games: GamesStore?
    package weak var me: MeStore?
    package weak var push: PushCoordinator?
    /// 확성기 배너(계약 docs/plan/megaphone-banner-contract.md — 폰). 메시지함 필터(`MessagesStore.visibleHistory`)·푸시·실시간이 이 하나를 본다.
    package weak var megaphoneBanner: MegaphoneBannerStore?
    /// 〔1.0.25 · B10〕 앞에서 받은 다른 대화 · 그룹 방 새 글의 앱 안 배너. 푸시 조정자가 시스템 알림 대신 여기로 넘긴다.
    package weak var messageBanner: MessageBannerStore?
    /// 내 그룹·고른 그룹(1.0.20). 메시지 배지에 대화방 안 읽음(알림 끈 방 제외)을 더한다 — 숨김이면 0.
    package weak var groups: GroupsStore?

    package init() {}

    /// 탭 배지 합성(메시지 · 게임 · 나 = 받을 보상). 푸시 코디네이터의 앱 아이콘 배지는 메시지 + 게임만이다(`appBadgeTotal`).
    package var badges: MobileBadges {
        MobileBadges(messages: (messages?.badgeCount ?? 0) + (groups?.chatBadge ?? 0), games: games?.badgeCount ?? 0,
                     missions: me?.missionClaimableCount ?? 0)
    }
}

/// 코어 `GomokuStore` 의 호스트를 폰 세션으로 구현한다(맥은 `WorkTimerStore` 가 같은 프로토콜에 적합하다).
@MainActor
@Observable
package final class MobileGomokuHost: GomokuStoreHost {
    @ObservationIgnored private let sessionStore: MobileSessionStore
    @ObservationIgnored private weak var realtimeRunner: MobileRealtimeRunner?
    /// 루비 잔액 미러. 오목 응답이 쓰고(정산), 나 탭 상점이 `shop_state` 로 채운다. nil = 모른다(막지 않는다 — 맥 0.3.29 규칙).
    /// 대입마다 `rubyWriteSerial` 이 오른다(맥 `rubyBalanceWriteSerial` 과 같은 규약 — 같은 값을 써도 센다).
    package var rubyBalance: Int? {
        didSet { rubyWriteSerial &+= 1 }
    }
    /// 미러에 쓴 횟수. 늦게 도착한 응답이 "떠난 뒤 다른 쓰기가 있었나"를 **값이 아니라 횟수로** 묻는다 — 값으로 물으면
    /// 사이에 같은 값이 한 번 더 써진 경우(ABA: 주간 조회가 150 을 읽은 뒤 뽑기 −50 이 떠날 때의 100 으로 되돌림)를 못 가른다.
    @ObservationIgnored package private(set) var rubyWriteSerial = 0
    /// 〔1.0.24 · F06〕 대결 순위 스위치(`my_account.rank`)를 읽는 곳 — 앱 모델이 잇는다(약참조).
    @ObservationIgnored package weak var groups: GroupsStore?

    package init(sessionStore: MobileSessionStore, realtime: MobileRealtimeRunner) {
        self.sessionStore = sessionStore
        self.realtimeRunner = realtime
    }

    package var session: SupabaseSession? { sessionStore.session }
    package var sessionGeneration: Int { sessionStore.generation }
    package var service: SupabaseWorkService { sessionStore.service }
    package var realtimeState: RealtimeState { realtimeRunner?.state ?? .idle(.disabled) }

    package func withSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        try await sessionStore.withMobileSessionRetry(operation)
    }

    package func classifyAuthError(_ error: Error) -> AuthErrorDisposition {
        AuthErrorRules.classify(error)
    }
}

/// 〔1.0.24 · F06 · 대표 #d_jQ7S9XzwRvQy〕 대결 8종(같은 호스트에 붙는다)이 모드와 순위 스위치를 공용 층에서 읽게 한다 — 맥
/// `WorkTimerStore: DuelGroupGatesSource` 와 같은 규칙. 이 연결이 없으면 대결은 켜는 날 뒤에도 legacy(자유 글 · 순위 범위 없음)로 돈다.
///  · 모드 = 세션의 `app_bootstrap`(로그아웃이면 legacy — 다음 사람에게 앞사람 모드가 새지 않는다).
///  · 순위 스위치 = 그룹 화면이 읽어 둔 `my_account.rank`(아직 안 읽었으면 nil — 서버 `need_opt_in` 만 본다).
extension MobileGomokuHost: DuelGroupGatesSource {
    package var duelGroupGates: GroupGates { sessionStore.isSignedIn ? GroupGates(bootstrap: sessionStore.bootstrap) : .legacy }
    package var duelAccountRank: RankVisibility? { sessionStore.isSignedIn ? groups?.rankSwitches : nil }
}
