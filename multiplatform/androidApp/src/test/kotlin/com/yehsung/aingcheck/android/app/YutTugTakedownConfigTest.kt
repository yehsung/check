// 원본: 없음 — 12-11 윷놀이 · 줄다리기 내림(대표 "이거 게임 빨리 내려 일단") · 총괄 #iamceo_Py7110vHpr0aQ4J4p4ueQQ.
// 안드로이드 조립의 두 떼어 내기 깃발이 내린 게임 목록(GamesTakedown)을 따른다 — 꺼지면 폰 조립이 두 스토어를 만들지 않아
// 게임 고르기 칸 · 1:1 신청 · 받은 신청 · 방 · 실시간 가지 · 미션 꼬리가 없던 때 그대로다(PhoneYutWiringTest · PhoneTugWiringTest 가 깃발 → 스토어 없음을 잰다).
package com.yehsung.aingcheck.android.app

import com.yehsung.aingcheck.core.rules.groupgames.GamesTakedown
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

class YutTugTakedownConfigTest {
    @Test
    fun androidBuildLeavesYutAndTugStoresOut() {
        val config = AndroidAppConfig.fromBuildConfig()
        assertFalse("윷놀이 스토어가 만들어진다", config.yutEnabled)
        assertFalse("줄다리기 스토어가 만들어진다", config.tugEnabled)
        // 다른 떼어 내기 깃발은 그대로(내린 게임만).
        assertEquals(setOf("yut", "tug", "hill", "bump_soccer", "tank"), GamesTakedown.hidden)
        for (on in listOf(config.reversiEnabled, config.crossyDuelEnabled, config.alkkagiEnabled, config.mahjongEnabled)) {
            assertEquals(true, on)
        }
    }

    /**
     * 〔12-12 새 게임 셋 내림 · 대표 #d_gyqkKyZxfxXW〕 1:1 언덕 · 박치기 축구 1:1 깃발도 같은 목록을 따른다 — 폰 조립이 두 스토어를 만들지 않아
     * 'hill_duel' · 'bump_soccer' 실시간 가지 · 판 소켓 · 받은 신청 · 방 · 탭 배지 · 문 조회가 없다(PhoneHillDuelWiringTest · PhoneBumpSoccerWiringTest 의
     * 깃발 끔 시험이 깃발 → 스토어 없음을 잰다 · PhoneNewThreeTakedownWiringTest 가 이 조립 값 그대로를 잰다).
     */
    @Test
    fun androidBuildLeavesHillDuelAndSoccerDuelStoresOut() {
        val config = AndroidAppConfig.fromBuildConfig()
        assertFalse("1:1 언덕 스토어가 만들어진다", config.hillDuelEnabled)
        assertFalse("박치기 축구 1:1 스토어가 만들어진다", config.bumpSoccerDuelEnabled)
    }
}
