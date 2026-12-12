// 계약: server-contract.md §3-6(team_chat_* 상태값) · §5-2 거르기 3(대화방 푸시 끄기 · 집중 · 조용한 시간) · §13-6 I(탈퇴한 사람) ·
//       §13-7(team_chat_unread.last) · checkcore-group-layer.md §3-5 (g1) · 화면 자리 layout-B.md(B안 — 메시지 탭 맨 위 '그룹 대화방')
// 〔판 10 · WP-12〕 그룹 대화방 글자 · 상태값 번역(순수). 1:1 메시지와 같은 해요체 · 같은 문장은 MessageNoticeText 를 그대로 쓴다.
package com.yehsung.aingcheck.core.rules.text

import com.yehsung.aingcheck.core.wire.messages.MessagePhotoText
import com.yehsung.aingcheck.core.wire.models.GroupChatPhotoRefusal
import com.yehsung.aingcheck.core.wire.models.GroupChatPhotoText
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.RPCStatusWords

/** 보내기 결과가 화면에 남기는 것(상태값 하나 → 문구 · 방 닫기 · 숨김). */
data class TeamChatSendEffect(
    /** 입력칸 위 한 줄(null = 성공 · 숨김). */
    val notice: String?,
    /** 그룹을 나갔다(`not_member`) — 방을 닫고 `team_mine` 을 다시 읽는다. */
    val closesRoom: Boolean = false,
    /** 대화방이 꺼져 있다(`not_enabled` · 함수 없음) — 입구를 숨긴다. */
    val hidesEntries: Boolean = false,
    /** 사진 이름을 새로 지어야 한다(`invalid_photo` — 서버가 그 경로를 받지 않았다). */
    val renewsPhoto: Boolean = false,
    /**
     * 〔WP-20 다시 뽑기 3〕 사진 이름은 **그대로** 두고 다음 [보내기]가 같은 이름으로 다시 올린다(올렸다는 표시만 지운다) — 한 시간 한도 · 파일 없음 ·
     * 올리기가 거절돼 올라간 적이 없을 때(맥 `handleGroupChatPhotoRefusal` · `sendGroupChatPhotoDraft` 와 같은 갈래).
     */
    val keepsPhotoName: Boolean = false,
)

object TeamChatText {
    // ---------------------------------------------------------------- 입구(메시지 탭 맨 위 · 그룹 카드)

    const val sectionTitle = "그룹 대화방"
    const val entryButton = "대화방"
    const val mutedMarker = "알림 끔"
    /** 〔다음 판 · 아이폰 HANDOFF-group-chat-placement-1201〕 글이 없는 방 줄(아이폰 `GroupsText.roomEmpty` 와 같은 글). */
    const val emptyPreview = "아직 글이 없어요 · 첫 인사를 남겨 보세요"
    /** 메시지 탭 묶음 머리 — '그룹 대화방 N개' 아래 '1:1 대화'(아이폰 그림 ④). */
    const val directSectionTitle = "1:1 대화"
    fun sectionCount(count: Int): String = "${count}개"
    /** 방 줄 이름 뒤 인원('6명'). */
    fun memberCount(count: Long): String = "${count}명"
    /** 〔새 디자인 3단계 · 아이폰 GroupsText.roomSubtitle〕 대화방 머리 이름 아래 한 줄. */
    fun roomSubtitle(count: Long): String = "${count}명 · 대화방"
    /** 내 글 미리보기 머리('나: …' — 서버 `last.mine`). */
    const val mePrefix = "나"
    const val unnamedGroup = "이름 없는 그룹"

    /** 대화방 줄 TalkBack 한 문장(이름 · 안 읽은 수 · 알림 끔). */
    fun rowAccessibility(name: String, unread: Long, muted: Boolean): String {
        val parts = mutableListOf("$name 대화방")
        if (unread > 0) parts += "안 읽은 글 ${unread}개"
        if (muted) parts += mutedMarker
        return parts.joinToString(", ")
    }

    /** 줄 꼬리 미리보기: 서버가 지은 글(`last` — 탈퇴한 사람은 서버가 '탈퇴한 사용자'로 준다)을 그대로 — 클라는 글자를 짓지 않는다. */
    fun preview(fromDisplayName: String?, preview: String?, mine: Boolean = false): String {
        // 〔다음 판 · 아잉이 이모티콘〕 서버 미리보기는 본문 앞 40자 날것이다 — 토큰이면 1:1 목록처럼 "아잉이 기쁨"(그 밖의 글은 원문 그대로).
        val body = preview?.takeIf { it.isNotEmpty() }?.let(AingStickerText::preview) ?: return emptyPreview
        // 〔다음 판 · G10 last.mine〕 내 글이면 내 별명 대신 '나'(아이폰 · 맥과 같은 미리보기).
        if (mine) return "$mePrefix: $body"
        val name = fromDisplayName?.takeIf { it.isNotEmpty() } ?: return body
        return "$name: $body"
    }

    // ---------------------------------------------------------------- 방

    /** 방 맨 위 안내(MS-06 — 들어온 뒤 글만 · 30일 · 읽음 표시 없음). */
    const val joinedOnlyNote = "들어온 뒤 글부터 보여요 · 30일이 지난 글은 사라져요"

    /** 〔판 14 출시 전 R06 · SCREENS §3 '방 맨 위 안내 = 가운데 한 줄'〕 폰 방 맨 위 한 줄(아이폰 GroupsText.noReadReceipts 와 같은 글). */
    const val noReadReceiptsNote = "읽음 표시가 없는 방이에요"

    /** 〔판 14 출시 전 R06〕 방 머리 ⋯ 메뉴의 '그룹 화면'(아이폰 GroupsText.groupScreen — 명세 3 들어오는 길 넷째). */
    const val groupScreen = "그룹 화면"

    /** 집중 · 조용한 시간에는 푸시 없이 안 읽은 수만 쌓인다(§5-2 거르기 3). */
    const val quietNote = "집중 모드나 조용한 시간에는 알림 없이 안 읽은 수만 쌓여요"

    const val muteAction = "이 방 알림 끄기"
    const val unmuteAction = "이 방 알림 켜기"
    const val menuAccessibility = "대화방 더 보기"

    /** 그룹 알림 끄기가 켜져 있으면 방 스위치는 효과가 없다(서버가 chat_muted 또는 notify_muted 면 안 보낸다). */
    const val groupMutedNote = "그룹 알림이 꺼져 있어 이 방 알림도 오지 않아요"
    const val mutedNotice = "이 방 알림을 껐어요"
    const val unmutedNotice = "이 방 알림을 켰어요"
    const val muteFailed = "알림 설정을 바꾸지 못했어요. 잠시 후 다시 시도해 주세요"

    const val deletedUser = "탈퇴한 사용자"
    const val hiddenBody = "운영자가 가린 글이에요"
    const val photoRefused = "사진을 보여 줄 수 없어요"
    const val photoFailed = MessagePhotoText.unavailable
    const val photoLoading = MessagePhotoText.loadingLabel
    const val photoOnlyAccessibility = "사진"

    const val loadFailed = "대화를 불러오지 못했어요. 잠시 후 다시 시도해 주세요"
    // 〔다음 판 12-05〕 "이전 글 더 보기" 단추는 걷었다 — 위 끝 근처에서 저절로 부른다(TeamChatRoomScreen · MessagesOlderAutoLoad).
    //   받는 중 · 실패 · 끝 글은 1:1 과 같은 `MessageNoticeText.older*`(아이폰 1.0.23 과 같은 부품 · 같은 글)다.
    const val emptyRoom = "아직 글이 없어요. 먼저 인사해 보세요"

    /** 방이 닫혔다(그룹에서 나감 · 내보내짐 · 해산). */
    const val closedNotMember = "이 그룹의 그룹원이 아니라서 대화방을 닫았어요"

    /** 대화방이 꺼져 있다(켜는 날 전 · 되돌리기 · 함수 없음). 입구는 숨기고 열린 방에만 이 한 줄. */
    const val notEnabled = "그룹 대화방은 아직 열리지 않았어요"

    // ---------------------------------------------------------------- 보내기 상태값(§3-6 + invalid_photo)

    // 〔다음 판 · 대표 #d_F8gVAH3dMZEJ〕 금칙어 · 정지 · 너무 빨리는 맥 그룹 대화방(`WorkTimerStoreGroupChat` · CheckCore 19d489cf)과 같은 글이다.
    //   금칙어 · 정지는 1:1 과 한 글([MessageNoticeText]) — 세 기기 · 두 길이 갈라지지 않게 상수를 가리킨다.
    const val forbiddenWord = MessageNoticeText.forbiddenWord
    const val flood = "너무 빨리 보내고 있어요. 잠시 뒤에 보내 주세요"

    /**
     * 〔판 13 · 멘션 #d_KTgASmLvh9MM〕 한 글에 부를 수 있는 사람 수(10명) — 고르기 목록 위 한 줄과 서버 `too_many_mentions` 가 같은 글자.
     * 앱이 10명에서 고르기를 막으므로 서버 거절은 거의 오지 않는다(오면 글은 칸에 남는다).
     */
    const val tooManyMentions = "한 글에 10명까지 부를 수 있어요"

    /** 〔판 13 · 멘션〕 말풍선 속 '@이름' 을 누르는 TalkBack 동작 이름의 머리(뒤에 '@이름' 글자가 붙는다). */
    const val mentionProfileActionPrefix = "프로필 보기: "

    /** 〔판 13 · 멘션〕 나를 부른 글(노란 테두리)의 TalkBack 상태 글. */
    const val mentionsMeState = "나를 불렀어요"

    /** 〔판 13 · 멘션〕 대화방 줄의 안 읽은 '나를 부른 글' 표시(@ 한 글자)의 TalkBack 이름. */
    const val mentionUnreadLabel = "나를 부른 글이 있어요"
    val blackout: String get() = MessageNoticeText.blackout
    /** 정지 안내(서버 `suspended` · 보내기 입구가 닫힌 쓰기 칸 위 한 줄). 〔다음 판 · 대표 #d_F8gVAH3dMZEJ〕 맥 · 아이폰과 같은 글(1:1 과 한 글). */
    const val suspended = MessageNoticeText.suspended
    val invalidPhoto: String get() = MessagePhotoText.invalidPhotoNotice

    /**
     * 〔WP-20 · G10〕 `invalid_photo` + `reason: rate_limited`(그 그룹 내 폴더 한 시간 60장 — 바로 다시 보내도 같은 거절). '다시 보내 주세요'가
     * 아니라 'N분 뒤에'로 알린다. 〔WP-20 다시 뽑기 3〕 글자는 세 기기 공용 `GroupChatPhotoText.rateLimited`(공용 층 6물결 cc60e5cf) 그대로 —
     * 남은 초를 분으로 올리고(59초 → 1분), 남은 초가 없으면 60초(→ 1분)로 본다([GroupChatPhotoRefusal.of]).
     */
    fun photoRateLimited(retryAfterSeconds: Long): String = GroupChatPhotoText.rateLimited(retryAfterSeconds)

    /**
     * 〔WP-20 다시 뽑기 3〕 올리기가 거절됐고(403 — 대개 한 시간 한도) RPC 가 다른 사유를 말하지 않았다(사유 없음 · `missing`) — 바로 다시 보내도 같은
     * 거절이라 '잠시 뒤에'로 알리고 이름은 그대로 둔다. 글자는 맥 `GroupChatCopy.photoUploadRefused` 그대로(같은 경우의 문구).
     */
    const val photoUploadRefused = "사진을 올리지 못했어요 · 잠시 뒤에 보내 주세요"
    val tooLong: String get() = MessageNoticeText.tooLong(MessageBody.maxLength)
    val notText: String get() = MessageNoticeText.notText

    /** 모르는 상태값 · 응답 해석 실패가 아닌 거절. */
    val failed: String get() = MessageNoticeText.invalid

    /** 결과를 모르는 실패(오프라인 · 5xx · 해석 실패) — 같은 id 로 다시 보낼 수 있게 글을 남긴다. */
    const val connection = "보내지 못했어요. 연결을 확인하고 다시 보내 주세요"
    const val photoTooLarge = MessagePhotoText.tooLargeNotice
    const val photoUnreadable = MessagePhotoText.unreadableNotice
    const val photoUploadFailed = MessagePhotoText.uploadFailedNotice

    /**
     * 보내기 응답 status → 화면 효과. [photo] 면 `invalid_photo` 도 아는 낱말이다. ok 는 문구 없음. 모르는 낱말은 일반 실패로 접는다.
     * 어느 status 든 **서버가 답했다** — 부르는 쪽은 client_message_id 를 버린다(결과를 모르는 실패만 쥔다).
     * 〔WP-20 다시 뽑기 3〕 `invalid_photo` 는 [refusal](G10 사유 — 응답의 `photoRefusal`)과 [uploadRefused](이번 [보내기]의 올리기가 403 으로 거절됐다)로
     * 가른다 — 맥 `sendGroupChatPhotoDraft` · `handleGroupChatPhotoRefusal`(6물결 cc60e5cf)과 같은 표:
     *  · 한 시간 한도 → 'N분 뒤에'([photoRateLimited]) · 이름 그대로.
     *  · 파일 없음 → 올리기가 거절된 뒤면 '잠시 뒤에'([photoUploadRefused]), 올렸는데 없으면 [invalidPhoto] — 둘 다 이름 그대로(같은 이름으로 다시 올린다).
     *  · 경로 · 크기 · 이미 붙은 사진 · 모르는 사유 → [invalidPhoto] + 새 이름.
     *  · 사유 없음(11-27 전 서버) → 올리기가 거절된 뒤면 '잠시 뒤에' · 이름 그대로, 아니면 [invalidPhoto] + 새 이름.
     */
    fun sendEffect(
        status: String?,
        photo: Boolean = false,
        refusal: GroupChatPhotoRefusal? = null,
        uploadRefused: Boolean = false,
    ): TeamChatSendEffect {
        val words = if (photo) RPCStatusWords.teamChatSendPhoto else RPCStatusWords.teamChatSend
        return when (RPCStatus.recognized(status, words)) {
            RPCStatus.ok -> TeamChatSendEffect(notice = null)
            RPCStatus.notMember -> TeamChatSendEffect(notice = closedNotMember, closesRoom = true)
            RPCStatus.notEnabled -> TeamChatSendEffect(notice = notEnabled, hidesEntries = true)
            RPCStatus.tooLong -> TeamChatSendEffect(notice = tooLong)
            RPCStatus.notText -> TeamChatSendEffect(notice = notText)
            RPCStatus.tooManyMentions -> TeamChatSendEffect(notice = tooManyMentions)
            RPCStatus.forbiddenWord -> TeamChatSendEffect(notice = forbiddenWord)
            RPCStatus.flood -> TeamChatSendEffect(notice = flood)
            RPCStatus.blackout -> TeamChatSendEffect(notice = blackout)
            RPCStatus.suspended -> TeamChatSendEffect(notice = suspended)
            RPCStatus.invalidPhoto -> photoRefusalEffect(refusal, uploadRefused)
            else -> TeamChatSendEffect(notice = failed)
        }
    }

    private fun photoRefusalEffect(refusal: GroupChatPhotoRefusal?, uploadRefused: Boolean): TeamChatSendEffect = when (refusal) {
        is GroupChatPhotoRefusal.RateLimited -> TeamChatSendEffect(notice = photoRateLimited(refusal.retryAfterSeconds), keepsPhotoName = true)
        GroupChatPhotoRefusal.Missing ->
            TeamChatSendEffect(notice = if (uploadRefused) photoUploadRefused else invalidPhoto, keepsPhotoName = true)
        GroupChatPhotoRefusal.BadPath, GroupChatPhotoRefusal.BadSize, GroupChatPhotoRefusal.Used, is GroupChatPhotoRefusal.Other ->
            TeamChatSendEffect(notice = invalidPhoto, renewsPhoto = true)
        null ->
            if (uploadRefused) TeamChatSendEffect(notice = photoUploadRefused, keepsPhotoName = true)
            else TeamChatSendEffect(notice = invalidPhoto, renewsPhoto = true)
    }

    // ---------------------------------------------------------------- 신고(report_target 'team_chat')

    const val reportAction = "신고"
    const val blockAction = "차단"
    const val copyAction = "복사"
    /** 〔다듬기 3〕 시트 제목 · 결과 문구는 그룹 길 신고 한 벌([GroupReportText] — 아이폰 1.0.20 과 같은 글자). 대화방은 group 모드에만 있다. */
    const val reportTitle = GroupReportText.messageTitle
    const val reportLede = "이 글을 신고해요. 운영자만 봅니다."
    const val reportSent = GroupReportText.done
    const val reportRateLimited = GroupReportText.rateLimited
    const val reportFailed = GroupReportText.retryLater
    fun blocked(name: String): String = BlockReportText.blockedNotice(name)

    /** `report_target` 응답 status → 한 줄(ok 면 [reportSent]) — [GroupReportText.result] 표 그대로. */
    fun reportNotice(status: String?): String = GroupReportText.result(status)
}
