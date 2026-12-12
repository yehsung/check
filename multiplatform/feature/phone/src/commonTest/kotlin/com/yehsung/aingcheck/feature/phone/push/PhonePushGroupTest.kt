// 계약: server-contract.md §5-2(새 푸시 kind · 거르기) · §5-1(실시간 team_chat · team) · §13 · WBS WP-18 · A-17 · followups WP-18
// 〔판 10 · WP-18〕 푸시 조정자의 새 아홉: 앞에서 받으면 실시간과 같은 문으로 다시 읽고(대화방 → 안 읽은 수 + 열린 방 · 가입 → team_mine · 대결 →
// 그 게임), 열린 방의 대화방 푸시는 숨긴다. 누르면 앱 모델의 대상 해석(딥링크와 같은 한 문)을 지난다 — 문이 닫혀 있으면 지금 탭, 로그아웃이면 열지 않는다.
// 기기 설정 '그룹 대화방'(PushPrefs.teamChat)은 set_push_prefs 에 `team_chat` 한 칸으로 간다.
package com.yehsung.aingcheck.feature.phone.push

import com.yehsung.aingcheck.core.stores.games.GamesRouteRequest
import com.yehsung.aingcheck.core.wire.models.PushPrefs
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.feature.phone.routing.PhoneNavRequest
import com.yehsung.aingcheck.feature.phone.routing.PhoneRouteTarget
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhonePushGroupTest {
    private fun team(id: String, role: String): String =
        """{"team_id":"$id","name":"그룹 $id","role":"$role","visibility":"public","join_policy":"open","admin_managed":false,""" +
            """"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-12-01T03:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,""" +
            """"chat_unread":0,"invite_by_members":false}"""

    /** 내 소속: team-1(그룹원) · team-2(그룹장) — [extra] 가 참이면 team-3(방금 승인된 그룹)까지. */
    private fun teamMine(extra: Boolean): String {
        val teams = listOfNotNull(team("team-1", "member"), team("team-2", "owner"), if (extra) team("team-3", "member") else null)
        return """{"status":"ok","mode":"group","teams":[${teams.joinToString(",")}],"requests_out":[]}"""
    }

    private class Rig(val h: PhoneHarness) {
        var approvedJoined = false
    }

    private fun TestScope.rig(mode: TestServerMode = TestServerMode.group, route: (RecordedRequest) -> Reply? = { null }): Rig {
        lateinit var rig: Rig
        val h = PhoneHarness(this) { r ->
            route(r) ?: when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> if (mode == TestServerMode.group) Reply.Json(teamMine(rig.approvedJoined)) else null
                "team_chat_unread" -> Reply.Json("""{"status":"ok","items":[]}""")
                "team_chat_page" -> Reply.Json("""{"status":"ok","items":[],"next":null}""")
                "team_chat_mark_read" -> Reply.Json("""{"status":"ok"}""")
                "message_unread_summary" -> Reply.Json("""{"status":"ok","total":0,"peers":[]}""")
                "work_phone_touch" -> Reply.Json("""{"status":"not_working"}""")
                else -> if (r.rpcName?.let { name -> GAME_PREFIXES.any { name.startsWith(it) } } == true) Reply.missingFunction else null
            }
        }
        rig = Rig(h)
        h.serverMode = mode
        h.app.push.attach(h.pushSystem)
        h.signIn()
        return rig
    }

    private companion object {
        val GAME_PREFIXES = listOf("gomoku_", "chess_", "tetris_", "rummy_", "reversi_", "crossy_", "alkkagi_", "alk_", "mahjong_", "duel_room")
    }

    /** 앞에서 받은 새 아홉: 같은 문으로 다시 읽고 · 열린 방만 숨긴다. 뒤에서는 네트워크 0(FCM 짧은 실행 창). */
    @Test
    fun foregroundArrivalsRefreshThroughTheRealtimeDoorsAndHideTheOpenRoom() = runTest {
        val h = rig().h
        assertTrue(h.app.groups.isOpen && h.app.groups.chatOpen, "전제: group 모드 · 대화방 문 열림")
        h.app.push.appDidBecomeActive()
        advanceUntilIdle()

        // 대화방(방이 열려 있지 않다) → 배너 · 안 읽은 수 다시 읽기(실시간 'team_chat' 과 같은 1초 합치기).
        h.markRequests()
        assertEquals(PhonePushPresentation.banner, h.app.push.didReceive(PhonePushContent.TeamChat("team-1")))
        advanceUntilIdle()
        assertEquals(1, h.count("team_chat_unread"), "대화방 푸시 → team_chat_unread")
        assertEquals(0, h.count("team_chat_page"), "열린 방이 없으면 방을 읽지 않는다")

        // 그 방이 열려 있다 → 숨김 + 방 이어 읽기. 대소문자가 달라도 같은 방. 다른 방은 배너.
        h.app.teamChat.open("team-1")
        advanceUntilIdle()
        h.markRequests()
        assertEquals(PhonePushPresentation.hidden, h.app.push.didReceive(PhonePushContent.TeamChat("TEAM-1")), "보고 있는 방의 대화방 푸시는 숨긴다")
        assertEquals(PhonePushPresentation.banner, h.app.push.didReceive(PhonePushContent.TeamChat("team-2")), "다른 방은 보인다")
        advanceUntilIdle()
        assertTrue(h.count("team_chat_page") >= 1, "열린 방을 다시 읽는다")
        assertEquals(1, h.count("team_chat_unread"), "두 푸시가 1초 안에 와도 한 번으로 합친다")

        // 가입 요청 · 결과 → team_mine(실시간 'team' 과 같은 문).
        h.markRequests()
        assertEquals(PhonePushPresentation.banner, h.app.push.didReceive(PhonePushContent.TeamJoinRequest("team-2")))
        advanceUntilIdle()
        assertTrue(h.count(ServerModeFixtures.TEAM_MINE) >= 1, "가입 요청 푸시 → team_mine")
        h.markRequests()
        assertEquals(PhonePushPresentation.banner, h.app.push.didReceive(PhonePushContent.TeamJoinResult("team-3", approved = true)))
        advanceUntilIdle()
        assertTrue(h.count(ServerModeFixtures.TEAM_MINE) >= 1, "가입 결과 푸시 → team_mine")

        // 대결 → 그 게임의 실시간 받는 쪽(테트리스는 언제나 있다 — 판 동기화가 서버를 읽는다). 여섯 모두 배너(앞이어도 숨기지 않는다).
        h.markRequests()
        assertEquals(PhonePushPresentation.banner, h.app.push.didReceive(PhonePushContent.DuelInvite(GamesRouteRequest.DuelGame.tetris, "m-1")))
        advanceUntilIdle()
        assertTrue(h.rpcNames().any { it.startsWith("tetris_") }, "테트리스 신청 → 테트리스 다시 읽기: ${h.rpcNames()}")
        for (game in GamesRouteRequest.DuelGame.entries) {
            assertEquals(PhonePushPresentation.banner, h.app.push.didReceive(PhonePushContent.DuelInvite(game, "m-2")), "$game")
        }
        advanceUntilIdle()

        // 뒤: 열린 방이어도 숨기지 않는다(시스템이 게시 판정을 한다) · 네트워크 0.
        h.app.push.appDidEnterBackground()
        h.markRequests()
        assertEquals(PhonePushPresentation.banner, h.app.push.didReceive(PhonePushContent.TeamChat("team-1")))
        assertEquals(PhonePushPresentation.banner, h.app.push.didReceive(PhonePushContent.TeamJoinRequest("team-2")))
        assertEquals(PhonePushPresentation.banner, h.app.push.didReceive(PhonePushContent.DuelInvite(GamesRouteRequest.DuelGame.rummy, "r-1")))
        advanceUntilIdle()
        assertEquals(emptyList(), h.rpcNames(), "뒤에서 온 알림은 네트워크를 쓰지 않는다")
    }

    /** 누르면(본문 탭) 딥링크와 같은 대상 해석: 방 · 요청(역할을 잃었으면 상세) · 승인(지금 탭에서 고름) · 거절(공개 그룹 찾기) · 대결 받은 신청. */
    @Test
    fun tapsOpenTheirScreensThroughTheDeepLinkResolver() = runTest {
        val rig = rig()
        val h = rig.h
        advanceUntilIdle()
        h.app.router.drainRequests()
        suspend fun tap(content: PhonePushContent, action: PhonePushAction = PhonePushAction.open): List<PhoneNavRequest> {
            h.app.push.handleResponse(content, action)
            advanceUntilIdle()
            return h.app.router.drainRequests()
        }
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.TeamChat("team-1"))), tap(PhonePushContent.TeamChat("team-1")))
        // 그룹장(team-2) → 요청 화면. 그룹원(team-1 — 역할을 잃음) → 그 그룹 상세. 내 목록에 없는 그룹 → 요청 화면(서버가 가른다).
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.GroupRequests("team-2"))), tap(PhonePushContent.TeamJoinRequest("team-2")))
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.Group("team-1"))), tap(PhonePushContent.TeamJoinRequest("team-1")))
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.GroupRequests("team-9"))), tap(PhonePushContent.TeamJoinRequest("team-9")))
        // 거절 → 공개 그룹 찾기.
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.GroupFind)), tap(PhonePushContent.TeamJoinResult(null, approved = false)))
        // 승인 · 이미 목록에 있는 그룹 → 지금 탭 + 그 그룹을 고른다.
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.Now)), tap(PhonePushContent.TeamJoinResult("team-2", approved = true)))
        assertEquals("team-2", h.app.groups.selectedGroupID)
        // 승인 · 아직 목록에 없는 그룹(뒤에서 받은 알림 — 소속이 옛것) → 소속을 다시 읽고 고른다.
        rig.approvedJoined = true
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.Now)), tap(PhonePushContent.TeamJoinResult("team-3", approved = true)))
        assertEquals("team-3", h.app.groups.selectedGroupID, "새 소속을 읽고 그 그룹을 골랐다")
        // 대결 → 그 게임 받은 신청(판이 없으면 그 화면). [수락] 액션이 와도 수락 RPC 없이 화면만(A-17).
        val duel = PhoneRouteTarget.Games(GamesRouteRequest.DuelInvite(GamesRouteRequest.DuelGame.tetris, "m-1"))
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(duel)), tap(PhonePushContent.DuelInvite(GamesRouteRequest.DuelGame.tetris, "m-1")))
        h.markRequests()
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(duel)), tap(PhonePushContent.DuelInvite(GamesRouteRequest.DuelGame.tetris, "m-1"), PhonePushAction.acceptInvite))
        assertFalse(h.rpcNames().any { it.endsWith("_respond") || it.endsWith("_accept") }, "대결 여섯은 알림에서 수락하지 않는다: ${h.rpcNames()}")
    }

    /** 문이 닫혀 있으면(legacy) 그룹 탭은 지금 탭으로 접는다 · 로그아웃이면 아무것도 열지 않는다. 대결은 두 모드 모두 그 게임. */
    @Test
    fun tapsFoldToNowWhenTheGateIsClosedAndOpenNothingWhenSignedOut() = runTest {
        val h = rig(mode = TestServerMode.legacy).h
        assertFalse(h.app.groups.isOpen)
        advanceUntilIdle()
        h.app.router.drainRequests()
        for (content in listOf(
            PhonePushContent.TeamChat("team-1"), PhonePushContent.TeamJoinRequest("team-1"),
            PhonePushContent.TeamJoinResult("team-1", approved = true), PhonePushContent.TeamJoinResult(null, approved = false),
        )) {
            h.app.push.handleResponse(content, PhonePushAction.open)
            advanceUntilIdle()
            assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.Now)), h.app.router.drainRequests(), "$content")
        }
        val duel = PhonePushContent.DuelInvite(GamesRouteRequest.DuelGame.reversi, "m-1")
        h.app.push.handleResponse(duel, PhonePushAction.open)
        advanceUntilIdle()
        assertTrue(h.app.router.drainRequests().isNotEmpty(), "대결 신청은 legacy 에서도 게임 탭으로 간다")

        h.app.session.signOut()
        advanceUntilIdle()
        h.app.router.drainRequests()
        for (content in listOf(PhonePushContent.TeamChat("team-1"), duel, PhonePushContent.TeamJoinResult("team-1", approved = true))) {
            h.app.push.handleResponse(content, PhonePushAction.open)
            advanceUntilIdle()
            assertEquals(emptyList(), h.app.router.drainRequests(), "로그아웃이면 열지 않는다: $content")
            assertFalse(h.app.handleOpenRoute(content.target), "딥링크 문도 같다: $content")
        }
    }

    /** 기기 설정 '그룹 대화방'(PushPrefs.teamChat — 없으면 켜짐): set_push_prefs 에 `team_chat` 한 칸을 싣는다 · 판 9 셋은 그대로. */
    @Test
    fun teamChatDeviceSettingSavesTheTeamChatKey() = runTest {
        val h = rig { r ->
            if (r.rpcName == "set_push_prefs") {
                val prefs = Json.parseToJsonElement(r.bodyText).jsonObject["p_prefs"]!!.toString()
                Reply.Json("""{"status":"ok","push_prefs":$prefs}""")
            } else {
                null
            }
        }.h
        assertTrue(h.app.push.knowsPrefs)
        assertTrue(h.app.push.isEnabled(PhonePushKind.teamChat), "서버가 키를 모르면 켜짐")
        assertEquals(PhonePushKind.configurable, PhonePushKind.configurable(teamChatOpen = false))
        assertEquals(PhonePushKind.configurable + PhonePushKind.teamChat, PhonePushKind.configurable(teamChatOpen = true))
        assertTrue(h.app.push.setPreference(PhonePushKind.teamChat, false))
        advanceUntilIdle()
        val sent = h.server.requests.last { it.rpcName == "set_push_prefs" }
        assertEquals(
            """{"message":true,"gomoku_invite":true,"feedback_reply":true,"team_chat":false}""",
            Json.parseToJsonElement(sent.bodyText).jsonObject["p_prefs"].toString(),
        )
        assertEquals(PushPrefs(teamChat = false), h.app.session.pushPrefs)
        assertFalse(h.app.push.isEnabled(PhonePushKind.teamChat))
        // 시스템 채널로만 끄는 새 종류는 앱 안 칸을 바꾸지 않는다.
        for (kind in listOf(PhonePushKind.teamJoinRequest, PhonePushKind.teamJoinResult, PhonePushKind.tetrisInvite, PhonePushKind.mahjongInvite)) {
            assertEquals(h.app.push.prefs, kind.setting(false, h.app.push.prefs), "$kind")
            assertTrue(kind.isEnabled(h.app.push.prefs), "$kind")
        }
        // 〔판 14 출시 전 R27〕 설명 시트는 아이폰 1.0.25 와 같은 묶음 다섯 줄 — '그룹' · '대결 신청'이 묶음 줄.
        assertEquals(
            listOf("message", "team_chat", "gomoku_invite", "feedback_reply", "work_check"),
            PhonePushKind.primerKinds.map { it.rawValue },
        )
        assertEquals(
            listOf("메시지", "그룹", "대결 신청", "제보 답장", "근무 확인"),
            PhonePushKind.primerKinds.map { it.primerTitle },
        )
        assertEquals("그룹 대화방에 새 글이 오거나 가입 요청 · 결과가 오면", PhonePushKind.teamChat.primerDetail)
        assertEquals("누가 1:1 대결을 신청하거나 방에 초대하면", PhonePushKind.gomokuInvite.primerDetail)
        assertEquals(PhonePushKind.message.settingDetail, PhonePushKind.message.primerDetail)
        // legacy(그룹 문 닫힘)는 판 9 다섯 그대로(DV-09).
        assertEquals(
            listOf("message", "gomoku_invite", "chess_invite", "feedback_reply", "work_check"),
            PhonePushKind.primerKinds(groupWording = false).map { it.rawValue },
        )
        assertEquals(PhonePushKind.primerKinds, PhonePushKind.primerKinds(groupWording = true))
    }
}
