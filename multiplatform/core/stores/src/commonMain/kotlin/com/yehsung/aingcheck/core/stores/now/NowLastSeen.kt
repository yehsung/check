// 원본: Sources/CheckMobileKit/Now/NowLastSeen.swift @ b7889f9cc(아이폰 1.0.32)
package com.yehsung.aingcheck.core.stores.now

import com.yehsung.aingcheck.core.stores.notice.AppNoticeCard
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.TeamWeeklyGoal
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

// 〔판 22 · 대표 #d_k4xs0wi71Lmo "마지막 값을 먼저 보이기"〕 마지막에 본 '지금' 한 벌 — 켜자마자 이것을 그리고, 서버가 답하면 새 값으로 바뀐다.
//
// 규칙
// - **화면만 읽는다.** `membership` · `teamMembers` · `teamFetchedAt` · `myWork` 같은 서버 값 자리에 넣지 않는다(메시지 · 위젯 · 근무 단추가 그 값을
//   서버의 답으로 읽는다). 위젯 파일을 돌려 쓰지도 않는다 — 그룹 카드가 없고 쓰는 때가 다르다.
// - 앱 전용 파일 하나([NowLastSeenStorage]). 대화 글 · 이메일 · 근무 중인 사람 명단은 담지 않는다.
// - 쓰는 때: 새로고침이 끝까지 된 뒤 · 근무 상태가 바뀐 순간 · 앱이 뒤로 갈 때(받은 값만 — NowStore.saveLastSeen).
// - 지우는 때: 위젯 파일을 지우는 바로 그 자리(세션 `onLocalUserDataCleared` — 로그아웃 · 만료 · 계정 삭제). 읽을 때도 사람 id 가 다르면 버린다.
// - 어제 값을 오늘 것처럼 보이지 않는다([NowWorkLook.saved] — 한국 날 · 주 경계).

/** 앱 전용 파일 하나(조립이 자리를 넘긴다 — 없으면 이 기능이 없는 조립: Windows · 앞 시험들). */
interface NowLastSeenStorage {
    fun read(): String?

    /** 못 쓰면 던져도 된다 — 다음 실행이 앞 값을 보일 뿐이라 화면에 알리지 않는다. */
    fun write(text: String)
    fun remove()
}

/** 시각은 모두 epoch 초. */
@Serializable
data class NowLastSeen(
    val version: Int = CURRENT_VERSION,
    val userID: String,
    val savedAt: Double,
    /** 마지막에 보인 칸 구성([GROUP] · [SOLO] · [LEGACY]) — 자리를 잡을 때 쓴다. */
    val layout: String,
    val work: Work,
    val group: Group? = null,
    val solo: Solo? = null,
    val notice: Notice? = null,
    /** 그때 들은 최신 빌드('새 버전' 줄 자리). */
    val latestBuild: Long? = null,
    /** [집중] 단추가 서 있었나. */
    val showsFocus: Boolean = true,
) {
    /** 내 카드. */
    @Serializable
    data class Work(
        val working: Boolean,
        val stale: Boolean,
        val sessionStartedAt: Double? = null,
        val todaySeconds: Int,
        val weekSeconds: Int,
        val goalHours: Int,
        val hasGoal: Boolean,
        val goalCaption: String? = null,
        val canEditGoal: Boolean,
        val origin: String,
    )

    @Serializable
    data class Face(val id: String, val name: String, val avatarURL: String? = null, val character: String? = null)

    /** 고른 그룹 카드. [workingCount] null = 그때도 몰랐다. */
    @Serializable
    data class Group(
        val id: String,
        val name: String? = null,
        val photoPath: String? = null,
        val visibility: String? = null,
        val memberCount: Long? = null,
        val adminManaged: Boolean = false,
        val averageSeconds: Int? = null,
        val showsInvite: Boolean = false,
        val showsChat: Boolean = false,
        val workingCount: Int? = null,
        val faces: List<Face> = emptyList(),
        /** 근무 중 줄을 받은 시각('12분 전'의 기준). */
        val boardAt: Double,
    )

    /** 그룹 없는 사람 카드('혼자서도 돼요')의 칸 구성. */
    @Serializable
    data class Solo(val pendingLine: String? = null)

    /** 맨 위에 보이던 운영자 공지. */
    @Serializable
    data class Notice(
        val id: String,
        val title: String,
        val body: String,
        val linkURL: String? = null,
        val linkLabel: String? = null,
        val teamIDs: List<String> = emptyList(),
    ) {
        fun card() = AppNoticeCard(id, title, body, linkURL, linkLabel, teamIDs)

        companion object {
            fun of(card: AppNoticeCard) = Notice(card.id, card.title, card.body, card.linkURL, card.linkLabel, card.teamIDs)
        }
    }

    companion object {
        const val CURRENT_VERSION = 1
        const val GROUP = "group"
        const val SOLO = "solo"
        const val LEGACY = "legacy"
    }
}

object NowLastSeenCodec {
    /** 파일 이름(앱 전용 폴더 안 — 아이폰 `now-last-seen.json` 과 같은 이름). */
    const val FILE_NAME: String = "now-last-seen.json"

    private val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    }

    fun encode(seen: NowLastSeen): String = json.encodeToString(NowLastSeen.serializer(), seen)

    /** 못 읽음 · 옛 꼴 · **다른 사람의 것**이면 null. */
    fun decode(text: String?, userID: String?): NowLastSeen? {
        if (text == null || userID.isNullOrEmpty()) return null
        val seen = try {
            json.decodeFromString(NowLastSeen.serializer(), text)
        } catch (_: IllegalArgumentException) {
            return null
        }
        return seen.takeIf { it.version == NowLastSeen.CURRENT_VERSION && it.userID == userID }
    }
}

object NowLastSeenRules {
    fun isSameDay(a: SwiftDate, b: SwiftDate): Boolean = TeamWeeklyGoal.koreanDayStart(a) == TeamWeeklyGoal.koreanDayStart(b)

    fun isSameWeek(a: SwiftDate, b: SwiftDate): Boolean = TeamWeeklyGoal.koreanWeekStart(a) == TeamWeeklyGoal.koreanWeekStart(b)

    /** 그룹 카드 근무 줄 "5명 근무 중 · 12분 전". null = 자리만(날이 바뀜 · 모름 · 0명 — 서버가 답하기 전에 '아무도 없어요'라고 하지 않는다). */
    fun workingLine(group: NowLastSeen.Group?, now: SwiftDate): String? {
        val count = group?.workingCount ?: return null
        val at = SwiftDate(group.boardAt)
        if (count <= 0 || !isSameDay(at, now)) return null
        return "${NowText.groupWorkingCount(count)} · ${ago(at, now)}"
    }

    fun ago(date: SwiftDate, now: SwiftDate): String {
        val minutes = maxOf(0, now.timeIntervalSince(date).toInt()) / 60
        if (minutes < 1) return "방금"
        return if (minutes < 60) "${minutes}분 전" else "${minutes / 60}시간 전"
    }
}

/** 내 카드 한 장을 어떻게 그릴지 — 서버 값([isLive]) · 마지막 값 · 자리만. */
data class NowWorkLook(
    val card: NowMyCard,
    /** 근무 상태를 아는가(모르면 상태 글은 자리만 · 단추는 흐린 [근무 시작]). */
    val knowsState: Boolean,
    /** 숫자를 아는가(모르면 카드 몸 전체가 자리만). */
    val knowsNumbers: Boolean,
    val isLive: Boolean,
    val goalCaption: String?,
    val canEditGoal: Boolean,
) {
    companion object {
        /** 저장한 것이 없다 — 진짜 글과 같은 모양을 가려서 자리만 잡는다. */
        val placeholder = NowWorkLook(
            NowMyCard(false, false, null, 0, 0, TeamWeeklyGoal.defaultGoalHours.toInt()),
            knowsState = false, knowsNumbers = false, isLive = false, goalCaption = null, canEditGoal = false,
        )

        /** 마지막 값 → 지금 보일 카드. 초는 세지 않는다. 날이 바뀌었으면 오늘 0 · 상태 모름, 주가 바뀌었으면 이번 주도 0. */
        fun saved(seen: NowLastSeen, now: SwiftDate): NowWorkLook {
            val work = seen.work
            val savedAt = SwiftDate(seen.savedAt)
            val sameDay = NowLastSeenRules.isSameDay(savedAt, now)
            val working = sameDay && work.working
            val card = NowMyCard(
                isWorking = working,
                isStale = working && work.stale,
                sessionStartedAt = if (working) work.sessionStartedAt?.let(::SwiftDate) else null,
                todaySeconds = if (sameDay) work.todaySeconds else 0,
                weekSeconds = if (NowLastSeenRules.isSameWeek(savedAt, now)) work.weekSeconds else 0,
                goalHours = work.goalHours,
                origin = if (working) NowWorkOrigin.entries.firstOrNull { it.rawValue == work.origin } ?: NowWorkOrigin.unknown else NowWorkOrigin.unknown,
                hasGoal = work.hasGoal,
            )
            return NowWorkLook(card, knowsState = sameDay, knowsNumbers = true, isLive = false, goalCaption = work.goalCaption, canEditGoal = work.canEditGoal)
        }
    }
}

/** 서버가 답하기 전의 그룹 카드 한 장(마지막 값 · 자리만). 안 눌린다 — 나온 그룹일 수 있다. */
data class NowSavedGroupLook(
    val teamID: String,
    val name: String,
    val photoPath: String?,
    val visibility: String?,
    val adminManaged: Boolean,
    val memberCount: Long?,
    val averageSeconds: Int?,
    val showsInvite: Boolean,
    val showsChat: Boolean,
    /** '5명 근무 중 · 12분 전'. null = 자리만. */
    val workingLine: String?,
    val faces: List<NowLastSeen.Face>,
    /** 이름도 모른다 — 카드 전체가 자리만. */
    val isPlaceholder: Boolean,
) {
    companion object {
        val placeholder = NowSavedGroupLook("", "그룹 이름", null, null, false, 10, null, showsInvite = true, showsChat = true, workingLine = null, faces = emptyList(), isPlaceholder = true)

        fun saved(group: NowLastSeen.Group, now: SwiftDate): NowSavedGroupLook {
            val line = NowLastSeenRules.workingLine(group, now)
            return NowSavedGroupLook(
                teamID = group.id, name = group.name?.takeIf { it.isNotEmpty() } ?: NowText.unnamedGroup, photoPath = group.photoPath, visibility = group.visibility,
                adminManaged = group.adminManaged, memberCount = group.memberCount,
                averageSeconds = group.averageSeconds?.takeIf { NowLastSeenRules.isSameWeek(SwiftDate(group.boardAt), now) },
                showsInvite = group.showsInvite, showsChat = group.showsChat, workingLine = line,
                faces = if (line == null) emptyList() else group.faces, isPlaceholder = false,
            )
        }
    }
}

/** 그룹 카드 자리(서버가 소속을 답하기 전). */
sealed interface NowSavedArea {
    data class Group(val look: NowSavedGroupLook) : NowSavedArea
    data class Solo(val solo: NowLastSeen.Solo) : NowSavedArea
}

/** 맨 위 운영자 공지 한 장 — [isLive] 가 아니면 마지막에 보이던 것(닫을 수 없는 채로 자리만 지킨다). */
data class NowNoticeLook(val card: AppNoticeCard, val isLive: Boolean)
