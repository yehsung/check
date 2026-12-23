// 원본: 없음 — 설계서 .claude/minigames-1206/hill/SPEC-v0.1.md §1-2 · §6.5 상표 시험(세 기기 공통 제안)의 안드로이드 몫. 본은 ReversiTrademarkTest.
package com.yehsung.aingcheck.core.rules.minigame.hill

import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * 새 미니게임 셋(언덕 드라이브 · 박치기 축구 · 아잉 탱크) — **남의 등록 이름 0**(설계서 §1-2). 게임 이름 · 화면 문구 · 그림 이름 · 주석 · 시험 ·
 * 자원 어디에 새어 들어가도 아무 시험도 안 보던 자리를 막는다. 파일 · 폴더 **이름**도 본다(그림 자원 이름 포함). 대소문자 무관이고
 * 띄어쓰기 · 붙임표 변형도 잡는다. 패턴은 글자 조각을 이어 만든다 — 이 파일 자신도 0건이다.
 */
class HillTrademarkTest {
    private val needles: List<String> = listOf(
        "hill" + " climb", "hill" + "climb", "hill" + "-climb", "hill" + "_climb",
        "힐" + "클라임", "힐" + " 클라임",
        "head" + " soccer", "head" + "soccer", "헤드" + " 사커", "헤드" + "사커",
        "head" + " basketball",
        "w" + "ii",
        "탱크" + "!",
    )
    private val skippedDirs = setOf("build", ".gradle", ".kotlin", ".idea", "out", "node_modules")

    /** 안에 넣은 그림(data:…;base64,…)의 글자는 이름이 아니다 — 무작위 글자에 우연히 낀 조각을 지운 뒤 센다(12-21 산타 판 그림에서 실측). */
    private val embeddedImage = Regex("""data:[a-z0-9/+.-]+;base64,[A-Za-z0-9+/=]+""")

    private fun hits(text: String): Int {
        val folded = embeddedImage.replace(text, "").lowercase()
        var count = 0
        for (needle in needles) {
            var from = folded.indexOf(needle)
            while (from >= 0) {
                count += 1
                from = folded.indexOf(needle, from + needle.length)
            }
        }
        return count
    }

    // 없으면: 남의 등록 이름이 multiplatform/ 어디에 새어도(대문자 · 붙임 표기 포함) 초록이다.
    @Test
    fun noRegisteredGameNameAnywhereInMultiplatform() {
        val root = File(requireNotNull(System.getProperty("aingcheck.mpRoot")) { "aingcheck.mpRoot 가 없다 — Gradle 시험 작업으로 돌린다" })
        val found = ArrayList<String>()
        var textFiles = 0
        var sawHillSource = false
        // 1:1 유령 경주(2026-12-06)도 같은 그물 — 스토어 · 판 그림 · 안드로이드 화면을 지났는지 따로 본다.
        val duelSources = setOf("/hillduel/HillDuelStore.kt", "/hillduel/HillDuelDrawing.kt", "/hillduel/HillDuelRoute.kt")
        val sawDuel = HashSet<String>()
        root.walkTopDown()
            .onEnter { it == root || it.name !in skippedDirs }
            .filter { it.isFile }
            .forEach { file ->
                val relative = file.relativeTo(root).invariantSeparatorsPath
                if (relative.endsWith("/minigame/hill/HillGame.kt")) sawHillSource = true
                duelSources.firstOrNull { relative.endsWith(it) }?.let { sawDuel += it }
                if (hits(relative) > 0) found += "$relative (경로 이름)"
                if (file.length() > 4L * 1024 * 1024) return@forEach
                val bytes = file.readBytes()
                if (bytes.any { it == 0.toByte() }) return@forEach // 그림 · 바이너리
                textFiles += 1
                val text = bytes.decodeToString()
                if (hits(text) == 0) return@forEach
                text.lines().forEachIndexed { number, line -> if (hits(line) > 0) found += "$relative:${number + 1}" }
            }
        println("[상표 · 새 미니게임] multiplatform/ 글자 파일 $textFiles 개")
        assertTrue(textFiles > 1_000, "글자 파일을 ${textFiles}개만 읽었다 — 훑는 범위가 비었다(경로가 틀렸다)")
        assertTrue(sawHillSource, "언덕 엔진 원문을 못 지났다 — 훑는 범위가 언덕 파일을 빼먹는다")
        assertEquals(duelSources, sawDuel, "언덕 1:1 원문을 못 지났다 — 훑는 범위가 1:1 파일을 빼먹는다")
        assertTrue(found.isEmpty(), "남의 등록 이름이 있다(대소문자 무시) — 이름 · 문구 · 주석 · 시험 · 자원 이름 어디에도 쓰지 않는다: $found")
    }

    // 기준선: 판정기가 대문자 · 붙임 · 한글 표기를 정말 잡는다(늘 0 을 내는 판정기면 위 시험이 영원히 초록이다). 우리 이름은 0 이다.
    @Test
    fun detectorCatchesEveryForm() {
        assertEquals(1, hits("HILL" + " CLIMB"))
        // 그림 글자 속 우연한 조각은 세지 않되, 그림 밖의 이름은 그대로 잡는다.
        assertEquals(0, hits("const IMG={\"bg\": \"data:image/webp;base64,AbW" + "iiQ9+/xY=\"}"))
        assertEquals(1, hits("data:image/png;base64,AAAA \"W" + "ii Sports\""))
        assertEquals(1, hits("Hill" + "Climb Racing"))
        assertEquals(1, hits("힐" + "클라임"))
        assertEquals(1, hits("HEAD" + " SOCCER"))
        assertEquals(1, hits("W" + "ii Play"))
        assertEquals(1, hits("탱크" + "!"))
        assertEquals(2, hits("헤드" + " 사커 · " + "헤드" + "사커"))
        assertEquals(0, hits("아잉 언덕 드라이브 · hill · 언덕 드라이브 · 가속 ▶ · ◀ 브레이크 · 아잉 탱크 · 박치기 축구"))
    }
}
