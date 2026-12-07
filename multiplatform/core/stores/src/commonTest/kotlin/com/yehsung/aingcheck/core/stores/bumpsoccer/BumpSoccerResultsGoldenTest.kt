// 원본: Tests/checkTests/GoldenExport/games-tetris-minigame/GoldenExportBumpSoccer.swift @ fbf6b878(resultsDoc — 끝 사유 · 연습 결과 문구)
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerFinish
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerOutcome
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerPracticeLevel
import com.yehsung.aingcheck.testkit.golden.Golden
import com.yehsung.aingcheck.testkit.golden.int
import com.yehsung.aingcheck.testkit.golden.long
import com.yehsung.aingcheck.testkit.golden.string
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlin.test.Test
import kotlin.test.assertEquals

/** 결과 카드 둘째 줄 · 연습 결과 · 세기 이름 · 이름표가 Swift 와 글자까지 같다(골든 `bump-soccer/results` 50 사례). */
class BumpSoccerResultsGoldenTest {
    @Test
    fun resultsTextMatchesSwift() {
        val file = Golden.load("bump-soccer/results")
        var reasons = 0
        for (c in file.cases) {
            val id = c.string("id")
            when {
                c.containsKey("reason") -> {
                    val outcome = c.string("outcome").let { o -> BumpSoccerOutcome.entries.firstOrNull { it.rawValue == o } }
                    val reason = BumpSoccerEndReason.server(c.string("reason"))
                    assertEquals(c.string("reason"), reason.rawValue, file.failure(id, "어휘"))
                    val text = BumpSoccerNoticeText.endReason(
                        reason, outcome, meReady = (c["meReady"] as JsonPrimitive).boolean,
                        opponentReady = (c["opponentReady"] as JsonPrimitive).boolean, stake = c.int("stake"),
                        resignReason = c.string("resignReason").ifEmpty { null },
                    )
                    assertEquals(c.string("text"), text, file.failure(id, "끝 사유 문구"))
                    reasons += 1
                }
                c.containsKey("finish") -> {
                    val finish = BumpSoccerFinish.entries.first { it.rawValue == c.string("finish") }
                    assertEquals(c.string("endReason"), BumpSoccerEndReason.of(finish).rawValue)
                }
                c.containsKey("mine") -> {
                    assertEquals(c.string("result"), BumpSoccerNoticeText.practiceResult(c.long("mine"), c.long("theirs")), file.failure(id, "결과"))
                    assertEquals(c.string("score"), BumpSoccerNoticeText.scoreLine(c.long("mine"), c.long("theirs")), file.failure(id, "점수 줄"))
                }
                id.startsWith("level-") -> {
                    val level = BumpSoccerPracticeLevel.of(id.removePrefix("level-")) ?: error("모르는 세기 $id")
                    assertEquals(c.string("name"), BumpSoccerNoticeText.levelName(level))
                    assertEquals(c.string("chip"), BumpSoccerNoticeText.practiceChip(level))
                }
                id == "labels" -> {
                    assertEquals(c.string("gameName"), BumpSoccerNoticeText.gameName)
                    assertEquals(c.string("duelChip"), BumpSoccerNoticeText.duelChip)
                    assertEquals(c.string("noRecord"), BumpSoccerNoticeText.noRecord)
                }
                else -> error("모르는 사례 $id")
            }
        }
        assertEquals(38, reasons)
        assertEquals(BumpSoccerEndReason.unknown, BumpSoccerEndReason.server("brand_new_reason"))
        assertEquals("", BumpSoccerNoticeText.endReason(BumpSoccerEndReason.server(null), BumpSoccerOutcome.win))
    }
}
