import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 루비 내역(0.4.4 · 기능 조사 A02) — 맥 몫. 계약 `.claude/feature-survey-1206/server/A02-ruby-ledger-page-contract.md`.
// 재는 것: 맥 배선(사람이 누를 때만 묻는다 · 상점 자리 · 계정 바뀌면 비운다) · 화면(예산 안 · 받음 초록 / 씀 초록 아님).
// 전선 · 줄 규칙 · 스토어는 공용 시험 `Tests/CheckMobileKitTests/RubyLedgerCoreTests.swift`(아이폰이 같은 커밋을 가져간다).

private let rlMe = "00000000-0000-0000-0000-0000000000a1"
private let rlSeoul = TimeZone(identifier: "Asia/Seoul")!
/// 2026-12-06 12:00 서울(일요일).
private let rlNow = ISO8601DateFormatter().date(from: "2026-12-06T03:00:00Z")!

private enum RL {
    static func row(_ id: Int64, at: String = "2026-12-06T01:54:42.123+00:00", day: String? = "2026-12-06", delta: Int,
                    after: Int, kind: String = "ultra", game: String? = nil, label: String? = "울트라 사기",
                    extra: String? = nil) -> String {
        var parts = [#""id":\#(id)"#, #""at":"\#(at)""#, #""delta":\#(delta)"#, #""balance_after":\#(after)"#, #""kind":"\#(kind)""#]
        if let day { parts.append(#""kst_day":"\#(day)""#)}
        parts.append(game.map { #""game":"\#($0)""# } ?? #""game":null"#)
        if let label { parts.append(#""label":"\#(label)""#) }
        if let extra { parts.append(#""extra":\#(extra)"#) }
        return "{" + parts.joined(separator: ",") + "}"
    }

    static func page(_ rows: [String], balance: Int = 125, next: Int64?) -> String {
        #"{"status":"ok","balance":\#(balance),"items":[\#(rows.joined(separator: ","))],"next_before_id":\#(next.map(String.init) ?? "null")}"#
    }

    /// 첫 쪽(3줄 · 다음 있음)과 둘째 쪽(2줄 · 끝).
    static let first = page([
        row(14400, delta: -4, after: 125, extra: #"{"count":1}"#),
        row(14390, at: "2026-12-06T00:10:00Z", delta: 30, after: 129, kind: "work_mission", label: "근무 3시간 미션",
            extra: #"{"hours":3,"lap":1}"#),
        row(14371, at: "2026-12-05T11:00:00Z", day: "2026-12-05", delta: 8, after: 99, kind: "duel_prize", game: "gomoku",
            label: "1:1 오목 상금", extra: #"{"stake":5,"gross":10,"fee":2}"#),
    ], next: 14371)
    static let second = page([
        row(14300, at: "2026-12-01T09:00:00Z", day: "2026-12-01", delta: -30, after: 91, kind: "megaphone", label: "확성기",
            extra: #"{"recipients":46}"#),
        row(14200, at: "2026-11-30T09:00:00Z", day: "2026-11-30", delta: 100, after: 121, kind: "welcome", label: "가입 선물"),
    ], next: nil)

    static let missing = GomokuStubProtocol.Reply(
        status: 404, body: #"{"code":"PGRST202","message":"Could not find the function public.ruby_ledger_page in the schema cache"}"#)

    static func serviceDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }

    static func decode(_ json: String, decoder: JSONDecoder = serviceDecoder()) throws -> RubyLedgerResponse {
        try decoder.decode(RubyLedgerResponse.self, from: Data(json.utf8))
    }

    static func item(_ id: Int64, day: String = "2026-12-06", delta: Int, after: Int, label: String = "울트라 사기",
                     detail: String? = nil, at: Date = rlNow) -> RubyLedgerItem {
        RubyLedgerItem(id: id, at: at, kstDay: day, delta: delta, balanceAfter: after, kind: "ultra", label: label, detail: detail)
    }
}

/// 내역 시험용 맥 스토어(스텁 서버 · 로그인 상태).
@MainActor
private func rlStore(_ label: String, function: String = #function,
                     handler: @escaping GomokuStubProtocol.Handler) -> (WorkTimerStore, String) {
    let host = "rl-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host, handler: handler)
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let store = WorkTimerStore(service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                               defaults: CheckTestScratch.defaults("rl-" + label, function: function))
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: rlMe)
    store.characterDefaults = CheckTestScratch.defaults("rl-character-" + label, function: function)
    return (store, host)
}

private func rlCalls(_ host: String) -> [GomokuStubProtocol.Call] {
    GomokuStubProtocol.calls(host: host, rpc: "ruby_ledger_page")
}

// MARK: - 맥 배선

@Suite("루비 내역 — 맥 배선(상점 자리 · 사람이 누를 때만)", .serialized)
@MainActor
struct RubyLedgerMacWiringTests {
    @Test("상점을 열어도 묻지 않는다 · '내역'을 눌러야 상점 자리에 서고 한 번 묻는다 · [뒤로]는 상점으로")
    func opensOnlyFromTheShop() async {
        let (store, host) = rlStore("wiring") { rpc, _, _ in
            rpc == "ruby_ledger_page" ? .init(body: RL.first) : nil
        }
        store.openRubyLedger()
        #expect(!store.isRubyLedgerShowing && rlCalls(host).isEmpty, "상점이 닫혀 있는데 내역이 열렸다")

        store.toggleShopPanel()
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(store.isShopPanelVisible && !store.isRubyLedgerShowing)
        #expect(rlCalls(host).isEmpty, "상점 열기가 루비 내역을 묻는다(사람이 누른 자리에서만 부른다)")

        store.openRubyLedger()
        #expect(store.isRubyLedgerShowing)
        try? await Task.sleep(nanoseconds: 50_000_000)
        for _ in 0..<40 where store.rubyLedger.isLoading { try? await Task.sleep(nanoseconds: 25_000_000) }
        #expect(rlCalls(host).count == 1)
        #expect(store.rubyLedger.items.count == 3)

        store.closeRubyLedger()
        #expect(store.isShopPanelVisible && !store.isRubyLedgerShowing, "[뒤로]가 상점까지 닫았다")

        store.openRubyLedger()
        store.closeShopPanel()
        #expect(!store.isShopPanelVisible && !store.rubyLedger.isOpen, "상점을 닫았는데 내역이 열린 채다")
        store.toggleShopPanel()
        #expect(store.isShopPanelVisible && !store.isRubyLedgerShowing, "상점이 첫 화면이 아니라 내역으로 열렸다")
        store.closeShopPanel()
    }

    @Test("로그아웃 · 계정 바꾸기 — 받아 둔 내역을 비운다")
    func signOutClearsTheLedger() async {
        let (store, _) = rlStore("signout") { rpc, _, _ in
            rpc == "ruby_ledger_page" ? .init(body: RL.first) : nil
        }
        await store.rubyLedger.open()?.value
        #expect(store.rubyLedger.items.count == 3 && store.rubyLedger.balance == 125)
        store.clearPersistedSession()
        #expect(store.rubyLedger.items.isEmpty && store.rubyLedger.balance == nil && !store.rubyLedger.isOpen)
        await store.rubyLedger.open()?.value
        #expect(store.rubyLedger.items.isEmpty)
    }

    @Test("소스 — 상점 자리 디스패치 · 상점 머리의 문 · 부르는 자리는 사람 손뿐 · 전선 이름은 코어 한 곳")
    func sourceContract() throws {
        let sources = try V0325TooltipTests.strippedSources()
        let menu = try #require(sources["CheckMenuView.swift"])
        #expect(menu.contains("} else if store.isRubyLedgerShowing { CheckRubyLedgerPanel("), "상점 자리가 내역 페이지를 안 그린다")
        let shop = try #require(sources["CheckShopPanel.swift"])
        #expect(shop.contains("store.openRubyLedger()"), "상점 머리에 내역 문이 없다")
        // 문 둘 — '루비 내역 ›' · 잔액 칩(안드로이드 판 13 과 같다).
        #expect(shop.components(separatedBy: "store.openRubyLedger()").count - 1 == 2, "상점 머리의 내역 문은 글 · 칩 둘이다")
        #expect(shop.contains("Text(\"\\(RubyLedgerText.entry) ›\")"), "문 글이 공용 글(루비 내역)이 아니다")
        let panel = try #require(sources["CheckRubyLedgerPanel.swift"])
        #expect(panel.contains("RubyLedgerText.time(item.at"), "시각을 공용 24시간제 글로 쓰지 않는다")
        #expect(panel.contains("Text(RubyLedgerText.reachedEnd)"), "목록 끝 글이 없다")
        let opens = sources.filter { $0.value.contains("openRubyLedger(") || $0.value.contains("rubyLedger.open(") }.keys.sorted()
        #expect(opens == ["CheckShopPanel.swift", "WorkTimerStoreRubyLedger.swift"], "내역을 여는 자리가 늘었다: \(opens)")
        let refreshes = sources.filter { $0.value.contains("rubyLedger.refresh(") }.keys.sorted()
        #expect(refreshes == ["CheckRubyLedgerPanel.swift"], "[다시 시도] 밖에서 내역을 다시 묻는다: \(refreshes)")
        let loadMores = sources.filter { $0.value.contains("ledger.loadMore(") || $0.value.contains("Ledger.loadMore(") }.keys.sorted()
        #expect(loadMores == ["CheckRubyLedgerPanel.swift"])
        // strippedSources 는 CheckCore 파일도 파일 이름 열쇠로 싣는다 — 공용 RubyLedger.swift 밖에서만 찾는다.
        let wireNameOwners = sources.filter { $0.value.contains("\"ruby_ledger_page\"") }.keys.sorted()
        #expect(wireNameOwners == ["RubyLedger.swift"], "전선 이름을 공용 코어 밖에서 따로 쓴다: \(wireNameOwners)")
        let core = try String(contentsOf: CheckCoreSourceLayout.repoRoot.appendingPathComponent("Sources/CheckCore/RubyLedger.swift"),
                              encoding: .utf8)
        #expect(core.contains("\"ruby_ledger_page\""))
    }
}

// MARK: - 화면

@Suite("루비 내역 — 화면(PNG)", .serialized)
@MainActor
struct RubyLedgerRenderTests {
    static func save(_ bitmap: NSBitmapImageRep, name: String) {
        let dir = ProcessInfo.processInfo.environment["FEATURE_SHOTS_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("check-ruby-ledger", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: dir.appendingPathComponent(name))
    }

    /// `CheckTheme.working`(받음 초록) 근처 픽셀 수.
    static func greenPixels(_ rep: NSBitmapImageRep) -> Int {
        var count = 0
        for y in stride(from: 0, to: rep.pixelsHigh, by: 1) {
            for x in stride(from: 0, to: rep.pixelsWide, by: 1) {
                guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                if c.greenComponent > 0.7, c.redComponent < 0.5, c.blueComponent > 0.4, c.blueComponent < 0.8,
                   c.greenComponent - c.redComponent > 0.35 { count += 1 }
            }
        }
        return count
    }

    static func panel(_ store: WorkTimerStore) -> some View {
        CheckRubyLedgerPanel(store: store, clipsOverflowInsteadOfScroll: true, now: { rlNow }, timeZone: rlSeoul, onBack: {})
    }

    static func ledgerStore(_ label: String, function: String = #function, page: String?) -> WorkTimerStore {
        let (store, _) = rlStore(label, function: function) { _, _, _ in nil }
        if let page, let parsed = try? RL.decode(page).page { store.rubyLedger.applyFirstPage(parsed) }
        return store
    }

    @Test("목록 — 날짜 머리 · 줄 · 더 보기가 패널 예산 안이다 · 받음 줄만 초록")
    func listRendersWithinBudget() throws {
        let store = Self.ledgerStore("render-list", page: RL.first)
        let rep = try #require(V0317ShopTests.bitmap(Self.panel(store), width: CheckMenuView.contentColumnWidth))
        let height = CGFloat(rep.pixelsHigh) / 2
        let budget = 700 - ShopPanelGridBudget.popoverChromeOutsidePanel
        #expect(height <= budget, "페이지가 \(height)pt — 패널 예산 \(budget)pt 를 넘는다")
        Self.save(rep, name: "ruby-ledger-page.png")
        #expect(Self.greenPixels(rep) > 40, "받음(+30 · +8) 줄에 초록이 없다")

        let spendOnly = Self.ledgerStore("render-spend", page: RL.page([
            RL.row(2, delta: -4, after: 10), RL.row(1, delta: -30, after: 14, kind: "megaphone", label: "확성기"),
        ], next: nil))
        let spendRep = try #require(V0317ShopTests.bitmap(Self.panel(spendOnly), width: CheckMenuView.contentColumnWidth))
        #expect(Self.greenPixels(spendRep) < 10, "쓴 줄만 있는데 초록이 칠해졌다")
        Self.save(spendRep, name: "ruby-ledger-spend-only.png")
    }

    @Test("많은 줄 — 상한에서 잘리고 예산을 넘지 않는다")
    func longListIsCapped() throws {
        let rows = (0..<60).map { i in
            RL.row(Int64(1_000 - i), at: "2026-12-0\(6 - i / 15)T0\(i % 9):00:00Z", day: "2026-12-0\(6 - i / 15)",
                   delta: i.isMultiple(of: 3) ? 10 : -4, after: 200 - i)
        }
        let store = Self.ledgerStore("render-long", page: RL.page(rows, next: 940))
        let rep = try #require(V0317ShopTests.bitmap(Self.panel(store), width: CheckMenuView.contentColumnWidth))
        let budget = 700 - ShopPanelGridBudget.popoverChromeOutsidePanel
        #expect(CGFloat(rep.pixelsHigh) / 2 <= budget)
        Self.save(rep, name: "ruby-ledger-long.png")
    }

    @Test("빈 · 불러오는 중 · 실패 · 닫힘이 서로 다른 그림이다")
    func statesDiffer() async throws {
        let empty = Self.ledgerStore("render-empty", page: RL.page([], next: nil))
        let loading = Self.ledgerStore("render-loading", page: nil)
        let (failedStore, _) = rlStore("render-failed") { rpc, _, _ in
            rpc == "ruby_ledger_page" ? .init(status: 500, body: "{}") : nil
        }
        await failedStore.rubyLedger.open()?.value
        let (closedStore, _) = rlStore("render-closed") { rpc, _, _ in rpc == "ruby_ledger_page" ? RL.missing : nil }
        await closedStore.rubyLedger.open()?.value
        #expect(failedStore.rubyLedger.loadFailed && closedStore.rubyLedger.isAvailable == false)

        let width = CheckMenuView.contentColumnWidth
        let reps = try [empty, loading, failedStore, closedStore].map { try #require(V0317ShopTests.bitmap(Self.panel($0), width: width)) }
        for (i, name) in ["empty", "loading", "failed", "closed"].enumerated() { Self.save(reps[i], name: "ruby-ledger-\(name).png") }
        for i in 0..<reps.count {
            for j in (i + 1)..<reps.count {
                let a = reps[i], b = reps[j]
                let same = a.pixelsHigh == b.pixelsHigh && a.tiffRepresentation == b.tiffRepresentation
                #expect(!same, "상태 \(i) 와 \(j) 가 같은 그림이다")
            }
        }
        #expect(reps[2].pixelsHigh > reps[0].pixelsHigh, "실패 화면에 [다시 시도]가 없다")
    }
}
