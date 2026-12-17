import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔아이폰 1.0.24 · A02 본인 루비 내역〕 공용 코어(`RubyLedger.swift` — 전선 · 글 · 스토어)는 `RubyLedgerCoreTests` 가 잰다.
/// 여기서는 폰이 붙인 것: 나 탭 스토어 소유 · 계정 비우기 · 화면 갈래 · 꼬리 저절로 읽기 규칙 · 상점 문 · 데모 픽스처 · 소스 계약.
@MainActor
@Suite("1.0.24 — 루비 내역(A02)", .serialized)
struct V1024RubyLedgerViewTests {
    static let seoul = TimeZone(identifier: "Asia/Seoul")!

    static func page(_ ids: [Int64], next: Int64?, balance: Int? = 120) -> RubyLedgerPage {
        RubyLedgerPage(balance: balance, items: ids.map { id in
            RubyLedgerItem(id: id, at: Date(timeIntervalSince1970: 1_789_621_500 - Double(14400 - id) * 60), kstDay: "2026-09-17",
                           delta: -4, balanceAfter: 120, kind: "ultra", label: "울트라 사기")
        }, nextBeforeID: next)
    }

    private static func launched(_ label: String) async -> PushHarness {
        let harness = PushHarness(label: label)
        await harness.launchSignedIn()
        await baseYield(turns: 30)
        return harness
    }

    private static func requests(_ harness: PushHarness, _ rpc: String) -> [MobileStubRequest] {
        baseRequests(host: harness.host).filter { $0.rpcName == rpc }
    }

    // MARK: 화면 갈래(순수)

    @Test("갈래: 처음 = 불러오는 중 · 404 = 볼 수 없어요 · 실패(줄 없음) = 실패 · 빈 쪽 = 빈 · 줄 = 목록 · 꼬리: 더 있음 → 저절로 · 끝")
    func phases() {
        let ledger = RubyLedgerStore()
        #expect(MeRubyLedgerRules.phase(ledger) == .loading)
        ledger.applyFirstPage(Self.page([], next: nil))
        #expect(MeRubyLedgerRules.phase(ledger) == .empty)
        ledger.applyFirstPage(Self.page([14400, 14399], next: 14399))
        #expect(MeRubyLedgerRules.phase(ledger) == .list(refreshFailed: false))
        #expect(MeRubyLedgerRules.footer(ledger) == .more && MeRubyLedgerRules.autoLoads(ledger))
        ledger.applyNextPage(Self.page([14398], next: nil), cursor: 14399)
        #expect(MeRubyLedgerRules.footer(ledger) == .end && !MeRubyLedgerRules.autoLoads(ledger), "끝인데 또 묻는다")
        #expect(ledger.items.map(\.id) == [14400, 14399, 14398])
    }

    @Test("꼬리 열쇠: 커서가 바뀌거나 첫 쪽 읽기가 끝나면 다시 잰다 — 같은 커서로 돌아온 다시 열기에서 '불러오는 중'에 멈추지 않게")
    func autoLoadKey() {
        let ledger = RubyLedgerStore()
        ledger.applyFirstPage(Self.page([14400], next: 14400))
        let first = MeRubyLedgerRules.autoLoadKey(ledger)
        ledger.applyNextPage(Self.page([14390], next: 14390), cursor: 14400)
        #expect(MeRubyLedgerRules.autoLoadKey(ledger) != first)
        ledger.applyFirstPage(Self.page([14400], next: 14400))
        #expect(MeRubyLedgerRules.autoLoadKey(ledger) == first, "같은 상태인데 열쇠가 다르다")
        ledger.applyNextPage(Self.page([], next: nil), cursor: 14400)
        #expect(MeRubyLedgerRules.autoLoadKey(ledger).hasPrefix("end|"))
    }

    @Test("머리 잔액: 응답 → 앱이 아는 잔액 → 둘 다 모르면 칸을 뺀다(nil — '–' 를 그리지 않는다) · 받음은 0 도 초록")
    func balanceAndColor() {
        #expect(MeRubyLedgerRules.balance(ledger: 125, known: 99) == 125)
        #expect(MeRubyLedgerRules.balance(ledger: nil, known: 99) == 99)
        #expect(MeRubyLedgerRules.balance(ledger: nil, known: nil) == nil)
        func item(_ delta: Int) -> RubyLedgerItem {
            RubyLedgerItem(id: 1, at: .now, kstDay: "2026-09-17", delta: delta, balanceAfter: 0, kind: "x", label: "가")
        }
        #expect(MeRubyLedgerRules.isGain(item(20)) && MeRubyLedgerRules.isGain(item(0)) && !MeRubyLedgerRules.isGain(item(-4)))
    }

    @Test("줄 아래 글: 덧붙임 · 24시간제 시각(기기 시간대) · 덧붙임이 없으면 시각만")
    func subline() {
        let at = Date(timeIntervalSince1970: 1_789_621_500) // 2026-09-17 14:05 KST
        let prize = RubyLedgerItem(id: 1, at: at, kstDay: "2026-09-17", delta: 8, balanceAfter: 94, kind: "duel_prize", label: "1:1 오목 상금",
                                   detail: "판돈 5 · 수수료 2")
        #expect(MeRubyLedgerRules.subline(prize, timeZone: Self.seoul) == "판돈 5 · 수수료 2 · 14:05")
        let plain = RubyLedgerItem(id: 2, at: at, kstDay: "2026-09-17", delta: -50, balanceAfter: 101, kind: "gacha", label: "뽑기")
        #expect(MeRubyLedgerRules.subline(plain, timeZone: Self.seoul) == "14:05")
    }

    // MARK: 앱에 붙은 것(시험 서비스)

    @Test("나 탭 스토어가 내역을 쥔다: 열기 → ruby_ledger_page(p_limit 30) · 줄 · 잔액 · 상점 칩 잔액은 그대로 · 로그아웃 → 비움")
    func storeWiring() async throws {
        let harness = await Self.launched("rubyledger-wire")
        defer { harness.tearDown() }
        let me = harness.model.me
        harness.model.gomokuHost.rubyBalance = 77
        harness.rpc.mutate {
            $0["ruby_ledger_page"] = .json(#"{"status":"ok","balance":125,"items":[{"id":9,"at":"2026-09-17T04:54:42Z","kst_day":"2026-09-17","delta":-4,"balance_after":125,"kind":"ultra","label":"울트라 사기","extra":{"count":3}}],"next_before_id":null}"#)
        }
        await me.rubyLedger.open()?.value
        let body = try #require(Self.requests(harness, "ruby_ledger_page").first?.bodyText)
        #expect(body.contains(#""p_limit":30"#))
        #expect(me.rubyLedger.items.map(\.id) == [9] && me.rubyLedger.balance == 125)
        #expect(MeRubyLedgerRules.phase(me.rubyLedger) == .list(refreshFailed: false) && MeRubyLedgerRules.footer(me.rubyLedger) == .end)
        #expect(me.rubyBalance == 77, "내역 잔액이 상점 칩 잔액을 덮었다")
        #expect(me.rubyLedger.items.first?.detail == "3개")

        await harness.model.session.signOut()
        #expect(me.rubyLedger.items.isEmpty && me.rubyLedger.balance == nil && !me.rubyLedger.hasLoaded, "로그아웃 뒤 앞 사람 내역이 남았다")
    }

    @Test("함수 없는 서버(404) → '지금은 루비 내역을 볼 수 없어요' 갈래 · 실패 줄이 아니다 · 서버 오류 → 실패 갈래")
    func unavailableAndFailed() async throws {
        let harness = await Self.launched("rubyledger-404")
        defer { harness.tearDown() }
        let ledger = harness.model.me.rubyLedger
        harness.rpc.mutate { $0.removeValue(forKey: "ruby_ledger_page") }
        await ledger.open()?.value
        #expect(MeRubyLedgerRules.phase(ledger) == .unavailable)
        harness.rpc.mutate { $0["ruby_ledger_page"] = .json(#"{"message":"boom"}"#, status: 500) }
        await ledger.open()?.value
        #expect(MeRubyLedgerRules.phase(ledger) == .failed)

        // 받아 둔 줄이 있는 채 다시 열다 실패 → 줄은 그대로 · 위에 실패 한 줄.
        harness.rpc.mutate { $0["ruby_ledger_page"] = .json(#"{"status":"ok","balance":5,"items":[{"id":3,"at":"2026-09-17T04:54:42Z","kst_day":"2026-09-17","delta":5,"balance_after":5,"kind":"welcome","label":"가입 선물"}],"next_before_id":null}"#) }
        await ledger.open()?.value
        #expect(MeRubyLedgerRules.phase(ledger) == .list(refreshFailed: false))
        harness.rpc.mutate { $0["ruby_ledger_page"] = .json(#"{"message":"boom"}"#, status: 500) }
        await ledger.open()?.value
        #expect(MeRubyLedgerRules.phase(ledger) == .list(refreshFailed: true), "다시 읽기 실패를 숨겼다")
        #expect(ledger.items.map(\.id) == [3], "실패에 받아 둔 줄을 버렸다")
    }

    @Test("데모 픽스처: 첫 쪽 일곱 줄 · 잔액 120(상점 픽스처와 같음) · 서울 날짜 셋 — 데모 시계로 오늘 · 어제 · 9월 14일 월요일 · 잔액이 줄마다 이어진다")
    func demoFixture() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/CheckMobileKit/Demo/Fixtures/me/rpc.ruby_ledger_page.json")
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let page = try #require(try decoder.decode(RubyLedgerResponse.self, from: Data(contentsOf: url)).page)
        #expect(page.items.count == 7 && page.balance == 120 && page.nextBeforeID == nil)
        let headings = RubyLedgerDay.sections(page.items).map { RubyLedgerDay.heading($0.day, now: MobileClock.demoInstant) }
        #expect(headings == ["오늘", "어제", "9월 14일 월요일"])
        for (newer, older) in zip(page.items, page.items.dropFirst()) {
            #expect(newer.balanceAfter - newer.delta == older.balanceAfter, "\(newer.id) 앞 잔액이 \(older.id) 뒤 잔액과 다르다")
        }
    }

    // MARK: 소스 계약(주석 걷기)

    @Test("소스 계약: 상점 안내 아래 문 · 오른쪽 위 알약이 내역을 연다 · 나 탭 칩은 상점 그대로 · 목적지 · 열고 닫기 · 꼬리 열쇠 · 탭 막대 숨김 · 계정 비우기")
    func wiring() throws {
        func code(_ path: String) throws -> String { try IntegrationContractTests.code(path).filter { !$0.isWhitespace } }
        let shop = try code("Sources/CheckMobileKit/Me/MeCharacterViews.swift")
        let lede = try #require(shop.range(of: "Text(MeText.shopLede)")?.upperBound)
        let entry = try #require(shop.range(of: "MeRubyLedgerEntryRow{openLedger()}")?.lowerBound)
        let failure = try #require(shop.range(of: "ifstore.shopState.hasFailed,!store.shopState.hasLoaded{")?.lowerBound)
        #expect(lede < entry && entry < failure, "문이 안내 글 바로 아래가 아니다")
        #expect(shop.contains("RubyBalanceChip(store.rubyBalance,style:.toolbar,hint:RubyLedgerText.openHint){openLedger()}"))
        #expect(shop.contains("store.context.router.push(MeDestination.rubyLedger,on:.me)"))
        let tab = try code("Sources/CheckMobileKit/Me/MeTab.swift")
        #expect(tab.contains("case.rubyLedger:MeRubyLedgerView(store:store)"))
        // 〔새 디자인 2단계〕 나 탭 무대의 루비는 작은 머리 알약(C11 `RubyHeaderPill` 30)이다 — 여는 곳은 그대로 상점.
        #expect(tab.contains("RubyHeaderPill(balance:store.rubyBalance,hint:\"상점열기\",size:.small){store.context.router.push(MeDestination.shop,on:.me)}"),
                "나 탭 머리 칩이 상점이 아닌 곳을 연다")
        let view = try code("Sources/CheckMobileKit/Me/MeRubyLedgerView.swift")
        for needle in [".onAppear{ledger.open()}", ".onDisappear{ledger.close()}", ".task(id:MeRubyLedgerRules.autoLoadKey(ledger)){ifMeRubyLedgerRules.autoLoads(ledger){ledger.loadMore()}}",
                       ".hidesTabBar(for:.shop)", "MeRubyLedgerRules.balance(ledger:ledger.balance,known:store.rubyBalance)",
                       ".accessibilityLabel(Text(RubyLedgerText.spoken(item)))", "RubyLedgerDay.heading(section.day,now:now)",
                       "Button(MobileLoadText.retry){ledger.loadMore()}"] {
            #expect(view.contains(needle), "\(needle)")
        }
        #expect(!view.contains("onAppear{if"), "꼬리를 줄 번호로 재지 않는다(안드로이드 함정)")
        let store = try code("Sources/CheckMobileKit/Me/MeStore.swift")
        #expect(store.contains("rubyLedger=RubyLedgerStore(host:context.gomokuHost)"))
        #expect(store.contains("aiLimits.reset()rubyLedger.reset()"))
    }
}
