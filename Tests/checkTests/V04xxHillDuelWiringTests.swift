import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// 언덕 드라이브 1:1 — **공용 접점 배선**(지도 duel-1v1.md §5.3 "맥이 실제로 만진 자리", 줄다리기 d1ba306b 꼴).
// 소스 계약(주석 걷기 → 공백 접기 → 글자 그대로)으로 "그 문이 공용 파일에 꽂혀 있는가"를 재고, 소스 계약이 모양만 잰다는 한계를 메우려고
// **부르는 자리의 결과**(실제 WorkTimerStore 의 메뉴바 점 · 확성기 미룸 · 사이드바 점 · 링 · 말풍선 사실 판정)를 함께 잰다.
// 결과 단언마다 값 하나만 바꾼 기준선을 둔다. 창 · 오버레이 패널은 만들지 않는다(이 갈래 규칙 — 창 금지).

private let hwT0 = Date(timeIntervalSince1970: 1_800_000_000)
private let hwInvite = "bbbbbbbb-0000-4000-8000-0000000000bb"

private func hwCollapsed(_ source: String) -> String {
    source.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}

private func hwCount(_ needle: String, in source: String) -> Int {
    source.components(separatedBy: needle).count - 1
}

/// Sources/check 파일(갈라진 파일은 합쳐서)을 주석 걷고 공백 접어 읽는다.
private func hwMac(_ name: String) throws -> String {
    hwCollapsed(V0317ShopTests.stripped(try CheckCoreSourceLayout.joinedSplitSource(name)))
}

private func hwRepo(_ path: String) throws -> String {
    let url = CheckCoreSourceLayout.repoRoot.appendingPathComponent(path)
    return hwCollapsed(V0317ShopTests.stripped(try String(contentsOf: url, encoding: .utf8)))
}

@MainActor
private func hwDefaults(_ name: String) -> UserDefaults {
    let path = CheckTestScratch.suitePath(named: name)
    let defaults = UserDefaults(suiteName: path)!
    defaults.removePersistentDomain(forName: path)
    return defaults
}

@MainActor
private func hwStore(_ name: String) -> WorkTimerStore {
    WorkTimerStore(environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"], defaults: hwDefaults(name), workspaceNotifications: nil)
}

private func hwLobbyWithInvite(expiresInSeconds: Double = 50) throws -> HillDuelLobbyResponse {
    try hdwDecode(HillDuelLobbyResponse.self, hdwLobbyJSON(
        nowMs: Date().timeIntervalSince1970 * 1_000,
        incoming: [(id: hwInvite, from: hdwPeer, name: "시험사용자2", expires: (Date().timeIntervalSince1970 + expiresInSeconds) * 1_000)]))
}

@MainActor
@Suite("언덕 드라이브 1:1 배선 — 공용 파일의 문 · 그 결과", .serialized)
struct V04xxHillDuelWiringTests {
    // MARK: 링 · 깨어남 · 폰 러너

    /// 없으면: 'hill_duel' 초인종이 '모르는 이름'(drain = take_pokes)으로 떨어져 신청 · 수락 · 시작 · 정산을 맥이 한 번도 안 당긴다
    /// (스토어 시험은 handleSignal 을 직접 부르므로 초록이다).
    @Test
    func theHillDuelRingIsItsOwnBranch() throws {
        #expect(RealtimeLinkConstants.hillDuelBroadcastEvent == "hill_duel" && HillDuelWire.broadcastEvent == "hill_duel")
        var link = RealtimeLink(transportAvailable: true)
        _ = link.apply(.signedIn(accessToken: "tok"), now: hwT0, jitter: { $0 })
        _ = link.apply(.transport(.joined), now: hwT0, jitter: { $0 })
        #expect(link.apply(.transport(.broadcast(event: "hill_duel")), now: hwT0 + 1, jitter: { $0 }) == [.hillDuelSignal])
        // ★ 기준선: 글자 그대로만 가른다 — 대문자 · 다른 이름은 drain 이다.
        #expect(link.apply(.transport(.broadcast(event: "HILL_DUEL")), now: hwT0 + 2, jitter: { $0 }) == [.drain])
        #expect(link.apply(.transport(.broadcast(event: "hill")), now: hwT0 + 3, jitter: { $0 }) == [.drain])
        let realtime = try hwMac("WorkTimerStoreRealtime.swift")
        #expect(realtime.contains("case .hillDuelSignal: hillDuel.handleSignal()"))
        #expect(realtime.contains("hillDuel.realtimeDidJoin()"))
        #expect(realtime.contains("if case .didWake = event, !realtime.transportAvailable { hillDuel.systemDidWake() }"),
                "깨어남은 별도 블록(이웃 블록 글자 계약을 안 깬다)")
        #expect(WorkTimerStore.isDuelRoomGameSignal(.hillDuelSignal), "언덕 1:1 초인종도 대기방 숨을 부른다(방 판이 선다)")
        #expect(!WorkTimerStore.isDuelRoomGameSignal(.megaphoneSignal), "기준선")
        // 폰(아이폰 1.0.25)은 판을 이었다 — 맥이 비워 두던 가지가 진짜 배선이다(하나만 · drain 이 아니다 · 소켓 다시 붙음 따라잡기).
        let runner = try hwRepo("Sources/CheckMobileKit/Realtime/MobileRealtimeRunner.swift")
        #expect(hwCount("case .hillDuelSignal", in: runner) == 1 && runner.contains("case .hillDuelSignal: hillDuel?.handleSignal()"),
                "폰 초인종 가지가 언덕 1:1 스토어를 안 부른다")
        #expect(runner.contains("hillDuel?.realtimeDidJoin()"), "폰 소켓 다시 붙음 따라잡기가 없다")
    }

    // MARK: 소유자

    /// 없으면: 스토어가 소유자에 없거나 attach · reset 을 빠뜨려 로그아웃 뒤 앞 사람의 판 · 신청이 남는다.
    @Test
    func theOwnerHoldsAttachesAndResetsTheStore() throws {
        let owner = try hwMac("WorkTimerStore.swift")
        for line in ["let hillDuel: HillDuelStore", "self.hillDuel = HillDuelStore()", "hillDuel.attach(host: self)",
                     "hillDuel.onMatchFinished = { [weak self] in self?.refreshAchievementsAfterGameResult(game: \"hill_duel\") }",
                     "tug.refreshLobbyIfStale() hillDuel.refreshLobbyIfStale()",
                     "case .hillDuel: await self.hillDuel.adoptRoomMatch(matchID)"] {
            #expect(owner.contains(line), "소유자 배선이 없다: \(line)")
        }
        #expect(hwCount("hillDuel.reset()", in: owner) == 2, "로그아웃 · 계정 전환 두 길에서 모두 내려야 한다")
        // 결과: 실제 소유자에서 로그아웃 길이 판 · 신청을 비운다.
        let store = hwStore("v04xx-hill-duel-owner")
        store.hillDuel.doorOpen = true
        store.hillDuel.lobby = try hwLobbyWithInvite()
        #expect(store.hillDuel.hasIncomingInvite)
        store.hillDuel.reset()
        #expect(!store.hillDuel.hasIncomingInvite && store.hillDuel.lobby == nil)
    }

    // MARK: 메뉴바 점 · 팝오버 배너

    /// 없으면: 세 자리(앱 인자 · 라벨 칸 · dotReasons) 중 하나만 빠져도 초록이다 — 결과로 잰다(차단 · 만료까지).
    @Test
    func theMenuBarDotLightsForARealInvite() throws {
        let app = try hwMac("CheckApp.swift")
        #expect(app.contains("hasHillDuelInvite: appDelegate.store.hillDuel.hasIncomingInvite"))
        let menu = try hwMac("CheckMenuView.swift")
        #expect(menu.contains("alkkagiInvite: hasAlkkagiInvite, yutInvite: hasYutInvite, tugInvite: hasTugInvite, hillDuelInvite: hasHillDuelInvite"))
        #expect(menu.contains("case .hillDuelInvite: return inviteBannerHeight(stake: hillDuelBannerInvite?.stake,"))
        #expect(hwCount("tugInviteBanner hillDuelInviteBanner", in: menu) == 2, "두 자리(무소속 · 머리 카드 아래) 모두 알까기 · 윷 · 줄다리기 뒤")
        #expect(menu.contains("if let r = hillDuelBannerInvite { out.append((.hillDuelInvite,"))

        let store = hwStore("v04xx-hill-duel-dot")
        let off = WorkStatusSnapshot(status: .offWork, elapsedSeconds: 0)
        func label() -> MenuBarStatusLabel {
            MenuBarStatusLabel(snapshot: off, title: "오프", hasHillDuelInvite: store.hillDuel.hasIncomingInvite)
        }
        #expect(label().dotReasons.isEmpty, "기준선: 신청이 없으면 점이 없다")
        store.hillDuel.lobby = try hwLobbyWithInvite()
        // 서버 문이 닫혀 있으면(사이드바 입구가 숨은 동안) 남은 로비의 신청에도 점이 서지 않는다 — 입구와 같은 문 하나.
        #expect(label().dotReasons.isEmpty, "문이 닫혔는데 메뉴바 점이 섰다")
        store.hillDuel.doorOpen = true
        #expect(label().dotReasons == MenuBarDotReasons(hillDuelInvite: true))
        #expect(label().dotReasons.accessibilityDescription == HillDuelNoticeText.dotReason)
        // 차단한 사람의 신청은 점을 내린다(소유자의 차단 거울 → 스토어).
        store.blockHiddenPeerIDs = [hdwPeer.uppercased()]
        #expect(label().dotReasons.isEmpty, "차단한 사람(대문자로 들어와도)의 신청에 점이 남았다")
        store.blockHiddenPeerIDs = []
        #expect(label().dotReasons == MenuBarDotReasons(hillDuelInvite: true), "기준선: 차단을 풀면 다시 선다")
        // 말하는 순서: 알까기 뒤.
        #expect(MenuBarDotReasons(alkkagiInvite: true, hillDuelInvite: true).accessibilityDescription
                    == "\(AlkkagiText.dotReason) · \(HillDuelNoticeText.dotReason)")
        store.hillDuel.lobby = nil
    }

    // MARK: 확성기 미룸

    /// 없으면: 3분 경주 중에 확성기 배너가 떠 운전을 가린다(배너 시험은 기본값 false 로 초록).
    @Test
    func theMegaphoneBannerWaitsForARace() throws {
        let src = try hwMac("WorkTimerStoreMegaphoneBanner.swift")
        #expect(src.contains("alkkagiLive: alkkagi.defersMegaphoneBanner) || yut.defersMegaphoneBanner || tug.defersMegaphoneBanner || hillDuel.defersMegaphoneBanner"))
        let store = hwStore("v04xx-hill-duel-megaphone")
        #expect(!store.isMegaphoneBannerDeferred, "기준선: 판이 없으면 미루지 않는다")
        let up = ProcessInfo.processInfo.systemUptime
        store.hillDuel.uptime = { up }
        store.hillDuel.clock = { hwT0 }
        store.hillDuel.makeFrameChannel = { nil }
        let nowMs = hwT0.timeIntervalSince1970 * 1_000
        // 카운트다운(시작 3초 전).
        store.hillDuel.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: nowMs, startMs: nowMs + 3_000, frames: false)))
        #expect(store.hillDuel.screen == .countdown && store.isMegaphoneBannerDeferred, "3-2-1 에 배너를 미루지 않는다")
        // 달리는 중.
        store.hillDuel.uptime = { up + 10 }
        #expect(store.hillDuel.screen == .playing && store.isMegaphoneBannerDeferred)
        // 끝난 판은 미루지 않는다.
        store.hillDuel.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            status: "finished", nowMs: nowMs, startMs: nowMs + 3_000, meSeq: 9, result: "draw", reason: "time", frames: false)))
        #expect(!store.isMegaphoneBannerDeferred, "끝난 판에도 배너를 미룬다")
        store.hillDuel.reset()
    }

    // MARK: 미니게임 사이드바 문 · 창 등록

    /// 없으면: 서버 문이 닫혀 있는데 입구가 서서 옛 서버에 신청이 날아가거나, 문이 열려도 줄이 없어 창을 여는 길이 없다.
    /// 또는 창이 독립 창 목록에 없어 미니게임 창을 띄운 채 이 창에서 → 를 밟으면 미니게임 모니터가 먼저 삼킨다.
    @Test
    func theSidebarDoorStandsOnlyWhenTheServerDoorIsOpen() throws {
        let panel = try hwMac("MiniGamePanel.swift")
        #expect(panel.contains("showsHillDuel: store.hillDuel.doorOpen, onHillDuel: { store.openHillDuelFromMiniGame() },"))
        // 0.4.4.1 에서 윷놀이 · 줄다리기 문을 내려 언덕 1:1 줄은 알까기 바로 뒤에 선다.
        // 0.4.6.1: 언덕 1:1 문을 내렸다(`MacGamesTakedown`) — 서버 문이 열려도 서지 않는다.
        #expect(panel.contains("MiniGameAlkkagiEntryButton(hasInvite: invites.alkkagi) { onAlkkagi() } "
                               + "if showsHillDuel && !MacGamesTakedown.hidesHillDuel { MiniGameHillDuelEntryButton(hasInvite: invites.hillDuel) { onHillDuel() } }"))
        #expect(panel.contains("hiddenDoors: showsHillDuel ? [] : [.hillDuel]"))
        let miniGame = try hwMac("WorkTimerStoreMiniGame.swift")
        // 〔맥 0.4.6 GGL〕 내 그룹이 언덕을 막았고 하던 판이 없으면 문을 열지 않는다(V0406HillGameBlocksMacTests).
        #expect(miniGame.contains("func openHillDuelFromMiniGame() { guard !MacGamesTakedown.hidesHillDuel else { return } "
                                  + "noteMiniGameDuelReturn(.hillDuel) hillDuel.openWindow() closeMiniGamePanel() }"))
        // 맥 0.4.6 에 아잉 박치기 축구 문(열두째)이 언덕 1:1 뒤에 붙었다 — 언덕 1:1 은 열한째 그대로다.
        #expect(MiniGameDuelDoor.allCases[10] == .hillDuel && MiniGameDuelDoor.allCases.last == .bumpSoccer && MiniGameDuelDoor.hillDuel.needsServerDoor)
        #expect(MiniGameDuelDoor.allCases.filter(\.needsServerDoor) == [.hillDuel], "다른 문은 서버 문을 기다리지 않는다")
        #expect(MiniGameWindowLayout.sidebarDuelRows == 8, "레이아웃은 여덟 문(0.4.4.1 윷 · 줄다리기 · 0.4.6.1 박치기 축구를 내림)")
        #expect(MiniGameSpaceKey.standaloneWindowIDs.contains(CheckHillDuelWindowController.frameAutosaveName))
        #expect(CheckHillDuelWindowController.frameAutosaveName == "check.hill-duel.window")
        #expect(Set(MiniGameSpaceKey.standaloneWindowIDs).count == MiniGameSpaceKey.standaloneWindowIDs.count, "창 이름이 겹친다")

        // 결과: 사이드바 점은 문이 열렸을 때만(신청이 있어도 닫힌 문이면 점 없음).
        let store = hwStore("v04xx-hill-duel-sidebar")
        store.hillDuel.lobby = try hwLobbyWithInvite()
        #expect(!MiniGameDuelInvites(store: store).hillDuel, "닫힌 문에 점이 섰다")
        store.hillDuel.doorOpen = true
        #expect(MiniGameDuelInvites(store: store).hillDuel, "★ 기준선: 문이 열리면 같은 신청에 점이 선다")
        #expect(MiniGameDuelInvites(store: store)[.hillDuel] && !MiniGameDuelInvites(store: store)[.alkkagi])
        // 굴리기: 숨긴 문은 대상이 아니다(0.4.6.1 — 내린 문이라 서버 문이 열려도 대상이 아니다).
        let only = MiniGameDuelInvites(hillDuel: true)
        #expect(MiniGameDuelInvites.scrollTarget(from: nil, to: only) == nil)
        #expect(MiniGameDuelInvites.scrollTarget(from: nil, to: only, hidden: [.hillDuel]) == nil)
        #expect(MiniGameDuelInvites.scrollTarget(from: nil, to: MiniGameDuelInvites(alkkagi: true)) == .alkkagi, "기준선: 알까기 점은 굴린다")
        store.hillDuel.reset()

        // 0.4.6.1: 내린 문이라 문 열기가 아무것도 하지 않는다(미니게임 창도 그대로, 되돌아오기 표식도 없음).
        let round = hwStore("v04xx-hill-duel-return")
        round.isMiniGamePanelVisible = true
        round.openHillDuelFromMiniGame()
        #expect(round.isMiniGamePanelVisible && round.miniGameDuelReturn == nil, "내린 언덕 1:1 문이 창을 열었다")
        round.closeMiniGamePanel()
        round.hillDuel.reset()
    }

    // MARK: 앱 배선(CheckApp)

    /// 없으면: 스토어 쪽 문이 옵셔널이라 전부 빠져도 초록이다 — 창이 안 뜨고(판이 서도 준비가 안 나가 30초 뒤 무효), 말풍선 · 창 닫힘
    /// 복귀 · 계정 전환 정리가 없다.
    @Test
    func theAppWiresEveryDoor() throws {
        let app = try hwMac("CheckApp.swift")
        #expect(app.contains("wireReversi() wireMahjong() wireCrossyDuel() wireAlkkagi() wireYut() wireTug() wireHillDuel() wireBumpSoccer() wireMegaphoneBanner()"),
                "wireHillDuel() 이 알까기 뒤 · 확성기 앞이 아니다(말풍선 큐가 오버레이에 산다)")
        for line in [
            "CheckHillDuelWindowController.shared.configure(store: hillDuel)",
            "hillDuel.presentWindow = { CheckHillDuelWindowController.shared.show() }",
            "hillDuel.dismissWindow = { CheckHillDuelWindowController.shared.close() }",
            "CheckHillDuelWindowController.shared.onClosed = { [weak self] byUser in self?.store.duelWindowDidClose(.hillDuel, byUser: byUser) }",
            "hillDuel.onInviteArrived = { [weak self] invite in self?.overlayController?.enqueueHillDuelInvite(invite) }",
            "hillDuel.onMatchStarted = { [weak hillDuel] _ in hillDuel?.openWindow() }",
            "self?.overlayController?.enqueueHillDuelAttention(attention)",
            "overlayController?.onOpenHillDuel = { [weak self] _ in self?.store.hillDuel.openWindow() }",
            "CheckHillDuelWindowController.shared.close() self?.overlayController?.clearHillDuelBubbles() }.start()",
            "let hillDuelActivity = HillDuelActivityHold() hillDuel.onHoldingActivityChange = { holding in hillDuelActivity.set(holding) }",
        ] {
            #expect(app.contains(line), "앱 배선 줄이 없다: \(line)")
        }
        // 자리: wireHillDuel 은 `closeRummyWindow` **뒤**에 산다 — 이웃 배선 시험(알까기 · 길건너 · 마작)이 자기 함수부터
        // `static func closeRummyWindow() {` 까지를 한 몸으로 읽어 "ActivityHold 없음" 등을 재므로, 그 사이에 끼면 이웃이 빨개진다.
        let alkkagiStart = try #require(app.range(of: "private func wireAlkkagi() {"))
        let rummyClose = try #require(app.range(of: "static func closeRummyWindow() {"))
        let hillStart = try #require(app.range(of: "private func wireHillDuel() {"))
        #expect(!app[alkkagiStart.upperBound..<rummyClose.lowerBound].contains("hillDuel"))
        #expect(hillStart.lowerBound > rummyClose.upperBound)
        // 쪼갠 파일은 길잡이로 이어 읽는다(반쪽 읽기 금지 검사 — 이름 글자가 그 호출 안에 있어야 한다).
        let overlay = hwCollapsed(V0317ShopTests.stripped(try CheckCoreSourceLayout.joinedSplitSource("CheckOverlayWindow.swift")))
        #expect(overlay.contains("if let rect = hillDuelBubbleScreenRect(), rect.contains(screenPoint) { return true }"))
        #expect(overlay.contains("if let rect = hillDuelBubbleScreenRect(), rect.contains(location), let matchID = hillDuelBubbleMatchID() "
                                 + "{ onOpenHillDuel?(matchID) return }"))
        #expect(overlay.contains("let alive = Set(hill.visibleInvites.map(\\.matchId))"), "말풍선은 스토어가 걷은 목록만 읽는다")
    }

    /// 없으면(결과): 창을 가린 채 달리는 동안 App Nap 이 판 루프 · 보고 타이머를 합쳐 15초 침묵 패(거짓 패배)가 나거나, 반대로 판이
    /// 끝나고 로비로 가도 활동을 쥔 채라 맥이 쉬지 못한다. 스토어 신호 → 붙들기 짝을 진짜 판 상태로 잰다(배선 줄은 위 시험).
    @Test
    func theActivityHoldFollowsTheRaceOnThisDevice() throws {
        var begun: [String] = []
        var ended = 0
        let hold = HillDuelActivityHold(begin: { reason in begun.append(reason); return NSObject() }, end: { _ in ended += 1 })
        let hill = HillDuelStore()
        hill.makeFrameChannel = { nil }
        hill.onHoldingActivityChange = { hold.set($0) }
        #expect(!hill.holdsActivity && !hold.isHolding, "기준선: 판이 없으면 쥐지 않는다")
        // 진행 중 판(이 기기) → 쥔다. 같은 판의 다음 상태(seq 가 늘어도)에 또 쥐지 않는다.
        hill.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(startMs: 1_800_000_003_000, frames: false)))
        #expect(hill.holdsActivity && hold.isHolding && begun == [HillDuelActivityHold.reason])
        hill.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(startMs: 1_800_000_003_000, meSeq: 3, frames: false)))
        #expect(begun.count == 1 && ended == 0, "같은 판의 다음 상태에 활동을 두 번 쥐었다")
        // 판 끝 → 놓는다.
        hill.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(status: "finished", meSeq: 9, result: "draw", reason: "time",
                                                                               frames: false)))
        #expect(!hill.holdsActivity && !hold.isHolding && ended == 1)
        // ★ 대조: 같은 진행 중 판이라도 다른 기기가 두는 판이면 쥐지 않는다(이 맥은 구경만 — 보고를 안 보낸다).
        let watcher = HillDuelStore()
        watcher.makeFrameChannel = { nil }
        var watcherHeld = false
        watcher.onHoldingActivityChange = { watcherHeld = $0 }
        watcher.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(startMs: 1_800_000_003_000, myDevice: "other",
                                                                                  frames: false)))
        #expect(watcher.match != nil && !watcher.holdsActivity && !watcherHeld)
        watcher.reset()  // 판 루프를 내린다(시험 프로세스에 남지 않게).
        // 판 접기(로비로 · 로그아웃)도 놓는다.
        let quitter = HillDuelStore()
        quitter.makeFrameChannel = { nil }
        var quitterHeld = false
        quitter.onHoldingActivityChange = { quitterHeld = $0 }
        quitter.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(startMs: 1_800_000_003_000, frames: false)))
        #expect(quitterHeld)
        quitter.reset()
        #expect(!quitterHeld && !quitter.holdsActivity)
    }

    /// 없으면(결과): 창이 보이는데도 시작 말풍선이 겹쳐 뜨거나(규칙 1), 열린 채 가려진 창에서 판이 섰는데 아무 말도 안 하거나,
    /// 끝난 판 · 다른 판의 말풍선이 뒤늦게 뜬다.
    @Test
    func theStartBubbleIsOnlyForTheCurrentHiddenMatch() throws {
        let hill = HillDuelStore()
        hill.makeFrameChannel = { nil }
        hill.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(startMs: 1_800_000_003_000, frames: false)))
        let attention = HillDuelAttention.matchStarted(matchID: hdwMatch, opponentName: "시험사용자2")
        hill.isWindowVisible = false
        #expect(CheckOverlayController.hillDuelAttentionIsCurrent(attention, in: hill), "창이 닫혀 있으면 말한다")
        hill.isWindowVisible = true
        hill.isWindowOccluded = true
        #expect(CheckOverlayController.hillDuelAttentionIsCurrent(attention, in: hill), "열린 채 가려졌으면 말한다")
        hill.isWindowOccluded = false
        #expect(!CheckOverlayController.hillDuelAttentionIsCurrent(attention, in: hill), "보이고 안 가려졌으면 말하지 않는다")
        hill.isWindowVisible = false
        let other = HillDuelAttention.matchStarted(matchID: "eeeeeeee-0000-4000-8000-0000000000ee", opponentName: "x")
        #expect(!CheckOverlayController.hillDuelAttentionIsCurrent(other, in: hill), "다른 판의 말풍선")
        hill.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(status: "finished", meSeq: 9, result: "draw", reason: "time",
                                                                               frames: false)))
        #expect(!CheckOverlayController.hillDuelAttentionIsCurrent(attention, in: hill), "끝난 판의 말풍선")
        // 문구: 긴 이름도 캡슐 안 · 루비 아이콘 문자 없음.
        for name in ["민수", String(repeating: "가", count: 40), nil] {
            let invite = HillDuelInviteText.bubbleText(name: name)
            let start = HillDuelInviteText.startBubbleText(name: name)
            #expect(OverlayMessageBubble.fitsCapsule(invite) && OverlayMessageBubble.fitsCapsule(start))
            #expect(!invite.contains("💎") && !start.contains("💎"))
        }
    }
}
