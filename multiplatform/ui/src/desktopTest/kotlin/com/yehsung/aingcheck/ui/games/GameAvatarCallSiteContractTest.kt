// 원본: Sources/CheckMobileKit/Games/GamesMiniGameScreen.swift:482 · GamesComponents.swift:325,329 · GamesGomokuRanking.swift:306-308 · GamesGomokuMatch.swift:486 · GamesChessRanking.swift:355 · GamesChessWatch.swift:296-302 · GamesTetrisDuelRanking.swift:367
//
// 소스 계약: 게임 화면의 줄 얼굴(로비·초대·순위·관전 목록·결과 줄 — BoardAvatar · 게임 PersonAvatar)은 **전부** 사진 주소를 넘긴다 — 이름만 넘기면 같은
// 사람이 로비에선 사진, 순위·관전·결과에선 캐릭터로 갈린다(이 자리들이 그렇게 11곳 있었다). 줄이 착용값을 들고 있으면 그것도 넘긴다(표가 안 찬 세션에서 전원
// 이니셜이 되지 않게). 판·탁자 위 선수는 BoardPortrait(캐릭터)로 따로 잰다 — 대표 12-06 #d_ZyQZSTg31DEm "목록·대화는 누구든 사진, 크게 보이는 무대는 캐릭터".
// 주석은 걷어 내고 잰다(기억 source-contract-tests-need-comment-stripping).
package com.yehsung.aingcheck.ui.games

import com.yehsung.aingcheck.ui.theme.SwiftStyleComments
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class GameAvatarCallSiteContractTest {
    private val mp = File(requireNotNull(System.getProperty("aingcheck.mpRoot")))
    private val gamesMain = File(mp, "ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/games")

    /** (파일 · 호출 글자) — 괄호 짝을 세어 한 호출을 통째로 뽑는다. 선언(`fun BoardAvatar(`)은 뺀다. */
    private fun calls(): List<Pair<String, String>> {
        val out = ArrayList<Pair<String, String>>()
        val head = Regex("(?<![A-Za-z.])(BoardAvatar|PersonAvatar)\\(")
        gamesMain.walkTopDown().filter { it.isFile && it.name.endsWith(".kt") }.forEach { file ->
            val code = SwiftStyleComments.strip(file.readText())
            for (m in head.findAll(code)) {
                if (code.substring(maxOf(0, m.range.first - 4), m.range.first) == "fun ") continue
                var depth = 0
                var i = m.range.last
                while (i < code.length) {
                    if (code[i] == '(') depth++
                    if (code[i] == ')' && --depth == 0) break
                    i++
                }
                out += file.relativeTo(gamesMain).invariantSeparatorsPath to code.substring(m.range.first, i + 1)
            }
        }
        return out
    }

    @Test
    fun everyGameFacePassesThePhoto() {
        val all = calls()
        assertTrue(all.size >= 20, "호출을 못 찾는다(${all.size}건) — 시험이 아무것도 안 재고 초록이 된다")
        assertEquals(emptyList(), all.filter { "url = " !in it.second }.map { "${it.first}: ${it.second}" })
    }

    /**
     * 줄 얼굴은 행이 실은 착용값까지 넘긴다(12-06 — 테트리스 · 체스 · 오목 로비의 초대 · 상대 고르기 · 접속자 줄 13곳이 빠져 표가 오기 전엔 이니셜이었다).
     * 미니게임 순위만 서버 행에 착용값이 없어 사진만이다.
     */
    @Test
    fun everyGameRowFacePassesTheCharacterHintExceptMiniGameRanking() {
        val all = calls()
        val (miniGame, rows) = all.partition { it.first.endsWith("minigame/GamesMiniGameScreen.kt") }
        assertEquals(1, miniGame.size, "미니게임 순위 줄 얼굴을 못 찾는다")
        assertTrue(rows.size >= 40, "호출을 못 찾는다(${rows.size}건)")
        assertEquals(emptyList(), rows.filter { "characterHint = " !in it.second }.map { "${it.first}: ${it.second}" })
    }

    /** [file] 안 `fun [name](` 의 몸통(주석 걷음). */
    private fun body(file: String, name: String): String {
        val code = SwiftStyleComments.strip(File(gamesMain, file).readText())
        val start = Regex("fun $name\\(").find(code)?.range?.first ?: error("$file 에 fun $name( 이 없다")
        // 매개변수 괄호 짝 끝(기본값 안 괄호 포함) 다음의 첫 '{' 가 몸통 시작이다.
        var paren = 0
        var p = code.indexOf('(', start)
        while (p < code.length) {
            if (code[p] == '(') paren++
            if (code[p] == ')' && --paren == 0) break
            p++
        }
        val open = code.indexOf('{', p)
        var depth = 0
        var i = open
        while (i < code.length) {
            if (code[i] == '{') depth++
            if (code[i] == '}' && --depth == 0) break
            i++
        }
        return code.substring(open, i + 1)
    }

    /** 판·탁자 위 선수는 캐릭터(사진 · 이니셜 · 말 색 점 아님) — 알까기 선수 줄 · 마작 자리 카드 · 큐브 자리 카드 · 체스 로봇 판 카드. */
    @Test
    fun boardAndTableSeatsDrawTheCharacter() {
        val seats = listOf(
            "alkkagi/GamesAlkkagiMatch.kt" to "PlayerRow",
            "mahjong/GamesMahjongTable.kt" to "SeatCard",
            "rummy/GamesRummyMatchChrome.kt" to "GamesRummySeatCard",
            "chess/ChessAIViews.kt" to "RobotPlayerCard",
        )
        for ((file, name) in seats) {
            val code = body(file, name)
            assertTrue("BoardPortrait(" in code, "$file $name 이 판 위 선수를 캐릭터로 그리지 않는다")
            for (photo in listOf("PersonAvatar(", "BoardAvatar(", "ChessColorDot(color, 32.dp)")) {
                assertTrue(photo !in code, "$file $name 이 판 위 선수를 $photo 로 그린다")
            }
        }
    }

    /**
     * 〔판 14 · 얼굴 규칙 검토 끝 '알까기 돌 표시'〕 알까기 선수 줄의 흑 · 백은 오목 · 체스 판 카드와 같은 초상 배지다(아이폰과 같은 꼴) —
     * 두 갈래(나 · 상대/관전) 모두 줄의 돌 색을 배지로 넘기고, 이름 아래 돌 그림은 없다.
     */
    @Test
    fun alkkagiPlayerRowsWearTheStoneAsAPortraitBadge() {
        val code = body("alkkagi/GamesAlkkagiMatch.kt", "PlayerRow")
        val portraits = Regex("BoardPortrait\\(").findAll(code).count()
        assertEquals(2, portraits, "나 · 상대 두 갈래 초상을 못 찾는다")
        assertEquals(0, Regex("stoneIsBlack = null").findAll(code).count(), "알까기 선수 초상이 돌 배지를 안 단다")
        assertEquals(2, Regex("stoneIsBlack = black").findAll(code).count(), "두 갈래가 같은 돌 색 값을 넘기지 않는다")
        assertTrue("val black = color == AlkkagiGame.Player.black" in code, "배지 색이 줄의 돌 색이 아니다")
        assertTrue("GamesAlkkagiStoneMark(" !in code, "이름 아래 돌 그림이 남았다(배지와 겹친다)")
    }

    /** 순위 탭의 내 줄도 사진 먼저(공용 아바타) — 캐릭터 초상을 그리지 않는다. */
    @Test
    fun rankingsDrawNoCharacterPortraitInRows() {
        val file = File(mp, "ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/screens/rankings/RankingsScreen.kt")
        val code = SwiftStyleComments.strip(file.readText())
        assertTrue("PersonAvatar(" in code, "순위 줄 얼굴을 못 찾는다")
        assertTrue("CharacterPortrait(" !in code, "순위 줄이 캐릭터 초상을 그린다(12-06 — 내 줄도 사진)")
    }
}
