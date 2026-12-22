import CheckCore
import CheckMobileShared
import Foundation
import Observation

/// 폰 앱의 컨테이너(SPEC-ios-build §1-4). 세션 · 라우터 · 실시간 · 위젯 스냅샷 · 오목 · 탭 스토어 5개 · 푸시를 한 번 만들고 수명을 잇는다.
///
/// 수명 규칙(탭 스토어가 기대해도 되는 것)
/// - 스토어는 앱 실행 동안 하나다. 로그인 전에도 만들어져 있다.
/// - `appDidBecomeActive()` 는 **로그인 상태에서만** 부른다: scenePhase 가 active 가 될 때, 그리고 active 인 채로 로그인이 끝났을 때.
/// - `appDidEnterBackground()` 는 scenePhase 가 background 로 갈 때 부른다(로그인 여부와 무관).
/// - 세대가 바뀌면(로그아웃·치명 만료) 전부 `reset()` 한다 — 오목 스토어·라우터·루비 미러·실시간도 함께.
@MainActor
@Observable
public final class MobileAppModel {
    @ObservationIgnored package let environment: MobileEnvironment
    package let session: MobileSessionStore
    package let router: MobileRouter
    package let realtime: MobileRealtimeRunner
    @ObservationIgnored package let widgetSnapshots: WidgetSnapshotWriter
    package let gomokuHost: MobileGomokuHost
    package let gomoku: GomokuStore
    package let chess: ChessStore
    package let tetris: TetrisDuelStore
    package let rummy: RummyStore
    package let reversi: ReversiStore
    package let crossyDuel: CrossyDuelStore
    package let alkkagi: AlkkagiOnlineStore
    package let mahjong: MahjongStore
    package let hillDuel: HillDuelStore
    package let yut: YutStore
    package let tug: TugStore
    package let bumpSoccer: BumpSoccerDuelStore
    package let tankDuel: TankDuelStore
    @ObservationIgnored package let links: MobileStoreLinks
    @ObservationIgnored package let context: MobileContext
    package let push: PushCoordinator
    package let now: NowStore
    package let messages: MessagesStore
    package let rankings: RankingsStore
    package let games: GamesStore
    package let me: MeStore
    /// 확성기 배너(코어 `MegaphoneBannerStore` — 맥과 한 벌). 메시지함 필터·푸시·실시간·전송 뒤 내 배너가 이 하나를 쓴다.
    /// 호스트는 오목·체스·확성기 작성과 같은 하나(`gomokuHost`). 로그아웃 사슬(`sessionDidSignOut`)에서 비운다.
    package let megaphoneBanner: MegaphoneBannerStore
    /// 〔1.0.25 · B10〕 앞에서 받은 다른 대화 · 그룹 방 새 글의 앱 안 배너(`MessageBannerStore`). 확성기 배너와 차례로 뜬다. 로그아웃 사슬에서 비운다.
    package let messageBanner: MessageBannerStore
    /// 시트·풀스크린 커버가 떠 있는가(배너 미룸의 한 갈래 — `isMegaphoneBannerDeferred`). 시험이 바꿔 끼운다.
    @ObservationIgnored package var megaphoneModalProbe: @MainActor () -> Bool = { MegaphoneBannerModalProbe.isModalPresented() }
    /// 화면 모드(기기 설정). `sessionDidSignOut` 의 reset 사슬에 넣지 않는다 — 로그아웃해도 남는다.
    package let appearance: MobileAppearanceStore
    /// 캐릭터 한 표(사람 아바타 = 사진 → 착용 캐릭터 → 이니셜). 탭 막대가 환경값으로 흘린다. 로그아웃하면 비운다.
    package let characters: AppUserCharacterStore
    /// 내 그룹·고른 그룹·`groups_ui` 문(1.0.20 B안). 지금 탭·순위 탭·위젯이 함께 본다. 로그아웃 사슬에서 비운다.
    package let groups: GroupsStore
    /// 그룹 화면 ↔ 서버(부트 · 내 그룹 · 현황 · 대화방 · 쓰기 · 실시간 새 신호 셋). 데모면 nil — 데모는 화면 상태를 바로 넣는다.
    package let groupsSync: GroupsSync?
    /// 구글 · 애플 로그인(1.0.20 · 명세 14-1). 브라우저 창(`web`)은 iOS 조립이 넣는다.
    package let social: MobileSocialSignInStore
    /// 소셜 첫 로그인 별명 정하기(명세 14-3) — 루트 화면이 탭 앞에 세운다.
    package let profileCompletion: MobileProfileCompletionStore

    /// 〔1.0.25 · B44〕 망 상태 한 칸(iOS 어댑터가 알리고 탭 화면이 '연결 끊김' 한 줄을 그린다). 돌아오면 `networkDidReturn`.
    package let connectivity = MobileConnectivity()
    /// iOS 망 어댑터(NWPathMonitor — 앱이 살아 있는 동안 하나). 시험 · 데모에는 없다.
    @ObservationIgnored package var networkMonitor: AnyObject?

    package private(set) var isSceneActive = false
    @ObservationIgnored private var started = false
    /// 실행 복원(`.launching`) 중에 온 딥링크. 로그인 상태가 되는 순간 연다 — 복원이 로그아웃·업데이트 필요로 끝나면 버린다.
    /// 앱이 꺼진 채 위젯·링크로 열리면 `onOpenURL` 이 client_release 왕복보다 먼저 오고, 위젯은 URL 을 다시 주지 않는다(dbase-fix · 검증 V1).
    @ObservationIgnored package private(set) var pendingLaunchRoute: AingRoute?

    /// 프로덕션 진입점. DEBUG 빌드에서 `-AingCheckDemo YES` 가 있으면 데모 조립(스텁 서버·고정 시계)을 쓴다.
    public static func bootstrap(arguments: [String] = ProcessInfo.processInfo.arguments) -> MobileAppModel {
        #if DEBUG
        if let demo = MobileDemo.environment(arguments: arguments) {
            return MobileAppModel(environment: demo)
        }
        #endif
        return MobileAppModel(environment: .live())
    }

    package init(environment env: MobileEnvironment) {
        environment = env
        let session = MobileSessionStore(
            service: env.service,
            vault: env.vault,
            storage: env.storage,
            appInfo: env.appInfo,
            installationID: env.installationID,
            clock: env.clock
        )
        session.reloadWidgetTimelines = env.reloadWidgetTimelines
        let router = MobileRouter()
        let realtime = MobileRealtimeRunner(
            service: env.service,
            transport: env.realtimeTransport,
            clock: env.clock,
            runsTimers: env.runsTimers
        )
        realtime.attach(session: session)
        let writer = WidgetSnapshotWriter(
            url: env.storage.widgetSnapshotURL,
            clock: env.clock,
            reloadTimelines: env.reloadWidgetTimelines
        )
        let host = MobileGomokuHost(sessionStore: session, realtime: realtime)
        let gomoku = GomokuStore(host: host)
        let clock = env.clock
        gomoku.clock = { clock.now() }
        // 순위표·관전(0.3.41)의 **주 스위치**. 기본이 꺼짐(`GomokuStore.spectatorFeaturesEnabled`)이라 이 한 줄이 없으면
        // `gomoku_ranking`·`gomoku_watch` 가 **한 번도 안 나간다** — `loadRanking`·`startWatching`·`refreshWatch` 와
        // `pollTick`·`windowDidShow` 의 두 분기가 전부 이 값을 먼저 본다(`canPollSpectatorFeatures`).
        // 빠지면 순위 절은 영영 로딩 문구이고 [관전] 은 눌러도 관전 상태조차 서지 않는다. **화면이 죽는데 빨간 테스트가 없다**
        // (뷰 파일은 `#if os(iOS)` 안이라 맥 스위트가 못 본다) — 그래서 못을 따로 박아 두었다:
        // `Tests/CheckMobileKitTests/GamesGomokuSpectateWiringTests.swift`.
        // **"기본값이니 지워도 되겠지"로 지우지 마라.** 꺼짐은 0.3.41 맥 작업이 남긴 의도된 보호다 — 그리지도 않는 폰이
        // 순위를 1분마다 당기지 않게 맥 배선(`CheckApp.wireGomoku` · CheckApp.swift:248)만 켰다. 폰이 그 화면을 갖는
        // 지금은 폰도 자기 배선에서 켠다(같은 스토어를 쓰는 두 앱의 유일한 차이라 배선에만 있다).
        gomoku.spectatorFeaturesEnabled = true
        // '이 기기가 연 판' 장부를 둘 곳(2026-11-03 — `GameDeviceLedger`: 판 화면은 판을 연 기기에서만 저절로 열린다).
        // 빠지면 장부가 프로세스 안에만 살아, 판 중에 앱을 다시 켠 폰이 자기 판의 화면을 안 연다. 체스도 아래 같은 줄이 있다.
        gomoku.deviceLedger.defaults = env.storage.defaults
        realtime.gomoku = gomoku
        // 1:1 체스(0.3.44 서버·맥 · 폰은 이 세션부터). 호스트는 **오목과 같은 하나**다 —
        // `ChessStoreHost` 는 `GomokuStoreHost` 의 별명이고(ChessStore.swift:43), 루비 미러를 한 칸으로 두면
        // 체스 정산이 오목·상점과 같은 잔액을 적는다(두 벌이면 탭마다 다른 잔액이 보인다).
        let chess = ChessStore(host: host)
        chess.clock = { clock.now() }
        chess.deviceLedger.defaults = env.storage.defaults
        // 순위·관전(체스)의 **주 스위치**. 기본이 꺼짐(`ChessStore.spectatorFeaturesEnabled`, ChessStore.swift:745)이라
        // 이 한 줄이 없으면 `chess_ranking`·`chess_watch` 가 **한 번도 안 나간다** — `loadRanking`·`startWatching`·
        // `refreshWatch` 와 `pollTick`·`windowDidShow` 의 두 분기가 전부 `canPollSpectatorFeatures` 를 먼저 본다.
        // 빠지면 순위 절은 영영 로딩 문구이고 [관전]은 눌러도 관전 상태조차 서지 않는다. **화면이 죽는데 빨간
        // 테스트가 없다**(뷰 파일은 `#if os(iOS)` 안이라 맥 스위트가 못 본다) — 그래서 못을 따로 박아 두었다:
        // `Tests/CheckMobileKitTests/GamesChessWiringTests.swift`(켠 효과를 **요청 건수**로 재고, 스위치만
        // 되돌린 기준선과 나란히 본다).
        // **"기본값이니 지워도 되겠지"로 지우지 마라.** 꺼짐은 맥 작업이 남긴 의도된 보호다(그리지도 않는 폰이
        // 순위를 1분마다 당기지 않게) — 폰이 그 화면을 갖는 지금은 폰도 자기 배선에서 켠다. 바로 위 오목 한 줄과 짝이다.
        chess.spectatorFeaturesEnabled = true
        // 1:1 테트리스(0.3.60 서버·맥 · 폰은 1.0.11). 호스트는 **오목·체스와 같은 하나**다(루비 미러 한 칸).
        let tetris = TetrisDuelStore(host: host)
        tetris.clock = { clock.now() }
        // 한 판 한 기기(0.3.69 — 코어 머리말 ⑩): '이 기기가 연 판' 기록을 둘 곳. 빠지면 기록이 프로세스 안에만 살아, 판 중에
        // 앱을 다시 켠 폰이 옛 서버(my_device 없음)에서 자기 판을 못 알아본다.
        tetris.defaults = env.storage.defaults
        // 순위의 **주 스위치**. 기본이 꺼짐이라 이 한 줄이 없으면 `tetris_ranking` 이 **한 번도 안 나가고**
        // 순위 탭은 영영 로딩 문구다 — 오목·체스의 바로 위 두 줄과 같은 못이고, 같은 까닭으로 지우지 마라
        // (뷰는 `#if os(iOS)` 안이라 맥 스위트가 못 본다). 못: `Tests/CheckMobileKitTests/GamesTetrisDuelWiringTests.swift`
        // (`GamesTetrisWiringTests` 는 **솔로** 테트리스 것이다 — 섞지 마라).
        tetris.rankingEnabled = true
        // 관전의 **주 스위치**(0.3.65 — 테트리스 관전은 이번에 생겼다). 기본이 꺼짐이라 이 한 줄이 없으면
        // [관전] 칩이 뜨지도 않고 `tetris_watch` 가 **한 번도 안 나간다** — `startWatching`·`refreshWatch`·
        // `pollWatch`·`spectatorWindowDidShow` 가 전부 `spectatorFeaturesEnabled` 를 먼저 본다
        // (`canPollSpectatorFeatures`). 순위 스위치와 **따로** 두는 것이 코어 규약이다(순위 없이 관전만 여는 날).
        // 바로 위 오목·체스 두 줄과 같은 못이고, 같은 까닭으로 "기본값이니 지워도 되겠지"로 지우지 마라
        // (뷰는 `#if os(iOS)` 안이라 맥 스위트가 못 본다). 못: `Tests/CheckMobileKitTests/GamesTetrisWatchTests.swift`.
        tetris.spectatorFeaturesEnabled = true
        // 판 표시 프레임의 **주 스위치**(명세 docs/plan/tetris-broadcast/SPEC.md · 결정 D5 — 폰도 이번 가지에서 켠다). 기본이 꺼짐이라
        // 이 한 줄이 없으면 `tetris_report` 가 언제나 `p_protocol` 1 이고 판 전용 소켓을 한 번도 안 연다(보고는 지금처럼 1초).
        // 켜도 출시를 가르는 것은 서버 스위치(`tetris_frames_enabled()`)다. 리얼타임 킬스위치는 위 `tetris.defaults`(이 앱의 저장소)로
        // 읽는다 — `MobileEnvironment` 가 초인종 전송자를 만들 때와 같은 곳이다. 못: `Tests/CheckMobileKitTests/GamesTetrisDuelWiringTests.swift`.
        tetris.framesEnabled = true
        // 실시간 'tetris' 초인종을 받을 자리(오목 `realtime.gomoku` 바로 옆 · 같은 꼴). 이 한 줄이 없으면
        // 러너의 `.tetrisSignal` 가지가 **nil 에 말을 걸어** 아무 일도 안 한다 — 초인종이 와도 폰은 자기 보고
        // 왕복(1초)까지 방해 줄을 모르고, 조인 따라잡기(`.catchUp` → `realtimeDidJoin`)도 안 돈다.
        // 러너는 **약한 참조**로 들고 있고(수명은 앱 모델이 쥔다) 핸들러가 스스로 세션 가드를 한다.
        realtime.tetris = tetris
        // 아잉 큐브(맥 0.3.69 · 폰 1.0.16). 호스트는 **오목·체스·테트리스와 같은 하나**다(루비 미러 한 칸).
        let rummy = RummyStore()
        rummy.attach(host: host)
        rummy.clock = { clock.now() }
        // 받침대 자리 · '이 기기가 손댄 판' 장부를 둘 곳. 빠지면 앱을 다시 켠 폰이 자기 판을 **놀던 기기**로 읽어 하트비트가 멎고,
        // 90초 뒤 서버가 끊김 기권을 시킨다(코어 머리말 ⑮) — 판돈이 걸려 있다.
        rummy.rackDefaults = env.storage.defaults
        rummy.engagedDefaults = env.storage.defaults
        // 순위의 **주 스위치**. 기본이 꺼짐이라 이 한 줄이 없으면 `rummy_ranking` 이 **한 번도 안 나가고** 순위 탭은 영영 로딩 문구다 —
        // 바로 위 오목·체스·테트리스와 같은 못이고, 같은 까닭으로 지우지 마라(뷰는 `#if os(iOS)` 안이라 맥 스위트가 못 본다).
        // 못: `Tests/CheckMobileKitTests/GamesRummyWiringTests.swift`(켠 효과를 요청 건수로 잰다).
        rummy.rankingEnabled = true
        // 실시간 'rummy' 초인종을 받을 자리(위 테트리스 칸과 같은 꼴 · 약한 참조).
        realtime.rummy = rummy
        // 아잉 뒤집기(맥 0.3.74 · 폰 1.0.17 — 대표 답 #d_DdwzmxPClGqk "다 넣기 (루비 걸기 포함)"). 호스트는 **위 넷과 같은 하나**다(루비 미러 한 칸).
        let reversi = ReversiStore()
        reversi.attach(host: host)
        reversi.clock = { clock.now() }
        // '이 기기가 연 판' 장부를 둘 곳(`GameDeviceLedger` — 판 화면은 판을 연 기기에서만 저절로 열린다). 빠지면 장부가 프로세스 안에만 살아,
        // 판 중에 앱을 다시 켠 폰이 자기 판의 화면을 안 열고 30초 시계를 흘린다(자동 착수 3번이면 판돈째 진다). 오목·체스와 같은 줄이다.
        reversi.deviceLedger.defaults = env.storage.defaults
        // 순위·관전의 **주 스위치 둘**(코어 `ReversiStore.rankingEnabled` · `spectatorFeaturesEnabled`, 기본 false — 맥 배선 `CheckApp.wireReversi` 만 켰다).
        // 이 두 줄이 없으면 `reversi_ranking`·`reversi_watch` 가 **한 번도 안 나간다** — `refreshRanking`·`startWatching`·`refreshWatch` 와
        // `pollSpectatorFeatures`·`spectatorWindowDidShow` 가 전부 이 값을 먼저 본다(`canPollRanking` · `canPollSpectatorFeatures`).
        // 순위 절은 영영 로딩 문구이고 [관전]은 눌러도 관전 상태조차 서지 않는데 **빨간 테스트가 없다**(뷰는 `#if os(iOS)` 안이라 맥 스위트가 못 본다) —
        // 못: `Tests/CheckMobileKitTests/GamesReversiWiringTests.swift`(켠 효과를 요청 건수로 재고, 스위치만 되돌린 기준선과 나란히 본다).
        // 바로 위 오목·체스·테트리스·큐브 줄과 같은 까닭으로 "기본값이니 지워도 되겠지"로 지우지 마라. 둘을 **따로** 두는 것이 코어 규약이다.
        reversi.rankingEnabled = true
        reversi.spectatorFeaturesEnabled = true
        // 실시간 'reversi' 초인종을 받을 자리(위 큐브 칸과 같은 꼴 · 약한 참조). 빠지면 러너의 `.reversiSignal` 가지가 nil 에 말을 건다 —
        // 받은 신청이 다음 허브 진입(30초 스로틀)까지 안 서고, 조인 따라잡기(`.catchUp` → `realtimeDidJoin`)도 안 돈다.
        realtime.reversi = reversi
        // 1:1 길건너(맥 0.3.78 · 폰 1.0.18 — 대표 지시 11-10 "맥만 구현해놓고 폰 구현 안된거 … 다 구현해서 넣자" · 루비 판돈 그대로 #d_t103CxfPGinB).
        // 호스트 · 시계 · 장부 · 순위 스위치 · 초인종 자리는 위 아잉 뒤집기와 같은 꼴이다(관전은 없다 — SPEC Q1 '구경 없음').
        let crossyDuel = CrossyDuelStore()
        crossyDuel.attach(host: host)
        crossyDuel.clock = { clock.now() }
        crossyDuel.deviceLedger.defaults = env.storage.defaults
        crossyDuel.rankingEnabled = true
        realtime.crossyDuel = crossyDuel
        // 1:1 알까기(맥 0.3.80 · v2 0.3.82 · 폰 1.0.18 — 대표 판 나누기 답 "한 판에 전부" #d_xB6BJcn2nsCq · 루비 판돈 그대로 #d_t103CxfPGinB).
        // 코어 `AlkkagiOnlineStore` 의 시계는 init 에서만 받는다(`let clock`). 호스트 · 순위 · 관전 스위치 · 초인종 자리는 위 아잉 뒤집기와 같은 꼴이다 —
        // 스위치 둘이 꺼져 있으면 `alkkagi_ranking` · `alkkagi_watch` 가 한 번도 안 나간다(같은 까닭으로 지우지 마라).
        let alkkagi = AlkkagiOnlineStore(clock: { clock.now() })
        alkkagi.attach(host: host)
        alkkagi.rankingEnabled = true
        alkkagi.spectatorFeaturesEnabled = true
        realtime.alkkagi = alkkagi
        // 아잉 마작(맥 0.3.76 · 폰 1.0.18 — 같은 서버 · 같은 코어 스토어). 호스트 · 시계 · '이 기기가 연 판' 장부 · 보조 설정 · 순위 · 초인종 자리는
        // 위 1:1 들과 같은 꼴이다. 장부가 빠지면 판 중에 앱을 다시 켠 폰이 자기 판을 놀던 기기로 읽어 자동 보내기 · 방 확인이 멎는다.
        let mahjong = MahjongStore(clock: { clock.now() })
        mahjong.attach(host: host)
        mahjong.deviceLedger.defaults = env.storage.defaults
        mahjong.aidsDefaults = env.storage.defaults
        // 폰은 '두 번 눌러 버리기'를 켠 채로 시작한다(호버가 없다 — 잘못 누른 한 번이 곧 버림이 되지 않게). 처음 한 번만 심는다.
        GamesMahjongPhoneAids.seedIfNeeded(mahjong, defaults: env.storage.defaults)
        mahjong.rankingEnabled = true
        realtime.mahjong = mahjong
        // 아잉 언덕 드라이브 1:1(유령 경주 — 대표 #d_BUsrA9tavC4Q · 맥 0e7a0174 와 같은 코어 스토어). 호스트 · 시계 · 초인종 자리는 위 1:1 들과 같은 꼴이다.
        // ★ 문은 **아이폰 문**이다(`hill_duel_ios_min_build` — 계약 §11 문 넷). 코어 기본은 맥 문이라 이 줄이 빠지면 폰이 맥 build 숫자로 문을 연다.
        // ★ build 는 이 앱의 CFBundleVersion(`env.appInfo.build`) — 코어 기본(`Bundle.main`)은 시험 · 데모에서 엉뚱한 값을 읽는다.
        // 방송 소켓은 앱의 실시간 연결이 진짜일 때만 연다(시험 · 데모 · 실시간 끔은 1초 DB 보고만 — 줄다리기 폰과 같은 스위치).
        let hillDuel = HillDuelStore()
        hillDuel.attach(host: host)
        hillDuel.clock = { clock.now() }
        hillDuel.doorRPCName = HillDuelWire.iosDoorRPC
        let appBuild = env.appInfo.build
        hillDuel.appBuild = { appBuild }
        let liveHillFrames = env.realtimeTransport is LiveRealtimeTransport
        hillDuel.makeFrameChannel = { liveHillFrames ? LiveHillDuelFrameChannel() : nil }
        // 〔12-12 내림〕 내린 게임(`GamesTakedown` — 대표 #d_gyqkKyZxfxXW)은 초인종을 잇지 않는다 — 신호 · 다시 붙기가 문 · 로비를 읽지 않는다.
        realtime.hillDuel = GamesTakedown.hides(GameBlockKey.hill) ? nil : hillDuel
        // 아잉 윷놀이(1:1 — 대표 #d_Z2rb2dQABrTX) · 아잉 줄다리기(1:1 — 대표 #d_xuZ8pQuBpRUh). 맥과 같은 서버 · 같은 코어 스토어다.
        // 호스트 · 시계 · 초인종 자리는 위 1:1 들과 같은 꼴이다.
        let yut = YutStore()
        yut.attach(host: host)
        yut.clock = { clock.now() }
        // 〔12-11 내림〕 내린 게임(`GamesTakedown`)은 초인종을 잇지 않는다 — 신호 · 다시 붙기가 로비를 읽지 않는다(안드로이드 판 14 는 스토어째 안 만든다).
        realtime.yut = GamesTakedown.hides(GameBlockKey.yut) ? nil : yut
        let tug = TugStore()
        tug.attach(host: host)
        tug.clock = { clock.now() }
        // 줄다리기 판 방송 소켓은 앱의 실시간 연결이 진짜일 때만 연다(시험 · 데모 · 실시간 끔은 폴링만 — 맥 기본값과 같은 스위치).
        let liveFrames = env.realtimeTransport is LiveRealtimeTransport
        tug.makeFrameChannel = { liveFrames ? LiveTugFrameChannel() : nil }
        realtime.tug = GamesTakedown.hides(GameBlockKey.tug) ? nil : tug
        // 아잉 박치기 축구 1:1(되감기 실시간 — 맥 68919eac 와 같은 코어 스토어). 호스트 · 시계 · 초인종 자리는 위 1:1 들과 같은 꼴이다.
        // ★ 문은 **아이폰 문**이다(`bump_soccer_ios_min_build` — 계약 §11 문 넷). 코어 기본은 맥 문이라 이 줄이 빠지면 폰이 맥 build 숫자로 문을 연다.
        // ★ 기기 이름(`p_platform`)도 `ios` — 상대 카드의 기기 글자 · 서버의 기기 섞기 승률 표가 이 값을 쓴다(RULES §2.9).
        // ★ build 는 이 앱의 CFBundleVersion(`env.appInfo.build`) — 코어 기본(`Bundle.main`)은 시험 · 데모에서 엉뚱한 값을 읽는다.
        // 입력 채널 소켓은 앱의 실시간 연결이 진짜일 때만 연다(시험 · 데모 · 실시간 끔은 채널 없음 — 판이 서지 않고 준비 보고가 핑 없이 멈춘다).
        let bumpSoccer = BumpSoccerDuelStore()
        bumpSoccer.attach(host: host)
        bumpSoccer.clock = { clock.now() }
        bumpSoccer.doorRPCName = BumpSoccerDuelWire.iosDoorRPC
        bumpSoccer.platformName = BumpSoccerDuelWire.iosPlatform
        let soccerBuild = env.appInfo.build
        bumpSoccer.appBuild = { soccerBuild }
        let liveSoccerFrames = env.realtimeTransport is LiveRealtimeTransport
        bumpSoccer.makeChannel = { liveSoccerFrames ? LiveLockstepChannel() : nil }
        realtime.bumpSoccer = GamesTakedown.hides(GameBlockKey.bumpSoccer) ? nil : bumpSoccer
        // 아잉 탱크 1:1(12-18) — 축구와 같은 배선(폰 문 · 기기 · build · 실시간 장 v2). 내림이 아니라 서버 스위치 `tank_duel` 을 따른다.
        let tankDuel = TankDuelStore()
        tankDuel.attach(host: host)
        tankDuel.clock = { clock.now() }
        tankDuel.doorRPCName = TankDuelWire.iosDoorRPC
        tankDuel.platformName = TankDuelWire.iosPlatform
        tankDuel.appBuild = { soccerBuild }
        tankDuel.makeChannel = { liveSoccerFrames ? LiveLockstepChannel(game: TankDuelLockstep.game) : nil }
        realtime.tankDuel = tankDuel
        let links = MobileStoreLinks()
        // 본 것 기록(계정별 최근 100개)은 앱 기본값 저장소에 — 재실행해도 같은 확성기를 두 번 안 띄운다(코어 머리말 ⑤).
        let megaphoneBanner = MegaphoneBannerStore(host: host, defaults: env.storage.defaults, clock: { clock.now() })
        // 실시간 'megaphone' 신호를 받을 자리(오목·테트리스 칸과 같은 꼴 — 러너는 약한 참조).
        realtime.megaphoneBanner = megaphoneBanner
        let appearance = MobileAppearanceStore(defaults: env.appearanceDefaults ?? env.storage.defaults)
        let characters = AppUserCharacterStore(session: session, clock: env.clock)
        // 1:1 대기방(폰 1.0.19 — 맥 0.3.83 과 같은 코어 스토어 · 서버 duel-rooms). 방에서 선 판은 이 기기가 연 판이다 —
        // 방장(숨이 '시작됨')과 참가자(참가 ok) 모두 그 게임 스토어가 받아(`adoptRoomMatch`) 원래 길로 판 화면을 연다.
        let duelRooms = DuelRoomStore(clock: { clock.now() })
        duelRooms.attach(host: host)
        duelRooms.rubyBalanceSource = { [weak host] in host?.rubyBalance }
        let adoptRoomMatch: @MainActor (DuelRoomGame, String) -> Void = { [weak gomoku, weak chess, weak tetris, weak reversi, weak crossyDuel, weak alkkagi, weak hillDuel, weak bumpSoccer, weak tankDuel] game, matchID in
            // 〔12-12 내림〕 내린 게임(`GamesTakedown` — 1:1 언덕 드라이브 · 박치기 축구)의 방 판은 받지 않는다. 방은 계정에 하나라 같은 계정 맥이 연 방이
            // 다른 게임 로비의 방 숨으로 '시작됨'이 되어 와도, 폰은 그 판 state · 로비를 묻지 않고 판을 들지 않는다(그 판은 방을 연 맥이 받는다).
            guard !GamesTakedown.hides(game.rawValue) else { return }
            Task { @MainActor in
                switch game {
                case .gomoku: await gomoku?.adoptRoomMatch(matchID)
                case .chess: await chess?.adoptRoomMatch(matchID)
                case .tetris: await tetris?.adoptRoomMatch(matchID)
                case .reversi: await reversi?.adoptRoomMatch(matchID)
                case .crossyDuel: await crossyDuel?.adoptRoomMatch(matchID)
                case .alkkagi: await alkkagi?.adoptRoomMatch(matchID)
                // 언덕 1:1 은 장부가 없다 — 판을 다시 읽으면 진행 중 판으로 처음 넘어갈 때 `onMatchStarted` 가 화면을 연다(맥과 같은 문).
                case .hillDuel: await hillDuel?.adoptRoomMatch(matchID)
                // 박치기 축구 1:1 은 장부가 없다 — 판을 다시 읽으면 진행 중 판으로 처음 넘어갈 때 `onMatchStarted` 가 화면을 연다(맥과 같은 문).
                case .bumpSoccer: await bumpSoccer?.adoptRoomMatch(matchID)
                // 아잉 탱크 1:1 도 장부가 없다 — 판을 다시 읽으면 진행 중 판으로 처음 넘어갈 때 `onMatchStarted` 가 화면을 연다.
                case .tankDuel: await tankDuel?.adoptRoomMatch(matchID)
                }
            }
        }
        duelRooms.onRoomStarted = adoptRoomMatch
        duelRooms.onJoined = adoptRoomMatch
        realtime.duelRooms = duelRooms
        // 〔게임 스위치 12-12 · 계약 CONTRACT-game-switch §3〕 서버가 지금 끈 게임. 처음 값은 마지막으로 읽은 저장값(없으면 모두 켜짐) —
        // 화면은 읽기를 기다리지 않는다. 저장소는 이 앱의 기본값 저장소(데모 · 시험은 실행마다 새 저장소라 서로 새지 않는다).
        let gameSwitches = GameSwitchStore(service: env.service, defaults: env.storage.defaults, clock: { clock.now() })
        let context = MobileContext(
            service: env.service,
            session: session,
            clock: env.clock,
            router: router,
            realtime: realtime,
            widgetSnapshots: writer,
            gomoku: gomoku,
            chess: chess,
            tetris: tetris,
            rummy: rummy,
            reversi: reversi,
            crossyDuel: crossyDuel,
            alkkagi: alkkagi,
            mahjong: mahjong,
            hillDuel: hillDuel,
            yut: yut,
            tug: tug,
            bumpSoccer: bumpSoccer,
            gomokuHost: host,
            storage: env.storage,
            appInfo: env.appInfo,
            isDemo: env.isDemo,
            links: links,
            appearance: appearance,
            characters: characters,
            duelRooms: duelRooms,
            gameSwitches: gameSwitches,
            tankDuel: tankDuel
        )

        self.session = session
        self.router = router
        self.realtime = realtime
        self.widgetSnapshots = writer
        self.gomokuHost = host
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
        self.links = links
        self.appearance = appearance
        self.characters = characters
        self.groups = GroupsStore(defaults: env.storage.defaults)
        // 〔1.0.24 · F06〕 대결 8종이 순위 스위치를 읽는 길(모드는 호스트가 세션에서 바로 읽는다).
        host.groups = self.groups
        self.megaphoneBanner = megaphoneBanner
        self.messageBanner = MessageBannerStore(clock: { clock.now() })
        self.context = context
        self.push = PushCoordinator(context: context)
        self.now = NowStore(context: context)
        now.weeklyGoal.preview = env.weeklyGoalPreview
        self.messages = MessagesStore(context: context)
        self.rankings = RankingsStore(context: context)
        self.games = GamesStore(context: context)
        self.me = MeStore(context: context)
        self.groupsSync = context.isDemo ? nil : GroupsSync(groups: groups, context: context)
        self.social = MobileSocialSignInStore(session: session)
        self.profileCompletion = MobileProfileCompletionStore(session: session)
        // 구글 · 애플로만 든 계정의 계정 삭제 — 다시 확인은 소셜 로그인 스토어가 한다(나 탭은 그 길만 쥔다).
        let social = self.social
        me.socialReauth = { [weak social] provider in
            await social?.reauthenticate(provider) ?? .failed(MobileSocialText.reauthFailed(provider))
        }
        me.socialReauthCancel = { [weak social] in social?.cancelReauth() }

        links.push = push
        links.now = now
        links.messages = messages
        links.rankings = rankings
        links.games = games
        links.me = me
        links.megaphoneBanner = megaphoneBanner
        links.messageBanner = messageBanner
        links.groups = groups
        router.routeResolver = { [weak groups] route in
            MobileRouteRules.resolve(route, groupsVisible: groups?.isVisible ?? false)
        }
        #if DEBUG
        if context.isDemo { MobileDemoGroups.apply(to: groups) }
        #if DEBUG
        // 〔1.0.25 · A48〕 `-AingCheckDemoWeeklyGoal mine|none`: 내 주간 목표를 받은 값처럼 놓는다(스위치 켜짐 — 설정 줄 · 화면 · 지금 탭 머리글 캡처용).
        if context.isDemo, let flag = ProcessInfo.processInfo.arguments.firstIndex(of: "-AingCheckDemoWeeklyGoal"),
           ProcessInfo.processInfo.arguments.indices.contains(flag + 1) {
            let mine = ProcessInfo.processInfo.arguments[flag + 1] == "mine"
            let choice = mine ? WeeklyGoalChoice(source: .personal, hours: 30) : WeeklyGoalChoice(source: .group, hours: 20, teamName: "주말 스터디")
            now.weeklyGoal.demoApply(PersonalWeeklyGoal(enabled: true, goalHours: mine ? 30 : nil, effective: choice, effectiveWhenOn: choice))
        }
        #endif
        // `-AingCheckDemoSocial YES` — 로그인 · 가입 화면에 구글 · 애플 단추를 세운다(캡처용).
        if context.isDemo, ProcessInfo.processInfo.arguments.contains("-AingCheckDemoSocial") { session.debugSocialLogin = true }
        // `-AingCheckDemoProfile YES` — 소셜 첫 로그인 별명 화면(캡처용).
        if context.isDemo, ProcessInfo.processInfo.arguments.contains("-AingCheckDemoProfile") { profileCompletion.debugForceShow = true }
        // `-AingCheckForceSocialLogin YES`(DEBUG · 실서버 판에서도) — 서버 문(`features.social_login`)이 닫혀 있어도 구글 · 애플 단추를 세운다.
        // 켜는 날 전 실기기 시험(애플 로그인 → 계정 삭제 → 애플 연결 끊기) 전용. Release 판에는 이 줄이 없다.
        if ProcessInfo.processInfo.arguments.contains("-AingCheckForceSocialLogin") { session.debugSocialLogin = true }
        // `-AingCheckDemoAccountDeletion apple|google` — 설정 화면에서 계정 삭제 시트를 그 공급자 길로 연다(캡처용).
        if context.isDemo, let flag = ProcessInfo.processInfo.arguments.firstIndex(of: "-AingCheckDemoAccountDeletion"),
           ProcessInfo.processInfo.arguments.indices.contains(flag + 1),
           let provider = SocialProvider(rawValue: ProcessInfo.processInfo.arguments[flag + 1]) {
            session.debugAccountDeletionMethod = .social(provider, revokesApple: provider == .apple)
        }
        // 〔게임 스위치 12-12 · 캡처〕 `-AingCheckDemoOpenLink <url>`(+ `-AingCheckDemoOpenLinkAfter <초>`) — 실행 뒤 그 링크를 바깥 링크와
        // 같은 문(`handleOpenURL`)으로 연다. 스위치를 읽은 **뒤에** 온 링크(꺼진 게임 → 첫 화면 + 안내 한 줄)를 찍으려고 둔다.
        if context.isDemo, let link = MobileDemo.openLink(arguments: ProcessInfo.processInfo.arguments) {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(link.after))
                self?.handleOpenURL(link.url)
            }
        }
        // `-AingCheckDemoGameSwitchesReadAfter <초>` — 그 초 뒤 스위치를 다시 읽는다(당겨서 새로고침과 같은 문 — 판 시작 거절이 아닌 길).
        if context.isDemo, let after = MobileDemo.gameSwitchesReadAfter(arguments: ProcessInfo.processInfo.arguments) {
            let switches = context.gameSwitches
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(after))
                await switches.refresh(force: true)
            }
        }
        #endif
        // 지난 확성기(폰 1.0.19): 같은 'megaphone' 신호로 열린 페이지만 다시 읽는다(러너는 약한 참조).
        realtime.megaphoneFeed = messages.megaphoneFeed
        realtime.groupsSync = groupsSync
        // 미니게임 제출 인편(12-18): 실시간 조인 따라잡기가 인편을 민다 — 서버만 내려갔다 돌아온 끊김은 망 돌아옴이 못 잡는다(러너 칸 주석).
        realtime.miniGames = games.miniGames
        // 그룹 알림을 끈 그룹의 확성기는 배너로 띄우지 않고 본 것으로만 적는다(NT-02 "받기는 되고 소리·말풍선·푸시만 꺼짐" —
        // 폰의 내려오는 배너는 맥 큰 배너와 같은 '말풍선'이다. 맥과 같은 술어. 받은 기록 · 지난 확성기 목록은 그대로).
        megaphoneBanner.suppressesBanner = { $0.quiet }
        // 〔1.0.26 · 배너 ···〕 내가 차단한 사람의 확성기는 줄에 넣지 않는다 — 알림을 눌러 다시 띄우기(reopen) · 늦게 온 푸시 몫(서버 inbox 는 이미 거른다).
        megaphoneBanner.isSenderBlocked = { [weak messages] peerID in messages?.isBlockedPeer(peerID) ?? false }
        // 배너 미룸(계약 — 폰 배너): 시트·대결 화면·미니게임 판. 바뀌는 순간은 배너 오버레이가 `syncMegaphoneBannerDeferral()` 로 알린다.
        megaphoneBanner.isBannerDeferred = { [weak self] in self?.isMegaphoneBannerDeferred ?? false }
        // 〔1.0.25 · B10〕 새 글 배너: 화면 바쁨은 확성기와 같은 판정 · 확성기가 떠 있으면 기다림 · 닫히면 기다리던 확성기를 깨움 ·
        // 누르면 알림을 눌렀을 때와 같은 곳(안드로이드 판 14 `PhoneAppModel` 배선과 같은 다섯 줄).
        messageBanner.isScreenBusy = { [weak self] in self?.isInAppBannerScreenBusy ?? false }
        messageBanner.isBlocked = { [weak megaphoneBanner] in megaphoneBanner?.current != nil }
        messageBanner.isViewing = { [weak router] banner in
            MobileAppModel.isViewing(banner, conversation: router?.visibleConversationPeerID, groupChat: router?.visibleGroupChatID)
        }
        messageBanner.onCleared = { [weak self] in self?.syncMegaphoneBannerDeferral() }
        messageBanner.onOpen = { [weak router] payload in
            if let route = payload.route { router?.open(route) }
        }
        // 〔1.0.25 · B44〕 끊겼다 돌아오면 실시간 · 지금 탭을 바로.
        connectivity.onReturn = { [weak self] in self?.networkDidReturn() }
        // 〔1.0.25 · A04〕 첫 안내가 탭 앞에 서 있는 동안 알림 설명 시트를 띄우지 않는다(안내 마지막 장이 같은 것을 묻는다).
        push.holdsPrimerForGuide = { [weak session] in
            guard let session else { return false }
            return session.firstRunGuide.isPending(session.userID)
        }
        // 필터가 켜지거나 꺼지면 메시지함이 요약 함수 짝을 다시 맞춘다 — refresh 가 실시간·푸시 어느 길로 왔든.
        megaphoneBanner.onCapabilityChange = { [weak messages] in messages?.megaphoneFilterDidSettle() }
        // 표가 바뀌면 위젯 근무 중 얼굴도 다시 쓴다(지금 탭이 위젯의 유일한 작성자 — 같은 값이면 쓰기 창구가 건너뛴다).
        characters.onDirectoryChange = { [weak now] in now?.writeWidgetSnapshot() }
        // 일일 미션(v0.3.64) — **1:1 판이 끝난 것을 처음 보는 자리**가 여기다(코어 스토어가 `match` 가 끝으로 바뀐 그 자리에서
        // 부른다 — `GomokuStore.matchJustFinished` 계열). 그 순간 미션 진행을 **한 번** 묻는다: 새 타이머도 새 주기 RPC 도 없고,
        // 오늘 그 게임 줄을 이미 채웠으면 요청 0건이다(`MeStore.refreshAchievementsAfterGameResult`).
        // 게임 이름은 **서버 `daily_mission_defs()` 의 game 값**이다 — 1:1 테트리스는 `tetris_duel`(솔로 `tetris` 가 아니다).
        // 맥의 같은 세 줄은 `WorkTimerStore.wireGomoku` 에 있다. 빠지면 "판을 했는데 [받기]가 안 뜬다"가 되고,
        // 뷰가 아니라 배선이라 **화면만 보는 테스트로는 안 잡힌다** — 못: `Tests/CheckMobileKitTests/MeDailyMissionStoreTests.swift`.
        gomoku.onMatchFinished = { [weak me] in me?.refreshAchievementsAfterGameResult(game: "gomoku") }
        chess.onMatchFinished = { [weak me] in me?.refreshAchievementsAfterGameResult(game: "chess") }
        tetris.onMatchFinished = { [weak me] in me?.refreshAchievementsAfterGameResult(game: "tetris_duel") }
        rummy.onMatchFinished = { [weak me] in me?.refreshAchievementsAfterGameResult(game: "rummy") }
        // 아잉 뒤집기 — 서버 `daily_reversi` 의 game 값. 코어는 **1:1 판에서만** 부른다(AI 연습은 미션을 채우지 않는다 — 서버가 안 센다).
        reversi.onMatchFinished = { [weak me] in me?.refreshAchievementsAfterGameResult(game: "reversi") }
        // 1:1 길건너 — 서버 `daily_crossy_duel` 의 game 값(맥 `refreshAchievementsAfterGameResult(game: "crossy_duel")` 과 같다).
        crossyDuel.onMatchFinished = { [weak me] in me?.refreshAchievementsAfterGameResult(game: "crossy_duel") }
        // 1:1 알까기 — 서버 `daily_alkkagi` 의 game 값(맥 `WorkTimerStore` 의 `refreshAchievementsAfterGameResult(game: "alkkagi")` 와 같다).
        alkkagi.onMatchFinished = { [weak me] in me?.refreshAchievementsAfterGameResult(game: "alkkagi") }
        // 아잉 마작 — 서버 `daily_mahjong` 의 game 값(맥 `refreshAchievementsAfterGameResult(game: "mahjong")` 과 같다). 연습판은 코어가 부르지 않는다.
        mahjong.onMatchFinished = { [weak me] in me?.refreshAchievementsAfterGameResult(game: "mahjong") }
        // 〔1.0.25 · 그룹 게임 잠그기(GGL v2 · 12-11)〕 서버가 `game_blocked`(같은 그룹 사람끼리)로 거절하면 안내줄 글을 그룹 이름이 붙은 까닭
        // ("○○ 그룹 사람끼리는 할 수 없는 게임이에요")으로 바꾸고 `team_mine` 을 곧바로 다시 읽어 이름을 맞춘다(고리 하나를 스토어 여럿이 같이 쓴다).
        // 빠지면 이름 없는 글("같은 그룹 사람끼리는 할 수 없는 게임이에요")만 뜬다.
        // 〔게임 스위치 12-12〕 같은 고리가 서버 `game_off`(글 "지금은 쉬는 중인 게임이에요")도 본다 — 글은 그대로 두고 스위치를 곧바로 다시 읽는다
        // (1:1 · 대기방 · 여럿 스토어가 모두 이 문을 지난다). 다시 읽은 값이 바뀌면 아래 `onChange` 가 칸 · 받은 신청을 숨긴다.
        let blockHook = GameBlockHook(blocks: { [weak session] in session?.gameBlocks ?? .none },
                                      onRefusal: { [weak session] in session?.startProfileRefresh(joinsRunning: true) },
                                      onSwitchOff: { [weak gameSwitches = context.gameSwitches] in
                                          Task { @MainActor in await gameSwitches?.refresh(force: true) }
                                      })
        gomoku.gameBlockHook = blockHook
        chess.gameBlockHook = blockHook
        tetris.gameBlockHook = blockHook
        rummy.gameBlockHook = blockHook
        reversi.gameBlockHook = blockHook
        crossyDuel.gameBlockHook = blockHook
        alkkagi.gameBlockHook = blockHook
        mahjong.gameBlockHook = blockHook
        duelRooms.gameBlockHook = blockHook
        hillDuel.gameBlockHook = blockHook   // 언덕 1:1(1.0.25 에 같이 실림 — 대표 #d_kYCWMB54nmSW)
        // 윷놀이 · 줄다리기(1.0.25 에 같이 실림 — 대표 #d_Zx2k7V2aHxps · 안드로이드 판 14 f8a9a723 과 같은 자리): 서버 거절 `game_blocked` 글 바꾸기 +
        // `team_mine` 다시 읽기(v2 는 연습판을 막지 않는다).
        yut.gameBlockHook = blockHook
        tug.gameBlockHook = blockHook
        // 아잉 언덕 드라이브 1:1 — 맥 `refreshAchievementsAfterGameResult(game: "hill_duel")` 과 같은 이름. 서버 일일 미션 줄은 아직 없다(계약 §12) —
        // 그래도 판 끝마다 한 번 묻는 것은 맥과 같다(판 한 번에 조회 한 번 · 줄이 생기는 날 앱을 다시 내지 않아도 된다).
        hillDuel.onMatchFinished = { [weak me] in me?.refreshAchievementsAfterGameResult(game: "hill_duel") }
        // 아잉 윷놀이 · 줄다리기 — 서버 `daily_yut` · `daily_tug` 의 game 값(맥 `refreshAchievementsAfterGameResult(game:)` 과 같다). 연습판은 코어가 부르지 않는다.
        yut.onMatchFinished = { [weak me] in me?.refreshAchievementsAfterGameResult(game: "yut") }
        tug.onMatchFinished = { [weak me] in me?.refreshAchievementsAfterGameResult(game: "tug") }
        // 박치기 축구 1:1 · 연습(1.0.25 에 같이 실림 — 대표 #d_ln8ChyZNC6hy). 연습(컴퓨터 상대)은 그룹이 막지 않는다(GGL v2).
        bumpSoccer.gameBlockHook = blockHook
        // 아잉 박치기 축구 1:1 — 서버 `daily_bump_soccer` 의 game 값(맥 `refreshAchievementsAfterGameResult(game: "bump_soccer")` 과 같다).
        // 코어는 무효 · 준비 안 함 판에는 부르지 않는다(미션이 세지 않는 판).
        bumpSoccer.onMatchFinished = { [weak me] in me?.refreshAchievementsAfterGameResult(game: "bump_soccer") }
        // 아잉 탱크 1:1 — 그룹 잠그기 키 `tank`(같은 그룹 사람끼리 막힘) · 판 끝 미션 갱신(맥 `onMatchFinished("tank_duel")` 과 같은 값).
        tankDuel.gameBlockHook = blockHook
        tankDuel.onMatchFinished = { [weak me] in me?.refreshAchievementsAfterGameResult(game: "tank_duel") }

        // 〔게임 스위치 12-12〕 열두 게임 스토어 · 대기방의 '꺼짐' 깃발. 처음 값(저장값)은 여기서 한 번 직접 넣고, 그 뒤는 값이 바뀔 때마다 맞춘다.
        // 빠지면 칸은 숨어도 받은 신청 카드 · 탭 배지 · 대기방 줄에 꺼진 게임이 남는다(`GamesSwitchRules.apply` 머리말).
        GamesSwitchRules.apply(context.gameSwitches.off, to: context)
        context.gameSwitches.onChange = { [weak self] off in
            guard let self else { return }
            GamesSwitchRules.apply(off, to: self.context)
        }

        session.onSignedIn = { [weak self] in self?.sessionDidSignIn() }
        session.onSignedOut = { [weak self] in self?.sessionDidSignOut() }
        session.onUpdateBlocked = { [weak self] in self?.sessionDidBlockForUpdate() }
        session.onAccessTokenChanged = { [weak realtime] token in realtime?.accessTokenDidChange(token) }
    }

    /// 탭 배지(메시지 · 게임).
    package var badges: MobileBadges { links.badges }

    /// 탭을 바꿨을 때(탭 막대). 캐릭터 한 표만 60초 스로틀로 다시 묻는다 — 탭 스토어의 갱신은 각 탭 화면이 스스로 한다.
    /// 대국·관전 화면 때문에 미뤄 둔 생일 선물 축하 시트도 이때 띄운다(요청 없음 — 이미 아는 선물만, `MeStore.presentCakeGiftIfDue`).
    /// 게임 탭으로 **들어갈** 때는 띄우지 않는다 — 그 탭의 대국 화면은 아직 안 섰을 뿐 곧 선다(덮으면 진다).
    package func tabDidChange() {
        guard session.isSignedIn else { return }
        characters.refreshIfStale()
        if router.selectedTab != .games { me.presentCakeGiftIfDue() }
    }

    // MARK: - 시작 · scenePhase · URL

    /// 한 번만 돈다: client_release → 세션 복원 → (데모면) 시작 라우트 열기.
    public func start() {
        guard !started else { return }
        started = true
        Task { [weak self] in
            guard let self else { return }
            await self.session.launch()
            if !self.session.isSignedIn {
                // 로그아웃·업데이트 필요로 끝났다 — 복원 중에 붙잡은 링크는 버린다(나중에 로그인해도 열지 않는다).
                // 단, 그룹 초대 링크는 남긴다 — 링크를 받고 처음 앱을 연 사람이 가입·로그인한 뒤 그 그룹으로 이어 가야 한다(1.0.20 · DV-14).
                if !Self.keepsWhileSignedOut(self.pendingLaunchRoute) {
                    self.pendingLaunchRoute = nil
                } else if case .groupInvite(let code) = self.pendingLaunchRoute {
                    // 로그인 화면 위 초대 띠 · 가입 화면 초대 코드 칸(명세 10).
                    self.session.noteSignedOutInvite(code: code)
                }
            }
            self.openDemoRouteIfNeeded()
        }
    }

    public func sceneDidBecomeActive() {
        // `.inactive` 에서 돌아온 것도 여기로 온다(아래 가드는 background 에서 돌아온 것만 통과한다) — 미니게임 정지 상한은 둘 다 잰다.
        games.sceneDidComeForward()
        guard !isSceneActive else { return }
        isSceneActive = true
        session.appDidBecomeActive()
        realtime.appDidBecomeActive()
        guard session.isSignedIn else { return }
        activateStores()
    }

    /// `.inactive`(전화 수신 · 제어 센터 · 앱 전환기). 연결을 끊지는 않는다 — 미니게임 판만 얼린다.
    public func sceneWillResignActive() {
        games.sceneWillResignActive()
    }

    public func sceneDidEnterBackground() {
        guard isSceneActive else { return }
        isSceneActive = false
        realtime.appDidEnterBackground()
        groupsSync?.deactivate()
        now.appDidEnterBackground()
        messages.appDidEnterBackground()
        rankings.appDidEnterBackground()
        games.appDidEnterBackground()
        me.appDidEnterBackground()
        push.appDidEnterBackground()
    }

    /// 〔1.0.27 · A15 · 대표 #d_OMdWyn3EUDJx〕 정지로 막혔다는 한 줄 옆 [이의 신청] — 나 탭 제보 화면을 열고 이의 글 머리를 채운다.
    /// 로그인이 풀렸으면 아무것도 안 한다(막힘 줄은 로그인한 화면에만 선다).
    package func openSuspensionAppeal() {
        guard session.isSignedIn else { return }
        me.beginSuspensionAppeal()
        router.open(.feedback(reportID: nil))
    }

    /// `onOpenURL`(위젯 · 외부 링크).
    /// - 실행 복원 중(`.launching`)이면 붙잡아 두었다가 로그인 상태가 되면 연다(true). 모르는 URL 은 false.
    /// - 로그아웃·업데이트 필요 상태면 무시한다(false) — 로그인 화면 뒤에 남의 대화가 열리지 않게.
    ///   **그룹 초대 링크만은** 보관했다가 로그인 뒤 연다(true) — 남의 화면을 여는 링크가 아니고, 가입하러 온 사람의 첫 링크다.
    @discardableResult
    public func handleOpenURL(_ url: URL) -> Bool {
        if session.phase == .launching {
            guard let route = AingRoute(url: url) else { return false }
            pendingLaunchRoute = route
            return true
        }
        guard session.isSignedIn else {
            guard let route = AingRoute(url: url), Self.keepsWhileSignedOut(route) else { return false }
            pendingLaunchRoute = route
            if case .groupInvite(let code) = route { session.noteSignedOutInvite(code: code) }
            return true
        }
        return router.open(url: url)
    }

    /// 로그아웃 상태에서도 버리지 않는 라우트 — 그룹 초대 링크 하나(짝: `start()` 의 복원 실패 갈래 · `handleOpenURL` 의 로그아웃 갈래).
    static func keepsWhileSignedOut(_ route: AingRoute?) -> Bool {
        if case .groupInvite = route { return true }
        return false
    }

    // MARK: - 푸시 어댑터 전달(ios/App/AppDelegate.swift 가 부른다)

    public func didRegisterForRemoteNotifications(deviceToken: Data) {
        push.didRegisterForRemoteNotifications(deviceToken: deviceToken)
    }

    public func didFailToRegisterForRemoteNotifications(error: Error) {
        push.didFailToRegisterForRemoteNotifications(error: error)
    }

    // MARK: - 세션 사건

    private func sessionDidSignIn() {
        realtime.sessionDidSignIn()
        push.sessionDidSignIn()
        // 착용 캐릭터 한 칸(`profiles.character`)만 미리 받는다 — 나 탭을 열기 전에도 지금·순위·게임·오목·탭 막대가 내 캐릭터로 선다.
        me.primeEquippedCharacter()
        // 캐릭터 한 표도 로그인 직후 한 번 — 사람 아바타가 첫 화면부터 착용 캐릭터로 선다(그 뒤는 기존 갱신 시점에 60초 스로틀).
        characters.refresh()
        if isSceneActive {
            activateStores()
        }
        var inviteCode: String?
        if case .groupInvite(let code) = pendingLaunchRoute { inviteCode = code }
        // 로그인 화면 띠를 내린다. 가입하며 그 코드로 이미 들어갔으면 같은 초대 시트를 다시 띄우지 않는다(명세 10 — 결과는 가입 쪽이 말했다).
        let joinedAtSignUp = session.takeSignedOutInvite(route: inviteCode)
        if let route = pendingLaunchRoute {
            pendingLaunchRoute = nil
            if !joinedAtSignUp { router.open(route) }
        }
    }

    private func sessionDidSignOut() {
        realtime.sessionDidSignOut()
        gomoku.reset()
        // 체스도 같은 사슬에 넣는다 — 안 넣으면 다음 사람의 로비에 앞 사람의 판·신청·순위가 남는다.
        // `reset()` 은 배선 값(`spectatorFeaturesEnabled`·`clock`·`presentWindow`)을 건드리지 않는다(위 주 스위치 주석).
        chess.reset()
        // 테트리스도 같은 사슬이다. 안 넣으면 다음 사람의 로비에 **앞 사람의 판·신청·순위·루비**가 남는다 —
        // 테트리스는 거기에 하나가 더 붙는다: 판 구동기(`duel`)와 1초 보고 Task 가 살아 있어서, 로그아웃한
        // 사람의 판에 **새 계정의 토큰으로** 보고가 계속 나간다. `reset()` 이 그 둘(`discardDuel`·세대)을 끊는다.
        // `reset()` 은 배선 값(`rankingEnabled`·`clock`·`presentWindow`)을 건드리지 않는다(위 주 스위치 주석).
        tetris.reset()
        // 아잉 큐브도 같은 사슬이다. 안 넣으면 다음 사람의 로비에 앞 사람의 방·판·받침대·초대가 남는다.
        // 쥐던 판의 장부(`engagedMatchIDs`)는 코어가 계정에 묶어 남긴다 — 같은 사람이 다시 들어오면 하트비트가 이어진다.
        rummy.reset()
        // 아잉 뒤집기도 같은 사슬이다. 안 넣으면 다음 사람의 로비에 앞 사람의 판·신청·순위·루비가 남고, 앞 계정의 신호 재조회(`syncTask`)가
        // 다음 사람의 화면에 신청을 세운다. `reset()` 은 배선 값(`rankingEnabled`·`spectatorFeaturesEnabled`·`clock`·`presentWindow`·장부 저장소)을
        // 건드리지 않는다. '이 기기가 연 판' 장부는 사용자별 키라 비우지 않는다(같은 사람이 돌아오면 자기 판을 알아본다).
        reversi.reset()
        crossyDuel.reset()
        // 1:1 알까기도 같은 사슬이다(앞 사람의 판 · 신청 · 순위 · 관전이 다음 사람 화면에 남지 않게). `reset()` 은 스위치 · 시계를 건드리지 않는다.
        alkkagi.reset()
        // 아잉 마작도 같은 사슬이다(앞 사람의 방 · 판 · 초대 · 연습판이 다음 사람 화면에 남지 않게). 장부 · 보조 설정은 사용자별 · 기기 값이라 둔다.
        mahjong.reset()
        // 언덕 드라이브 1:1 도 같은 사슬이다(앞 사람의 판 · 신청 · 유령 · 방송 채널이 다음 사람 화면에 남지 않게). 배선 값(문 이름 · build · 시계)은 그대로다.
        hillDuel.reset()
        // 아잉 윷놀이 · 줄다리기도 같은 사슬이다(앞 사람의 방 · 판 · 초대 · 연습판이 다음 사람 화면에 남지 않게).
        yut.reset()
        tug.reset()
        // 박치기 축구 1:1 도 같은 사슬이다(앞 사람의 판 · 신청 · 입력 채널이 다음 사람 화면에 남지 않게). 배선 값(문 이름 · 기기 · build · 시계)은 그대로다.
        bumpSoccer.reset()
        tankDuel.reset()
        // 1:1 대기방도 같은 사슬이다(앞 사람의 방 · 숨 · 목록이 다음 사람 화면에 남지 않게). 서비스 배선은 그대로 둔다.
        context.duelRooms.reset()
        gomokuHost.rubyBalance = nil
        router.reset()
        widgetSnapshots.forgetCurrent()
        now.reset()
        messages.reset()
        rankings.reset()
        games.reset()
        me.reset()
        push.reset()
        characters.reset()
        // 확성기 배너 줄·필터 id·떠 있는 배너 — 남기면 다음 사람 화면에 앞 사람의 배너가 뜨고 그 id 로 메시지함을 거른다.
        megaphoneBanner.reset()
        // 〔1.0.25 · B10〕 떠 있는 · 기다리는 새 글 배너 — 남기면 다음 사람 화면에 앞 사람의 새 글이 뜬다.
        messageBanner.reset()
        // 내 그룹·고른 그룹(저장한 id 포함) — 남기면 다음 사람의 지금 탭·위젯에 앞 사람의 그룹이 선다.
        groupsSync?.reset()
        groups.reset()
        social.reset()
        profileCompletion.reset()
    }

    /// 〔1.0.20 · 명세 15〕 로그인 상태에서 막기 화면으로 갔다 — 로그아웃이 아니라 스토어 값은 그대로 두고 폴링 · 실시간만 멈춘다.
    /// 풀리면 세션 스토어가 로그인 상태로 다시 들어가며 `sessionDidSignIn` 이 실시간 · 스토어를 다시 깨운다.
    private func sessionDidBlockForUpdate() {
        realtime.sessionDidSignOut()
        groupsSync?.deactivate()
        now.appDidEnterBackground()
        messages.appDidEnterBackground()
        rankings.appDidEnterBackground()
        games.appDidEnterBackground()
        me.appDidEnterBackground()
        push.appDidEnterBackground()
    }

    private func activateStores() {
        groupsSync?.activate()
        now.appDidBecomeActive()
        messages.appDidBecomeActive()
        rankings.appDidBecomeActive()
        games.appDidBecomeActive()
        me.appDidBecomeActive()
        push.appDidBecomeActive()
        characters.refreshIfStale()
    }

    private func openDemoRouteIfNeeded() {
        guard let raw = environment.demoRoute, session.isSignedIn else { return }
        // 체스 데모 장면(`games/chess/…` — 로비·신청·대국·순위·관전)은 **`AingRoute` 에 가지가 없다.**
        // 가지를 더하지 않은 것이 일부러다: 그 열거는 `CheckMobileShared` 에 있고, 체스 라우트가 생기는 날
        // `IntegrationContractTests` 의 '장면 폴더 예외'가 자기 만료 단언으로 빨개진다(픽스처 레인이 설계한 신호).
        // 그래서 게임 탭만 열고, 탭이 체스를 쌓는다(`GamesTab.applyDemoChessRoute`).
        //
        // ★ **꼬리를 버리면 안 된다.** 스텁은 라우트 글자를 폴더 이름으로 바꿔 장면을 고르지만(`MobileDemo`: `/` → `-`),
        //   장면 폴더가 **없는** 꼬리(`match/<id>` · `watch/<id>`)는 바깥 층 로비(진행 판 없음)로 떨어지고
        //   `ranking…` 은 로비 **맨 아래 절**이라 머리에서 시작한 스크롤에 안 보인다. 꼬리를 깃발 하나(Bool)로
        //   접었을 때 라우트 일곱 중 넷이 **같은 로비**를 그렸고(스크린샷 md5 동일) 아무도 순위·관전·대국을
        //   눈으로 못 봤다. 그래서 꼬리를 **값으로 풀어**(`MobileDemoChessRoute`) 스토어에 넘긴다 —
        //   판 열기는 코어 문(`openWindow(focusMatchID:)`), 관전은 `startWatching`, 절은 스크롤 닻이 받는다.
        //
        // ★ **이 갈래는 `#if DEBUG` 안이다**(1.0.6 build 16 출시 게이트 수리). 꼬리를 푼 값
        //   `MobileDemoChessRoute` 가 DEBUG 전용이 됐기 때문이고, 그 까닭은 그 타입의 새 자리
        //   `Demo/MobileDemoChessRoute.swift` 머리에 적었다 — Release 바이너리에서 **이름이 사라져야** 한다.
        //   Release 에서 **잃는 동작은 없다**: `environment.demoRoute` 를 세우는 글자(`AingCheckDemo`)가
        //   Release 바이너리에 0건이라(실측) 이 함수는 맨 위 guard 에서 돌아선다.
        #if DEBUG
        if let chess = Self.demoChessRoute(raw) {
            games.pendingDemoChessScreen = true
            games.demoChessRoute = chess
            router.open(.games)
            return
        }
        // 1:1 테트리스 장면(`games/tetris/lobby…` · `…/ranking` · `…/match/<장면>`)도 **`AingRoute` 에 가지가
        // 없다** — 체스와 같은 꼴로 게임 탭만 열고 탭이 테트리스를 쌓는다(`GamesTab.applyDemoTetrisRoute`).
        //
        // ★★ **`games/tetris` 한 토막을 여기서 가로채면 안 된다.** 그 글자는 `AingRoute.parse` 의 `("games", 1)`
        //   가지가 `.miniGame(.tetris)` 로 읽는 **솔로** 미니게임 딥링크다(v0.3.38 에 나갔다). 이 갈래가
        //   `AingRoute` **앞**에 있으므로 그 한 토막을 받으면 솔로 테트리스 데모 라우트가 **조용히 사라진다** —
        //   설계서 P1("솔로 테트리스는 한 글자도 건드리지 않는다")을 글자가 아니라 동작으로 어기는 일이다.
        //   그래서 판정을 **여기서 다시 적지 않는다**: 꼬리를 푸는 자리는 `MobileDemoTetrisRoute(demoRoute:)`
        //   하나이고(그 값이 `games/tetris/` 접두만 받는다 — 한 토막에 nil) 이 갈래는 **그 값이 섰는가만** 본다.
        //   두 자리에서 판정하면 한쪽만 고쳐져 솔로 링크가 다시 사라진다.
        if let tetris = MobileDemoTetrisRoute(demoRoute: raw) {
            games.pendingDemoTetrisScreen = true
            games.demoTetrisRoute = tetris
            router.open(.games)
            return
        }
        // 아잉 큐브 장면(`games/rummy/…`)도 **`AingRoute` 에 가지가 없다** — 테트리스와 같은 꼴로 게임 탭만 열고 탭이 쌓는다.
        // 푸는 자리는 `MobileDemoRummyRoute(demoRoute:)` 하나다(여기서 판정을 다시 적지 않는다).
        if let rummy = MobileDemoRummyRoute(demoRoute: raw) {
            games.pendingDemoRummyScreen = true
            games.demoRummyRoute = rummy
            router.open(.games)
            return
        }
        // 아잉 뒤집기 장면(`games/reversi/…` — 폰 1.0.17)도 **`AingRoute` 에 가지가 없다** — 같은 꼴로 게임 탭만 열고 탭이 쌓는다.
        // 푸는 자리는 `MobileDemoReversiRoute(demoRoute:)` 하나다(여기서 판정을 다시 적지 않는다). `games/reversi` 한 토막은 미니게임 이름이
        // 아니라 `AingRoute` 가 nil 이다 — 가로채도 잃는 라우트가 없다(테트리스와 다른 자리 · `GamesReversiDemoTests` 가 잰다).
        if let reversi = MobileDemoReversiRoute(demoRoute: raw) {
            games.pendingDemoReversiScreen = true
            games.demoReversiRoute = reversi
            router.open(.games)
            return
        }
        // 아잉 마작 · 1:1 알까기 장면(`games/mahjong…` · `games/alkkagi…` — 폰 1.0.18)도 같은 꼴. 두 토막 모두 미니게임 이름이 아니라
        // `AingRoute` 가 nil 이다 — 가로채도 잃는 라우트가 없다. 푸는 자리는 `MobileDemoPhone1018Route(demoRoute:)` 하나다.
        if let phone1018 = MobileDemoPhone1018Route(demoRoute: raw) {
            games.pendingDemoPhone1018Screen = true
            games.demoPhone1018Route = phone1018
            router.open(.games)
            return
        }
        // 아잉 탱크 1:1 장면(`games/tank-duel…` — 폰 1.0.27 · 출시 전 실제 화면 결재 캡처)도 같은 꼴. `tank-duel` 은 미니게임 이름(`tank`)이
        // 아니라 `AingRoute` 가 nil 이다 — 가로채도 잃는 라우트가 없다. 푸는 자리는 `MobileDemoTankDuelRoute(demoRoute:)` 하나다.
        // 손가락 시험 장면(`games/tank-duel/touch` — 12-21 · XCUITest 가 진짜 판 화면의 막대를 끈다)은 장면 값이 아니라 깃발 하나다
        // (`MobileDemoTankDuelRoute.Scene` 은 출시 전 화면 캡처 세 장면 그대로 둔다). 푸는 자리는 `MobileDemoTankDuelTouchRig.matches` 하나다.
        if MobileDemoTankDuelTouchRig.matches(raw) {
            games.pendingDemoTankDuelScreen = true
            games.demoTankDuelTouch = true
            router.open(.games)
            return
        }
        if let tankDuel = MobileDemoTankDuelRoute(demoRoute: raw) {
            games.pendingDemoTankDuelScreen = true
            games.demoTankDuelRoute = tankDuel
            router.open(.games)
            return
        }
        #endif
        guard let route = AingRoute(path: raw) ?? Self.demoOnlyRoute(raw) else { return }
        router.open(route)
    }

    // 아래 둘은 **DEBUG 전용**이다(돌려주는 값이 DEBUG 전용 타입이다 — `Demo/MobileDemoChessRoute.swift`).
    // `swift test` 는 Debug 로 돌므로 맥 스위트는 이 둘을 그대로 잰다(`GamesChessDemoRouteTests` · `GamesChessWiringTests`).
    #if DEBUG
    /// 이 데모 라우트가 체스 화면을 띄우라는 뜻인가(`games/chess` · `games/chess/<장면…>`).
    /// 오목(`games/gomoku…`)·미니게임(`games/<게임>`)은 `AingRoute` 가 이미 안다 — 여기 걸리면 안 된다.
    ///
    /// **꼬리까지 푸는 자리는 `demoChessRoute(_:)` 다** — 이 되묻기는 그 값이 섰는가만 본다(두 판정이 갈리지 않게).
    package static func isDemoChessRoute(_ raw: String) -> Bool {
        demoChessRoute(raw) != nil
    }

    /// 데모 라우트 글자 → **꼬리까지 푼 값**. 체스 라우트가 아니면 nil.
    ///
    /// 꼬리가 정하는 것 셋(`MobileDemoChessRoute`): 열 판 · 걸 관전 · 로비 스크롤이 시작할 절.
    package static func demoChessRoute(_ raw: String) -> MobileDemoChessRoute? {
        let path = raw.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard path == "games/chess" || path.hasPrefix("games/chess/") else { return nil }
        let tail = path.dropFirst("games/chess".count).split(separator: "/").map(String.init)
        return MobileDemoChessRoute(tail: tail)
    }
    #endif

    /// `AingRoute` 가 모르는 **데모 전용 표기**가 열 화면(DEBUG 전용). AI 대국 장면(`games/gomoku/ai…`)은 오목 로비로 열고,
    /// 장면은 오목 화면이 세운다(`MobileDemoGomokuAI`). 푸시·위젯 URL 모양에는 데모 때문에 값을 더하지 않는다.
    private static func demoOnlyRoute(_ raw: String) -> AingRoute? {
        #if DEBUG
        return MobileDemoGomokuAI.scene(route: raw) != nil ? .gomokuLobby : nil
        #else
        return nil
        #endif
    }
}
