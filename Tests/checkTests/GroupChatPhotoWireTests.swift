import Foundation
import Testing
@testable import check
@testable import CheckCore

// 그룹 대화방 사진 — 공용 층(CheckCore `Group/GroupChatPhotoWire.swift`). 결정 MS-02 · 계약 판 1 §1-11 · §3-6 · §13-7.
//  · 경로: `<team_id>/<uid>/<uuid>.jpg` 소문자 · 서버 정규식(`team_chat_photo_path_pattern`)과 같은 판정.
//  · 올리기: `POST /storage/v1/object/team-chat-photos/<path>` · image/jpeg · x-upsert 없음 · 올린 경로를 돌려준다.
//  · 보내기: `team_chat_send_photo` 다섯 키(+ 설명이 있을 때만 p_body) — 이름 붙은 인자(§13-7 서명 고침).
//  · 보기: 같은 버킷 서명 주소(서명 POST → GET 두 왕복, 1:1 사진 보기와 같은 길) · 모양이 다른 경로는 요청 0.

private enum GPW {
    static let team = "a0000000-0000-0000-0000-00000000000a"
    static let me = "00000000-0000-0000-0000-0000000000aa"
    static let photoID = "1b2c3d4e-0000-4000-8000-00000000c0de"
    static var path: String { "\(team)/\(me)/\(photoID).jpg" }

    static func service(_ host: String) -> SupabaseWorkService {
        SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                            session: MessageReadStubProtocol.session())
    }

    static func host(_ label: String) -> String { "gpw-\(label)-\(UUID().uuidString.prefix(8))".lowercased() }
}

@Suite(.serialized)
struct GroupChatPhotoWireTests {
    @Test("경로 — 소문자 세 조각 · 서버 정규식과 같은 판정 · 다른 방 경로는 그 방 것이 아니다")
    func pathShape() {
        let made = GroupChatPhotoPath.uploadPath(teamID: GPW.team.uppercased(), userID: GPW.me.uppercased(), id: GPW.photoID.uppercased())
        #expect(made == GPW.path, "대문자 uuid 를 그대로 실었다 — 서버 정책이 폴더를 글자 그대로 견준다")
        #expect(GroupChatPhotoPath.isServerShaped(made))
        for ext in ["jpg", "png", "heic", "webp"] {
            #expect(GroupChatPhotoPath.isServerShaped("\(GPW.team)/\(GPW.me)/\(GPW.photoID).\(ext)"), "\(ext)")
        }
        let bad = [
            "\(GPW.me)/\(GPW.photoID).jpg",                         // 1:1 모양(폴더 하나)
            "\(GPW.team)/\(GPW.me)/\(GPW.photoID).gif",              // 서버가 안 받는 확장자
            "\(GPW.team.uppercased())/\(GPW.me)/\(GPW.photoID).jpg", // 대문자
            "\(GPW.team)/../\(GPW.photoID).jpg",
            "\(GPW.team)/\(GPW.me)/\(GPW.photoID).jpg/x",
            "a/b/c.jpg",
            "",
        ]
        for path in bad { #expect(!GroupChatPhotoPath.isServerShaped(path), "\(path)") }
        // 1:1 판정은 대화방 경로를 받지 않는다(두 버킷의 경로가 섞이지 않는다).
        #expect(!MessagePhotoPath.isServerShaped(GPW.path))
        #expect(GroupChatPhotoPath.belongs(GPW.path, toTeam: GPW.team))
        #expect(!GroupChatPhotoPath.belongs(GPW.path, toTeam: "b0000000-0000-0000-0000-00000000000b"))
    }

    @Test("사진 칸 → 사진 한 장 — 모양 · 크기 범위(1~20000)를 지날 때만, 크기 규칙은 1:1 과 같다")
    func photoAttachment() {
        let ok = GroupChatPhoto(path: GPW.path, width: 1_600, height: 1_200).attachment
        #expect(ok?.path == GPW.path && ok?.width == 1_600 && ok?.height == 1_200)
        #expect(GroupChatPhoto(path: "a/b/c.jpg", width: 800, height: 600).attachment == nil)
        #expect(GroupChatPhoto(path: GPW.path, width: 0, height: 600).attachment == nil)
        #expect(GroupChatPhoto(path: GPW.path, width: 800, height: 20_001).attachment == nil)
        #expect(GroupChatPhoto(path: nil, width: 800, height: 600).attachment == nil)
        let photo = try! #require(ok)
        #expect(MessagePhotoLayout.bubbleSize(for: photo, isMine: true) == CGSize(width: 200, height: 150))
        #expect(MessagePhotoLayout.bubbleSize(for: photo, isMine: false).width <= MessagePhotoLayout.receivedMaxWidth)
    }

    @Test("올리기 — team-chat-photos/<그룹>/<나>/<id>.jpg 에 image/jpeg · x-upsert 없음 · 올린 경로를 돌려준다 · 5MB 넘으면 요청 0")
    func upload() async throws {
        let host = GPW.host("upload")
        MessageReadStubProtocol.register(host: host) { call, _ in
            call.path.hasPrefix("/storage/v1/object/team-chat-photos/")
                ? MessageReadStubProtocol.Reply(body: #"{"Key":"team-chat-photos/x"}"#) : nil
        }
        let service = GPW.service(host)
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10])
        let path = try await service.uploadGroupChatPhoto(accessToken: "access-token", teamID: GPW.team, userID: GPW.me,
                                                          jpeg: jpeg, id: GPW.photoID)
        #expect(path == GPW.path)
        let calls = MessageReadStubProtocol.calls(host: host)
        #expect(calls.count == 1)
        let call = try #require(calls.first)
        #expect(call.method == "POST")
        #expect(call.path == "/storage/v1/object/team-chat-photos/\(GPW.path)")
        #expect(call.headers["Content-Type"] == "image/jpeg")
        #expect(call.headers["x-upsert"] == nil, "덮어쓰기를 열었다 — 경로를 아는 누군가가 남의 사진을 갈아 끼운다")
        #expect(call.headers["Authorization"] == "Bearer access-token")
        #expect(call.byteCount == jpeg.count)

        // 기본 id 는 새 소문자 uuid(재시도는 호출부가 같은 id 를 넘긴다).
        let fresh = try await service.uploadGroupChatPhoto(accessToken: "access-token", teamID: GPW.team, userID: GPW.me, jpeg: jpeg)
        #expect(GroupChatPhotoPath.isServerShaped(fresh) && fresh != GPW.path)

        let tooBig = Data(count: GroupChatPhotoPath.maxBytes + 1)
        await #expect(throws: PrivateStorageError.tooLarge) {
            try await service.uploadGroupChatPhoto(accessToken: "access-token", teamID: GPW.team, userID: GPW.me, jpeg: tooBig)
        }
        await #expect(throws: PrivateStorageError.invalidPath) {
            try await service.uploadGroupChatPhoto(accessToken: "access-token", teamID: "not-a-team", userID: GPW.me, jpeg: jpeg)
        }
        #expect(MessageReadStubProtocol.calls(host: host).count == 2, "막아야 할 올리기가 나갔다")
    }

    @Test("올리기 실패 갈래 — 403 거절 · 409 이미 있음 · 버킷 없음(G1 전)은 1:1 사진과 같은 값")
    func uploadFailures() async throws {
        for (status, body, expected) in [
            (403, #"{"statusCode":"403","error":"Unauthorized","message":"new row violates row-level security policy"}"#, "forbidden"),
            (409, #"{"statusCode":"409","error":"Duplicate","message":"The resource already exists"}"#, "exists"),
            (400, #"{"statusCode":"404","error":"Bucket not found","message":"Bucket not found"}"#, "bucket"),
        ] {
            let host = GPW.host("fail-\(expected)")
            MessageReadStubProtocol.register(host: host) { _, _ in MessageReadStubProtocol.Reply(status: status, body: body) }
            do {
                try await GPW.service(host).uploadGroupChatPhoto(accessToken: "t", teamID: GPW.team, userID: GPW.me,
                                                                 jpeg: Data([1]), id: GPW.photoID)
                Issue.record("\(expected): 던지지 않았다")
            } catch PrivateStorageError.forbidden {
                #expect(expected == "forbidden")
            } catch PrivateStorageError.alreadyExists {
                #expect(expected == "exists")
            } catch SupabaseWorkServiceError.databaseSchemaMissing {
                #expect(expected == "bucket")
            } catch {
                Issue.record("\(expected): 다른 오류 \(error)")
            }
        }
    }

    @Test("보내기 요청 — team_chat_send_photo 이름 붙은 다섯 키 · 설명은 있을 때만 p_body · 응답은 서비스 디코더")
    func sendRequestBytes() async throws {
        let host = GPW.host("send")
        MessageReadStubProtocol.register(host: host) { call, _ in
            call.rpc == "team_chat_send_photo"
                ? MessageReadStubProtocol.Reply(body: #"{"status":"ok","message_id":321,"created_at":"2026-11-26T03:00:00.123+00:00","created_epoch_ms":1795748400123}"#)
                : nil
        }
        let service = GPW.service(host)
        let first = try await service.sendGroupChatPhoto(accessToken: "t", teamID: GPW.team, photoPath: GPW.path, width: 1_600,
                                                         height: 1_200, body: nil, clientMessageID: GPW.photoID)
        #expect(first?.status == .ok && first?.messageId == 321 && first?.createdEpochMs == 1_795_748_400_123)
        _ = try await service.sendGroupChatPhoto(accessToken: "t", teamID: GPW.team, photoPath: GPW.path, width: 1_600,
                                                 height: 1_200, body: "회의실 사진", clientMessageID: GPW.photoID)
        let calls = MessageReadStubProtocol.calls(host: host, rpc: "team_chat_send_photo")
        #expect(calls.count == 2)
        let bare = try #require(calls.first?.json)
        #expect(Set(bare.keys) == ["p_team_id", "p_photo_path", "p_width", "p_height", "p_client_message_id"],
                "설명 없는 사진에 키가 더 실렸다: \(bare.keys.sorted())")
        #expect(bare["p_team_id"] as? String == GPW.team)
        #expect(bare["p_photo_path"] as? String == GPW.path)
        #expect(bare["p_width"] as? Int == 1_600 && bare["p_height"] as? Int == 1_200)
        #expect(bare["p_client_message_id"] as? String == GPW.photoID, "파일 이름과 글 id 가 갈렸다 — 재시도가 두 글이 된다")
        let captioned = try #require(calls.last?.json)
        #expect(captioned["p_body"] as? String == "회의실 사진")
        #expect(captioned.count == 6)
    }

    @Test("보기 — 같은 버킷 서명 주소로 두 왕복(만료 3600초) · 서명 주소에 로그인 토큰을 안 싣는다 · 모양이 다르면 요청 0")
    func fetchViaSignedURL() async throws {
        let host = GPW.host("sign")
        MessageReadStubProtocol.register(host: host) { call, _ in
            guard call.path == "/storage/v1/object/sign/team-chat-photos/\(GPW.path)" else { return nil }
            return call.method == "POST"
                ? MessageReadStubProtocol.Reply(body: #"{"signedURL":"/object/sign/team-chat-photos/\#(GPW.path)?token=signed"}"#)
                : MessageReadStubProtocol.Reply(body: "jpeg-bytes")
        }
        let service = GPW.service(host)
        let data = try await service.fetchGroupChatPhotoData(accessToken: "access-token", path: GPW.path)
        #expect(data == Data("jpeg-bytes".utf8))
        let calls = MessageReadStubProtocol.calls(host: host)
        #expect(calls.count == 2)
        #expect(calls.first?.method == "POST" && calls.first?.json["expiresIn"] as? Int == GroupChatPhotoPath.signedURLSeconds)
        #expect(calls.last?.method == "GET" && calls.last?.url.query?.contains("token=signed") == true)
        #expect(calls.last?.headers["Authorization"] == nil, "서명 주소에 로그인 토큰을 실었다")

        await #expect(throws: PrivateStorageError.invalidPath) {
            try await service.fetchGroupChatPhotoData(accessToken: "access-token", path: "a/b/c.jpg")
        }
        await #expect(throws: PrivateStorageError.invalidPath) {
            try await service.fetchGroupChatPhotoData(accessToken: "access-token", path: "\(GPW.me)/\(GPW.photoID).jpg")
        }
        #expect(MessageReadStubProtocol.calls(host: host).count == 2, "모양이 다른 경로로 서명을 받으러 갔다")
    }
}
