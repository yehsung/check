// 원본: Tests/checkTests/HillEngineTests.swift @ a1cb31d0(설계서 §3.10 확인값 ① · ② · ③) + reversi/ReversiTrademarkTest.kt 꼴(상표 — 설계서 §1-2 · §6.4)
package com.yehsung.aingcheck.core.rules.minigame.hill

import java.io.File
import java.security.MessageDigest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue

/**
 * 아잉 언덕 드라이브 — 설계서 §3.10 의 **글자로 박힌 확인값**을 Kotlin 엔진이 그대로 낸다(sha256 은 JVM 에서만 — 그래서 desktopTest).
 * 골든 대조([HillGoldenTest])는 Swift 가 낸 값과 견주고, 이 시험은 설계서(시제품 `proto/hillsim.py`)의 숫자와 바로 견준다 — Swift 와
 * Kotlin 이 같이 틀리는 일을 막는 둘째 기준이다.
 *
 * 상표: 설계서 §1-2 의 남의 등록 이름(원작 언덕 오르기 경주 게임의 영문 · 한글 표기)이 엔진 · 시험 · 골든 · 파일 이름에 새지 않는다
 * (대소문자 · 띄어쓰기 · 붙임표 무관). 패턴은 조각을 이어 만든다 — 이 파일 자신도 0건이다.
 */
class HillSpecValuesTest {
    private fun sha256(text: String): String =
        MessageDigest.getInstance("SHA-256").digest(text.encodeToByteArray()).joinToString("") { (it.toInt() and 0xFF).toString(16).padStart(2, '0') }

    // ① 사분면 표.
    @Test
    fun quarterTableMatchesSpec() {
        val table = HillFixed.quarterTable
        assertEquals(1_025, table.size)
        assertEquals("f79b5b58af6d2bc851945e0d19ebf230aba07d15371f48f93314fe8dbff9c932", sha256(table.joinToString(",")))
        assertEquals(0L, table.first())
        assertEquals(HillFixed.one, table.last())
    }

    // ② 지형: 씨앗 20261206 의 H(0…8000) sha256 앞 16자 · H(200) · H(2000). 기준선: 다른 씨앗이면 갈린다.
    @Test
    fun terrainMatchesSpec() {
        val day = HillTerrain(20_261_206uL)
        val span = (0L..8_000L).map { day.nodeHeight(it) }
        assertEquals("cae968d90b593efa", sha256(span.joinToString(",")).take(16))
        assertEquals(-31_901_168L, day.nodeHeight(200))
        assertEquals(-190_361_974L, day.nodeHeight(2_000))
        val other = HillTerrain(20_261_207uL)
        assertNotEquals(sha256(span.joinToString(",")), sha256((0L..8_000L).map { other.nodeHeight(it) }.joinToString(",")))
    }

    // ③ 결정성 대본: 씨앗 42, (k/90)%4==3 이면 브레이크 아니면 가속 → 3,652걸음에 넘어짐 · 334 m · 끝 18칸 sha256 앞 16자.
    @Test
    fun scriptedCarMatchesSpec() {
        val terrain = HillTerrain(42uL)
        val car = HillCar(terrain)
        for (k in 0 until 4_800) {
            val brake = (k / 90) % 4 == 3
            car.step(!brake, brake, terrain)
            if (car.crashed) break
        }
        assertEquals(3_652, car.tick)
        assertEquals(334, car.distanceMeters)
        assertEquals("5b0d4014e643edba", sha256(car.fingerprintFields.joinToString(",")).take(16))
    }

    // ④ 커피 28개 · ⑤ 하루 코스(서울 자정 경계).
    @Test
    fun coffeeAndCourseMatchSpec() {
        assertEquals(28, HillGame.coffeeMeters.size)
        assertEquals(listOf(150, 330, 530, 750), HillGame.coffeeMeters.take(4))
        // 2026-12-05 15:00:00Z = 서울 12-06 00:00 · 1초 앞은 12-05.
        assertEquals(20_261_206uL, HillCourse.seedForEpochSeconds(1_796_482_800L))
        assertEquals(20_261_205uL, HillCourse.seedForEpochSeconds(1_796_482_799L))
    }

    // 상표.
    private val needles = listOf("hill" + "climb", "힐" + "클라임")
    private val skippedDirs = setOf("build", ".gradle", ".kotlin", ".idea", "out", "node_modules")

    /** 띄어쓰기 · 붙임표 · 밑줄을 걷고 소문자로 접은 뒤 센다. */
    private fun hits(text: String): Int {
        val folded = text.lowercase().filterNot { it == ' ' || it == '-' || it == '_' || it == ' ' }
        return needles.sumOf { needle -> folded.windowed(needle.length).count { it == needle } }
    }

    @Test
    fun noTrademarkInHillSourcesTestsAndGoldens() {
        val mpRoot = File(requireNotNull(System.getProperty("aingcheck.mpRoot")) { "aingcheck.mpRoot 가 없다 — Gradle 시험 작업으로 돌린다" })
        val repo = mpRoot.parentFile
        val roots = listOf(
            File(mpRoot, "core/rules/src/commonMain/kotlin/com/yehsung/aingcheck/core/rules/minigame/hill"),
            File(mpRoot, "core/rules/src/commonTest/kotlin/com/yehsung/aingcheck/core/rules/minigame/hill"),
            File(mpRoot, "core/rules/src/desktopTest/kotlin/com/yehsung/aingcheck/core/rules/minigame/hill"),
            File(repo, "contract/golden/hill"),
        )
        val found = ArrayList<String>()
        var files = 0
        for (root in roots) {
            assertTrue(root.isDirectory, "훑을 폴더가 없다: $root")
            root.walkTopDown().onEnter { it.name !in skippedDirs }.filter { it.isFile }.forEach { file ->
                files += 1
                val relative = file.relativeTo(repo).invariantSeparatorsPath
                if (hits(file.name) > 0) found += "$relative (파일 이름)"
                file.readText().lines().forEachIndexed { n, line -> if (hits(line) > 0) found += "$relative:${n + 1}" }
            }
        }
        assertTrue(files >= 10, "언덕 파일을 ${files}개만 읽었다 — 훑는 범위가 비었다")
        assertTrue(found.isEmpty(), "상표 글자가 있다: $found")
    }

    // 기준선: 판정기가 대문자 · 띄어쓰기 · 붙임표 표기를 정말 잡는다(늘 0 이면 위 시험이 영원히 초록).
    @Test
    fun trademarkDetectorCatchesEveryForm() {
        assertEquals(1, hits("HILL" + " CLIMB"))
        assertEquals(1, hits("Hill" + "-Climb Racing"))
        assertEquals(1, hits("힐" + "클라임"))
        assertEquals(1, hits("힐" + " 클라임"))
        assertEquals(0, hits("아잉 언덕 드라이브 · hill drive · 언덕 오르기"))
    }
}
