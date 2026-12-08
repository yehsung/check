// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §4-3 · 대표 #d_ln8ChyZNC6hy(탱크를 언덕처럼 세 판에)
// 〔판 14 · 탱크 합침〕 탱크 혼자 판(서버가 모르는 판)은 게임 탭 값 하나(`tank` 키)로 막는다: 새 판 시작 안 함 · 카드 잠김 ·
// 도는 판(판 · 정지 · 3-2-1)은 끝까지 — 카드를 열어 둔다. 스위치가 꺼졌으면(까닭 null) 판 13 그대로.
package com.yehsung.aingcheck.core.stores.tank

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals
import kotlin.test.assertNull

class TankGroupLockTest {
    // 없으면: 그룹이 탱크를 막아도 카드 · 시작 카드로 새 판이 서거나, 막히기 전에 켠 판으로 돌아갈 카드가 잠겨 하던 판을 못 끝낸다.
    @Test
    fun entryLockKeepsARunningBoardOpenAndBlocksANewStart() {
        val reason = "구름 그룹이 막아 둔 게임이에요"
        var lock: String? = null
        val m = TankPlayModel(null, userID = { "u1" }, seed = { 20261207uL }, lockReason = { lock })
        assertEquals(TankPlayModel.Phase.ready, m.phase)
        assertNull(m.entryLock, "기준선: 막힘 없음 = 카드 열림")
        lock = reason
        assertEquals(reason, m.entryLock, "판이 없으면 카드가 잠긴다")
        m.start()
        assertEquals(TankPlayModel.Phase.ready, m.phase, "막혔는데 새 판이 섰다")
        lock = null
        m.start()
        assertNotEquals(TankPlayModel.Phase.ready, m.phase, "열렸는데 판이 안 섰다")
        lock = reason
        assertNull(m.entryLock, "도는 판은 끝까지(§4-3) — 카드를 열어 둔다")
    }
}
