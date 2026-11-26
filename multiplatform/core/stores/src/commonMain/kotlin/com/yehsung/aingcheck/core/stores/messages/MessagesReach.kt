// 계약: server-contract.md §13-7('1:1 can_send 를 싣는 함수') · §13-6 I(평평한 옛 응답 sender_*/peer_* — 키 그대로, 값만 null) · §13-6 A · §3-5
//       (app_user_directory team_ids · reach__peers · send_message / send_photo_message 상태값) · §2-1(reach__can · reach__peers · SF-07) · §0-5 ③ ·
//       checkcore-group-layer.md §3-7 · §5 · §8 · WBS WP-11 · 가정 A-12 · layout-B.md(메시지 탭) (g1)
//
// 〔판 10 · WP-11〕 1:1 메시지의 그룹 개편 규칙 — 순수 함수만(스토어 MessagesStore 가 재료를 넘기고, 화면은 스토어 값을 그린다).
//  ① 읽기만: 상대의 메시지 · 찌르기 줄 가운데 **서버가 칸을 실어 준 가장 최근 줄**의 `can_send`(같은 시각이면 메시지 줄 — 맥
//     `messagePeerReadOnlyBlock` 공용 층 0966faf9 와 같은 규칙). 그런 줄이 없거나 그 줄에 `can_send` 가 없으면 요약 줄 → group 모드에서 사람 명부에
//     없으면 못 보냄(보조 — 안드로이드만). legacy 는 판 9 그대로 — `can_send` 를 읽지 않는다(늘 보낼 수 있음).
//  ② 탈퇴한 사용자: 그 상대의 줄 하나라도 `from_deleted:true` 면 '탈퇴한 사용자' · 사진·캐릭터 없음 · 읽기만 · 차단 메뉴 없음(두 모드 — 서버가 켜는 날 전에는
//     싣지 않으므로 legacy 서버에서는 판 9 와 같다).
//  ③ 새 대화 시트(group): team_mine 순서로 그룹마다 절, 여러 그룹에 든 사람은 **처음 겹치는 그룹 절에만**(A-12). 절 안 순서 · 근무 칸 · 이름 찾기는 그대로.
//  ④ 보내기 막힘 사유 하나(정지 > 탈퇴 > 같은 그룹 아님) — 스토어 짝 게이트 셋(canSend · canSendSticker · canSendPhoto)과 화면 단추가 모두 이 값을 본다.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.core.wire.models.MessagePokeLogEntry
import com.yehsung.aingcheck.core.wire.models.PokeDirectoryEntry

/** 보내기 막힘 사유(집중 [MessagesFocusBlock] 과 따로 — 이것이 앞선다). 문장은 [notice] 하나다. */
@Suppress("EnumEntryName")
enum class MessagesSendBlock {
    /** 내가 정지된 계정이다(서버 문 `me.suspended` — 두 모드). */
    suspended,

    /** 상대가 탈퇴했다(`from_deleted`). */
    deletedPeer,

    /** group 모드에서 그 상대와 같은 그룹이 아니다(`can_send=false` 또는 칸 없고 명부에 없음). */
    notSameGroup,
    ;

    /** 입력줄(과 이모티콘 시트 · 사진 미리 보기) 위 한 줄. */
    val notice: String
        get() = when (this) {
            suspended -> MessageNoticeText.suspended
            deletedPeer -> MessagesReachText.deletedPeerLine
            notSameGroup -> MessagesReachText.notSameGroupLine
        }
}

/** 〔판 10 · WP-11〕 메시지 탭 그룹 개편 글자(해요체 — MessagesText · MessageNoticeText 와 같은 말투). */
object MessagesReachText {
    /** 탈퇴한 상대의 이름 자리(대화 목록 줄 · 대화 머리 · 신고 시트). 서버 대화방 `last.from_display_name` 과 같은 글자(§13-7). */
    const val deletedUser = "탈퇴한 사용자"

    /** 읽기만(같은 그룹 아님) — 입력칸 · 이모티콘 · 사진 단추를 끄고 이 한 줄. */
    const val notSameGroupLine = "같은 그룹이 아니라서 새 메시지를 보낼 수 없어요 · 지난 대화는 읽을 수 있어요"

    /** 탈퇴한 상대 — 같은 자리 한 줄. */
    const val deletedPeerLine = "탈퇴한 사용자에게는 보낼 수 없어요 · 지난 대화는 읽을 수 있어요"

    /** 대화 목록 줄 칩. */
    const val readOnlyChip = "읽기만"

    /** 그룹이 하나도 없는 사람(group 모드 개인)의 새 대화 시트. */
    const val personalDirectory = "그룹에 들어가면 대화할 사람이 보여요"

    /** 어느 내 그룹과도 겹치지 않는 줄(team_ids 를 모르는 서버 · 막 바뀐 소속)의 절 이름. */
    const val otherSection = "그 밖의 사람"

    /** 절 머리 "주말 스터디 · 6명"(사람 수 = 그 절에 보이는 사람). */
    fun sectionTitle(name: String, count: Int): String = "$name · ${count}명"
}

/** 새 대화 시트 한 절(group 모드). [teamID] null = 어느 내 그룹과도 겹치지 않은 사람들. */
data class MessagesDirectorySection(val teamID: String?, val name: String, val people: List<PokeDirectoryEntry>) {
    val title: String get() = MessagesReachText.sectionTitle(name, people.size)
}

object MessagesReachRules {
    /**
     * 읽기만 판정 재료 한 줄(메시지 · 찌르기 · 지난 쪽 줄 모두). [at] 은 1970 기준 초. [peerDeleted] null = 그 줄에 칸이 없다(〔골든 3부〕 맥처럼 '칸을 실은 줄'
     * 판정에 쓴다). [isPoke] = 찌르기 줄(같은 시각이면 메시지 줄이 이긴다).
     */
    data class Row(
        val peerID: String,
        val at: Double,
        val canSend: Boolean?,
        val fromDeleted: Boolean,
        val peerDeleted: Boolean? = null,
        val isPoke: Boolean = false,
    ) {
        /** 서버가 칸을 실어 준 줄인가(맥 `messagePeerReadOnlyBlock` 과 같은 판정 — `can_send` 나 `peer_deleted` 가 있다). 방금 보낸 줄 · take_pokes 로 받아 바로 넣은 줄 · 옛 서버 줄은 아니다. */
        val carriesFields: Boolean get() = canSend != null || peerDeleted != null
    }

    /**
     * 상대마다 **칸을 실은 가장 최근 줄**의 `can_send`(키 = 그런 줄이 있는 상대 · 값 null = 그 줄에 `can_send` 가 없음 — `peer_deleted` 만 실렸다).
     * 칸이 없는 줄은 건너뛴다. 같은 시각이면 메시지 줄이 찌르기 줄을 이기고, 같은 종류끼리는 뒤에 온 줄이 이긴다(맥 `messagePeerReadOnlyBlock`
     * — 공용 층 0966faf9: 메시지 · 찌르기 각각 `last(where:)` 를 구해 찌르기가 **더 나중**일 때만 찌르기). 한 응답 안의 값은 상대마다 같다 — 서버가
     * `reach__can` 을 한 번 센다 — 그래서 갈림은 다른 응답(지난 쪽 · 받아 넣은 줄)이 섞일 때만 난다.
     */
    fun latestCanSend(rows: Iterable<Row>): Map<String, Boolean?> {
        val latest = HashMap<String, Row>()
        val value = LinkedHashMap<String, Boolean?>()
        for (row in rows) {
            if (!row.carriesFields) continue
            val seen = latest[row.peerID]
            val wins = seen == null || row.at > seen.at || (row.at == seen.at && (!row.isPoke || seen.isPoke))
            if (wins) {
                latest[row.peerID] = row
                value[row.peerID] = row.canSend
            }
        }
        return value
    }

    /**
     * 줄 하나라도 `from_deleted`(그 상대가 보낸 줄에만 선다) 또는 `peer_deleted`(〔WP-19〕 그 줄의 상대가 탈퇴 — 내가 보낸 줄에도 선다, 계약 §13-7 G05)인
     * 상대. 두 칸 다 legacy 중립값은 false 라 판 9 판정이 흔들리지 않는다.
     * 〔골든 3부〕 맥은 칸을 실은 가장 최근 줄의 `peer_deleted` 를 본다 — 탈퇴는 되돌릴 수 없고 서버가 그 상대의 줄마다 같은 값을 실으므로 결과가 같다.
     * 여기서는 '하나라도'로 둔다(받은 때가 다른 응답 — 이력 · 지난 쪽 — 에 탈퇴 전 값이 섞여 있어도 탈퇴를 놓치지 않게).
     */
    fun deletedPeers(rows: Iterable<Row>): Set<String> = rows.filter { it.fromDeleted || it.peerDeleted == true }.mapTo(LinkedHashSet()) { it.peerID }

    /**
     * 탈퇴한 상대의 메시지 줄을 '탈퇴한 사용자' · 사진 없음으로 바꿔 쓴다. 줄마다 실린 서버 이름(탈퇴 뒤에는 폴백 '사용자')이 말풍선 소리 ·
     * 메시지 신고 시트로 새지 않게 — 대화 머리([MessagesStore.peerName]) · 목록 줄과 같은 이름이다.
     */
    fun asDeleted(entry: MessageEntry): MessageEntry =
        MessageEntry(entry.wire.copy(peerName = MessagesReachText.deletedUser, peerAvatarURL = null))

    /** 같은 일(찌르기 줄 — "○○님이 콕 찔렀어요" 의 주어 · 목록 미리 보기 · 찌르기만 있는 줄의 이름 · 사진). */
    fun asDeleted(entry: MessagePokeLogEntry): MessagePokeLogEntry =
        entry.copy(peerName = MessagesReachText.deletedUser, peerAvatarURL = null)

    /** [deleted] 에 든 상대의 찌르기 줄만 [asDeleted] 로(없으면 같은 목록 그대로). */
    fun namingDeleted(pokes: List<MessagePokeLogEntry>, deleted: Set<String>): List<MessagePokeLogEntry> =
        if (deleted.isEmpty() || pokes.none { it.peerUserID in deleted }) pokes
        else pokes.map { if (it.peerUserID in deleted) asDeleted(it) else it }

    /**
     * 그 상대에게 **새로** 보낼 수 있나(읽기만이 아닌가).
     * - legacy: 늘 true(판 9 — `can_send` 를 읽지 않는다).
     * - group: 가장 최근 줄의 `can_send` 가 있으면 그 값. 없으면(줄이 없거나 칸이 없음) 요약 줄의 값([summaryCanSend]). 그것도 없으면 사람 명부 보조 —
     *   명부를 받았고([inDirectory] != null) 그 사람이 없으면 false(group 명부 = reach__peers — 그룹 밖은 '없는 사람'). 명부를 모르면 true(서버가 판정).
     */
    fun canReach(isGroupMode: Boolean, latestCanSend: Boolean?, summaryCanSend: Boolean?, inDirectory: Boolean?): Boolean {
        if (!isGroupMode) return true
        latestCanSend?.let { return it }
        summaryCanSend?.let { return it }
        return inDirectory != false
    }

    /** 막힘 사유 하나(정지 > 탈퇴 > 같은 그룹 아님). null = 막지 않는다(집중은 따로 — [MessagesFocusRules.block]). */
    fun sendBlock(suspended: Boolean, peerDeleted: Boolean, reachable: Boolean): MessagesSendBlock? = when {
        suspended -> MessagesSendBlock.suspended
        peerDeleted -> MessagesSendBlock.deletedPeer
        !reachable -> MessagesSendBlock.notSameGroup
        else -> null
    }
}

/** 새 대화 시트 묶기(group 모드 — A-12). */
object MessagesDirectoryGrouping {
    /**
     * [people](이미 정렬 · 칸 · 이름 찾기를 지난 목록 — 순서 그대로)을 [groups](team_mine 순서)의 절로 나눈다. 한 사람은 **처음 겹치는 그룹 절에만** 선다.
     * 어느 내 그룹과도 겹치지 않는 사람은 맨 끝 [MessagesReachText.otherSection] 절. 빈 절은 세우지 않는다. 그룹 이름이 없으면 '이름 없는 그룹'.
     */
    fun sections(people: List<PokeDirectoryEntry>, groups: List<GroupSummary>, unnamed: String): List<MessagesDirectorySection> {
        if (people.isEmpty()) return emptyList()
        val order = groups.map { it.teamId.lowercase() }
        val buckets = LinkedHashMap<String, MutableList<PokeDirectoryEntry>>()
        val others = ArrayList<PokeDirectoryEntry>()
        for (person in people) {
            val mine = person.teamIDs.toSet()
            val first = order.firstOrNull { it in mine }
            if (first == null) others += person else buckets.getOrPut(first) { ArrayList() } += person
        }
        val sections = ArrayList<MessagesDirectorySection>()
        for (group in groups) {
            val key = group.teamId.lowercase()
            val members = buckets.remove(key) ?: continue
            sections += MessagesDirectorySection(group.teamId, group.name?.takeIf { it.isNotEmpty() } ?: unnamed, members)
        }
        if (others.isNotEmpty()) sections += MessagesDirectorySection(null, MessagesReachText.otherSection, others)
        return sections
    }
}
