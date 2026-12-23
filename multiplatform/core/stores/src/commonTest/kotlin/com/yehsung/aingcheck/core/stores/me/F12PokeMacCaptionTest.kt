// 〔판 16 다음 · 미룬 F12 · 대표 #d_w3jXDhrPWT1A "지금 하기"〕 도전 미션의 찌르기 계열 줄(콕 10 · 50 · 100회 · 울트라 5회)의 빈 보조 글에
// '맥에서 할 수 있어요'. 줄 · 보상은 그대로 · 서버 글자는 그대로 · 판정은 계열 이름 접두(아이폰 V1027PokeMacCaptionTests 와 같은 표).
package com.yehsung.aingcheck.core.stores.me

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class F12PokeMacCaptionTest {
    @Test
    fun pokeSeriesEmptyCaptionSaysMac() {
        assertEquals("맥에서 할 수 있어요", MeText.macOnlyMissionCaption)
        for ((key, series) in listOf("poke10" to "poke", "poke50" to "poke", "poke100" to "poke", "ultra5" to "ultra")) {
            assertEquals(MeText.macOnlyMissionCaption, MeText.achievementCaption(series, ""), key)
        }
        // 계열이 비어 오면 키가 계열이다(코어 디코드) — 그때도 접두로 판정한다.
        assertEquals(MeText.macOnlyMissionCaption, MeText.achievementCaption("poke10", ""))
        // 서버가 글을 실으면 그 글이 이긴다.
        assertEquals("콕을 보내 보세요", MeText.achievementCaption("poke", "콕을 보내 보세요"))
        // 기준선: 폰에서 하는 계열은 그대로.
        for (series in listOf("gomoku", "chess", "todo", "minigame", "alkkagi", "work", "streak", "team")) {
            assertTrue(MeText.achievementCaption(series, "").isEmpty(), series)
            assertEquals("서버 글", MeText.achievementCaption(series, "서버 글"), series)
        }
    }
}
