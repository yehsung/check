import Foundation
import Testing
@testable import CheckCore

// B15 제보 답장 이력 — 공용 몫(CheckCore `FeedbackThreadWire` · `FeedbackThreadRules` · `FeedbackThreadText`). 맥 · 아이폰이 같이 쓴다.
// 정본: 계약 `.claude/feature-survey-1206/server/B15-feedback-reply-thread-contract.md` · 안드로이드 판 14 `android-v14-b15-done.md`.
// 응답은 **서비스 디코더**(convertFromSnakeCase)로 읽힌다 — 망 막이 `ServerThreeStub` 로 진짜 서비스 길을 지난다.

private let b15Report = "ABCDEF01-2345-6789-ABCD-EF0123456789"
private let b15Key = b15Report.lowercased()

/// 계약 '제보자 RPC' 의 응답 꼴 그대로(줄 넷 — 운영자 · 나 · 모르는 from · id 없는 줄).
private let b15ThreadsOK = """
{"status":"ok","followup_on":true,"body_max":1000,"threads":[
 {"report_id":"\(b15Report)","report_status":"done","can_follow_up":true,"block":null,"reopens":true,"lines":[
  {"line_id":11,"from":"admin","body":"확인했어요","created_at":"2026-12-08T01:02:03.123456+00:00"},
  {"line_id":12,"from":"reporter","body":"고마워요","created_at":"2026-12-08T01:05:00+00:00"},
  {"line_id":13,"from":"bot","body":"모르는 쪽","created_at":"2026-12-08T01:06:00+00:00"},
  {"from":"admin","body":"id 없음","created_at":"2026-12-08T01:07:00+00:00"},
  {"line_id":14,"from":"admin","body":"시각 이상","created_at":"어제"}]},
 {"report_id":"22222222-0000-0000-0000-000000000002","report_status":"open","can_follow_up":false,"block":"wait_reply","reopens":false,"lines":[]}]}
"""

@Suite("B15 공용 — 이력 읽기 · 본문 · 판정 · 글")
struct B15FeedbackThreadCoreTests {
    @Test("이력 읽기: 계약 응답 그대로 · 모르는 from · id 없는 줄은 버리고 · 시각을 못 읽어도 줄은 남긴다")
    func readsContractThreads() async throws {
        let host = "b15-core-read.test"
        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, FeedbackThreadWire.threadsPath, b15ThreadsOK)
        let fetch = try await ServerThreeStub.service(host).fetchFeedbackThreads(accessToken: "t", reportIDs: [b15Report, " X "])
        guard case let .loaded(book) = fetch else { Issue.record("loaded 가 아니다: \(fetch)"); return }
        #expect(book.followUpOn)
        #expect(book.bodyMax == 1000)
        let thread = try #require(book.thread(for: b15Report))
        #expect(thread.reportID == b15Key)
        #expect(thread.reportStatus == .done)
        #expect(thread.reopens)
        #expect(thread.lines.map(\.id) == [11, 12, 14])
        #expect(thread.lines.map(\.from) == [.admin, .reporter, .admin])
        #expect(thread.lines[0].createdAt != nil)
        #expect(thread.lines[1].createdAt != nil, "소수초 없는 시각도 읽는다")
        #expect(thread.lines[2].createdAt == nil, "못 읽은 시각은 지어내지 않는다")
        let other = try #require(book.thread(for: "22222222-0000-0000-0000-000000000002"))
        #expect(other.block == .waitReply)
        #expect(!other.isOpenForFollowUp)

        let sent = try #require(ServerThreeStub.log(host).last)
        #expect(sent.path == "/rest/v1/rpc/feedback_threads")
        #expect(sent.keys == ["p_report_ids"])
        #expect(sent.json?["p_report_ids"] as? [String] == [b15Key, "x"], "id 는 걷고 소문자로")
    }

    @Test("이력 읽기: status 갈래 — unauthorized · invalid · 모르는 값 · body_max 없음은 1000")
    func statusBranches() {
        let parse: (String) -> Date? = { _ in nil }
        #expect(FeedbackThreadWire.fetch(.init(status: "unauthorized", followupOn: nil, bodyMax: nil, threads: nil), parseDate: parse) == .unauthorized)
        #expect(FeedbackThreadWire.fetch(.init(status: "invalid", followupOn: nil, bodyMax: nil, threads: nil), parseDate: parse) == .unusable)
        #expect(FeedbackThreadWire.fetch(.init(status: "새것", followupOn: nil, bodyMax: nil, threads: nil), parseDate: parse) == .unusable)
        guard case let .loaded(book) = FeedbackThreadWire.fetch(.init(status: "ok", followupOn: nil, bodyMax: nil, threads: []), parseDate: parse)
        else { Issue.record("loaded 가 아니다"); return }
        #expect(!book.followUpOn, "followup_on 이 없으면 꺼짐")
        #expect(book.bodyMax == 1000)
    }

    @Test("되돌린 서버(404 PGRST202)는 던지고 '함수 없음'으로 접힌다")
    func missingFunctionThrows() async {
        let host = "b15-core-404.test"
        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, FeedbackThreadWire.threadsPath, status: 404, ServerThreeStub.missingFunction)
        do {
            _ = try await ServerThreeStub.service(host).fetchFeedbackThreads(accessToken: "t", reportIDs: [b15Report])
            Issue.record("던지지 않았다")
        } catch {
            #expect(ServerCapability.isMissingFunction(error))
        }
    }

    @Test("이어 쓰기: 본문 키 둘 · 걷은 글 · 응답 갈래 전부")
    func followUpBodyAndOutcomes() async throws {
        let host = "b15-core-follow.test"
        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, FeedbackThreadWire.followUpPath, """
        {"status":"ok","duplicate":false,"reopened":true,"report_status":"open","line":{"line_id":21,"from":"reporter","body":"더 있어요","created_at":"2026-12-08T02:00:00.5+00:00"}}
        """)
        let outcome = try await ServerThreeStub.service(host).sendFeedbackFollowUp(accessToken: "t", reportID: b15Report, body: "\n\t 더 있어요  \n")
        guard case let .sent(line, duplicate, reopened, status) = outcome else { Issue.record("sent 가 아니다: \(outcome)"); return }
        #expect(line?.id == 21 && line?.from == .reporter && line?.body == "더 있어요")
        #expect(line?.createdAt != nil, "소수초 한 자리 시각도 읽는다")
        #expect(!duplicate && reopened && status == .open)
        let sent = try #require(ServerThreeStub.log(host).last)
        #expect(sent.path == "/rest/v1/rpc/feedback_follow_up")
        #expect(sent.keys == ["p_body", "p_report_id"])
        #expect(sent.json?["p_body"] as? String == "더 있어요")
        #expect(sent.json?["p_report_id"] as? String == b15Key)

        let parse: (String) -> Date? = { _ in nil }
        func out(_ json: String) throws -> FeedbackFollowUpOutcome {
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            return FeedbackThreadWire.outcome(try decoder.decode(FeedbackFollowUpResponse.self, from: Data(json.utf8)), parseDate: parse)
        }
        #expect(try out(#"{"status":"invalid","reason":"too_long","max":1000}"#) == .invalid(reason: "too_long", max: 1000))
        #expect(try out(#"{"status":"off"}"#) == .off)
        #expect(try out(#"{"status":"unauthorized"}"#) == .unauthorized)
        #expect(try out(#"{"status":"rate_limited","max":20}"#) == .blocked(.rateLimited))
        #expect(try out(#"{"status":"wait_reply","max":5}"#) == .blocked(.waitReply))
        #expect(try out(#"{"status":"thread_full","max":100}"#) == .blocked(.threadFull))
        #expect(try out(#"{"status":"closed"}"#) == .blocked(.closed))
        #expect(try out(#"{"status":"not_found"}"#) == .blocked(.notFound))
        #expect(try out(#"{"status":"새것"}"#) == .blocked(.unknown("새것")))
        #expect(try out(#"{"status":"ok","duplicate":true}"#) == .sent(line: nil, duplicate: true, reopened: false, reportStatus: nil))
    }
}

@Suite("B15 공용 — 화면 판정(스위치 꺼짐이면 지금 화면)")
struct B15FeedbackThreadRulesTests {
    private func line(_ id: Int64, _ from: FeedbackLineAuthor) -> FeedbackLine {
        FeedbackLine(id: id, from: from, body: "글 \(id)", createdAt: nil)
    }

    private func book(on: Bool, lines: [FeedbackLine], canFollowUp: Bool = true, block: FeedbackFollowUpBlock? = nil,
                      reopens: Bool = false) -> FeedbackThreadBook {
        FeedbackThreadBook(followUpOn: on, bodyMax: 1000, threads: [
            b15Key: FeedbackThread(reportID: b15Report, reportStatus: .open, canFollowUp: canFollowUp, block: block,
                                   reopens: reopens, lines: lines)
        ])
    }

    @Test("꺼짐: 운영자 줄만이면 줄 목록 없음 · 칸 없음 · 까닭 없음 · 아래 자리 없음(= 지금 화면)")
    func switchedOffLooksLikeToday() {
        let off = book(on: false, lines: [line(1, .admin)])
        #expect(FeedbackThreadRules.shownThread(off, reportID: b15Report) == nil)
        #expect(!FeedbackThreadRules.composerShown(off, reportID: b15Report))
        #expect(FeedbackThreadRules.blockLine(off, reportID: b15Report) == nil)
        #expect(!FeedbackThreadRules.hasFollowUpFooter(off, reportID: b15Report))
        // 꺼짐인데 못 쓰는 제보여도 아무 말 안 한다.
        let offBlocked = book(on: false, lines: [line(1, .admin)], canFollowUp: false, block: .rateLimited)
        #expect(FeedbackThreadRules.blockLine(offBlocked, reportID: b15Report) == nil)
        #expect(FeedbackThreadRules.shownThread(nil, reportID: b15Report) == nil)
    }

    @Test("꺼짐이어도 내가 이어 쓴 줄이 있는 제보는 줄 그대로(켰다 끈 뒤) · 칸은 없다")
    func switchedOffKeepsMyLines() {
        let off = book(on: false, lines: [line(1, .admin), line(2, .reporter)])
        #expect(FeedbackThreadRules.shownThread(off, reportID: b15Report)?.lines.count == 2)
        #expect(!FeedbackThreadRules.hasFollowUpFooter(off, reportID: b15Report))
    }

    @Test("켜짐: 줄 목록 · 칸 / 못 쓰면 까닭 한 줄(block 없는데 못 씀 = '지금은 이어 쓸 수 없어요.')")
    func switchedOn() {
        let on = book(on: true, lines: [line(1, .admin)])
        #expect(FeedbackThreadRules.shownThread(on, reportID: b15Report) != nil)
        #expect(FeedbackThreadRules.composerShown(on, reportID: b15Report))
        #expect(FeedbackThreadRules.blockLine(on, reportID: b15Report) == nil)
        let blocked = book(on: true, lines: [], canFollowUp: false, block: .threadFull)
        #expect(!FeedbackThreadRules.composerShown(blocked, reportID: b15Report))
        #expect(FeedbackThreadRules.blockLine(blocked, reportID: b15Report) == "이 제보는 더 쓸 수 없어요. 새 제보로 보내 주세요.")
        let silent = book(on: true, lines: [], canFollowUp: false, block: nil)
        #expect(FeedbackThreadRules.blockLine(silent, reportID: b15Report) == "지금은 이어 쓸 수 없어요.")
        let contradiction = book(on: true, lines: [], canFollowUp: true, block: .closed)
        #expect(!FeedbackThreadRules.composerShown(contradiction, reportID: b15Report), "can_follow_up 이 참이어도 block 이 있으면 못 쓴다")
    }

    @Test("접은 줄: 마지막 줄 하나 + 둘 이상이면 '주고받은 글 N개' · 새 답장 칩은 마지막 운영자 줄")
    func collapsedAndChip() {
        let thread = FeedbackThread(reportID: b15Report, reportStatus: .open, canFollowUp: true, block: nil, reopens: false,
                                    lines: [line(1, .admin), line(2, .reporter), line(3, .admin), line(4, .reporter)])
        let folded = FeedbackThreadRules.collapsed(thread)
        #expect(folded.count == "주고받은 글 4개")
        #expect(folded.lines.map(\.id) == [4])
        #expect(FeedbackThreadRules.newReplyLineID(thread) == 3)
        let single = FeedbackThread(reportID: b15Report, reportStatus: .open, canFollowUp: true, block: nil, reopens: false, lines: [line(1, .admin)])
        #expect(FeedbackThreadRules.collapsed(single).count == nil)
    }

    @Test("보내기 판정: 코드포인트 셈(이모지 하나 = 1) · 걷은 글 1~1000 · 보내는 중 · 꺼짐이면 못 보냄")
    func canSendCountsCodepoints() {
        let on = book(on: true, lines: [])
        #expect(FeedbackThreadRules.characterCount(" 👍🏽가 ") == 3, "👍🏽 은 코드포인트 둘 + 가")
        #expect(!FeedbackThreadRules.canSend(on, reportID: b15Report, draft: "  \n ", sending: false))
        #expect(FeedbackThreadRules.canSend(on, reportID: b15Report, draft: String(repeating: "가", count: 1000), sending: false))
        #expect(!FeedbackThreadRules.canSend(on, reportID: b15Report, draft: String(repeating: "가", count: 1001), sending: false))
        // UTF-16 으로 세면 500 이모지 = 1000 이라 통과하지만 코드포인트로는 500 — 통과. 1001 코드포인트 이모지는 막힌다.
        #expect(FeedbackThreadRules.canSend(on, reportID: b15Report, draft: String(repeating: "😀", count: 1000), sending: false))
        #expect(!FeedbackThreadRules.canSend(on, reportID: b15Report, draft: String(repeating: "😀", count: 1001), sending: false))
        #expect(!FeedbackThreadRules.canSend(on, reportID: b15Report, draft: "글", sending: true))
        #expect(!FeedbackThreadRules.canSend(book(on: false, lines: []), reportID: b15Report, draft: "글", sending: false))
    }

    @Test("응답 반영: 붙임 · 겹침 안 붙임 · 초안이 같을 때만 비움 · 다시 열림 · 거절 글 · off · 못 씀")
    func applyingOutcomes() {
        let start = book(on: true, lines: [line(1, .admin)], reopens: true)
        let mine = line(5, .reporter)
        var effect = FeedbackThreadRules.applying(.sent(line: mine, duplicate: false, reopened: true, reportStatus: .open),
                                                  to: start, reportID: b15Report, sentBody: "글 5", draftNow: " 글 5 ")
        #expect(effect.book?.thread(for: b15Report)?.lines.map(\.id) == [1, 5])
        #expect(effect.clearsDraft)
        #expect(effect.reopenedStatus == .open)
        #expect(effect.book?.thread(for: b15Report)?.reopens == false)
        #expect(!effect.reloads)
        // 겹침(같은 line_id) — 두 번 붙이지 않는다.
        effect = FeedbackThreadRules.applying(.sent(line: mine, duplicate: true, reopened: false, reportStatus: nil),
                                              to: effect.book, reportID: b15Report, sentBody: "글 5", draftNow: "글 5 그리고 더")
        #expect(effect.book?.thread(for: b15Report)?.lines.map(\.id) == [1, 5])
        #expect(!effect.clearsDraft, "보내는 동안 더 쓴 글은 남긴다")
        // ok 인데 줄 없음 → 다시 받기.
        #expect(FeedbackThreadRules.applying(.sent(line: nil, duplicate: false, reopened: false, reportStatus: nil),
                                             to: start, reportID: b15Report, sentBody: "a", draftNow: "a").reloads)
        // 거절 글.
        #expect(FeedbackThreadRules.applying(.invalid(reason: "too_long", max: 800), to: start, reportID: b15Report, sentBody: "a", draftNow: "a").notice
                == "800자까지 쓸 수 있어요.")
        #expect(FeedbackThreadRules.applying(.invalid(reason: "too_long", max: nil), to: start, reportID: b15Report, sentBody: "a", draftNow: "a").notice
                == "1000자까지 쓸 수 있어요.")
        #expect(FeedbackThreadRules.applying(.invalid(reason: "empty", max: nil), to: start, reportID: b15Report, sentBody: "a", draftNow: "a").notice
                == "이어 쓸 말을 적어 주세요.")
        let failed = FeedbackThreadRules.applying(.unauthorized, to: start, reportID: b15Report, sentBody: "a", draftNow: "a")
        #expect(failed.notice == "이어 쓴 글을 보내지 못했어요. 잠시 뒤 다시 보내 주세요.")
        #expect(!failed.clearsDraft)
        // off — 스위치 꺼짐으로 → 칸이 숨는다 · 글은 남김.
        let off = FeedbackThreadRules.applying(.off, to: start, reportID: b15Report, sentBody: "a", draftNow: "a")
        #expect(off.book?.followUpOn == false)
        #expect(!FeedbackThreadRules.composerShown(off.book, reportID: b15Report))
        #expect(!off.clearsDraft)
        // 못 씀 — 칸 대신 까닭.
        let limited = FeedbackThreadRules.applying(.blocked(.rateLimited), to: start, reportID: b15Report, sentBody: "a", draftNow: "a")
        #expect(FeedbackThreadRules.blockLine(limited.book, reportID: b15Report) == "오늘은 더 이어 쓸 수 없어요. 내일 다시 써 주세요.")
        #expect(!limited.clearsDraft)
    }

    @Test("글(세 기기 같은 글)")
    func texts() {
        #expect(FeedbackThreadText.adminHeader == "답장")
        #expect(FeedbackThreadText.reporterHeader == "내가 이어 쓴 글")
        #expect(FeedbackThreadText.placeholder == "답장에 이어서 쓸 말을 적어 주세요")
        #expect(FeedbackThreadText.send == "이어 쓰기")
        #expect(FeedbackThreadText.sending == "보내는 중…")
        #expect(FeedbackThreadText.reopenNote == "이어 쓰면 제보가 다시 열려요")
        #expect(FeedbackThreadText.counter(12, max: 1000) == "12/1000")
        #expect(FeedbackThreadText.block(.waitReply) == "운영자 답을 기다리는 중이에요. 답이 오면 다시 쓸 수 있어요.")
        #expect(FeedbackThreadText.block(.closed) == "처리가 끝난 제보예요. 새 제보로 보내 주세요.")
        #expect(FeedbackThreadText.block(.unknown("x")) == "지금은 이어 쓸 수 없어요.")
    }
}
