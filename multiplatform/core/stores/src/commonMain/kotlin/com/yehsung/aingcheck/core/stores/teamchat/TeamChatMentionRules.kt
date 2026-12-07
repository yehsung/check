// 계약: .claude/chat-asks-1206/server/MENTION-contract.md(서버 안정화 12-06 · 운영 12-06 02:43) · 대표 결재 #d_KTgASmLvh9MM "추천안대로 만들기"
//       (그룹 대화방만 · 방 알림을 꺼 둬도 불린 사람에게 알림 · @모두 없음 · 한 글에 10명까지).
// 〔판 13 · 멘션〕 그룹 대화방 '@이름' 부르기의 순수 규칙 — 입력칸 '@검색어' 찾기 · 고르기 목록 거르기 · 고른 이름 넣기 · 보낼 id 고르기 ·
// 서버가 준 본문 자리(UTF-16)를 말풍선이 그린 글자 자리로 옮기기. 스토어 · 화면 · 시험이 같은 답을 낸다. 맥 · 아이폰에는 아직 없다(안드로이드 먼저).
package com.yehsung.aingcheck.core.stores.teamchat

import com.yehsung.aingcheck.core.wire.models.GroupBoardMember
import com.yehsung.aingcheck.core.wire.models.GroupChatMention

/** 말풍선이 그린 글자 위의 부른 자리 `[start, end)`(그린 글 기준 — 이모티콘 폴백 · 서식 기호를 지난 뒤). */
data class TeamChatMention(val userID: String, val start: Int, val end: Int)

/** 입력칸 커서 앞 '@검색어'. [start] = '@' 자리 · [end] = 커서 · [text] = '@' 뒤 글자(빈 글자면 '@' 만 친 것). */
data class TeamChatMentionQuery(val start: Int, val end: Int, val text: String)

/** 고르기 목록 한 줄(team_status_board 의 그룹원). */
data class TeamChatMentionCandidate(val userID: String, val name: String, val avatarURL: String?, val character: String?)

/** 고른 사람 — 초안과 함께 쥔다. [name] 은 고를 때 넣은 별명 그대로(보낼 때 그 `@별명` 글자가 남았는지 본다). */
data class TeamChatPickedMention(val userID: String, val name: String)

object TeamChatMentionRules {
    /** 한 글에 부를 수 있는 사람 수(서로 다른 id — 서버 `too_many_mentions` · `max_mentions: 10`). 앱이 고르기를 막는다. */
    const val maxMentions = 10

    /** '@' 뒤 검색어 상한(UTF-16) — 이보다 길면 부르는 중이 아니다(별명은 이보다 짧다 · 띄어쓰기가 든 별명도 있어 공백에서 끊지 않는다). */
    const val maxQueryLength = 24

    /**
     * 커서([cursor]) 앞 '@검색어'. 커서에서 거꾸로 '@' 를 찾되 줄바꿈 · [maxQueryLength] 를 넘으면 없다. '@' 바로 앞이 글자 · 숫자면(메일 주소
     * `a@b.com` 꼴) 부르는 중이 아니다. 한글 조합 중인 글자도 칸 글자에 들어 있으므로 그대로 검색어가 된다.
     */
    fun activeQuery(text: String, cursor: Int): TeamChatMentionQuery? {
        if (cursor < 0 || cursor > text.length) return null
        var i = cursor - 1
        while (i >= 0 && cursor - i - 1 <= maxQueryLength) {
            val ch = text[i]
            if (ch == '\n' || ch == '\r') return null
            if (ch == '@') {
                val before = text.getOrNull(i - 1)
                if (before != null && before.isLetterOrDigit()) return null
                return TeamChatMentionQuery(i, cursor, text.substring(i + 1, cursor))
            }
            i--
        }
        return null
    }

    /**
     * 고르기 목록(계약 §5): 그룹원 가운데 나 · 내가 차단한 사람([excluded] — 소문자 id) · 별명 없는 사람을 빼고, [query] 를 별명에 품은 사람(대소문자
     * 무시). 별명이 검색어로 **시작하는** 사람이 먼저, 그 안은 [members] 순서(team_status_board 순서). 빈 검색어면 모두. '@모두'는 없다.
     */
    fun candidates(members: List<GroupBoardMember>, me: String?, excluded: Set<String>, query: String): List<TeamChatMentionCandidate> {
        val mine = me?.trim()?.lowercase()
        val needle = query.lowercase()
        val seen = HashSet<String>()
        val pool = members.mapNotNull { m ->
            val id = m.userId.trim().lowercase()
            val name = m.displayName?.takeIf { it.isNotBlank() } ?: return@mapNotNull null
            if (id.isEmpty() || id == mine || id in excluded || !seen.add(id)) return@mapNotNull null
            if (needle.isNotEmpty() && !name.lowercase().contains(needle)) return@mapNotNull null
            TeamChatMentionCandidate(id, name, m.avatarUrl, m.character)
        }
        if (needle.isEmpty()) return pool
        val (starts, others) = pool.partition { it.name.lowercase().startsWith(needle) }
        return starts + others
    }

    /**
     * 고른 이름 넣기: '@검색어'([query])를 `@별명 ` 으로 바꾸고 커서를 그 뒤에 둔다. 바로 뒤가 이미 띄어쓰기면 한 칸을 더 넣지 않고 그 칸 뒤로 간다.
     * 돌려주는 값 = (새 글, 새 커서).
     */
    fun insert(text: String, query: TeamChatMentionQuery, name: String): Pair<String, Int> {
        val start = query.start.coerceIn(0, text.length)
        val end = query.end.coerceIn(start, text.length)
        val spaceFollows = text.getOrNull(end) == ' '
        val token = "@$name" + if (spaceFollows) "" else " "
        val next = text.substring(0, start) + token + text.substring(end)
        return next to (start + token.length + if (spaceFollows) 1 else 0)
    }

    /**
     * 보낼 `p_mentions`(계약 §1): 고른 사람 가운데 그 `@별명` 글자가 [body](보낼 본문)에 아직 남은 사람만, 고른 차례 · 겹침 없이 · [maxMentions] 까지.
     * 손으로 친 '@이름'(고르지 않은 것)은 싣지 않는다 — 글자로만 간다.
     */
    fun mentionsToSend(body: String, picked: List<TeamChatPickedMention>): List<String> =
        picked.asSequence()
            .filter { it.name.isNotEmpty() && body.contains("@" + it.name) }
            .map { it.userID.trim().lowercase() }
            .filter { it.isNotEmpty() }
            .distinct()
            .take(maxMentions)
            .toList()

    /** 이 사람을 더 고를 수 있는가 — 이미 글에 남은 사람이면 늘 되고(수가 늘지 않는다), 아니면 남은 사람이 [maxMentions] 보다 적을 때만. */
    fun canPick(body: String, picked: List<TeamChatPickedMention>, userID: String): Boolean {
        val present = mentionsToSend(body, picked)
        return userID.trim().lowercase() in present || present.size < maxMentions
    }

    /**
     * 서버 자리(본문 UTF-16) 가운데 쓸 수 있는 것: 본문 안 · 길이 > 0 · '@' 로 시작 · 앞 자리와 겹치지 않음. start 차례로 돌려준다(계약 §2 — 맞지 않는
     * 조각은 칠하지 않는다).
     */
    fun validRanges(body: String, mentions: List<GroupChatMention>): List<GroupChatMention> {
        var lastEnd = 0
        return mentions.sortedBy { it.start }.filter { m ->
            val ok = m.start >= 0 && m.length > 0 && m.start.toLong() + m.length <= body.length && body[m.start] == '@' && m.start >= lastEnd &&
                m.userId.isNotBlank()
            if (ok) lastEnd = m.start + m.length
            ok
        }
    }

    /**
     * 본문 자리 → 그린 글자 자리. 그린 글이 본문과 같으면(대부분 — 서식 · 이모티콘 없는 글) 자리 그대로. 다르면(굵게 · 제목 · `[글](주소)` · 이모티콘 폴백)
     * 부른 글자(`@별명`)를 본문에서 몇 번째로 나오는지 세어 그린 글의 같은 번째에 둔다 — 그 글자가 본문과 그린 글에 **같은 수만큼** 있을 때만(바꿈이
     * 그 글자를 지우거나 늘렸으면 엉뚱한 자리를 칠하지 않게 버린다). 겹치는 자리는 버린다.
     */
    fun drawnRanges(body: String, drawn: String, mentions: List<GroupChatMention>): List<TeamChatMention> {
        val valid = validRanges(body, mentions)
        if (valid.isEmpty()) return emptyList()
        if (drawn == body) return valid.map { TeamChatMention(it.userId.trim().lowercase(), it.start, it.start + it.length) }
        val out = ArrayList<TeamChatMention>()
        var lastEnd = 0
        for (m in valid) {
            val token = body.substring(m.start, m.start + m.length)
            val inBody = occurrences(body, token)
            val inDrawn = occurrences(drawn, token)
            if (inBody.size != inDrawn.size) continue
            val nth = inBody.indexOf(m.start)
            if (nth < 0) continue
            val start = inDrawn[nth]
            if (start < lastEnd) continue
            out += TeamChatMention(m.userId.trim().lowercase(), start, start + token.length)
            lastEnd = start + token.length
        }
        return out
    }

    /** [text] 안 [token] 이 시작하는 자리 모두(겹침 포함 — 본문과 그린 글을 같은 잣대로 센다). */
    private fun occurrences(text: String, token: String): List<Int> {
        val out = ArrayList<Int>()
        var from = 0
        while (true) {
            val at = text.indexOf(token, from)
            if (at < 0) return out
            out += at
            from = at + 1
        }
    }
}
