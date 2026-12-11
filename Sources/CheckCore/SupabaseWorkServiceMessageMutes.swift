import Foundation

// MARK: - A05 1:1 대화마다 알림 끄기 (12-06 · 결재 #d_2V3yhtqpN0GN · 운영 12-06 02:38 #d_2agiqweSYOtD)
//
// 계약 `.claude/feature-survey-1206/server/A05-message-mute-contract.md`:
//  · `message_mute_set {"p_peer_id","p_muted"}` → `{"status":"ok","peer_id","muted"}` | unauthorized | invalid | not_found
//  · `message_mutes_mine {}` → `{"status":"ok","peer_ids":[...]}`
// 서버는 그 상대의 1:1 푸시만 거른다(글 · 안 읽은 수 · 목록 · 실시간은 그대로). 함수가 없는 서버(옛 서버 · 되돌림)면 PostgREST 404 PGRST202 —
// 여기서 삼키지 않고 그대로 던진다(접는 판단은 스토어 몫 · 차단 RPC 와 같은 규약). 응답 칸은 모두 옵셔널이다(모르는 모양이 성공을 깨지 않게).

package struct MessageMuteSetRequest: Encodable, Sendable {
    package var pPeerId: String
    package var pMuted: Bool
    package init(peerID: String, muted: Bool) {
        pPeerId = peerID
        pMuted = muted
    }
}

package struct MessageMuteSetResponse: Decodable, Equatable, Sendable {
    package var status: String?
    package var peerId: String?
    package var muted: Bool?

    package init(status: String?, peerId: String? = nil, muted: Bool? = nil) {
        self.status = status
        self.peerId = peerId
        self.muted = muted
    }

    package init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = (try? c.decodeIfPresent(String.self, forKey: .status)) ?? nil
        peerId = (try? c.decodeIfPresent(String.self, forKey: .peerId)) ?? nil
        muted = (try? c.decodeIfPresent(Bool.self, forKey: .muted)) ?? nil
    }

    private enum CodingKeys: String, CodingKey { case status, peerId, muted }
}

package struct MessageMutesMineResponse: Decodable, Equatable, Sendable {
    package var status: String?
    /// 끈 상대 id. 글자가 아닌 원소는 버린다(배열 통째로 실패하지 않게).
    package var peerIds: [String]

    package init(status: String?, peerIds: [String] = []) {
        self.status = status
        self.peerIds = peerIds
    }

    package init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = (try? c.decodeIfPresent(String.self, forKey: .status)) ?? nil
        let loose = (try? c.decodeIfPresent([LooseString].self, forKey: .peerIds)) ?? nil
        peerIds = (loose ?? []).compactMap(\.value)
    }

    private enum CodingKeys: String, CodingKey { case status, peerIds }

    private struct LooseString: Decodable {
        var value: String?
        init(from decoder: Decoder) throws {
            value = try? decoder.singleValueContainer().decode(String.self)
        }
    }
}

extension SupabaseWorkService {
    package nonisolated static let messageMuteSetPath = "/rest/v1/rpc/message_mute_set"
    package nonisolated static let messageMutesMinePath = "/rest/v1/rpc/message_mutes_mine"

    /// 한 상대의 1:1 알림을 끄거나 켠다(같은 값을 다시 보내도 ok).
    package func setMessageMute(accessToken: String, peerID: String, muted: Bool) async throws -> MessageMuteSetResponse {
        let data = try await send(
            path: Self.messageMuteSetPath,
            method: "POST",
            body: MessageMuteSetRequest(peerID: peerID, muted: muted),
            accessToken: accessToken,
            prefer: nil
        )
        return try decoder.decode(MessageMuteSetResponse.self, from: data)
    }

    /// 내가 알림을 끈 상대 전부. 인자 없는 RPC 라 본문은 `{}`.
    package func fetchMessageMutes(accessToken: String) async throws -> MessageMutesMineResponse {
        let data = try await send(
            path: Self.messageMutesMinePath,
            method: "POST",
            body: EmptyBody(),
            accessToken: accessToken,
            prefer: nil
        )
        return try decoder.decode(MessageMutesMineResponse.self, from: data)
    }
}
