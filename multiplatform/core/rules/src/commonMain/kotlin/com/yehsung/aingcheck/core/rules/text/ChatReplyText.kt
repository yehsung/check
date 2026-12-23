// 원본: 아이폰 Sources/CheckCore/ChatReplyText.swift @ f8d26f93b(ios-1027) — 글 대조표 .claude/mobile-dev-1217/reply-1218/STRINGS-reply.md
// 〔판 16 다음 · 답장하기 · 대표 #d_dOJcVk1DWG3P "카톡식(말풍선 안에 원래 글)"〕 세 기기 같은 글 · 같은 판정.
// 문: `features.chat_reply`(그룹 모드 ∧ `app_config.chat_reply_on`) — 참일 때만 [답장] 메뉴 · 띠. 받은 답장(`reply_to`)은 문과 상관없이 그린다.
package com.yehsung.aingcheck.core.rules.text

import com.yehsung.aingcheck.core.wire.models.ChatReplyKind
import com.yehsung.aingcheck.core.wire.models.ChatReplyTo

/** 답장 글(아이폰 `ChatReplyText` 와 같은 글자). */
object ChatReplyText {
    /** 메뉴 카드 맨 위 줄 · 화면 읽기 동작. */
    const val action = "답장"
    /** 띠 ✕ 화면 읽기. */
    const val cancel = "답장 그만두기"
    /** 원글이 사라짐(`gone`). */
    const val gone = "지난 메시지예요"
    /** 원글이 사진이고 설명이 없다. */
    const val photo = "사진"
    /** 원글이 내 글이다(`mine` — 지금 보는 사람 기준). */
    const val toMe = "나에게 답장"
    /** 원글 쓴 사람의 이름이 없다(탈퇴). */
    const val deletedName = "탈퇴한 사용자"
    /** `reply_unavailable` — 원래 글에 답할 수 없다(글은 보내지 않았다 · 띠를 거두고 쓴 글은 그대로). */
    const val unavailable = "원래 글에 답할 수 없어요"
    /** 화면 읽기 동작 — 원글로 올라가기. */
    const val jumpAction = "원래 글 보기"

    /** 라벨 — 늘 **원글 쓴 사람** 기준: 내 글 '나에게 답장' · 남 '○○님에게 답장' · 이름 없음 '탈퇴한 사용자에게 답장'. */
    fun label(mine: Boolean, name: String?): String {
        if (mine) return toMe
        val trimmed = name?.let(TextScalars::trimmingWhitespacesAndNewlines).orEmpty()
        return if (trimmed.isEmpty()) "${deletedName}에게 답장" else "${trimmed}님에게 답장"
    }

    fun label(reply: ChatReplyTo): String = label(reply.mine, reply.name)

    /** 원글 한 줄: gone → '지난 메시지예요' · 사진 → 설명 또는 '사진' · 그 밖 → 한 줄로 줄인 미리보기(비었으면 '지난 메시지예요'). */
    fun preview(reply: ChatReplyTo): String {
        if (reply.gone) return gone
        val text = reply.preview?.let(ChatReplyRules::oneLine)?.takeIf { it.isNotEmpty() }
        if (reply.kind == ChatReplyKind.photo) return text ?: photo
        return text ?: gone
    }

    /** 화면 읽기 앞머리 '○○님에게 답장, 원글 한 줄' — 말풍선 줄 라벨이 이 뒤에 답장 글을 잇는다. */
    fun spoken(reply: ChatReplyTo): String = "${label(reply)}, ${preview(reply)}"
}

/** 답장 판정(순수 — 세 기기 같다). */
object ChatReplyRules {
    /** 서버가 원글 미리보기를 자르는 길이 · 기기가 쥔 원글로 짓는 요약도 같은 길이. */
    const val previewLimit = 80
    /** 원글로 올라가려고 앞 쪽을 더 불러오는 상한 — 0(계약 §2 '목록에 없으면 움직이지 않는다. 더 불러오기는 하지 않는다'). */
    const val jumpPageLimit = 0
    /** 원글을 밝히는 시간(초). */
    const val highlightSeconds = 1.0
    /** 보내기 상태값 — 원글에 답할 수 없다(글은 들어가지 않았다). */
    const val unavailableStatus = "reply_unavailable"

    /** [답장]을 세울 글: 문이 열렸다 · 서버에 닿은 글 · 지운 글 자리표가 아니다 · 가린 글이 아니다. */
    fun canReply(gateOpen: Boolean, delivered: Boolean, isPlaceholder: Boolean, isHidden: Boolean = false): Boolean =
        gateOpen && delivered && !isPlaceholder && !isHidden

    /**
     * 한 줄로 — 줄바꿈 · 겹친 빈칸을 한 칸으로 줄이고 앞뒤를 걷는다(아이폰 `split(whereSeparator: isWhitespace || isNewline)` · 서버 미리보기와 같은 규칙).
     * 빈칸 판정은 기기마다 같은 번들 표(TextScalars — JDK · ART 판에 기대지 않는다).
     */
    fun oneLine(text: String): String {
        val cps = text.codePointArray()
        val words = mutableListOf<String>()
        var start = -1
        for (i in cps.indices) {
            val blank = TextScalars.isWhiteSpaceProperty(cps[i]) || TextScalars.inWhitespacesAndNewlines(cps[i])
            if (blank) {
                if (start >= 0) words += stringFromCodePoints(cps, start, i)
                start = -1
            } else if (start < 0) {
                start = i
            }
        }
        if (start >= 0) words += stringFromCodePoints(cps, start, cps.size)
        return words.joinToString(" ")
    }

    /** 기기가 쥔 원글로 짓는 요약 — 띠와 보내는 중 말풍선에 쓴다(서버 값과 같은 모양 · 글). 보낸 뒤에는 서버가 준 값이 이긴다. */
    fun quote(messageID: String, userID: String?, name: String?, mine: Boolean, body: String, hasPhoto: Boolean): ChatReplyTo {
        val line = oneLine(body)
        val trimmed = TextScalars.trimmingWhitespacesAndNewlines(body)
        return when {
            hasPhoto -> ChatReplyTo(messageID, userID, name, mine, ChatReplyKind.photo, line.takeIf { it.isNotEmpty() }?.take(previewLimit))
            AingSticker.parse(trimmed) != null -> ChatReplyTo(messageID, userID, name, mine, ChatReplyKind.sticker, AingStickerText.preview(trimmed))
            else -> ChatReplyTo(messageID, userID, name, mine, ChatReplyKind.text, line.take(previewLimit))
        }
    }

    fun isUnavailable(status: String?): Boolean = status == unavailableStatus
}
