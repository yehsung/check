import CheckCore
import CoreGraphics
import Foundation

// 그룹 대화방 사진(MS-02 '사진은 누구나' · 명세 쓰기 칸 · 계약 §1-11 버킷 `team-chat-photos` · §13-7 `team_chat_send_photo`).
//
// 1:1 메시지 사진(폰 1.0.19 `MessagesStorePhotos.swift`)과 같은 부품을 쓴다 — 줄이기 `MessagePhotoEncoder` · 그림 캐시
// `MessagesPhotoImageCache` · 말풍선 `MessagesPhotoBubble` · 크게 보기 `MessagesPhotoViewer`. 다른 것은 버킷과 경로(그룹/나/id.jpg)뿐.
//  ① 고른 사진의 `id` 가 파일 이름이자 `p_client_message_id` — [보내기]를 다시 눌러도 같은 글로 접힌다.
//  ② 보낸 내 사진은 올린 그림을 캐시에 넣어 그 자리에서 그린다(내 사진은 받지 않는다).
//  ③ 사진 · 경로 · 글은 사람이 보낸 것 — 로그 금지. 화면을 찍지 않는다(시스템 사진 고르기로 고른 것만 — 사진 권한을 묻지 않는다).

/// 고른 사진(미리 보기 · 보내기 전).
package struct GroupChatPhotoDraft: Identifiable, Equatable, @unchecked Sendable {
    package let id: String
    package let groupID: String
    package let encoded: MessagePhotoEncoded
    package let preview: MessagePhotoImageBox

    package static func == (lhs: GroupChatPhotoDraft, rhs: GroupChatPhotoDraft) -> Bool {
        lhs.id == rhs.id && lhs.groupID == rhs.groupID && lhs.encoded == rhs.encoded
    }
}

extension GroupsStore {
    /// 말풍선이 사진을 그리는 묶음(캐시 + 받기 · 다시 받기). 데모(받기 없음)면 nil — 자리표로 그린다.
    package var photoContext: MessagesPhotoBubbleContext? {
        guard photoFetch != nil || photoOwner != nil else { return nil }
        return MessagesPhotoBubbleContext(images: photoImages, owner: photoOwner,
                                          request: { [weak self] path in self?.requestPhotoImage(path) },
                                          retry: { [weak self] path in
                                              self?.photoImages.forgetFailure(path: path)
                                              self?.requestPhotoImage(path)
                                          },
                                          fetchData: { [weak self] path in
                                              // 〔1.0.24 · B03〕 [저장] 용 원본 — 받기와 같은 길 · 서버 모양 경로만.
                                              guard let fetch = self?.photoFetch, GroupChatPhotoPath.isServerShaped(path) else { throw CancellationError() }
                                              return try await fetch(path)
                                          })
    }

    /// 말풍선이 보일 때 그 사진을 받는다(경로마다 하나 · 실패 기억). 서버 모양이 아니면 요청을 내지 않는다.
    package func requestPhotoImage(_ path: String) {
        guard let owner = photoOwner, let fetch = photoFetch, GroupChatPhotoPath.isServerShaped(path) else { return }
        photoImages.load(path: path, owner: owner) { try await fetch(path) }
    }

    /// 고른 사진 원본을 메인 밖에서 줄인 뒤 미리 보기에 세운다. 못 읽으면 토스트 한 줄.
    package func preparePhoto(data: Data, groupID: String) {
        guard chatRow(groupID) != nil, !isSendingPhoto else { return }
        photoPrepareToken += 1
        let token = photoPrepareToken
        photoPreparing = true
        Task { @MainActor [weak self] in
            let prepared = await Task.detached(priority: .userInitiated) { () -> (MessagePhotoEncoded, MessagePhotoImageBox)? in
                guard let (encoded, full) = MessagePhotoEncoder.encode(data: data) else { return nil }
                let preview = MessagePhotoEncoder.decodeForDisplay(encoded.data, maxPixelSize: MessagesPhotoImageCache.displayPixels)
                return (encoded, preview ?? full)
            }.value
            guard let self, token == self.photoPrepareToken else { return }
            self.photoPreparing = false
            guard let prepared else {
                self.showToast(MessagePhotoText.unreadableNotice)
                return
            }
            self.photoDraft = GroupChatPhotoDraft(id: MessagePhotoPath.newID(), groupID: groupID, encoded: prepared.0, preview: prepared.1)
        }
    }

    /// 미리 보기 [취소] — 보내는 중이면 아무것도 안 한다(날고 있는 올리기 · RPC 는 멈출 수 없다).
    package func cancelPhotoDraft() {
        guard !isSendingPhoto else { return }
        photoPrepareToken += 1
        photoPreparing = false
        photoDraft = nil
    }

    /// 미리 보기 [보내기]. 설명은 쓰기 칸의 글(앞뒤 공백 걷음 · 200자). 들어가면 내 사진 줄을 세우고 true(부른 쪽이 쓰기 칸을 비운다),
    /// 실패면 "사진을 보내지 못했어요" · 고른 사진은 남긴다(다시 누르면 같은 id).
    @discardableResult
    package func sendPhotoDraft(groupID: String, caption raw: String, now: Date) async -> Bool {
        guard let draft = photoDraft, draft.groupID == groupID, !isSendingPhoto else { return false }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= GroupsText.messageLimit else {
            showToast(GroupsText.photoCaptionTooLong)
            return false
        }
        let caption = trimmed.isEmpty ? nil : trimmed
        // 〔답장〕 띠가 걸려 있으면(문 열림) 이 사진도 그 원글에 답한다 — 띠는 들어간 뒤에 내린다(실패면 사진 · 띠가 남는다).
        let reply = chatReplyOpen ? replyDrafts[groupID] : nil
        isSendingPhoto = true
        defer { isSendingPhoto = false }
        let result: GroupWriteResult = await writeCall?(.chatSendPhoto(groupID: groupID, photoID: draft.id, jpeg: draft.encoded.data,
                                                                      width: draft.encoded.pixelWidth, height: draft.encoded.pixelHeight,
                                                                      caption: caption, replyTo: reply?.groupMessageID)) ?? .ok
        let owner = photoOwner ?? ""
        let path = GroupChatPhotoPath.uploadPath(teamID: groupID, userID: owner, id: draft.id)
        let attachment = MessagePhotoAttachment(groupChatPath: path, width: draft.encoded.pixelWidth, height: draft.encoded.pixelHeight)
        let id: Int64
        var sentAt = now
        var sentReply = reply
        switch result {
        case .chatSent(let serverID, let at, let serverReply):
            id = serverID
            if let at { sentAt = at }
            if let serverReply { sentReply = serverReply }
        case .replyUnavailable:
            // 〔답장 · 계약 §1〕 원래 글에 답할 수 없다 — 사진은 들어가지 않았다. 띠를 거두고 한 줄 · 고른 사진 · 설명은 남긴다(다시 보내면 보통 사진).
            if replyDrafts[groupID] == reply { replyDrafts[groupID] = nil }
            showToast(ChatReplyText.unavailable)
            return false
        case .ok:
            id = localMessageSerialForPhoto()  // 데모(서버 없음)
        case .photoRefused(let notice, let renewID):
            // 서버가 사유를 말했다(G10) — 사진은 남긴다. 이름 문제면 같은 사진을 새 이름(새 id)으로 다시 보내게 둔다.
            showToast(notice)
            if renewID, photoDraft?.id == draft.id {
                photoDraft = GroupChatPhotoDraft(id: MessagePhotoPath.newID(), groupID: draft.groupID, encoded: draft.encoded, preview: draft.preview)
            }
            return false
        default:
            showToast(GroupsText.photoSendFailed)
            return false
        }
        if let attachment { photoImages.insert(draft.preview, path: attachment.path, owner: owner) }
        var list = roomMessages[groupID] ?? []
        if !list.contains(where: { $0.id == id }) {
            list.append(GroupChatMessageState(id: id, isMine: true, senderName: nil, kind: .photo(attachment, caption: caption), sentAt: sentAt,
                                              reply: sentReply))
            roomMessages[groupID] = list
        }
        if reply != nil, replyDrafts[groupID] == reply { replyDrafts[groupID] = nil }
        if photoDraft?.id == draft.id { photoDraft = nil }
        return true
    }
}
