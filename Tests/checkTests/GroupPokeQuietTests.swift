import Foundation
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 NT-02(그룹 알림 끄기) — `take_pokes` 줄의 `quiet`(계약 §3-7 · G05 `notify__quiet`).
//  · 디코드: 키가 없거나 null 이면 끄지 않음(옛 서버 · legacy 는 늘 false — §13 ⑦ 중립값).
//  · 끄는 것: 일반 찌르기의 캐릭터 반응(움찔 · "콕 찔렀어요" 말풍선 · 엿보기) · 메시지 말풍선. 맥에는 찌르기 소리가 없다.
//  · 그대로인 것: 받은 기록(찌르기 줄) · 메시지함(대화 · 안 읽은 점 · 도착 새로고침) · **울트라 전체 화면**(PK-02 — 끄는 설정 없음).
//  · 기준선: quiet 가 없는 같은 응답은 지금과 똑같이 흐른다(대조군을 같은 시험 안에서 잰다).

private typealias Reply = GroupStoreStubProtocol.Reply

private enum PQ {
    static func row(_ id: String, kind: String, quiet: Bool?, ageSeconds: Int = 5, body: String? = nil,
                    from: String = "00000000-0000-0000-0000-0000000000b1", name: String = "민지") -> String {
        let epoch = Int(Date().timeIntervalSince1970) - ageSeconds
        let quietJSON = quiet.map { $0 ? "true" : "false" }
        let bodyJSON = body.map { "\"\($0)\"" } ?? "null"
        var json = #"{"id":"\#(id)","from_user":"\#(from)","from_display_name":"\#(name)","from_avatar_url":null,"created_epoch":\#(epoch),"kind":"\#(kind)","body":\#(bodyJSON),"from_character":null"#
        if let quietJSON { json += #","quiet":\#(quietJSON)"# }
        return json + "}"
    }

    static func rows(_ items: [String]) -> String { "[" + items.joined(separator: ",") + "]" }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }

    static func taken(_ id: String, kind: String?, quiet: Bool?, age: TimeInterval, now: Date) -> TakenPokeRow {
        TakenPokeRow(id: id, fromUser: "u-\(id)", fromDisplayName: "민지", fromAvatarUrl: nil,
                     createdEpoch: Int(now.timeIntervalSince1970 - age), kind: kind, quiet: quiet)
    }
}

/// 찔림 싱크 기록기(MainActor 한 스레드에서만 쓴다).
private final class QuietPokeSink: @unchecked Sendable {
    private(set) var batches: [[ReceivedPoke]] = []
    func record(_ batch: [ReceivedPoke]) { batches.append(batch) }
}

@MainActor private func quietStore(_ host: String, function: String = #function,
                                   handler: @escaping GroupStoreStubProtocol.Handler) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: GroupScreensFixture.bootstrap(), function: function, handler: handler)
    // 받은 기록(찌르기 줄)을 넣을 수 있게 — 기록을 한 번 받은 상태와 같다.
    store.messagePokeLogSnapshot = MessageHistoryReadSnapshot(serial: 0, serverOrder: [:])
    return store
}

@MainActor
private func waitUntil(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<300 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return condition()
}

@Suite(.serialized)
@MainActor
struct GroupPokeQuietTests {
    // MARK: - 디코드

    @Test("디코드 — quiet true · false · null · 키 없음(옛 서버). 없거나 null 이면 끄지 않음, 다른 칸은 그대로")
    func decodesQuietWithOldServerFallback() throws {
        let json = PQ.rows([
            PQ.row("a", kind: "normal", quiet: true),
            PQ.row("b", kind: "ultra", quiet: false),
            PQ.row("c", kind: "message", quiet: nil, body: "밥?"),
        ])
        var rows = try PQ.decoder().decode([TakenPokeRow].self, from: Data(json.utf8))
        #expect(rows.map(\.quiet) == [true, false, nil])
        #expect(rows.map(\.isQuiet) == [true, false, false])
        #expect(rows.map(\.kind) == ["normal", "ultra", "message"])
        #expect(rows[2].body == "밥?")

        let nullJSON = #"[{"id":"d","from_user":"u","from_display_name":"민지","from_avatar_url":null,"created_epoch":1000,"quiet":null}]"#
        rows = try PQ.decoder().decode([TakenPokeRow].self, from: Data(nullJSON.utf8))
        #expect(rows.first?.quiet == nil && rows.first?.isQuiet == false)
        // 옛 픽스처(quiet 를 모르는 멤버와이즈 호출)도 그대로 컴파일 · 끄지 않음.
        let old = TakenPokeRow(id: "e", fromUser: "u", fromDisplayName: "민지", fromAvatarUrl: nil, createdEpoch: 1000)
        #expect(!old.isQuiet)
        #expect(ReceivedPoke(id: "e", fromName: "민지", createdAt: Date(timeIntervalSince1970: 1000)).quiet == false)
    }

    // MARK: - 끄는 조건(순수)

    @Test("캐릭터 반응 — quiet 일반 찌르기만 뺀다 · 울트라 격발은 quiet 여도 그대로 · 늦어서 강등된 quiet 울트라는 일반이라 뺀다")
    func reactionDropsQuietPokesButKeepsUltraTakeover() {
        let now = Date(timeIntervalSince1970: 1_785_888_000)
        let rows = [
            PQ.taken("loud", kind: "normal", quiet: false, age: 10, now: now),
            PQ.taken("quiet", kind: "normal", quiet: true, age: 10, now: now),
            PQ.taken("old-server", kind: nil, quiet: nil, age: 10, now: now),
            PQ.taken("quiet-ultra", kind: "ultra", quiet: true, age: 10, now: now),
            PQ.taken("quiet-stale-ultra", kind: "ultra", quiet: true, age: 300, now: now),
            PQ.taken("quiet-message", kind: "message", quiet: true, age: 10, now: now),
        ]
        let fresh = WorkTimerStore.freshReceivedPokes(rows: rows, now: now)
        // 신선도 · 강등은 지금 그대로(메시지는 여기서 빠진다), quiet 는 실려 온다.
        #expect(fresh.map(\.id) == ["loud", "quiet", "old-server", "quiet-ultra", "quiet-stale-ultra"])
        #expect(fresh.map(\.quiet) == [false, true, false, true, true])
        #expect(fresh.map(\.kind) == [.normal, .normal, .normal, .ultra, .normal])

        let reaction = WorkTimerStore.pokesForReaction(fresh)
        #expect(reaction.map(\.id) == ["loud", "old-server", "quiet-ultra"])
        #expect(reaction.first { $0.id == "quiet-ultra" }?.kind == .ultra, "울트라 전체 화면을 껐다(PK-02 — 끄는 설정 없음)")

        // 기준선: quiet 가 없는 응답은 거름 전후가 같다.
        let baseline = rows.map { PQ.taken($0.id, kind: $0.kind, quiet: nil, age: now.timeIntervalSince1970 - TimeInterval($0.createdEpoch), now: now) }
        let baselineFresh = WorkTimerStore.freshReceivedPokes(rows: baseline, now: now)
        #expect(WorkTimerStore.pokesForReaction(baselineFresh) == baselineFresh)
    }

    @Test("메시지 말풍선 — quiet 메시지 줄만 말풍선에서 빠진다 · 대화 줄(메시지함)로는 quiet 도 그대로 옮긴다")
    func bubbleDropsQuietMessagesButMailboxKeepsThem() {
        let now = Date(timeIntervalSince1970: 1_785_888_000)
        func message(_ id: String, quiet: Bool?) -> TakenPokeRow {
            var row = PQ.taken(id, kind: "message", quiet: quiet, age: 5, now: now)
            row.body = "밥?"
            return row
        }
        let rows = [message("m-loud", quiet: false), message("m-quiet", quiet: true), message("m-old", quiet: nil)]
        #expect(WorkTimerStore.bubbleEligibleMessageRows(rows).map(\.id) == ["m-loud", "m-old"])
        #expect(WorkTimerStore.freshReceivedMessages(rows: WorkTimerStore.bubbleEligibleMessageRows(rows), now: now).map(\.id)
                == ["m-loud", "m-old"])
        #expect(WorkTimerStore.consumedMessageEntries(rows: rows, receiptsKnown: true).map(\.id) == ["m-loud", "m-quiet", "m-old"],
                "메시지함에서 quiet 줄이 빠졌다")
    }

    // MARK: - 스토어 한 바퀴(take_pokes 한 번)

    @Test("drain — quiet 찌르기 · 메시지는 반응 · 말풍선 없이 받은 기록 · 메시지함에만 · 같은 응답에 quiet 가 없으면 지금 그대로")
    func drainRoutesQuietRowsToRecordsOnly() async {
        let quietHost = "poke-quiet-drain"
        let quiet = quietStore(quietHost) { call, _ in
            guard call.rpc == "take_pokes" else { return nil }
            return Reply(body: PQ.rows([
                PQ.row("p-quiet", kind: "normal", quiet: true),
                PQ.row("p-loud", kind: "normal", quiet: false, from: "00000000-0000-0000-0000-0000000000b2", name: "준호"),
                PQ.row("m-quiet", kind: "message", quiet: true, body: "조용히 왔어요"),
                PQ.row("m-loud", kind: "message", quiet: false, body: "들려요",
                       from: "00000000-0000-0000-0000-0000000000b2", name: "준호"),
            ]))
        }
        defer { groupScreenStopLoops(quiet) }
        let sink = QuietPokeSink()
        quiet.onPokesReceived = { sink.record($0) }

        let outcome = await quiet.drainReceivedPokes()
        #expect(outcome == .ok(count: 4))
        #expect(sink.batches.map { $0.map(\.id) } == [["p-loud"]], "quiet 찌르기가 캐릭터 반응으로 갔다")
        #expect(quiet.receivedMessages.map(\.id) == ["m-loud"], "quiet 메시지가 말풍선 큐에 올랐다")
        #expect(Set(quiet.messagePokeLog.map(\.id)) == ["p-quiet", "p-loud"], "받은 기록에서 quiet 찌르기가 빠졌다")
        #expect(quiet.messagePokeLog.first { $0.id == "p-quiet" }?.isUnread == true)
        // 메시지함: 소비한 메시지 줄이 있으면 도착 새로고침(요약)을 낸다 — quiet 여도.
        #expect(await waitUntil { GroupStoreStubProtocol.rpcs(host: quietHost).contains { $0.hasPrefix("message_unread_summary") } },
                "도착 새로고침을 안 냈다: \(GroupStoreStubProtocol.rpcs(host: quietHost))")

        // quiet 메시지만 온 틱 — 반응 · 말풍선 0, 새로고침은 그대로.
        let onlyHost = "poke-quiet-only-message"
        let only = quietStore(onlyHost) { call, _ in
            call.rpc == "take_pokes" ? Reply(body: PQ.rows([PQ.row("m-only", kind: "message", quiet: true, body: "쉿")])) : nil
        }
        defer { groupScreenStopLoops(only) }
        let onlySink = QuietPokeSink()
        only.onPokesReceived = { onlySink.record($0) }
        await only.drainReceivedPokes()
        #expect(onlySink.batches.isEmpty && only.receivedMessages.isEmpty)
        #expect(await waitUntil { GroupStoreStubProtocol.rpcs(host: onlyHost).contains { $0.hasPrefix("message_unread_summary") } })

        // 기준선: 같은 줄에 quiet 키가 없으면(옛 서버 · legacy) 지금처럼 다 반응 · 말풍선.
        let baseHost = "poke-quiet-baseline"
        let base = quietStore(baseHost) { call, _ in
            guard call.rpc == "take_pokes" else { return nil }
            return Reply(body: PQ.rows([
                PQ.row("p-quiet", kind: "normal", quiet: nil),
                PQ.row("p-loud", kind: "normal", quiet: false, from: "00000000-0000-0000-0000-0000000000b2", name: "준호"),
                PQ.row("m-quiet", kind: "message", quiet: nil, body: "조용히 왔어요"),
                PQ.row("m-loud", kind: "message", quiet: false, body: "들려요",
                       from: "00000000-0000-0000-0000-0000000000b2", name: "준호"),
            ]))
        }
        defer { groupScreenStopLoops(base) }
        let baseSink = QuietPokeSink()
        base.onPokesReceived = { baseSink.record($0) }
        await base.drainReceivedPokes()
        #expect(baseSink.batches.map { $0.map(\.id) } == [["p-quiet", "p-loud"]])
        #expect(base.receivedMessages.map(\.id) == ["m-quiet", "m-loud"])
    }

    @Test("drain — quiet 울트라는 전체 화면 그대로(결정 PK-02) · 같은 틱의 quiet 일반 찌르기는 '외 N명'에 안 센다")
    func drainKeepsQuietUltraTakeover() async {
        let host = "poke-quiet-ultra"
        let store = quietStore(host) { call, _ in
            guard call.rpc == "take_pokes" else { return nil }
            return Reply(body: PQ.rows([
                PQ.row("u-quiet", kind: "ultra", quiet: true),
                PQ.row("p-quiet", kind: "normal", quiet: true, from: "00000000-0000-0000-0000-0000000000b2", name: "준호"),
            ]))
        }
        defer { groupScreenStopLoops(store) }
        let sink = QuietPokeSink()
        store.onPokesReceived = { sink.record($0) }
        await store.drainReceivedPokes()
        #expect(sink.batches.count == 1)
        #expect(sink.batches.first?.map(\.id) == ["u-quiet"])
        #expect(sink.batches.first?.first?.kind == .ultra)
        #expect(Set(store.messagePokeLog.map(\.id)) == ["u-quiet", "p-quiet"])
    }
}
