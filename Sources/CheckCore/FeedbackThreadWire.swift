import Foundation

// MARK: - B15 제보 답장을 주고받는 이력(12-08 · 대표 #d_M2r92tNfmYOb "지금 하기" · 운영 #d_Kt39EhArfGP3 "지금 운영에 넣기 (이어 쓰기는 꺼 두고, 기본값 그대로)")
//
// 정본: 서버 계약 `.claude/feature-survey-1206/server/B15-feedback-reply-thread-contract.md` · 화면 · 글은 안드로이드 판 14
// (`android-v14-b15-done.md` — 세 기기 가운데 먼저). **맥 · 아이폰이 같이 쓰는 몫은 전부 이 파일에 있다**:
// 경로 · 본문 · 응답 · 판정(`FeedbackThreadRules`) · 글(`FeedbackThreadText`). 화면은 각 기기 몫이다.
//
// ── 한 줄 ──
// 이어 쓰기 스위치(`app_config.feedback_followup_on`)가 꺼져 있는 동안 제보 화면은 **지금과 한 점도 다르지 않다**.
// 켜지면 그 제보 아래 주고받은 줄(오래된 것부터)과 [이어 쓰기] 칸이 선다.
//
// ── 지키는 것 ──
// ① 디코더 함정: 서비스 디코더는 `convertFromSnakeCase` 다. 응답 모델은 낙타 표기 이름이고 원문 CodingKeys 를 적지 않는다.
// ② 요청 본문 키는 서버 인자 이름 그대로(`pReportIds` → `p_report_ids`). PostgREST 는 키 집합으로 함수를 고른다.
// ③ 제보 · 이어 쓴 글은 사람이 쓴 글이다 — 어디에도 로그로 흘리지 마라.
// ④ 404 · `PGRST202`(되돌린 서버)는 던진다 — 호출부가 `ServerCapability.isMissingFunction` 으로 접어 '지금처럼'(옛 한 줄)으로 그린다.

package enum FeedbackThreadWire {
    package static let threadsPath = "/rest/v1/rpc/feedback_threads"
    package static let followUpPath = "/rest/v1/rpc/feedback_follow_up"
    /// 서버가 `body_max` 를 안 줄 때 쓰는 이어 쓰기 글자 상한(계약 규칙 수치 — 제보 본문과 같다).
    package static let defaultBodyMax = 1000

    /// 제보 id 를 한 꼴로(앞뒤 빈칸을 걷고 소문자) — 목록 · 이력 · 초안 열쇠가 모두 이 값을 쓴다.
    package static func reportKey(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

// MARK: - 본문

/// `feedback_threads(p_report_ids uuid[])` 본문.
package struct FeedbackThreadsRequest: Encodable, Equatable, Sendable {
    package let pReportIds: [String]

    package init(reportIDs: [String]) {
        pReportIds = reportIDs.map(FeedbackThreadWire.reportKey)
    }
}

/// `feedback_follow_up(p_report_id uuid, p_body text)` 본문. 글은 앞뒤를 걷은 것을 싣는다(서버도 걷는다).
package struct FeedbackFollowUpRequest: Encodable, Equatable, Sendable {
    package let pReportId: String
    package let pBody: String

    package init(reportID: String, body: String) {
        pReportId = FeedbackThreadWire.reportKey(reportID)
        pBody = FeedbackThreadRules.trimmed(body)
    }
}

// MARK: - 응답(낙타 표기 — 서비스 디코더가 스네이크를 맞춘다)

package struct FeedbackThreadsResponse: Decodable, Equatable, Sendable {
    package let status: String?
    package let followupOn: Bool?
    package let bodyMax: Int?
    package let threads: [FeedbackThreadRow]?
}

package struct FeedbackThreadRow: Decodable, Equatable, Sendable {
    package let reportId: String?
    package let reportStatus: String?
    package let canFollowUp: Bool?
    package let block: String?
    package let reopens: Bool?
    package let lines: [FeedbackLineRow]?
}

package struct FeedbackLineRow: Decodable, Equatable, Sendable {
    package let lineId: Int64?
    package let from: String?
    package let body: String?
    package let createdAt: String?
}

package struct FeedbackFollowUpResponse: Decodable, Equatable, Sendable {
    package let status: String?
    package let duplicate: Bool?
    package let reopened: Bool?
    package let reportStatus: String?
    package let line: FeedbackLineRow?
    package let reason: String?
    package let max: Int?
}

// MARK: - 값

/// 줄을 쓴 쪽. 서버 어휘 둘뿐이다 — 밖의 값이 온 줄은 버린다(계약 '앞으로를 위한 방어').
package enum FeedbackLineAuthor: String, Equatable, Sendable {
    case admin
    case reporter
}

/// 주고받은 줄 하나.
package struct FeedbackLine: Identifiable, Equatable, Sendable {
    package let id: Int64
    package let from: FeedbackLineAuthor
    package let body: String
    /// 서버 시각. 읽지 못했으면 nil(줄은 남기고 시각 글만 비운다 — 지어내지 않는다).
    package let createdAt: Date?

    package init(id: Int64, from: FeedbackLineAuthor, body: String, createdAt: Date?) {
        self.id = id
        self.from = from
        self.body = body
        self.createdAt = createdAt
    }
}

/// 이어 쓸 수 없는 까닭(계약 `block` · 이어 쓰기 응답 `status` 와 같은 낱말).
package enum FeedbackFollowUpBlock: Equatable, Sendable {
    case off
    case rateLimited
    case waitReply
    case threadFull
    case closed
    case notFound
    case unknown(String)

    package init(raw: String) {
        switch raw {
        case "off": self = .off
        case "rate_limited": self = .rateLimited
        case "wait_reply": self = .waitReply
        case "thread_full": self = .threadFull
        case "closed": self = .closed
        case "not_found": self = .notFound
        default: self = .unknown(raw)
        }
    }
}

/// 제보 한 건의 이력.
package struct FeedbackThread: Equatable, Sendable {
    package let reportID: String
    package var reportStatus: FeedbackStatus?
    package var canFollowUp: Bool
    package var block: FeedbackFollowUpBlock?
    package var reopens: Bool
    package var lines: [FeedbackLine]

    package init(reportID: String, reportStatus: FeedbackStatus?, canFollowUp: Bool, block: FeedbackFollowUpBlock?,
                 reopens: Bool, lines: [FeedbackLine]) {
        self.reportID = FeedbackThreadWire.reportKey(reportID)
        self.reportStatus = reportStatus
        self.canFollowUp = canFollowUp
        self.block = block
        self.reopens = reopens
        self.lines = lines
    }

    /// 지금 이어 쓸 수 있나(서버 약속: can_follow_up = block 이 null — 둘 중 하나라도 어긋나면 못 쓴다).
    package var isOpenForFollowUp: Bool { canFollowUp && block == nil }
    /// 내가 이어 쓴 줄이 있나.
    package var hasReporterLine: Bool { lines.contains { $0.from == .reporter } }
}

/// `feedback_threads` 한 번의 결과 — 스위치 · 상한 · 제보별 이력.
package struct FeedbackThreadBook: Equatable, Sendable {
    package var followUpOn: Bool
    package var bodyMax: Int
    /// 열쇠 = `FeedbackThreadWire.reportKey`.
    package var threads: [String: FeedbackThread]

    package init(followUpOn: Bool, bodyMax: Int, threads: [String: FeedbackThread]) {
        self.followUpOn = followUpOn
        self.bodyMax = bodyMax
        self.threads = threads
    }

    package func thread(for reportID: String) -> FeedbackThread? {
        threads[FeedbackThreadWire.reportKey(reportID)]
    }
}

/// `feedback_threads` 응답 → 갈래.
package enum FeedbackThreadsFetch: Equatable, Sendable {
    case loaded(FeedbackThreadBook)
    /// 로그인 없음 · 계정 없음 — 이력을 바꾸지 않는다.
    case unauthorized
    /// `invalid`(앱 잘못) · 모르는 status — 이력을 바꾸지 않는다.
    case unusable
}

/// `feedback_follow_up` 응답 → 갈래.
package enum FeedbackFollowUpOutcome: Equatable, Sendable {
    /// 저장됨(`duplicate` 면 이미 있던 줄). `line` 이 없으면 목록 · 이력을 다시 받는다(방어).
    case sent(line: FeedbackLine?, duplicate: Bool, reopened: Bool, reportStatus: FeedbackStatus?)
    /// 앱 거르기와 같은 거절(`reason`: report_id · empty · too_long).
    case invalid(reason: String?, max: Int?)
    /// 스위치 꺼짐 — 칸을 숨긴다.
    case off
    /// 그 제보를 지금 못 씀(rate_limited · wait_reply · thread_full · closed · not_found · 모르는 낱말).
    case blocked(FeedbackFollowUpBlock)
    /// 로그인 없음.
    case unauthorized
}

// MARK: - 응답 → 값

extension FeedbackThreadWire {
    /// 줄 하나 읽기 — `from` 이 두 값 밖 · `line_id` · `body` 없음이면 버린다. 시각은 못 읽어도 줄은 남긴다.
    package static func line(_ row: FeedbackLineRow, parseDate: (String) -> Date?) -> FeedbackLine? {
        guard let id = row.lineId, let raw = row.from, let from = FeedbackLineAuthor(rawValue: raw),
              let body = row.body else { return nil }
        return FeedbackLine(id: id, from: from, body: body, createdAt: row.createdAt.flatMap(parseDate))
    }

    package static func fetch(_ response: FeedbackThreadsResponse, parseDate: (String) -> Date?) -> FeedbackThreadsFetch {
        switch response.status {
        case "ok":
            var threads: [String: FeedbackThread] = [:]
            for row in response.threads ?? [] {
                guard let rawID = row.reportId else { continue }
                let key = reportKey(rawID)
                guard !key.isEmpty else { continue }
                threads[key] = FeedbackThread(
                    reportID: key,
                    reportStatus: row.reportStatus.map(FeedbackStatus.init(rawValue:)),
                    canFollowUp: row.canFollowUp ?? false,
                    block: row.block.map(FeedbackFollowUpBlock.init(raw:)),
                    reopens: row.reopens ?? false,
                    lines: (row.lines ?? []).compactMap { line($0, parseDate: parseDate) }
                )
            }
            let bodyMax = response.bodyMax.flatMap { $0 > 0 ? $0 : nil } ?? defaultBodyMax
            return .loaded(FeedbackThreadBook(followUpOn: response.followupOn ?? false, bodyMax: bodyMax, threads: threads))
        case "unauthorized":
            return .unauthorized
        default:
            return .unusable
        }
    }

    package static func outcome(_ response: FeedbackFollowUpResponse, parseDate: (String) -> Date?) -> FeedbackFollowUpOutcome {
        switch response.status {
        case "ok":
            return .sent(
                line: response.line.flatMap { line($0, parseDate: parseDate) },
                duplicate: response.duplicate ?? false,
                reopened: response.reopened ?? false,
                reportStatus: response.reportStatus.map(FeedbackStatus.init(rawValue:))
            )
        case "invalid":
            return .invalid(reason: response.reason, max: response.max)
        case "off":
            return .off
        case "unauthorized":
            return .unauthorized
        case let raw?:
            return .blocked(FeedbackFollowUpBlock(raw: raw))
        case nil:
            return .blocked(.unknown(""))
        }
    }
}

// MARK: - 판정(세 기기 같은 표 — 안드로이드 `FeedbackThreadRules`)

/// 이어 쓰기 한 번 뒤 이력 · 칸에 할 일.
package struct FeedbackFollowUpEffect: Equatable, Sendable {
    /// 새 이력. nil 이면 이력을 버린다(되돌린 서버 — 지금처럼 그린다).
    package var book: FeedbackThreadBook?
    /// 칸을 비울까(보낸 글과 지금 초안이 같을 때만 — 보내는 동안 더 쓴 글은 남긴다).
    package var clearsDraft: Bool
    /// 칸 아래 안내 한 줄(nil 이면 없음).
    package var notice: String?
    /// 목록 · 이력을 다시 받을까(`ok` 인데 줄이 없을 때 — 방어).
    package var reloads: Bool
    /// 다시 열렸으면 목록 줄 상태 칩을 이 값으로.
    package var reopenedStatus: FeedbackStatus?
}

package enum FeedbackThreadRules {
    /// 서버와 같은 걷기(앞뒤 빈칸 · 탭 · 줄바꿈).
    package static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 서버 `char_length` 와 같은 셈(코드포인트 — 이모지 하나 = 1). 걷은 글을 센다.
    package static func characterCount(_ text: String) -> Int {
        trimmed(text).unicodeScalars.count
    }

    /// 줄 목록으로 그리나. 이력이 있고 **(스위치 켜짐 또는 그 제보에 내가 이어 쓴 줄이 있음)**. 아니면 nil → 지금처럼 답장 한 줄.
    package static func shownThread(_ book: FeedbackThreadBook?, reportID: String) -> FeedbackThread? {
        guard let book, let thread = book.thread(for: reportID) else { return nil }
        return book.followUpOn || thread.hasReporterLine ? thread : nil
    }

    /// 이어 쓰기 칸을 세울까 — 스위치 켜짐 **그리고** 그 제보가 열려 있음.
    package static func composerShown(_ book: FeedbackThreadBook?, reportID: String) -> Bool {
        guard let book, book.followUpOn, let thread = book.thread(for: reportID) else { return false }
        return thread.isOpenForFollowUp
    }

    /// 못 쓰는 까닭 한 줄 — 스위치 켜짐 **그리고** 못 쓸 때만. 꺼졌으면 아무 말도 안 한다.
    package static func blockLine(_ book: FeedbackThreadBook?, reportID: String) -> String? {
        guard let book, book.followUpOn, let thread = book.thread(for: reportID), !thread.isOpenForFollowUp else { return nil }
        return FeedbackThreadText.block(thread.block ?? .unknown(""))
    }

    /// 펼친 줄 아래 이어 쓰기 자리가 있나(칸 또는 까닭 줄). 꺼짐이면 없다 — 그래서 지금 화면과 같다.
    package static func hasFollowUpFooter(_ book: FeedbackThreadBook?, reportID: String) -> Bool {
        composerShown(book, reportID: reportID) || blockLine(book, reportID: reportID) != nil
    }

    /// 접은 줄: 마지막 줄 하나 + 줄이 둘 이상이면 위에 "주고받은 글 N개".
    package static func collapsed(_ thread: FeedbackThread) -> (count: String?, lines: [FeedbackLine]) {
        guard let last = thread.lines.last else { return (nil, []) }
        return (thread.lines.count >= 2 ? FeedbackThreadText.exchanged(thread.lines.count) : nil, [last])
    }

    /// '새 답장' 칩이 붙는 줄 — 마지막 운영자 줄.
    package static func newReplyLineID(_ thread: FeedbackThread) -> Int64? {
        thread.lines.last { $0.from == .admin }?.id
    }

    /// [이어 쓰기]를 누를 수 있나 — 보내는 중 아님 · 칸이 보임 · 걷은 글 1~`body_max` 코드포인트.
    package static func canSend(_ book: FeedbackThreadBook?, reportID: String, draft: String, sending: Bool) -> Bool {
        guard !sending, let book, composerShown(book, reportID: reportID) else { return false }
        return (1...book.bodyMax).contains(characterCount(draft))
    }

    /// 이어 쓰기 응답을 이력에 반영한다(순수 — 맥 · 아이폰 스토어가 같은 표를 쓴다).
    /// - Parameters:
    ///   - sentBody: 보낸 걷은 글. `draftNow` 와 걷은 값이 같을 때만 칸을 비운다.
    package static func applying(
        _ outcome: FeedbackFollowUpOutcome, to book: FeedbackThreadBook?, reportID: String,
        sentBody: String, draftNow: String
    ) -> FeedbackFollowUpEffect {
        let key = FeedbackThreadWire.reportKey(reportID)
        var next = book
        switch outcome {
        case let .sent(line, _, reopened, reportStatus):
            var status: FeedbackStatus?
            if var thread = next?.threads[key] {
                if let line, !thread.lines.contains(where: { $0.id == line.id }) { thread.lines.append(line) }
                if reopened {
                    status = reportStatus ?? .open
                    thread.reportStatus = status
                    thread.reopens = false
                }
                next?.threads[key] = thread
            } else if reopened {
                status = reportStatus ?? .open
            }
            return FeedbackFollowUpEffect(
                book: next,
                clearsDraft: trimmed(draftNow) == trimmed(sentBody),
                notice: nil,
                reloads: line == nil,
                reopenedStatus: status
            )
        case let .invalid(reason, max):
            let notice: String
            switch reason {
            case "too_long": notice = FeedbackThreadText.tooLong(max ?? book?.bodyMax ?? FeedbackThreadWire.defaultBodyMax)
            case "empty": notice = FeedbackThreadText.empty
            default: notice = FeedbackThreadText.sendFailed
            }
            return FeedbackFollowUpEffect(book: next, clearsDraft: false, notice: notice, reloads: false, reopenedStatus: nil)
        case .unauthorized:
            return FeedbackFollowUpEffect(book: next, clearsDraft: false, notice: FeedbackThreadText.sendFailed, reloads: false,
                                          reopenedStatus: nil)
        case .off:
            next?.followUpOn = false
            return FeedbackFollowUpEffect(book: next, clearsDraft: false, notice: nil, reloads: false, reopenedStatus: nil)
        case let .blocked(block):
            if var thread = next?.threads[key] {
                thread.canFollowUp = false
                thread.block = block
                next?.threads[key] = thread
            }
            return FeedbackFollowUpEffect(book: next, clearsDraft: false, notice: nil, reloads: false, reopenedStatus: nil)
        }
    }
}

// MARK: - 글(세 기기 같은 글 — 안드로이드 판 14 표)

package enum FeedbackThreadText {
    package static let adminHeader = "답장"
    package static let reporterHeader = "내가 이어 쓴 글"
    package static func exchanged(_ count: Int) -> String { "주고받은 글 \(count)개" }
    package static let placeholder = "답장에 이어서 쓸 말을 적어 주세요"
    package static let send = "이어 쓰기"
    package static let sending = "보내는 중…"
    package static let reopenNote = "이어 쓰면 제보가 다시 열려요"
    package static func counter(_ count: Int, max: Int) -> String { "\(count)/\(max)" }

    package static func block(_ block: FeedbackFollowUpBlock) -> String {
        switch block {
        case .rateLimited: return "오늘은 더 이어 쓸 수 없어요. 내일 다시 써 주세요."
        case .waitReply: return "운영자 답을 기다리는 중이에요. 답이 오면 다시 쓸 수 있어요."
        case .threadFull: return "이 제보는 더 쓸 수 없어요. 새 제보로 보내 주세요."
        case .closed: return "처리가 끝난 제보예요. 새 제보로 보내 주세요."
        case .off, .notFound, .unknown: return "지금은 이어 쓸 수 없어요."
        }
    }

    package static func tooLong(_ max: Int) -> String { "\(max)자까지 쓸 수 있어요." }
    package static let empty = "이어 쓸 말을 적어 주세요."
    package static let sendFailed = "이어 쓴 글을 보내지 못했어요. 잠시 뒤 다시 보내 주세요."
}

// MARK: - 서비스

extension SupabaseWorkService {
    /// 내 제보들의 주고받은 줄. `feedback_list` 를 받은 뒤 **한 번에** 부른다(캡처 `feedback_shots` 와 같은 자리).
    /// 404 · PGRST202 · 망 실패는 던진다(호출부 몫 — 되돌린 서버면 이력을 버리고, 그 밖이면 서 있던 이력을 둔다).
    package func fetchFeedbackThreads(accessToken: String, reportIDs: [String]) async throws -> FeedbackThreadsFetch {
        let data = try await send(
            path: FeedbackThreadWire.threadsPath,
            method: "POST",
            body: FeedbackThreadsRequest(reportIDs: reportIDs),
            accessToken: accessToken,
            prefer: nil
        )
        let response = try decoder.decode(FeedbackThreadsResponse.self, from: data)
        return FeedbackThreadWire.fetch(response) { parseDate($0) }
    }

    /// 내 제보에 한 줄 이어 쓴다. 본문은 걷은 글이다.
    package func sendFeedbackFollowUp(accessToken: String, reportID: String, body: String) async throws -> FeedbackFollowUpOutcome {
        let data = try await send(
            path: FeedbackThreadWire.followUpPath,
            method: "POST",
            body: FeedbackFollowUpRequest(reportID: reportID, body: body),
            accessToken: accessToken,
            prefer: nil
        )
        let response = try decoder.decode(FeedbackFollowUpResponse.self, from: data)
        return FeedbackThreadWire.outcome(response) { parseDate($0) }
    }
}
