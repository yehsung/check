@testable import CheckCore
import Foundation
import Testing

// 루비 내역(A02) — CheckCore 공용 시험(맥 0.4.4 가 만들고 아이폰이 같은 커밋을 cherry-pick 한다). 계약 `.claude/feature-survey-1206/server/A02-ruby-ledger-page-contract.md`.
// 재는 것: 전선(키 둘 · 두 디코더) · 줄 규칙(모르는 kind · 깨진 줄 · 중복 · 덧붙임) · 날짜 머리 · 스토어(쪽 넘기기 · 문 세 갈래 · 세대 가드).
// 맥 배선 · 화면은 `Tests/checkTests/RubyLedgerTests.swift`.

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

    static let missing = RubyLedgerStubProtocol.Reply(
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

/// 호스트별 응답 스크립트(이 파일 전용). (rpc, 본문, 같은 rpc 의 몇 번째 호출 0부터) → 응답. nil 이면 404 함수 없음.
final class RubyLedgerStubProtocol: URLProtocol, @unchecked Sendable {
    struct Reply: Sendable {
        var status: Int = 200
        var body: String
        var delay: TimeInterval = 0
    }

    struct Call: Sendable {
        let rpc: String
        let body: String
        var json: [String: Any] { (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any] ?? [:] }
    }

    typealias Handler = @Sendable (_ rpc: String, _ body: String, _ index: Int) -> Reply?

    private static let lock = NSLock()
    private nonisolated(unsafe) static var handlers: [String: Handler] = [:]
    private nonisolated(unsafe) static var callsByHost: [String: [Call]] = [:]

    static func register(host: String, handler: @escaping Handler) {
        lock.lock(); defer { lock.unlock() }
        handlers[host] = handler
        callsByHost[host] = []
    }

    static func calls(host: String, rpc: String) -> [Call] {
        lock.lock(); defer { lock.unlock() }
        return (callsByHost[host] ?? []).filter { $0.rpc == rpc }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let host = request.url?.host ?? ""
        let path = request.url?.path ?? ""
        let prefix = "/rest/v1/rpc/"
        let rpc = path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path
        let body = String(decoding: Self.bodyData(request), as: UTF8.self)
        Self.lock.lock()
        let index = (Self.callsByHost[host] ?? []).filter { $0.rpc == rpc }.count
        Self.callsByHost[host, default: []].append(Call(rpc: rpc, body: body))
        let handler = Self.handlers[host]
        Self.lock.unlock()
        let reply = handler?(rpc, body, index) ?? Reply(status: 404, body: #"{"code":"PGRST202","message":"Could not find the function in the schema cache"}"#)
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        let delivery = Delivery(proto: self, response: response, data: Data(reply.body.utf8))
        if reply.delay > 0 {
            DispatchQueue.global().asyncAfter(deadline: .now() + reply.delay) { delivery.run() }
        } else {
            delivery.run()
        }
    }

    private final class Delivery: @unchecked Sendable {
        let proto: RubyLedgerStubProtocol
        let response: HTTPURLResponse
        let data: Data

        init(proto: RubyLedgerStubProtocol, response: HTTPURLResponse, data: Data) {
            self.proto = proto
            self.response = response
            self.data = data
        }

        func run() {
            proto.client?.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
            proto.client?.urlProtocol(proto, didLoad: data)
            proto.client?.urlProtocolDidFinishLoading(proto)
        }
    }

    override func stopLoading() {}

    private static func bodyData(_ request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }
}

private struct RLHostError: Error {}

/// 시험 호스트(맥 `WorkTimerStore` · 폰 스토어 자리). 스토어는 호스트를 약참조로 든다 — 시험이 이 값을 쥔다.
@MainActor
private final class RLHost: GomokuStoreHost {
    var session: SupabaseSession?
    var sessionGeneration = 0
    let service: SupabaseWorkService
    var realtimeState: RealtimeState = .idle(.disabled)
    var rubyBalance: Int?
    let rubyLedger = RubyLedgerStore()

    init(service: SupabaseWorkService) {
        self.service = service
        session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: rlMe)
    }

    func withSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        guard let session else { throw RLHostError() }
        return try await operation(session)
    }

    func classifyAuthError(_ error: Error) -> AuthErrorDisposition { .transient }
}

/// 내역 시험용 호스트(스텁 서버 · 로그인 상태).
@MainActor
private func rlStore(_ label: String, handler: @escaping RubyLedgerStubProtocol.Handler) -> (RLHost, String) {
    let host = "rl-core-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    RubyLedgerStubProtocol.register(host: host, handler: handler)
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [RubyLedgerStubProtocol.self]
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: URLSession(configuration: configuration))
    let store = RLHost(service: service)
    store.rubyLedger.attach(host: store)
    return (store, host)
}

private func rlCalls(_ host: String) -> [RubyLedgerStubProtocol.Call] {
    RubyLedgerStubProtocol.calls(host: host, rpc: "ruby_ledger_page")
}

// MARK: - 전선 · 줄 규칙

@Suite("루비 내역 — 전선 · 줄 규칙")
struct RubyLedgerWireTests {
    @Test("요청은 키 둘을 언제나 싣는다 — 첫 쪽은 p_before_id null")
    func requestCarriesBothKeys() throws {
        let first = try JSONSerialization.jsonObject(with: JSONEncoder().encode(RubyLedgerPageRequest(pBeforeId: nil, pLimit: 30)))
            as? [String: Any]
        #expect(Set(first.map { Array($0.keys) } ?? []) == ["p_before_id", "p_limit"])
        #expect(first?["p_before_id"] is NSNull)
        #expect(first?["p_limit"] as? Int == 30)
        let next = try JSONSerialization.jsonObject(with: JSONEncoder().encode(RubyLedgerPageRequest(pBeforeId: 14371, pLimit: 30)))
            as? [String: Any]
        #expect(next?["p_before_id"] as? Int == 14371)
        #expect(SupabaseWorkService.rubyLedgerPageFunction == "ruby_ledger_page")
    }

    @Test("서비스 디코더 · 평범한 디코더가 같은 쪽을 만든다 — 잔액 · 줄 · 커서 · 덧붙임")
    func bothDecodersAgree() throws {
        let viaService = try #require(try RL.decode(RL.first).page)
        let viaPlain = try #require(try RL.decode(RL.first, decoder: JSONDecoder()).page)
        #expect(viaService == viaPlain)
        #expect(viaService.balance == 125)
        #expect(viaService.nextBeforeID == 14371)
        #expect(viaService.items.map(\.id) == [14400, 14390, 14371])
        #expect(viaService.items.map(\.delta) == [-4, 30, 8])
        #expect(viaService.items.map(\.balanceAfter) == [125, 129, 99])
        #expect(viaService.items.map(\.kstDay) == ["2026-12-06", "2026-12-06", "2026-12-05"])
        #expect(viaService.items[2].game == "gomoku")
        #expect(viaService.items[2].detail == "판돈 5", "상금 줄 덧붙임 — 서버가 fee 를 실어도 화면엔 판돈까지만(대표 10-22 · #d_zSMByzrU7v4y)")
        #expect(viaService.items[0].detail == nil, "울트라 1개는 덧붙임이 없다")
        #expect(viaService.items[1].detail == nil, "근무 미션은 label 이 다 말한다")
        let second = try #require(try RL.decode(RL.second).page)
        #expect(second.nextBeforeID == nil)
        #expect(second.items.first?.detail == "46명에게")
    }

    @Test("모르는 kind 는 label 로 선다 · 깨진 줄 · 같은 id 는 그 줄만 빠진다 · 모르는 extra 칸은 버린다")
    func unknownKindsAndBrokenRows() throws {
        let json = RL.page([
            RL.row(9, delta: 3, after: 10, kind: "season_bonus", label: "시즌 보너스", extra: #"{"mystery":{"a":1},"count":"x"}"#),
            RL.row(8, delta: 1, after: 7, label: nil),
            RL.row(7, delta: 1, after: 6, label: "   "),
            RL.row(9, delta: 99, after: 99, label: "중복"),
            #"{"id":"not-a-number","at":"2026-12-06T00:00:00Z","delta":1,"label":"깨짐"}"#,
            RL.row(6, at: "어제쯤", delta: 1, after: 5),
            RL.row(5, delta: -2, after: 5, kind: "ultra", extra: #"{"count":3}"#),
        ], next: 5)
        let page = try #require(try RL.decode(json).page)
        #expect(page.items.map(\.id) == [9, 5])
        #expect(page.items[0].label == "시즌 보너스" && page.items[0].kind == "season_bonus" && page.items[0].detail == nil)
        #expect(page.items[1].detail == "3개")
    }

    @Test("unauthorized · 모르는 status 는 쪽이 아니다(스토어가 실패로 접는다)")
    func unauthorizedIsNotAPage() throws {
        #expect(try RL.decode(#"{"status":"unauthorized"}"#).page == nil)
        #expect(try RL.decode(#"{"status":"weird","items":[]}"#).page == nil)
        #expect(try RL.decode(#"{"status":"ok","balance":0,"items":[],"next_before_id":null}"#).page
                == RubyLedgerPage(balance: 0, items: [], nextBeforeID: nil))
    }

    @Test("kst_day 가 없거나 깨졌으면 시각에서 서울 날짜를 만든다")
    func kstDayFallback() throws {
        let page = try #require(try RL.decode(RL.page([
            RL.row(3, at: "2026-12-05T16:30:00Z", day: nil, delta: 1, after: 1),
            RL.row(2, at: "2026-12-05T14:59:59Z", day: "12/05", delta: 1, after: 1),
        ], next: nil)).page)
        #expect(page.items.map(\.kstDay) == ["2026-12-06", "2026-12-05"])
    }

    @Test("숫자 글자 — 받음 + · 씀은 뺄셈 기호(U+2212) · 이 줄 뒤 잔액 · 읽는 말")
    func numberText() {
        #expect(RubyLedgerText.delta(30) == "+30")
        #expect(RubyLedgerText.delta(0) == "+0")
        #expect(RubyLedgerText.delta(-4) == "\u{2212}4")
        #expect(!RubyLedgerText.delta(-4).contains("-"), "하이픈은 빼기로 안 읽힌다")
        #expect(RubyLedgerText.balanceAfter(1250) == "잔액 1250")
        let item = RL.item(1, delta: -30, after: 91, label: "확성기", detail: "46명에게")
        let seoul = TimeZone(identifier: "Asia/Seoul")!
        #expect(RubyLedgerText.spoken(item, timeZone: seoul) == "확성기, 46명에게, 30 루비 씀, 잔액 91, 12:00")
        #expect(RubyLedgerText.spoken(RL.item(2, delta: 8, after: 99, label: "상금"), timeZone: seoul) == "상금, 8 루비 받음, 잔액 99, 12:00")
        #expect(RubyLedgerText.balanceSpoken(125) == "지금 가진 루비 125")
    }

    @Test("시각 — 24시간제 두 자리 '14:05' · 기기 시간대")
    func timeText() {
        let seoul = TimeZone(identifier: "Asia/Seoul")!
        let utc = TimeZone(identifier: "UTC")!
        let at = ISO8601DateFormatter().date(from: "2026-12-06T05:05:00Z")!
        #expect(RubyLedgerText.time(at, timeZone: seoul) == "14:05")
        #expect(RubyLedgerText.time(at, timeZone: utc) == "05:05")
        #expect(RubyLedgerText.time(ISO8601DateFormatter().date(from: "2026-12-05T15:00:00Z")!, timeZone: seoul) == "00:00")
        #expect(RubyLedgerText.time(ISO8601DateFormatter().date(from: "2026-12-06T14:59:00Z")!, timeZone: seoul) == "23:59")
    }

    @Test("세 기기 같은 글 — 안드로이드 판 13(135850b2) 인계 문구와 한 글자도 다르지 않다")
    func sameWordsAsAndroid() {
        #expect(RubyLedgerText.title == "루비 내역")
        #expect(RubyLedgerText.entry == "루비 내역")
        #expect(RubyLedgerText.openHint == "루비 내역 보기")
        #expect(RubyLedgerText.balanceHeading == "지금 가진 루비")
        #expect(RubyLedgerText.empty == "아직 루비가 들어오거나 나간 적이 없어요")
        #expect(RubyLedgerText.failed == "루비 내역을 불러오지 못했어요")
        #expect(RubyLedgerText.unavailable == "지금은 루비 내역을 볼 수 없어요")
        #expect(RubyLedgerText.loadingMore == "이전 내역 불러오는 중이에요")
        #expect(RubyLedgerText.loadMoreFailed == "더 불러오지 못했어요")
        #expect(RubyLedgerText.reachedEnd == "처음 내역까지 다 봤어요")
        #expect(RubyLedgerDay.heading("2026-12-04", now: rlNow) == "12월 4일 금요일")
        #expect(RubyLedgerDetail.text(kind: "duel_prize", extra: try? JSONDecoder().decode(RubyLedgerExtra.self, from: Data(#"{"rank":1,"stake":5,"fee":0}"#.utf8))) == "1등 · 판돈 5")
        // 10-22 전 상금 줄(fee > 0)도 판돈까지만 — 기준선: 같은 줄에서 fee 만 바꿔 둘이 같아야 한다(fee 를 읽으면 갈린다).
        let oldPrize = RubyLedgerDetail.text(kind: "duel_prize", extra: try? JSONDecoder().decode(RubyLedgerExtra.self, from: Data(#"{"rank":2,"stake":5,"gross":10,"fee":1}"#.utf8)))
        #expect(oldPrize == "2등 · 판돈 5", "상금 줄에 수수료가 붙었다: \(oldPrize ?? "nil")")
        #expect(oldPrize == RubyLedgerDetail.text(kind: "duel_prize", extra: try? JSONDecoder().decode(RubyLedgerExtra.self, from: Data(#"{"rank":2,"stake":5,"gross":10,"fee":0}"#.utf8))))
        #expect(RubyLedgerDetail.text(kind: "ultra", extra: try? JSONDecoder().decode(RubyLedgerExtra.self, from: Data(#"{"count":1}"#.utf8))) == nil)
        #expect(RubyLedgerDetail.text(kind: "megaphone", extra: try? JSONDecoder().decode(RubyLedgerExtra.self, from: Data(#"{"recipients":"46"}"#.utf8))) == nil, "숫자로 온 것만")
    }

    @Test("날짜 머리 — 오늘 · 어제 · 요일 붙은 날짜 · 올해가 아니면 해 · 묶음은 순서 그대로")
    func dayHeadings() {
        #expect(RubyLedgerDay.heading("2026-12-06", now: rlNow) == "오늘")
        #expect(RubyLedgerDay.heading("2026-12-05", now: rlNow) == "어제")
        #expect(RubyLedgerDay.heading("2026-12-01", now: rlNow) == "12월 1일 화요일")
        #expect(RubyLedgerDay.heading("2025-12-31", now: rlNow) == "2025년 12월 31일 수요일")
        #expect(RubyLedgerDay.heading("엉뚱", now: rlNow) == "엉뚱")
        // 서울 자정 직전(UTC 14:59)은 아직 '오늘'이 6일이 아니다.
        let lateUTC = ISO8601DateFormatter().date(from: "2026-12-05T14:59:00Z")!
        #expect(RubyLedgerDay.heading("2026-12-05", now: lateUTC) == "오늘")
        let items = [RL.item(5, delta: 1, after: 1), RL.item(4, delta: 1, after: 1),
                     RL.item(3, day: "2026-12-05", delta: 1, after: 1), RL.item(2, day: "2026-12-01", delta: 1, after: 1)]
        let sections = RubyLedgerDay.sections(items)
        #expect(sections.map(\.day) == ["2026-12-06", "2026-12-05", "2026-12-01"])
        #expect(sections.map { $0.items.map(\.id) } == [[5, 4], [3], [2]])
    }
}

// MARK: - 스토어

@Suite("루비 내역 — 스토어(쪽 넘기기 · 문 · 세대)", .serialized)
@MainActor
struct RubyLedgerStoreTests {
    @Test("열기 → 첫 쪽(p_before_id null) · 더 보기 → 커서 그대로 · 끝이면 더 묻지 않는다")
    func pagesThroughTheLedger() async throws {
        let (store, host) = rlStore("pages") { rpc, _, index in
            guard rpc == "ruby_ledger_page" else { return nil }
            return .init(body: index == 0 ? RL.first : RL.second)
        }
        let ledger = store.rubyLedger
        await ledger.open()?.value
        #expect(ledger.isOpen && ledger.isAvailable == true && ledger.hasLoaded)
        #expect(ledger.items.map(\.id) == [14400, 14390, 14371])
        #expect(ledger.balance == 125)
        #expect(ledger.hasMore)
        let firstBody = try #require(rlCalls(host).first?.json)
        #expect(firstBody["p_before_id"] is NSNull && firstBody["p_limit"] as? Int == RubyLedgerRules.pageSize)

        await ledger.loadMore()?.value
        #expect(rlCalls(host).count == 2)
        #expect(rlCalls(host).last?.json["p_before_id"] as? Int == 14371, "더 보기가 앞 쪽의 next_before_id 를 안 넘긴다")
        #expect(ledger.items.map(\.id) == [14400, 14390, 14371, 14300, 14200])
        #expect(!ledger.hasMore && ledger.nextBeforeID == nil)
        #expect(ledger.loadMore() == nil, "끝인데 또 묻는다")
        #expect(rlCalls(host).count == 2)
    }

    @Test("함수가 없는 서버(404 PGRST202) — 문 닫힘 · 줄 없음 · 다시 열면 다시 묻는다")
    func missingFunctionShutsTheDoorUntilReopened() async {
        let (store, host) = rlStore("missing") { rpc, _, index in
            guard rpc == "ruby_ledger_page" else { return nil }
            return index == 0 ? RL.missing : .init(body: RL.first)
        }
        let ledger = store.rubyLedger
        await ledger.open()?.value
        #expect(ledger.isAvailable == false && ledger.items.isEmpty && !ledger.loadFailed)
        ledger.close()
        await ledger.open()?.value
        #expect(rlCalls(host).count == 2, "닫힌 문을 영구히 기억한다 — 서버가 열려도 못 본다")
        #expect(ledger.isAvailable == true && ledger.items.count == 3)
    }

    @Test("서버 오류 · unauthorized — 실패 표시 · [다시 시도]가 갈아 끼운다")
    func failureThenRetry() async {
        let (store, _) = rlStore("failure") { rpc, _, index in
            guard rpc == "ruby_ledger_page" else { return nil }
            switch index {
            case 0: return .init(status: 500, body: #"{"message":"boom"}"#)
            case 1: return .init(body: #"{"status":"unauthorized"}"#)
            default: return .init(body: RL.first)
            }
        }
        let ledger = store.rubyLedger
        await ledger.open()?.value
        #expect(ledger.loadFailed && !ledger.isLoading && ledger.isAvailable == nil)
        await ledger.refresh()?.value
        #expect(ledger.loadFailed, "unauthorized 를 빈 내역으로 그린다")
        #expect(ledger.items.isEmpty && !ledger.hasLoaded)
        await ledger.refresh()?.value
        #expect(!ledger.loadFailed && ledger.items.count == 3)
    }

    @Test("더 보기 실패 — 줄은 남고 실패 한 줄 · 다시 누르면 같은 커서로")
    func loadMoreFailureKeepsRows() async {
        let (store, host) = rlStore("more-fail") { rpc, _, index in
            guard rpc == "ruby_ledger_page" else { return nil }
            switch index {
            case 0: return .init(body: RL.first)
            case 1: return .init(status: 503, body: "{}")
            default: return .init(body: RL.second)
            }
        }
        let ledger = store.rubyLedger
        await ledger.open()?.value
        await ledger.loadMore()?.value
        #expect(ledger.loadMoreFailed && ledger.items.count == 3 && ledger.hasMore)
        await ledger.loadMore()?.value
        #expect(rlCalls(host).map { $0.json["p_before_id"] as? Int } == [nil, 14371, 14371])
        #expect(!ledger.loadMoreFailed && ledger.items.count == 5)
    }

    @Test("세대 — 계정을 비운 뒤 온 응답 · 앞 열기의 늦은 응답은 버린다 · 커서가 바뀐 더 보기도 버린다")
    func generationGuards() async {
        // 앞 새로고침은 한 쪽 크기 7로 보내 본문으로 가른다(요청 순서에 기대지 않게) — 그 응답은 늦게(0.2초) 온다.
        let (store, _) = rlStore("generation") { rpc, body, _ in
            guard rpc == "ruby_ledger_page" else { return nil }
            return body.contains(#""p_limit":7"#) ? .init(body: RL.second, delay: 0.2) : .init(body: RL.first)
        }
        let ledger = store.rubyLedger
        let stale = ledger.open()
        ledger.reset()
        await stale?.value
        #expect(ledger.items.isEmpty && !ledger.isOpen && ledger.isAvailable == nil && !ledger.hasLoaded,
                "비운 뒤 도착한 응답이 다음 사람의 목록을 채웠다")

        // 겹친 새로고침: 앞 것(늦게 오는 second)은 버리고 마지막 것(first)만.
        ledger.pageSize = 7
        let earlier = ledger.refresh()
        ledger.pageSize = RubyLedgerRules.pageSize
        let later = ledger.refresh()
        await earlier?.value
        await later?.value
        #expect(ledger.items.map(\.id) == [14400, 14390, 14371], "앞 새로고침의 늦은 응답이 목록을 덮었다")

        // 그 사이 목록이 갈렸으면(커서가 다르다) 다음 쪽은 버린다 · 같은 커서를 또 주면 끝으로 본다.
        let page = RubyLedgerPage(balance: nil, items: [RL.item(1, delta: 1, after: 1)], nextBeforeID: 1)
        ledger.applyNextPage(page, cursor: 99)
        #expect(ledger.items.count == 3)
        ledger.applyNextPage(RubyLedgerPage(balance: nil, items: [RL.item(10, delta: 1, after: 1)], nextBeforeID: 14371),
                             cursor: 14371)
        #expect(ledger.items.count == 4 && ledger.nextBeforeID == nil, "같은 커서를 끝없이 다시 묻는다")
    }

    @Test("로그인 없으면 묻지 않는다")
    func noSessionNoRequest() {
        let (store, host) = rlStore("no-session") { _, _, _ in nil }
        store.session = nil
        #expect(store.rubyLedger.open() == nil)
        #expect(rlCalls(host).isEmpty)
    }
}

