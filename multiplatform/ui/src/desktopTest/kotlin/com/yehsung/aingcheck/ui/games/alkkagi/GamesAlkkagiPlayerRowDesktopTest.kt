// 원본: 없음 — 〔판 14 · 얼굴 규칙 검토 끝 '알까기 돌 표시'(.claude/face-rule-1206/review-android-v13-result.md)〕
// 알까기 선수 줄의 흑 · 백은 오목 · 체스 판 카드와 같은 **초상 배지**(아이폰과 같은 꼴). 이름 아래 돌 그림은 뺐다.
// 보조 줄 글을 같게 두고 돌 색만 바꿔 그려 배지가 줄의 돌 색을 따르는지 픽셀로 잰다. 사람이 볼 그림은 빌드 폴더에만 쓴다.
package com.yehsung.aingcheck.ui.games.alkkagi

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.alkkagi.AlkkagiGame
import com.yehsung.aingcheck.core.wire.games.AlkkagiPeer
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.PortraitSubject
import com.yehsung.aingcheck.ui.components.SnapshotCompare
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import java.io.File
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class GamesAlkkagiPlayerRowDesktopTest {
    private val me = AlkkagiPeer("00000000-0000-4000-8000-000000000001", "나", characterID = "fox")
    private val peer = AlkkagiPeer("00000000-0000-4000-8000-000000000002", "구름", avatarURL = "https://example.invalid/a.png", characterID = "robot")
    private val W = 360
    private val H = 64

    private fun row(color: AlkkagiGame.Player, mine: Boolean, dark: Boolean = false) = W4cDesktopSnapshots.render(W, H, W4cDesktopSnapshots.frame(dark, W, H) {
        Column(Modifier.padding(8.dp)) {
            if (mine) PlayerRow(me, "나", color, "남은 돌 5", active = false, store = null, mine = true, myCharacterID = "fox")
            else PlayerRow(peer, null, color, "남은 돌 5", active = false, store = null, subject = PortraitSubject.OPPONENT)
        }
    })

    // 없으면: 흑 · 백이 초상에 안 보인다(배지를 안 닮) — 판 카드만 다른 게임과 꼴이 갈리고, 아이폰과도 다르다.
    @Test
    fun theBadgeFollowsTheRowsStoneColor() {
        for (mine in listOf(true, false)) {
            val black = row(AlkkagiGame.Player.black, mine)
            assertTrue(SnapshotCompare.diff(black, row(AlkkagiGame.Player.black, mine)).identical, "같은 줄은 같아야 한다(굳은 렌더)")
            assertFalse(SnapshotCompare.diff(black, row(AlkkagiGame.Player.white, mine)).identical, "돌 색이 초상 배지에 안 닿았다(${if (mine) "나" else "상대"})")
        }
    }

    /** 사람이 볼 그림: 위 = 상대(백), 아래 = 나(흑) · 밝은 · 어두운 두 장(구성은 같고 색만 다르다 — 대표 상시 규칙 #r_HxsSbcUerv2o). */
    @Test
    fun drawsBothRowsForReview() {
        for (dark in listOf(false, true)) {
            val image = W4cDesktopSnapshots.render(W, 136, W4cDesktopSnapshots.frame(dark, W, 136) {
                Column(Modifier.padding(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    PlayerRow(peer, null, AlkkagiGame.Player.white, "백돌 · 남은 돌 4", active = true, store = null, subject = PortraitSubject.OPPONENT)
                    PlayerRow(me, "나", AlkkagiGame.Player.black, "흑돌 · 남은 돌 5", active = false, store = null, mine = true, myCharacterID = "fox")
                }
            })
            assertTrue(image.distinctColors() > 20, "빈 그림")
            DesktopSnapshots.writePng(image, File(DesktopSnapshots.outDir(), "alkkagi-player-rows-${if (dark) "dark" else "light"}.png"))
        }
    }
}
