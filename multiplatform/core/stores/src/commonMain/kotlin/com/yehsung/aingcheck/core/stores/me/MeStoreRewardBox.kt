// 원본: Sources/CheckMobileKit/Me/MeStoreRewardBox.swift @ f4f3281ee(폰 1.0.32)
//
// 받을 보상을 미션 화면 맨 위에 모으기(판 22 · 대표 #d_zQiE4fInhgTI "받을 보상만 위로 모으기").
// 맨 위 한 칸이 네 묶음(이벤트 · 일일 · 이번 주 근무 · 누적)의 받을 것을 모두 모은다. 받는 단추는 **여기에만** 있다 — 아래 묶음의 다 채운 줄은
// 제자리에 남고 보상 글만 보인다. 보상 · 조건 · 서버는 그대로다.
//  · 수는 탭 배지와 같은 값([missionClaimableCount]).
//  · 줄: 캐릭터는 하나에 한 줄, 루비는 모두 합쳐 한 줄(맨 아래).
//  · [모두 받기]는 줄이 둘 이상일 때만. 차례 = 일일(자정에 사라진다) → 이번 주 근무 → 누적 루비 → 캐릭터 → 이벤트. 하나가 안 돼도 이어 간다.
//  · 받는 동안 낱낱의 연출 · 진동 · 상점 읽기를 모았다가([MeStore.rewardTally]) 끝나고 한 번만 낸다.
package com.yehsung.aingcheck.core.stores.me

import kotlinx.coroutines.Job

/** 맨 위 칸에 그릴 것. */
data class MeRewardBox(val count: Int, val characters: List<Character>, val ruby: Ruby?) {
    enum class Source { achievement, event }

    data class Character(val source: Source, val key: String, val characterID: String, val missionTitle: String) {
        val id: String get() = "$source-$key"
    }

    /** [total] 받을 루비 합 — 받은 뒤의 잔액은 서버 답으로 맞춘다(이 값을 더하지 않는다). [others] 첫 미션 말고 나머지 수. */
    data class Ruby(val total: Long, val firstTitle: String, val others: Int) {
        val detail: String get() = if (others > 0) "$firstTitle 외 ${others}개" else firstTitle
    }

    /** 루비 한 몫. [pieces] = 배지가 세는 수(이번 주 근무는 칸마다 하나). */
    data class RubyPart(val title: String, val amount: Long, val pieces: Int = 1)

    /** 줄이 하나면 그 줄의 [받기]와 같은 일이라 [모두 받기]를 세우지 않는다. */
    val showsClaimAll: Boolean get() = characters.size + (if (ruby == null) 0 else 1) > 1

    companion object {
        /** 받을 것이 없으면 칸도 없다(null). */
        fun make(count: Int, characters: List<Character>, rubies: List<RubyPart>): MeRewardBox? {
            if (count <= 0 || (characters.isEmpty() && rubies.isEmpty())) return null
            val ruby = rubies.firstOrNull()?.let { first -> Ruby(rubies.sumOf { it.amount }, first.title, maxOf(0, rubies.sumOf { it.pieces } - 1)) }
            return MeRewardBox(count, characters, ruby)
        }
    }
}

/** 맨 위 칸에서 누른 것. */
sealed interface MeRewardClaim {
    data object All : MeRewardClaim
    data object Ruby : MeRewardClaim
    data class Character(val id: String) : MeRewardClaim
}

/** 맨 위 칸이 한 번 도는 동안 받은 것. */
internal class MeRewardTally {
    var ruby = 0L
    var gotCharacter = false
    var needsShop = false
}

object MeRewardBoxText {
    const val title = "받을 보상"
    const val weekly = "이번 주 근무"
    internal const val BURST_TARGET = "reward-box"
    fun count(count: Int): String = "${count}개"
    fun ruby(total: Long): String = "루비 ${total}개"

    /** 읽어 주기 '받을 보상 6개, 모두 받기, 루비 305개와 캐릭터 2개'. */
    fun claimAllAccessibility(box: MeRewardBox): String {
        val parts = listOfNotNull(box.ruby?.let { ruby(it.total) }, box.characters.size.takeIf { it > 0 }?.let { "캐릭터 ${it}개" })
        return "$title ${count(box.count)}, ${MeText.claimAllButton}, ${parts.joinToString("와 ")}"
    }
}

val MeStore.rewardBox: MeRewardBox?
    get() {
        if (!context.sessionStore.isSignedIn) return null
        val achievement = if (achievementsAvailable) achievements else null
        val characters = eventMissionRows.filter { it.isClaimable }.map { MeRewardBox.Character(MeRewardBox.Source.event, it.key, it.characterID, it.title) } +
            (achievement?.characterClaimable ?: emptyList()).mapNotNull { mission ->
                mission.characterID?.let { MeRewardBox.Character(MeRewardBox.Source.achievement, mission.key, it, mission.title) }
            }
        // 루비는 받는 차례대로 — 첫 줄 이름이 먼저 받는 것이다.
        val rubies = buildList {
            dailyMissionRows?.filter { it.isClaimable }?.forEach { add(MeRewardBox.RubyPart(it.row.title, it.row.reward)) }
            if (showsWeeklyClaim && weeklyClaimableRuby > 0) add(MeRewardBox.RubyPart(MeRewardBoxText.weekly, weeklyClaimableRuby, maxOf(1, weeklyWork?.pendingCount ?: 1)))
            achievement?.claimable?.forEach { add(MeRewardBox.RubyPart(it.title, it.reward)) }
        }
        return MeRewardBox.make(missionClaimableCount, characters, rubies)
    }

/** 맨 위 칸의 연출("+N" 알약). 화면을 떠나면 다른 연출과 함께 걷힌다. */
val MeStore.rewardBoxBurst: MeClaimBurst? get() = missionClaimBursts[MeRewardBoxText.BURST_TARGET]

/** 이 칸에서 받기. 도는 것이 있으면 아무 일도 없다(두 번 빨리 눌러도 한 번). */
fun MeStore.claimReward(claim: MeRewardClaim) {
    if (rewardClaimRunning != null || !context.sessionStore.isSignedIn) return
    val box = rewardBox ?: return
    rewardClaimRunning = claim
    val tally = MeRewardTally()
    rewardTally = tally
    val generation = context.generation
    val visit = missionsVisit
    launch {
        for (step in rewardSteps(claim, box)) {
            if (generation != context.generation) return@launch // 앞 사람이 누른 받기를 다음 사람 이름으로 이어 보내지 않는다
            step()?.join()
        }
        if (generation != context.generation) return@launch // 로그아웃 · 계정 바뀜 — reset() 이 비운다
        rewardTally = null
        rewardClaimRunning = null
        if (tally.ruby > 0) {
            startClaimBurst(MeRewardBoxText.BURST_TARGET, tally.ruby, visit)
        } else if (tally.gotCharacter && visit != null && visit == missionsVisit) {
            missionClaimBurstSerial += 1 // 캐릭터만 받아도 진동 한 번(떠오를 숫자는 없다)
        }
        if (tally.needsShop) loadShop()
    }
}

/** 받는 차례. 저마다 제 차례가 왔을 때 받을 것이 있는지 다시 본다(없으면 요청 0건). */
private fun MeStore.rewardSteps(claim: MeRewardClaim, box: MeRewardBox): List<() -> Job?> {
    // 자정을 넘겼으면 일일은 요청 없이 새 날을 묻고 끝난다 — 나머지는 이어 받는다.
    val rubies = listOf<() -> Job?>({ claimAllDailyMissions() }, { claimWeeklyWork() }, { if (achievementClaimableRuby > 0) claimAllAchievements() else null })
    fun character(row: MeRewardBox.Character): () -> Job? = {
        when (row.source) {
            MeRewardBox.Source.achievement -> claimCharacterMission(row.key)
            MeRewardBox.Source.event -> claimEventMission(row.key)
        }
    }
    return when (claim) {
        MeRewardClaim.Ruby -> rubies
        is MeRewardClaim.Character -> box.characters.filter { it.id == claim.id }.map(::character)
        // 누적 미션의 캐릭터 → 이벤트 캐릭터(순서는 Source 차례).
        MeRewardClaim.All -> rubies + box.characters.sortedBy { it.source }.map(::character)
    }
}

/** 이 줄의 실패 글(없으면 null). 네 장부를 저마다 읽는다 — 한쪽의 성공이 다른 쪽 실패를 지우지 않는다. */
fun MeStore.rewardFailure(row: MeRewardBox.Character): String? = when (row.source) {
    MeRewardBox.Source.achievement -> if (achievementClaimDidFail(row.key)) MeText.claimFailed else null
    MeRewardBox.Source.event -> eventMissionClaimFailure(row.key)
}

val MeStore.rubyRewardFailure: String?
    get() {
        val daily = dailyMissionRows.orEmpty().any { it.isClaimable && dailyMissionClaimDidFail(it.key) }
        val total = achievements?.claimable.orEmpty().any { achievementClaimDidFail(it.key) }
        return if (daily || total || (weeklyClaimFailed && showsWeeklyClaim)) MeText.claimFailed else null
    }

/** 받은 뒤의 상점 읽기를 맨 위 칸이 맡는가 — 도는 동안은 모았다가 끝나고 한 번만 읽는다. 거짓이면 부르는 쪽이 바로 읽는다. */
internal fun MeStore.noteRewardShop(got: Boolean): Boolean {
    val tally = rewardTally ?: return false
    tally.needsShop = true
    if (got) tally.gotCharacter = true
    return true
}
