import CheckCore
import Foundation

// 그룹 대화방 아잉이 이모티콘(12-01 대표 결재 #d_BsLT4asPOLPq "아이폰부터 먼저 넣기" · 메모 "그리고 나머지도 빨리 다 넣어").
//
// 1:1 이모티콘(v0.3.62 · `AingSticker` 머리말)과 **같은 전선**이다 — 본문이 토큰(`[아잉:기쁨]` …)과 통째로 같으면 받는 쪽이 그림으로 그린다.
// 서버는 하나도 안 고친다: `team_chat_send` 가 1:1 과 같은 본문 검사(normalize_message_body · is_message_body · 금칙어)를 지나 토큰 글자를
// 그대로 받고, 대화방 푸시는 이미 `sticker_push_label` 로 '아잉이 기쁨'을 보낸다(모바일 개발 조사 group-chat-sticker-1201.md ③).
//  · 고르기: 작성기 [이모티콘] → 글 목록 자리에 1:1 과 같은 여섯 칸(`AingStickerGridView`). 고른 그 순간 보낸다(글과 섞지 않는다 — 1:1 결정).
//  · 보내기: 글과 같은 문 하나(`sendGroupChatBody`) — 보내는 중 잠금 · 같은 토큰 재시도는 같은 글 id · 거절 문구 모두 글과 같다.
//    작성 칸의 쓰던 글은 건드리지 않는다.
//  · 그리기: `GroupChatMessageRow` 가 `AingStickerArt.drawable` 로 판정(1:1 말풍선 · 틀과 같은 함수). 그림을 못 읽으면 '아잉이 기쁨' 글자.
//  · 아직 이 판을 받지 않은 기기는 `[아잉:기쁨]` 글자로 본다(1:1 이 처음 나올 때와 같은 성질 — 세 기기를 같이 내면 짧다).

extension WorkTimerStore {
    /// [이모티콘] 단추가 서는가 — 열린 방이 고른 그룹의 방일 때(사진 단추와 같은 문, 사진 문 닫힘과는 무관 — 이모티콘은 글이다).
    var showsGroupChatStickerButton: Bool {
        showsGroupChat && groupChat.teamID != nil && groupChat.teamID == currentTeamID
    }

    /// 지금 이모티콘을 보낼 수 있는가(보내는 중이면 잠금 — 1:1 `canSendStickerNow` 와 같은 뜻).
    var canSendGroupChatStickerNow: Bool {
        showsGroupChatStickerButton && !groupChat.sending
    }

    /// 여섯 칸이 글 목록 자리에 서 있는가. 사진 덮개(미리 보기 · 크게 보기 · 준비 중)가 먼저다 — 그 동안은 접힌 것으로 본다.
    var groupChatStickerGridShown: Bool {
        groupChat.stickerGridOpen && showsGroupChatStickerButton && !groupChatPhotoOverlayShown
    }

    /// [이모티콘] 단추가 눌리는가 — 펼친 상태면 언제나(= 닫기), 접힌 상태면 보낼 수 있고 사진 덮개가 없을 때(1:1 `stickerCanToggle`).
    var groupChatStickerCanToggle: Bool {
        groupChatStickerGridShown || (canSendGroupChatStickerNow && !groupChatPhotoOverlayShown)
    }

    /// [이모티콘] — 펼치기 · 접기.
    func toggleGroupChatStickerGrid() {
        guard groupChatStickerCanToggle else { return }
        groupChat.stickerGridOpen = !groupChatStickerGridShown
    }

    /// 칸을 골랐다 — 그 자리에서 보낸다. **보낼 수 있을 때만 접는다**(못 보냈는데 접으면 남는 신호가 '닫혔다' 하나뿐이다 — 1:1 과 같다).
    /// 보내는 중이면 한 줄을 남기고 그대로 둔다. 나갔는가(보내기를 시작했는가)를 돌려준다.
    @discardableResult
    func pickGroupChatSticker(_ sticker: AingSticker) -> Bool {
        guard canSendGroupChatStickerNow else {
            if showsGroupChatStickerButton { groupChat.notice = AingStickerText.sendingNowNotice }
            return false
        }
        groupChat.stickerGridOpen = false
        Task { @MainActor in await sendGroupChatSticker(sticker) }
        return true
    }

    /// 이모티콘 한 개를 보낸다(본문 = 토큰). 글과 같은 문이다.
    @discardableResult
    func sendGroupChatSticker(_ sticker: AingSticker) async -> Bool {
        guard canSendGroupChatStickerNow else { return false }
        return await sendGroupChatBody(sticker.token, clearsDraft: false)
    }
}
