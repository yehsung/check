// 계약: .claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md §1(키 표) · §2-2 · §3-1(상태값 차례) · 대표 결정 #d_3wiDGkXmO7pY
// 〔판 13 · 반응〕 그룹 대화방 · 1:1 메시지 이모지 반응의 키 표 · 누르기 규칙 · 글자(순수). 세 기기 가운데 안드로이드가 먼저 — 맥 · 아이폰은
// .claude/chat-asks-1206/android-reactions-done.md 의 글자 표를 그대로 옮긴다.
package com.yehsung.aingcheck.core.rules.text

import com.yehsung.aingcheck.core.wire.models.ChatReaction
import com.yehsung.aingcheck.core.wire.models.RPCStatus

/**
 * 반응 여섯(서버는 영문 키만 쥔다 — 그림은 이 표 한 곳). 차례 = 칩 차례 = 고르개 차례(서버도 이 차례로 준다).
 * **하트는 U+2764 U+FE0F 두 글자** — FE0F 가 빠지면 몇몇 글꼴에서 검은 글자 하트로 보인다. 피부색 바꾸기 없음.
 * 키를 바꾸지 말고 더하기만 한다(옛 앱은 모르는 키를 그리지 않는다).
 */
enum class ChatReactionKind(val key: String, val emoji: String, val label: String) {
    ThumbsUp("thumbs_up", "👍", "좋아요"),
    Heart("heart", "❤️", "하트"),
    Laugh("laugh", "😂", "웃음"),
    Wow("wow", "😮", "놀람"),
    Sad("sad", "😢", "슬픔"),
    Check("check", "✅", "확인"),
    ;

    companion object {
        fun of(key: String?): ChatReactionKind? = entries.firstOrNull { it.key == key }
    }
}

/** 칩 하나의 그릴 값(아는 키 · 수 1 이상만). */
data class ChatReactionChip(val kind: ChatReactionKind, val count: Long, val mine: Boolean)

/** 한 번 누름의 요청(`p_key` · `p_on`)과 바로 칠할 값. */
data class ChatReactionTap(val key: String, val on: Boolean, val optimistic: List<ChatReaction>)

/** 반응 결과가 화면에 남기는 것. */
data class ChatReactionEffect(
    /** 화면 아래 한 줄(null = 성공 · 조용히). */
    val notice: String?,
    /** 반응 문을 닫는다(이번 실행 동안 칩 누르기 · [반응 달기]를 숨긴다) — `not_enabled` · 함수 없음(404). */
    val closesDoor: Boolean = false,
    /** 그룹을 나갔다(`not_member`) — 방을 닫는다(그룹 대화방만). */
    val closesRoom: Boolean = false,
)

object ChatReactionRules {
    /** 그릴 칩 — 모르는 키 · 수 0 이하는 뺀다. 같은 키가 둘 오면 앞의 것. 차례는 서버 차례(= 표 차례) 그대로. */
    fun chips(reactions: List<ChatReaction>): List<ChatReactionChip> {
        val seen = HashSet<String>()
        return reactions.mapNotNull { r ->
            val kind = ChatReactionKind.of(r.key) ?: return@mapNotNull null
            if (r.count <= 0 || !seen.add(r.key)) return@mapNotNull null
            ChatReactionChip(kind, r.count, r.mine)
        }
    }

    /** 지금 내 반응 키(없으면 null). 한 사람이 한 글에 하나다. */
    fun mineKey(reactions: List<ChatReaction>): String? = reactions.firstOrNull { it.mine && it.count > 0 }?.key

    /**
     * [key] 를 눌렀다(칩 · 고르개 같은 규칙 — 계약 §2-2 앱 동작):
     *  · 내 반응이 이 키면 → `p_on:false`(뗌) · 수 1 빼고 0 이면 칩을 지운다.
     *  · 아니면 → `p_on:true` — 앞의 내 반응(다른 키)은 1 빼고, 이 키는 1 더한다(없던 칩이면 표 차례 자리에 새로).
     */
    fun tap(reactions: List<ChatReaction>, key: String): ChatReactionTap {
        val mine = mineKey(reactions)
        if (mine == key) {
            val next = reactions.mapNotNull { r ->
                if (r.key != key) r else (r.count - 1).takeIf { it > 0 }?.let { ChatReaction(r.key, it, false) }
            }
            return ChatReactionTap(key, on = false, optimistic = next)
        }
        val cleared = reactions.mapNotNull { r ->
            if (r.key != mine || mine == null) r else (r.count - 1).takeIf { it > 0 }?.let { ChatReaction(r.key, it, false) }
        }
        val next = if (cleared.any { it.key == key }) {
            cleared.map { if (it.key == key) ChatReaction(it.key, it.count + 1, true) else it }
        } else {
            (cleared + ChatReaction(key, 1, true)).sortedBy { r -> ChatReactionKind.of(r.key)?.ordinal ?: Int.MAX_VALUE }
        }
        return ChatReactionTap(key, on = true, optimistic = next)
    }

    /**
     * `team_chat_react` · `message_react` 의 답 → 화면 효과. [response] null = 함수 없는 서버(404) → 문을 닫는다(조용히가 아니라 한 줄).
     * [on] 은 문구를 가른다(달기 · 지우기).
     */
    fun effect(status: String?, on: Boolean, serverMissing: Boolean = false, retryAfterSeconds: Long? = null): ChatReactionEffect {
        if (serverMissing) return ChatReactionEffect(ChatReactionText.closed, closesDoor = true)
        return when (status) {
            RPCStatus.ok -> ChatReactionEffect(null)
            RPCStatus.notEnabled -> ChatReactionEffect(ChatReactionText.closed, closesDoor = true)
            RPCStatus.notMember -> ChatReactionEffect(TeamChatText.closedNotMember, closesRoom = true)
            RPCStatus.suspended -> ChatReactionEffect(MessageNoticeText.suspended)
            RPCStatus.blackout -> ChatReactionEffect(MessageNoticeText.blackout)
            RPCStatus.notFound -> ChatReactionEffect(ChatReactionText.notFound)
            RPCStatus.flood -> ChatReactionEffect(ChatReactionText.flood)
            else -> ChatReactionEffect(if (on) ChatReactionText.failedOn else ChatReactionText.failedOff)
        }
    }
}

/** 반응 글자(세 기기 같은 글자 — 안드로이드에서 정한 값). */
object ChatReactionText {
    /** 말풍선 메뉴 · 글 도구 막대 · TalkBack 동작 — 고르개를 연다. */
    const val addAction = "반응 달기"

    /** 칩 누르기 동작 이름(내 반응이 이 칩일 때). */
    const val removeAction = "반응 지우기"

    /** 칩 길게 누르기 동작 이름(그룹만 — 1:1 은 둘뿐이라 없음). */
    const val peopleAction = "누른 사람 보기"

    /** 고르개 제목(TalkBack 이 처음 읽는다). */
    const val pickerTitle = "반응 고르기"

    /** 누른 사람 시트 제목. */
    const val peopleTitle = "반응한 사람"
    const val peopleLoading = "불러오는 중"
    const val peopleFailed = "누른 사람을 불러오지 못했어요"
    const val peopleRetry = "다시 불러오기"

    /** 시트 묶음 머리: '❤️ 하트 3명'. */
    fun peopleHeader(kind: ChatReactionKind, count: Long): String = "${kind.emoji} ${kind.label} ${count}명"

    /** 시트 묶음에 이름이 덜 왔을 때(서버는 키마다 100명까지): '외 N명'. */
    fun peopleMore(rest: Long): String = "외 ${rest}명"

    /** 칩 읽어 주기: '하트 3명' · 내가 눌렀으면 '하트 3명, 나도 누름'. */
    fun chipAccessibility(chip: ChatReactionChip): String =
        "${chip.kind.label} ${chip.count}명" + if (chip.mine) ", 나도 누름" else ""

    /** 고르개 칸 읽어 주기: '하트' · 내 반응이면 '하트, 내 반응'. */
    fun pickerAccessibility(kind: ChatReactionKind, mine: Boolean): String = kind.label + if (mine) ", 내 반응" else ""

    /** 말풍선 줄 읽어 주기 꼬리(칩이 있을 때): '반응 하트 3명, 좋아요 1명'. */
    fun rowAccessibilityTail(chips: List<ChatReactionChip>): String? =
        chips.takeIf { it.isNotEmpty() }?.joinToString(", ", prefix = "반응 ") { chipAccessibility(it) }

    const val closed = "지금은 반응을 달 수 없어요"
    const val notFound = "찾을 수 없는 글이에요"
    const val flood = "반응을 너무 자주 눌렀어요 · 잠시 뒤 다시 해 주세요"
    const val failedOn = "반응을 달지 못했어요 · 잠시 뒤 다시 해 주세요"
    const val failedOff = "반응을 지우지 못했어요 · 잠시 뒤 다시 해 주세요"
}
