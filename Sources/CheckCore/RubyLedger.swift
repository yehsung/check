import Foundation
import Observation

// MARK: - 루비 내역 — 내 루비가 언제 얼마나 들어오고 나갔나 (기능 조사 A02 · 대표 #d_KHHsREmO0EVL "추천한 11가지부터 하기")
//
// 서버 함수(서버 안정화 · 12-06 02:38 운영 — 결재 #d_SQ2C6aK6RAgR). 계약 `.claude/feature-survey-1206/server/A02-ruby-ledger-page-contract.md`.
// 전선의 이름 · 모양은 **이 파일 한 곳**에만 둔다(맥 · 아이폰이 같이 쓴다 — 아이폰은 이 파일을 cherry-pick 해 화면만 붙인다):
//   · `POST /rest/v1/rpc/ruby_ledger_page` 본문 `{"p_before_id": <bigint>|null, "p_limit": 30}` — 키 둘을 **언제나** 싣는다.
//   · 응답 `{status: "ok"|"unauthorized", balance, items: [...], next_before_id}`. 줄은 최신이 먼저(id 내림차순), 본인 줄만.
//   · 줄 `{id, at, kst_day, delta, balance_after, kind, game, label, extra}`. `label` 은 서버가 만든 한국어 한 줄 — **그대로 그린다**
//     (모르는 kind 도 label 로 선다 — 앱 판을 올리지 않아도 새 종류가 보이게). `extra` 는 덧붙임 글에만 쓰고, 모르는 칸은 버린다.
//   · 다음 쪽: 응답의 `next_before_id` 를 그대로 `p_before_id` 로(null 이면 끝).
//
// ── 이 파일이 지키는 것 ──
// ① **자동 호출이 없다.** 부르는 곳은 사람이 누른 자리뿐이다 — 내역 페이지 열기 · [더 보기] · [다시 시도]. 폴링 · 팝오버 열기 · 앱 시작에서
//    부르지 않는다.
// ② **문은 세 갈래**(`isAvailable`): nil 모름 · false 닫힘(함수 없음 404/PGRST202 — 앱이 서버보다 먼저 나간 창) · true 열림.
//    닫힘은 영구히 기억하지 않는다 — 페이지를 다시 열면 다시 묻는다.
// ③ **세대 가드.** 로그아웃 · 계정 전환(`reset`) 뒤 도착한 응답은 다음 계정의 목록을 건드리지 않는다. 더 보기 응답은 그 사이 목록이
//    갈렸으면(페이지를 새로 열었다) 버린다.
// ④ 잔액(`balance`)은 이 페이지의 머리 숫자로만 쓴다 — 상점 칩의 잔액(`rubyBalance`)은 건드리지 않는다(구매 응답과 엇갈리지 않게).

/// 내역의 숫자 · 문구(맥 · 폰 한 벌).
package enum RubyLedgerRules {
    /// 한 번에 받는 줄 수(`p_limit` — 계약 기본값).
    package static let pageSize = 30
}

package enum RubyLedgerText {
    // 세 기기 같은 글(12-06 안드로이드 판 13 135850b2 와 맞춤 — `.claude/feature-survey-1206/android/android-v13-A02-done.md`).
    package static let title = "루비 내역"
    /// 상점의 문 글(맥 — 잔액 칩 옆 "루비 내역 ›" · 안드로이드 — 상점 안내 아래 줄). 화살표는 화면이 붙인다.
    package static let entry = "루비 내역"
    /// 문 · 루비 칩의 누름 뜻(화면 읽기).
    package static let openHint = "루비 내역 보기"
    /// 페이지 머리 잔액의 이름(화면 읽기 · 폰은 글자로 보인다).
    package static let balanceHeading = "지금 가진 루비"
    package static let loading = "불러오는 중이에요"
    package static let empty = "아직 루비가 들어오거나 나간 적이 없어요"
    package static let failed = "루비 내역을 불러오지 못했어요"
    package static let unavailable = "지금은 루비 내역을 볼 수 없어요"
    /// 맥의 단추 글(폰은 내리면 저절로 — 단추가 없다).
    package static let loadMore = "이전 내역 더 보기"
    package static let loadingMore = "이전 내역 불러오는 중이에요"
    package static let loadMoreFailed = "더 불러오지 못했어요"
    /// 다음 쪽이 없을 때(`next_before_id` null) 목록 끝.
    package static let reachedEnd = "처음 내역까지 다 봤어요"
    /// 잔액 칩의 읽는 말 — "지금 가진 루비 125". 잔액을 모르면 칩을 빼므로 nil 을 받지 않는다.
    package static func balanceSpoken(_ value: Int) -> String { "\(balanceHeading) \(value)" }
    /// 줄 오른쪽 아래 — 이 줄 뒤 잔액.
    package static func balanceAfter(_ value: Int) -> String { "잔액 \(value)" }
    /// 줄 오른쪽 위 — 받음 + · 씀 −(뺄셈 기호 U+2212, 하이픈이 아니다). 0 은 받음 쪽 "+0".
    package static func delta(_ value: Int) -> String {
        value >= 0 ? "+\(value)" : "\u{2212}\(abs(value))"
    }
    /// 줄 아래 시각 — 24시간제 "14:05", 기기 시간대(머리가 이미 날짜를 말한다).
    package static func time(_ date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0
        let minute = parts.minute ?? 0
        return (hour < 10 ? "0" : "") + "\(hour):" + (minute < 10 ? "0" : "") + "\(minute)"
    }
    /// 읽는 말(화면 읽기) — "울트라 사기, 3개, 12 루비 씀, 잔액 125, 10:54".
    package static func spoken(_ item: RubyLedgerItem, timeZone: TimeZone = .current) -> String {
        let change = item.delta >= 0 ? "\(item.delta) 루비 받음" : "\(abs(item.delta)) 루비 씀"
        var parts = [item.label, change]
        if let detail = item.detail { parts.insert(detail, at: 1) }
        parts.append(balanceAfter(item.balanceAfter))
        parts.append(time(item.at, timeZone: timeZone))
        return parts.joined(separator: ", ")
    }
}

/// 내역 한 줄(도메인).
package struct RubyLedgerItem: Equatable, Sendable, Identifiable {
    package let id: Int64
    /// 생긴 시각(화면은 기기 시간대로).
    package let at: Date
    /// 서울 날짜("2026-12-06") — 날짜 묶음의 열쇠.
    package let kstDay: String
    /// + 받음 / − 씀.
    package let delta: Int
    package let balanceAfter: Int
    /// 서버 kind 원문(모르는 값도 그대로 — 화면은 label 로 그린다).
    package let kind: String
    package let game: String?
    /// 서버가 만든 한국어 한 줄.
    package let label: String
    /// `extra` 로 만든 덧붙임 글(없으면 nil — 화면은 label 만).
    package let detail: String?

    package init(id: Int64, at: Date, kstDay: String, delta: Int, balanceAfter: Int, kind: String, game: String? = nil,
                 label: String, detail: String? = nil) {
        self.id = id
        self.at = at
        self.kstDay = kstDay
        self.delta = delta
        self.balanceAfter = balanceAfter
        self.kind = kind
        self.game = game
        self.label = label
        self.detail = detail
    }
}

/// `extra` 안의 값 하나(숫자 · 글 · 참거짓만 — 그 밖은 버린다).
package enum RubyLedgerExtraValue: Decodable, Equatable, Sendable {
    case int(Int)
    case text(String)
    case flag(Bool)

    package init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let flag = try? container.decode(Bool.self) {
            self = .flag(flag)
        } else if let number = try? container.decode(Int.self) {
            self = .int(number)
        } else if let real = try? container.decode(Double.self), real.isFinite, abs(real) < 1e15 {
            self = .int(Int(real.rounded()))
        } else {
            self = .text(try container.decode(String.self))
        }
    }

    var int: Int? { if case .int(let value) = self { return value }; return nil }
}

/// `extra` 칸 묶음. 값 하나가 깨져도 그 칸만 버린다(줄째 버리지 않는다).
package struct RubyLedgerExtra: Decodable, Equatable, Sendable {
    package var values: [String: RubyLedgerExtraValue]

    package init(values: [String: RubyLedgerExtraValue]) { self.values = values }

    private struct AnyKey: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    package init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyKey.self)
        var values: [String: RubyLedgerExtraValue] = [:]
        for key in container.allKeys {
            if let value = try? container.decode(RubyLedgerExtraValue.self, forKey: key) { values[key.stringValue] = value }
        }
        self.values = values
    }

    /// 칸 하나(서비스 디코더가 snake_case 를 camelCase 로 바꿔 줄 수 있어 두 꼴을 다 본다).
    package func int(_ key: String) -> Int? {
        values[key]?.int ?? values[Self.camel(key)]?.int
    }

    static func camel(_ key: String) -> String {
        let parts = key.split(separator: "_")
        guard let first = parts.first else { return key }
        return ([String(first)] + parts.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst() }).joined()
    }
}

/// 전선 한 줄. 그릴 수 없는 줄(id · 시각 · delta · label 없음)은 그 줄만 버린다.
package struct RubyLedgerRow: Decodable, Equatable, Sendable {
    package var id: Int64?
    package var at: String?
    package var kstDay: String?
    package var delta: Int?
    package var balanceAfter: Int?
    package var kind: String?
    package var game: String?
    package var label: String?
    package var extra: RubyLedgerExtra?

    package enum CodingKeys: String, CodingKey {
        case id, at, delta, kind, game, label, extra
        case kstDay = "kst_day"
        case kstDayCamel = "kstDay"
        case balanceAfter = "balance_after"
        case balanceAfterCamel = "balanceAfter"
    }

    package init(id: Int64?, at: String?, kstDay: String?, delta: Int?, balanceAfter: Int?, kind: String?, game: String? = nil,
                 label: String?, extra: RubyLedgerExtra? = nil) {
        self.id = id
        self.at = at
        self.kstDay = kstDay
        self.delta = delta
        self.balanceAfter = balanceAfter
        self.kind = kind
        self.game = game
        self.label = label
        self.extra = extra
    }

    /// 서비스 디코더(convertFromSnakeCase)와 평범한 디코더 둘 다에서 읽힌다 — 키를 두 꼴로 본다.
    package init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try? c.decodeIfPresent(Int64.self, forKey: .id)
        at = try? c.decodeIfPresent(String.self, forKey: .at)
        kstDay = (try? c.decodeIfPresent(String.self, forKey: .kstDay)) ?? (try? c.decodeIfPresent(String.self, forKey: .kstDayCamel))
        delta = try? c.decodeIfPresent(Int.self, forKey: .delta)
        balanceAfter = (try? c.decodeIfPresent(Int.self, forKey: .balanceAfter))
            ?? (try? c.decodeIfPresent(Int.self, forKey: .balanceAfterCamel))
        kind = try? c.decodeIfPresent(String.self, forKey: .kind)
        game = try? c.decodeIfPresent(String.self, forKey: .game)
        label = try? c.decodeIfPresent(String.self, forKey: .label)
        extra = try? c.decodeIfPresent(RubyLedgerExtra.self, forKey: .extra)
    }

    /// 도메인으로(읽을 수 없으면 nil).
    package var item: RubyLedgerItem? {
        guard let id, let at, let date = ServerInstant.parse(at), let delta,
              let label = label?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty else { return nil }
        let day = kstDay.flatMap { RubyLedgerDay.isValid($0) ? $0 : nil } ?? RubyLedgerDay.kstDay(of: date)
        return RubyLedgerItem(id: id, at: date, kstDay: day, delta: delta, balanceAfter: balanceAfter ?? 0,
                              kind: kind ?? "other", game: game, label: label,
                              detail: RubyLedgerDetail.text(kind: kind, extra: extra))
    }
}

/// 응답 봉투.
package struct RubyLedgerResponse: Decodable, Equatable, Sendable {
    package var status: String?
    package var balance: Int?
    package var items: [RubyLedgerRow]?
    package var nextBeforeId: Int64?

    package enum CodingKeys: String, CodingKey {
        case status, balance, items
        case nextBeforeId = "next_before_id"
        case nextBeforeIdCamel = "nextBeforeId"
    }

    package init(status: String?, balance: Int? = nil, items: [RubyLedgerRow]? = nil, nextBeforeId: Int64? = nil) {
        self.status = status
        self.balance = balance
        self.items = items
        self.nextBeforeId = nextBeforeId
    }

    package init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = try? c.decodeIfPresent(String.self, forKey: .status)
        balance = try? c.decodeIfPresent(Int.self, forKey: .balance)
        // 줄 하나가 깨져도 쪽째 죽지 않는다 — 깨진 줄은 nil 칸으로 들어와 `item` 에서 빠진다.
        items = try? c.decodeIfPresent([RubyLedgerRow].self, forKey: .items)
        nextBeforeId = (try? c.decodeIfPresent(Int64.self, forKey: .nextBeforeId))
            ?? (try? c.decodeIfPresent(Int64.self, forKey: .nextBeforeIdCamel))
    }

    /// 한 쪽(도메인). `unauthorized` · 모르는 status 는 nil(스토어가 실패로 접는다).
    package var page: RubyLedgerPage? {
        guard status == "ok" else { return nil }
        var seen: Set<Int64> = []
        let rows = (items ?? []).compactMap(\.item).filter { seen.insert($0.id).inserted }
        return RubyLedgerPage(balance: balance, items: rows, nextBeforeID: nextBeforeId)
    }
}

/// 한 쪽(도메인). 스토어가 이것만 본다.
package struct RubyLedgerPage: Equatable, Sendable {
    package var balance: Int?
    package var items: [RubyLedgerItem]
    /// 다음 쪽 커서(nil 이면 끝).
    package var nextBeforeID: Int64?

    package init(balance: Int?, items: [RubyLedgerItem], nextBeforeID: Int64?) {
        self.balance = balance
        self.items = items
        self.nextBeforeID = nextBeforeID
    }
}

/// `ruby_ledger_page(p_before_id, p_limit)` 요청. 키 둘을 **언제나** 싣는다(첫 쪽은 `p_before_id: null`).
package struct RubyLedgerPageRequest: Encodable, Equatable, Sendable {
    package let pBeforeId: Int64?
    package let pLimit: Int

    package init(pBeforeId: Int64?, pLimit: Int) {
        self.pBeforeId = pBeforeId
        self.pLimit = pLimit
    }

    package enum CodingKeys: String, CodingKey {
        case pBeforeId = "p_before_id"
        case pLimit = "p_limit"
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(pBeforeId, forKey: .pBeforeId)
        try container.encode(pLimit, forKey: .pLimit)
    }
}

/// `extra` → 덧붙임 글(계약 표의 kind 만 · 모르는 kind 는 nil — label 만 그린다). 미니게임 상금은 label 이 이미 "1등 상금"이라 더하지 않는다.
package enum RubyLedgerDetail {
    package static func text(kind: String?, extra: RubyLedgerExtra?) -> String? {
        guard let extra else { return nil }
        var parts: [String] = []
        switch kind {
        case "duel_prize":
            if let rank = extra.int("rank"), rank > 0 { parts.append("\(rank)등") }
            if let stake = extra.int("stake"), stake > 0 { parts.append("판돈 \(stake)") }
            // `fee` 는 읽지 않는다 — 대표 2026-10-22 "앱 화면 어디에도 그 글자를 남기지 않는다"(10-22 전 상금 줄에만 값이 있다).
            // 대표 #d_zSMByzrU7v4y(12-07 "글자를 빼고 바로 내기") — 상금 줄은 "2등 · 판돈 5" 까지만. 세 기기 같은 글.
        case "duel_stake", "duel_refund":
            if let stake = extra.int("stake"), stake > 0 { parts.append("판돈 \(stake)") }
        case "megaphone":
            if let recipients = extra.int("recipients"), recipients > 0 { parts.append("\(recipients)명에게") }
        case "ultra":
            if let count = extra.int("count"), count > 1 { parts.append("\(count)개") }
        default:
            break
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// 날짜 묶음 하나(서울 날짜 · 그날 줄).
package struct RubyLedgerSection: Equatable, Sendable, Identifiable {
    package let day: String
    package var items: [RubyLedgerItem]
    package var id: String { day }

    package init(day: String, items: [RubyLedgerItem]) {
        self.day = day
        self.items = items
    }
}

/// 날짜 묶음(서울 날짜 열쇠 → 머리 글자).
package enum RubyLedgerDay {
    private static let seoul = TimeZone(identifier: "Asia/Seoul") ?? TimeZone(secondsFromGMT: 9 * 3600)!

    package static func isValid(_ day: String) -> Bool { parts(day) != nil }

    /// "2026-12-06" → (2026, 12, 6).
    static func parts(_ day: String) -> (year: Int, month: Int, day: Int)? {
        let pieces = day.split(separator: "-").compactMap { Int($0) }
        guard pieces.count == 3, (1...12).contains(pieces[1]), (1...31).contains(pieces[2]) else { return nil }
        return (pieces[0], pieces[1], pieces[2])
    }

    /// 서버가 `kst_day` 를 안 실었을 때 시각에서 서울 날짜를 만든다.
    package static func kstDay(of date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = seoul
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// 머리 글자 — 오늘 · 어제 · "12월 1일 화요일"(올해가 아니면 "2025년 12월 31일 수요일").
    package static func heading(_ day: String, now: Date) -> String {
        guard let p = parts(day) else { return day }
        let today = kstDay(of: now)
        if day == today { return "오늘" }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = seoul
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), day == kstDay(of: yesterday) { return "어제" }
        let weekday: String = {
            guard let date = calendar.date(from: DateComponents(year: p.year, month: p.month, day: p.day)) else { return "" }
            let names = ["일요일", "월요일", "화요일", "수요일", "목요일", "금요일", "토요일"]
            return " " + names[(calendar.component(.weekday, from: date) - 1 + 7) % 7]
        }()
        let thisYear = calendar.component(.year, from: now)
        return (p.year == thisYear ? "" : "\(p.year)년 ") + "\(p.month)월 \(p.day)일" + weekday
    }

    /// 목록을 날짜 묶음으로(순서 그대로 — 최신이 먼저).
    package static func sections(_ items: [RubyLedgerItem]) -> [RubyLedgerSection] {
        var out: [RubyLedgerSection] = []
        for item in items {
            if let last = out.last, last.day == item.kstDay {
                out[out.count - 1].items.append(item)
            } else {
                out.append(RubyLedgerSection(day: item.kstDay, items: [item]))
            }
        }
        return out
    }
}

extension SupabaseWorkService {
    package nonisolated static let rubyLedgerPageFunction = "ruby_ledger_page"

    /// 내 루비 내역 한 쪽. `beforeID` 는 앞 쪽 응답의 `next_before_id`(첫 쪽은 nil — null 로 실린다).
    /// 함수가 없는 서버(PGRST202 · 404)는 nil — 스토어가 "문 닫힘"으로 접는다. 그 밖 오류는 던진다.
    package func fetchRubyLedgerPage(accessToken: String, beforeID: Int64?,
                                     limit: Int = RubyLedgerRules.pageSize) async throws -> RubyLedgerResponse? {
        try await optionalRPC(Self.rubyLedgerPageFunction, body: RubyLedgerPageRequest(pBeforeId: beforeID, pLimit: limit),
                              accessToken: accessToken)
    }
}

/// 내역 페이지의 상태 한 벌(맥 · 폰 공용). 판정은 전부 여기 — 화면은 그리기만 한다.
@MainActor
@Observable
package final class RubyLedgerStore {
    @ObservationIgnored package private(set) weak var host: (any GomokuStoreHost)?
    /// 한 쪽 크기(시험이 줄인다).
    @ObservationIgnored package var pageSize = RubyLedgerRules.pageSize

    /// 받은 줄(최신이 먼저 · id 중복 없음).
    package private(set) var items: [RubyLedgerItem] = []
    /// 첫 쪽이 말한 지금 잔액(페이지 머리 숫자).
    package private(set) var balance: Int?
    /// 페이지가 열려 있는가.
    package private(set) var isOpen = false
    /// 문(머리말 ②). nil 모름 · false 닫힘 · true 열림.
    package private(set) var isAvailable: Bool?
    package private(set) var isLoading = false
    package private(set) var isLoadingMore = false
    /// 첫 쪽을 한 번이라도 받았다(빈 목록 = "없어요"와 "아직 모름"을 가른다).
    package private(set) var hasLoaded = false
    package private(set) var loadFailed = false
    package private(set) var loadMoreFailed = false
    /// 다음 쪽 커서(nil 이면 끝).
    package private(set) var nextBeforeID: Int64?
    package var hasMore: Bool { nextBeforeID != nil && !items.isEmpty }

    @ObservationIgnored private var resetGeneration = 0
    /// 페이지를 열 때마다 오른다 — 앞 열기의 늦은 응답 · 더 보기 응답이 새 목록에 섞이지 않게(머리말 ③).
    @ObservationIgnored private var openGeneration = 0

    package init(host: (any GomokuStoreHost)? = nil) {
        self.host = host
    }

    package func attach(host: any GomokuStoreHost) {
        self.host = host
    }

    /// 페이지를 연다 — 언제나 첫 쪽부터 다시 읽는다(다른 기기에서 쓴 루비가 있을 수 있다). 받아 둔 줄은 읽는 동안 그대로 보인다.
    @discardableResult
    package func open() -> Task<Void, Never>? {
        isOpen = true
        if isAvailable == false { isAvailable = nil }
        return refresh()
    }

    /// 페이지를 닫는다. 받아 둔 줄은 남긴다(다시 열면 곧바로 보이고 그 위로 새로 읽는다).
    package func close() {
        if isOpen { isOpen = false }
    }

    /// 첫 쪽을 읽어 목록을 **갈아 끼운다**. 겹쳐 부르면 앞 것의 응답은 버리고 마지막 것만 반영한다.
    @discardableResult
    package func refresh() -> Task<Void, Never>? {
        guard let host, host.session != nil else { return nil }
        openGeneration += 1
        let generation = resetGeneration
        let opened = openGeneration
        let sessionGeneration = host.sessionGeneration
        let service = host.service
        let limit = pageSize
        isLoading = true
        isLoadingMore = false
        if loadFailed { loadFailed = false }
        if loadMoreFailed { loadMoreFailed = false }
        return Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let response = try await host.withSessionRetry { session in
                    try await service.fetchRubyLedgerPage(accessToken: session.accessToken, beforeID: nil, limit: limit)
                }
                guard self.isCurrent(host, sessionGeneration, generation, opened) else { return }
                self.isLoading = false
                guard let response else {
                    self.isAvailable = false
                    return
                }
                guard let page = response.page else {
                    self.loadFailed = true
                    return
                }
                self.applyFirstPage(page)
            } catch {
                guard self.isCurrent(host, sessionGeneration, generation, opened) else { return }
                self.isLoading = false
                if case .cancelled = host.classifyAuthError(error) { return }
                self.loadFailed = true
            }
        }
    }

    /// 꼬리 아래 [이전 내역 더 보기]. 겹쳐 누르면 하나만 나간다.
    @discardableResult
    package func loadMore() -> Task<Void, Never>? {
        guard isAvailable == true, !isLoading, !isLoadingMore, let cursor = nextBeforeID, !items.isEmpty,
              let host, host.session != nil else { return nil }
        let generation = resetGeneration
        let opened = openGeneration
        let sessionGeneration = host.sessionGeneration
        let service = host.service
        let limit = pageSize
        isLoadingMore = true
        if loadMoreFailed { loadMoreFailed = false }
        return Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let response = try await host.withSessionRetry { session in
                    try await service.fetchRubyLedgerPage(accessToken: session.accessToken, beforeID: cursor, limit: limit)
                }
                guard self.isCurrent(host, sessionGeneration, generation, opened) else { return }
                self.isLoadingMore = false
                guard let response else {
                    self.isAvailable = false
                    return
                }
                guard let page = response.page else {
                    self.loadMoreFailed = true
                    return
                }
                self.applyNextPage(page, cursor: cursor)
            } catch {
                guard self.isCurrent(host, sessionGeneration, generation, opened) else { return }
                self.isLoadingMore = false
                if case .cancelled = host.classifyAuthError(error) { return }
                self.loadMoreFailed = true
            }
        }
    }

    /// 로그아웃 · 계정 전환. 계정에 묶인 값을 전부 비우고, 나가 있던 응답은 세대로 버린다.
    package func reset() {
        resetGeneration += 1
        openGeneration += 1
        items = []
        balance = nil
        isOpen = false
        isAvailable = nil
        isLoading = false
        isLoadingMore = false
        hasLoaded = false
        loadFailed = false
        loadMoreFailed = false
        nextBeforeID = nil
    }

    // MARK: 반영(네트워크 없음 — 시험이 바로 부른다)

    package func applyFirstPage(_ page: RubyLedgerPage) {
        isAvailable = true
        hasLoaded = true
        loadFailed = false
        items = page.items
        balance = page.balance
        nextBeforeID = page.items.isEmpty ? nil : page.nextBeforeID
    }

    /// 다음 쪽. 지금 커서가 이 요청의 커서가 아니면(그 사이 목록이 갈렸다) 버린다.
    package func applyNextPage(_ page: RubyLedgerPage, cursor: Int64) {
        guard nextBeforeID == cursor else { return }
        let known = Set(items.map(\.id))
        let added = page.items.filter { !known.contains($0.id) }
        items += added
        // 새 줄이 없거나 커서가 그대로면 끝으로 본다 — 같은 커서로 같은 쪽을 끝없이 다시 묻지 않게.
        if added.isEmpty || page.nextBeforeID == cursor {
            nextBeforeID = nil
        } else {
            nextBeforeID = page.nextBeforeID
        }
    }

    private func isCurrent(_ host: any GomokuStoreHost, _ sessionGeneration: Int, _ generation: Int, _ opened: Int) -> Bool {
        host.sessionGeneration == sessionGeneration && generation == resetGeneration && opened == openGeneration
    }
}
