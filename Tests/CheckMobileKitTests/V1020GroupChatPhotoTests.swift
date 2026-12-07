import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.20 · MS-02 · 명세 쓰기 칸 · 계약 §1-11 · §13-7〕 그룹 대화방 사진 — 받은 사진 줄 · 고르기 → 미리 보기 → 올리기 → team_chat_send_photo.
@MainActor
@Suite(.serialized) struct V1020GroupChatPhotoTests {
    static let group = "0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    static let other = "1b2c3d4e-5f6a-4b7c-8d9e-0f1a2b3c4d5e"
    static let sender = "2c3d4e5f-6a7b-4c8d-9e0f-1a2b3c4d5e6f"
    static let file = "3d4e5f6a-7b8c-4d9e-8f0a-2b3c4d5e6f7a"

    private static func decode<T: Decodable>(_ type: T.Type, _ json: String) -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try! decoder.decode(T.self, from: Data(json.utf8))
    }

    @Test("받은 사진 줄: 이 방 · 서버 모양 경로면 그림(크기 · 설명), 다른 방 경로면 자리표 — 설명 빈 글은 nil")
    func mapsPhotoRows() {
        let path = "\(Self.group)/\(Self.sender)/\(Self.file).jpg"
        let mine = Self.decode(GroupChatMessage.self, #"{"message_id":9,"from":{"user_id":"\#(Self.sender)","display_name":"민준"},"body":" 바다 ","photo":{"path":"\#(path)","width":800,"height":600}}"#)
        let row = GroupsServerMapping.message(mine, myUserID: "me", groupID: Self.group)
        guard case .photo(let attachment, let caption) = row.kind else { Issue.record("사진 줄이 아니다"); return }
        #expect(attachment?.path == path && attachment?.width == 800 && caption == "바다")
        let elsewhere = GroupsServerMapping.message(mine, myUserID: "me", groupID: Self.other)
        #expect(elsewhere.kind == .photo(nil, caption: "바다"), "다른 방 경로의 사진을 그렸다")
        let bare = Self.decode(GroupChatMessage.self, #"{"message_id":10,"body":"","photo":{"path":"\#(path)","width":800,"height":600}}"#)
        guard case .photo(_, let none) = GroupsServerMapping.message(bare, myUserID: "me", groupID: Self.group).kind else { return }
        #expect(none == nil)
    }

    @Test("보내기: 올리기(그룹/나/id.jpg · 같은 id) → team_chat_send_photo(경로 · 크기 · 설명 · client id) → 내 사진 줄 · 올린 그림은 캐시에서 · 실패면 한 줄 · 고른 사진은 남는다")
    func sendsPhoto() async throws {
        let harness = PushHarness(label: "v1020-chat-photo")
        defer { harness.tearDown() }
        await harness.launchSignedIn()
        // 1.0.20 부터 앞으로 올 때 서버 문 다시 확인(계약 §7-2)이 돈다 — 그 바퀴가 아래 `apply` 뒤에 끝나 기본 스텁 부트로 덮지 않게 먼저 기다린다.
        await harness.model.session.pendingServerGateCheck?.value
        await harness.model.session.pendingBootstrap?.value
        harness.model.groupsSync?.deactivate()
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        let mine = V1020GroupsSyncTests.teamMine.replacingOccurrences(of: "g-w", with: Self.group)
        harness.rpc.mutate {
            $0["team_mine"] = .json(mine)
            $0["team_chat_unread"] = .json(#"{"status":"ok","items":[]}"#)
            $0["team_chat_send_photo"] = .json(#"{"status":"flood"}"#)
        }
        harness.pathPrefixes.mutate { $0["/storage/v1/object/team-chat-photos/"] = .json(#"{"Key":"x"}"#) }
        sync.apply(Self.decode(AppBootstrap.self, V1020GroupsSyncTests.groupBoot))
        #expect(await baseWaitUntil { groups.chatRow(Self.group) != nil })
        #expect(groups.photoOwner == PushHarness.userID)

        groups.preparePhoto(data: V1019MessagePhotoTests.jpeg(), groupID: Self.group)
        #expect(await baseWaitUntil { groups.photoDraft != nil })
        let draft = try #require(groups.photoDraft)

        #expect(!(await groups.sendPhotoDraft(groupID: Self.group, caption: "  ", now: Date())))
        #expect(groups.toast == GroupsText.photoSendFailed && groups.photoDraft == draft, "실패했는데 고른 사진을 버렸다")

        harness.rpc.mutate { $0["team_chat_send_photo"] = .json(#"{"status":"ok","message_id":77,"created_at":"2026-09-17T05:06:00Z"}"#) }
        #expect(await groups.sendPhotoDraft(groupID: Self.group, caption: " 바다 ", now: Date()))
        let body = try #require(baseRequests(host: harness.host).last { $0.rpcName == "team_chat_send_photo" }?.bodyText)
        let sentBody = try #require(try JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any])
        let path = "\(Self.group)/\(PushHarness.userID)/\(draft.id).jpg"
        #expect(sentBody["p_photo_path"] as? String == path && sentBody["p_client_message_id"] as? String == draft.id, "\(body)")
        #expect(sentBody["p_body"] as? String == "바다" && sentBody["p_team_id"] as? String == Self.group)
        #expect(sentBody["p_width"] as? Int == draft.encoded.pixelWidth && sentBody["p_height"] as? Int == draft.encoded.pixelHeight)
        let sent = try #require(groups.roomMessages[Self.group]?.last)
        #expect(sent.id == 77 && sent.isMine)
        guard case .photo(let attachment, let caption) = sent.kind else { Issue.record("사진 줄이 아니다"); return }
        #expect(attachment?.path == path && caption == "바다")
        #expect(groups.photoImages.image(for: path, owner: PushHarness.userID) != nil, "보낸 내 사진을 캐시에 넣지 않았다(다시 받는다)")
        #expect(groups.photoDraft == nil)
        #expect(baseRequests(host: harness.host).contains { $0.path == "/storage/v1/object/team-chat-photos/\(path)" && $0.method == "POST" },
                "올린 경로가 그룹/나/id.jpg 가 아니다")
    }

    @Test("데모(서버 없음): 고른 사진을 보내면 내 사진 줄이 그 자리에 선다 · 로그아웃 reset 은 그림 캐시 · 고른 사진을 비운다")
    func demoAndReset() async throws {
        let store = GroupsStore(defaults: UserDefaults(suiteName: "v1020-photo-\(UUID().uuidString)")!)
        store.setVisible(true)
        store.photoOwner = MobileDemo.userID
        store.applyChat(rows: [GroupChatRowState(id: Self.group, name: "주말", memberCount: 3, lastLine: nil, lastAt: nil, unread: 0, muted: false)])
        store.preparePhoto(data: V1019MessagePhotoTests.jpeg(), groupID: Self.group)
        #expect(await baseWaitUntil { store.photoDraft != nil })
        #expect(await store.sendPhotoDraft(groupID: Self.group, caption: "", now: Date()))
        #expect(store.roomMessages[Self.group]?.count == 1)
        if case .photo(let attachment, _) = store.roomMessages[Self.group]?.first?.kind {
            #expect(attachment.map { store.photoImages.image(for: $0.path, owner: MobileDemo.userID) != nil } == true, "데모에서 보낸 사진이 안 그려진다")
        } else { Issue.record("사진 줄이 아니다") }
        store.preparePhoto(data: Data(), groupID: Self.group)
        #expect(await baseWaitUntil { store.toast == MessagePhotoText.unreadableNotice }, "못 읽는 사진인데 말이 없다")
        store.reset()
        #expect(store.photoDraft == nil && store.photoImages.states.isEmpty)
    }
}
