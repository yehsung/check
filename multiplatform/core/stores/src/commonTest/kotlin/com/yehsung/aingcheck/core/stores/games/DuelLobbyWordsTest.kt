// 원본: Tests/CheckMobileKitTests/V1030LobbyWordsTests.swift · 표: .claude/full-review-1222/handoff/phone-lobby-words.md(대표 #d_8xbkQnXzRy7m "말만 먼저 맞추기")
//
// 1:1 여덟 게임의 대기창이 같은 자리에서 같은 말을 한다. 게임이 늘거나 한 곳만 고치면 여기서 갈라진 것이 보인다.
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiPhoneText
import com.yehsung.aingcheck.core.stores.chess.ChessPhoneText
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelPhoneText
import com.yehsung.aingcheck.core.stores.reversi.ReversiPhoneText
import com.yehsung.aingcheck.core.stores.tetris.TetrisPhoneText
import com.yehsung.aingcheck.core.stores.tug.TugNoticeText
import com.yehsung.aingcheck.core.stores.yut.YutNoticeText
import com.yehsung.aingcheck.core.stores.yuttug.YutTugLobbyText
import kotlin.test.Test
import kotlin.test.assertEquals

class DuelLobbyWordsTest {
    @Test
    fun everyLobbySaysTheSameWordInTheSamePlace() {
        fun same(expected: String, vararg said: Pair<String, String>) = assertEquals(said.associate { it.first to expected }, said.toMap())
        same("신청", "오목" to GomokuPhoneText.challenge, "체스" to ChessPhoneText.challenge, "뒤집기" to ReversiPhoneText.challenge,
            "알까기" to AlkkagiPhoneText.challenge, "길건너" to CrossyDuelPhoneText.challenge, "테트리스" to TetrisPhoneText.challenge, "줄다리기" to TugNoticeText.challenge)
        for ((stake, text) in listOf(0 to "판돈 없이 신청하기", 5 to "5 걸고 신청하기")) same(text,
            "오목" to GomokuPhoneText.challengeWithStake(stake), "체스" to ChessPhoneText.challengeWithStake(stake.toLong()),
            "뒤집기" to ReversiPhoneText.challengeWithStake(stake), "알까기" to AlkkagiPhoneText.challengeWithStake(stake),
            "길건너" to CrossyDuelPhoneText.challengeWithStake(stake), "테트리스" to TetrisPhoneText.challengeWithStake(stake),
            "줄다리기" to TugNoticeText.challengeWithStake(stake.toLong()))
        same("대결 중", "오목" to GomokuPhoneText.inMatchButton, "체스" to ChessPhoneText.inMatchButton, "알까기" to AlkkagiPhoneText.inMatch,
            "길건너" to CrossyDuelPhoneText.inMatch, "줄다리기" to TugNoticeText.inMatch, "윷" to YutTugLobbyText.inMatch, "허브" to GamesText.activeMatchChip)
        same("근무 안 함", "체스" to ChessPhoneText.notWorking, "뒤집기" to ReversiPhoneText.notWorking, "알까기" to AlkkagiPhoneText.notWorking,
            "길건너" to CrossyDuelPhoneText.notWorking, "테트리스" to TetrisPhoneText.notWorking, "줄다리기" to TugNoticeText.notWorking, "윷" to YutTugLobbyText.notWorking)
        same("앱 업데이트 필요", "오목" to GomokuPhoneText.needsUpdate, "체스" to ChessPhoneText.needsUpdateButton, "체스 줄" to ChessPhoneText.needsUpdate,
            "뒤집기" to ReversiPhoneText.needsUpdateButton, "알까기" to AlkkagiPhoneText.needsUpdate, "길건너" to CrossyDuelPhoneText.needsUpdate,
            "테트리스" to TetrisPhoneText.needsUpdate, "줄다리기" to TugNoticeText.outdated, "윷" to YutTugLobbyText.cannotPlayYet)
        same("AI와 연습", "오목" to GomokuPhoneText.aiButton, "체스" to ChessPhoneText.robotButton, "뒤집기" to ReversiPhoneText.aiButton,
            "줄다리기" to YutTugLobbyText.tugPracticeTitle, "줄다리기 안" to TugNoticeText.practiceHeading, "윷" to YutTugLobbyText.yutPracticeTitle, "윷 안" to YutNoticeText.practiceTitle)
        same("루비·전적 없이", "오목" to GomokuPhoneText.aiButtonHelp, "체스" to ChessPhoneText.robotButtonHelp, "뒤집기" to ReversiPhoneText.aiButtonHelp)
        // 알까기에는 AI 가 없다 — 한 폰에서 둘이 번갈아 한다.
        assertEquals("둘이 연습", AlkkagiPhoneText.practiceButton)
    }
}
