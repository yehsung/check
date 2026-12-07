import AppKit
import ImageIO
import SwiftUI
import Testing
import UniformTypeIdentifiers
@testable import check
@testable import CheckCore

// 그룹 대화방 사진 — 맥 스토어 · 화면(결정 MS-02 '사진은 누구나' · 계약 판 1 §1-11 · §3-6 · §13-7).
//  · 문: 켜는 날 전(legacy · 부트 없음 · groups_ui 거짓 · team_chat 거짓)에는 [사진] · 붙여넣기 · 보내기 · 그림 받기 모두 요청 0건.
//  · 보내기: 올리기(team-chat-photos/<그룹>/<나>/<uuid>.jpg) → team_chat_send_photo(같은 uuid = p_client_message_id · 설명 = 작성 칸 글).
//    답을 못 받으면 같은 이름 · 같은 키로 한 번 더 · 409 는 성공 · 403 은 RPC 로 사유를 가른다 · invalid_photo 는 새 이름 · 버킷/함수 없음은 사진만 닫는다.
//  · 보기: 이 방 경로만 그린다 · 1:1 과 같은 그림 캐시 · 크게 보기 덮개.
// 렌더(CHECK_GROUP_RENDER_DIR 가 있으면 ui3-chat-photo*.png — 창은 안 띄운다): 받은 사진 · 보낸 사진 + 설명 · 볼 수 없는 사진 ·
// 미리 보기 · 크게 보기 · 사진 문 닫힘 문구 · 팝오버 700pt 안.

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture
private typealias Reply = GroupStoreStubProtocol.Reply

enum GroupChatPhotoFixture {
    static let receivedID = "2a000000-0000-4000-8000-0000000000a1"
    static let mineID = "2a000000-0000-4000-8000-0000000000a2"
    static var received: String { "\(F.teamA)/\(F.haneul)/\(receivedID).jpg" }
    static var mine: String { "\(F.teamA)/\(F.me)/\(mineID).jpg" }
    /// 다른 방 경로(이 방 글이 가리키면 그리지 않는다).
    static var otherRoom: String { "\(F.teamB)/\(F.haneul)/\(receivedID).jpg" }

    static func message(_ id: Int, from: String, name: String, body: String?, path: String, width: Int = 1_600, height: Int = 1_200,
                        at: String = "2026-11-26T03:00:00+00:00", hidden: Bool = false) -> String {
        let bodyJSON = body.map { "\"\($0)\"" } ?? "null"
        let photo = hidden ? "null" : #"{"path":"\#(path)","width":\#(width),"height":\#(height)}"#
        return #"{"message_id":\#(id),"from":\#(G2.person(from, name)),"from_deleted":false,"body":\#(hidden ? "null" : bodyJSON),"photo":\#(photo),"created_at":"\#(at)","hidden":\#(hidden)}"#
    }

    static let roomItems: [String] = [
        G2.message(201, from: F.minji, name: "민지", body: "회의실 자리 남았어요?", at: "2026-11-26T03:00:00+00:00"),
        message(202, from: F.haneul, name: "하늘", body: "지금 회의실이에요", path: received, at: "2026-11-26T03:01:00+00:00"),
        message(203, from: F.me, name: "예성", body: "저는 여기 있어요", path: mine, width: 1_200, height: 1_600,
                at: "2026-11-26T03:02:00+00:00"),
        message(204, from: F.junho, name: "준호", body: nil, path: "a/b/c.jpg", at: "2026-11-26T03:03:00+00:00"),
        message(205, from: F.minji, name: "민지", body: "좋아요 👍", path: otherRoom, at: "2026-11-26T03:04:00+00:00"),
    ]

    /// 하늘 그라데이션 + 해 + 땅(코드로 그린 사진).
    static func image(width: Int, height: Int, warm: Bool = false) -> CGImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let bands = 24
        for band in 0..<bands {
            let t = CGFloat(band) / CGFloat(bands - 1)
            let color = warm
                ? CGColor(red: 0.95, green: 0.55 + 0.3 * t, blue: 0.35 + 0.2 * t, alpha: 1)
                : CGColor(red: 0.35 + 0.4 * t, green: 0.55 + 0.25 * t, blue: 0.95, alpha: 1)
            context.setFillColor(color)
            let bandHeight = CGFloat(height) / CGFloat(bands)
            context.fill(CGRect(x: 0, y: CGFloat(band) * bandHeight, width: CGFloat(width), height: bandHeight + 1))
        }
        context.setFillColor(CGColor(red: 0.25, green: 0.6, blue: 0.3, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height) * 0.3))
        context.setFillColor(CGColor(red: 1, green: 0.85, blue: 0.3, alpha: 1))
        let r = CGFloat(min(width, height)) * 0.12
        context.fillEllipse(in: CGRect(x: CGFloat(width) * 0.7 - r, y: CGFloat(height) * 0.7 - r, width: r * 2, height: r * 2))
        return context.makeImage()!
    }

    static func png(_ image: CGImage) -> Data {
        let output = NSMutableData()
        let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        return output as Data
    }

    static func draft(teamID: String = F.teamA, width: Int = 1_200, height: Int = 900) throws -> GroupChatPhotoDraft {
        let (encoded, box) = try #require(MessagePhotoEncoder.encode(data: png(image(width: width, height: height))))
        return GroupChatPhotoDraft(id: MessagePhotoPath.newID(), teamID: teamID, encoded: encoded, preview: box)
    }

    static func uploadPath(_ id: String) -> String { "/storage/v1/object/team-chat-photos/\(F.teamA)/\(F.me)/\(id).jpg" }

    static let uploaded = GroupStoreStubProtocol.Reply(body: #"{"Key":"team-chat-photos/ok"}"#)
    static func sent(_ id: Int) -> GroupStoreStubProtocol.Reply { GroupStoreStubProtocol.Reply(body: #"{"status":"ok","message_id":\#(id),"created_at":"2026-11-26T03:10:00+00:00"}"#) }
}

private typealias P = GroupChatPhotoFixture

/// 대화방이 열린 그룹 스토어(아잉 스터디 · 나는 그룹원). 사진 재시도의 잠은 0.
@MainActor
func groupChatPhotoStore(_ host: String, bootstrap: AppBootstrap? = GroupScreens2Fixture.boot(), function: String = #function,
                         handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: bootstrap, function: function, handler: handler)
    if bootstrap?.mode == .group {
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member", count: 5)]))
    } else {
        store.currentTeamID = F.teamA
    }
    store.isGroupPanelVisible = true
    store.groupState.panelPage = .chat
    store.groupChat.teamID = F.teamA
    store.groupChat.loaded = true
    store.messageSendRetrySleep = { _ in }
    return store
}

private final class GCPCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func bump() { lock.lock(); value += 1; lock.unlock() }
    var count: Int { lock.lock(); defer { lock.unlock() }; return value }
}

@MainActor
private func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<400 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
}

private func storageCalls(_ host: String) -> [GroupStoreStubProtocol.Call] {
    GroupStoreStubProtocol.calls(host: host).filter { $0.path.hasPrefix("/storage/v1/") }
}

@Suite(.serialized)
@MainActor
struct GroupChatPhotoTests {
    // MARK: - 문(켜는 날 전)

    @Test("문이 닫혀 있으면(legacy · 부트 없음 · groups_ui 거짓 · team_chat 거짓) [사진] · 붙여넣기 · 보내기 · 그림 받기가 요청 0건")
    func closedDoorsSendNothing() async throws {
        for (label, bootstrap) in [("none", nil), ("legacy", G2.boot(mode: "legacy", groupsUI: false, teamChat: false)),
                                   ("ui-off", G2.boot(groupsUI: false)), ("chat-off", G2.boot(teamChat: false))] as [(String, AppBootstrap?)] {
            let host = "gcp-gate-\(label)"
            let store = groupChatPhotoStore(host, bootstrap: bootstrap)
            defer { groupScreenStopLoops(store) }
            let loads = GCPCounter()
            store.messagePhotoDataLoader = { _ in loads.bump(); return Data() }
            #expect(!store.showsGroupChatPhotoButton && !store.canSendGroupChatPhotoNow, "\(label)")
            let pasteboard = NSPasteboard(name: NSPasteboard.Name("gcp-gate-\(UUID().uuidString)"))
            defer { pasteboard.releaseGlobally() }
            pasteboard.clearContents()
            pasteboard.setData(P.png(P.image(width: 40, height: 30)), forType: .png)
            #expect(!store.pasteGroupChatPhoto(from: pasteboard), "\(label): 문이 닫혔는데 그림 붙여넣기를 사진으로 받았다")
            store.groupChat.photoDraft = try P.draft()
            #expect(await store.sendGroupChatPhotoDraft() == false, "\(label)")
            store.requestGroupChatPhotoImage(P.received)
            await Task.yield()
            #expect(loads.count == 0, "\(label): 문이 닫혔는데 사진을 받으러 갔다")
            #expect(GroupStoreStubProtocol.calls(host: host).isEmpty,
                    "\(label): 요청을 냈다: \(GroupStoreStubProtocol.calls(host: host).map { "\($0.method) \($0.path)" })")
        }
    }

    // MARK: - 보내기

    @Test("보내기 — 붙여넣기로 고른 사진을 올리고(소문자 경로) 같은 uuid 로 team_chat_send_photo · 설명은 작성 칸 글 · 내 사진은 그 자리에서 그린다")
    func pasteThenSend() async throws {
        let host = "gcp-send"
        let store = groupChatPhotoStore(host) { call, _ in
            if call.path.hasPrefix("/storage/v1/object/team-chat-photos/") { return P.uploaded }
            switch call.rpc {
            case "team_chat_send_photo": return P.sent(207)
            case "team_chat_page": return Reply(body: G2.page([P.message(207, from: F.me, name: "예성", body: "회의실 사진이에요",
                                                                          path: P.mine)]))
            case "team_chat_mark_read": return Reply(body: #"{"status":"ok"}"#)
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        #expect(store.showsGroupChatPhotoButton && store.canSendGroupChatPhotoNow)

        // 글이 함께 실린 판은 글이다(1:1 과 같은 판정) — 사진이 되지 않는다.
        let textBoard = NSPasteboard(name: NSPasteboard.Name("gcp-text-\(UUID().uuidString)"))
        defer { textBoard.releaseGlobally() }
        textBoard.clearContents()
        textBoard.setString("표 한 칸", forType: .string)
        textBoard.setData(P.png(P.image(width: 40, height: 30)), forType: .png)
        #expect(!store.pasteGroupChatPhoto(from: textBoard))

        let pasteboard = NSPasteboard(name: NSPasteboard.Name("gcp-image-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setData(P.png(P.image(width: 1_200, height: 900)), forType: .png)
        #expect(store.pasteGroupChatPhoto(from: pasteboard))
        await waitUntil { store.groupChat.photoDraft != nil }
        let draft = try #require(store.selectedGroupChatPhotoDraft)
        #expect(store.groupChatPhotoOverlayShown && !store.groupChat.photoPreparing)
        #expect(draft.id == draft.id.lowercased() && draft.encoded.pixelWidth == 1_200 && draft.encoded.pixelHeight == 900)

        store.groupChat.draft = "  회의실 사진이에요  "
        #expect(await store.sendGroupChatPhotoDraft())

        let calls = GroupStoreStubProtocol.calls(host: host)
        let upload = try #require(storageCalls(host).first)
        #expect(storageCalls(host).count == 1)
        #expect(upload.method == "POST" && upload.path == P.uploadPath(draft.id))
        let rpc = try #require(calls.first { $0.rpc == "team_chat_send_photo" })
        #expect(rpc.json["p_team_id"] as? String == F.teamA)
        #expect(rpc.json["p_photo_path"] as? String == "\(F.teamA)/\(F.me)/\(draft.id).jpg")
        #expect(rpc.json["p_client_message_id"] as? String == draft.id, "파일 이름과 글 id 가 갈렸다")
        #expect(rpc.json["p_width"] as? Int == 1_200 && rpc.json["p_height"] as? Int == 900)
        #expect(rpc.json["p_body"] as? String == "회의실 사진이에요", "설명이 작성 칸 글이 아니다")
        let order = calls.map(\.path)
        #expect((order.firstIndex(of: upload.path) ?? .max) < (order.firstIndex(of: rpc.path) ?? -1), "올리기 전에 RPC 를 불렀다")

        #expect(store.groupChat.photoDraft == nil && store.groupChat.draft.isEmpty && store.groupChat.notice == nil)
        #expect(store.groupChat.sentMessageIDs.contains(207))
        let path = "\(F.teamA)/\(F.me)/\(draft.id).jpg"
        #expect(store.messagePhotoImage(for: path) != nil, "보낸 사진을 그 자리에서 못 그린다")
        #expect(!calls.contains { $0.path.contains("/object/sign/") }, "내 사진을 다시 받으러 갔다")
        #expect(store.groupChat.messages.map(\.messageId) == [207])
        #expect(store.groupChatPhoto(for: store.groupChat.messages[0])?.path == P.mine)
    }

    @Test("보내기 — 설명이 없으면 p_body 를 싣지 않고 작성 칸에 나중에 친 글을 지우지 않는다")
    func sendWithoutCaption() async throws {
        let host = "gcp-bare"
        let store = groupChatPhotoStore(host) { call, _ in
            if call.path.hasPrefix("/storage/v1/object/team-chat-photos/") { return P.uploaded }
            switch call.rpc {
            case "team_chat_send_photo": return P.sent(208)
            case "team_chat_page": return Reply(body: G2.page([]))
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        store.groupChat.photoDraft = try P.draft()
        #expect(await store.sendGroupChatPhotoDraft())
        let rpc = try #require(GroupStoreStubProtocol.calls(host: host).first { $0.rpc == "team_chat_send_photo" })
        #expect(rpc.json["p_body"] == nil && rpc.json.count == 5, "설명 없는 사진에 키가 더 실렸다: \(rpc.json.keys.sorted())")
    }

    @Test("답을 못 받으면 같은 이름 · 같은 키로 한 번 더 — 다시 올리기의 409 는 우리 파일(성공)")
    func ambiguousFailuresRetrySameName() async throws {
        let host = "gcp-retry"
        let store = groupChatPhotoStore(host) { call, index in
            if call.path.hasPrefix("/storage/v1/object/team-chat-photos/") {
                return index == 0
                    ? Reply(status: 503, body: #"{"message":"upstream"}"#)
                    : Reply(status: 400, body: #"{"statusCode":"409","error":"Duplicate","message":"The resource already exists"}"#)
            }
            switch call.rpc {
            case "team_chat_send_photo": return index == 0 ? Reply(status: 504, body: #"{"message":"timeout"}"#) : P.sent(209)
            case "team_chat_page": return Reply(body: G2.page([]))
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        let draft = try P.draft()
        store.groupChat.photoDraft = draft
        #expect(await store.sendGroupChatPhotoDraft())
        let uploads = storageCalls(host)
        #expect(uploads.count == 2 && Set(uploads.map(\.path)) == [P.uploadPath(draft.id)], "재시도가 다른 이름으로 올렸다 — 고아 파일")
        let rpcs = GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "team_chat_send_photo" }
        #expect(rpcs.count == 2)
        #expect(Set(rpcs.compactMap { $0.json["p_client_message_id"] as? String }) == [draft.id], "재시도가 다른 키를 썼다 — 두 글이 된다")
        #expect(store.groupChat.notice == nil && store.groupChat.photoDraft == nil)
    }

    @Test("거절 갈래 — 올리기 403 은 RPC 로 사유를 가르고 · invalid_photo 는 새 이름으로 다시 · 버킷 · 함수가 없으면 사진만 닫는다")
    func refusals() async throws {
        // ① 올리기 403 → 같은 경로로 RPC 한 번 → 서버 사유(조용한 시간).
        do {
            let host = "gcp-refused"
            let store = groupChatPhotoStore(host) { call, _ in
                if call.path.hasPrefix("/storage/v1/object/team-chat-photos/") {
                    return Reply(status: 403, body: #"{"statusCode":"403","error":"Unauthorized","message":"new row violates row-level security policy"}"#)
                }
                return call.rpc == "team_chat_send_photo" ? Reply(body: #"{"status":"blackout"}"#) : nil
            }
            defer { groupScreenStopLoops(store) }
            let draft = try P.draft()
            store.groupChat.photoDraft = draft
            #expect(await store.sendGroupChatPhotoDraft() == false)
            #expect(GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "team_chat_send_photo" }.count == 1, "사유를 가르지 않았다")
            #expect(store.groupChat.notice == "지금은 조용한 시간이라 보낼 수 없어요")
            #expect(store.groupChat.photoDraft?.id == draft.id && store.groupChat.photoDraft?.uploaded == false, "고른 사진을 잃었다")
            #expect(store.showsGroupChatPhotoButton)
        }
        // ①-2 올리기 403 → RPC 가 invalid_photo(파일 없음 — 대개 한 시간 올리기 한도) — '다시 보내 주세요'가 아니라 '잠시 뒤에' ·
        //      이름은 그대로(검토 chat#6). 한도가 풀린 뒤 다시 [보내기]면 같은 이름으로 올린다.
        do {
            let host = "gcp-refused-limit"
            let store = groupChatPhotoStore(host) { call, index in
                if call.path.hasPrefix("/storage/v1/object/team-chat-photos/") {
                    return index == 0
                        ? Reply(status: 403, body: #"{"statusCode":"403","error":"Unauthorized","message":"new row violates row-level security policy"}"#)
                        : P.uploaded
                }
                switch call.rpc {
                case "team_chat_send_photo": return index == 0 ? Reply(body: #"{"status":"invalid_photo"}"#) : P.sent(211)
                case "team_chat_page": return Reply(body: G2.page([]))
                default: return nil
                }
            }
            defer { groupScreenStopLoops(store) }
            let draft = try P.draft()
            store.groupChat.photoDraft = draft
            #expect(await store.sendGroupChatPhotoDraft() == false)
            #expect(store.groupChat.notice == GroupChatCopy.photoUploadRefused, "한도 거절에 '다시 보내 주세요'를 띄웠다")
            #expect(store.groupChat.notice != MessagePhotoText.invalidPhotoNotice)
            #expect(store.groupChat.photoDraft?.id == draft.id && store.groupChat.photoDraft?.uploaded == false, "고른 사진 · 이름을 잃었다")
            #expect(await store.sendGroupChatPhotoDraft())
            #expect(storageCalls(host).map(\.path) == [P.uploadPath(draft.id), P.uploadPath(draft.id)])
        }
        // ② invalid_photo → 같은 사진 · 새 이름. 다시 [보내기]면 새 이름으로 올린다.
        do {
            let host = "gcp-invalid"
            let store = groupChatPhotoStore(host) { call, index in
                if call.path.hasPrefix("/storage/v1/object/team-chat-photos/") { return P.uploaded }
                switch call.rpc {
                case "team_chat_send_photo": return index == 0 ? Reply(body: #"{"status":"invalid_photo"}"#) : P.sent(210)
                case "team_chat_page": return Reply(body: G2.page([]))
                default: return nil
                }
            }
            defer { groupScreenStopLoops(store) }
            let draft = try P.draft()
            store.groupChat.photoDraft = draft
            #expect(await store.sendGroupChatPhotoDraft() == false)
            #expect(store.groupChat.notice == MessagePhotoText.invalidPhotoNotice)
            let renewed = try #require(store.groupChat.photoDraft)
            #expect(renewed.id != draft.id && renewed.encoded == draft.encoded && !renewed.uploaded)
            #expect(await store.sendGroupChatPhotoDraft())
            #expect(storageCalls(host).map(\.path) == [P.uploadPath(draft.id), P.uploadPath(renewed.id)])
        }
        // ③ 버킷이 없다(G1 전) — RPC 0 · 사진 단추를 이 실행 동안 숨긴다 · 글 대화방은 그대로.
        do {
            let host = "gcp-bucket"
            let store = groupChatPhotoStore(host) { call, _ in
                call.path.hasPrefix("/storage/v1/")
                    ? Reply(status: 400, body: #"{"statusCode":"404","error":"Bucket not found","message":"Bucket not found"}"#) : nil
            }
            defer { groupScreenStopLoops(store) }
            store.groupChat.draft = "글은 남는다"
            store.groupChat.photoDraft = try P.draft()
            #expect(await store.sendGroupChatPhotoDraft() == false)
            #expect(!GroupStoreStubProtocol.calls(host: host).contains { $0.rpc == "team_chat_send_photo" })
            #expect(store.groupChat.photoSendClosed && !store.showsGroupChatPhotoButton && store.groupChat.photoDraft == nil)
            #expect(store.groupChat.notice == GroupChatCopy.photoClosed && store.groupChat.draft == "글은 남는다")
            #expect(store.showsGroupChat, "사진이 없다고 대화방까지 닫았다")
        }
        // ④ 함수가 없다(404 PGRST202 — 스크립트하지 않은 RPC 의 기본) — 같은 닫힘.
        do {
            let host = "gcp-nofunc"
            let store = groupChatPhotoStore(host) { call, _ in
                call.path.hasPrefix("/storage/v1/object/team-chat-photos/") ? P.uploaded : nil
            }
            defer { groupScreenStopLoops(store) }
            store.groupChat.photoDraft = try P.draft()
            #expect(await store.sendGroupChatPhotoDraft() == false)
            #expect(store.groupChat.photoSendClosed && store.groupChat.notice == GroupChatCopy.photoClosed && store.showsGroupChat)
        }
    }

    // MARK: - 보기

    @Test("보기 — 이 방 경로만 그린다(다른 방 · 모양이 다른 경로 · 가린 글은 자리표) · 그림은 1:1 과 같은 캐시로 한 번 받는다 · 누르면 크게 보기")
    func receivedPhotos() async throws {
        let host = "gcp-view"
        let store = groupChatPhotoStore(host)
        defer { groupScreenStopLoops(store) }
        let loads = GCPCounter()
        store.messagePhotoDataLoader = { _ in
            loads.bump()
            return P.png(P.image(width: 400, height: 300))
        }
        store.groupChat.messages = F.decode(GroupChatPage.self, G2.page(P.roomItems)).items!.sorted { $0.messageId < $1.messageId }
        let byID = Dictionary(uniqueKeysWithValues: store.groupChat.messages.map { ($0.messageId, $0) })
        #expect(store.groupChatPhoto(for: byID[201]!) == nil)
        #expect(store.groupChatPhoto(for: byID[202]!)?.path == P.received)
        #expect(store.groupChatPhoto(for: byID[203]!)?.path == P.mine)
        #expect(store.groupChatPhoto(for: byID[204]!) == nil, "모양이 다른 경로를 그렸다")
        #expect(store.groupChatPhoto(for: byID[205]!) == nil, "다른 방 경로를 그렸다")

        store.requestGroupChatPhotoImage(P.received)
        store.requestGroupChatPhotoImage(P.received)
        store.requestGroupChatPhotoImage("a/b/c.jpg")
        await waitUntil { store.messagePhotoImage(for: P.received) != nil }
        #expect(loads.count == 1, "같은 사진을 두 번 받았다: \(loads.count)")
        #expect(store.messagePhotoImage(for: P.received) != nil)

        let photo = try #require(store.groupChatPhoto(for: byID[202]!))
        store.openGroupChatPhotoViewer(byID[202]!, photo: photo)
        let viewer = try #require(store.selectedGroupChatPhotoViewer)
        #expect(viewer.photo == photo && viewer.messageID == "202" && viewer.peerID == F.teamA && !viewer.isMine)
        #expect(store.groupChatPhotoOverlayShown)
        store.closeGroupChatPhotoViewer()
        #expect(!store.groupChatPhotoOverlayShown)

        // 방을 닫으면 고른 사진 · 크게 보기가 함께 내려간다.
        store.groupChat.photoDraft = try P.draft()
        store.openGroupChatPhotoViewer(byID[202]!, photo: photo)
        store.groupChat.closeRoom()
        #expect(store.groupChat.photoDraft == nil && store.groupChat.photoViewer == nil)
    }
}

// MARK: - 렌더

private enum GCPRenderError: Error { case failed }

@MainActor
@discardableResult
private func shot(_ name: String, _ view: some View) throws -> NSBitmapImageRep {
    guard let bitmap = CheckRenderSettle.bitmap(view.fixedSize(), scale: 2) else { throw GCPRenderError.failed }
    if let dir = ProcessInfo.processInfo.environment["CHECK_GROUP_RENDER_DIR"] {
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw GCPRenderError.failed }
        try png.write(to: url.appendingPathComponent("ui3-\(name).png"))
    }
    return bitmap
}

@MainActor
private func panel(_ store: WorkTimerStore) -> some View {
    GroupPanel(store: store, showsFullContentForPreview: true, onBack: {})
        .environment(\.groupPlainFieldPreview, true)
        .frame(width: CheckMenuView.contentColumnWidth)
        .padding(12)
        .background(CheckTheme.background)
        .foregroundStyle(CheckTheme.primaryText)
        .appUserAvatarCharacters(from: store)
}

@Suite(.serialized)
@MainActor
struct GroupChatPhotoRenderTests {
    @Test("사진 줄의 시각은 마지막 조각(설명 말풍선 · 없으면 사진) 옆 — 사진 폭 기둥 옆에 따로 서지 않는다(검토 chat#7)")
    func photoRowTimeHugsLastPiece() throws {
        let messages = try #require(F.decode(GroupChatPage.self, G2.page(P.roomItems)).items)
        let mine = try #require(messages.first { $0.messageId == 203 })   // 세로 사진 + 짧은 설명 '저는 여기 있어요'
        let photo = try #require(mine.photo?.attachment)
        let photoWidth = MessagePhotoLayout.bubbleSize(for: photo, isMine: true).width
        func width(_ message: GroupChatMessage) throws -> CGFloat {
            let row = GroupChatMessageRow(message: message, isMine: true, senderName: "예성", photo: photo, rendersPlainText: true)
            let bitmap = try #require(CheckRenderSettle.bitmap(row.fixedSize(), scale: 2))
            return CGFloat(bitmap.pixelsWide) / 2
        }
        // 줄 = 여백(46) + 간격(5) + 사진 폭. 시각이 사진 기둥 옆에 따로 서면 시각 폭 + 간격만큼 넓어진다.
        let captioned = try width(mine)
        #expect(abs(captioned - (46 + 5 + photoWidth)) < 1, "짧은 설명인데 시각이 사진 옆에 따로 섰다: \(captioned)")
        // 설명이 없는 사진도 시각은 사진 바로 옆(그때는 줄이 시각만큼 넓다 — 예전과 같은 자리).
        var bare = mine
        bare.body = nil
        let timeWidth = try width(bare) - (46 + 5 + photoWidth)
        #expect(timeWidth > 10 && timeWidth < 60, "설명 없는 사진 옆에 시각이 없다: \(timeWidth)")
    }

    @Test("렌더 — 대화방 사진(받은 사진 · 보낸 사진 + 설명 · 볼 수 없는 사진) · 미리 보기 · 크게 보기 · 사진 문 닫힘 — 팝오버 700pt 안")
    func renderChatPhotos() throws {
        let store = groupChatPhotoStore("gcp-render")
        defer { groupScreenStopLoops(store) }
        store.groupChat.messages = F.decode(GroupChatPage.self, G2.page(P.roomItems)).items!.sorted { $0.messageId < $1.messageId }
        store.messagePhotoImages.insert(MessagePhotoImageBox(P.image(width: 800, height: 600)), data: nil, path: P.received, owner: F.me)
        store.messagePhotoImages.insert(MessagePhotoImageBox(P.image(width: 600, height: 800, warm: true)), data: nil, path: P.mine,
                                        owner: F.me)
        try shot("chat-photo", panel(store))
        let popover = try shot("chat-photo-popover",
                               CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true))
        #expect(CGFloat(popover.pixelsHigh) / 2 <= 700)

        // 미리 보기 — 작성 칸 글이 설명으로 같이 간다는 한 줄.
        store.groupChat.draft = "오늘 회의실이에요"
        store.groupChat.photoDraft = try P.draft(width: 1_600, height: 1_200)
        let preview = try shot("chat-photo-preview",
                               CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true))
        #expect(CGFloat(preview.pixelsHigh) / 2 <= 700)
        #expect(store.groupChatPhotoOverlayShown)

        // 크게 보기.
        store.groupChat.photoDraft = nil
        store.groupChat.draft = ""
        let message = try #require(store.groupChat.messages.first { $0.messageId == 202 })
        store.openGroupChatPhotoViewer(message, photo: try #require(store.groupChatPhoto(for: message)))
        try shot("chat-photo-viewer", CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true))

        // 올리기 한도 거절 — 작성기 아래 한 줄이 잘리지 않는다(글자 수 칸과 함께).
        store.closeGroupChatPhotoViewer()
        store.groupChat.notice = GroupChatCopy.photoUploadRefused
        try shot("chat-photo-refused", panel(store))

        // 사진 문 닫힘(버킷 · 함수 없음) — [사진] 단추가 없고 쉬운 한 줄.
        store.closeGroupChatPhotoViewer()
        store.groupChat.photoSendClosed = true
        store.groupChat.notice = GroupChatCopy.photoClosed
        #expect(!store.showsGroupChatPhotoButton)
        try shot("chat-photo-closed", panel(store))
    }
}
