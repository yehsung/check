// 계약: server-contract.md §13-7('1:1 can_send 를 싣는 함수') · §13-6 I · §13-6 A · §3-5 · §2-1(reach__can · reach__peers · SF-07) · §0-5 ③ (g1) ·
//       WBS WP-11 시험(directory 디코드 · 묶기 · 중복 · 읽기만 짝 게이트(스토어 셋 + 화면) · 새 status 문구 · 탈퇴 줄 · presence) · 가정 A-12
// 〔판 10 · WP-11〕 메시지 스토어 — 그룹별 묶기 · 읽기만 · 탈퇴한 사용자 · 정지 · 새 보내기 상태값 · 근무 판(보이는 그룹원만).
// 비교 기준선은 언제나 다른 입력이다(memory comparison-baseline-must-differ): 같은 서버 legacy/group · 같은 줄 can_send 있음/없음 · 정지/아님 · 탈퇴/아님.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.rules.text.AingSticker
import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import com.yehsung.aingcheck.core.session.ServerGateRecheckReason
import com.yehsung.aingcheck.core.stores.me.EncodedPhoto
import com.yehsung.aingcheck.core.stores.me.PhotoEncoding
import com.yehsung.aingcheck.core.stores.now.GroupNowServer
import com.yehsung.aingcheck.core.stores.now.InMemoryTodoFileSystem
import com.yehsung.aingcheck.core.stores.now.ManualScheduler
import com.yehsung.aingcheck.core.stores.now.NowStore
import com.yehsung.aingcheck.core.stores.now.NowTodoStorage
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.core.wire.models.PokeDirectoryEntry
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** 메시지 서버(판 10 칸을 싣는 이력 · 명부 · 요약 · 보내기 + 서버 문 · 내 소속 바꿔 끼우기). 칸 이름은 G05 초안 RETURNS TABLE 그대로. */
class ReachServer {
    data class Row(
        val id: String, val peer: String, val at: Long, val mine: Boolean, val kind: String = "message",
        val canSend: Boolean? = null, val fromDeleted: Boolean? = null, val name: String? = "상대",
        /** 〔WP-19〕 `peer_deleted`(G05 — 그 줄의 상대가 탈퇴, 내가 보낸 줄에도). null = 칸 없음. */
        val peerDeleted: Boolean? = null,
    )

    val base: Long = 1_789_621_500 - 600
    val rows = mutableListOf<Row>()
    var directory = "[]"
    var summary = """{"status":"ok","total":0,"peers":[]}"""
    var sendReply: Reply = Reply.Json("""{"status":"ok","message_id":"srv-1"}""")
    /** null 이면 하네스 기본(그 모드의 team_mine). */
    var teamMine: String? = null
    /** null 이면 하네스 기본(그 모드의 app_bootstrap). */
    var bootstrap: String? = null

    private fun json(r: Row): String {
        fun q(v: String?) = v?.let { "\"$it\"" } ?: "null"
        val from = if (r.mine) StoreHarness.ME else if (r.fromDeleted == true) null else r.peer
        val to = if (r.mine) r.peer else StoreHarness.ME
        val body = if (r.kind == "message") "\"말 ${r.id}\"" else "null"
        val tail = buildString {
            r.canSend?.let { append(",\"can_send\":$it") }
            r.fromDeleted?.let { append(",\"from_deleted\":$it") }
            r.peerDeleted?.let { append(",\"peer_deleted\":$it") }
        }
        return """{"id":"${r.id}","from_user":${q(from)},"to_user":${q(to)},"body":$body,"created_at":null,"is_mine":${r.mine},""" +
            """"peer_user_id":"${r.peer}","peer_display_name":${q(r.name)},"peer_avatar_url":${if (r.name == null) "null" else "\"https://x.invalid/${r.peer}.jpg\""},""" +
            """"created_epoch":${base + r.at},"read_by_peer":${if (r.mine) "false" else "null"},"unread":${if (r.mine) "null" else "false"},"kind":"${r.kind}"$tail}"""
    }

    fun route(r: RecordedRequest): Reply? = when (r.rpcName) {
        "message_history_with_pokes" -> Reply.Json("[" + rows.sortedWith(compareBy({ it.at }, { it.id })).joinToString(",") { json(it) } + "]")
        "message_unread_summary" -> Reply.Json(summary)
        "app_user_directory" -> Reply.Json(directory)
        "send_message" -> sendReply
        "mark_conversation_read" -> Reply.Json("""{"status":"ok","advanced":true,"unread":0,"poke_advanced":true,"poke_unread":0}""")
        "mark_messages_read" -> Reply.Json("""{"status":"ok","advanced":true,"unread":0}""")
        "message_page" -> Reply.Json("[]")
        ServerModeFixtures.TEAM_MINE -> teamMine?.let { Reply.Json(it) }
        ServerModeFixtures.APP_BOOTSTRAP -> bootstrap?.let { Reply.Json(it) }
        else -> null
    }

    companion object {
        fun person(id: String, name: String, working: Boolean = false, teamIds: List<String>? = null): String {
            val teams = teamIds?.let { ids -> ""","team_ids":[${ids.joinToString(",") { "\"$it\"" }}]""" } ?: ""
            return """{"user_id":"$id","display_name":"$name","avatar_url":null,"is_working":$working,"message_capable":true,"center":null,""" +
                """"status_message":null,"focus_mode":false$teams}"""
        }

        fun directory(vararg people: String) = "[" + people.joinToString(",") + "]"

        fun teamMine(vararg groups: String) = """{"status":"ok","mode":"group","teams":[${groups.joinToString(",")}],"requests_out":[]}"""

        /** 정지된 나(두 모드 — 서버 문 me.suspended). */
        fun suspended(mode: TestServerMode): String =
            ServerModeFixtures.appBootstrap(mode).replace(""""suspended":null""", """"suspended":{"until":null,"reason":"spam"}""")
    }
}

@OptIn(ExperimentalCoroutinesApi::class)
class WP11MessagesReachTest {
    private val peerA = "peer-a"
    private val peerB = "peer-b"
    private val peerC = "peer-c"

    private class Rig(val h: StoreHarness, val server: ReachServer, val store: MessagesStore) {
        fun sends(): Int = h.count("send_message")
        fun histories(): Int = h.count("message_history_with_pokes")
    }

    private suspend fun TestScope.rig(mode: TestServerMode = TestServerMode.group, setup: (ReachServer) -> Unit = {}): Rig {
        val server = ReachServer().also(setup)
        val h = StoreHarness(this) { server.route(it) }
        h.serverMode = mode
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        store.photoEncoder = PhotoEncoding { data -> EncodedPhoto(data, 64, 48) }
        return Rig(h, server, store)
    }

    /** 목록이 서고 이력 · 명부를 받은 상태. */
    private fun TestScope.loadAll(r: Rig, directory: Boolean = true) {
        r.store.appDidBecomeActive()
        r.store.listDidAppear()
        if (directory) r.store.loadDirectory(force = true)
        advanceUntilIdle()
    }

    // ---------------------------------------------------------------- ① 새 대화 시트 묶기(순수 — A-12)

    @Test
    fun groupingFollowsTeamMineOrderAndSharedPeopleStandOnlyInTheFirstOverlap() {
        fun p(id: String, vararg teams: String) = PokeDirectoryEntry(id, "이름$id", null, isWorking = false, teamIDs = teams.toList())
        val people = listOf(p("a", "g-1"), p("b", "g-1", "g-2"), p("c", "g-9"), p("d", "g-3"), p("e", "g-2"))
        val groups = listOf(GroupSummary("G-2", "주말 스터디"), GroupSummary("g-1", "소마 15기"), GroupSummary("g-3", null), GroupSummary("g-4", "빈 그룹"))
        val sections = MessagesDirectoryGrouping.sections(people, groups, "이름 없는 그룹")
        assertEquals(listOf("G-2", "g-1", "g-3", null), sections.map { it.teamID }, "team_mine 순서 · 빈 그룹 절 없음 · 겹치지 않는 사람은 맨 끝")
        assertEquals(listOf(listOf("b", "e"), listOf("a"), listOf("d"), listOf("c")), sections.map { s -> s.people.map { it.userID } })
        assertEquals(listOf("주말 스터디 · 2명", "소마 15기 · 1명", "이름 없는 그룹 · 1명", "그 밖의 사람 · 1명"), sections.map { it.title })
        assertEquals(people.size, sections.sumOf { it.people.size }, "한 사람은 한 번만 선다")
        // 기준선: 같은 사람 · 그룹 순서만 바꿈 — 두 그룹에 든 b 가 처음 겹치는 g-1 절로 간다.
        val swapped = MessagesDirectoryGrouping.sections(people, listOf(groups[1], groups[0], groups[2]), "이름 없는 그룹")
        assertEquals(listOf(listOf("a", "b"), listOf("e"), listOf("d"), listOf("c")), swapped.map { s -> s.people.map { it.userID } })
        assertEquals(emptyList(), MessagesDirectoryGrouping.sections(emptyList(), groups, "x"))
    }

    // ---------------------------------------------------------------- ② 새 대화 시트(스토어) — group 은 그룹 절, legacy 는 두 묶음

    private fun groupDirectory() = ReachServer.directory(
        ReachServer.person("u-mint", "민트", working = true, teamIds = listOf("g-1")),
        ReachServer.person("u-lime", "라임", working = false, teamIds = listOf("G-1", "g-2")),
        ReachServer.person("u-bori", "보리", working = true, teamIds = listOf("g-2")),
        ReachServer.person("u-jadu", "자두", working = false, teamIds = emptyList()),
    )

    private fun groupTeamMine() = ReachServer.teamMine(GroupNowServer.group("g-2", "주말 스터디"), GroupNowServer.group("g-1", "소마 15기"))

    @Test
    fun newConversationSheetGroupsByTeamMineOrderKeepingSortFilterAndSearch(): Unit = runTest {
        val r = rig { s ->
            s.directory = groupDirectory()
            s.teamMine = groupTeamMine()
        }
        loadAll(r)
        val all = r.store.directorySections(r.store.visibleDirectory(""))!!
        assertEquals(listOf("주말 스터디 · 2명", "소마 15기 · 1명", "그 밖의 사람 · 1명"), all.map { it.title })
        // 절 안 순서는 지금 정렬 그대로(근무 중 먼저 → 이름) · 라임은 처음 겹치는 g-2 절에만.
        assertEquals(listOf(listOf("u-bori", "u-lime"), listOf("u-mint"), listOf("u-jadu")), all.map { s -> s.people.map { it.userID } })
        // 근무 칸(빼기만) AND 이름 찾기.
        r.store.selectDirectoryPresenceFilter(MessagesPresenceFilter.working)
        assertEquals(listOf(listOf("u-bori"), listOf("u-mint")), r.store.directorySections(r.store.visibleDirectory(""))!!.map { s -> s.people.map { it.userID } })
        r.store.selectDirectoryPresenceFilter(MessagesPresenceFilter.all)
        assertEquals(listOf(listOf("u-lime")), r.store.directorySections(r.store.visibleDirectory("라"))!!.map { s -> s.people.map { it.userID } })
        assertFalse(r.store.isDirectoryPersonal)
        r.h.assertClean()
    }

    @Test
    fun legacySheetIgnoresTeamIdsAndKeepsTwoSections(): Unit = runTest {
        // 기준선: 같은 명부 · 같은 소속 응답인데 legacy — 그룹 절이 없다(판 9 두 묶음).
        val r = rig(TestServerMode.legacy) { s -> s.directory = groupDirectory() }
        loadAll(r)
        assertNull(r.store.directorySections(r.store.visibleDirectory("")))
        assertFalse(r.store.isDirectoryPersonal)
        assertEquals(4, r.store.visibleDirectory("").size)
        r.h.assertClean()
    }

    @Test
    fun switchOnDayDirectoryFromLegacyIsRefetchedPastTheThrottleAndNotUsedForReach(): Unit = runTest {
        // 켜는 날: legacy 명부(같은 쪽 모두 · team_ids 빈 배열)를 쥔 채 모드가 group 으로 바뀐다 — 그 명부를 그룹 절 · 읽기만 보조에 쓰면 안 된다.
        val r = rig(TestServerMode.legacy) { s ->
            s.directory = ReachServer.directory(
                ReachServer.person("u-out", "바깥", teamIds = emptyList()),
                ReachServer.person("u-in", "안", teamIds = emptyList()),
            )
        }
        loadAll(r)
        assertTrue(r.store.directoryIsCurrentMode)
        val loads = r.h.count("app_user_directory")
        // 기준선: 모드가 그대로면 시간 문(60초) 안의 다시 받기는 요청이 없다(판 9).
        r.store.loadDirectory()
        advanceUntilIdle()
        assertEquals(loads, r.h.count("app_user_directory"))

        r.h.serverMode = TestServerMode.group
        r.server.directory = ReachServer.directory(ReachServer.person("u-in", "안", teamIds = listOf("g-1")))
        r.server.teamMine = ReachServer.teamMine(GroupNowServer.group("g-1", "소마 15기"))
        r.h.session.recheckServerGate(ServerGateRecheckReason.appConfig)?.join()
        advanceUntilIdle()
        r.h.session.refreshProfile()
        advanceUntilIdle()
        assertTrue(r.store.isGroupMode, "시험 조립: 모드가 group 이 돼야 한다")
        assertFalse(r.store.directoryIsCurrentMode, "legacy 명부를 group 명부로 읽었다")
        assertTrue(r.store.canReach("u-out"), "옛 모드 명부로 보조 판정을 하지 않는다(모름 = 서버가 판정)")
        // 시간 문 안이어도 다시 받는다 → 그 뒤 명부는 group 의 것.
        r.store.loadDirectory()
        advanceUntilIdle()
        assertEquals(loads + 1, r.h.count("app_user_directory"), "모드가 바뀌었는데 시간 문에 막혀 옛 명부를 쥐고 있다")
        assertTrue(r.store.directoryIsCurrentMode)
        assertEquals(listOf("소마 15기 · 1명"), r.store.directorySections(r.store.visibleDirectory(""))!!.map { it.title })
        assertFalse(r.store.canReach("u-out"), "group 명부에 없는 사람(칸 없는 줄 · 줄 없음)은 읽기만")
        r.h.assertClean()
    }

    @Test
    fun personalUserInGroupModeSeesTheJoinHintNotAList(): Unit = runTest {
        val r = rig { s -> s.teamMine = ReachServer.teamMine() }
        loadAll(r)
        assertTrue(r.store.isDirectoryPersonal)
        assertEquals("그룹에 들어가면 대화할 사람이 보여요", MessagesReachText.personalDirectory)
        // 기준선: 그룹이 하나 있는 사람.
        val grouped = rig { s -> s.teamMine = groupTeamMine() }
        loadAll(grouped)
        assertFalse(grouped.store.isDirectoryPersonal)
        r.h.assertClean()
    }

    // ---------------------------------------------------------------- ③ 읽기만 — 짝 게이트(스토어 셋) · 줄 칩

    @Test
    fun readOnlyPeerLocksTextStickerAndPhotoTogether(): Unit = runTest {
        val r = rig { s ->
            s.rows += ReachServer.Row("a1", peerA, 100, mine = false, canSend = false)
            s.rows += ReachServer.Row("b1", peerB, 100, mine = false, canSend = true)
        }
        loadAll(r)
        r.store.conversationDidAppear(peerA, "t1")
        advanceUntilIdle()
        r.store.setDraft("안녕", peerA)
        r.store.setDraft("안녕", peerB)
        assertEquals(MessagesSendBlock.notSameGroup, r.store.sendBlock(peerA))
        assertFalse(r.store.canSend(peerA))
        assertFalse(r.store.canSendSticker(peerA))
        assertTrue(r.store.showsPhotoButton(peerA), "단추는 서 있고 꺼진다")
        assertFalse(r.store.canSendPhoto(peerA))
        assertEquals("같은 그룹이 아니라서 새 메시지를 보낼 수 없어요 · 지난 대화는 읽을 수 있어요", r.store.composerNotice(peerA))
        // 막힌 누름은 요청이 없고 초안을 지우지 않는다.
        assertFalse(r.store.sendDraft(peerA, isComposing = false))
        assertFalse(r.store.sendSticker(AingSticker.joy, peerA))
        r.store.preparePhoto(byteArrayOf(1, 2, 3), peerA)
        advanceUntilIdle()
        assertNull(r.store.photoDraft(peerA), "읽기만인데 사진을 골랐다")
        assertEquals(0, r.sends())
        assertEquals("안녕", r.store.draft(peerA))
        // 기준선: 같은 그룹 상대(can_send=true) — 셋 다 열린다.
        assertNull(r.store.sendBlock(peerB))
        assertTrue(r.store.canSend(peerB))
        assertTrue(r.store.canSendSticker(peerB))
        assertTrue(r.store.canSendPhoto(peerB))
        assertNull(r.store.composerNotice(peerB))
        // 목록 줄: A 만 '읽기만' 칩 · 소리.
        val rows = r.store.threadItems(r.h.now()).associateBy { it.peerUserID }
        assertTrue(rows.getValue(peerA).isReadOnly)
        assertFalse(rows.getValue(peerB).isReadOnly)
        assertEquals(setOf(peerA), r.store.readOnlyPeerIDs)
        assertTrue(MessagesThreadListRules.accessibilityText(rows.getValue(peerA), null).contains("읽기만"))
        assertFalse(MessagesThreadListRules.accessibilityText(rows.getValue(peerB), null).contains("읽기만"))
        r.h.assertClean()
    }

    @Test
    fun theLatestRowOfThePeerDecidesIncludingPokes(): Unit = runTest {
        val r = rig { s ->
            // A: 옛 줄 false → 최근 줄(내 말) true — 다시 같은 그룹.
            s.rows += ReachServer.Row("a1", peerA, 100, mine = false, canSend = false)
            s.rows += ReachServer.Row("a2", peerA, 200, mine = true, canSend = true)
            // B: 옛 줄 true → 최근 줄(찌르기) false — 그룹을 나갔다.
            s.rows += ReachServer.Row("b1", peerB, 100, mine = false, canSend = true)
            s.rows += ReachServer.Row("b2", peerB, 200, mine = false, kind = "poke", canSend = false)
        }
        loadAll(r)
        assertTrue(r.store.canReach(peerA))
        assertFalse(r.store.canReach(peerB))
        assertEquals(setOf(peerB), r.store.readOnlyPeerIDs)
        r.h.assertClean()
    }

    /**
     * 〔골든 3부〕 맥 `messagePeerReadOnlyBlock`(공용 층 0966faf9)과 같은 규칙 — 같은 시각이면 **메시지 줄**이 찌르기 줄을 이긴다(찌르기는 더 나중일 때만).
     * 한 응답 안에서는 값이 상대마다 같지만(서버가 reach__can 을 한 번 센다), 규칙을 재려고 일부러 다르게 싣는다. 판 10 의 옛 규칙(뒤에 돈 줄 = 찌르기가 이김)이면
     * A · C 가 뒤집힌다. 기준선 = B(찌르기가 1초 뒤 — 찌르기가 이김).
     */
    @Test
    fun sameSecondMessageRowBeatsPokeRowLikeMac(): Unit = runTest {
        val r = rig { s ->
            s.rows += ReachServer.Row("a1", peerA, 200, mine = false, canSend = true)
            s.rows += ReachServer.Row("ap", peerA, 200, mine = false, kind = "poke", canSend = false)
            s.rows += ReachServer.Row("b1", peerB, 199, mine = false, canSend = true)
            s.rows += ReachServer.Row("bp", peerB, 200, mine = false, kind = "poke", canSend = false)
            s.rows += ReachServer.Row("c1", peerC, 200, mine = true, canSend = false)
            s.rows += ReachServer.Row("cp", peerC, 200, mine = false, kind = "poke", canSend = true)
        }
        loadAll(r)
        assertTrue(r.store.canReach(peerA), "같은 초 — 메시지 줄(can_send=true)")
        assertFalse(r.store.canReach(peerB), "찌르기가 더 나중 — 찌르기 줄(can_send=false)")
        assertFalse(r.store.canReach(peerC), "같은 초 — 메시지 줄(can_send=false)")
        assertEquals(setOf(peerB, peerC), r.store.readOnlyPeerIDs)
        r.h.assertClean()
    }

    /**
     * 〔골든 3부〕 칸이 없는 줄(방금 보낸 줄 · take_pokes 로 받아 넣은 줄 · 옛 함수로 접힌 줄)은 '가장 최근 줄'이 되지 않는다 — 맥처럼 칸을 실은 앞 줄이 정한다.
     * 칸을 실은 줄 = `can_send` **또는** `peer_deleted` 가 있다(맥과 같은 판정) — `peer_deleted` 만 실린 줄이 가장 최근이면 `can_send` 는 모름(→ 요약 · 명부).
     * 명부에 셋 다 있어 옛 규칙(칸 없는 줄이 최근이면 명부로 떨어짐)이면 A 가 보낼 수 있음으로 나온다. 기준선 = B(최근 줄이 칸을 싣고 true).
     */
    @Test
    fun rowsWithoutColumnsDoNotBecomeTheLatestRow(): Unit = runTest {
        val r = rig { s ->
            s.rows += ReachServer.Row("a1", peerA, 100, mine = false, canSend = false)
            s.rows += ReachServer.Row("a2", peerA, 200, mine = true)
            s.rows += ReachServer.Row("b1", peerB, 100, mine = false, canSend = false)
            s.rows += ReachServer.Row("b2", peerB, 200, mine = true, canSend = true)
            s.rows += ReachServer.Row("c1", peerC, 100, mine = false, canSend = false)
            s.rows += ReachServer.Row("c2", peerC, 200, mine = true, kind = "poke", peerDeleted = false)
            s.directory = ReachServer.directory(
                ReachServer.person(peerA, "에이", teamIds = listOf("team-1")),
                ReachServer.person(peerB, "비", teamIds = listOf("team-1")),
                ReachServer.person(peerC, "씨", teamIds = listOf("team-1")),
            )
        }
        loadAll(r)
        assertFalse(r.store.canReach(peerA), "칸 없는 a2 를 건너뛰고 a1(can_send=false)")
        assertTrue(r.store.canReach(peerB))
        assertTrue(r.store.canReach(peerC), "peer_deleted 만 실린 c2 가 최근 줄 — can_send 모름 → 명부(있음)")
        assertEquals(setOf(peerA), r.store.readOnlyPeerIDs)
        assertEquals(MessagesSendBlock.notSameGroup, r.store.sendBlock(peerA))
        r.h.assertClean()
    }

    /** 〔골든 3부〕 순수 규칙: 들어온 순서와 상관없이 같은 시각의 메시지 줄이 이기고, 칸 없는 줄은 키조차 세우지 않는다. */
    @Test
    fun latestCanSendRuleIsOrderFreeForMessageOverPoke() {
        fun row(at: Double, canSend: Boolean?, poke: Boolean, peerDeleted: Boolean? = null) =
            MessagesReachRules.Row(peerA, at, canSend, fromDeleted = false, peerDeleted = peerDeleted, isPoke = poke)
        val message = row(10.0, canSend = true, poke = false)
        val poke = row(10.0, canSend = false, poke = true)
        assertEquals(mapOf<String, Boolean?>(peerA to true), MessagesReachRules.latestCanSend(listOf(message, poke)))
        assertEquals(mapOf<String, Boolean?>(peerA to true), MessagesReachRules.latestCanSend(listOf(poke, message)))
        assertEquals(mapOf<String, Boolean?>(peerA to false), MessagesReachRules.latestCanSend(listOf(message, row(11.0, false, poke = true))))
        // 같은 종류끼리 같은 시각이면 뒤에 온 줄(맥 last(where:)).
        assertEquals(mapOf<String, Boolean?>(peerA to false), MessagesReachRules.latestCanSend(listOf(message, row(10.0, false, poke = false))))
        assertEquals(mapOf<String, Boolean?>(peerA to true), MessagesReachRules.latestCanSend(listOf(poke, row(10.0, true, poke = true))))
        // 칸 없는 줄만 있으면 비어 있다 · peer_deleted 만 있으면 키는 서고 값은 null.
        assertEquals(emptyMap(), MessagesReachRules.latestCanSend(listOf(row(12.0, null, poke = true))))
        assertEquals(mapOf<String, Boolean?>(peerA to null), MessagesReachRules.latestCanSend(listOf(message, row(12.0, null, poke = true, peerDeleted = false))))
    }

    @Test
    fun missingColumnInGroupModeFallsBackToTheDirectoryAndSummary(): Unit = runTest {
        val r = rig { s ->
            // 칸 없는 줄(옛 함수로 접힌 응답) — 명부에는 B 만.
            s.rows += ReachServer.Row("a1", peerA, 100, mine = false)
            s.rows += ReachServer.Row("b1", peerB, 100, mine = false)
            s.directory = ReachServer.directory(ReachServer.person(peerB, "비", teamIds = listOf("team-1")))
            // 줄이 없는 C 는 요약 줄의 can_send 로.
            s.summary = """{"status":"ok","total":1,"peers":[{"peer_user_id":"$peerC","count":1,"last_epoch_ms":1000,"can_send":false}]}"""
        }
        loadAll(r, directory = false)
        // 명부를 아직 모른다 — 보조 판정을 하지 않는다(서버가 invalid 로 답한다).
        assertTrue(r.store.canReach(peerA))
        assertTrue(r.store.canReach(peerB))
        assertFalse(r.store.canReach(peerC), "줄이 없으면 요약 줄 값")
        r.store.loadDirectory(force = true)
        advanceUntilIdle()
        assertFalse(r.store.canReach(peerA), "group · 칸 없음 · 명부에 없음 → 못 보냄")
        assertTrue(r.store.canReach(peerB), "명부에 있으면 보낼 수 있음")
        assertEquals(MessagesSendBlock.notSameGroup, r.store.sendBlock(peerA))
        r.h.assertClean()
    }

    @Test
    fun legacyIsVersionNineCanSendIsNotRead(): Unit = runTest {
        // 기준선: 위와 같은 줄 · 명부 · 요약에 can_send=false 까지 — legacy 는 읽지 않는다(늘 보낼 수 있음).
        val r = rig(TestServerMode.legacy) { s ->
            s.rows += ReachServer.Row("a1", peerA, 100, mine = false, canSend = false)
            s.rows += ReachServer.Row("b1", peerB, 100, mine = false)
            s.directory = ReachServer.directory(ReachServer.person(peerC, "씨", teamIds = listOf("team-1")))
            s.summary = """{"status":"ok","total":1,"peers":[{"peer_user_id":"$peerC","count":1,"last_epoch_ms":1000,"can_send":false}]}"""
        }
        loadAll(r)
        for (peer in listOf(peerA, peerB, peerC)) {
            assertTrue(r.store.canReach(peer), peer)
            assertNull(r.store.sendBlock(peer), peer)
        }
        assertEquals(emptySet(), r.store.readOnlyPeerIDs)
        r.store.setDraft("안녕", peerA)
        assertTrue(r.store.sendDraft(peerA, isComposing = false))
        advanceUntilIdle()
        assertEquals(1, r.sends())
        r.h.assertClean()
    }

    // ---------------------------------------------------------------- ④ 탈퇴한 사용자

    @Test
    fun deletedPeerIsNamedHiddenFaceReadOnlyAndCannotBeBlocked(): Unit = runTest {
        val r = rig { s ->
            // A 가 보낸 줄은 from_deleted(이름 · 사진 null — §13-6 I), 가장 최근 줄은 내가 보낸 말(서버 이름 폴백 '사용자').
            s.rows += ReachServer.Row("a1", peerA, 100, mine = false, canSend = false, fromDeleted = true, name = null)
            s.rows += ReachServer.Row("a2", peerA, 200, mine = true, canSend = false, fromDeleted = false, name = "사용자")
            s.rows += ReachServer.Row("b1", peerB, 100, mine = false, canSend = true, fromDeleted = false, name = "비")
        }
        loadAll(r)
        assertEquals(setOf(peerA), r.store.deletedPeerIDs)
        assertEquals("탈퇴한 사용자", r.store.peerName(peerA), "가장 최근 줄이 내 말이어도 '탈퇴한 사용자'")
        assertNull(r.store.peerAvatarURL(peerA), "탈퇴한 상대의 옛 사진 주소를 쓰면 안 된다")
        assertEquals("탈퇴한 사용자", r.store.conversationHeader(peerA).title)
        assertFalse(r.store.showsBlockAction(peerA))
        assertEquals(MessagesSendBlock.deletedPeer, r.store.sendBlock(peerA))
        assertEquals(MessagesReachText.deletedPeerLine, r.store.composerNotice(peerA))
        assertFalse(r.store.canSend(peerA))
        val row = r.store.threadItems(r.h.now()).first { it.peerUserID == peerA }
        assertEquals("탈퇴한 사용자", row.peerName)
        assertNull(row.peerAvatarURL)
        assertTrue(row.isPeerDeleted)
        assertTrue(row.isReadOnly)
        // 기준선: 같은 서버의 다른 상대.
        assertEquals("비", r.store.peerName(peerB))
        assertTrue(r.store.showsBlockAction(peerB))
        assertFalse(r.store.threadItems(r.h.now()).first { it.peerUserID == peerB }.isPeerDeleted)
        r.h.assertClean()
    }

    /**
     * 〔판 10 · WP-19〕 `peer_deleted`(계약 §13-7 G05 — 그 줄의 상대가 탈퇴, **내가 보낸 줄에도** 붙는다): 상대가 보낸 줄이 하나도 없어도(내 말만 오간 대화)
     * '탈퇴한 사용자' · 읽기만 · 차단 없음. 요약 줄의 `peer_deleted` 도 같다. 기준선 = 같은 줄인데 peer_deleted=false 인 상대.
     */
    @Test
    fun peerDeletedOnMyOwnRowsMarksTheDeletedUser(): Unit = runTest {
        val r = rig { s ->
            s.rows += ReachServer.Row("a1", peerA, 100, mine = true, canSend = false, fromDeleted = false, name = "사용자", peerDeleted = true)
            s.rows += ReachServer.Row("b1", peerB, 100, mine = true, canSend = true, fromDeleted = false, name = "비", peerDeleted = false)
            s.summary = """{"status":"ok","total":1,"peers":[{"peer_user_id":"$peerC","count":1,"last_epoch_ms":1000,"from_deleted":false,"peer_deleted":true}]}"""
        }
        loadAll(r)
        assertEquals(setOf(peerA, peerC), r.store.deletedPeerIDs, "내가 보낸 줄 · 요약 줄의 peer_deleted 로 안다")
        assertEquals("탈퇴한 사용자", r.store.peerName(peerA))
        assertFalse(r.store.showsBlockAction(peerA))
        assertEquals(MessagesSendBlock.deletedPeer, r.store.sendBlock(peerA))
        assertTrue(r.store.threadItems(r.h.now()).first { it.peerUserID == peerA }.isPeerDeleted)
        // 기준선: 같은 모양 줄 · peer_deleted=false.
        assertEquals("비", r.store.peerName(peerB))
        assertTrue(r.store.showsBlockAction(peerB))
        assertNull(r.store.sendBlock(peerB))
        r.h.assertClean()
    }

    /**
     * 〔판 10 · WP-19〕 legacy 의 표 반환 함수는 새 칸을 **중립값**으로 싣는다(can_send true · from_deleted false · peer_deleted false · team_ids [] — 서버 안정화
     * 11-26). 그 값이 판 9 판정을 흔들지 않는다: 칸이 없는 판 9 응답(기준선)과 보이는 값이 모두 같다 — 보내기 · 읽기만 · 탈퇴 · 차단 · 이름 · 새 대화 두 묶음.
     */
    @Test
    fun legacyNeutralColumnsDoNotChangeVersionNineBehavior(): Unit = runTest {
        data class Seen(
            val reach: List<Boolean>, val blocks: List<MessagesSendBlock?>, val readOnly: Set<String>, val deleted: Set<String>,
            val names: List<String?>, val blockActions: List<Boolean>, val sections: Any?, val directorySize: Int, val sent: Int,
        )
        suspend fun TestScope.observe(neutral: Boolean): Seen {
            val r = rig(TestServerMode.legacy) { s ->
                val cs = if (neutral) true else null
                val fd = if (neutral) false else null
                s.rows += ReachServer.Row("a1", peerA, 100, mine = false, canSend = cs, fromDeleted = fd, name = "에이", peerDeleted = fd)
                s.rows += ReachServer.Row("a2", peerA, 200, mine = true, canSend = cs, fromDeleted = fd, name = "에이", peerDeleted = fd)
                s.rows += ReachServer.Row("b1", peerB, 150, mine = false, kind = "poke", canSend = cs, fromDeleted = fd, name = "비", peerDeleted = fd)
                s.directory = ReachServer.directory(
                    ReachServer.person(peerA, "에이", teamIds = if (neutral) emptyList() else null),
                    ReachServer.person(peerC, "씨", working = true, teamIds = if (neutral) emptyList() else null),
                )
                val tail = if (neutral) ""","can_send":true,"from_deleted":false,"peer_deleted":false""" else ""
                s.summary = """{"status":"ok","total":1,"peers":[{"peer_user_id":"$peerC","count":1,"last_epoch_ms":1000$tail}]}"""
            }
            loadAll(r)
            val peers = listOf(peerA, peerB, peerC)
            r.store.setDraft("안녕", peerA)
            assertTrue(r.store.sendDraft(peerA, isComposing = false))
            advanceUntilIdle()
            r.h.assertClean()
            return Seen(
                peers.map { r.store.canReach(it) }, peers.map { r.store.sendBlock(it) }, r.store.readOnlyPeerIDs, r.store.deletedPeerIDs,
                peers.map { r.store.peerName(it) }, peers.map { r.store.showsBlockAction(it) },
                r.store.directorySections(r.store.visibleDirectory("")), r.store.visibleDirectory("").size, r.sends(),
            )
        }
        val pan9 = observe(neutral = false)
        val neutral = observe(neutral = true)
        assertEquals(pan9, neutral, "legacy 중립값이 판 9 판정을 바꿨다")
        assertEquals(listOf(true, true, true), neutral.reach)
        assertEquals(emptySet(), neutral.deleted)
        assertEquals(emptySet(), neutral.readOnly)
        assertNull(neutral.sections, "legacy 는 새 대화 두 묶음(그룹 절 없음)")
        assertEquals(1, neutral.sent)
    }

    @Test
    fun deletedPeerNameAlsoReachesBubblesPokeLinesAndPokeOnlyRows(): Unit = runTest {
        val r = rig { s ->
            // A: 탈퇴한 상대가 보낸 말 · 찌르기(서버 이름 null → 폴백 '사용자') + 내가 보낸 말.
            s.rows += ReachServer.Row("a1", peerA, 100, mine = false, canSend = false, fromDeleted = true, name = null)
            s.rows += ReachServer.Row("ap", peerA, 150, mine = false, kind = "poke", canSend = false, fromDeleted = true, name = null)
            s.rows += ReachServer.Row("a2", peerA, 200, mine = true, canSend = false, fromDeleted = false, name = "사용자")
            // C: 찌르기만 남은 탈퇴한 상대(목록 줄 이름 · 미리 보기가 찌르기 줄에서 온다).
            s.rows += ReachServer.Row("cp", peerC, 120, mine = false, kind = "poke", canSend = false, fromDeleted = true, name = null)
            // 기준선: 같은 모양의 살아 있는 상대 B.
            s.rows += ReachServer.Row("b1", peerB, 100, mine = false, canSend = true, fromDeleted = false, name = "비")
            s.rows += ReachServer.Row("bp", peerB, 150, mine = false, kind = "poke", canSend = true, fromDeleted = false, name = "비")
        }
        loadAll(r)
        fun bubbles(peer: String) = r.store.conversationItems(peer).filterIsInstance<MessagesConversationItem.bubble>().filter { !it.isMine }
        fun pokeTexts(peer: String) = r.store.conversationItems(peer).filterIsInstance<MessagesConversationItem.poke>().map { it.line.text }
        // 말풍선 소리 · 메시지 신고 시트가 읽는 이름 · 찌르기 줄 주어가 '사용자'로 새지 않는다(대화 머리와 같은 이름).
        assertEquals(listOf("탈퇴한 사용자"), bubbles(peerA).map { it.line.entry.peerName })
        assertTrue(bubbles(peerA).all { it.line.entry.avatarURL == null })
        assertTrue(pokeTexts(peerA).single().startsWith("탈퇴한 사용자님이"), pokeTexts(peerA).single())
        val rows = r.store.threadItems(r.h.now()).associateBy { it.peerUserID }
        val c = rows.getValue(peerC)
        assertEquals("탈퇴한 사용자", c.peerName)
        assertTrue(c.previewText.startsWith("탈퇴한 사용자님이"), c.previewText)
        assertTrue(c.isPeerDeleted && c.isReadOnly)
        // 기준선: 살아 있는 상대는 서버 이름 그대로.
        assertEquals(listOf("비"), bubbles(peerB).map { it.line.entry.peerName })
        assertTrue(pokeTexts(peerB).single().startsWith("비님이"), pokeTexts(peerB).single())
        assertTrue(rows.getValue(peerB).previewText.startsWith("비님이"), rows.getValue(peerB).previewText)
        r.h.assertClean()
    }

    /**
     * 〔골든 3부〕 맥 0966faf9 ①: 탈퇴한 상대의 **찌르기 줄**은 메시지 줄과 한 규칙 — '탈퇴한 사용자' · 사진 없음. `from_deleted` 없이 `peer_deleted` 만 실린 찌르기
     * (받은 것 · 내가 보낸 것)도 같다 — 찌르기만 오간 대화가 그렇다. 서버 이름 · 사진 주소가 실려 와도 쓰지 않는다. 기준선 = 같은 모양 · peer_deleted=false 인 B.
     */
    @Test
    fun peerDeletedPokeOnlyRowsAreNamedDeletedWithoutPhoto(): Unit = runTest {
        val r = rig { s ->
            s.rows += ReachServer.Row("ak", peerA, 150, mine = false, kind = "poke", canSend = false, name = "사용자", peerDeleted = true)
            s.rows += ReachServer.Row("ck", peerC, 160, mine = true, kind = "ultra", canSend = false, name = "씨", peerDeleted = true)
            s.rows += ReachServer.Row("bk", peerB, 150, mine = false, kind = "poke", canSend = true, name = "비", peerDeleted = false)
        }
        loadAll(r)
        fun pokeTexts(peer: String) = r.store.conversationItems(peer).filterIsInstance<MessagesConversationItem.poke>().map { it.line.text }
        val rows = r.store.threadItems(r.h.now()).associateBy { it.peerUserID }
        assertEquals(setOf(peerA, peerC), r.store.deletedPeerIDs)
        for (peer in listOf(peerA, peerC)) {
            val row = rows.getValue(peer)
            assertEquals("탈퇴한 사용자", row.peerName, peer)
            assertNull(row.peerAvatarURL, peer)
            assertTrue(row.isPeerDeleted && row.isReadOnly, peer)
            assertEquals("탈퇴한 사용자", r.store.peerName(peer), peer)
            assertNull(r.store.peerAvatarURL(peer), "실려 온 사진 주소를 쓰지 않는다 — $peer")
            assertEquals(MessagesSendBlock.deletedPeer, r.store.sendBlock(peer), peer)
            assertFalse(r.store.showsBlockAction(peer), peer)
        }
        assertTrue(pokeTexts(peerA).single().startsWith("탈퇴한 사용자님이"), pokeTexts(peerA).single())
        assertTrue(rows.getValue(peerA).previewText.startsWith("탈퇴한 사용자님이"), rows.getValue(peerA).previewText)
        // 기준선: 살아 있는 상대 — 서버 이름 · 사진 그대로.
        val b = rows.getValue(peerB)
        assertEquals("비", b.peerName)
        assertEquals("https://x.invalid/$peerB.jpg", r.store.peerAvatarURL(peerB))
        assertFalse(b.isPeerDeleted || b.isReadOnly)
        assertTrue(pokeTexts(peerB).single().startsWith("비님이"), pokeTexts(peerB).single())
        r.h.assertClean()
    }

    // ---------------------------------------------------------------- ⑤ 정지된 나 — 보내기 입구(서버 문)

    @Test
    fun suspendedMeLocksEverySendInBothModes(): Unit = runTest {
        for (mode in TestServerMode.entries) {
            val r = rig(mode) { s ->
                s.bootstrap = ReachServer.suspended(mode)
                s.rows += ReachServer.Row("b1", peerB, 100, mine = false, canSend = true)
            }
            loadAll(r)
            assertFalse(r.h.context.serverGate.sendEntriesOpen, "$mode: 서버 문이 정지를 모른다")
            r.store.setDraft("안녕", peerB)
            assertEquals(MessagesSendBlock.suspended, r.store.sendBlock(peerB), "$mode")
            assertEquals("계정이 정지돼 지금은 메시지를 보낼 수 없어요", r.store.composerNotice(peerB))
            assertFalse(r.store.canSend(peerB))
            assertFalse(r.store.canSendSticker(peerB))
            assertFalse(r.store.canSendPhoto(peerB))
            assertFalse(r.store.sendDraft(peerB, isComposing = false))
            advanceUntilIdle()
            assertEquals(0, r.sends(), "$mode: 정지인데 보냈다")
            assertFalse(r.store.isReadOnly(peerB), "정지는 상대 탓이 아니다 — 줄에 '읽기만'을 달지 않는다")
            r.h.assertClean()
        }
        // 기준선: 정지 아님(같은 줄).
        val open = rig { s -> s.rows += ReachServer.Row("b1", peerB, 100, mine = false, canSend = true) }
        loadAll(open)
        open.store.setDraft("안녕", peerB)
        assertTrue(open.store.canSend(peerB))
    }

    // ---------------------------------------------------------------- ⑥ 새 보내기 상태값

    @Test
    fun serverSuspendedAndForbiddenWordSpeakTheirSentencesAndKeepTheDraft(): Unit = runTest {
        val r = rig { s -> s.rows += ReachServer.Row("b1", peerB, 100, mine = false, canSend = true) }
        loadAll(r)
        r.store.conversationDidAppear(peerB, "t1")
        advanceUntilIdle()
        r.server.sendReply = Reply.Json("""{"status":"forbidden_word"}""")
        r.store.setDraft("나쁜 말", peerB)
        assertTrue(r.store.sendDraft(peerB, isComposing = false))
        advanceUntilIdle()
        assertEquals("보낼 수 없는 낱말이 있어요. 고쳐서 보내 주세요", r.store.sendNotices[peerB])
        assertEquals("나쁜 말", r.store.draft(peerB), "금칙어 거절이 초안을 지웠다")
        assertEquals(emptyList(), r.store.pendingOutgoing)
        r.server.sendReply = Reply.Json("""{"status":"suspended"}""")
        assertTrue(r.store.sendDraft(peerB, isComposing = false))
        advanceUntilIdle()
        assertEquals(MessageNoticeText.suspended, r.store.sendNotices[peerB])
        assertEquals("나쁜 말", r.store.draft(peerB))
        // 기준선: 모르는 낱말은 지금 일반 안내.
        r.server.sendReply = Reply.Json("""{"status":"no_such_word"}""")
        assertTrue(r.store.sendDraft(peerB, isComposing = false))
        advanceUntilIdle()
        assertEquals(MessageNoticeText.invalid, r.store.sendNotices[peerB])
        r.h.assertClean()
    }

    @Test
    fun groupInvalidSaysNotSameGroupOnlyWhenThePeerIsReadOnlyAndRefetches(): Unit = runTest {
        val r = rig { s -> s.rows += ReachServer.Row("b1", peerB, 100, mine = false, canSend = true) }
        loadAll(r)
        r.store.conversationDidAppear(peerB, "t1")
        advanceUntilIdle()
        // ① 보낼 때는 같은 그룹이었고 답을 기다리는 동안 이력이 can_send=false 를 실어 왔다 → '같은 그룹이 아니라서'.
        val gate = CompletableDeferred<Unit>()
        r.server.sendReply = Reply.Gate(gate, Reply.Json("""{"status":"invalid"}"""))
        r.store.setDraft("안녕", peerB)
        assertTrue(r.store.sendDraft(peerB, isComposing = false))
        runCurrent()
        r.server.rows.clear()
        r.server.rows += ReachServer.Row("b1", peerB, 100, mine = false, canSend = false)
        // 붙잡은 보내기가 있는 동안은 가상 시간을 밀지 않는다(밀면 붙잡힌 요청이 HTTP 시한에 걸린다) — 지금 몫만 돌린다.
        r.store.requestActivityRefresh(includeHistory = true)
        repeat(20) { runCurrent() }
        assertFalse(r.store.canReach(peerB), "시험 조립: 답을 기다리는 동안 이력이 can_send=false 를 실어 와야 한다")
        val historiesBefore = r.histories()
        val directoriesBefore = r.h.count("app_user_directory")
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals("같은 그룹이 아니라서 보낼 수 없어요", r.store.sendNotices[peerB])
        assertEquals("안녕", r.store.draft(peerB))
        assertTrue(r.histories() > historiesBefore, "group 의 invalid 뒤 이력(can_send)을 다시 받지 않았다")
        assertTrue(r.h.count("app_user_directory") > directoriesBefore, "group 의 invalid 뒤 명부를 다시 받지 않았다")
        assertEquals(MessagesReachText.notSameGroupLine, r.store.composerNotice(peerB), "읽기만 줄이 결과 문구보다 앞선다")
        r.h.assertClean()
    }

    @Test
    fun groupPhotoInvalidRefetchesHistoryAndDirectoryLikeText(): Unit = runTest {
        // 글 보내기의 짝(위 시험): 사진 보내기가 group 에서 invalid 를 받으면 이력(can_send) · 명부를 다시 받는다. 기준선 legacy — 다시 받지 않는다.
        for (mode in TestServerMode.entries) {
            val server = ReachServer().apply { rows += ReachServer.Row("b1", peerB, 100, mine = false, canSend = true) }
            val h = StoreHarness(this) { r ->
                when {
                    r.rpcName == "send_photo_message" -> Reply.Json("""{"status":"invalid"}""")
                    r.method == "POST" && r.path.startsWith("/storage/v1/object/message-photos/") -> Reply.Json("""{"Key":"ok"}""")
                    else -> server.route(r)
                }
            }
            h.serverMode = mode
            h.signIn()
            val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
            store.photoEncoder = PhotoEncoding { data -> EncodedPhoto(data, 64, 48) }
            store.photoComputeContext = StandardTestDispatcher(testScheduler)
            store.newPhotoID = { "0f8fad5b-d9cb-469f-a165-000000000001" }
            store.conversationDidAppear(peerB, "t1")
            advanceUntilIdle()
            store.preparePhoto("jpeg".encodeToByteArray(), peerB)
            advanceUntilIdle()
            assertTrue(store.photoDraft(peerB) != null, "$mode: 시험 조립 — 사진을 골라야 한다")
            val histories = h.count("message_history_with_pokes")
            val directories = h.count("app_user_directory")
            store.sendPhotoDraft(peerB)
            advanceUntilIdle()
            assertEquals(1, h.count("send_photo_message"), "$mode")
            assertEquals(MessageNoticeText.invalid, store.sendNotices[peerB], "$mode: 같은 그룹(can_send=true)이면 지금 일반 안내")
            if (mode == TestServerMode.group) {
                assertTrue(h.count("message_history_with_pokes") > histories, "group 의 사진 invalid 뒤 이력(can_send)을 다시 받지 않았다")
                assertTrue(h.count("app_user_directory") > directories, "group 의 사진 invalid 뒤 명부를 다시 받지 않았다")
            } else {
                assertEquals(histories, h.count("message_history_with_pokes"), "legacy 가 판 9 보다 더 불렀다")
                assertEquals(directories, h.count("app_user_directory"), "legacy 가 판 9 보다 더 불렀다")
            }
            h.assertClean()
        }
    }

    @Test
    fun invalidStaysTheOldSentenceWhenReachableOrInLegacy(): Unit = runTest {
        // 기준선 둘: group 인데 같은 그룹(can_send=true) · legacy(can_send=false 줄이 있어도 읽지 않는다) — 둘 다 지금 일반 안내.
        for ((mode, canSend) in listOf(TestServerMode.group to true, TestServerMode.legacy to false)) {
            val r = rig(mode) { s ->
                s.rows += ReachServer.Row("b1", peerB, 100, mine = false, canSend = canSend)
                s.sendReply = Reply.Json("""{"status":"invalid"}""")
            }
            loadAll(r)
            r.store.setDraft("안녕", peerB)
            assertTrue(r.store.sendDraft(peerB, isComposing = false), "$mode")
            advanceUntilIdle()
            assertEquals(MessageNoticeText.invalid, r.store.sendNotices[peerB], "$mode")
            r.h.assertClean()
        }
    }

    // ---------------------------------------------------------------- ⑦ 근무 판 — 보이는 그룹원만이 명부를 덮는다

    @Test
    fun presenceBoardUsesOnlyVisibleBoardMembersSoHiddenWorkDoesNotOverrideTheDirectory(): Unit = runTest {
        val server = GroupNowServer()
        val me = StoreHarness.ME
        server.boards["g-1"] = Reply.Json(
            GroupNowServer.board(
                "g-1",
                listOf(
                    GroupNowServer.member(me, "나", GroupNowServer.working("2026-09-17T01:20:00Z", 13_500, 86_400), role = "owner"),
                    // 이 그룹에서는 보이기를 끈 사람(visible=false) — 다른 그룹에서는 근무가 보여 명부가 '근무 중'이라 한다.
                    GroupNowServer.member("u-hide", "숨김", null),
                    // 보이는 그룹원 — 현황은 쉬는 중, 명부는 (낡은) 근무 중.
                    GroupNowServer.member("u-rest", "쉼", GroupNowServer.resting(3_000, 30_000)),
                ),
            ),
        )
        val directory = ReachServer.directory(
            ReachServer.person("u-hide", "숨김", working = true, teamIds = listOf("g-1", "g-2")),
            ReachServer.person("u-rest", "쉼", working = true, teamIds = listOf("g-1")),
        )
        server.base.override("rpc.app_user_directory", Reply.Json(directory))
        val h = StoreHarness(this) { server.route(it) }
        h.serverMode = TestServerMode.group
        h.signIn()
        val now = NowStore(h.context, h.storeScope, NowTodoStorage("/mem/wp11", InMemoryTodoFileSystem()), runsPeriodicRefresh = false, ManualScheduler())
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        store.nowStore = now
        now.appDidBecomeActive()
        store.loadDirectory(force = true)
        advanceUntilIdle()
        assertTrue(now.hasLoadedTeam, "시험 조립: 고른 그룹 현황을 받아야 한다")
        assertEquals(setOf(me, "u-rest"), now.visibleBoardMemberIDs)
        val board = store.presenceBoard(h.now())
        assertEquals(PresenceStatus.working, board.peers["u-hide"]?.status, "보이기를 끈 그룹원이 명부의 근무 값을 덮었다")
        // 기준선: 보이는 그룹원은 현황이 명부를 이긴다(쉬는 중).
        assertEquals(PresenceStatus.off, board.peers["u-rest"]?.status)
        h.assertClean()
    }

    /**
     * 〔WP-22 검토〕 정지된 다른 그룹원(board `suspended` — 계약 §13-7 11-26)은 '근무 안 보이기'와 다르다: 정지는 계정 전체라 어느 그룹에서도 근무가 안
     * 보인다. 낡은 명부가 '근무 중'이라 해도 메시지 판에 근무 중으로 서지 않는다(지금 탭 근무 중 목록 · 위젯과 같은 판단).
     * 기준선(다른 입력): 같은 판 · 같은 명부의 '근무 안 보이기' 그룹원은 명부 값 그대로 근무 중.
     */
    @Test
    fun presenceBoardNeverShowsSuspendedBoardMembersWorking(): Unit = runTest {
        val server = GroupNowServer()
        val me = StoreHarness.ME
        val banned = GroupNowServer.member("u-ban", "정지", null).replace("\"work\":", "\"suspended\":true,\"work\":")
        server.boards["g-1"] = Reply.Json(
            GroupNowServer.board(
                "g-1",
                listOf(
                    GroupNowServer.member(me, "나", GroupNowServer.working("2026-09-17T01:20:00Z", 13_500, 86_400), role = "owner"),
                    GroupNowServer.member("u-hide", "숨김", null),
                    banned,
                ),
            ),
        )
        val directory = ReachServer.directory(
            ReachServer.person("u-hide", "숨김", working = true, teamIds = listOf("g-1", "g-2")),
            // 낡은 명부(서버는 정지된 사람을 목록에서 빼지만, 받아 둔 목록이 남아 있다).
            ReachServer.person("u-ban", "정지", working = true, teamIds = listOf("g-1", "g-2")),
        )
        server.base.override("rpc.app_user_directory", Reply.Json(directory))
        val h = StoreHarness(this) { server.route(it) }
        h.serverMode = TestServerMode.group
        h.signIn()
        val now = NowStore(h.context, h.storeScope, NowTodoStorage("/mem/wp11", InMemoryTodoFileSystem()), runsPeriodicRefresh = false, ManualScheduler())
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        store.nowStore = now
        now.appDidBecomeActive()
        store.loadDirectory(force = true)
        advanceUntilIdle()
        assertTrue(now.hasLoadedTeam, "시험 조립: 고른 그룹 현황을 받아야 한다")
        assertEquals(setOf("u-ban"), now.suspendedBoardMemberIDs, "내 줄은 정지 표시가 아니다")
        val board = store.presenceBoard(h.now())
        assertEquals(PresenceStatus.off, board.peers["u-ban"]?.status, "정지된 그룹원이 낡은 명부 값으로 근무 중이 됐다")
        assertTrue(board.working.none { it.id == "u-ban" }, "정지된 그룹원이 '지금 근무 중' 줄에 섰다")
        // 기준선: 근무 안 보이기(정지 아님)는 명부 값 그대로(다른 그룹에서는 보일 수 있다).
        assertEquals(PresenceStatus.working, board.peers["u-hide"]?.status)
        h.assertClean()
    }
}
