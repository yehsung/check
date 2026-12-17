import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

// 〔1.0.25 · F05〕 아이폰 운영자 공지 — 판 나누기 #d_yqxZzEGZ7LPn 1.0.25 몫(정본 `.claude/feature-survey-1206/HANDOFF-추천11-기기별.md` F05).
// 안드로이드 판 10 WP-17 `AppNoticeStore.kt` · `AppNoticeCard.kt` 를 옮겼다 — 판정 · 글 · 때가 같다.
//
// 이 파일이 재는 것:
//  ① 규칙: status ok 만 · id/제목/본문 공백 걷어 비면 버림 · 링크는 채팅 링크 문(http(s) · 사용자 정보 · 호스트 % 없음) · 단추 글은 링크가 있을 때만
//  ② 고르기: 닫은 id 빼기 · 그룹 대상은 내 그룹과 겹칠 때만 · 내 그룹을 모르면 그룹 공지 없음 · 서버 순서 첫 장
//  ③ 때: 첫 활성화에 묻는다(본문 p_platform "ios") · 5분 안 다시 활성화는 안 묻는다 · 지나면 묻는다 · app_config 는 스로틀 없이
//  ④ 날아가는 중 겹침: 두 번 불러도 한 번 날고 끝난 뒤 한 번 더(세 번이 아니다)
//  ⑤ 실패 · 함수 없음 · status 모름 → 카드 없음(지어내지 않는다) · 받아 둔 카드도 내린다
//  ⑥ 닫기: 계정별로 기기에 남는다 · 로그아웃 reset 은 카드 · 시각을 비우고 저장본은 그대로 · 다른 계정은 자기 저장본
//  ⑦ 배선(소스 계약 — 주석 걷기): 지금 탭 활성화 · 로그아웃 · app_config · 지금 탭 맨 위 카드 · 그룹 목록 받음 깃발

private enum AnFx {
    static func feed(_ items: String, status: String = "ok", delay: TimeInterval = 0) -> MobileStubResponse {
        .json(#"{"status":"\#(status)","items":[\#(items)]}"#, delay: delay)
    }
    static let everyone = #"{"v":1,"id":"n-1","title":"점검 안내","body":"오늘 밤 2시에 잠깐 멈춰요","link_url":"https://aing.example/notice","link_label":"자세히","team_ids":[]}"#
    static let groupOnly = #"{"v":1,"id":"n-g","title":"그룹 공지","body":"우리 그룹만","link_url":null,"link_label":null,"team_ids":["team-a"]}"#
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func code(_ relative: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.range(of: "//").map { String(line[..<$0.lowerBound]) } ?? String(line) }
            .joined(separator: "\n")
    }
}

private func decodeFeed(_ json: String) throws -> AppNoticeFeed {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(AppNoticeFeed.self, from: Data(json.utf8))
}

// MARK: - ① 규칙 · ② 고르기

@Suite struct V1025AppNoticeRuleTests {
    @Test("① 응답 → 카드: ok 만 · 공백 걷기 · 빈 칸 버림 · 링크 문 · 단추 글은 링크가 있을 때만 · 빈 그룹 id 버림")
    func cards() throws {
        let feed = try decodeFeed(#"""
        {"status":"ok","items":[
          {"id":"  a  ","title":" 제목 ","body":" 본문 ","link_url":" https://aing.example/x ","link_label":"  ","team_ids":["","t1"]},
          {"id":"b","title":"   ","body":"본문"},
          {"id":"c","title":"제목","body":"본문","link_url":"https://you@evil.example","link_label":"열기"},
          {"id":"d","title":"제목","body":"본문","link_url":"javascript:alert(1)","link_label":"열기"},
          {"id":"e","title":"제목","body":"본문","link_url":"https://n%D0%B0ver.com","link_label":"열기"},
          {"id":"","title":"제목","body":"본문"}
        ]}
        """#)
        let cards = AppNoticeRules.cards(feed)
        #expect(cards.map(\.id) == ["a", "c", "d", "e"])
        let a = try #require(cards.first)
        #expect(a.title == "제목" && a.body == "본문")
        #expect(a.linkURL?.absoluteString == "https://aing.example/x")
        #expect(a.linkLabel == nil, "빈 단추 글을 그대로 썼다")
        #expect(AppNoticeRules.linkTitle(a) == "자세히 보기")
        #expect(a.teamIDs == ["t1"])
        for card in cards.dropFirst() {
            #expect(card.linkURL == nil, "\(card.id): 열면 안 되는 주소를 링크로 남겼다")
            #expect(card.linkLabel == nil, "\(card.id): 링크가 없는데 단추 글이 남았다")
        }
        #expect(AppNoticeRules.cards(try decodeFeed(#"{"status":"denied","items":[\#(AnFx.everyone)]}"#)).isEmpty)
        #expect(AppNoticeRules.cards(try decodeFeed(#"{"items":[\#(AnFx.everyone)]}"#)).isEmpty, "status 가 없는데 그렸다")
        #expect(AppNoticeRules.cards(nil).isEmpty)
        #expect(AppNoticeText.defaultLinkTitle == "자세히 보기" && AppNoticeText.dismiss == "공지 닫기" && AppNoticeText.accessibilityHeading == "운영자 공지")
    }

    @Test("② 고르기: 닫은 것 빼고 · 그룹 대상은 겹칠 때만 · 모르면 그룹 공지 없음 · 서버 순서 첫 장")
    func pick() {
        let all = AppNoticeCard(id: "all", title: "t", body: "b", linkURL: nil, linkLabel: nil, teamIDs: [])
        let group = AppNoticeCard(id: "g", title: "t", body: "b", linkURL: nil, linkLabel: nil, teamIDs: ["team-a", "team-b"])
        #expect(AppNoticeRules.pick([group, all], dismissed: [], myGroupIDs: ["team-b"])?.id == "g")
        #expect(AppNoticeRules.pick([group, all], dismissed: [], myGroupIDs: ["team-z"])?.id == "all")
        #expect(AppNoticeRules.pick([group, all], dismissed: [], myGroupIDs: nil)?.id == "all", "내 그룹을 모르는데 그룹 공지를 그렸다")
        #expect(AppNoticeRules.pick([group, all], dismissed: [], myGroupIDs: [])?.id == "all")
        #expect(AppNoticeRules.pick([group, all], dismissed: ["g"], myGroupIDs: ["team-a"])?.id == "all")
        #expect(AppNoticeRules.pick([group, all], dismissed: ["g", "all"], myGroupIDs: ["team-a"]) == nil)
        #expect(AppNoticeRules.pick([], dismissed: [], myGroupIDs: nil) == nil)
    }
}

// MARK: - ③~⑥ 스토어

@MainActor
@Suite(.serialized) struct V1025AppNoticeStoreTests {
    private func notices(_ h: NowHarness) -> [MobileStubRequest] { h.requests("rpc.app_notice_feed") }

    private func launched(_ response: MobileStubResponse? = AnFx.feed(AnFx.everyone), userID: String = NowStubServer.me) async -> NowHarness {
        let h = NowHarness(userID: userID)
        h.server.override("rpc.app_notice_feed", response)
        await h.launch()
        return h
    }

    private func settleNotice(_ h: NowHarness) async {
        #expect(await baseWaitUntil { !h.store.appNotice.isRefreshing })
        await h.barrier()
    }

    @Test("③ 첫 활성화에 묻는다(p_platform ios) · 카드가 선다 · 5분 안 다시 활성화는 안 묻는다 · 지나면 묻는다")
    func timingAndThrottle() async throws {
        let h = await launched()
        defer { h.tearDown() }
        let before = notices(h).count
        h.store.appNotice.appDidBecomeActive()
        await settleNotice(h)
        #expect(notices(h).count == before + 1)
        let body = try #require(notices(h).last?.bodyText)
        #expect(body == #"{"p_platform":"ios"}"#, "\(body)")
        let card = try #require(h.store.appNotice.visibleNotice(myGroupIDs: nil))
        #expect(card.id == "n-1" && card.title == "점검 안내" && card.linkLabel == "자세히")

        h.clock.advance(299)
        h.store.appNotice.appDidBecomeActive()
        await settleNotice(h)
        #expect(notices(h).count == before + 1, "5분 안에 또 물었다")
        h.clock.advance(2)
        h.store.appNotice.appDidBecomeActive()
        await settleNotice(h)
        #expect(notices(h).count == before + 2, "5분이 지났는데 안 물었다")

        // app_config 는 스로틀 없이.
        h.store.appNotice.serverConfigDidChange()
        await settleNotice(h)
        #expect(notices(h).count == before + 3)
        #expect(h.violations.isEmpty, "\(h.violations)")
    }

    @Test("④ 날아가는 중 두 번 더 불러도 끝난 뒤 한 번만 더(합쳐 두 번)")
    func inFlightCoalesces() async {
        let h = await launched(AnFx.feed(AnFx.everyone, delay: 0.3))
        defer { h.tearDown() }
        await settleNotice(h)
        let before = notices(h).count
        h.store.appNotice.serverConfigDidChange()
        #expect(h.store.appNotice.isRefreshing)
        h.store.appNotice.serverConfigDidChange()
        h.store.appNotice.serverConfigDidChange()
        #expect(await baseWaitUntil(turns: 1000) { notices(h).count == before + 2 && !h.store.appNotice.isRefreshing })
        try? await Task.sleep(for: .milliseconds(400))
        await settleNotice(h)
        #expect(notices(h).count == before + 2, "겹친 부름을 따로따로 보냈다")
    }

    @Test("⑤ 실패 · 함수 없음 · status 모름 → 카드 없음 · 받아 둔 카드도 내린다(지어내지 않는다)")
    func failuresShowNothing() async {
        for (label, response) in [("함수 없음", MobileStubResponse.missingFunction("app_notice_feed")),
                                  ("연결 실패", .networkFailure()),
                                  ("status 모름", AnFx.feed(AnFx.everyone, status: "weird")),
                                  ("JSON 아님", .json("<html>"))] {
            let h = await launched()
            defer { h.tearDown() }
            h.store.appNotice.serverConfigDidChange()
            await settleNotice(h)
            #expect(h.store.appNotice.visibleNotice(myGroupIDs: nil) != nil, "\(label): 전제 — 카드가 섰다")
            h.server.override("rpc.app_notice_feed", response)
            h.store.appNotice.serverConfigDidChange()
            await settleNotice(h)
            #expect(h.store.appNotice.visibleNotice(myGroupIDs: nil) == nil, "\(label): 실패인데 지난 카드를 남겼다")
        }
    }

    @Test("⑥ 닫기는 계정별로 기기에 남는다 · 같은 id 는 다시 안 뜨고 새 id 는 뜬다 · 로그아웃 reset 은 저장본을 안 지운다 · 다른 계정은 자기 것")
    func dismissPerAccount() async throws {
        let h = await launched()
        defer { h.tearDown() }
        h.store.appNotice.serverConfigDidChange()
        await settleNotice(h)
        let card = try #require(h.store.appNotice.visibleNotice(myGroupIDs: nil))
        h.store.appNotice.dismiss(card.id)
        #expect(h.store.appNotice.visibleNotice(myGroupIDs: nil) == nil)
        #expect(h.storage.defaults.array(forKey: AppNoticeRules.dismissedKey(userID: NowStubServer.me)) as? [String] == ["n-1"])
        h.store.appNotice.serverConfigDidChange()
        await settleNotice(h)
        #expect(h.store.appNotice.visibleNotice(myGroupIDs: nil) == nil, "닫은 공지가 다시 떴다")

        h.server.override("rpc.app_notice_feed", AnFx.feed(#"{"id":"n-2","title":"새 공지","body":"새 본문"}"#))
        h.store.appNotice.serverConfigDidChange()
        await settleNotice(h)
        #expect(h.store.appNotice.visibleNotice(myGroupIDs: nil)?.id == "n-2", "새 id 가 안 떴다")

        h.store.appNotice.reset()
        #expect(h.store.appNotice.cards.isEmpty)
        #expect(h.storage.defaults.array(forKey: AppNoticeRules.dismissedKey(userID: NowStubServer.me)) as? [String] == ["n-1"],
                "로그아웃이 닫은 공지 기억을 지웠다")

        // 다른 계정: 자기 저장본(비어 있음) — 앞 계정이 닫은 n-1 이 뜬다.
        h.server.override("rpc.app_notice_feed", AnFx.feed(AnFx.everyone))
        await h.signIn(as: NowStubServer.mint)
        h.store.appNotice.reset()
        h.store.appNotice.serverConfigDidChange()
        await settleNotice(h)
        #expect(h.store.appNotice.visibleNotice(myGroupIDs: nil)?.id == "n-1", "앞 계정이 닫은 공지를 다른 계정에서도 숨겼다")
    }

    @Test("⑥ 상한: 닫은 id 는 50개까지 — 오래된 것부터 버린다")
    func dismissedLimit() async {
        let h = await launched()
        defer { h.tearDown() }
        for index in 0..<52 { h.store.appNotice.dismiss("d-\(index)") }
        let stored = h.storage.defaults.array(forKey: AppNoticeRules.dismissedKey(userID: NowStubServer.me)) as? [String] ?? []
        #expect(stored.count == 50)
        #expect(stored.first == "d-2" && stored.last == "d-51")
    }
}

// MARK: - ⑦ 배선

@Suite struct V1025AppNoticeWiringTests {
    @Test("배선: 지금 탭 활성화 · 로그아웃 · app_config · 지금 탭 맨 위 카드(업데이트 안내 위) · 그룹 목록 받음 깃발")
    func wiring() throws {
        let store = try AnFx.code("Sources/CheckMobileKit/Now/NowStore.swift")
        #expect(store.contains("appNotice = AppNoticeStore(context: context)"))
        #expect(store.contains("appNotice.appDidBecomeActive()"))
        #expect(store.contains("appNotice.reset()"))
        let sync = try AnFx.code("Sources/CheckMobileKit/Groups/GroupsSync.swift")
        #expect(sync.contains("self?.context.links.now?.appNotice.serverConfigDidChange()"), "app_config 가 공지를 다시 안 읽는다")
        let tab = try AnFx.code("Sources/CheckMobileKit/Now/NowTab.swift")
        let card = try #require(tab.range(of: "store.appNotice.visibleNotice(myGroupIDs: store.context.links.groups?.myGroupIDsForNotice)"))
        let update = try #require(tab.range(of: "if store.showsUpdateNotice {"))
        #expect(card.lowerBound < update.lowerBound, "공지 카드가 업데이트 안내 아래에 있다")
        #expect(tab.contains("store.appNotice.dismiss(card.id)"))
        let groups = try AnFx.code("Sources/CheckMobileKit/Groups/GroupsStore.swift")
        #expect(groups.contains("package var myGroupIDsForNotice: Set<String>? { itemsLoaded ? Set(items.map(\\.id)) : nil }"))
        #expect(groups.contains("if !itemsLoaded { itemsLoaded = true }") && groups.contains("itemsLoaded = false"))
        let view = try AnFx.code("Sources/CheckMobileKit/Now/AppNoticeCardView.swift")
        #expect(view.contains("MessagesBubbleMarkdown.follow(link)"), "링크를 여는 자리에서 한 번 더 안 본다")
        #expect(view.contains(".lineLimit(AppNoticeRules.bodyLineLimit)") && view.contains(".accessibilityLabel(Text(AppNoticeText.dismiss))"))
    }
}
