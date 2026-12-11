// 원본: Sources/CheckMobileKit/Games/GamesHubCatalog.swift(같은 커밋 — 두 폰이 나눠 쓰는 커밋, HANDOFF §0-2 ②)
//
// "두 폰이 같은 게임 목록"을 값으로 잰다: Swift 원문을 읽어 칸마다(id · 차례 · 무리 · 칸 이름 · 전체 이름 · 1:1 딱지 · 그림 · 바탕 · 막힘 키 · 인원 · 처음 낸 날),
// 무리 차례, 자리 값, 글 상수를 Kotlin 과 대조한다. 한쪽만 바꾸면 빨강 — 두 파일과 이 맵을 한 커밋에. 주석은 걷어 내고 본다
// (기억 source-contract-tests-need-comment-stripping). 함수로 만드는 글(신청 N · 전적 · 남은 시간 · 과/와)은 두 기기 규칙 시험이 같은 표로 잰다.
package com.yehsung.aingcheck.ui.games.minigame.hub

import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class GamesHubCatalogSwiftContractTest {
    private val swift: String by lazy { stripComments(RepoFiles.readText("Sources/CheckMobileKit/Games/GamesHubCatalog.swift")) }

    @Test
    fun everyTileMatchesSwiftInOrder() {
        val entry = Regex(
            """GamesHubEntry\(id: "([^"]+)", group: \.(\w+), tileName: "([^"]+)", fullName: "([^"]+)", variantBadge: (true|false), """ +
                """artKey: "([^"]+)", backdrop: 0x([0-9A-Fa-f]{6}), blockKey: "([^"]+)", players: (nil|"[^"]+"), since: (nil|"[^"]+")\)""",
        )
        val swiftEntries = entry.findAll(swift).map { m ->
            val g = m.groupValues
            GamesHubEntry(
                id = g[1], group = GamesHubGroup.valueOf(g[2]), tileName = g[3], fullName = g[4], variantBadge = g[5] == "true",
                artKey = g[6], backdrop = g[7].toLong(16), blockKey = g[8], players = g[9].takeIf { it != "nil" }?.removeSurrounding("\""),
                since = g[10].takeIf { it != "nil" }?.removeSurrounding("\""),
            )
        }.toList()
        val declared = Regex("""GamesHubEntry\(id:""").findAll(swift).count()
        assertEquals(declared, swiftEntries.size, "Swift 칸 줄 ${declared}개 중 ${swiftEntries.size}개만 읽었다 — 파서가 원문 꼴을 못 따라간다")
        assertTrue(swiftEntries.size >= 18, "Swift 칸을 ${swiftEntries.size}개만 읽었다")
        assertEquals(swiftEntries.map { it.id }, GamesHubCatalog.entries.map { it.id }, "칸 id · 차례가 다르다")
        val wrong = swiftEntries.zip(GamesHubCatalog.entries).filter { (s, k) -> s != k }.map { (s, k) -> "Swift=$s\nKotlin=$k" }
        assertTrue(wrong.isEmpty(), "칸 값이 다르다:\n" + wrong.joinToString("\n"))
    }

    @Test
    fun groupOrderLayoutAndWordingMatchSwift() {
        val cases = Regex("""enum GamesHubGroup[^{]*\{\s*case ([\w, ]+)""").find(swift)?.groupValues?.get(1)?.split(",")?.map { it.trim() }
        assertEquals(GamesHubGroup.entries.map { it.name }, cases, "무리 차례")

        val ints = Regex("""public static let (\w+) = (\d+)\s""").findAll(swift).associate { it.groupValues[1] to it.groupValues[2].toInt() }
        val kotlinInts = mapOf(
            "titleMargin" to GamesHubLayout.titleMargin, "sideMargin" to GamesHubLayout.sideMargin, "tileSpacing" to GamesHubLayout.tileSpacing,
            "gridRowSpacing" to GamesHubLayout.gridRowSpacing, "tileRadius" to GamesHubLayout.tileRadius, "nameGap" to GamesHubLayout.nameGap,
            "badgeInset" to GamesHubLayout.badgeInset, "newGameDays" to GamesHubCatalog.newGameDays,
        )
        assertEquals(kotlinInts, ints, "자리 값")
        assertEquals("1.3", Regex("""largeTextFontScale = ([\d.]+)""").find(swift)?.groupValues?.get(1))
        assertEquals(1.3, GamesHubLayout.largeTextFontScale)

        val strings = Regex("""public static let (\w+) = "([^"]*)"""").findAll(swift).associate { it.groupValues[1] to it.groupValues[2] }
        val kotlinStrings = mapOf(
            "groupSolo" to GamesHubText.groupSolo, "groupDuel" to GamesHubText.groupDuel, "groupMulti" to GamesHubText.groupMulti,
            "myTurn" to GamesHubText.myTurn, "inMatch" to GamesHubText.inMatch, "inRoom" to GamesHubText.inRoom,
            "outgoingShort" to GamesHubText.outgoingShort, "outgoingSpoken" to GamesHubText.outgoingSpoken, "tileHint" to GamesHubText.tileHint,
            "bandHint" to GamesHubText.bandHint, "duelBadge" to GamesHubText.duelBadge, "newGame" to GamesHubText.newGame,
        )
        // 〔판 14 · GGL v2〕 '잠김'(locked)은 아이폰 1.0.25(e84266fb2)가 같은 판에서 걷었다 — 이 가지의 Swift 사본은 그 앞이라 이 한 칸만 빼고 잰다
        //   (Swift 사본이 새 판으로 오면 이 빼기는 헛돌 뿐이니 그때 걷는다).
        assertEquals(kotlinStrings, strings - "locked", "글 상수")
    }

    /** 문자열 밖의 `//` 줄 주석 · 블록 주석을 걷는다(문자열 안 `//` 는 남긴다). */
    private fun stripComments(src: String): String {
        val out = StringBuilder()
        var i = 0
        var inString = false
        while (i < src.length) {
            val c = src[i]
            when {
                inString -> { out.append(c); if (c == '\\' && i + 1 < src.length) { out.append(src[i + 1]); i++ } else if (c == '"') inString = false }
                c == '"' -> { inString = true; out.append(c) }
                src.startsWith("//", i) -> { while (i < src.length && src[i] != '\n') i++; continue }
                src.startsWith("/*", i) -> { val end = src.indexOf("*/", i + 2); i = if (end < 0) src.length else end + 2; continue }
                else -> out.append(c)
            }
            i++
        }
        return out.toString()
    }
}
