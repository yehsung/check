import Foundation
import Testing
@testable import check
@testable import CheckCore

// 박치기 축구 1:1 — 공용 접점 배선(앱 · 소유자 · 실시간 · 폰 러너). 스토어 쪽 문이 전부 옵셔널 닫힘이라 배선 한 줄이 빠져도
// 다른 시험은 조용히 초록이다 — 여기서 "그 문이 공용 파일에 꽂혀 있는가"를 소스 계약(주석 걷기 → 공백 접기 → 글자 그대로)으로 재고,
// 실시간 신호 라우팅 · 메뉴바 점 사유는 값으로 잰다(기준선: 이웃 게임 · 대문자 이름 · 꺼진 사유). 알까기 배선 시험(V03xxAlkkagiWiringTests) 꼴.
//
// 각 시험의 첫 줄 주석은 "없으면 어떤 결함이 초록으로 통과하는가" 다.

private let bswT0 = Date(timeIntervalSince1970: 1_800_000_000)

private func bswCollapsed(_ source: String) -> String {
    source.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}

private func bswCount(_ needle: String, in source: String) -> Int {
    source.components(separatedBy: needle).count - 1
}

/// Sources/check 파일을 주석 걷고 공백 접어 읽는다.
private func bswMac(_ name: String) throws -> String {
    bswCollapsed(V0317ShopTests.stripped(try V0317ShopTests.source(name)))
}

private func bswPhoneRunner() throws -> String {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/CheckMobileKit/Realtime/MobileRealtimeRunner.swift")
    return bswCollapsed(V0317ShopTests.stripped(try String(contentsOf: url, encoding: .utf8)))
}

private func bswBetween(_ source: String, _ start: String, _ end: String) -> String? {
    guard let head = source.range(of: start),
          let tail = source.range(of: end, range: head.upperBound..<source.endIndex) else { return nil }
    return String(source[head.lowerBound..<tail.lowerBound])
}

@Suite("박치기 축구 1:1 배선 — 창 · 초인종 · 계정 · 메뉴바 점 · 폰 러너")
struct V04xxBumpSoccerDuelWiringTests {
    /// 없으면: 'bump_soccer' 초인종이 모르는 이름(drain) 갈래로 떨어져 신청 · 수락 · 시작 · 정산마다 take_pokes 가 한 번씩 더 나가고,
    /// 1:1 스토어는 판 상태를 한 번도 당기지 않는다(신청이 와도 화면이 1분 동안 모른다).
    @Test("초인종 'bump_soccer' → 박치기 축구 스토어 재조회 한 번 — 대문자 · 다른 이름은 drain · 이웃 알까기는 제 가지")
    func doorbellRoutesToTheDuelStore() throws {
        #expect(RealtimeLinkConstants.bumpSoccerBroadcastEvent == "bump_soccer")
        var link = RealtimeLink(transportAvailable: true)
        _ = link.apply(.signedIn(accessToken: "tok"), now: bswT0, jitter: { $0 })
        _ = link.apply(.transport(.joined), now: bswT0, jitter: { $0 })
        #expect(link.apply(.transport(.broadcast(event: "bump_soccer")), now: bswT0 + 1, jitter: { $0 }) == [.bumpSoccerSignal])
        // ★ 기준선이 갈린다: 글자 그대로만 가른다.
        #expect(link.apply(.transport(.broadcast(event: "BUMP_SOCCER")), now: bswT0 + 2, jitter: { $0 }) == [.drain])
        #expect(link.apply(.transport(.broadcast(event: "alkkagi")), now: bswT0 + 3, jitter: { $0 }) == [.alkkagiSignal])

        let realtime = try bswMac("WorkTimerStoreRealtime.swift")
        #expect(realtime.contains("case .bumpSoccerSignal: bumpSoccerDuel.handleSignal()"), "신호 가지가 없다")
        #expect(realtime.contains("bumpSoccerDuel.realtimeDidJoin()") && realtime.contains("bumpSoccerDuel.systemDidWake()"),
                "소켓 다시 붙음 · 잠 깸 따라잡기가 없다")
        // 대기방 게임 신호로도 센다(방 목록 재조회 — 다른 1:1 게임과 한 줄).
        #expect(realtime.contains(".crossyDuelSignal, .alkkagiSignal, .hillDuelSignal, .bumpSoccerSignal: true"))
        // 폰(아이폰 1.0.25)은 판을 이었다 — 맥이 비워 두던 가지가 진짜 배선이다(하나만 · drain 으로 떨어뜨리지 않음 · 소켓 다시 붙음 따라잡기).
        let runner = try bswPhoneRunner()
        #expect(bswCount("case .bumpSoccerSignal", in: runner) == 1 && runner.contains("case .bumpSoccerSignal: bumpSoccer?.handleSignal()"),
                "폰 초인종 가지가 박치기 축구 스토어를 안 부른다")
        #expect(runner.contains("bumpSoccer?.realtimeDidJoin()"), "폰 소켓 다시 붙음 따라잡기가 없다")
    }

    /// 없으면: 창 · 말풍선 · 배너 · 사이드바 문 중 하나가 안 꽂혀도(스토어 쪽은 옵셔널 닫힘) 시험이 모두 초록이다 — 신청을 받아도
    /// 창이 안 뜨거나, 판이 섰는데 연습이 계속 돌거나, 로그아웃 뒤 말풍선이 남는다.
    @Test("앱 배선: wireBumpSoccer 한 번 · 창 · 1:1 칸 문 · 연습 잠금 · 신청 말풍선 · 시작 주의 · 계정 감시자 · App Nap")
    func theAppWiresEveryBumpSoccerDoor() throws {
        let app = try bswMac("CheckApp.swift")
        #expect(app.contains("wireCrossyDuel() wireAlkkagi() wireYut() wireTug() wireHillDuel() wireBumpSoccer() wireMegaphoneBanner()"), "부르는 자리가 알까기 뒤 · 확성기 앞이 아니다")
        #expect(bswCount("wireBumpSoccer()", in: app) == 2, "정의 1 + 부름 1 이 아니다")
        #expect(app.contains("hasBumpSoccerInvite: appDelegate.store.bumpSoccerDuel.hasIncomingInvite"), "메뉴바 점 인자가 없다")
        let body = try #require(bswBetween(app, "private func wireBumpSoccer() {", "@objc func showSettingsWindow("))
        for line in [
            "controller.configure(me: { [weak self] in guard let self else { return ChessPlayerFace.fallback } return ChessPlayerFace.me(from: self.store) }, duel: duel)",
            "BumpSoccerWindowDoor.present = { CheckBumpSoccerWindowController.shared.show() }",
            "controller.onClosed = { [weak self] byUser in self?.store.duelWindowDidClose(.bumpSoccer, byUser: byUser) }",
            "BumpSoccerDuelSlot.isOpen = { [weak duel] in duel?.doorOpen ?? false }",
            "duel.presentWindow = { CheckBumpSoccerWindowController.shared.show() }",
            "duel.dismissWindow = { CheckBumpSoccerWindowController.shared.close() }",
            "duel.onInviteArrived = { [weak self] invite in self?.overlayController?.enqueueBumpSoccerInvite(invite) }",
            "duel.onMatchStarted = { [weak duel] _ in CheckBumpSoccerWindowController.shared.model.quit() duel?.openWindow() }",
            "duel.onAttention = { [weak self] attention in if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) } self?.overlayController?.enqueueBumpSoccerAttention(attention) }",
            "overlayController?.onOpenBumpSoccer = { [weak self] _ in self?.store.bumpSoccerDuel.openWindow() }",
            "CheckBumpSoccerWindowController.shared.close() self?.overlayController?.clearBumpSoccerBubbles() }.start()",
            "duel.onHoldingActivityChange = { holding in duelActivity.set(holding) }",
        ] {
            #expect(body.contains(line), "wireBumpSoccer 에 없다: \(line)")
        }
        // 닫힘 알림은 창 컨트롤러가 스토어에 직접 알린다 — 배선이 또 부르면 한 번 닫기에 두 번 접는다.
        #expect(!body.contains("windowDidClose()"))
        // ★ 기준선: 같은 읽기가 이웃(알까기) 배선의 같은 줄을 알아본다.
        #expect(app.contains("alkkagi.onInviteArrived = { [weak self] invite in self?.overlayController?.enqueueAlkkagiInvite(invite) }"))
    }

    /// 없으면: 판 끝에 미션 목록을 안 읽어 5루비 미션이 다음 팝오버까지 안 바뀌거나, 로그아웃 · 계정 전환 뒤 앞 계정의 판 · 채널 ·
    /// 신청이 남거나(다른 사람 이름으로 신청 배너), 대기방에서 잡힌 판을 이 스토어가 안 받는다.
    @Test("소유자: attach · 판 끝 미션 · 계정 정리 둘 · 대기방 판 넘겨받기 · 차단 목록 · 사이드바 점은 문이 열렸을 때만")
    func theOwnerWiresTheStore() throws {
        let owner = try bswMac("WorkTimerStore.swift")
        #expect(owner.contains("bumpSoccerDuel.attach(host: self)"))
        #expect(owner.contains("bumpSoccerDuel.onMatchFinished = { [weak self] in self?.refreshAchievementsAfterGameResult(game: \"bump_soccer\") }"))
        #expect(bswCount("bumpSoccerDuel.reset()", in: owner) == 2, "로그아웃 · 계정 전환 두 자리에서 비우지 않는다")
        #expect(owner.contains("case .bumpSoccer: await self.bumpSoccerDuel.adoptRoomMatch(matchID)"))
        #expect(owner.contains("if bumpSoccerDuel.hiddenPeerIDs != bumpHidden { bumpSoccerDuel.hiddenPeerIDs = bumpHidden }"))
        let panel = try bswMac("MiniGamePanel.swift")
        #expect(panel.contains("bumpSoccer: store.bumpSoccerDuel.doorOpen && store.bumpSoccerDuel.hasIncomingInvite"))
        #expect(panel.contains("MiniGameBumpSoccerEntryButton(hasInvite: invites.bumpSoccer) { onBumpSoccer() }"))
        // 〔GGL〕 축구 스토어 · 대기방 고리 조립(임시 자리 `gameBlockedLine` 배선은 걷었다 — 맥 0.4.6).
        #expect(owner.contains("bumpSoccerDuel.gameBlockHook = makeGameBlockHook()"))
        #expect(owner.contains("duelRooms.gameBlockHook = makeGameBlockHook()"))
        #expect(!owner.contains("gameBlockedLine"), "대기방 임시 자리 배선이 남았다")
    }

    /// 없으면: 받은 신청이 있어도 메뉴바 점이 안 서거나(사유 칸이 isEmpty 에서 빠짐), 점 설명(손쉬운 사용)에 박치기 축구가 안 나온다.
    @Test("메뉴바 점: 박치기 축구 신청 하나로 점이 서고 설명은 '아잉 박치기 축구 1:1 신청' — 알까기 뒤 순서 · 기준선은 꺼짐")
    func menuBarDotSpeaksTheInvite() {
        let on = MenuBarDotReasons(bumpSoccerInvite: true)
        #expect(!on.isEmpty)
        #expect(on.accessibilityDescription == "아잉 박치기 축구 1:1 신청")
        #expect(MenuBarDotReasons(alkkagiInvite: true, bumpSoccerInvite: true).accessibilityDescription
                == MenuBarDotReasons.alkkagiInviteText + " · 아잉 박치기 축구 1:1 신청")
        // ★ 기준선: 같은 값에서 사유 하나만 끄면 점이 없다.
        let off = MenuBarDotReasons(bumpSoccerInvite: false)
        #expect(off.isEmpty && off.accessibilityDescription == nil)
    }
}
