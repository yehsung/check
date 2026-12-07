// 원본: Sources/CheckMobileKit/Me/MeDailyMissionViews.swift:1-121 @ 1b8260d (122– 는 `#if os(iOS)` 화면 — W4-c)
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.rules.achievements.AchievementStatus
import com.yehsung.aingcheck.core.rules.achievements.DailyMissionStatus
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText

// 「일일 미션」 절(폰 1.0.13 — 서버 v0.3.64 `daily` · 맥 MissionPanel 의 일일 묶음 미러). 사용자 결정(2026-10-22): 미니게임·멀티 6개 각각
// 하루 1회 플레이 = 루비 5, **자정(KST)까지 안 받으면 사라진다**. 자리: 「이번 주 근무」 카드 **위**.
//  ① 제목 · 보상 · 순서는 서버 글자. ② 버튼 · 연출은 누적과 같은 부품(화면 갈래). ③ 그리는 값은 **순수 값**(이 파일) — 화면은 배치만.
//  ④ 날을 넘긴 줄에는 [받기]가 없다(코어 rows(serverNowMs)). ⑤ 일일의 떠 있음 · 실패는 누적과 따로 센다(장부가 두 벌).

/**
 * 일일 미션 절의 상태 — **갈래는 둘뿐**이다. 일일은 누적과 **같은 응답**으로 오고 그 전에는 이 서버에 일일이 있는지조차 모른다 —
 * 자리를 미리 잡으면 옛 서버에서 빈 카드가 섰다가 사라진다.
 */
sealed interface MeDailyMissionSection {
    data object Hidden : MeDailyMissionSection

    /** 줄(sort 순 — 코어가 정렬) + 지금 받을 수 있는 줄의 수 · 루비 합(**날을 넘긴 줄은 빠진 뒤**). */
    data class Loaded(
        override val rows: List<DailyMissionStatus.Mission>,
        override val claimableCount: Int,
        override val claimableRuby: Long,
    ) : MeDailyMissionSection

    /** 그려지는 줄(안 그리면 빈 목록). */
    val rows: List<DailyMissionStatus.Mission> get() = emptyList()

    /** 머리 오른쪽 "받을 보상 N개" · 탭 배지가 세는 수. */
    val claimableCount: Int get() = 0
    val claimableRuby: Long get() = 0

    /**
     * 머리에 [모두 받기]를 세우는가 — 받을 것이 **둘 이상**일 때만(하나뿐이면 그 줄 [받기]와 같은 일을 하는 버튼이 둘이 된다 —
     * 누적 미션 머리와 같은 규칙 · 맥 0.3.87 `MissionClaimAllOffer` 와 같은 문턱). 폰 1.0.19 a3d734c5 · 안드로이드 판 9.
     */
    val showsClaimAll: Boolean get() = claimableCount > 1

    companion object {
        /** 응답의 `daily` 와 **서버 시각 추정값**에서 고른다(날이 끝났으면 코어가 줄을 새 날의 모양으로 바꿔 준다). */
        fun make(daily: DailyMissionStatus?, serverNowMs: Long?): MeDailyMissionSection {
            if (daily == null) return Hidden
            val rows = daily.rows(serverNowMs)
            if (rows.isEmpty()) return Hidden
            val claimable = rows.filter { it.isClaimable }
            return Loaded(rows, claimable.size, claimable.sumOf { it.row.reward })
        }
    }
}

/**
 * 일일 줄 하나에 **실제로 그려지는 것**(순수). 세 상태: 진행 중 → 보상 칩 "+5" + 진행 "0/1" · 받을 수 있음 → [받기 +5](칩은 감춘다) ·
 * 받음 → 보상 칩 + "받음".
 */
data class MeDailyMissionRowContent(
    /** SF Symbol 이름(`MeText.dailyMissionIcon` — Android 는 ui SfSymbols 표가 잇는다). */
    val icon: String,
    val title: String,
    /** 보상 칩 글자("+5"). [받기] 가 서는 줄에서는 null. */
    val rewardChip: String?,
    /** [받기] 금액. null 이면 버튼이 없다(미달성 · 받음 · 날을 넘긴 줄). */
    val claimAmount: Long?,
    /** 진행 숫자("0/1"). 받을 수 있거나 받은 줄에서는 null. */
    val progress: String?,
    val claimedMark: String?,
    /** 보조 문장 — 서버 글자, 받기가 실패했으면 그 줄 안의 실패 문장. 빈 글자면 안 그린다([MeText.dailyMissionCaption]). */
    val caption: String,
    val showsFailure: Boolean,
    val fraction: Double,
    val isClaimed: Boolean,
    val accessibilityLabel: String,
    /** 〔판 14 · CONTRACT-GGL §7〕 내 그룹이 막은 게임의 줄 — 아이콘 자리에 자물쇠, 보조 문장 = 까닭, [받기] 없음. */
    val locked: Boolean = false,
) {
    /** 막대 아래 줄에 그릴 것이 있는가. 보조 문장이 비고 오른쪽 값도 없는 줄(받을 수 있는 큐브 줄)은 빈 줄을 세우지 않는다. */
    val showsCaptionLine: Boolean get() = caption.isNotEmpty() || progress != null || claimedMark != null

    companion object {
        /**
         * [failed] = 이 줄의 마지막 받기가 실패했는가. **[받기] 가 선 줄에서만** 실패를 말한다. [rummyPlayable] = 이 앱에서 큐브를 할 수 있다([MeLinks.rummyPlayable]).
         * [reversiPlayable] = 이 앱에서 아잉 뒤집기를 할 수 있다([MeLinks.reversiPlayable] — 리버시 줄의 '맥에서' 꼬리를 비운다).
         */
        fun make(
            mission: DailyMissionStatus.Mission,
            failed: Boolean = false,
            rummyPlayable: Boolean = false,
            reversiPlayable: Boolean = false,
            /** 이 앱에서 1:1 길건너를 할 수 있다(판 8 — [MeLinks.crossyDuelPlayable]). 그 줄의 '맥에서' 꼬리를 비운다. */
            crossyDuelPlayable: Boolean = false,
            /** 이 앱에서 1:1 알까기를 할 수 있다(판 8). */
            alkkagiPlayable: Boolean = false,
            /** 이 앱에서 아잉 마작을 할 수 있다(판 8). */
            mahjongPlayable: Boolean = false,
            /** 이 앱에서 아잉 줄다리기를 할 수 있다. */
            tugPlayable: Boolean = false,
            /** 이 앱에서 아잉 윷놀이를 할 수 있다. */
            yutPlayable: Boolean = false,
            /** 〔판 14〕 막힌 줄의 까닭(내 `blocked_games` 의 그룹 이름 — 모르면 [GameBlockText.blockedFallback]). 막히지 않은 줄에는 쓰지 않는다. */
            blockReason: String? = null,
        ): MeDailyMissionRowContent {
            val row = mission.row
            val state = row.state
            // 막힌 줄: 받은 줄(막히기 전에 받음)은 그대로 '받음'. 나머지는 잠긴 채로 — 진행은 그대로 보이고 [받기]는 없다(§7).
            if (mission.blocked && state != AchievementStatus.RowState.claimed) {
                val reason = blockReason ?: GameBlockText.blockedFallback
                return MeDailyMissionRowContent(
                    icon = MeText.lockedMissionIcon,
                    title = row.title,
                    rewardChip = MeText.missionReward(row.reward),
                    claimAmount = null,
                    progress = MeText.missionProgress(row),
                    claimedMark = null,
                    caption = reason,
                    showsFailure = false,
                    fraction = row.fraction,
                    isClaimed = false,
                    accessibilityLabel = "${row.title}, ${MeText.missionProgress(row)}, $reason",
                    locked = true,
                )
            }
            val showsFailure = state == AchievementStatus.RowState.claimable && failed
            return MeDailyMissionRowContent(
                icon = MeText.dailyMissionIcon(mission.game),
                title = row.title,
                rewardChip = if (state == AchievementStatus.RowState.claimable) null else MeText.missionReward(row.reward),
                claimAmount = if (state == AchievementStatus.RowState.claimable) row.reward else null,
                progress = if (state == AchievementStatus.RowState.inProgress) MeText.missionProgress(row) else null,
                claimedMark = if (state == AchievementStatus.RowState.claimed) MeText.claimedMark else null,
                caption = when {
                    showsFailure -> MeText.claimFailed
                    rummyPlayable && mission.game == "rummy" -> MeText.dailyMissionCaption(mission.game, row.detail)
                    reversiPlayable && mission.game == MeText.GAME_REVERSI -> MeText.dailyMissionCaption(mission.game, row.detail, reversiPlayable = true)
                    crossyDuelPlayable && mission.game == MeText.GAME_CROSSY_DUEL -> MeText.dailyMissionCaption(mission.game, row.detail, crossyDuelPlayable = true)
                    alkkagiPlayable && mission.game == MeText.GAME_ALKKAGI -> MeText.dailyMissionCaption(mission.game, row.detail, alkkagiPlayable = true)
                    mahjongPlayable && mission.game == MeText.GAME_MAHJONG -> MeText.dailyMissionCaption(mission.game, row.detail, mahjongPlayable = true)
                    tugPlayable && mission.game == MeText.GAME_TUG -> MeText.dailyMissionCaption(mission.game, row.detail, tugPlayable = true)
                    yutPlayable && mission.game == MeText.GAME_YUT -> MeText.dailyMissionCaption(mission.game, row.detail, yutPlayable = true)
                    else -> row.detail
                },
                showsFailure = showsFailure,
                fraction = row.fraction,
                isClaimed = state == AchievementStatus.RowState.claimed,
                accessibilityLabel = MeText.missionAccessibility(row),
            )
        }
    }
}
