import Foundation
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 — CheckCore 공용 모델 칸 맞추기(안드로이드 판 10 골든 갈림 D1~D5 · 계약 판 1 §13-7).
//
// 재는 것(칸마다 '있음 · 없음' 둘 다 — 없음 쪽이 지금 바이트 · 화면 그대로임을 함께 잰다):
//   · D1 큐브 `suspended` — 모르는 값으로 접히지 않고 대결 공용 문구(`DuelGroupText.suspended`)로 말한다.
//   · D2 찌르기 명부 `team_ids` — 옵셔널 · 모양이 어긋나도 그 칸만 nil(줄은 산다).
//   · D3 1:1 줄 `can_send` · `from_deleted` · `peer_deleted` — 줄 타입 넷(+ with_reads · with_pokes) · 표시 한 건까지 옮김 ·
//     탈퇴한 상대 이름 · 맥 대화의 읽기만 문(입력칸 · 이모티콘 · 본체 가드가 한 규칙).
//   · D4 신고 응답 status — rate_limit · invalid 를 접수로 보이지 않는다 · 빈 본문(옛 서버)은 지금처럼 접수.
//   · D5 확성기 정보 그룹 대기 칸.
// ★ 픽스처 본문은 전부 합성 문자열이다.

private func gfDecoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase   // 서비스와 같은 규약(SupabaseWorkService)
    return decoder
}

private func gfDecode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try gfDecoder().decode(type, from: Data(json.utf8))
}

private let gfPeer = MessageReadFixture.peerA
private let gfOther = MessageReadFixture.peerB

@MainActor
private func gfService() -> SupabaseWorkService {
    SupabaseWorkService(projectURL: URL(string: "http://gf-fields.invalid")!, anonKey: "anon-test-key")
}

@MainActor
@Suite struct CheckCoreGroupFieldsTests {
    // MARK: - D1 큐브 suspended

    @Test func 큐브_suspended_는_모르는_값으로_접히지_않고_대결_공용_문구로_말한다() throws {
        let statuses = try JSONDecoder().decode([RummyRPCStatus].self, from: Data(#"["suspended","no_such_word"]"#.utf8))
        #expect(statuses == [.suspended, .unknown], "suspended 가 .unknown 으로 접혔다(버튼이 '잠시 후 다시' 로 멎는다)")
        let response = try JSONDecoder().decode(RummyActionResponse.self, from: Data(#"{"status":"suspended"}"#.utf8))
        #expect(response.status == .suspended)
        for action in [RummyNoticeText.Action.create, .invite, .join, .start] {
            #expect(RummyNoticeText.status(.suspended, for: action) == DuelGroupText.suspended)
            #expect(RummyNoticeText.status(.suspended, for: action, groupMode: true) == DuelGroupText.suspended)
        }
        #expect(DuelGroupText.suspended == "이용이 정지된 계정이라 지금은 대결할 수 없어요", "안드로이드 판 10 과 같은 글")
    }

    // MARK: - D2 찌르기 명부 team_ids

    @Test func 명부_team_ids_는_있으면_읽고_없거나_어긋나면_그_칸만_nil() throws {
        let rows = try gfDecode([PokeDirectoryRow].self, """
        [{"user_id":"a","display_name":"가","avatar_url":null,"is_working":true,"team_ids":["t1","t2"]},
         {"user_id":"b","display_name":"나","avatar_url":null,"is_working":false},
         {"user_id":"c","display_name":"다","avatar_url":null,"is_working":true,"team_ids":null},
         {"user_id":"d","display_name":"라","avatar_url":null,"is_working":true,"team_ids":"t1"}]
        """)
        #expect(rows.map(\.teamIds) == [["t1", "t2"], nil, nil, nil])
        #expect(rows.map(\.userId) == ["a", "b", "c", "d"], "칸 모양 하나가 어긋났다고 줄이 사라졌다")
        #expect(PokeDirectoryRow(userId: "x", displayName: "x", avatarUrl: nil, isWorking: true).teamIds == nil)
    }

    // MARK: - D3 1:1 줄 칸

    @Test func 일대일_줄_타입_넷이_세_칸을_읽고_칸이_없으면_nil() throws {
        let withFields = #""can_send":false,"from_deleted":true,"peer_deleted":true"#
        let history = try gfDecode([MessageHistoryRow].self, """
        [{"id":"m1","from_user":null,"to_user":"me","body":"합성","created_at":null,"is_mine":false,"peer_user_id":"p",
          "peer_display_name":null,"peer_avatar_url":null,"created_epoch":1790000000,\(withFields)},
         {"id":"m2","from_user":"p","to_user":"me","body":"합성","created_at":null,"is_mine":false,"peer_user_id":"p",
          "peer_display_name":"소라","peer_avatar_url":null,"created_epoch":1790000000}]
        """)
        #expect(history.map(\.canSend) == [false, nil])
        #expect(history.map(\.fromDeleted) == [true, nil])
        #expect(history.map(\.peerDeleted) == [true, nil])

        let reads = try gfDecode([MessageHistoryReadsRow].self, """
        [{"id":"r1","peer_user_id":"p","body":"합성","created_epoch":1,"read_by_peer":null,"unread":true,\(withFields)},
         {"id":"r2","peer_user_id":"p","body":"합성","created_epoch":1,"read_by_peer":null,"unread":true}]
        """)
        #expect(reads.map(\.canSend) == [false, nil] && reads.map(\.peerDeleted) == [true, nil])

        let pokes = try gfDecode([MessageHistoryWithPokesRow].self, """
        [{"id":"k1","peer_user_id":"p","body":"합성","created_epoch":1,"kind":"message",\(withFields)},
         {"id":"k2","peer_user_id":"p","body":"합성","created_epoch":1,"kind":"message"}]
        """)
        #expect(pokes.map(\.canSend) == [false, nil] && pokes.map(\.fromDeleted) == [true, nil] && pokes.map(\.peerDeleted) == [true, nil])

        let page = try gfDecode([MessagePageRow].self, """
        [{"id":"g1","is_mine":false,"body":"합성","created_epoch_us":1,\(withFields)},
         {"id":"g2","is_mine":false,"body":"합성","created_epoch_us":1}]
        """)
        #expect(page.map(\.canSend) == [false, nil] && page.map(\.fromDeleted) == [true, nil] && page.map(\.peerDeleted) == [true, nil])

        let summary = try gfDecode(MessageUnreadSummaryResponse.self, """
        {"status":"ok","total":3,"peers":[{"peer_user_id":"p","count":2,"last_epoch_ms":1,\(withFields)},
                                          {"peer_user_id":"q","count":1,"last_epoch_ms":1}]}
        """)
        #expect(summary.peers?.map(\.canSend) == [false, nil])
        #expect(summary.peers?.map(\.fromDeleted) == [true, nil])
        #expect(summary.peers?.map(\.peerDeleted) == [true, nil])
        #expect(summary.summary?.total == 3, "새 칸이 요약 셈을 바꿨다")
    }

    @Test func 일대일_세_칸이_표시_한_건까지_옮겨지고_탈퇴한_상대는_이름이_바뀐다() async throws {
        let service = gfService()
        let deleted = MessageHistoryReadsRow(
            id: "r1", fromUser: nil, toUser: MessageReadFixture.me, body: "합성", createdAt: nil, isMine: false,
            peerUserId: gfPeer, peerDisplayName: nil, peerAvatarUrl: "https://example.invalid/a.png", createdEpoch: 1_790_000_000,
            readByPeer: nil, unread: false, canSend: false, fromDeleted: true, peerDeleted: true
        )
        let entry = try #require(await service.messageHistoryEntry(fromReadsRow: deleted))
        #expect(entry.canSend == false && entry.fromDeleted == true && entry.peerDeleted == true)
        #expect(entry.peerName == "탈퇴한 사용자" && entry.peerAvatarURL == nil)
        #expect(entry.peerUserID == gfPeer, "탈퇴한 상대의 줄이 버려졌다(계약: peer_user_id 는 남긴다)")

        // 칸 없는 줄(옛 서버 · legacy) — 지금 옮김 그대로(이름 폴백 '사용자', 아바타 그대로, 세 칸 nil).
        let legacy = MessageHistoryReadsRow(
            id: "r2", fromUser: gfPeer, toUser: MessageReadFixture.me, body: "합성", createdAt: nil, isMine: false,
            peerUserId: gfPeer, peerDisplayName: nil, peerAvatarUrl: "https://example.invalid/a.png", createdEpoch: 1_790_000_000,
            readByPeer: nil, unread: true
        )
        let plain = try #require(await service.messageHistoryEntry(fromReadsRow: legacy))
        #expect(plain.canSend == nil && plain.fromDeleted == nil && plain.peerDeleted == nil)
        #expect(plain.peerName == "사용자" && plain.peerAvatarURL != nil)

        // with_pokes 길(맥 조회 박자) — 같은 옮김.
        let viaPokes = await service.messageHistoryWithPokes(fromRows: [MessageHistoryWithPokesRow(
            id: "k1", toUser: MessageReadFixture.me, body: "합성", isMine: false, peerUserId: gfPeer, createdEpoch: 1_790_000_000,
            kind: "message", canSend: false, fromDeleted: false, peerDeleted: false
        )])
        #expect(viaPokes.messages.first?.canSend == false)
        #expect(viaPokes.messages.first?.peerDeleted == false && viaPokes.messages.first?.peerName == "사용자")

        // message_page 길 · 지난 쪽 사본(pageEntry) · 사진 얹기 사본(replacingBody)이 칸을 잃지 않는다.
        let pageRow = MessagePageRow(id: "g1", fromUser: gfPeer, toUser: MessageReadFixture.me, body: "합성", isMine: false,
                                     createdEpochMs: 1_790_000_000_000, canSend: false, peerDeleted: true)
        let paged = try #require(await service.messagePageEntry(pageRow, peer: gfPeer, me: MessageReadFixture.me, peerName: "소라"))
        #expect(paged.canSend == false && paged.peerDeleted == true && paged.peerName == "탈퇴한 사용자")
        #expect(MessageOlderHistoryRules.pageEntry(paged).canSend == false)
        #expect(MessageOlderHistoryRules.pageEntry(paged).peerDeleted == true)
        #expect(paged.replacingBody("바꿈", photo: nil).canSend == false)
    }

    @Test(.gomokuDefaultsCleanup)
    func 맥_대화는_가장_최근_줄의_can_send_가_false_면_읽기만이다() async {
        let (store, host) = makeMessageReadStore("gf-readonly") { call, _ in
            call.rpc == "send_message" ? MessageReadStubProtocol.Reply(body: #"{"status":"ok"}"#) : nil
        }
        store.openMessagePanel(peer: gfPeer)
        store.messageDraft = "합성 문장"
        let t0 = MessageReadFixture.now
        func entry(_ id: String, peer: String = gfPeer, at offset: TimeInterval, canSend: Bool?, peerDeleted: Bool? = nil) -> MessageHistoryEntry {
            MessageHistoryEntry(id: id, peerUserID: peer, peerName: "소라", peerAvatarURL: nil, body: "합성",
                                createdAt: t0.addingTimeInterval(offset), isMine: false, canSend: canSend, peerDeleted: peerDeleted)
        }

        // 기준선: 칸 없는 줄뿐(옛 서버 · legacy) — 지금처럼 보낼 수 있다.
        store.messageHistory = [entry("a", at: -60, canSend: nil)]
        #expect(store.messageFocusBlock == nil)
        #expect(store.canSendMessageNow && store.canSendStickerNow)

        // 서버가 칸을 실어 준 가장 최근 줄이 false — 읽기만. 그 뒤의 칸 없는 줄(방금 보낸 말 등)은 판정을 덮지 않는다.
        store.messageHistory = [entry("a", at: -60, canSend: true), entry("b", at: -30, canSend: false), entry("c", at: -10, canSend: nil)]
        #expect(store.messageFocusBlock == .readOnly)
        #expect(!store.canSendMessageNow && !store.canSendStickerNow && !store.canSendPhotoNow)
        let composer = MessageComposerView(store: store)
        #expect(composer.sendHelp == MessageNoticeText.readOnlyNotice)
        #expect(composer.stickerHelp == MessageNoticeText.readOnlyNotice)
        // 본체 가드(Enter · 이모티콘 · 다른 문으로 와도) — 요청 0 · 한 줄 까닭 · 초안은 남는다.
        store.sendMessage(to: gfPeer, body: "합성 문장", clearsDraftOnSuccess: true)
        #expect(store.messageNotice == MessageNoticeText.readOnlyNotice)
        #expect(!store.sendSticker(.allCases[0]))
        await messageReadWait(1) { false }
        #expect(MessageReadStubProtocol.count(host: host, rpc: "send_message") == 0, "읽기만인 대화에서 메시지 요청이 나갔다")
        #expect(store.messageDraft == "합성 문장")

        // 다른 사람의 읽기만은 이 대화를 막지 않는다.
        store.messageHistory = [entry("a", at: -60, canSend: true), entry("z", peer: gfOther, at: -5, canSend: false)]
        #expect(store.messageFocusBlock == nil && store.canSendMessageNow)

        // 탈퇴한 상대 — 이름 줄과 같은 문.
        store.messageHistory = [entry("d", at: -5, canSend: false, peerDeleted: true)]
        #expect(store.messageFocusBlock == .peerDeleted)
        #expect(!store.canSendMessageNow)
        #expect(MessageComposerView(store: store).sendHelp == MessageNoticeText.deletedPeerNotice)

        // 찌르기 판정은 읽기만을 모른다(메시지 쪽에서만 선다).
        #expect(store.focusSendBlock(to: gfPeer) == nil)
    }

    /// 골든 2부(안드로이드 72fecd73 · 맥 몫 1) — 찌르기 줄도 행의 세 칸을 옮긴다. 탈퇴한 상대는 메시지 줄과 같은 이름 · 사진 없음.
    @Test func 찌르기_줄도_세_칸을_옮기고_탈퇴한_상대는_메시지_줄과_같은_이름이다() async {
        let service = gfService()
        let loaded = await service.messageHistoryWithPokes(fromRows: [
            MessageHistoryWithPokesRow(id: "k1", isMine: false, peerUserId: gfPeer, peerDisplayName: "소라",
                                       peerAvatarUrl: "https://example.invalid/a.png", createdEpoch: 1_790_000_000, unread: true,
                                       kind: "poke", canSend: false, fromDeleted: true, peerDeleted: true),
            MessageHistoryWithPokesRow(id: "k2", isMine: true, peerUserId: gfOther, peerDisplayName: "바다",
                                       peerAvatarUrl: "https://example.invalid/b.png", createdEpoch: 1_790_000_001, kind: "ultra"),
        ])
        #expect(loaded.pokes.map(\.id) == ["k1", "k2"])
        let deleted = loaded.pokes[0]
        #expect(deleted.canSend == false && deleted.fromDeleted == true && deleted.peerDeleted == true)
        #expect(deleted.peerName == MessageNoticeText.deletedPeerName && deleted.peerAvatarURL == nil)
        #expect(deleted.isUnread == true)
        // 칸 없는 줄(옛 서버 · legacy) — 지금 옮김 그대로.
        let plain = loaded.pokes[1]
        #expect(plain.canSend == nil && plain.fromDeleted == nil && plain.peerDeleted == nil)
        #expect(plain.peerName == "바다" && plain.peerAvatarURL != nil && plain.isUnread == nil)
    }

    /// 골든 2부 맥 몫 1 — 상대의 가장 최근 줄이 **찌르기**면 그 줄의 칸이 읽기만을 정한다(전에는 메시지 줄만 봐서 놓쳤다).
    @Test(.gomokuDefaultsCleanup)
    func 맥_대화는_가장_최근_줄이_찌르기여도_그_줄의_칸으로_읽기만을_정한다() async {
        let (store, _) = makeMessageReadStore("gf-readonly-poke")
        store.openMessagePanel(peer: gfPeer)
        store.messageDraft = "합성 문장"
        let t0 = MessageReadFixture.now
        func message(_ id: String, at offset: TimeInterval, canSend: Bool?) -> MessageHistoryEntry {
            MessageHistoryEntry(id: id, peerUserID: gfPeer, peerName: "소라", peerAvatarURL: nil, body: "합성",
                                createdAt: t0.addingTimeInterval(offset), isMine: false, canSend: canSend)
        }
        func poke(_ id: String, peer: String = gfPeer, at offset: TimeInterval, canSend: Bool?, peerDeleted: Bool? = nil) -> MessagePokeLogEntry {
            MessagePokeLogEntry(id: id, peerUserID: peer, peerName: "소라", createdAt: t0.addingTimeInterval(offset), isMine: false,
                                kind: .poke, isUnread: false, canSend: canSend, peerDeleted: peerDeleted)
        }

        // 메시지 줄은 보낼 수 있음, 그 뒤 찌르기 줄이 false — 읽기만(바로잡기 전엔 nil 이었다).
        store.messageHistory = [message("m1", at: -60, canSend: true)]
        store.messagePokeLog = [poke("k1", at: -10, canSend: false)]
        #expect(store.messageFocusBlock == .readOnly)
        #expect(!store.canSendMessageNow && !store.canSendStickerNow)
        #expect(MessageComposerView(store: store).sendHelp == MessageNoticeText.readOnlyNotice)

        // 찌르기만 있는 대화(24시간 안에 메시지가 없다)도 같다.
        store.messageHistory = []
        #expect(store.messageFocusBlock == .readOnly)

        // 메시지 줄이 더 최근이면 그 줄이 정한다.
        store.messageHistory = [message("m2", at: -5, canSend: true)]
        #expect(store.messageFocusBlock == nil && store.canSendMessageNow)

        // 칸 없는 찌르기(take_pokes 로 바로 넣은 줄)는 판정을 덮지 않는다.
        store.messageHistory = [message("m1", at: -60, canSend: false)]
        store.messagePokeLog = [poke("k2", at: -5, canSend: nil)]
        #expect(store.messageFocusBlock == .readOnly)

        // 탈퇴한 상대를 찌르기 줄로 안다.
        store.messageHistory = [message("m1", at: -60, canSend: true)]
        store.messagePokeLog = [poke("k3", at: -5, canSend: false, peerDeleted: true)]
        #expect(store.messageFocusBlock == .peerDeleted)
        #expect(MessageComposerView(store: store).sendHelp == MessageNoticeText.deletedPeerNotice)

        // 다른 사람의 찌르기 줄은 이 대화를 막지 않는다.
        store.messagePokeLog = [poke("k4", peer: gfOther, at: -5, canSend: false)]
        #expect(store.messageFocusBlock == nil && store.canSendMessageNow)
    }

    /// 읽기만 · 탈퇴한 상대 한 줄은 안드로이드 판 10(`MessagesReachText.notSameGroupLine` · `deletedPeerLine`)과 같은 글.
    /// 골든을 다시 뽑을 때 두 플랫폼이 갈리지 않게 글자 그대로 고정한다.
    @Test func 읽기만_탈퇴_한_줄은_안드로이드_판10_과_같은_글() {
        #expect(MessageNoticeText.readOnlyNotice == "같은 그룹이 아니라서 새 메시지를 보낼 수 없어요 · 지난 대화는 읽을 수 있어요")
        #expect(MessageNoticeText.deletedPeerNotice == "탈퇴한 사용자에게는 보낼 수 없어요 · 지난 대화는 읽을 수 있어요")
        #expect(MessageNoticeText.deletedPeerName == "탈퇴한 사용자")
    }

    // MARK: - D4 신고 응답 status

    @Test func 신고_응답은_status_를_읽고_빈_본문은_지금처럼_접수() {
        let decoder = gfDecoder()
        #expect(ContentReportResponse.lenient(Data(), decoder: decoder).isAccepted, "옛 서버 void(빈 본문)가 실패가 됐다")
        #expect(ContentReportResponse.lenient(Data("null".utf8), decoder: decoder).isAccepted)
        let ok = ContentReportResponse.lenient(Data(#"{"status":"ok","report_id":"r1","blocked":true}"#.utf8), decoder: decoder)
        #expect(ok.isAccepted && ok.reportId == "r1" && ok.blocked == true)
        let limited = ContentReportResponse.lenient(
            Data(#"{"status":"rate_limit","code":"REPORT_RATE_LIMIT","retry_after_seconds":86400}"#.utf8), decoder: decoder)
        #expect(limited.status == .rateLimit && !limited.isAccepted)
        #expect(BlockReportRules.reportRefusalNotice(limited) == "오늘은 더 신고할 수 없어요")
        let invalid = ContentReportResponse.lenient(Data(#"{"status":"invalid"}"#.utf8), decoder: decoder)
        #expect(BlockReportRules.reportRefusalNotice(invalid) == BlockReportText.reportInvalid)
        let long = ContentReportResponse.lenient(Data(#"{"status":"too_long","max_length":200}"#.utf8), decoder: decoder)
        #expect(BlockReportRules.reportRefusalNotice(long) == BlockReportText.reportDetailOverflow(200))
        let unknown = ContentReportResponse.lenient(Data(#"{"status":"invalid_reason"}"#.utf8), decoder: decoder)
        #expect(BlockReportRules.reportRefusalNotice(unknown) == BlockReportRules.notice(for: .rejected, action: .report))
        #expect(BlockReportRules.reportRefusalNotice(ok) == nil)
        // 골든 2부 맥 몫 2 — message_attached 를 읽는다(옛 응답은 nil). 칸 하나의 타입이 어긋나도 status 는 남는다.
        let attached = ContentReportResponse.lenient(
            Data(#"{"status":"ok","report_id":"r2","blocked":false,"message_attached":false}"#.utf8), decoder: decoder)
        #expect(attached.messageAttached == false && attached.reportId == "r2" && attached.blocked == false)
        #expect(ok.messageAttached == nil)
        let odd = ContentReportResponse.lenient(
            Data(#"{"status":"too_long","max_length":200,"blocked":"yes","message_attached":1}"#.utf8), decoder: decoder)
        #expect(odd.status == .tooLong && odd.maxLength == 200 && odd.blocked == nil && odd.messageAttached == nil)
        #expect(!odd.isAccepted, "칸 하나가 어긋났다고 거절이 접수로 접혔다")
    }

    @Test(.gomokuDefaultsCleanup)
    func 맥_신고가_rate_limit_이면_접수_문구_없이_시트에_까닭을_남기고_차단_화면도_걷지_않는다() async throws {
        let (store, host) = makeMessageReadStore("gf-report-limit") { call, _ in
            call.rpc == "report_content"
                ? MessageReadStubProtocol.Reply(body: #"{"status":"rate_limit","code":"REPORT_RATE_LIMIT","retry_after_seconds":86400}"#)
                : nil
        }
        store.openReport(BlockReportTarget(peerID: gfPeer, peerName: "소라"), surface: .message)
        store.selectReportReason(.harassment)
        store.reportDetailDraft = "합성 사유"
        #expect(store.reportAlsoBlock)
        let task = try #require(store.sendReportFromSheet())
        #expect(await task.value == false, "서버가 거절했는데 성공으로 셌다")
        #expect(MessageReadStubProtocol.count(host: host, rpc: "report_content") == 1)
        #expect(store.reportNotice == BlockReportText.reportRateLimited)
        #expect(store.blockReportSheet != nil, "거절됐는데 시트가 닫혔다(쓴 글이 사라진다)")
        #expect(store.blockReportNotice?.text != BlockReportText.reportSentNotice, "거절을 '접수했어요'로 보였다")
        #expect(!store.blockHiddenPeerIDs.contains(gfPeer), "서버가 차단하지 않았는데 화면을 걷었다")
        #expect(store.reportDetailDraft == "합성 사유")
    }

    // MARK: - D5 확성기 그룹 대기

    @Test func 확성기_정보는_그룹_대기_칸을_읽고_옛_서버는_nil() throws {
        let group = try gfDecode(MegaphoneInfoResponse.self, """
        {"status":"ok","enabled":true,"price":30,"cooldown_seconds":600,"cooldown_remaining_seconds":120,
         "global_cooldown_seconds":0,"global_cooldown_remaining_seconds":0,"team_id":"t1","team_cooldown_seconds":300,
         "team_cooldown_remaining_seconds":120,"cooldown_scope":"team","recipients":4,"max_length":80,"ruby_balance":90}
        """)
        #expect(group.teamId == "t1" && group.teamCooldownSeconds == 300 && group.teamCooldownRemainingSeconds == 120)
        #expect(group.cooldownScope == "team" && group.cooldownRemainingSeconds == 120)
        let legacy = try gfDecode(MegaphoneInfoResponse.self, """
        {"status":"ok","enabled":true,"price":30,"cooldown_seconds":600,"cooldown_remaining_seconds":0,"recipients":4}
        """)
        #expect(legacy.teamId == nil && legacy.teamCooldownSeconds == nil && legacy.teamCooldownRemainingSeconds == nil)
        #expect(legacy == MegaphoneInfoResponse(status: "ok", enabled: true, price: 30, cooldownSeconds: 600,
                                                cooldownRemainingSeconds: 0, recipients: 4))
    }

    // MARK: - team_rotate_code invite · work_tick_v2 me 세 칸(디코드)

    @Test func 코드_바꾸기_답의_invite_와_틱_me_세_칸을_읽는다() throws {
        let rotated = try gfDecode(GroupRotateCodeResponse.self, """
        {"status":"ok","invite_code":"NEWCODE1","invite":{"code":"NEWCODE1","link":"https://aing-check.vercel.app/g/NEWCODE1",
         "expires_at":null,"max_uses":5,"uses":0}}
        """)
        #expect(rotated.invite?.code == "NEWCODE1" && rotated.invite?.maxUses == 5)
        #expect(try gfDecode(GroupRotateCodeResponse.self, #"{"status":"ok","invite_code":"X"}"#).invite == nil)

        let now = "2026-11-26T03:00:00Z"
        let tick = try gfDecode(WorkTickV2Response.self, """
        {"v":2,"status":"ok","now":"\(now)","me":{"status":"working","active_session_id":"s1","last_seen_at":"\(now)",
         "open_session":{"id":"s1","started_at":"2026-11-26T02:00:00Z","source":"mac"},"devices":[],
         "today_seconds":5400,"week_seconds":40000,"week_start":"2026-11-23"}}
        """)
        #expect(tick.me?.todaySeconds == 5_400 && tick.me?.weekSeconds == 40_000 && tick.me?.weekStart == "2026-11-23")
        let state = try #require(WorkTickV2Assembler.myWorkState(from: tick))
        #expect(state.todaySeconds == 5_400 && state.weekSeconds == 40_000 && state.weekStart == "2026-11-23")
        #expect(state.isWorking && state.stale == false && state.openSession?.id == "s1")
        #expect(state.serverNow == tick.now)

        let old = try gfDecode(WorkTickV2Response.self, """
        {"v":2,"status":"ok","now":"\(now)","me":{"status":"off_work","active_session_id":null,"last_seen_at":null,
         "open_session":null,"devices":[]}}
        """)
        #expect(old.me?.todaySeconds == nil && old.me?.weekSeconds == nil)
        #expect(WorkTickV2Assembler.myWorkState(from: old) == nil, "칸 없는 옛 답으로 my_work_state 를 지어냈다")
    }
}
