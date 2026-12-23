package com.yehsung.aingcheck.core.stores.yuttug

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.rules.tug.TugBotLevel
import com.yehsung.aingcheck.core.wire.games.TugUserRow
import com.yehsung.aingcheck.core.wire.games.YutPerson
import com.yehsung.aingcheck.core.wire.games.YutRecord
import kotlin.test.Test
import kotlin.test.assertEquals

/** 새 로비 글(12-11 #d_SsvLtxgNl7Wz) — 아이폰 · 맥 CheckCore YutTugLobbyText.swift 와 같은 값. */
class YutTugLobbyTextTest {
    @Test
    fun sameWordsAsTheOtherTwoDevices() {
        assertEquals("2승 1패", YutTugLobbyText.yutRecord(YutRecord(games = 3, wins = 2)))
        assertEquals("1:1 · 2분째 기다림", YutTugLobbyText.yutRoomLine(125_000.0))
        assertEquals("1:1 · 방금", YutTugLobbyText.yutRoomLine(15_000.0))
        assertEquals("1:1 · 나를 불렀어요 · 방금", YutTugLobbyText.yutInviteLine(20_000.0))
        assertEquals("내 방 · 1/2", YutTugLobbyText.roomSubtitle(true, "지우", 1, 2))
        assertEquals("달토끼의 방 · 1/2", YutTugLobbyText.roomSubtitle(false, "달토끼", 1, 2))
        assertEquals(listOf("자주 놓쳐요", "가끔 놓쳐요", "거의 안 놓쳐요"), TugBotLevel.entries.map { YutTugLobbyText.tugLevelHint(it) })
        assertEquals(6, YutTugLobbyText.tugRules(YutTugLobbyText.tugPullPhone).size)
    }

    @Test
    fun blockedComesFirst() {
        assertEquals(GameBlockText.lobbyUserBlocked, YutTugLobbyText.tugUserStatus(TugUserRow(id = "a", capable = false, inMatch = true, gameBlocked = true)))
        assertEquals(YutTugLobbyText.cannotPlayYet, YutTugLobbyText.tugUserStatus(TugUserRow(id = "a", capable = false, inMatch = true)))
        assertEquals(YutTugLobbyText.notWorking, YutTugLobbyText.tugUserStatus(TugUserRow(id = "a", capable = true)))
        assertEquals(GameBlockText.lobbyUserBlocked, YutTugLobbyText.yutUserStatus(YutPerson(userId = "a", inMatch = true, gameBlocked = true)))
        assertEquals(YutTugLobbyText.working, YutTugLobbyText.yutUserStatus(YutPerson(userId = "a", isWorking = true, capable = true)))
    }
}
