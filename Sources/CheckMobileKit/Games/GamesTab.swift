#if os(iOS)
import CheckCore
import CheckMobileShared
import SwiftUI

/// 게임 탭(SPEC-ios §3.5 · 새 디자인 1단계 GAMES-HUB §1): 경로 뿌리 = 게임 고르기(`GamesHubScreen` — 머리 · 띠 · 무리 셋 줄).
/// 경로는 `router.pathBinding(for: .games)`, 딥링크(`games/<game>` · `gomoku/lobby|invite|match`)는 `consumePendingRoute`.
struct GamesTab: View {
    let store: GamesStore

    var body: some View {
        let router = store.context.router
        // 〔1.0.25 · F11〕 대결 신고 메뉴가 닿을 스토어(로비 · 판 화면 · 대기방 줄이 환경으로 읽는다).
        NavigationStack(path: router.pathBinding(for: .games)) {
            // 〔새 디자인 1단계〕 게임 고르기(GAMES-HUB §1): 머리(제목 + 루비 알약) · 진행 중 내 대결 띠 · 무리 셋 줄. 칸 목록 · 판단은
            // `GamesStore.hubTiles`(옛 카드가 읽던 …EntryBlock · 받은 신청 · 전적 · 그룹 잠그기를 그대로 읽는다).
            // 머리는 직접 그린다(C11 아이폰 길 (가) — 시스템 막대 숨김). `.navigationTitle` 은 하위 화면 뒤로 단추 글자용으로 남긴다.
            GamesHubScreen(store: store)
                .background(MobileTheme.background.ignoresSafeArea())
                .navigationTitle(GamesText.tabTitle)
                .tabRootHeaderChrome()
                .refreshable {
                    // 〔게임 스위치 12-12〕 당긴 것에 답한다 — 스로틀 없이 먼저 읽는다(꺼진 칸이 숨고 · 켜진 칸이 다시 선다).
                    await store.gameSwitches.refresh(force: true)
                    // 〔12-12 내림〕 내린 혼자 게임(언덕 · 탱크 — `GamesTakedown`)의 오늘 순위는 묻지 않는다.
                    for kind in GamesTakedown.shown(MiniGameKind.phoneCases) { await store.miniGames.loadBoard(kind, withWinner: false) }
                    await store.context.gomoku.loadInbox()
                    // 체스는 받은함 RPC 가 없다 — 받은 신청·진행 판·전적이 전부 로비 응답에 실려 온다(`GamesStore.hubDidAppear`).
                    await store.chess.refreshLobby()
                    // 테트리스도 같다(P5) — 당겨서 새로고침이 카드의 "받은 신청" 칩을 **지금** 맞추는 유일한 길이다
                    // (허브 조회는 30초 스로틀이라 사용자가 당긴 것에 답하지 않는다).
                    await store.tetris.refreshLobby()
                    // 아잉 큐브도 같다 — 받은 초대·내 방이 전부 로비 응답이다.
                    await store.rummy.refreshLobby()
                    // 아잉 뒤집기도 같다 — 받은 신청·보낸 신청·진행 판 id·전적이 전부 로비 응답이다(허브 조회는 30초 스로틀이라 당긴 것에 답하지 않는다).
                    await store.reversi.refreshLobby()
                    // 언덕 드라이브 1:1 — 문을 먼저 다시 읽고(당긴 것에 답한다), 열려 있으면 받은 신청 · 보낸 신청 · 진행 판 id 를 로비로.
                    // 〔12-12 내림〕 내린 게임(`GamesTakedown`)은 문 · 로비를 묻지 않는다.
                    if !GamesTakedown.hides(GameBlockKey.hill) {
                        await store.hillDuel.refreshDoor(force: true)
                        if store.hillDuel.doorOpen { await store.hillDuel.loadLobby(users: false) }
                    }
                    // 아잉 윷놀이 · 줄다리기도 받은 초대 · 신청이 로비 응답이다. 〔12-11 내림〕 내린 게임은 묻지 않는다(`GamesTakedown`).
                    if !GamesTakedown.hides(GameBlockKey.yut) { await store.yut.refreshAll() }
                    if !GamesTakedown.hides(GameBlockKey.tug) { await store.tug.refreshLobby() }
                    // 박치기 축구 1:1 — 문을 먼저 다시 읽고(당긴 것에 답한다), 열려 있으면 받은 신청 · 보낸 신청 · 진행 판 id 를 로비로.
                    if !GamesTakedown.hides(GameBlockKey.bumpSoccer) {
                        await store.bumpSoccer.refreshDoor(force: true)
                        if store.bumpSoccer.doorOpen { await store.bumpSoccer.loadLobby(users: false) }
                    }
                    // 아잉 탱크 1:1 — 같은 길(문 `tank_duel_ios_min_build` 를 먼저 다시 읽는다).
                    await store.tankDuel.refreshDoor(force: true)
                    if store.tankDuel.doorOpen { await store.tankDuel.loadLobby(users: false) }
                }
                .navigationDestination(for: GamesDestination.self) { destination in
                    switch destination {
                    case .miniGame(let kind):
                        GamesMiniGameScreen(store: store, kind: kind)
                    case .gomoku:
                        GamesGomokuScreen(store: store)
                    case .chess:
                        // ★ 데모 절 닻은 **이 자리가 아니라 체스 화면 안**에 있다(`GamesChessScreen.lobbyScroll`).
                        //   여기서 달면 닻이 보는 값(관전 중인가)이 `navigationDestination` 클로저의 의존성이 되고,
                        //   그 값이 바뀌는 순간 목적지가 다시 세워져 **화면이 한 번 사라졌다 선다**:
                        //   `onDisappear` → `chessScreenDidDisappear()` → `stopWatching()` 이 관전을 내리고,
                        //   그러면 값이 또 바뀌어 같은 일이 되풀이된다. 실측에서 관전 화면이 **영영 안 떴다**.
                        GamesChessScreen(store: store)
                    case .tetrisDuel:
                        // ★ 이 가지가 없으면 **iOS 빌드가 통째로 안 선다**(`switch must be exhaustive`) — 그런데
                        //   맥 `swift build` 는 이 파일을 컴파일조차 하지 않는다(`#if os(iOS)`). 유일한 그물은
                        //   `ios/scripts/build-sim.sh` 다(저장소 메모 '폰 뷰는 맥 스위트가 못 본다').
                        // ★ 체스와 같은 까닭으로 **데모 닻을 여기 달지 않는다**: 이 클로저에서 읽는 값이 바뀌면
                        //   목적지가 다시 세워져 화면이 헐리고 `tetrisScreenDidDisappear()` 가 돌아, 수락한 판이
                        //   화면 없이 15초 침묵으로 진다(D5). 로비 탭 선택은 화면 안에서 쥔다.
                        GamesTetrisDuelScreen(store: store)
                    case .rummy:
                        // ★ 위 둘과 같은 까닭으로 **데모 닻을 여기 달지 않는다**: 이 클로저에서 읽는 값이 바뀌면 목적지가 다시 세워져
                        //   `rummyScreenDidDisappear()` 가 돌고, 끝난 판이 접힌다. 로비 탭·데모 장면은 화면 안에서 쥔다.
                        GamesRummyScreen(store: store)
                    case .reversi:
                        // ★ 위 셋과 같은 까닭으로 **데모 닻·관전 값을 여기서 읽지 않는다**: 이 클로저에서 읽는 값이 바뀌면 목적지가 다시 세워져
                        //   `reversiScreenDidDisappear()` → `stopWatching()` 이 돌고, 보던 관전이 내려가며 끝난 판이 접힌다.
                        GamesReversiScreen(store: store)
                    case .crossyDuel:
                        GamesCrossyDuelScreen(store: store)
                    case .alkkagi:
                        // 관전 값 · 판 값을 여기서 읽지 않는다(뒤집기와 같은 까닭 — 목적지가 다시 세워지면 화면이 사라졌다 다시 선다).
                        GamesAlkkagiScreen(store: store)
                    case .mahjong:
                        // 판 값을 여기서 읽지 않는다(위와 같은 까닭 — 다시 세워지면 `mahjongScreenDidDisappear()` 가 돈다).
                        GamesMahjongScreen(store: store)
                    case .hillDuel:
                        // 판 값을 여기서 읽지 않는다(위와 같은 까닭 — 다시 세워지면 `hillDuelScreenDidDisappear()` 가 돌고 페달이 풀린다).
                        GamesHillDuelScreen(store: store)
                    case .yut:
                        // 판 값을 여기서 읽지 않는다(위와 같은 까닭 — 다시 세워지면 `yutScreenDidDisappear()` 가 돈다).
                        GamesYutScreen(store: store)
                    case .tug:
                        GamesTugScreen(store: store)
                    case .bumpSoccer:
                        // 판 값을 여기서 읽지 않는다(위와 같은 까닭 — 다시 세워지면 `bumpSoccerScreenDidDisappear()` 가 돌고 단추가 풀린다).
                        GamesSoccerScreen(store: store)
                    case .tankDuel:
                        // 판 값을 여기서 읽지 않는다(위와 같은 까닭 — 다시 세워지면 `tankDuelScreenDidDisappear()` 가 돌고 이동이 풀린다).
                        GamesTankDuelScreen(store: store)
                    case .group(let group):
                        // 무리 전체 화면(GAMES-HUB §1-8 — 무리 머리를 누름).
                        GamesHubGroupScreen(store: store, group: group)
                    }
                }
        }
        .environment(\.duelSafetyLinks, store.context.links)
        // 〔1.0.25 · B06〕 알림으로 연 신청이 이미 끝났으면 한 줄.
        .modifier(GamesDuelInviteNoticeOverlay(store: store))
        #if DEBUG
        // 〔12-21 손가락 시험 훑기〕 XCUITest 엿보기 한 줄 — 실행 인자 `-AingCheckTouchProbe YES` 일 때만 선다(`Demo/MobileDemoGamesTouchProbe.swift`).
        .modifier(GamesTouchProbeOverlay(store: store))
        #endif
        // 대국 중 화면 꺼짐 방지는 뷰가 쓰지 않는다 — 주인은 스토어 하나(`GamesStore.installIdleTimerSink`, init 에서 단다).
        .onAppear {
            store.hubDidAppear()
            consumeRoute()
            applyDemoChessRoute()
            applyDemoTetrisRoute()
            applyDemoRummyRoute()
            applyDemoReversiRoute()
            applyDemoPhone1018Route()
            applyDemoTankDuelRoute()
            applyDemoSeed()
        }
        // 라우트 계기에서도 꺼낸다 — 탭 막대가 이 탭을 **먼저** 마운트했으면 깃발이 서기 전에 onAppear 가 끝난다.
        .onChange(of: router.routeSerial) {
            consumeRoute()
            applyDemoChessRoute()
            applyDemoTetrisRoute()
            applyDemoRummyRoute()
            applyDemoReversiRoute()
            applyDemoPhone1018Route()
            applyDemoTankDuelRoute()
        }
    }

    /// 데모 스크린샷 전용: 시작 라우트가 체스 장면(`games/chess/…`)이면 체스를 쌓는다.
    /// 깃발은 앱 모델이 세운다(`MobileAppModel.openDemoRouteIfNeeded` — `AingRoute` 에 체스 가지가 없는 까닭이 거기 있다).
    /// `consume…` 이라 두 계기에서 불려도 한 번만 쌓는다.
    ///
    /// ★ **꼬리는 여기서 쓰지 않는다** — 쌓는 화면은 라우트 일곱이 다 같은 `.chess` 하나다(순위·관전은 로비 안
    ///   절이고 대국은 같은 화면이 단계로 갈아 끼운다). 꼬리는 `store.demoChessRoute` 에 남아 두 자리가 읽는다:
    ///   판·관전은 `GamesStore.chessScreenDidAppear`, 절은 위 `gamesDemoChessSectionAnchor` 닻.
    private func applyDemoChessRoute() {
        guard store.consumePendingDemoChessScreen() else { return }
        store.context.router.push(GamesDestination.chess, on: .games)
    }

    /// 데모 스크린샷 전용: 시작 라우트가 1:1 테트리스 장면(`games/tetris/…`)이면 테트리스를 쌓는다.
    /// 깃발은 앱 모델이 세운다(`MobileAppModel.openDemoRouteIfNeeded`). `consume…` 이라 두 계기에서 불려도
    /// **한 번만** 쌓는다.
    ///
    /// ★ **꼬리는 여기서 쓰지 않는다** — 쌓는 화면은 라우트 아홉이 다 같은 `.tetrisDuel` 하나다(설계서 P6:
    ///   순위는 로비 안 탭이고 판은 같은 화면이 단계로 갈아 끼운다). 꼬리는 `store.demoTetrisRoute` 에 남아
    ///   두 자리가 읽는다: 열 판은 `GamesStore.tetrisScreenDidAppear`(`openWindow(focusMatchID:)`), 로비 탭은
    ///   `GamesTetrisDuelScreen.applyDemoTab`.
    private func applyDemoTetrisRoute() {
        guard store.consumePendingDemoTetrisScreen() else { return }
        store.context.router.push(GamesDestination.tetrisDuel, on: .games)
    }

    /// 데모 스크린샷 전용: 시작 라우트가 아잉 큐브 장면(`games/rummy/…`)이면 큐브를 쌓는다(위 테트리스와 같은 규약).
    private func applyDemoRummyRoute() {
        guard store.consumePendingDemoRummyScreen() else { return }
        store.context.router.push(GamesDestination.rummy, on: .games)
    }

    /// 데모 스크린샷 전용: 시작 라우트가 아잉 뒤집기 장면(`games/reversi/…`)이면 아잉 뒤집기를 쌓는다(위 큐브와 같은 규약).
    /// 꼬리는 여기서 쓰지 않는다 — 열넷이 다 같은 `.reversi` 한 화면이다. 꼬리는 `store.demoReversiRoute` 에 남아 `reversiScreenDidAppear`
    /// (판 · 관전 · 로봇 연습 · 규칙)와 화면 안 스크롤 닻(`GamesReversiScreen.lobby`)이 읽는다.
    private func applyDemoReversiRoute() {
        guard store.consumePendingDemoReversiScreen() else { return }
        store.context.router.push(GamesDestination.reversi, on: .games)
    }

    /// 데모 스크린샷 전용: 시작 라우트가 아잉 마작 · 1:1 알까기 장면이면 그 화면을 쌓는다(같은 규약 · 폰 1.0.18).
    /// 연습을 여는 꼬리는 화면이 읽는다(마작 `mahjongScreenDidAppear` · 알까기 `GamesAlkkagiScreen.onAppear`).
    private func applyDemoPhone1018Route() {
        guard store.consumePendingDemoPhone1018Screen() else { return }
        #if DEBUG
        guard let route = store.demoPhone1018Route else { return }
        store.context.router.push(route.scene.destination, on: .games)
        #endif
    }

    /// 데모 스크린샷 전용: 시작 라우트가 아잉 탱크 1:1 장면이면 그 화면을 쌓는다(같은 규약 · 폰 1.0.27). 판 진행 · 결과는 화면이 고른다
    /// (`GamesTankDuelScreen` — `MobileDemoTankDuelRoute.showsBoard`).
    private func applyDemoTankDuelRoute() {
        guard store.consumePendingDemoTankDuelScreen() else { return }
        store.context.router.push(GamesDestination.tankDuel, on: .games)
    }

    /// 데모 스크린샷 전용: 로비를 다녀온 상태(`visited`) — 허브 자체는 로비를 부르지 않는다(새 조회 없음).
    private func applyDemoSeed() {
        #if DEBUG
        guard GamesDemoSeed.current(isDemo: store.context.isDemo) == .visited else { return }
        Task { await store.context.gomoku.refreshLobby() }
        #endif
    }

    // MARK: 딥링크

    /// 라우터가 남긴 링크를 꺼내 경로를 바꾼다. 무엇을 할지는 스토어가 정한다(오목 화면이 이미 보이면 대상 판을 코어에 바로 넘긴다).
    private func consumeRoute() {
        let router = store.context.router
        guard let route = router.consumePendingRoute(for: .games), let step = store.routeStep(for: route) else { return }
        switch step {
        case .popToRoot:
            router.popToRoot(.games)
        case .push(let destination):
            router.push(destination, on: .games)
        }
    }
}

extension View {
    #if DEBUG
    /// 데모 스크린샷 전용: 체스 **로비 안 절**에서 스크롤을 시작한다(`-AingCheckDemoRoute games/chess/ranking…` ·
    /// `…/watch/<id>`). nil·`.top` 이면 아무것도 안 한다.
    ///
    /// ★ **화면을 밀어 올리지 않는다.** 순위·관전은 자식 라우트가 아니라 로비 스크롤 안의 절이고
    ///   (`GamesChessScreen` 머리말 — push 하면 `onDisappear` → `windowDidHide()` 로 폴링이 죽는다),
    ///   그 둘은 로비의 **마지막 두 절**이라 옮길 것이 닻 하나(`defaultScrollAnchor(.bottom)`)다.
    ///   오목·미니게임이 `-AingCheckGamesDemo bottom` 으로 쓰는 수단과 **같은 수단**이다
    ///   (`gamesDemoScrollAnchor` — 그쪽은 실행 인자가, 이쪽은 라우트 꼬리가 고른다).
    ///
    /// **`#if DEBUG` 안이다**: 인자 타입이 DEBUG 전용 `MobileDemoChessRoute.Section` 이다(출시 게이트
    /// `ios/scripts/check-release-app.sh` — 까닭은 `Demo/MobileDemoChessRoute.swift` 머리). 부르는 자리
    /// (`GamesChessScreen.lobbyScroll`)도 같은 게이트 안이다. Release 에서 잃는 것은 없다: 값을 세우는 자리가
    /// 데모 라우트뿐이라(`MobileAppModel.openDemoRouteIfNeeded`) 그 구성에서는 `demoChessRoute` 가 영원히
    /// nil 이고, nil·`.top` 이면 이 닻은 원래부터 아무것도 하지 않았다.
    ///
    /// ★ **관전이 선 뒤에는 닻을 놓는다**(`isWatching`). 이 닻은 `[관전]` 카드를 보이게 하려던 것인데, 관전이
    ///   시작되면 그 자리의 내용이 **판으로 바뀐다**(`GamesChessWatchSection` — 절 머리 + 카드 + 판 + 상태 상자).
    ///   바닥 닻은 그때도 계속 바닥(순위 절)을 붙잡아 **판을 통째로 접힘 위로 밀어 올렸다**: 실측에서
    ///   `watch/demo-chess-live`·`watch/demo-chess-over`(402·390 둘 다)는 파일 글자(a~h) 한 줄만 네비 바 밑에
    ///   걸쳤고, 앞선 두 레인은 이 화면을 아예 못 봤거나 픽스처를 손대 우회했다. 닻을 놓으면 스크롤이 머리에서
    ///   서고, 관전 절을 화면 위로 올리는 것은 바로 아래 닻이 한다(`GamesChessScreen.watchSectionAnchorID` —
    ///   위쪽 절들이 응답마다 자라므로 한 번 올리는 것으로는 다시 밀려난다).
    ///
    /// ★★ **`if/else` 로 가르지 않는다**(`defaultScrollAnchor` 는 `UnitPoint?` 를 받는다 — nil 이 '닻 없음'이다).
    ///   `@ViewBuilder` 의 두 갈래는 **서로 다른 신원**이라, 값이 뒤집히는 순간 SwiftUI 가 그 아래 나무를
    ///   **헐고 다시 세운다**. 이 닻이 보는 값은 관전 중인가이고 관전은 화면이 서 있는 동안 뒤집히므로,
    ///   갈래로 적으면 로비 스크롤이 통째로 다시 서서 스크롤 자리와 관전 판의 뷰포트 측정이 날아간다
    ///   (이 닻을 `navigationDestination` 자리에 달았을 때는 **체스 화면 자체**가 헐려
    ///   `chessScreenDidDisappear()` → `stopWatching()` 이 돌아 관전이 영영 안 섰다 — 실측).
    func gamesDemoChessSectionAnchor(_ section: MobileDemoChessRoute.Section?, isWatching: Bool) -> some View {
        defaultScrollAnchor(section == .bottom && !isWatching ? .bottom : nil)
    }
    #endif

    /// 데모 스크린샷 전용: **관전 절을 화면 위로** 올린다(`-AingCheckDemoRoute games/chess/watch/<id>`).
    ///
    /// 한 번만 올리면 안 된다 — 로비 응답·관전 응답이 차례로 도착하며 **관전 절 위쪽이 자라** 그만큼 다시 밀려난다
    /// (사람 목록 · 받은 신청 · 안내줄). 그래서 처음 몇 초만 짧게 되풀이한다. 애니메이션을 쓰지 않는 것도 일부러다
    /// (스크린샷이 흐르는 중간을 찍으면 안 된다).
    ///
    /// Release 에서는 **한 줄도 돌지 않는다**: `#if DEBUG` 안이고, 그 안에서도 데모 실행(`isDemo`)이어야 한다.
    ///
    /// ★ 위 닻과 같은 까닭으로 **`if/else` 로 가르지 않는다** — `watchID` 가 nil → 값으로 뒤집히는 순간
    ///   갈래가 바뀌면 로비 스크롤이 헐리고 다시 선다. 갈래 대신 `task(id:)` 를 늘 달고 **안에서** 돌아선다.
    func gamesDemoChessWatchAnchor(isDemo: Bool, watchID: String?, proxy: ScrollViewProxy, id: String) -> some View {
        #if DEBUG
        return task(id: watchID) {
            guard isDemo, watchID != nil else { return }
            for _ in 0..<12 {
                proxy.scrollTo(id, anchor: .top)
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        #else
        return self
        #endif
    }
}

#endif
