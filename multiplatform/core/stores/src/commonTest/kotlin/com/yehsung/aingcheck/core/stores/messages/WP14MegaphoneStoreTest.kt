// 계약: server-contract.md §3-8 · §13-6 F · §13-7(그룹 함수 정지 · ⑦ 표 함수 중립값) · §5-1 · §1-1 (g1) · checkcore-group-layer.md §4-5 ·
//       WBS WP-14 시험(p_team_id 는 group 만 · 고르기 잠금 · 그룹 바꾸면 info 다시 · 칩 · 내리기 권한 · quiet 건너뜀 · 새 상태값) · 가정 A-10 · A-19
// 〔판 10 · WP-14〕 확성기 세 스토어(작성 · 지난 확성기 · 배너)를 진짜 세션(StoreHarness — 서버 문 · team_mine 스텁)에 붙여 **스텁이 받은 요청**으로 잰다.
// 비교 기준선은 언제나 다른 입력이다(memory comparison-baseline-must-differ): 같은 서버 legacy/group · 그룹 하나/둘 · 역할 owner/member · quiet true/false.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.rules.text.MegaphoneFeedText
import com.yehsung.aingcheck.core.rules.text.MegaphoneText
import com.yehsung.aingcheck.core.session.ServerGateRecheckReason
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** 확성기 스텁 서버(G05 초안 응답 모양). 그룹마다 받는 사람 수가 달라 어느 그룹 정보가 섰는지 값으로 보인다. */
class MegaphoneServer {
    /** null 이면 하네스 기본(그 모드의 team_mine). */
    var teamMine: String? = null
    var bootstrap: String? = null
    val recipients = mutableMapOf("g-1" to 3L, "g-2" to 5L)
    var sendReply: (JsonObject) -> Reply = { Reply.Json("""{"status":"ok","duplicate":false,"megaphone_id":"m-new","recipients":5,"price":30,"ruby_balance":70}""") }
    var feedReply: (JsonObject) -> Reply = { Reply.Json("[]") }
    var hideReply: Reply = Reply.Json("""{"status":"ok","hidden":true}""")

    fun info(team: String?): String {
        val n = team?.let { recipients[it] } ?: 9L
        val tail = if (team != null) ""","team_id":"$team","team_cooldown_seconds":300,"team_cooldown_remaining_seconds":0""" else ""
        return """{"status":"ok","enabled":true,"price":30,"cooldown_seconds":600,"cooldown_remaining_seconds":0,"global_cooldown_seconds":0,""" +
            """"global_cooldown_remaining_seconds":0,"recipients":$n,"max_length":197,"ruby_balance":100$tail}"""
    }

    fun route(r: RecordedRequest): Reply? {
        val body = r.bodyText.takeIf { it.isNotEmpty() }?.let { SwiftJson.parse(it) as? JsonObject } ?: JsonObject(emptyMap())
        return when (r.rpcName) {
            "megaphone_info" -> Reply.Json(info((body["p_team_id"] as? JsonPrimitive)?.content))
            "send_megaphone" -> sendReply(body)
            "megaphone_feed" -> feedReply(body)
            "team_megaphone_hide" -> hideReply
            ServerModeFixtures.TEAM_MINE -> teamMine?.let { Reply.Json(it) }
            ServerModeFixtures.APP_BOOTSTRAP -> bootstrap?.let { Reply.Json(it) }
            else -> null
        }
    }

    companion object {
        fun group(id: String, name: String, role: String = "member", adminManaged: Boolean = false) =
            """{"team_id":"$id","name":"$name","role":"$role","visibility":"public","join_policy":"open","admin_managed":$adminManaged,"member_count":6,""" +
                """"member_cap":50,"weekly_goal_hours":20,"invite":null,"pending_requests":0,"chat_unread":0}"""

        fun teamMine(vararg groups: String) = """{"status":"ok","mode":"group","teams":[${groups.joinToString(",")}],"requests_out":[]}"""

        fun feedRow(id: String, us: Long, team: String?, sender: String? = "peer-1", deleted: Boolean = false) =
            """{"megaphone_id":"$id","sender_id":${sender?.let { "\"$it\"" } ?: "null"},"sender_display_name":"${if (deleted) "탈퇴한 사용자" else "보낸이"}",""" +
                """"sender_avatar_url":null,"body":"안녕 $id","recipients":4,"is_mine":${sender == StoreHarness.ME},"created_epoch_ms":${us / 1000},"created_epoch_us":$us,""" +
                """"from_deleted":$deleted,"team_id":${team?.let { "\"$it\"" } ?: "null"}}"""
    }
}

@OptIn(ExperimentalCoroutinesApi::class)
class WP14MegaphoneStoreTest {
    private class Rig(val h: StoreHarness, val server: MegaphoneServer, val store: MessagesStore, val host: TestMegaphoneHost) {
        val mega: MegaphoneStore get() = store.megaphone
        val feed: MegaphoneFeedStore get() = store.megaphoneFeed
        fun bodies(rpc: String): List<JsonObject> = h.storeRequests.filter { it.rpcName == rpc }.map { SwiftJson.parse(it.bodyText) as JsonObject }
        fun teams(rpc: String): List<String?> = bodies(rpc).map { (it["p_team_id"] as? JsonPrimitive)?.content }
    }

    private suspend fun TestScope.rig(mode: TestServerMode = TestServerMode.group, select: String? = null, setup: (MegaphoneServer) -> Unit = {}): Rig {
        val server = MegaphoneServer().also(setup)
        val h = StoreHarness(this) { server.route(it) }
        h.serverMode = mode
        h.signIn()
        if (select != null) assertTrue(h.session.selectGroup(select), "시험 조립: 지금 탭 고른 그룹")
        val host = TestMegaphoneHost(h.session)
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, megaphoneHost = host)
        var ids = 0
        store.megaphone.makeRequestID = { "req-${++ids}" }
        store.megaphoneFeed.pageSize = 2
        return Rig(h, server, store, host)
    }

    private val twoGroups: (MegaphoneServer) -> Unit = {
        it.teamMine = MegaphoneServer.teamMine(MegaphoneServer.group("g-1", "호두 연구소"), MegaphoneServer.group("g-2", "주말 스터디", role = "owner"))
    }

    // ---------------------------------------------------------------- p_team_id 는 group 만(legacy 본문 그대로)

    @Test
    fun legacyBodiesCarryNoTeamKeyEvenWithATeam() = runTest {
        // legacy 하네스: team_mine 없음 → 옛 길(memberships)로 팀 하나가 프로필에 있다. 그래도 키를 싣지 않는다.
        val r = rig(mode = TestServerMode.legacy)
        assertTrue(r.h.session.profile?.groups.orEmpty().isNotEmpty(), "시험 조립: legacy 에도 팀이 있다")
        r.mega.open()
        advanceUntilIdle()
        assertFalse(r.mega.groupScope.groupMode)
        assertNull(r.mega.selectedTeamID)
        assertFalse(r.mega.showsGroupChoices)
        assertEquals(listOf("{}"), r.h.storeRequests.filter { it.rpcName == "megaphone_info" }.map { it.bodyText })
        assertEquals("앱 사용자 모두의 화면에 크게 떠요 · 집중 중인 사람은 빼요", MegaphoneText.explainer)
        r.mega.setDraft("모두 안녕")
        r.mega.requestSend()
        assertEquals("루비 30개로 9명에게 보낼까요?", r.mega.confirmQuestion)
        r.mega.confirmSend()
        advanceUntilIdle()
        assertEquals("""{"p_body":"모두 안녕","p_request_id":"req-1"}""", r.h.storeRequests.single { it.rpcName == "send_megaphone" }.bodyText)
        // 지난 확성기도 키 둘 그대로.
        r.feed.open()
        advanceUntilIdle()
        assertEquals(setOf("p_before_us", "p_limit"), r.bodies("megaphone_feed").single().keys)
        assertNull(r.store.megaphoneFeedChips)
        assertNull(r.store.megaphoneEntryBlock)
        r.h.assertClean()
    }

    @Test
    fun groupDefaultIsNowSelectedGroupAndBothCallsCarryIt() = runTest {
        val r = rig(select = "g-2", setup = twoGroups)
        r.mega.open()
        advanceUntilIdle()
        assertTrue(r.mega.groupScope.groupMode)
        assertEquals("g-2", r.mega.selectedTeamID, "기본은 지금 탭 고른 그룹(A-10)")
        assertTrue(r.mega.showsGroupChoices)
        assertEquals(listOf("g-2"), r.teams("megaphone_info"))
        assertEquals("지금 보내면 5명의 화면에 떠요", r.mega.infoLine(r.h.now()))
        r.mega.setDraft("주말에 봐요")
        r.mega.requestSend()
        assertEquals("루비 30개로 '주말 스터디' 5명에게 보낼까요?", r.mega.confirmQuestion)
        assertTrue(r.mega.confirmSend())
        advanceUntilIdle()
        assertEquals("""{"p_body":"주말에 봐요","p_request_id":"req-1","p_team_id":"g-2"}""", r.h.storeRequests.single { it.rpcName == "send_megaphone" }.bodyText)
        r.h.assertClean()
    }

    @Test
    fun changingTheGroupRefetchesInfoAndDropsTheConfirm() = runTest {
        val r = rig(select = "g-2", setup = twoGroups)
        r.mega.open()
        advanceUntilIdle()
        r.mega.setDraft("안녕")
        r.mega.requestSend()
        assertTrue(r.mega.isConfirming)
        assertTrue(r.mega.selectTeam("g-1"))
        assertFalse(r.mega.isConfirming, "확인한 그룹과 보낼 그룹이 달라졌는데 확인 단계에 남았다")
        assertNull(r.mega.info, "앞 그룹 정보(받는 사람 수)가 남았다")
        advanceUntilIdle()
        assertEquals(listOf("g-2", "g-1"), r.teams("megaphone_info"))
        assertEquals("지금 보내면 3명의 화면에 떠요", r.mega.infoLine(r.h.now()))
        r.mega.requestSend()
        assertEquals("루비 30개로 '호두 연구소' 3명에게 보낼까요?", r.mega.confirmQuestion)
        // 같은 그룹을 다시 고르면 다시 묻지 않는다 · 내 그룹이 아닌 id 는 거절.
        assertTrue(r.mega.selectTeam("g-1"))
        assertFalse(r.mega.selectTeam("g-9"))
        advanceUntilIdle()
        assertEquals(2, r.h.count("megaphone_info"))
        r.h.assertClean()
    }

    /** A-10: 기본은 **언제나** 지금 탭 고른 그룹 — 시트에서 한 번 바꾼 값이 다음 시트의 기본이 되지 않는다(잠겼으면 그대로). */
    @Test
    fun reopeningFollowsTheNowTabGroupUnlessLocked() = runTest {
        var offline = false
        val r = rig(select = "g-2", setup = {
            twoGroups(it)
            it.sendReply = { _ -> if (offline) Reply.Offline else Reply.Json("""{"status":"ok","duplicate":false,"megaphone_id":"m-1","recipients":3,"price":30}""") }
        })
        r.mega.open()
        advanceUntilIdle()
        assertEquals("g-2", r.mega.selectedTeamID)
        assertTrue(r.mega.selectTeam("g-1"), "시험 조립: 시트에서 이번만 g-1")
        advanceUntilIdle()
        r.mega.close()
        // 지금 탭은 그대로 g-2 — 다시 열면 지금 탭 그룹으로(기준선: 바로 앞 시트는 g-1 이었다).
        r.mega.open()
        advanceUntilIdle()
        assertEquals("g-2", r.mega.selectedTeamID, "지난 시트에서 고른 그룹이 다음 시트의 기본이 됐다")
        assertEquals("g-2", r.teams("megaphone_info").last(), "다시 연 그룹의 정보를 읽지 않았다")
        r.mega.close()
        // 지금 탭에서 g-1 을 고르면 다음 시트는 g-1.
        assertTrue(r.h.session.selectGroup("g-1"))
        r.mega.open()
        advanceUntilIdle()
        assertEquals("g-1", r.mega.selectedTeamID)
        // 결과 모르는 id 를 쥔 채 닫고, 지금 탭을 g-2 로 바꿔 다시 열어도 쥔 그룹(g-1) 그대로.
        offline = true
        r.mega.setDraft("안녕")
        r.mega.requestSend()
        r.mega.confirmSend()
        advanceUntilIdle()
        assertEquals("req-1", r.mega.pendingRequestID, "시험 조립: 결과 모르는 id")
        r.mega.close()
        assertTrue(r.h.session.selectGroup("g-2"))
        r.mega.open()
        advanceUntilIdle()
        assertEquals("g-1", r.mega.selectedTeamID, "잠겼는데 다시 열면서 그룹이 바뀌었다")
        r.h.assertClean()
    }

    @Test
    fun lateInfoForThePreviousGroupIsDropped() = runTest {
        val r = rig(select = "g-2", setup = twoGroups)
        r.mega.open() // g-2 정보가 나가 있는 채로
        assertTrue(r.mega.selectTeam("g-1"))
        advanceUntilIdle()
        assertEquals(3, r.mega.info?.recipients, "늦게 온 앞 그룹(5명) 정보가 새 그룹 정보를 덮었다")
        assertEquals("g-1", r.mega.selectedTeamID)
    }

    @Test
    fun unknownOutcomeLocksThePickerUntilTheServerAnswers() = runTest {
        var attempts = 0
        val r = rig(select = "g-2", setup = {
            twoGroups(it)
            it.sendReply = { _ ->
                attempts += 1
                if (attempts == 1) Reply.Offline else Reply.Json("""{"status":"ok","duplicate":true,"recipients":5,"price":30}""")
            }
        })
        r.mega.open()
        advanceUntilIdle()
        r.mega.setDraft("안녕")
        r.mega.requestSend()
        r.mega.confirmSend()
        assertTrue(r.mega.isTeamLocked, "보내는 중에 그룹을 바꿀 수 있다")
        advanceUntilIdle()
        assertEquals("req-1", r.mega.pendingRequestID)
        assertTrue(r.mega.isTeamLocked, "결과 모르는 id 를 쥐었는데 그룹을 바꿀 수 있다")
        assertFalse(r.mega.selectTeam("g-1"), "잠겼는데 그룹이 바뀌었다")
        assertEquals("g-2", r.mega.selectedTeamID)
        // 지금 탭에서 다른 그룹을 골라도(기본값이 바뀌어도) 잠긴 동안은 그대로.
        assertTrue(r.h.session.selectGroup("g-1"))
        r.mega.syncScope()
        assertEquals("g-2", r.mega.selectedTeamID)
        r.mega.confirmSend()
        advanceUntilIdle()
        assertEquals(listOf("g-2", "g-2"), r.teams("send_megaphone"), "같은 id 를 다른 그룹으로 다시 보냈다")
        assertEquals(listOf("req-1", "req-1"), r.bodies("send_megaphone").map { (it["p_request_id"] as JsonPrimitive).content })
        assertNull(r.mega.pendingRequestID)
        assertFalse(r.mega.isTeamLocked, "서버가 답했는데 잠금이 남았다")
        assertTrue(r.mega.selectTeam("g-1"))
        r.h.assertClean()
    }

    /** 켜는 날: legacy 로 쥔 결과 모르는 id 는 group 에서 같은 뜻으로 다시 물을 수 없다 — 버려야 그룹 고르기가 영영 잠기지 않는다. */
    @Test
    fun modeFlipDropsTheLegacyRequestIDAndPicksAGroup() = runTest {
        val r = rig(mode = TestServerMode.legacy, setup = { it.sendReply = { _ -> Reply.Offline } })
        r.mega.open()
        advanceUntilIdle()
        r.mega.setDraft("안녕")
        r.mega.requestSend()
        r.mega.confirmSend()
        advanceUntilIdle()
        assertEquals("req-1", r.mega.pendingRequestID, "시험 조립: legacy 에서 결과 모르는 id 를 쥔다")
        r.h.serverMode = TestServerMode.group
        r.server.teamMine = MegaphoneServer.teamMine(MegaphoneServer.group("g-1", "호두 연구소"), MegaphoneServer.group("g-2", "주말 스터디"))
        r.h.session.recheckServerGate(ServerGateRecheckReason.appConfig)?.join()
        advanceUntilIdle()
        r.h.session.refreshProfile()
        advanceUntilIdle()
        r.mega.syncScope()
        advanceUntilIdle()
        assertNull(r.mega.pendingRequestID, "모드가 바뀌었는데 legacy id 를 쥐고 있다")
        assertFalse(r.mega.isTeamLocked)
        assertEquals("g-1", r.mega.selectedTeamID, "group 이 됐는데 보낼 그룹을 고르지 않았다")
        assertEquals("g-1", r.teams("megaphone_info").last())
        r.server.sendReply = { _ -> Reply.Json("""{"status":"ok","duplicate":false,"megaphone_id":"m-2","recipients":3,"price":30,"ruby_balance":70}""") }
        r.mega.requestSend()
        r.mega.confirmSend()
        advanceUntilIdle()
        assertEquals(listOf(null, "g-1"), r.teams("send_megaphone"))
        assertEquals(listOf("req-1", "req-2"), r.bodies("send_megaphone").map { (it["p_request_id"] as JsonPrimitive).content })
    }

    @Test
    fun singleGroupIsFixed() = runTest {
        val r = rig(setup = { it.teamMine = MegaphoneServer.teamMine(MegaphoneServer.group("g-1", "호두 연구소")) })
        r.mega.open()
        advanceUntilIdle()
        assertEquals("g-1", r.mega.selectedTeamID)
        assertFalse(r.mega.showsGroupChoices, "그룹 하나인데 칩이 선다")
        assertEquals("호두 연구소", r.mega.selectedGroup?.name)
        r.h.assertClean()
    }

    @Test
    fun personalAndSuspendedTurnTheMegaphoneOff() = runTest {
        val personal = rig(setup = { it.teamMine = MegaphoneServer.teamMine() })
        personal.mega.open()
        advanceUntilIdle()
        assertEquals(MegaphoneText.personal, personal.store.megaphoneEntryBlock)
        assertEquals(MegaphoneText.personal, personal.mega.scopeBlock)
        assertEquals("그룹에 들어가면 보낼 수 있어요", personal.mega.infoLine(personal.h.now()))
        assertEquals(0, personal.h.count("megaphone_info"), "개인인데 정보를 물었다")
        personal.mega.setDraft("안녕")
        assertFalse(personal.mega.canRequestSend)
        personal.mega.requestSend()
        assertEquals(MegaphoneText.personal, personal.mega.notice)
        assertFalse(personal.mega.isConfirming)
        assertEquals(0, personal.h.count("send_megaphone"))
        personal.h.assertClean()

        // 정지(legacy — 두 모드 같은 문): 보내기를 미리 끈다.
        val suspended = rig(mode = TestServerMode.legacy, setup = { it.bootstrap = ReachServer.suspended(TestServerMode.legacy) })
        suspended.mega.open()
        advanceUntilIdle()
        assertEquals(MegaphoneText.suspended, suspended.mega.scopeBlock)
        assertEquals(MegaphoneText.suspended, suspended.store.megaphoneEntryBlock)
        suspended.mega.setDraft("안녕")
        suspended.mega.requestSend()
        assertEquals(MegaphoneText.suspended, suspended.mega.notice)
        assertEquals(0, suspended.h.count("send_megaphone") + suspended.h.count("megaphone_info"))

        // 기준선: 같은 legacy 에 정지 아님 — 막지 않는다.
        val plain = rig(mode = TestServerMode.legacy)
        plain.mega.open()
        advanceUntilIdle()
        assertNull(plain.mega.scopeBlock)
        assertNull(plain.store.megaphoneEntryBlock)
    }

    @Test
    fun notMemberRereadsGroupsAndMovesToARemainingGroup() = runTest {
        val r = rig(select = "g-2", setup = {
            twoGroups(it)
            it.sendReply = { _ -> Reply.Json("""{"status":"not_member"}""") }
        })
        r.mega.open()
        advanceUntilIdle()
        val mineBefore = r.h.count(ServerModeFixtures.TEAM_MINE)
        // 그 사이 g-2 에서 내보내졌다.
        r.server.teamMine = MegaphoneServer.teamMine(MegaphoneServer.group("g-1", "호두 연구소"))
        r.mega.setDraft("안녕")
        r.mega.requestSend()
        r.mega.confirmSend()
        advanceUntilIdle()
        assertEquals("그 그룹에 없어요", r.mega.notice, "not_member 가 일반 실패로 접혔다")
        assertTrue(r.mega.noticeIsError)
        assertEquals(mineBefore + 1, r.h.count(ServerModeFixtures.TEAM_MINE), "소속을 다시 읽지 않았다")
        assertEquals("g-1", r.mega.selectedTeamID, "남은 그룹으로 옮기지 않았다")
        assertEquals("g-1", r.teams("megaphone_info").last(), "옮긴 그룹의 정보를 다시 읽지 않았다")
        r.h.assertClean()
    }

    @Test
    fun teamCooldownInTheStoreSaysThisGroup() = runTest {
        val r = rig(select = "g-2", setup = {
            twoGroups(it)
            it.sendReply = { _ -> Reply.Json("""{"status":"cooldown","scope":"team","cooldown_scope":"team","cooldown_seconds":300,"retry_after_seconds":180}""") }
        })
        r.mega.open()
        advanceUntilIdle()
        r.mega.setDraft("안녕")
        r.mega.requestSend()
        r.mega.confirmSend()
        advanceUntilIdle()
        assertEquals("이 그룹 다음 확성기까지 3분", r.mega.notice)
        assertEquals("이 그룹 다음 확성기까지 3분", r.mega.infoLine(r.h.now()))
        assertNull(r.mega.info?.cooldownEndsAt, "그룹 대기가 사람당 칸으로 접혔다")
    }

    // ---------------------------------------------------------------- 지난 확성기: 칩 · 칩별 커서 · 꼬리표 · 내리기

    @Test
    fun feedChipsKeepTheirOwnRowsAndCursors() = runTest {
        val r = rig(select = "g-2", setup = {
            twoGroups(it)
            it.feedReply = { body ->
                val team = (body["p_team_id"] as? JsonPrimitive)?.content
                val before = (body["p_before_us"] as? JsonPrimitive)?.content?.toLongOrNull()
                val rows = when (team) {
                    null -> if (before == null) listOf(MegaphoneServer.feedRow("a3", 3_000_000, "g-1"), MegaphoneServer.feedRow("a2", 2_000_000, "g-2"))
                    else listOf(MegaphoneServer.feedRow("a1", 1_000_000, "g-1"))
                    "g-1" -> if (before == null) listOf(MegaphoneServer.feedRow("b9", 9_000_000, "g-1"), MegaphoneServer.feedRow("b8", 8_000_000, "g-1"))
                    else listOf(MegaphoneServer.feedRow("b7", 7_000_000, "g-1"))
                    else -> emptyList()
                }
                Reply.Json("[" + rows.joinToString(",") + "]")
            }
        })
        assertEquals(listOf("g-1", "g-2"), r.store.megaphoneFeedChips?.map { it.teamID })
        r.feed.open()
        advanceUntilIdle()
        assertEquals(listOf("a3", "a2"), r.feed.items.map { it.id })
        // [내 그룹 전부]에서는 줄 그룹 꼬리표.
        assertEquals("호두 연구소", r.store.megaphoneGroupTag(r.feed.items[0]))
        assertEquals("주말 스터디", r.store.megaphoneGroupTag(r.feed.items[1]))
        r.feed.selectTeam("g-1")
        advanceUntilIdle()
        assertEquals(listOf("b9", "b8"), r.feed.items.map { it.id })
        assertNull(r.store.megaphoneGroupTag(r.feed.items[0]), "그룹 칩 안에서도 꼬리표가 선다")
        r.feed.loadMore()
        advanceUntilIdle()
        assertEquals(listOf("b9", "b8", "b7"), r.feed.items.map { it.id })
        // 다시 [내 그룹 전부] — 쥔 줄이 곧바로 서고, 다음 쪽 커서는 이 칩의 꼬리(a2)다.
        r.feed.selectTeam(null)
        assertEquals(listOf("a3", "a2"), r.feed.items.map { it.id }, "칩을 바꾸면 쥔 줄이 사라졌다")
        advanceUntilIdle()
        r.feed.loadMore()
        advanceUntilIdle()
        assertEquals(listOf("a3", "a2", "a1"), r.feed.items.map { it.id })
        val sent = r.bodies("megaphone_feed").map { (it["p_team_id"] as? JsonPrimitive)?.content to (it["p_before_us"] as? JsonPrimitive)?.content }
        assertEquals(
            listOf(null to null, "g-1" to null, "g-1" to "8000000", null to null, null to "2000000"),
            sent.map { (team, before) -> team to before?.takeIf { it != "null" } },
        )
        // 그룹이 없어지면 그 칩에서 [내 그룹 전부]로 돌아간다.
        r.feed.selectTeam("g-2")
        advanceUntilIdle()
        r.feed.retainTeams(setOf("g-1"))
        assertNull(r.feed.teamID)
        r.h.assertClean()
    }

    @Test
    fun hideButtonFollowsRoleOwnRowSuspensionAndServer() = runTest {
        val r = rig(select = "g-2", setup = {
            twoGroups(it) // g-1 member · g-2 owner
            it.feedReply = { _ ->
                Reply.Json(
                    "[" + listOf(
                        MegaphoneServer.feedRow("x1", 5_000_000, "g-2"),
                        MegaphoneServer.feedRow("x2", 4_000_000, "g-1"),
                        MegaphoneServer.feedRow("x3", 3_000_000, "g-2", sender = StoreHarness.ME),
                        MegaphoneServer.feedRow("x4", 2_000_000, "g-2", sender = null, deleted = true),
                    ).joinToString(",") + "]",
                )
            }
        })
        r.feed.pageSize = 30
        r.feed.open()
        advanceUntilIdle()
        val byID = r.feed.items.associateBy { it.id }
        assertTrue(r.store.canGroupHideMegaphone(byID.getValue("x1")), "그룹장인 그룹의 남의 줄")
        assertFalse(r.store.canGroupHideMegaphone(byID.getValue("x2")), "그룹원인 그룹의 줄에 [내리기]가 선다")
        assertFalse(r.store.canGroupHideMegaphone(byID.getValue("x3")), "내 줄에 [내리기]가 선다")
        assertTrue(r.store.canGroupHideMegaphone(byID.getValue("x4")), "탈퇴한 사람 줄도 내릴 수 있어야 한다")
        // 탈퇴한 보낸 사람: '탈퇴한 사용자' · 신고 · 차단 대상 아님.
        assertEquals("탈퇴한 사용자", byID.getValue("x4").senderName)
        assertNull(MessagesMegaphoneFeedRules.actionTarget(byID.getValue("x4"), StoreHarness.ME))
        assertEquals("peer-1", MessagesMegaphoneFeedRules.actionTarget(byID.getValue("x1"), StoreHarness.ME)?.peerID)

        // 내리기 ok → 목록에서 빠진다.
        r.feed.groupHide("x1")
        advanceUntilIdle()
        assertEquals(listOf("x2", "x3", "x4"), r.feed.items.map { it.id })
        assertEquals(MegaphoneFeedText.groupHidden, r.feed.notice?.text)
        assertEquals("""{"p_megaphone_id":"x1"}""", r.h.storeRequests.single { it.rpcName == "team_megaphone_hide" }.bodyText)
        // forbidden → 그 문구(줄은 남는다).
        r.server.hideReply = Reply.Json("""{"status":"forbidden"}""")
        r.feed.groupHide("x4")
        advanceUntilIdle()
        assertEquals("그룹장·부그룹장만 내릴 수 있어요", r.feed.notice?.text)
        assertTrue(r.feed.notice!!.isError)
        assertTrue(r.feed.items.any { it.id == "x4" })
        // 함수 없음 → 단추를 숨긴다.
        r.server.hideReply = Reply.missingFunction
        r.feed.groupHide("x4")
        advanceUntilIdle()
        assertTrue(r.feed.groupHideUnavailable)
        assertFalse(r.store.canGroupHideMegaphone(byID.getValue("x4")))
        r.h.assertClean()
    }

    /** 운영자 관리 그룹(소마)은 역할과 상관없이 [내리기]가 없다 — 그룹 설정 '확성기 내리기' 줄(GroupPermissions)과 같은 판정. */
    @Test
    fun hideIsOffInAdminManagedGroupLikeTheSettingsRow() = runTest {
        val row = MegaphoneServer.feedRow("x1", 5_000_000, "g-1")
        val soma = rig(setup = {
            it.teamMine = MegaphoneServer.teamMine(MegaphoneServer.group("g-1", "호두 연구소", role = "owner", adminManaged = true))
            it.feedReply = { _ -> Reply.Json("[$row]") }
        })
        soma.feed.open()
        advanceUntilIdle()
        assertFalse(soma.store.canGroupHideMegaphone(soma.feed.items.single()), "운영자 관리 그룹에 [내리기]가 선다")
        val somaGroup = soma.h.session.profile?.groups.orEmpty().single()
        assertFalse(com.yehsung.aingcheck.core.stores.groups.GroupPermissions.of(somaGroup).canHideMegaphones, "설정 줄과 판정이 갈렸다")
        // 기준선: 같은 줄 · 같은 역할(그룹장)인데 운영자 관리 그룹이 아님.
        val plain = rig(setup = {
            it.teamMine = MegaphoneServer.teamMine(MegaphoneServer.group("g-1", "주말 스터디", role = "owner"))
            it.feedReply = { _ -> Reply.Json("[$row]") }
        })
        plain.feed.open()
        advanceUntilIdle()
        assertTrue(plain.store.canGroupHideMegaphone(plain.feed.items.single()))
        assertTrue(com.yehsung.aingcheck.core.stores.groups.GroupPermissions.of(plain.h.session.profile?.groups.orEmpty().single()).canHideMegaphones)
    }

    @Test
    fun hideIsOffForSuspendedAndLegacy() = runTest {
        val suspended = rig(setup = {
            twoGroups(it)
            it.bootstrap = ReachServer.suspended(TestServerMode.group)
            it.feedReply = { _ -> Reply.Json("[" + MegaphoneServer.feedRow("x1", 5_000_000, "g-2") + "]") }
        })
        suspended.feed.open()
        advanceUntilIdle()
        assertFalse(suspended.store.canGroupHideMegaphone(suspended.feed.items.single()), "정지된 그룹장에게 [내리기]가 선다")
        // 기준선: 같은 줄 · 같은 역할인데 정지 아님.
        val plain = rig(setup = {
            twoGroups(it)
            it.feedReply = { _ -> Reply.Json("[" + MegaphoneServer.feedRow("x1", 5_000_000, "g-2") + "]") }
        })
        plain.feed.open()
        advanceUntilIdle()
        assertTrue(plain.store.canGroupHideMegaphone(plain.feed.items.single()))
        // legacy 줄(team_id null)에는 서지 않는다.
        val legacy = rig(mode = TestServerMode.legacy, setup = { it.feedReply = { _ -> Reply.Json("[" + MegaphoneServer.feedRow("x1", 5_000_000, null) + "]") } })
        legacy.feed.open()
        advanceUntilIdle()
        assertFalse(legacy.store.canGroupHideMegaphone(legacy.feed.items.single()))
    }

    // ---------------------------------------------------------------- 배너 quiet(A-19)

    @Test
    fun quietInboxRowsAreMarkedSeenButStillFilterTheInbox() = runTest {
        val timers = BannerTimers()
        var quiet = true
        val h = StoreHarness(this) { r ->
            if (r.rpcName == "megaphone_inbox") {
                Reply.Json("[" + inboxRow("msg-1", "mega-1", 30.0, timers.now).dropLast(1) + ""","quiet":$quiet}]""")
            } else null
        }
        h.signIn()
        val banner = MegaphoneBannerStore(TestMegaphoneHost(h.session), h.storeScope, h.prefs, clock = { timers.now }, schedule = timers.schedule)
        banner.refresh()
        advanceUntilIdle()
        assertNull(banner.current, "조용한 확성기가 떴다")
        assertTrue(banner.queue.isEmpty())
        assertTrue(banner.hasSeen("mega-1"), "조용한 확성기를 본 것으로 적지 않았다(알림을 다시 켜면 늦게 뜬다)")
        assertTrue(banner.hides("msg-1"), "조용해도 메시지함 거르기에는 써야 한다")
        // 같은 줄이 다시 와도(알림을 다시 켬) 이미 본 것이라 안 뜬다.
        quiet = false
        banner.refresh()
        advanceUntilIdle()
        assertNull(banner.current)

        // 기준선: 처음부터 quiet false — 뜬다.
        val other = StoreHarness(this) { r ->
            if (r.rpcName == "megaphone_inbox") Reply.Json("[" + inboxRow("msg-2", "mega-2", 30.0, timers.now).dropLast(1) + ""","quiet":false}]""") else null
        }
        other.signIn("other-user")
        val loud = MegaphoneBannerStore(TestMegaphoneHost(other.session), other.storeScope, other.prefs, clock = { timers.now }, schedule = timers.schedule)
        loud.refresh()
        advanceUntilIdle()
        assertEquals("mega-2", loud.current?.megaphoneID)
    }
}
