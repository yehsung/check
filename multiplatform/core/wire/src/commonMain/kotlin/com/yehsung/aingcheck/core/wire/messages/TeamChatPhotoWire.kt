// 계약: server-contract.md §1-11(team-chat-photos · team_chat_photo_readable) · §3-6 team_chat_send_photo · §13-1 #1b(저장소 길은 머리글 없음) ·
//       checkcore-group-layer.md §3-5 `GroupChatPhotoPath` (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
// 〔판 10 · WP-12〕 그룹 대화방 사진 경로 규칙(순수). 1:1 메시지 사진(MessagePhotoWire — 두 마디 `<uid>/<id>.jpg`)과 버킷 · 마디 수가 다르다.
package com.yehsung.aingcheck.core.wire.messages

import com.yehsung.aingcheck.core.wire.models.GroupChatPhoto
import com.yehsung.aingcheck.core.wire.models.GroupChatPhotoPath
import com.yehsung.aingcheck.core.wire.models.MessagePhotoAttachment

/**
 * 대화방 사진의 전선 규칙. 경로는 **세 마디** `<team_id>/<uid>/<uuid>.jpg` 이고 모두 소문자다 — 서버 정책이 앞 두 마디를 그 그룹 · 올린 사람의
 * 글자와 그대로 견준다(대문자면 올리기가 403). 두 마디(1:1 사진 모양)는 받지 않는다 — 그 경로를 이 버킷에 서명하라고 보내면 남의 버킷 모양이
 * 섞인 것이다. 읽기는 서명 URL(`POST /storage/v1/object/sign/team-chat-photos/<path>` → 머리글·토큰 없는 GET).
 */
object TeamChatPhotoWire {
    val bucket: String get() = GroupChatPhotoPath.bucket

    /** 올리기 전 상한(버킷 5MB — 넘으면 요청을 내지 않는다). */
    val maxUploadBytes: Long get() = GroupChatPhotoPath.maxBytes

    /** 서명 URL 수명(1:1 사진과 같은 1시간). */
    const val signedURLSeconds = MessagePhotoWire.signedURLSeconds

    /** 올리는 확장자(1:1 길과 같이 언제나 JPEG — HEIC 등은 줄이기가 JPEG 로 바꾼다). */
    const val uploadExtension = "jpg"

    /** 받을 때 인정하는 확장자(다른 기기가 올린 것 — 1:1 과 같은 목록, Q33 이 좁히면 따라 좁힌다). */
    val serverExtensions: Set<String> get() = MessagePhotoWire.serverExtensions

    /** `<team 소문자>/<uid 소문자>/<fileID 소문자>.jpg`. */
    fun uploadPath(teamID: String, userID: String, fileID: String): String = GroupChatPhotoPath.objectPath(teamID, userID, fileID)

    /**
     * 서버 모양인가: 세 마디 · 앞 두 마디와 파일 이름이 소문자 uuid(8-4-4-4-12) · 확장자가 [serverExtensions] · 안전 글자만. 두 마디 · 네 마디 ·
     * 대문자 · 빈 마디 · `..` 는 모두 거절(요청을 내지 않는다).
     */
    fun isServerShaped(path: String): Boolean {
        val parts = path.split("/")
        if (parts.size != 3) return false
        if (!MessagePhotoWire.isLowercaseUUID(parts[0]) || !MessagePhotoWire.isLowercaseUUID(parts[1])) return false
        val file = parts[2].split(".")
        if (file.size != 2 || !MessagePhotoWire.isLowercaseUUID(file[0]) || file[1] !in serverExtensions) return false
        return PrivateStorage.isSafeObjectPath(path)
    }

    /** 이 경로가 그 그룹 · 그 사람의 폴더 안인가(올리기 전 자기 검사 — 서버 정책과 같은 비교). */
    fun belongsTo(path: String, teamID: String, userID: String): Boolean {
        if (!isServerShaped(path)) return false
        val parts = path.split("/")
        return parts[0] == teamID.lowercase() && parts[1] == userID.lowercase()
    }

    /** 서버 사진 칸 → 그릴 사진. 경로가 서버 모양이 아니거나 크기가 범위 밖이면 null(그 줄은 '사진을 보여 줄 수 없어요' 자리로 그린다). */
    fun attachment(photo: GroupChatPhoto?): MessagePhotoAttachment? {
        val path = photo?.path ?: return null
        val width = photo.width ?: return null
        val height = photo.height ?: return null
        if (!isServerShaped(path)) return null
        if (width !in MessagePhotoWire.sideRange || height !in MessagePhotoWire.sideRange) return null
        return MessagePhotoAttachment(path, width, height)
    }
}
