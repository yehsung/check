// 원본: 없음 — 〔판 14 · A48 · #d_cE8xEARbAKGx · 운영 #d_cT61l3wPIo3I(스위치 꺼짐으로 운영)〕 내 주간 목표 시간. 안드로이드가 먼저 — 아이폰 · 맥이 같은 판정을 옮긴다.
// 계약(정본): .claude/feature-survey-1206/server/A48-personal-weekly-goal-contract.md(12-08) 2절 · 7절 '앱 몫'.
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.text.WireScalars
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

/**
 * `my_weekly_goal` · `my_weekly_goal_set` 와이어와 판정.
 *
 * - 스위치(`app_config.personal_weekly_goal_on`)는 `my_weekly_goal.enabled` 로만 내려온다. 꺼져 있으면 서버의 `effective` 가 내 목표를 건너뛰므로
 *   **고리는 늘 `effective`**(출시 빌드) — 꺼진 동안은 지금 규칙(고른 그룹 → 처음 든 그룹 → 없음)과 같다. 디버그 빌드의 '켠 뒤 미리 보기'만 `effective_when_on`.
 * - 목표는 1~168 정수(그룹 목표와 같은 범위). 범위 밖 · 모르는 `source` 는 '목표 없음'으로 읽는다(60 · 1 로 채우지 않는다).
 */
object WeeklyGoalWire {
    const val goalPath = "/rest/v1/rpc/my_weekly_goal"
    const val setPath = "/rest/v1/rpc/my_weekly_goal_set"

    /** 정할 수 있는 시간(서버 · 그룹 목표와 같은 1~168). */
    val hoursRange: IntRange = 1..168

    fun goal(response: MyWeeklyGoalResponse): MyWeeklyGoalOutcome = when (response.status) {
        "ok" -> MyWeeklyGoalOutcome.Ok(
            MyWeeklyGoal(
                enabled = response.enabled == true,
                goalHours = response.goalHours?.takeIf { it in hoursRange },
                effective = pick(response.effective),
                effectiveWhenOn = pick(response.effectiveWhenOn),
                groupCount = response.groups?.size ?: 0,
            ),
        )
        "unauthorized" -> MyWeeklyGoalOutcome.Unauthorized
        else -> MyWeeklyGoalOutcome.Unknown(response.status)
    }

    /** `effective` · `effective_when_on` 한 칸. 시간이 없거나 범위 밖이면 '없음'(고리 안 그림). 그룹이 아니면 그룹 칸은 비운다. */
    fun pick(row: WeeklyGoalPickRow?): WeeklyGoalPick {
        val source = WeeklyGoalSource.of(row?.source)
        val hours = row?.goalHours?.takeIf { it in hoursRange }
        if (row == null || source == WeeklyGoalSource.None || hours == null) return WeeklyGoalPick.none
        if (source == WeeklyGoalSource.Personal) return WeeklyGoalPick(WeeklyGoalSource.Personal, hours, null, null, false)
        return WeeklyGoalPick(
            source = WeeklyGoalSource.Group,
            goalHours = hours,
            teamID = row.teamId?.let(WireScalars::trimWhitespace)?.ifEmpty { null },
            teamName = row.teamName,
            nameHidden = row.nameHidden == true,
        )
    }

    fun set(response: WeeklyGoalSetResponse): WeeklyGoalSetOutcome = when (response.status) {
        "ok" -> WeeklyGoalSetOutcome.Ok(response.goalHours?.takeIf { it in hoursRange })
        "invalid" -> WeeklyGoalSetOutcome.Invalid
        "unauthorized" -> WeeklyGoalSetOutcome.Unauthorized
        else -> WeeklyGoalSetOutcome.Unknown(response.status)
    }
}

/** 고리 목표의 출처 — 서버 어휘 셋뿐. 모르는 값은 [None]. */
enum class WeeklyGoalSource(val rawValue: String) {
    Personal("personal"),
    Group("group"),
    None("none"),
    ;

    companion object {
        fun of(raw: String?): WeeklyGoalSource = entries.firstOrNull { it.rawValue == raw } ?: None
    }
}

/** 고리 · 위젯이 쓸 목표 하나(`effective` 꼴). [None] 이면 [goalHours] 는 null — 고리 · 퍼센트 · '목표의 N%' 를 그리지 않는다. */
data class WeeklyGoalPick(
    val source: WeeklyGoalSource,
    val goalHours: Int?,
    val teamID: String?,
    val teamName: String?,
    val nameHidden: Boolean,
) {
    companion object {
        val none = WeeklyGoalPick(WeeklyGoalSource.None, null, null, null, false)
    }
}

/** 고리 목표 한 칸. [hours] null = 고리 · 퍼센트 · '목표의 N%' 없음. [source] 가 personal 이면 머리글 "내 목표 · 주 N시간" · 그룹 연필 숨김. */
data class RingGoal(val hours: Int?, val source: WeeklyGoalSource)

/** `my_weekly_goal` ok 한 벌에서 앱이 쓰는 칸(셈 칸은 안드로이드가 `my_work_state` 로 이미 받는다 — 같은 값이라 여기서 읽지 않는다). */
data class MyWeeklyGoal(
    /** 서버 스위치. false 면 출시 빌드는 설정 줄을 숨긴다. */
    val enabled: Boolean,
    /** 내 목표(없으면 null). 스위치와 상관없이 내려온다 — 설정 화면이 그린다. */
    val goalHours: Int?,
    val effective: WeeklyGoalPick,
    val effectiveWhenOn: WeeklyGoalPick,
    val groupCount: Int,
)

sealed interface MyWeeklyGoalOutcome {
    data class Ok(val goal: MyWeeklyGoal) : MyWeeklyGoalOutcome
    data object Unauthorized : MyWeeklyGoalOutcome
    data class Unknown(val status: String?) : MyWeeklyGoalOutcome
}

sealed interface WeeklyGoalSetOutcome {
    /** 저장됨 — [goalHours] null 이면 비움(목표 없음). */
    data class Ok(val goalHours: Int?) : WeeklyGoalSetOutcome
    data object Invalid : WeeklyGoalSetOutcome
    data object Unauthorized : WeeklyGoalSetOutcome
    data class Unknown(val status: String?) : WeeklyGoalSetOutcome
}

/** 판정(세 기기 같은 답). */
object WeeklyGoalRules {
    /** 고리에 쓸 목표 — 출시 빌드는 늘 `effective`, 디버그 빌드의 '켠 뒤 미리 보기'([preview])만 `effective_when_on`. */
    fun ringPick(goal: MyWeeklyGoal, preview: Boolean): WeeklyGoalPick = if (preview) goal.effectiveWhenOn else goal.effective

    /**
     * '지금' 탭 고리 · 위젯 목표(세 기기 같은 표 — android-v14-a48-done.md).
     *
     * | 내 주간 목표 응답 | 고리 |
     * |---|---|
     * | 못 받음(받기 전 · 함수 없음 · 실패) | 지금 규칙 — 고른 그룹 목표([groupGoalHours]), 없으면 고리 없음 |
     * | 스위치 꺼짐 · 미리 보기 아님(출시 빌드) | 지금 규칙 그대로(서버 `effective` 도 같은 답이지만, 꺼진 동안은 응답을 아예 쓰지 않아 지금과 한 글자도 안 바뀐다) |
     * | personal | 내 목표 |
     * | group | 고른 그룹 목표(그룹 연필로 막 고친 값이 먼저 보이게 소속 값) · 소속을 아직 모르면 응답의 그룹 목표 |
     * | none | 고리 없음(60 · 1 로 채우지 않는다) |
     */
    fun ringGoal(goal: MyWeeklyGoal?, preview: Boolean, groupGoalHours: Int?): RingGoal {
        val today = RingGoal(groupGoalHours, if (groupGoalHours != null) WeeklyGoalSource.Group else WeeklyGoalSource.None)
        if (goal == null || !(goal.enabled || preview)) return today
        val pick = ringPick(goal, preview)
        return when (pick.source) {
            WeeklyGoalSource.Personal -> RingGoal(pick.goalHours, WeeklyGoalSource.Personal)
            WeeklyGoalSource.Group -> RingGoal(groupGoalHours ?: pick.goalHours, WeeklyGoalSource.Group)
            WeeklyGoalSource.None -> RingGoal(null, WeeklyGoalSource.None)
        }
    }

    /** 설정의 '내 주간 목표' 줄 — 받았고 스위치가 켜졌거나 디버그 미리 보기일 때만. 받기 전 · 함수 없음(되돌린 서버) · 꺼짐(출시 빌드)은 숨김. */
    fun showsSettingsRow(goal: MyWeeklyGoal?, preview: Boolean): Boolean = goal != null && (goal.enabled || preview)

    /** 설정 줄 오른쪽 값: `주 30시간` · 없으면 `없음`. */
    fun rowValue(goal: MyWeeklyGoal): String = goal.goalHours?.let(WeeklyGoalText::hours) ?: WeeklyGoalText.none

    /** 처음 열 때 고르개에 놓을 값 — 내 목표, 없으면 지금 고리의 그룹 목표, 그것도 없으면 40. 사용자가 [저장]을 누르기 전엔 서버에 쓰지 않는다. */
    fun suggestedHours(goal: MyWeeklyGoal?): Int =
        goal?.goalHours ?: goal?.effective?.takeIf { it.source == WeeklyGoalSource.Group }?.goalHours ?: SUGGESTED_DEFAULT

    const val SUGGESTED_DEFAULT = 40
}

/** 글(세 기기 같은 글). */
object WeeklyGoalText {
    const val sectionTitle = "주간 목표"
    const val rowTitle = "내 주간 목표"
    const val none = "없음"
    fun hours(hours: Int): String = "주 ${hours}시간"
    const val screenTitle = rowTitle
    const val lede = "그룹 목표와 따로 한 주에 일할 시간을 정해요. 정하면 '지금' 탭 고리가 이 목표를 따라요. 다른 사람에게는 보이지 않아요."
    const val stepperLabel = "한 주에"
    const val noGoalLine = "지금은 내 목표가 없어요. 그룹 목표가 있으면 그 목표로 고리를 그려요."
    const val save = "저장"
    const val clear = "내 목표 없애기"
    const val saved = "저장했어요."
    const val cleared = "내 목표를 없앴어요."
    const val invalid = "1시간에서 168시간 사이로 정해 주세요."
    const val failed = "목표를 저장하지 못했어요. 잠시 뒤 다시 해 주세요."

    /** '지금' 탭 고리 머리(내 목표일 때). 그룹 목표는 지금 글("주말 스터디 목표 · 1인당 주 20시간") 그대로. */
    fun personalCaption(hours: Int): String = "내 목표 · 주 ${hours}시간"

    /** 디버그 빌드에서 스위치가 꺼져 있을 때 설정 화면 맨 위 한 줄(출시 빌드에는 나오지 않는다). */
    const val previewLine = "디버그 빌드 미리 보기 — 서버 스위치가 꺼져 있어 사용자에게는 아직 안 보여요."
}

// ---------------------------------------------------------------- 요청 · 응답

/** `my_weekly_goal` 본문 — 고른 그룹이 없으면 `{}`(SwiftJson `explicitNulls = false`). */
@Serializable
data class MyWeeklyGoalRequest(@SerialName("p_team_id") val teamID: String? = null)

/** `my_weekly_goal_set` 본문 — **`p_hours` 를 늘 싣는다**(비우기는 JSON null — 키를 빼면 PostgREST 가 함수를 못 찾는다, 404 PGRST202). */
@Serializable(with = WeeklyGoalSetRequest.Serializer::class)
data class WeeklyGoalSetRequest(val hours: Int?) {
    object Serializer : KSerializer<WeeklyGoalSetRequest> {
        override val descriptor: SerialDescriptor = buildClassSerialDescriptor("WeeklyGoalSetRequest")
        override fun serialize(encoder: Encoder, value: WeeklyGoalSetRequest) {
            (encoder as JsonEncoder).encodeJsonElement(JsonObject(mapOf("p_hours" to (value.hours?.let { JsonPrimitive(it) } ?: JsonNull))))
        }
        override fun deserialize(decoder: Decoder): WeeklyGoalSetRequest = throw UnsupportedOperationException("요청 본문은 읽지 않는다")
    }
}

@Serializable
data class MyWeeklyGoalResponse(
    @SerialName("status") val status: String? = null,
    @SerialName("enabled") val enabled: Boolean? = null,
    @SerialName("goal_hours") val goalHours: Int? = null,
    @SerialName("goal_updated_at") val goalUpdatedAt: String? = null,
    @SerialName("effective") val effective: WeeklyGoalPickRow? = null,
    @SerialName("effective_when_on") val effectiveWhenOn: WeeklyGoalPickRow? = null,
    @SerialName("groups") val groups: List<WeeklyGoalGroupRow>? = null,
)

/** `groups[]` 한 줄 — 앱은 지금 개수만 쓴다(그룹 이름 · 목표는 소속 · 고리 응답에서). */
@Serializable
data class WeeklyGoalGroupRow(
    @SerialName("team_id") val teamId: String? = null,
    @SerialName("weekly_goal_hours") val weeklyGoalHours: Int? = null,
)

@Serializable
data class WeeklyGoalPickRow(
    @SerialName("source") val source: String? = null,
    @SerialName("goal_hours") val goalHours: Int? = null,
    @SerialName("team_id") val teamId: String? = null,
    @SerialName("team_name") val teamName: String? = null,
    @SerialName("name_hidden") val nameHidden: Boolean? = null,
)

@Serializable
data class WeeklyGoalSetResponse(
    @SerialName("status") val status: String? = null,
    @SerialName("goal_hours") val goalHours: Int? = null,
    @SerialName("updated_at") val updatedAt: String? = null,
)
