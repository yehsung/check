import AppKit
import CheckCore
import Foundation

// MARK: - 그룹 대화방 사진 (그룹 개편 · 결정 MS-02 '사진은 누구나' · MS-05 · SF-11, 계약 판 1 §1-11 · §3-6 · §13-7)
//
// **1:1 메시지 사진(`WorkTimerStoreMessagePhotos.swift`, 맥 0.3.86)의 흐름을 그대로 쓴다** — 고르기(열기 창 · ⌘V 붙여넣기 ·
// `MessagePhotoPasteboard`) · 줄이기(`MessagePhotoEncoder`, 떼어 낸 작업) · 미리 보기 · 크게 보기 · 저장 덮개(`CheckMessagePhotoViews`) ·
// 그림 메모리 캐시(`messagePhotoImages` — 경로가 열쇠, 계정이 바뀌면 통째로 비운다) · 서명 주소 받기. 다른 것은 버킷 · 경로 · RPC 뿐이다:
//  · 올리기 `team-chat-photos/<team_id>/<내 uid>/<uuid>.jpg`(공용 층 `uploadGroupChatPhoto`) → `team_chat_send_photo`(§13-7 서명).
//  · 같은 소문자 uuid 가 파일 이름과 `p_client_message_id` 를 **겸한다** — 답을 못 받은 실패는 같은 이름 · 같은 키로 한 번 더 보낸다
//    (서버가 duplicate 로 한 글에 접는다). 올리기 409 는 우리 앞 시도가 올린 우리 파일이다(성공).
//  · 올리기가 거절되면(403 — 그룹원 아님 · 한 시간 60장 · 정지 · 문 닫힘) 그 경로로 RPC 를 한 번 불러 **사유를 가른다**(1:1 과 같다).
//    그 RPC 가 `invalid_photo` 면 파일이 없다는 뜻이다(그룹원 · 정지 · 조용한 시간은 RPC 가 제 사유로 답한다) — 남은 까닭은 대개
//    한 시간 올리기 한도라 '다시 보내 주세요'가 아니라 '잠시 뒤에'로 알리고 이름도 그대로 둔다(검토 chat#6 — 바로 다시 보내도 같은 403).
//  · `invalid_photo`(경로 · 크기 · 이미 다른 글에 붙은 사진)는 같은 사진을 **새 이름**으로 다시 올리게 둔다.
//  · 서버가 G10 이면 `invalid_photo` 에 `reason` 이 붙는다(계약 §13-7) — 한 시간 한도는 'N분 뒤에'(`retry_after_seconds`), 파일 없음은
//    같은 이름으로 다시 올리기, 나머지는 새 이름(`handleGroupChatPhotoRefusal`). 칸이 없는 옛 서버는 위 두 줄 그대로.
//
// 문(두 겹): [사진] 단추 · 붙여넣기 · 그림 받기 모두 `showsGroupChat`(groups_ui ∧ group ∧ team_chat ∧ 고른 그룹) 뒤다 — legacy(켜는 날 전)는
// 요청 0건이다. 사진 · 경로 · 글은 사람이 보낸 것이다 — 이 파일에 `print`/`Logger` 를 붙이지 마라. 화면을 찍지 않는다(사람이 고른 파일 · 붙여넣기만).

/// 고른 사진(미리 보기 덮개 · 보내기 전). `id` 가 파일 이름이자 전송 멱등 키다.
struct GroupChatPhotoDraft: Equatable {
    let id: String
    let teamID: String
    let encoded: MessagePhotoEncoded
    /// 미리 보기 그림(올릴 JPEG 를 화면 크기로 다시 읽은 것).
    let preview: MessagePhotoImageBox
    /// 이 이름으로 이미 올렸는가(다시 [보내기]를 누르면 올리기를 건너뛴다).
    var uploaded = false

    static func == (lhs: GroupChatPhotoDraft, rhs: GroupChatPhotoDraft) -> Bool {
        lhs.id == rhs.id && lhs.teamID == rhs.teamID && lhs.uploaded == rhs.uploaded && lhs.encoded == rhs.encoded
    }
}

@MainActor
extension WorkTimerStore {
    // MARK: 판정(화면이 읽는 것)

    /// [사진] 단추가 서는가 — 대화방 문 + 이 실행에 사진 문이 닫혀 있지 않음.
    var showsGroupChatPhotoButton: Bool {
        showsGroupChat && !groupChat.photoSendClosed && groupChat.teamID != nil && groupChat.teamID == currentTeamID
    }

    /// 지금 사진을 고르거나 보낼 수 있는가(보내는 중 · 줄이는 중이면 잠금).
    var canSendGroupChatPhotoNow: Bool {
        showsGroupChatPhotoButton && !groupChat.sending && !groupChat.photoPreparing
    }

    /// 열린 방의 고른 사진(다른 방에서 고른 사진은 이 방에 안 선다).
    var selectedGroupChatPhotoDraft: GroupChatPhotoDraft? {
        guard let draft = groupChat.photoDraft, draft.teamID == groupChat.teamID, draft.teamID == currentTeamID else { return nil }
        return draft
    }

    /// 열린 방의 크게 보기.
    var selectedGroupChatPhotoViewer: MessagePhotoViewerItem? {
        guard let viewer = groupChat.photoViewer, viewer.peerID == groupChat.teamID else { return nil }
        return viewer
    }

    /// 글 목록 자리를 덮개가 쓰는가(미리 보기 · 크게 보기 · 준비 중).
    var groupChatPhotoOverlayShown: Bool {
        selectedGroupChatPhotoDraft != nil || selectedGroupChatPhotoViewer != nil || groupChat.photoPreparing
    }

    /// 글 한 줄의 사진 — 서버 모양(소문자 uuid 셋)이고 **이 방의 경로**일 때만. 아니면 nil(자리표로 그린다).
    func groupChatPhoto(for message: GroupChatMessage) -> MessagePhotoAttachment? {
        guard message.hidden != true, let attachment = message.photo?.attachment, let teamID = groupChat.teamID,
              GroupChatPhotoPath.belongs(attachment.path, toTeam: teamID) else { return nil }
        return attachment
    }

    /// 뷰가 사진을 그리는 묶음(1:1 과 같은 캐시 · 같은 그림 조각). 누르기는 행이 따로 받는다(`openGroupChatPhotoViewer`).
    var groupChatPhotoContext: MessagePhotoBubbleContext {
        MessagePhotoBubbleContext(
            images: messagePhotoImages,
            owner: session?.userID,
            request: { [weak self] path in self?.requestGroupChatPhotoImage(path) },
            retry: { [weak self] path in self?.retryGroupChatPhotoImage(path) },
            open: { _, _ in }
        )
    }

    // MARK: 고르기(열기 창 · 붙여넣기)

    /// 열기 창에서 고른 파일.
    func pickGroupChatPhoto(fileURL: URL) {
        prepareGroupChatPhoto { MessagePhotoEncoder.encode(fileURL: fileURL) }
    }

    /// 붙여넣기의 그림 자료.
    func pickGroupChatPhoto(imageData: Data) {
        prepareGroupChatPhoto { MessagePhotoEncoder.encode(data: imageData) }
    }

    /// ⌘V(작성 칸 붙여넣기 갈고리). 그림이면 사진으로 받고 true(글 붙여넣기를 건너뛴다), 아니면 false(평소 붙여넣기).
    /// 판정은 1:1 과 같은 한 함수다(`MessagePhotoPasteboard.source` — 글이 함께 실린 판은 글이다).
    @discardableResult
    func pasteGroupChatPhoto(from pasteboard: NSPasteboard) -> Bool {
        guard showsGroupChatPhotoButton, let source = MessagePhotoPasteboard.source(from: pasteboard) else { return false }
        switch source {
        case .file(let url): pickGroupChatPhoto(fileURL: url)
        case .data(let data): pickGroupChatPhoto(imageData: data)
        }
        return true
    }

    /// 고른 사진을 떼어 낸 작업에서 줄인 뒤 미리 보기 덮개에 세운다(1:1 `prepareMessagePhoto` 와 같은 순서).
    func prepareGroupChatPhoto(_ work: @escaping @Sendable () -> (MessagePhotoEncoded, MessagePhotoImageBox)?) {
        guard canSendGroupChatPhotoNow, let teamID = groupChat.teamID else {
            if groupChat.sending { groupChat.notice = AingStickerText.sendingNowNotice }
            return
        }
        groupChat.photoPrepareToken += 1
        let token = groupChat.photoPrepareToken
        let generation = sessionGeneration
        groupChat.photoPreparing = true
        groupChat.photoViewer = nil
        groupChat.notice = nil
        Task { @MainActor in
            let prepared = await Task.detached(priority: .userInitiated) { () -> (MessagePhotoEncoded, MessagePhotoImageBox)? in
                guard let made = work() else { return nil }
                let (encoded, full) = made
                let preview = MessagePhotoEncoder.decodeForDisplay(encoded.data, maxPixelSize: MessagePhotoImageCache.displayPixels)
                return (encoded, preview ?? full)
            }.value
            guard generation == sessionGeneration, token == groupChat.photoPrepareToken else { return }
            groupChat.photoPreparing = false
            guard let prepared else {
                groupChat.notice = MessagePhotoText.unreadableNotice
                return
            }
            guard groupChat.teamID == teamID, currentTeamID == teamID else { return }
            groupChat.photoDraft = GroupChatPhotoDraft(
                id: MessagePhotoPath.newID(), teamID: teamID, encoded: prepared.0, preview: prepared.1
            )
        }
    }

    /// 미리 보기의 [취소](사람이 누름). **보내는 중이면 아무것도 안 한다** — 날고 있는 올리기 · RPC 는 멈출 수 없다(1:1 과 같은 이유).
    func cancelGroupChatPhotoDraftFromPreview() {
        guard !groupChat.sending else { return }
        cancelGroupChatPhotoDraft()
    }

    /// 고른 사진을 버린다(줄이던 작업의 결과도 버린다).
    func cancelGroupChatPhotoDraft() {
        groupChat.photoPrepareToken += 1
        if groupChat.photoPreparing { groupChat.photoPreparing = false }
        if groupChat.photoDraft != nil { groupChat.photoDraft = nil }
    }

    // MARK: 보내기

    /// 미리 보기의 [보내기](또는 미리 보기가 떠 있을 때의 ↩). 설명은 **지금 작성 칸의 글**이다 — 성공하면 비우고, 실패하면 글과 사진이 남는다.
    @discardableResult
    func sendGroupChatPhotoDraft() async -> Bool {
        guard showsGroupChatPhotoButton, let teamID = currentTeamID, let me = session?.userID,
              let draft = selectedGroupChatPhotoDraft, !groupChat.sending else { return false }
        let text = GroupChatRules.trimmed(groupChat.draft)
        guard GroupChatRules.length(text) <= GroupChatRules.maxLength else {
            groupChat.notice = GroupChatRules.sendMessage(.tooLong)
            return false
        }
        let caption: String? = text.isEmpty ? nil : text
        let path = GroupChatPhotoPath.uploadPath(teamID: teamID, userID: me, id: draft.id)
        let sessionGen = sessionGeneration
        groupChat.sending = true
        groupChat.notice = nil
        defer { if sessionGen == sessionGeneration { groupChat.sending = false } }

        var uploadRefused = false
        if !draft.uploaded {
            switch await uploadGroupChatPhotoForSend(draft: draft, teamID: teamID, userID: me, generation: sessionGen) {
            case .uploaded: markGroupChatPhotoDraft(draft, uploaded: true)
            // 거절 — 그 경로로 RPC 를 한 번 불러 사유를 가른다(그룹원 아님 · 정지 · 조용한 시간 · 파일 없음).
            case .refused: uploadRefused = true
            case .handled: return false
            }
        }

        // 답장하기(12-18) — 사진도 이 방에 띠가 서 있으면 원글 id 를 싣는다.
        let replyID = groupChatReplyID(for: teamID)
        var retried = false
        var answered = false
        var reply: GroupChatSendResponse?
        while !answered {
            do {
                reply = try await withSessionRetry { activeSession in
                    try await service.sendGroupChatPhoto(
                        accessToken: activeSession.accessToken, teamID: teamID, photoPath: path,
                        width: draft.encoded.pixelWidth, height: draft.encoded.pixelHeight,
                        body: caption, clientMessageID: draft.id, replyTo: replyID
                    )
                }
                answered = true
            } catch {
                if case .cancelled = classifyAuthError(error) { return false }
                guard sessionGen == sessionGeneration else { return false }
                // 답을 못 받았다 — 같은 경로 · 같은 키로 한 번만 더(서버가 duplicate 로 한 글에 접는다).
                if Self.isAmbiguousMessageSendFailure(error), !retried {
                    retried = true
                    await messageSendRetrySleep(Self.messageSendRetryDelaySeconds)
                    guard sessionGen == sessionGeneration else { return false }
                    continue
                }
                groupChat.notice = authMessage(for: error, fallback: Self.messagePhotoUnstableNotice)
                return false
            }
        }
        guard sessionGen == sessionGeneration else { return false }
        guard let response = reply else {
            // 함수가 없는 서버 — 사진만 닫는다(글 대화방은 그대로).
            closeGroupChatPhotoDoor()
            return false
        }
        let status = response.status ?? .ok
        // `reply_unavailable` 이면 사진은 안 들어갔다 — 띠만 내리고 고른 사진 · 쓴 글은 그대로 둔다.
        if settleGroupChatReply(status: status, sentReplyID: replyID, teamID: teamID) { return false }
        if status == .invalidPhoto, let refusal = response.photoRefusal {
            // 서버가 사유를 말했다(G10) — 사유마다 다르게. 사진은 남는다.
            handleGroupChatPhotoRefusal(refusal, draft: draft, uploadRefused: uploadRefused)
            return false
        }
        switch status {
        case .ok:
            recordSentGroupChatPhoto(draft: draft, path: path, response: response, owner: me)
            if let caption, GroupChatRules.trimmed(groupChat.draft) == caption { groupChat.draft = "" }
            if groupChat.teamID == teamID { await loadGroupChat() }
            return true
        case .invalidPhoto where uploadRefused, .invalid where uploadRefused:
            // 올리기가 거절돼 파일이 없다(RPC 가 다른 사유를 말하지 않았다 — 대개 한 시간 올리기 한도). 바로 다시 보내도 같은 거절이라
            // '잠시 뒤에'로 알린다. 이름은 그대로(올라간 적이 없다) · 사진은 남는다.
            groupChat.notice = GroupChatCopy.photoUploadRefused
        case .invalidPhoto, .invalid:
            // 그 이름은 서버가 안 받는다 — 같은 사진을 **새 이름**으로 다시 올리게 둔다(사진은 남는다).
            renewGroupChatPhotoDraft(draft)
            groupChat.notice = MessagePhotoText.invalidPhotoNotice
        case .notEnabled:
            groupChat.unavailable = true
            groupChat.notice = GroupChatRules.sendMessage(status)
        default:
            groupChat.notice = GroupChatRules.sendMessage(status)
        }
        return false
    }

    /// `invalid_photo` 의 사유(G10 · 계약 §13-7)별 처리 — 서버 안정화 2 `g10-notes.md` '앱이 쓰는 법'과 같다.
    ///  · 한 시간 올리기 한도 → 'N분 뒤에'(이름 그대로 · 다음 [보내기]가 다시 올린다).
    ///  · 파일 없음 → 올리기가 거절된 뒤면 까닭을 모른다('잠시 뒤에' — 지금과 같다), 올렸는데 없으면 같은 이름으로 다시 올리게 둔다.
    ///  · 경로 · 크기 · 이미 붙은 사진 · 모르는 사유 → 같은 사진을 **새 이름**으로.
    private func handleGroupChatPhotoRefusal(_ refusal: GroupChatPhotoRefusal, draft: GroupChatPhotoDraft, uploadRefused: Bool) {
        switch refusal {
        case let .rateLimited(seconds):
            markGroupChatPhotoDraft(draft, uploaded: false)
            groupChat.notice = GroupChatPhotoText.rateLimited(retryAfterSeconds: seconds)
        case .missing where uploadRefused:
            groupChat.notice = GroupChatCopy.photoUploadRefused
        case .missing:
            markGroupChatPhotoDraft(draft, uploaded: false)
            groupChat.notice = MessagePhotoText.invalidPhotoNotice
        case .badPath, .badSize, .used, .other:
            renewGroupChatPhotoDraft(draft)
            groupChat.notice = MessagePhotoText.invalidPhotoNotice
        }
    }

    private enum GroupChatPhotoUploadResult {
        case uploaded
        case refused
        case handled
    }

    /// 올리기 한 번(+ 답을 못 받으면 같은 이름으로 한 번 더). 409 는 우리 앞 시도가 올린 우리 파일이다(성공).
    private func uploadGroupChatPhotoForSend(
        draft: GroupChatPhotoDraft, teamID: String, userID: String, generation: Int
    ) async -> GroupChatPhotoUploadResult {
        var retried = false
        while true {
            do {
                _ = try await withSessionRetry { activeSession in
                    try await service.uploadGroupChatPhoto(
                        accessToken: activeSession.accessToken, teamID: teamID, userID: userID,
                        jpeg: draft.encoded.data, id: draft.id
                    )
                }
                return .uploaded
            } catch PrivateStorageError.alreadyExists {
                return .uploaded
            } catch {
                if case .cancelled = classifyAuthError(error) { return .handled }
                guard generation == sessionGeneration else { return .handled }
                if Self.isAmbiguousMessageSendFailure(error), !retried {
                    retried = true
                    await messageSendRetrySleep(Self.messageSendRetryDelaySeconds)
                    guard generation == sessionGeneration else { return .handled }
                    continue
                }
                switch error {
                case PrivateStorageError.forbidden:
                    return .refused
                case PrivateStorageError.tooLarge:
                    groupChat.notice = MessagePhotoText.tooLargeNotice
                case SupabaseWorkServiceError.databaseSchemaMissing:
                    // 버킷이 없다 — 서버 G1 전(아직 안 열린 기능). 사진만 닫는다.
                    closeGroupChatPhotoDoor()
                default:
                    groupChat.notice = Self.messagePhotoUnstableNotice
                }
                return .handled
            }
        }
    }

    /// 보낸 내 사진을 그 자리에서 그린다: 올린 JPEG 를 그림 캐시에 넣고(내 사진은 받지 않는다) 고른 사진을 내린다.
    private func recordSentGroupChatPhoto(draft: GroupChatPhotoDraft, path: String, response: GroupChatSendResponse, owner: String) {
        messagePhotoImages.insert(draft.preview, data: draft.encoded.data, path: path, owner: owner)
        if let id = response.messageId { groupChat.sentMessageIDs.insert(id) }
        if groupChat.photoDraft?.id == draft.id { groupChat.photoDraft = nil }
    }

    /// 사진 문이 닫혀 있다(버킷 · 함수 없음) — 한 줄, 고른 사진을 내리고 [사진] 단추를 이 실행 동안 숨긴다. 글 초안은 남는다.
    private func closeGroupChatPhotoDoor() {
        groupChat.photoSendClosed = true
        cancelGroupChatPhotoDraft()
        groupChat.notice = GroupChatCopy.photoClosed
    }

    private func markGroupChatPhotoDraft(_ draft: GroupChatPhotoDraft, uploaded: Bool) {
        guard var current = groupChat.photoDraft, current.id == draft.id, current.uploaded != uploaded else { return }
        current.uploaded = uploaded
        groupChat.photoDraft = current
    }

    /// 같은 사진 · 새 이름(서버가 그 이름을 안 받는다 — invalid_photo).
    private func renewGroupChatPhotoDraft(_ draft: GroupChatPhotoDraft) {
        guard let current = groupChat.photoDraft, current.id == draft.id else { return }
        groupChat.photoDraft = GroupChatPhotoDraft(
            id: MessagePhotoPath.newID(), teamID: current.teamID, encoded: current.encoded, preview: current.preview
        )
    }

    // MARK: 그림 받기 · 크게 보기

    /// 사진 칸이 보일 때 그 사진을 받는다(경로마다 하나 · 실패 기억은 캐시가 한다). 문이 닫혀 있으면 0건.
    /// 시험 프로세스는 주입(`messagePhotoDataLoader` — 1:1 과 같은 문) 없이 네트워크로 안 나간다.
    func requestGroupChatPhotoImage(_ path: String) {
        guard showsGroupChat, let owner = session?.userID, GroupChatPhotoPath.isServerShaped(path) else { return }
        if let loader = messagePhotoDataLoader {
            messagePhotoImages.load(path: path, owner: owner) { try await loader(path) }
            return
        }
        guard !CheckPanelVisibility.isRunningTests else { return }
        let generation = sessionGeneration
        messagePhotoImages.load(path: path, owner: owner) { [weak self] in
            guard let self, generation == self.sessionGeneration else { throw CancellationError() }
            return try await self.withSessionRetry { activeSession in
                try await self.service.fetchGroupChatPhotoData(accessToken: activeSession.accessToken, path: path)
            }
        }
    }

    /// 실패 칸을 사람이 눌렀다 — 한 번 다시 받는다.
    func retryGroupChatPhotoImage(_ path: String) {
        messagePhotoImages.forgetFailure(path: path)
        requestGroupChatPhotoImage(path)
    }

    /// 사진을 눌렀다 — 못 받은 사진은 다시 받기, 아니면 크게 보기(글 목록 자리 덮개).
    func openGroupChatPhotoViewer(_ message: GroupChatMessage, photo: MessagePhotoAttachment) {
        guard let teamID = groupChat.teamID, teamID == currentTeamID, groupChatPhoto(for: message) == photo else { return }
        if messagePhotoImages.state(for: photo.path, owner: session?.userID) == .failed {
            retryGroupChatPhotoImage(photo.path)
            return
        }
        groupChat.photoViewer = MessagePhotoViewerItem(
            photo: photo, messageID: String(message.messageId), peerID: teamID, isMine: isMyGroupChatMessage(message)
        )
        requestGroupChatPhotoImage(photo.path)
    }

    func closeGroupChatPhotoViewer() {
        if groupChat.photoViewer != nil { groupChat.photoViewer = nil }
    }
}
