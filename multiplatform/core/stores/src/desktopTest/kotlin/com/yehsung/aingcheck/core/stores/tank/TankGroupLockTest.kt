// 계약: .claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md §5 '지운다' · 대표 #d_HrSigZXx2cNw
// 〔판 14 · GGL v2〕 탱크는 혼자 판이라 그룹이 막지 않는다 — 판 모델에 잠금 문이 없고, 서버 점수 올리기 배선도 그룹 막힘을 묻지 않는다.
package com.yehsung.aingcheck.core.stores.tank

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals

class TankGroupLockTest {
    // 없으면(v1 잠금이 남으면): 그룹장이 탱크를 고른 그룹 사람은 혼자 판도 못 연다 — v2 는 같은 그룹 사람끼리 함께 하는 판만 막는다.
    @Test
    fun soloTankAlwaysStarts() {
        val m = TankPlayModel(null, userID = { "u1" }, seed = { 20261207uL })
        assertEquals(TankPlayModel.Phase.ready, m.phase)
        m.start()
        assertNotEquals(TankPlayModel.Phase.ready, m.phase, "혼자 판이 서지 않았다")
    }
}
