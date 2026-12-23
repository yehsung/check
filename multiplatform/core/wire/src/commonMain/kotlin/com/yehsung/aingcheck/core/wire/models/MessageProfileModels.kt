// 원본: Sources/CheckCore/SupabaseWorkModels.swift:1417-1616(콕 디렉터리·공개 설정)·1757-1913(PokeSendResponse·TakenPokeRow)·2347-2805(메시지·이력·프로필 칸·릴리스·공지·별명) · CheckCore/StatusMessage.swift:95-170(전선 모양) @ 1b8260d
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.SwiftURL
import com.yehsung.aingcheck.core.foundation.platform.Collation
import com.yehsung.aingcheck.core.wire.CenterLabel
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.WireTextRules
import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import com.yehsung.aingcheck.core.wire.json.SwiftDecodingErrorKind
import com.yehsung.aingcheck.core.wire.json.SwiftDecodingException
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.buildClassSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

// ---------------------------------------------------------------- 콕 디렉터리(app_user_directory)

/**
 * Swift `PokeDirectoryRow` — 메시지 가능 여부는 새 칸 `message_capable` 을 먼저, 없으면 옛 `can_receive_message`.
 */
// INV-SupabaseWorkModels-27bf4155 이식: 직접 짠 디코더 — 칸을 더하면 CodingKey 와 디코드 줄을 함께(여기선 Serializer 한 곳).
@Serializable(with = PokeDirectoryRow.Serializer::class)
data class PokeDirectoryRow(
    val userId: String,
    val displayName: String,
    val avatarUrl: String? = null,
    val isWorking: Boolean,
    val canReceiveMessage: Boolean? = null,
    val center: String? = null,
    val statusMessage: String? = null,
    /**
     * 이 사람이 집중 모드인가(`focus_mode` — 서버 20261108120500 · 11-03 운영 적용부터 싣는다). 그 전 서버(7칸)는 안 보낸다 —
     * 그래서 status_message 와 같은 이유로 Optional 이고, null 은 "집중 아님"이 아니라 **"모른다"** 다. 모를 때의 해석(= 집중 아님)은
     * [toPokeDirectoryEntries] 한 곳에 있다(Swift `PokeDirectoryRow.focusMode` · SupabaseWorkModels.swift @ 12624739).
     */
    val focusMode: Boolean? = null,
    /**
     * 〔판 10 · WP-11〕 나와 **함께 든** 그룹 id(`team_ids` — 계약 §2-1 reach__peers · §3-5, G05 끝 칸). legacy 서버는 빈 배열, 그 전 서버는 키가 없다(null).
     * 배열이 아니면 null, 글자가 아닌 원소는 버린다(lossy). group 모드의 새 대화 시트가 그룹별로 묶는 재료다 — legacy 는 읽지 않는다.
     */
    val teamIds: List<String>? = null,
) {
    object Serializer : SwiftDecodableSerializer<PokeDirectoryRow>("PokeDirectoryRow") {
        override fun deserialize(decoder: Decoder): PokeDirectoryRow {
            val c = SwiftDecoding.keyed(decoder)
            return PokeDirectoryRow(
                userId = c.string("user_id"),
                displayName = c.string("display_name"),
                avatarUrl = c.stringIfPresent("avatar_url"),
                isWorking = c.bool("is_working"),
                canReceiveMessage = c.boolIfPresent("message_capable") ?: c.boolIfPresent("can_receive_message"),
                center = c.stringIfPresent("center"),
                statusMessage = c.stringIfPresent("status_message"),
                // 이 줄을 빼고 칸만 더하면 값은 영원히 null 이다(INV-SupabaseWorkModels-27bf4155 — 디코드 줄과 칸을 함께).
                focusMode = c.boolIfPresent("focus_mode"),
                // 같은 함정(디코드 줄과 칸을 함께) — 칸이 깨져도 줄은 산다(lossy).
                teamIds = c.lossyStrings("team_ids"),
            )
        }
    }
}

// INV-SupabaseWorkModels-306d1d36 이식: center 는 서버값이 아니라 이미 변환된 화면 글자(toPokeDirectoryEntries 한 곳에서 CenterLabel.display).
/** Swift `PokeDirectoryEntry`(표시). 메시지 가능 칸을 모르면(옛 서버) 받을 수 있다고 본다. */
data class PokeDirectoryEntry(
    val userID: String,
    val name: String,
    val avatarURL: SwiftURL?,
    val isWorking: Boolean,
    val canReceiveMessage: Boolean = true,
    val center: String? = null,
    val statusMessage: String? = null,
    /**
     * 이 사람이 집중 모드인가(대표 요청 5 — 상대 '집중' 칩과 보내기 잠금의 근거). **모르면 false** — 서버가 칸을 안 보내는 옛 서버에서
     * true 로 접으면 클라가 서버에 없는 금지를 발명해 **전원**에게 보내기가 잠긴다. false 면 최악이 "보낸 뒤 target_focused 안내"다.
     * **맨 끝에 둔다**(기본값 false — 기존 생성 호출부가 그대로 컴파일된다).
     */
    val isFocused: Boolean = false,
    /**
     * 〔판 10 · WP-11〕 나와 함께 든 그룹 id(소문자 · 빈 글자 뺌). 모르면(옛 서버 · legacy) 빈 목록. **맨 끝에 둔다**(기본값 — 기존 생성 호출부 그대로).
     */
    val teamIDs: List<String> = emptyList(),
) {
    val id: String get() = userID
}

/** 행 → 표시(센터는 화면 글자로, 상태메시지는 보이는 글자가 있을 때만). */
fun List<PokeDirectoryRow>.toPokeDirectoryEntries(text: WireTextRules): List<PokeDirectoryEntry> = map { row ->
    PokeDirectoryEntry(
        userID = row.userId,
        name = row.displayName,
        avatarURL = SwiftURL.parse(row.avatarUrl),
        isWorking = row.isWorking,
        canReceiveMessage = row.canReceiveMessage ?: true,
        center = CenterLabel.display(row.center),
        statusMessage = text.statusMessageDisplay(row.statusMessage),
        // '모름(null)'은 집중 아님으로 읽는다 — 옛 서버에서 전원이 잠기지 않게(근거는 PokeDirectoryEntry.isFocused 주석).
        isFocused = row.focusMode ?: false,
        teamIDs = row.teamIds.orEmpty().filter { it.isNotEmpty() }.map { it.lowercase() },
    )
}

/**
 * 콕 목록 네 무리 정렬(v0.3.65): 안 읽음 → 근무 중(`workKnown` 일 때만) → 이름(`localizedStandardCompare` = [Collation]) → userID.
 * 규칙이지만 와이어 파일에 있다(hasVisibleContent 와 같은 처리). 정렬 표 골든은 W2-b `messages` 가 낸다(배정표).
 */
// INV-SupabaseWorkModels-ff1fcccd 이식: 두 인자(unreadPeerIDs · workKnown) 모두 기본값을 두지 않는다.
fun List<PokeDirectoryEntry>.sortedForPokeDisplay(
    unreadPeerIDs: Set<String>,
    workKnown: Boolean,
    collation: Collation,
): List<PokeDirectoryEntry> = sortedWith { l, r ->
    val lu = l.userID in unreadPeerIDs
    val ru = r.userID in unreadPeerIDs
    when {
        lu != ru -> if (lu) -1 else 1
        workKnown && l.isWorking != r.isWorking -> if (l.isWorking) -1 else 1
        else -> {
            val byName = collation.compare(l.name, r.name)
            if (byName != 0) byName else l.userID.compareTo(r.userID)
        }
    }
}

/** Swift `PokeKind` — 서버 원시값 → 갈래(모르면 normal). */
enum class PokeKind(val rawValue: String) {
    normal("normal"), ultra("ultra"), message("message");

    companion object {
        fun of(rawServerValue: String?): PokeKind = when (rawServerValue) {
            "ultra" -> ultra
            "message" -> message
            else -> normal
        }
    }
}

/** Swift `PokeSendResponse`(콕·메시지 보내기 응답 — status 만 필수). */
@Serializable(with = PokeSendResponse.Serializer::class)
data class PokeSendResponse(
    val status: String,
    val retryAfterSeconds: Long? = null,
    val resetAfterSeconds: Long? = null,
    val ultraRemaining: Long? = null,
    val ultraBalance: Long? = null,
    val ring: String? = null,
    val maxLength: Long? = null,
    /** send_message `ok` 에 서버가 실어 주는 저장된 행의 id(20261101131000 부터). null = 키 없는 옛 서버·찌르기 응답. */
    val messageId: String? = null,
    /** 그 행의 서버 `created_at`(글자 그대로). null = 옛 서버. */
    val createdAt: String? = null,
    /** 같은 `p_client_message_id` 가 이미 저장돼 있어 새로 넣지 않고 그 행을 돌려줬다. null 은 false 와 같다 — 진단용. */
    val duplicate: Boolean? = null,
    /** 서버가 저장한 본문(서버 정규화 뒤). null = 이 키를 안 싣는 응답(찌르기·로컬 즉답). */
    val body: String? = null,
    /** 〔판 16 다음 · 답장 계약 §1〕 ok · duplicate 응답의 원글 요약(답장이 아니면 null). 보낸 쪽 말풍선을 곧바로 그린다. */
    val replyTo: ChatReplyTo? = null,
) {
    val ultraRemainingForDisplay: Long? get() = ultraRemaining?.let { maxOf(0L, it) }
    val ultraBalanceForDisplay: Long? get() = (ultraBalance ?: ultraRemaining)?.let { maxOf(0L, it) }

    object Serializer : SwiftDecodableSerializer<PokeSendResponse>("PokeSendResponse") {
        override fun deserialize(decoder: Decoder): PokeSendResponse {
            val c = SwiftDecoding.keyed(decoder)
            return PokeSendResponse(
                status = c.string("status"),
                retryAfterSeconds = c.longIfPresent("retry_after_seconds"),
                resetAfterSeconds = c.longIfPresent("reset_after_seconds"),
                ultraRemaining = c.longIfPresent("ultra_remaining"),
                ultraBalance = c.longIfPresent("ultra_balance"),
                ring = c.stringIfPresent("ring"),
                // INV-SupabaseWorkModels-0f970b7f 이식: 이 줄을 빼고 키만 더하면 값은 영원히 null 이다.
                maxLength = c.longIfPresent("max_length"),
                // 같은 함정이 네 번 더 — send_message 의 서버 행 확정 키(main b291da45 무렵 · 20261101131000).
                messageId = c.stringIfPresent("message_id"),
                createdAt = c.stringIfPresent("created_at"),
                duplicate = c.boolIfPresent("duplicate"),
                body = c.stringIfPresent("body"),
                replyTo = c.lossy("reply_to", ChatReplyTo.serializer()),
            )
        }
    }
}

/** Swift `PokeSendOutcome`. */
sealed interface PokeSendOutcome {
    data object Ok : PokeSendOutcome
    data class Cooldown(val retryAfterSeconds: Long) : PokeSendOutcome
    data object NotWorking : PokeSendOutcome
    data object TargetNotWorking : PokeSendOutcome
    data class UltraUsedToday(val resetAfterSeconds: Long) : PokeSendOutcome
    data object TargetFocused : PokeSendOutcome
    data object TargetOnPhone : PokeSendOutcome
    data object Invalid : PokeSendOutcome
    /** **보낸 사람**이 집중 모드다(`sender_focused` — 서버 차단 20261108121000 · 11-03 운영 적용). 쓰기 전에 거절된다(몫·쿨타임·잔량 그대로). */
    data object SenderFocused : PokeSendOutcome

    companion object {
        fun of(response: PokeSendResponse): PokeSendOutcome = when (response.status) {
            "ok" -> Ok
            "cooldown" -> Cooldown(maxOf(1L, response.retryAfterSeconds ?: 60))
            "not_working" -> NotWorking
            "target_not_working" -> TargetNotWorking
            "ultra_used_today" -> UltraUsedToday(maxOf(1L, response.resetAfterSeconds ?: 3600))
            "target_focused" -> TargetFocused
            "target_on_phone" -> TargetOnPhone
            "sender_focused" -> SenderFocused
            else -> Invalid
        }
    }
}

/** Swift `TakenPokeRow`(take_pokes 응답 행 — 데스크톱 drain 이 받는다). */
@Serializable
data class TakenPokeRow(
    @SerialName("id") val id: String,
    @SerialName("from_user") val fromUser: String,
    @SerialName("from_display_name") val fromDisplayName: String,
    @SerialName("from_avatar_url") val fromAvatarUrl: String? = null,
    @SerialName("created_epoch") val createdEpoch: Long,
    @SerialName("kind") val kind: String? = null,
    @SerialName("body") val body: String? = null,
    @SerialName("from_character") val fromCharacter: String? = null,
    /**
     * 〔WP-20〕 그룹 알림 끄기(NT-02 · 계약 §3-7 `take_pokes` 〔유지+〕 · G05 `notify__quiet`) — Swift `TakenPokeRow.quiet`(공용 층 769d58ab)와 같은 칸.
     * 옛 서버는 키가 없고 legacy 는 false. 읽기만 한다(폰은 `take_pokes` 를 부르지 않는다 — 계약 §9).
     */
    @SerialName("quiet") val quiet: Boolean? = null,
)

// ---------------------------------------------------------------- 메시지

@Serializable
data class SendMessageRequest(
    @SerialName("p_to") val pTo: String,
    @SerialName("p_body") val pBody: String,
    /** 전송 멱등 키. **null 이면 키 자체가 빠진다** — 이 인자를 모르는 서버(20261101131000 적용 전)에 옛 두 키 모양 그대로 나간다. */
    @SerialName("p_client_message_id") val pClientMessageId: String? = null,
    /** 〔판 16 다음 · 답장 계약 §1〕 원글 id(uuid). **답장일 때만** 키를 싣는다 — null 이면 키째 빠져 보통 글은 예전과 같은 바이트다. */
    @SerialName("p_reply_to") val pReplyTo: String? = null,
)

// INV-SupabaseWorkModels-7b2172c0 이식: cooldown · target_outdated 갈래는 없다(죽은 가지 — 되살리면 화면에 카운트다운이 돌아온다).
/** Swift `MessageSendOutcome`. */
sealed interface MessageSendOutcome {
    data object Ok : MessageSendOutcome
    data object Invalid : MessageSendOutcome
    data object Blackout : MessageSendOutcome
    data object NotWorking : MessageSendOutcome
    data object NotText : MessageSendOutcome
    data object TooLong : MessageSendOutcome
    data object TargetFocused : MessageSendOutcome
    data object TargetNotWorking : MessageSendOutcome
    data object Flood : MessageSendOutcome
    /**
     * **보낸 사람**이 집중 모드다(2026-11-03 서버 차단 · `sender_focused`). 서버가 쓰기 전에 거절한다. 이 갈래를 모르는 옛 앱은 Invalid 로
     * 접어 "잠시 후 다시 시도"를 띄운다(다시 해도 계속 실패하는 거짓 안내 — 대표가 감수한 결정).
     */
    data object SenderFocused : MessageSendOutcome

    /** 〔판 10 · WP-11〕 **보낸 사람**(나)이 정지됐다(`suspended` — 두 모드, 계약 §2-1 SF-07 · G05). 받는 사람이 정지면 서버는 `invalid` 다. */
    data object Suspended : MessageSendOutcome

    /** 〔판 10 · WP-11〕 금칙어(`forbidden_word` — group 모드, 계약 §3-5 · SF-08). 고쳐서 다시 보내게 초안을 남긴다. */
    data object ForbiddenWord : MessageSendOutcome

    companion object {
        fun of(response: PokeSendResponse): MessageSendOutcome = when (response.status) {
            "ok" -> Ok
            "blackout" -> Blackout
            "not_working" -> NotWorking
            "not_text" -> NotText
            "too_long" -> TooLong
            "target_not_working" -> TargetNotWorking
            "target_focused" -> TargetFocused
            "flood" -> Flood
            "sender_focused" -> SenderFocused
            "suspended" -> Suspended
            "forbidden_word" -> ForbiddenWord
            else -> Invalid
        }
    }
}

@Serializable
data class MessageHistoryRequest(
    @SerialName("p_hours") val pHours: Long,
    @SerialName("p_limit") val pLimit: Long,
)

/** Swift `MessageHistoryRow`: Decodable, Equatable. */
@Serializable
data class MessageHistoryRow(
    @SerialName("id") val id: String,
    @SerialName("from_user") val fromUser: String? = null,
    @SerialName("to_user") val toUser: String? = null,
    @SerialName("body") val body: String? = null,
    @SerialName("created_at") val createdAt: String? = null,
    @SerialName("is_mine") val isMine: Boolean? = null,
    @SerialName("peer_user_id") val peerUserId: String? = null,
    @SerialName("peer_display_name") val peerDisplayName: String? = null,
    @SerialName("peer_avatar_url") val peerAvatarUrl: String? = null,
    @SerialName("created_epoch") val createdEpoch: Long? = null,
    /** 〔판 10 · WP-11〕 이 상대에게 새로 보낼 수 있나(계약 §13-7 — group 모드 줄만, 칸 없음 = 보낼 수 있음). */
    @SerialName("can_send") val canSend: Boolean? = null,
    /** 〔판 10 · WP-11〕 이 줄을 보낸 사람이 탈퇴했다(계약 §3-5 · MV-06 — 켜는 날 전에는 내지 않음). */
    @SerialName("from_deleted") val fromDeleted: Boolean? = null,
    /** 〔판 10 · WP-19〕 `peer_deleted`(그 줄의 상대가 더는 계정이 없다 — 내가 보낸 줄에도 붙는다, 계약 §13-7 G05). legacy 표 반환 함수는 false 로 싣는다. */
    @SerialName("peer_deleted") val peerDeleted: Boolean? = null,
)

// INV-SupabaseWorkModels-3666309f 이식: body 는 사람이 쓴 문장 — 로그·진단 글자로 흘리지 않는다(이 모듈엔 로그가 없다).
/** Swift `MessageHistoryEntry`(표시 한 줄). readByPeer 는 내 메시지에만, isUnread 는 받은 메시지에만. */
data class MessageHistoryEntry(
    val id: String,
    val peerUserID: String,
    val peerName: String,
    val peerAvatarURL: SwiftURL?,
    val body: String,
    val createdAt: SwiftDate,
    val isMine: Boolean,
    val readByPeer: Boolean? = null,
    val isUnread: Boolean? = null,
    /**
     * 맥 0.3.86 — 이 줄에 붙은 사진(Swift `MessagePhotoAttachment`). 서버 칸은 `message_page` 행에만 있고 Android 는 그 길을 부르지 않으므로
     * 언제나 null 이다(사진 메시지는 대체 문구로 보인다). 모델 모양만 맥 · 폰과 같게 둔다(골든 덤프 칸).
     */
    val photo: MessagePhotoAttachment? = null,
    /**
     * 〔판 10 · WP-11〕 서버 `can_send`(계약 §13-7 — group 모드 줄만 싣는다). null = 칸이 없다(legacy · 옛 서버 = 보낼 수 있음). 읽기만 판정은
     * 상대 줄 가운데 **가장 최근 줄**의 이 값이다(스토어 `MessagesReachRules`). 맨 끝에 둔다(기본값 — 기존 생성 호출부 그대로).
     */
    val canSend: Boolean? = null,
    /**
     * 〔판 10 · WP-11〕 이 줄을 보낸 사람이 탈퇴했다(`from_deleted` — MV-06). 상대가 탈퇴했다는 표시('탈퇴한 사용자' · 읽기만)의 재료.
     * 〔WP-20〕 Swift `MessageHistoryEntry.fromDeleted: Bool?` 와 같은 꼴 — 칸이 없으면 null(= 탈퇴 아님). 판정은 `== true`.
     */
    val fromDeleted: Boolean? = null,
    /** 〔판 10 · WP-19〕 이 줄의 상대가 탈퇴했다(`peer_deleted` — 내가 보낸 줄에도 붙는다). [fromDeleted] 와 같은 꼴(null = 칸 없음). */
    val peerDeleted: Boolean? = null,
    /** 〔판 16 다음 · 답장 계약 §2〕 답장이면 원글 요약(아니면 null — 옛 서버 · 보통 글 · 지운/가린 답장 글). `message_page` · `message_history_with_pokes` 줄만 싣는다. */
    val replyTo: ChatReplyTo? = null,
)

/** Swift `MessagePhotoAttachment`(맥 0.3.86 메시지 사진 — 경로 · 픽셀 크기). Android 판 8 은 만들지 않는다(모양만). */
data class MessagePhotoAttachment(val path: String, val width: Long, val height: Long)

// ---------------------------------------------------------------- 프로필 칸

/** Swift `ProfilePrivacyRow`: Decodable, Equatable. */
@Serializable
data class ProfilePrivacyRow(
    @SerialName("token_usage_public") val tokenUsagePublic: Boolean? = null,
    @SerialName("token_usage_collect") val tokenUsageCollect: Boolean? = null,
    @SerialName("focus_mode") val focusMode: Boolean? = null,
    @SerialName("minigame_public") val minigamePublic: Boolean? = null,
)

/** Swift `ProfilePrivacyUpdateRequest`: Encodable. */
@Serializable
data class ProfilePrivacyUpdateRequest(
    @SerialName("token_usage_public") val tokenUsagePublic: Boolean,
)

/** Swift `ProfileMiniGamePublicUpdateRequest`: Encodable. */
@Serializable
data class ProfileMiniGamePublicUpdateRequest(
    @SerialName("minigame_public") val minigamePublic: Boolean,
)

/** Swift `ProfileCenterRow`: Decodable, Equatable. */
@Serializable
data class ProfileCenterRow(
    @SerialName("center") val center: String? = null,
)

/** Swift `AppLatestRelease`: Decodable, Equatable, Sendable. */
@Serializable
data class AppLatestRelease(
    @SerialName("v") val v: Long? = null,
    @SerialName("version") val version: String? = null,
    @SerialName("build") val build: Long? = null,
    @SerialName("notes") val notes: List<String>? = null,
    @SerialName("published_at") val publishedAt: String? = null,
)

// INV-SupabaseWorkModels-0a4ac1a5 이식: profiles.center 의 갱신 요청 모델은 일부러 없다(읽기 ProfileCenterRow 만).
/** Swift `ProfileStatusMessageRow`(내 상태메시지 GET — 별도 GET 이다, 칸이 없는 서버에서 다른 요청을 죽이지 않게). */
@Serializable
data class ProfileStatusMessageRow(@SerialName("status_message") val statusMessage: String? = null)

/** Swift `SetStatusMessageRequest` — nil 이어도 키를 싣는다(`{"p_text": null}` = 지우기). */
@Serializable(with = SetStatusMessageRequest.Serializer::class)
data class SetStatusMessageRequest(val pText: String?) {
    object Serializer : KSerializer<SetStatusMessageRequest> {
        override val descriptor: SerialDescriptor = buildClassSerialDescriptor("SetStatusMessageRequest")
        override fun serialize(encoder: Encoder, value: SetStatusMessageRequest) {
            (encoder as JsonEncoder).encodeJsonElement(JsonObject(mapOf("p_text" to (value.pText?.let { JsonPrimitive(it) } ?: JsonNull))))
        }
        override fun deserialize(decoder: Decoder): SetStatusMessageRequest = throw UnsupportedOperationException("요청 본문은 읽지 않는다")
    }
}

@Serializable
data class SetStatusMessageResponse(
    @SerialName("status") val status: String,
    @SerialName("status_message") val statusMessage: String? = null,
    @SerialName("max_length") val maxLength: Long? = null,
)

/**
 * Swift `AppNotice`(app_current_notice) — id·title·body 를 앞뒤 공백 잘라 비면 디코드 실패, 링크 둘은 비면 null.
 * Swift CodingKey `linkURL = "linkUrl"` 은 convertFromSnakeCase 뒤 `link_url` 과 같은 칸이다.
 */
@Serializable(with = AppNotice.Serializer::class)
data class AppNotice(
    val id: String,
    val title: String,
    val body: String,
    val linkURL: String? = null,
    val linkLabel: String? = null,
) {
    object Serializer : SwiftDecodableSerializer<AppNotice>("AppNotice") {
        override fun deserialize(decoder: Decoder): AppNotice {
            val c = SwiftDecoding.keyed(decoder)
            val id = swiftTrim(c.string("id"))
            val title = swiftTrim(c.string("title"))
            val body = swiftTrim(c.string("body"))
            if (id.isEmpty() || title.isEmpty() || body.isEmpty()) {
                throw SwiftDecodingException(SwiftDecodingErrorKind.dataCorrupted, "${c.path}.id", "공지의 id·title·body 는 비면 안 된다")
            }
            return AppNotice(
                id = id, title = title, body = body,
                linkURL = c.stringIfPresent("link_url")?.let(::swiftTrim)?.ifEmpty { null },
                linkLabel = c.stringIfPresent("link_label")?.let(::swiftTrim)?.ifEmpty { null },
            )
        }
    }
}

/**
 * Swift `trimmingCharacters(in: .whitespacesAndNewlines)` 의 **명시 집합**(C§2.5 — Kotlin `trim()` 과 집합이 다를 수 있다):
 * Unicode White_Space 25자 + U+0085(NEL). Foundation `whitespacesAndNewlines` = Z* 범주 + 탭·줄바꿈 류.
 */
fun swiftTrim(s: String): String {
    var start = 0
    var end = s.length
    while (start < end && isSwiftWhitespaceOrNewline(s[start])) start++
    while (end > start && isSwiftWhitespaceOrNewline(s[end - 1])) end--
    return s.substring(start, end)
}

private fun isSwiftWhitespaceOrNewline(c: Char): Boolean = when (c.code) {
    0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0x85, 0xA0, 0x1680, in 0x2000..0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000 -> true
    else -> false
}

// ---------------------------------------------------------------- 별명

@Serializable
data class SetDisplayNameRequest(@SerialName("p_name") val pName: String)

@Serializable
data class DisplayNameChangeResponse(
    @SerialName("status") val status: String,
    @SerialName("display_name") val displayName: String? = null,
    @SerialName("retry_after_seconds") val retryAfterSeconds: Long? = null,
    @SerialName("max_length") val maxLength: Long? = null,
)

/**
 * Swift `DisplayNameChangeOutcome`. 쿨다운 기본 7일, 길이 기본 `displayNameMaxLength`(12).
 * 〔판 10 WP-04〕 group 모드의 `set_display_name` 이 더하는 상태값 둘(계약 §3-1 — 금칙어 · 사칭, 운영자 계정은 사칭 검사 제외)을 받는다.
 * legacy 서버는 이 둘을 내지 않으므로 옛 판과 같은 갈래로 산다.
 */
sealed interface DisplayNameChangeOutcome {
    data class Ok(val name: String) : DisplayNameChangeOutcome
    data object Unchanged : DisplayNameChangeOutcome
    data object Taken : DisplayNameChangeOutcome
    data class Cooldown(val retryAfterSeconds: Long) : DisplayNameChangeOutcome
    data class TooLong(val maxLength: Long) : DisplayNameChangeOutcome
    data object Empty : DisplayNameChangeOutcome

    /** 〔판 10〕 `forbidden_word` — 금칙어가 들어 있다(group 모드). */
    data object ForbiddenWord : DisplayNameChangeOutcome

    /** 〔판 10〕 `impersonation` — 운영자·공식 계정으로 오해할 수 있는 별명(group 모드). */
    data object Impersonation : DisplayNameChangeOutcome
    data object Invalid : DisplayNameChangeOutcome

    companion object {
        /** Swift `CheckCoreShared.displayNameMaxLength`(서버 set_display_name 의 max_len 과 같은 값). */
        const val displayNameMaxLength: Long = 12

        fun of(response: DisplayNameChangeResponse): DisplayNameChangeOutcome = when (response.status) {
            "ok" -> Ok(response.displayName ?: "")
            "unchanged" -> Unchanged
            "taken" -> Taken
            "cooldown" -> Cooldown(maxOf(1L, response.retryAfterSeconds ?: 604_800))
            "invalid_long" -> TooLong(maxOf(1L, response.maxLength ?: displayNameMaxLength))
            "invalid_empty" -> Empty
            "forbidden_word" -> ForbiddenWord
            "impersonation" -> Impersonation
            else -> Invalid
        }
    }
}

@Serializable
data class DisplayNameChangedAtRow(@SerialName("display_name_changed_at") val displayNameChangedAt: String? = null)
