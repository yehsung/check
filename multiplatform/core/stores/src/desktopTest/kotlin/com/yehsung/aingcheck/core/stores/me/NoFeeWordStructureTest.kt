// 근거: 대표 2026-10-22 결정(앱 화면 어디에도 '수수료' 글자를 남기지 않는다) · 대표 #d_zSMByzrU7v4y "수수료 글자를 빼고 바로 내기"(12-07) ·
//   .claude/mac-044/fee-word-fix-1207.md(맥 998c14ce · 맥 · 아이폰은 공용 GamesDuelFeeCopyTests 가 지킨다 — 안드로이드는 이 시험이 그 몫).
// 기억 source-contract-tests-need-comment-stripping: 주석은 걷고 본다(판돈 계산 설명 주석에 '수수료'가 나온다).
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.testkit.structure.StructureRules
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class NoFeeWordStructureTest {
    private val word = "수수료"

    // 없으면: 루비 내역 상금 줄('2등 · 판돈 5 · 수수료 1') 같은 글이 다시 생겨도 아무도 모른다(맥 · 아이폰은 공용 시험이 잡는다).
    @Test
    fun appSourcesNeverSayTheFeeWord() {
        val root = System.getProperty("aingcheck.repoRoot") ?: error("aingcheck.repoRoot 가 없다 — Gradle 시험 작업으로 돌린다")
        val mp = File(root, "multiplatform")
        val files = mp.walkTopDown()
            .onEnter { it.name != "build" && !it.name.startsWith(".") && !it.name.endsWith("Test") }
            .filter { it.isFile && it.name.endsWith(".kt") && "/src/" in it.path && Regex("""/src/[A-Za-z]*Main/""").containsMatchIn(it.path) }
            .sortedBy { it.path }
            .toList()
        assertTrue(files.size >= 500, "앱 소스를 못 찾았다(${files.size}): $mp")
        assertTrue(files.any { it.name == "RubyLedgerRules.kt" } && files.any { it.name == "GamesHubScreen.kt" })
        val hits = files.filter { word in StructureRules.stripComments(it.readText(Charsets.UTF_8)) }.map { it.relativeTo(mp).path }
        assertEquals(emptyList(), hits, "주석 밖에 '$word' 글자가 있다 — 화면에 보일 수 있다")
    }

    /** 대조(검사가 공허하지 않다): 글자 속 '수수료'는 잡고 주석 속은 잡지 않는다. */
    @Test
    fun ruleCatchesPlantedTextAndIgnoresComments() {
        assertTrue(word in StructureRules.stripComments("val s = \"판돈 5 · 수수료 1\"\n"))
        assertTrue(word !in StructureRules.stripComments("// 판돈 수수료는 0 이다\nval x = 1\n/* 수수료 */\n"))
    }
}
