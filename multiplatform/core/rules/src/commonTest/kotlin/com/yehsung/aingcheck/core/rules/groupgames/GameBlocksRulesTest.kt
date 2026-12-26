// 계약: .claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md §1 · §6 · 맥 · 아이폰 공용 코어 e9d01af77(GroupGameBlocks.swift)
// 〔판 14 · GGL v2〕 키 열둘 · 거절 글(그룹 이름) · 들기 전 한 줄 · 그룹 목록에서 만든 막힘 — 세 기기 같은 글자.
package com.yehsung.aingcheck.core.rules.groupgames

import com.yehsung.aingcheck.core.foundation.ship.likeTheShippedApp
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

class GameBlocksRulesTest {
    // 없으면: 서버 차례와 다른 차례로 체크 줄을 그리거나 · 혼자뿐인 게임(타이밍 바 · 플래피 · 탱크)이 설정 목록에 다시 선다.
    @Test
    fun keysAreTheThirteenSharedGamesInOrder() {
        // 〔12-18〕 아잉 탱크 1:1(tank_duel → 키 tank)이 서버 쌍 키 목록 끝에 섰다(맥 · 아이폰 GameBlockKey.tank 와 같은 자리).
        assertEquals(
            listOf("tetris", "crossy", "gomoku", "chess", "reversi", "alkkagi", "rummy", "mahjong", "yut", "tug", "hill", "bump_soccer", "tank"),
            GameBlockKeys.ordered.map { it.first },
        )
        assertEquals("아잉 큐브", GameBlockKeys.name("rummy"))
        assertEquals("아잉 탱크", GameBlockKeys.name("tank"), "1:1 이 생긴 탱크는 아는 키")
        assertEquals("tank", GameBlockKeys.keyOf("tank_duel"), "1:1 판 · 방 이름은 키 tank 로 접힌다")
        assertNull(GameBlockKeys.name("timing_bar"))
        assertNull(GameBlockKeys.name("bowling"), "모르는 키 = 무시")
        assertEquals("tetris", GameBlockKeys.keyOf("daily_tetris_duel"))
        assertEquals("crossy", GameBlockKeys.keyOf("crossy_duel"))
        assertEquals(listOf("tetris", "gomoku"), GameBlockKeys.normalized(listOf("gomoku", "flappy", "tetris", "gomoku")))
        assertEquals(listOf("all"), GameBlockKeys.normalized(listOf("chess", "all")))
        assertEquals(emptyList(), GameBlockKeys.normalized(null))
        assertTrue(GameBlockKeys.covers(listOf("all"), "hill"))
        assertFalse(GameBlockKeys.covers(listOf("chess"), "gomoku"))
    }

    // 없으면: 거절 글이 v1 어휘('내 그룹이 막아 둔')로 남거나 · '그룹 그룹' 겹침 · 둘 이상일 때 엉뚱한 그룹 이름을 댄다(어느 그룹이 겹치는지 앱은 모른다).
    @Test
    fun pairReasonNamesTheGroupOnlyWhenItIsOne() {
        assertEquals("같은 그룹 사람끼리는 할 수 없는 게임이에요", GameBlockText.blockedFallback)
        assertEquals(GameBlockText.blockedFallback, GameBlockText.targetBlocked, "옛 이름 target_game_blocked 도 같은 글")
        assertEquals("구름 그룹 사람끼리는 할 수 없는 게임이에요", GameBlockText.pairReason(listOf("구름")))
        assertEquals("둘째 그룹 사람끼리는 할 수 없는 게임이에요", GameBlockText.pairReason(listOf(" 둘째 그룹 ")))
        assertEquals(GameBlockText.blockedFallback, GameBlockText.pairReason(listOf("하나", "둘")), "둘 이상 = 이름 없는 글")
        assertEquals(GameBlockText.blockedFallback, GameBlockText.pairReason(listOf(null)), "가린 이름")
        assertEquals(GameBlockText.blockedFallback, GameBlockText.pairReason(listOf("  ")))
        assertEquals(GameBlockText.blockedFallback, GameBlockText.pairReason(emptyList()))
    }

    // 없으면: 설정 안내 · 로비 풀이가 v1 뜻('혼자 · 컴퓨터 상대 · 관전까지')으로 남아 대표가 정한 규칙과 다르게 말한다.
    @Test
    fun guideTextsAreTheV2Words() {
        assertEquals(
            "고른 게임은 이 그룹 사람끼리 1:1 · 대기방에서 함께 할 수 없어요. 혼자 · 컴퓨터 상대 · 다른 사람과는 할 수 있어요. 하던 판은 끝까지 해요.",
            GameBlockText.settingsLeaderNote,
        )
        assertEquals("그룹장 · 부그룹장이 고른 게임은 이 그룹 사람끼리 할 수 없어요.", GameBlockText.settingsMemberNote)
        assertEquals("이 게임 못 함", GameBlockText.lobbyUserBlocked)
        assertEquals("이 게임 못 함 · 같은 그룹이라 이 게임을 함께 할 수 없는 사람이에요", GameBlockText.reversiLobbyLegend)
    }

    // 없으면: 가입 전 줄이 모르는 키 · 빈 목록에도 서거나 · '모두 막기'를 게임 이름으로 늘어놓거나 · 내린 게임(윷 · 줄다리기) 이름을 말한다.
    @Test
    fun preJoinLine() {
        assertEquals("오목·체스는 이 그룹 사람끼리 할 수 없어요", GameBlockText.preJoinLine(listOf("chess", "gomoku")))
        assertEquals(
            "테트리스·길건너 아잉이·오목 외 1개는 이 그룹 사람끼리 할 수 없어요",
            GameBlockText.preJoinLine(listOf("chess", "gomoku", "crossy", "tetris")),
        )
        assertEquals("이 그룹 사람끼리는 모든 게임을 함께 할 수 없어요", GameBlockText.preJoinLine(listOf("all")))
        // 〔12-12 조사〕 없으면: 받침 있는 이름이 끝이면 '오목는' · '마작는'(세 기기 함께 고침).
        assertEquals("오목은 이 그룹 사람끼리 할 수 없어요", GameBlockText.preJoinLine(listOf("gomoku")))
        assertEquals("테트리스·오목은 이 그룹 사람끼리 할 수 없어요", GameBlockText.preJoinLine(listOf("gomoku", "tetris")))
        assertEquals("체스·마작은 이 그룹 사람끼리 할 수 없어요", GameBlockText.preJoinLine(listOf("mahjong", "chess")))
        if (GamesTakedown.hides(GameBlockKeys.hill)) {
            // 〔12-12 새 게임 셋 내림〕 언덕 드라이브는 내린 동안 이름을 말하지 않는다 — 받침 없는 끝 이름은 위 '오목·체스는'이 잰다.
            assertNull(GameBlockText.preJoinLine(listOf("hill")), "내린 게임만 막았으면 줄이 없다")
            assertEquals("오목은 이 그룹 사람끼리 할 수 없어요", GameBlockText.preJoinLine(listOf("hill", "gomoku")), "조사는 남은 끝 이름만 본다")
        } else {
            assertEquals("언덕 드라이브는 이 그룹 사람끼리 할 수 없어요", GameBlockText.preJoinLine(listOf("hill")), "'브'는 받침 없음")
            assertEquals("오목·언덕 드라이브는 이 그룹 사람끼리 할 수 없어요", GameBlockText.preJoinLine(listOf("hill", "gomoku")), "조사는 끝 이름만 본다")
        }
        assertEquals("테트리스·길건너 아잉이·오목 외 1개는 이 그룹 사람끼리 할 수 없어요", GameBlockText.preJoinLine(listOf("tetris", "crossy", "gomoku", "mahjong")), "'외 N개는'은 늘 '는'")
        assertEquals(listOf("은", "는", "는", "는", "은"), listOf("목", "스", "A", "", "3").map { GameBlockText.topicParticle(it) })
        // 공용 코어 Swift KoreanParticle(4b7a1e182)과 같은 규칙 — 숫자는 한국어 소리(0 영 · 1 일 · 3 삼 · 6 육 · 7 칠 · 8 팔 = 받침), 끝 빈칸은 떼고 본다.
        assertEquals("은은는은는는은은은는", "0123456789".map { GameBlockText.topicParticle(it.toString()) }.joinToString(""))
        assertEquals("은", GameBlockText.topicParticle("오목 "), "끝 빈칸은 떼고 본다")
        assertEquals("은", GameBlockText.topicParticle("달"), "ㄹ 받침도 받침")
        assertNull(GameBlockText.preJoinLine(emptyList()))
        assertNull(GameBlockText.preJoinLine(listOf("timing_bar")), "혼자뿐인 게임만 = 줄 없음")
        assertEquals("아잉 탱크는 이 그룹 사람끼리 할 수 없어요", GameBlockText.preJoinLine(listOf("tank")), "〔12-18〕 탱크는 1:1 이 생겨 아는 키")
        assertNull(GameBlockText.preJoinLine(null))
        if (GamesTakedown.hides(GameBlockKeys.yut)) {
            assertNull(GameBlockText.preJoinLine(listOf("yut", "tug")), "내린 게임만 막았으면 줄이 없다")
        }
    }

    // 없으면: 스위치가 꺼진 날에도 저장된 막힘으로 이름을 붙이거나 · 1:1 · 미션 이름으로 물을 때 못 찾거나 · 막은 그룹이 둘인데 한 그룹 이름을 댄다.
    @Test
    fun blocksFollowTheSwitchAndNameOneGroup() {
        val groups = listOf(
            GameBlocks.Group("구름", listOf("tetris", "chess")),
            GameBlocks.Group("바다 그룹", listOf("chess")),
            GameBlocks.Group("빈 그룹", emptyList()),
        )
        assertSame(GameBlocks.none, GameBlocks.of(false, groups), "꺼짐 = 막힘 없음")
        assertFalse(GameBlocks.of(true, emptyList()).any)
        val on = GameBlocks.of(true, groups)
        assertTrue(on.any)
        assertEquals(2, on.groups.size, "아무것도 막지 않은 그룹은 뺀다")
        assertEquals(listOf<String?>("구름"), on.blockingGroupNames("daily_tetris_duel"), "미션 · 1:1 이름도 같은 게임")
        assertEquals("구름 그룹 사람끼리는 할 수 없는 게임이에요", on.pairReason("tetris"))
        assertEquals(GameBlockText.blockedFallback, on.pairReason("chess"), "두 그룹이 막았으면 이름 없는 글")
        assertEquals(GameBlockText.blockedFallback, on.pairReason("gomoku"), "막은 내 그룹이 없으면(앱이 모름) 이름 없는 글")
        val withAll = GameBlocks.of(true, listOf(GameBlocks.Group("구름", listOf("all")), groups[1]))
        assertEquals(listOf<String?>("구름"), withAll.blockingGroupNames("hill"), "'모두 막기'는 모든 게임")
        assertEquals(listOf<String?>("구름", "바다 그룹"), withAll.blockingGroupNames("chess"), "내가 든 차례")
    }

    // 없으면: 내는 앱(축구를 안 싣는다)이 축구 키를 모르는 키로 버려 — 저장할 때 다른 기기에서 막아 둔 축구가 풀린다. 이름만 없고 키 · 차례 · 막힘은 같다.
    @Test
    fun theShippedAppKeepsTheSoccerKeyButHasNoName() {
        val keys = listOf("bump_soccer", "chess", "tank")
        val line = GameBlockText.preJoinLine(keys)
        val order = GameBlockKeys.ordered.map { it.first }
        assertEquals("박치기 축구", GameBlockKeys.name("bump_soccer"), "기준선: 개발판은 이름이 있다")
        likeTheShippedApp {
            assertNull(GameBlockKeys.name("bump_soccer"))
            assertEquals(order, GameBlockKeys.ordered.map { it.first })
            assertEquals(listOf("chess", "bump_soccer", "tank"), GameBlockKeys.normalized(keys))
            assertTrue(GameBlockKeys.covers(keys, "bump_soccer"))
            assertEquals(listOf<String?>("구름"), GameBlocks.of(true, listOf(GameBlocks.Group("구름", keys))).blockingGroupNames("bump_soccer"))
            assertEquals(line, GameBlockText.preJoinLine(keys), "보이는 글이 달라졌다")
            assertTrue(GamesTakedown.shownBlockKeys.none { it.first == "bump_soccer" || it.second.isEmpty() }, "빈 이름 줄이 섰다")
        }
        assertEquals("박치기 축구", GameBlockKeys.name("bump_soccer"), "시험이 앱 모양을 되돌리지 않았다")
    }
}
