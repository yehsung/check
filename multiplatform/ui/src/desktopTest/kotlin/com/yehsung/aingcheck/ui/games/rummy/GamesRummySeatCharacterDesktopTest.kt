// 원본: 없음 — 얼굴 규칙 검토(.claude/face-rule-1206/review-android-v13-result.md R-2 · detail F2)가 짚은 시험 빈틈.
//
// 큐브 판 자리 초상(대표 12-06 #d_ZyQZSTg31DEm "크게 보이는 무대는 캐릭터" · 판정 J6): 내 자리 = **내 착용값**(서버 줄이 낡아도 방금 바꾼 것),
// 남의 자리 = 표 → 줄 값 → 아잉. 큐브 골든은 모든 자리가 착용값 없음이라 아잉만 그려 이 길을 되돌려도 그림이 같았다.
// 그래서 착용값만 다른 두 장면을 그려 픽셀이 갈리는지(또는 같아야 하는지) 잰다 — 판 전체 그림이라 초상 말고는 같다.
package com.yehsung.aingcheck.ui.games.rummy

import com.yehsung.aingcheck.core.rules.rummy.RummySeatFace
import com.yehsung.aingcheck.core.wire.games.RummyMatchState
import com.yehsung.aingcheck.ui.components.SnapshotCompare
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class GamesRummySeatCharacterDesktopTest {
    private val scene = GamesRummyMatchScene

    /** 자리 1 · 2 의 줄 착용값만 바꾼 판. */
    private fun seats(one: String?, two: String?): RummyMatchState {
        val base = scene.state()
        return base.copy(seats = base.seats!!.map { seat ->
            when (seat.seatNo) {
                1L -> seat.copy(character = one)
                2L -> seat.copy(character = two)
                else -> seat
            }
        })
    }

    private fun render(me: String?, one: String?, two: String?) =
        W4cDesktopSnapshots.render(scene.W, scene.H, scene.frame(false, seats(one, two), me = RummySeatFace("나", null, me)))

    // 없으면: 방금 여우로 바꿨는데 판 화면이 내 자리에 서버 줄의 낡은 값(없음 → 아잉)을 그린다(myCharacterID 를 빠뜨려도 초록이던 곳).
    @Test
    fun mySeatDrawsWhatIWear() {
        val fox = render("fox", null, null)
        assertTrue(SnapshotCompare.diff(fox, render("fox", null, null)).identical, "같은 장면은 같아야 한다(굳은 렌더)")
        assertFalse(SnapshotCompare.diff(fox, render(null, null, null)).identical, "내 착용값(여우)이 내 자리 초상에 안 닿았다")
    }

    // 없으면: 남의 자리가 줄이 실은 캐릭터를 버리고 늘 아잉이 된다 · 이 빌드가 모르는 값으로 빈 받침을 그린다.
    @Test
    fun otherSeatsDrawTheRowValueAndFoldUnknownToAing() {
        val plain = render(null, null, null)
        assertFalse(SnapshotCompare.diff(plain, render(null, "robot", null)).identical, "자리 1 의 줄 값(로봇)이 초상에 안 닿았다")
        assertTrue(SnapshotCompare.diff(plain, render(null, null, "zebra-unknown")).identical, "모르는 캐릭터는 아잉(착용값 없음과 같은 그림)")
    }
}
