// 계약: server-contract.md §3-2(역할표 · team_update · team_rotate_code · team_requests · team_request_decide · team_set_role · team_transfer_owner ·
// team_kick · team_leave · team_disband · team_set_my_prefs) · §3-3 team_status_board · §5-1 team · §13-6 A·B·K · §13-7 (g1) · WBS WP-08 시험
// 〔판 10 · WP-08〕 그룹 관리 스토어: 역할 × 동작 표 · forbidden → team_mine 다시 · 그룹장 나가기 → 넘기기 흐름 · 혼자 남은 그룹장 해산 ·
// 해산 · 내 설정 낙관/되돌림 · 요청 full/limit_teams 문구 · team 신호 → 화면 닫힘 + 한 줄 · legacy 호출 0.
// 계약: server-contract.md §13-7 (team_rotate_code 답 invite · team_status_board.members[].suspended — 11-26 서버 안정화 더함) — WP-22 시험: 코드 바꾸기는
//   답의 invite 로 바로(team_mine 0회) · 옛 서버만 다시 읽기 · 정지된 그룹원 = 지정 · 넘기기 메뉴 없음 · 넘길 후보에서 빠짐.
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.core.wire.models.GroupInvite
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.testkit.mock.PhoneForbiddenCalls
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class GroupManageStoresTest {
    private val me = StoreHarness.ME

    private fun row(
        id: String,
        name: String,
        role: String = "member",
        adminManaged: Boolean = false,
        memberCount: Int = 3,
        invite: String = "null",
        prefs: String = """{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true}""",
        joinPolicy: String = "open",
        visibility: String = "public",
    ): String =
        """{"team_id":"$id","name":"$name","role":"$role","visibility":"$visibility","join_policy":"$joinPolicy","admin_managed":$adminManaged,""" +
            """"member_count":$memberCount,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-11-01T00:00:00+00:00",""" +
            """"prefs":$prefs,"invite":$invite,"pending_requests":2,"chat_unread":0,"invite_by_members":false}"""

    private val inviteJson = """{"code":"ABCD2345","expires_at":null,"max_uses":null,"uses":1,"link":"https://aing-check.vercel.app/g/ABCD2345"}"""

    private fun mine(rows: List<String>): Reply = Reply.Json("""{"status":"ok","mode":"group","teams":[${rows.joinToString(",")}],"requests_out":[]}""")

    private fun member(id: String, name: String, role: String): String =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"aing","status_message":null,"role":"$role","center":null,""" +
            """"focus_mode":false,"badge":null,"work":{"visible":true,"is_working":false,"working_since":null,"today_seconds":0,"week_seconds":0,"stale":false}}"""

    private fun board(vararg members: String): Reply = Reply.Json(
        """{"status":"ok","team":{"team_id":"g-1","name":"새벽반","weekly_goal_hours":40,"member_count":${members.size},"my_role":"owner"},""" +
            """"week_start":"2026-11-30","now":"2026-12-01T03:00:00+00:00","members":[${members.joinToString(",")}]}""",
    )

    private fun status(s: String, extra: String = ""): Reply = Reply.Json("""{"status":"$s"$extra}""")

    /** group 하네스 + 그룹 스토어(지난 실행의 group app_bootstrap 저장본 → 로그인 직후부터 문 열림). */
    private suspend fun TestScope.make(
        teamMine: () -> Reply?,
        mode: TestServerMode = TestServerMode.group,
        /** group 서버 문 본문을 바꿀 때(정지 등) — 저장본과 로그인 직후 app_bootstrap 이 같은 본문. */
        bootstrap: String? = null,
        extra: (RecordedRequest) -> Reply? = { null },
    ): Pair<StoreHarness, GroupsStore> {
        val h = StoreHarness(this) { r ->
            when {
                r.rpcName == ServerModeFixtures.TEAM_MINE -> teamMine()
                bootstrap != null && r.rpcName == ServerModeFixtures.APP_BOOTSTRAP -> Reply.Json(bootstrap)
                else -> extra(r)
            }
        }
        h.serverMode = mode
        if (mode == TestServerMode.group) {
            h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$me","bootstrap":${bootstrap ?: ServerModeFixtures.appBootstrapGroup}}""")
        }
        val groups = GroupsStore(h.context, h.storeScope)
        h.signIn(me)
        return h to groups
    }

    private fun StoreHarness.teamMines(): Int = count(ServerModeFixtures.TEAM_MINE)
    private fun StoreHarness.bodyOf(rpc: String): String = storeRequests.last { it.rpcName == rpc }.bodyText
    private fun StoreHarness.groupCalls(): List<String> = storeRequests.mapNotNull { it.rpcName }.filter { it.startsWith("team_") && it != ServerModeFixtures.TEAM_MINE }

    private fun StoreHarness.assertGroupClean() {
        assertClean()
        assertEquals(emptyList(), PhoneForbiddenCalls.violations(server.requests, TestServerMode.group), "group 모드 금지 호출")
    }

    // ================================================================ 역할 × 동작 표(보임/숨김)

    private fun perms(role: String, adminManaged: Boolean = false, invite: Boolean = false) =
        GroupPermissions.of(GroupSummary(teamId = "t", role = role, adminManaged = adminManaged, invite = if (invite) GroupInvite(code = "C") else null))

    @Test
    fun roleActionTableMatchesContract() {
        data class Row(val name: String, val p: GroupPermissions)
        val rows = listOf(
            Row("owner", perms(GroupRole.owner, invite = true)),
            Row("deputy", perms(GroupRole.deputy, invite = true)),
            Row("member", perms(GroupRole.member)),
            Row("member+invite_by_members", perms(GroupRole.member, invite = true)),
            Row("admin_managed(owner)", perms(GroupRole.owner, adminManaged = true, invite = true)),
            Row("admin_managed(member)", perms(GroupRole.member, adminManaged = true)),
            Row("unknown role", perms("captain")),
        )
        // 칸: 프로필 · 목표 · 요청 · 코드 바꾸기 · 부그룹장 · 넘기기 · 해산 · 내보내기 · 초대 공유 · 관리 절 · 나가기 · 내 설정
        val expected = mapOf(
            "owner" to listOf(true, true, true, true, true, true, true, true, true, true, true, true),
            "deputy" to listOf(false, true, true, true, false, false, false, true, true, true, true, true),
            "member" to listOf(false, false, false, false, false, false, false, false, false, false, true, true),
            "member+invite_by_members" to listOf(false, false, false, false, false, false, false, false, true, false, true, true),
            "admin_managed(owner)" to listOf(false, false, false, false, false, false, false, false, false, false, true, true),
            "admin_managed(member)" to listOf(false, false, false, false, false, false, false, false, false, false, true, true),
            "unknown role" to listOf(false, false, false, false, false, false, false, false, false, false, true, true),
        )
        for ((name, p) in rows) {
            val actual = listOf(
                p.canEditProfile, p.canEditGoal, p.canManageRequests, p.canRotateCode, p.canAppointDeputy, p.canTransferOwner,
                p.canDisband, p.canKickSomeone, p.canShareInvite, p.showsManageSection, p.canLeave, p.canEditMyPrefs,
            )
            assertEquals(expected.getValue(name), actual, name)
        }
    }

    @Test
    fun memberRowMenusFollowTheTable() {
        val owner = perms(GroupRole.owner)
        val deputy = perms(GroupRole.deputy)
        val member = perms(GroupRole.member)
        assertEquals(
            listOf(GroupMemberAction.MakeDeputy, GroupMemberAction.TransferOwner, GroupMemberAction.Kick),
            owner.memberActions(GroupRole.member, isSelf = false), "그룹장 → 그룹원: 지정 · 넘기기 · 내보내기",
        )
        assertEquals(listOf(GroupMemberAction.RemoveDeputy, GroupMemberAction.TransferOwner, GroupMemberAction.Kick), owner.memberActions(GroupRole.deputy, false))
        assertEquals(emptyList(), owner.memberActions(GroupRole.owner, isSelf = true), "나(그룹장) 줄은 비어 있다")
        assertEquals(listOf(GroupMemberAction.Kick), deputy.memberActions(GroupRole.member, false), "부그룹장은 그룹원만 내보낸다")
        assertEquals(emptyList(), deputy.memberActions(GroupRole.deputy, false), "부그룹장 → 부그룹장: 없음")
        assertEquals(emptyList(), deputy.memberActions(GroupRole.owner, false))
        assertEquals(emptyList(), member.memberActions(GroupRole.member, false))
        assertEquals(emptyList(), perms(GroupRole.owner, adminManaged = true).memberActions(GroupRole.member, false), "운영자 관리 그룹은 읽기만")
    }

    // ================================================================ 그룹 설정 · forbidden

    @Test
    fun forbiddenRereadsTeamMineAndRollsBack(): Unit = runTest {
        val (h, groups) = make({ mine(listOf(row("g-1", "새벽반", role = "owner"))) }) { r ->
            if (r.rpcName == "team_update") status("forbidden") else null
        }
        val store = GroupSettingsStore(groups, "g-1")
        val before = h.teamMines()
        store.setPublic(false)
        assertFalse(store.isPublic, "누르는 순간 덮개")
        advanceUntilIdle()
        assertTrue(store.isPublic, "forbidden → 되돌림")
        assertEquals(GroupManageText.forbidden, store.notice)
        assertTrue(store.noticeIsError)
        assertEquals(before + 1, h.teamMines(), "forbidden → team_mine 한 번 다시")
        assertEquals("""{"p_team_id":"g-1","p_patch":{"visibility":"private"}}""", h.bodyOf("team_update"), "그 키 하나만")
        h.assertGroupClean()
    }

    @Test
    fun settingOkKeepsValueUntilTeamMineFollows(): Unit = runTest {
        var rows = listOf(row("g-1", "새벽반", role = "owner"))
        val (h, groups) = make({ mine(rows) }) { r ->
            if (r.rpcName == "team_update") {
                rows = listOf(row("g-1", "새벽반", role = "owner", joinPolicy = "approval"))
                status("ok")
            } else null
        }
        val store = GroupSettingsStore(groups, "g-1")
        store.setRequiresApproval(true)
        advanceUntilIdle()
        assertTrue(store.requiresApproval)
        assertNull(store.pendingPatch.joinPolicy, "team_mine 이 따라오면 덮개를 걷는다")
        assertEquals("approval", groups.groups.single().joinPolicy)
        assertEquals(GroupManageText.saved, store.notice)
        h.assertGroupClean()
    }

    @Test
    fun nameRuleTrimsAndBoundsBeforeCalling(): Unit = runTest {
        val (h, groups) = make({ mine(listOf(row("g-1", "새벽반", role = "owner"))) }) { r ->
            if (r.rpcName == "team_update") status("ok") else null
        }
        val store = GroupSettingsStore(groups, "g-1")
        assertNull(store.saveName("   "))
        assertEquals(GroupManageText.nameInvalid, store.notice)
        assertNull(store.saveName("가".repeat(21)))
        assertEquals(0, h.count("team_update"), "규칙 밖은 부르지 않는다")
        store.saveName("  아침반  ")
        advanceUntilIdle()
        assertEquals("""{"p_team_id":"g-1","p_patch":{"name":"아침반"}}""", h.bodyOf("team_update"))
        assertEquals(20, GroupNameRule.length("가".repeat(20)))
        assertEquals(1, GroupNameRule.length("😀"), "서로게이트 짝은 한 글자(서버 char_length)")
        h.assertGroupClean()
    }

    @Test
    fun nameInvalidFromServerShowsRule(): Unit = runTest {
        val (h, groups) = make({ mine(listOf(row("g-1", "새벽반", role = "owner"))) }) { r ->
            if (r.rpcName == "team_update") status("name_invalid") else null
        }
        val store = GroupSettingsStore(groups, "g-1")
        store.saveName("아침반")
        advanceUntilIdle()
        assertEquals("새벽반", store.name, "되돌림")
        assertEquals(GroupManageText.nameInvalid, store.notice)
        h.assertGroupClean()
    }

    @Test
    fun rotateCodeSendsOnlyChosenLimitsAndRereads(): Unit = runTest {
        val (h, groups) = make({ mine(listOf(row("g-1", "새벽반", role = "deputy", invite = inviteJson))) }) { r ->
            if (r.rpcName == "team_rotate_code") status("ok", ""","invite_code":"NEWC0DE2"""") else null
        }
        val store = GroupSettingsStore(groups, "g-1")
        val before = h.teamMines()
        store.rotateCode(expiresInDays = null, maxUses = null)
        advanceUntilIdle()
        assertEquals("""{"p_team_id":"g-1"}""", h.bodyOf("team_rotate_code"), "없음 = 키를 뺀다(서버 기본값)")
        assertEquals(before + 1, h.teamMines(), "새 링크는 team_mine 에서")
        assertEquals(GroupManageText.rotated, store.notice)
        store.rotateCode(expiresInDays = 7, maxUses = 10)
        advanceUntilIdle()
        val body = h.bodyOf("team_rotate_code")
        assertTrue(body.contains("\"p_expires_at\":\"") && body.contains("\"p_max_uses\":10"), body)
        h.assertGroupClean()
    }

    // ================================================================ 〔WP-22〕 코드 바꾸기 답의 invite

    private val rotatedInvite =
        """{"code":"NEWC0DE2","link":"https://aing-check.vercel.app/g/NEWC0DE2","expires_at":"2026-12-08T00:00:00Z","max_uses":10,"uses":0}"""

    /** 답에 invite 가 있으면 초대 시트 값(코드 · 링크 · 만료 · 횟수)을 그 답으로 바로 바꾸고 team_mine 은 한 번도 읽지 않는다. 나 탭 코드 칸(세션 값)도 같은 값. */
    @Test
    fun rotateCodeWithInviteUpdatesSheetWithoutTeamMine(): Unit = runTest {
        val (h, groups) = make({ mine(listOf(row("g-1", "새벽반", role = "deputy", invite = inviteJson))) }) { r ->
            if (r.rpcName == "team_rotate_code") status("ok", ""","invite_code":"NEWC0DE2","invite":$rotatedInvite""") else null
        }
        val store = GroupSettingsStore(groups, "g-1")
        assertEquals("ABCD2345", store.summary?.invite?.code)
        val before = h.teamMines()
        store.rotateCode(expiresInDays = 7, maxUses = 10)
        advanceUntilIdle()
        assertEquals(0, h.teamMines() - before, "invite 가 있으면 team_mine 을 다시 읽지 않는다(호출 0회)")
        val invite = store.summary?.invite
        assertEquals(
            GroupInvite(code = "NEWC0DE2", expiresAt = "2026-12-08T00:00:00Z", maxUses = 10, uses = 0, link = "https://aing-check.vercel.app/g/NEWC0DE2"),
            invite,
            "초대 시트(코드 · 링크 · 만료 · 횟수)가 답의 값",
        )
        assertEquals("NEWC0DE2", h.context.sessionStore.profile?.selectedGroup?.invite?.code, "나 탭 코드 칸도 같은 세션 값을 본다")
        assertEquals("NEWC0DE2", GroupSettingsStore(groups, "g-1").summary?.invite?.code, "다른 화면 스토어도 같은 값")
        assertEquals(GroupManageText.rotated, store.notice)
        assertFalse(store.isRotating)
        h.assertGroupClean()
    }

    /**
     * 코드 바꾸기 앞에 떠난 team_mine 읽기가 늦게 와도 바꾼 코드를 옛 코드로 되돌리지 않는다(그 뒤 떠난 읽기는 그대로 이긴다).
     * 〔WP-22 검토〕 그 늦은 읽기를 통째로 버리지도 않는다 — 실시간 `team` 신호 · 다른 화면이 부른 읽기가 싣고 온 다른 변경(여기서는 그룹 이름 ·
     * 새로 든 그룹)은 받고, 이 그룹의 초대만 바꾼 값으로 둔다.
     */
    @Test
    fun rotatedInviteIsNotRevertedByAnOlderRead(): Unit = runTest {
        val gate = CompletableDeferred<Unit>()
        var slow = false
        var after = false
        val newRow = row("g-1", "새벽반", role = "owner", invite = rotatedInvite.replace("\"uses\":0", "\"uses\":1"))
        val (h, groups) = make({
            when {
                after -> mine(listOf(newRow))
                // 늦은 읽기: 옛 코드 + 그 사이 바뀐 이름 · 새로 든 그룹(실시간 team 신호가 부른 읽기라 치자).
                slow -> Reply.Gate(gate, mine(listOf(row("g-1", "새벽반 2기", role = "owner", invite = inviteJson), row("g-2", "점심반"))))
                else -> mine(listOf(row("g-1", "새벽반", role = "owner", invite = inviteJson)))
            }
        }) { r -> if (r.rpcName == "team_rotate_code") status("ok", ""","invite_code":"NEWC0DE2","invite":$rotatedInvite""") else null }
        val store = GroupSettingsStore(groups, "g-1")
        slow = true
        val reads = h.teamMines()
        groups.refresh()
        runCurrent()
        assertEquals(reads + 1, h.teamMines(), "옛 코드를 실은 읽기가 떠나 서버에 걸려 있다")
        assertTrue(groups.isRefreshing)
        store.rotateCode(null, null)
        runCurrent() // 가상 시간을 밀지 않는다 — 밀면 걸린 읽기가 요청 시간 초과로 먼저 끝난다.
        assertEquals("NEWC0DE2", store.summary?.invite?.code)
        assertTrue(groups.isRefreshing, "앞서 떠난 읽기는 아직 안 왔다")
        gate.complete(Unit)
        advanceUntilIdle()
        assertFalse(groups.isRefreshing)
        assertEquals("NEWC0DE2", store.summary?.invite?.code, "앞서 떠난 읽기의 옛 코드로 되돌리지 않는다")
        assertEquals(0L, store.summary?.invite?.uses, "초대 칸은 통째로 바꾼 값(옛 읽기의 횟수 1 이 아니다)")
        assertEquals("새벽반 2기", store.summary?.name, "앞서 떠난 읽기의 다른 변경(이름)은 받는다 — 통째로 버리지 않는다")
        assertEquals(listOf("g-1", "g-2"), groups.groups.map { it.teamId }, "그 읽기가 실은 새 그룹도 받는다")
        after = true
        groups.refresh()?.join()
        assertEquals(1L, store.summary?.invite?.uses, "뒤에 떠난 읽기는 이긴다")
        assertEquals("새벽반", store.summary?.name)
        h.assertGroupClean()
    }

    /** 방어: 답의 invite 가 깨졌거나(코드 없음) 옛 서버(칸 없음)면 지금처럼 team_mine 을 한 번 다시 읽는다. */
    @Test
    fun rotateCodeWithoutUsableInviteRereads(): Unit = runTest {
        for (extra in listOf(""","invite_code":"NEWC0DE2"""", ""","invite_code":"NEWC0DE2","invite":{"code":null,"link":null}""")) {
            val (h, groups) = make({ mine(listOf(row("g-1", "새벽반", role = "owner", invite = inviteJson))) }) { r ->
                if (r.rpcName == "team_rotate_code") status("ok", extra) else null
            }
            val store = GroupSettingsStore(groups, "g-1")
            val before = h.teamMines()
            store.rotateCode(null, null)
            advanceUntilIdle()
            assertEquals(before + 1, h.teamMines(), extra)
            assertEquals(GroupManageText.rotated, store.notice)
            h.assertGroupClean()
        }
    }

    // ================================================================ 〔WP-22〕 정지된 그룹원(board suspended)

    /** 정지된 다른 그룹원: 부그룹장 지정 · 넘기기 메뉴 없음(서버도 넘기기 invalid) — 해제 · 내보내기는 남는다. 정지 아님은 지금 그대로. */
    @Test
    fun suspendedTargetMenusDropAppointAndTransfer() {
        val owner = perms(GroupRole.owner)
        assertEquals(
            listOf(GroupMemberAction.MakeDeputy, GroupMemberAction.TransferOwner, GroupMemberAction.Kick),
            owner.memberActions(GroupRole.member, isSelf = false),
        )
        assertEquals(listOf(GroupMemberAction.Kick), owner.memberActions(GroupRole.member, isSelf = false, targetSuspended = true))
        assertEquals(
            listOf(GroupMemberAction.RemoveDeputy, GroupMemberAction.Kick),
            owner.memberActions(GroupRole.deputy, isSelf = false, targetSuspended = true),
        )
        assertEquals(listOf(GroupMemberAction.Kick), perms(GroupRole.deputy).memberActions(GroupRole.member, isSelf = false, targetSuspended = true))
    }

    private fun suspendedMember(id: String, name: String, role: String): String =
        """{"user_id":"$id","display_name":"$name","avatar_url":"https://x/p.jpg","character":"aing","status_message":null,"role":"$role","center":null,""" +
            """"focus_mode":null,"badge":null,"suspended":true,"work":{"visible":false,"is_working":null,"working_since":null,"today_seconds":null,"week_seconds":null,"stale":null}}"""

    /** 그룹원 화면: 정지된 다른 사람만 꼬리표 · 메뉴가 준다. 정지된 내 줄은 꼬리표 없음. 그룹장 나가기 넘길 후보에서 정지된 사람은 빠진다. */
    /**
     * 〔프로필 검토 12-05 A-1〕 명단을 받은 뒤 다시 받기에 실패하면 앞 명단은 그대로 두고 [GroupMembersStore.failedSinceLoad] 를 켠다 —
     * 끊김 판정 시각이 받은 시각이 아니라 지금이 된다(지금 탭 presenceJudgedAt 과 같은 뜻). 다시 성공하면 끈다. 오래됨 판정은 받은 시각에서 잰다.
     */
    @Test
    fun membersBoardFailureAfterLoadJudgesPresenceAtNow(): Unit = runTest {
        var fail = false
        val (h, groups) = make({ mine(listOf(row("g-1", "새벽반", role = "owner"))) }) { r ->
            when (r.rpcName) {
                "team_status_board" -> if (fail) Reply.Offline else board(member(me, "나", "owner"), member("u-2", "민트", "member"))
                else -> null
            }
        }
        val members = GroupMembersStore(groups, "g-1")
        assertTrue(members.isOlderThan(h.now(), 60.0), "받은 적이 없으면 오래된 것")
        members.load()
        advanceUntilIdle()
        val loadedAt = members.loadedAt!!
        assertEquals(GroupLoadState.Loaded, members.loadState)
        assertFalse(members.failedSinceLoad)
        assertFalse(members.isOlderThan(loadedAt.addingTimeInterval(59.0), 60.0))
        assertTrue(members.isOlderThan(loadedAt.addingTimeInterval(60.0), 60.0))
        val later = loadedAt.addingTimeInterval(1_800.0)
        assertEquals(loadedAt, members.presenceJudgedAt(later), "기준선: 받은 뒤 실패가 없으면 받은 시각으로 잰다")

        fail = true
        members.load()
        advanceUntilIdle()
        assertEquals(GroupLoadState.Loaded, members.loadState, "실패해도 앞 명단을 그대로 둔다(깜박이지 않게)")
        assertEquals(2, members.members.size)
        assertTrue(members.failedSinceLoad)
        assertEquals(later, members.presenceJudgedAt(later), "받은 뒤 실패면 지금 시각으로 잰다")
        assertEquals(loadedAt, members.loadedAt, "받은 시각은 실패로 바뀌지 않는다")

        fail = false
        members.load()
        advanceUntilIdle()
        assertFalse(members.failedSinceLoad, "다시 받으면 끈다")
        assertEquals(3, h.storeRequests.count { it.rpcName == "team_status_board" })
    }

    @Test
    fun membersScreenAndSuccessorsSkipSuspended(): Unit = runTest {
        val (h, groups) = make({ mine(listOf(row("g-1", "새벽반", role = "owner"))) }) { r ->
            when (r.rpcName) {
                "team_status_board" -> board(
                    suspendedMember(me, "나", "owner"),
                    member("u-2", "민트", "member"),
                    suspendedMember("u-3", "달토끼", "deputy"),
                    suspendedMember("u-4", "자두", "member"),
                )
                "team_leave" -> status("owner_must_transfer")
                else -> null
            }
        }
        val members = GroupMembersStore(groups, "g-1")
        members.load()
        advanceUntilIdle()
        val byID = members.members.associateBy { it.userId }
        assertFalse(members.isSuspendedOther(byID.getValue(me)), "정지된 내 줄은 꼬리표 없음")
        assertFalse(members.isSuspendedOther(byID.getValue("u-2")))
        assertTrue(members.isSuspendedOther(byID.getValue("u-3")))
        assertEquals(listOf(GroupMemberAction.RemoveDeputy, GroupMemberAction.Kick), members.actionsFor(byID.getValue("u-3")))
        assertEquals(listOf(GroupMemberAction.Kick), members.actionsFor(byID.getValue("u-4")))
        assertEquals(listOf(GroupMemberAction.MakeDeputy, GroupMemberAction.TransferOwner, GroupMemberAction.Kick), members.actionsFor(byID.getValue("u-2")))
        assertNull(members.perform(GroupMemberAction.TransferOwner, byID.getValue("u-4")), "메뉴에 없는 일은 부르지 않는다")

        val settings = GroupSettingsStore(groups, "g-1")
        settings.leave()
        advanceUntilIdle()
        val needs = assertIs<GroupLeaveState.NeedsTransfer>(settings.leaveState)
        assertEquals(listOf("u-2"), needs.candidates.map { it.userId }, "정지된 사람은 넘길 후보가 아니다")
        assertEquals(0, h.storeRequests.count { it.rpcName == "team_transfer_owner" })
        h.assertGroupClean()
    }

    @Test
    fun serverSuspendedRollsBackWithSuspendedText(): Unit = runTest {
        val (h, groups) = make({ mine(listOf(row("g-1", "새벽반", role = "owner"))) }) { r ->
            when (r.rpcName) {
                "team_update" -> status("suspended")
                "team_rotate_code" -> status("suspended")
                else -> null
            }
        }
        val store = GroupSettingsStore(groups, "g-1")
        store.saveWeeklyGoal(50)
        assertEquals(50L, store.weeklyGoalHours, "누르는 순간 덮개")
        advanceUntilIdle()
        assertEquals(40L, store.weeklyGoalHours, "suspended → 되돌림")
        assertEquals(GroupManageText.suspended, store.notice, "'잠시 뒤에 다시' 가 아니라 정지 문구")
        store.rotateCode(null, null)
        advanceUntilIdle()
        assertEquals(GroupManageText.suspended, store.notice)
        h.assertGroupClean()
    }

    /** 덮개: 다시 읽기 동안 같은 칸을 또 바꾸면 새 덮개는 남는다(깜박임 없음) · 다시 읽기가 실패하면 저장한 값을 계속 보인다. */
    @Test
    fun overlayKeepsNewerSaveAndSurvivesFailedReread(): Unit = runTest {
        var visibility = "public"
        val mineGate = CompletableDeferred<Unit>()
        var holdMine = false
        var failMine = false
        val updateGate = CompletableDeferred<Unit>()
        var updates = 0
        val (h, groups) = make({
            val body = mine(listOf(row("g-1", "새벽반", role = "owner", visibility = visibility)))
            when {
                failMine -> Reply.serverDown
                holdMine -> Reply.Gate(mineGate, body)
                else -> body
            }
        }) { r ->
            if (r.rpcName == "team_update") {
                val wanted = Regex("\"visibility\":\"([a-z]+)\"").find(r.bodyText)!!.groupValues[1]
                updates += 1
                if (updates == 1) {
                    visibility = wanted
                    status("ok")
                } else {
                    Reply.Gate(updateGate, status("ok")) // 서버 값은 시험이 문을 열 때 바꾼다
                }
            } else null
        }
        val store = GroupSettingsStore(groups, "g-1")
        holdMine = true
        store.setPublic(false)
        runCurrent()
        assertFalse(store.isPublic)
        store.setPublic(true)
        runCurrent()
        assertTrue(store.isPublic, "두 번째 저장의 덮개")
        holdMine = false
        mineGate.complete(Unit)
        runCurrent()
        assertTrue(store.isPublic, "첫 저장의 다시 읽기가 끝나도 두 번째 덮개를 걷지 않는다(옛 값 private 로 깜박이지 않게)")
        visibility = "public"
        updateGate.complete(Unit)
        advanceUntilIdle()
        assertTrue(store.isPublic)
        assertNull(store.pendingPatch.visibility, "team_mine 이 따라오면 걷는다")

        failMine = true
        store.setPublic(false)
        advanceUntilIdle()
        assertTrue(groups.lastRefreshFailed)
        assertFalse(store.isPublic, "다시 읽기 실패 — 서버에는 저장됐으니 저장한 값을 보인다")
        assertEquals(GroupManageText.saved, store.notice)
        h.assertGroupClean()
    }

    // ================================================================ 정지 — 관리 단추 숨김 · 관리 호출 0

    private val suspendedBootstrap =
        ServerModeFixtures.appBootstrapGroup.replace("\"suspended\":null", "\"suspended\":{\"until\":null,\"reason\":\"운영 정책\"}")

    @Test
    fun suspendedStaffKeepsOnlyLeaveAndMyPrefs(): Unit = runTest {
        val (h, groups) = make({ mine(listOf(row("g-1", "새벽반", role = "owner", invite = inviteJson))) }, bootstrap = suspendedBootstrap) { r ->
            when (r.rpcName) {
                "team_set_my_prefs" -> status("ok", ""","prefs":{"show_work":false,"notify_muted":false,"chat_muted":false,"celebrate":true}""")
                "team_requests" -> requestsBody
                "team_status_board" -> board(member(me, "나", "owner"), member("u-2", "민트", "member"))
                else -> null
            }
        }
        assertTrue(h.context.serverGate.isSuspended, "시험 조립: 정지")
        val settings = GroupSettingsStore(groups, "g-1")
        val p = settings.permissions
        assertEquals(
            listOf(false, false, false, false, false, false, false, false, false, false, true, true),
            listOf(
                p.canEditProfile, p.canEditGoal, p.canManageRequests, p.canRotateCode, p.canAppointDeputy, p.canTransferOwner,
                p.canDisband, p.canKickSomeone, p.canShareInvite, p.showsManageSection, p.canLeave, p.canEditMyPrefs,
            ),
            "정지된 그룹장 = 나가기 · 내 설정만",
        )
        assertEquals(p, settings.permissions(h.context.serverGate.state), "화면용 역할표도 같다")
        assertNull(settings.setPublic(false))
        assertEquals(GroupManageText.suspended, settings.notice)
        assertNull(settings.saveWeeklyGoal(10))
        assertNull(settings.rotateCode(7, 10))
        assertNull(settings.disband())

        val requests = GroupRequestsStore(groups, "g-1")
        requests.load()
        advanceUntilIdle()
        assertNull(requests.accept("r-1"))
        assertEquals(GroupManageText.suspended, requests.notice)

        val members = GroupMembersStore(groups, "g-1")
        members.load()
        advanceUntilIdle()
        val mint = members.members.first { it.userId == "u-2" }
        assertEquals(emptyList(), members.actionsFor(mint), "줄 메뉴 없음")
        assertNull(members.perform(GroupMemberAction.Kick, mint))

        settings.setShowWork(false)
        advanceUntilIdle()
        assertEquals(listOf("team_requests", "team_status_board", "team_set_my_prefs"), h.groupCalls(), "관리 호출 0 · 내 설정은 그대로")
        h.assertGroupClean()
    }

    // ================================================================ 그룹장 나가기 → 넘기기

    @Test
    fun ownerLeaveAsksToTransferThenTransfersAndLeaves(): Unit = runTest {
        var rows = listOf(row("g-1", "새벽반", role = "owner"), row("g-2", "점심반"))
        var leaves = 0
        val (h, groups) = make({ mine(rows) }) { r ->
            when (r.rpcName) {
                "team_leave" -> {
                    leaves += 1
                    if (leaves == 1) status("owner_must_transfer") else {
                        rows = listOf(row("g-2", "점심반"))
                        status("ok")
                    }
                }
                "team_status_board" -> board(member(me, "나", "owner"), member("u-2", "민트", "member"), member("u-3", "달토끼", "deputy"))
                "team_transfer_owner" -> status("ok")
                else -> null
            }
        }
        val store = GroupSettingsStore(groups, "g-1")
        store.leave()
        advanceUntilIdle()
        val needs = assertIs<GroupLeaveState.NeedsTransfer>(store.leaveState)
        assertEquals(GroupManageText.ownerMustTransfer, store.notice, "'먼저 그룹장을 넘겨 주세요'")
        assertEquals(listOf("u-3", "u-2"), needs.candidates.map { it.userId }, "나 빼고 · 부그룹장 먼저")
        assertFalse(store.isGone)

        store.transferAndLeave("u-3")
        advanceUntilIdle()
        assertEquals("""{"p_team_id":"g-1","p_user_id":"u-3"}""", h.bodyOf("team_transfer_owner"))
        assertEquals(2, leaves, "넘긴 뒤 다시 나가기")
        assertEquals(GroupLeaveState.Done(disbanded = false), store.leaveState)
        assertTrue(store.isGone, "team_mine 에서 빠짐 → 화면 닫힘")
        assertEquals(GroupManageText.leftNotice("새벽반"), groups.notice, "내가 나간 한 줄이 고른 그룹 사라짐 줄을 덮는다")
        store.noteGone()
        assertEquals(GroupManageText.leftNotice("새벽반"), groups.notice, "닫히며 '나가게 됐어요'로 다시 덮지 않는다")
        assertEquals("g-2", groups.selectedGroupID)
        h.assertGroupClean()
    }

    @Test
    fun soleOwnerLeaveEndsInDisband(): Unit = runTest {
        var rows = listOf(row("g-1", "혼자반", role = "owner", memberCount = 1))
        val (h, groups) = make({ mine(rows) }) { r ->
            if (r.rpcName == "team_leave") {
                rows = emptyList()
                status("ok", ""","disbanded":true,"purge_at":"2026-12-08T03:00:00+00:00"""")
            } else null
        }
        val store = GroupSettingsStore(groups, "g-1")
        assertTrue(store.isSoleOwner, "확인 글을 '나가면 해산돼요'로")
        store.leave()
        advanceUntilIdle()
        assertEquals(GroupLeaveState.Done(disbanded = true), store.leaveState)
        assertEquals(GroupManageText.soleOwnerDisbandedNotice("혼자반"), groups.notice)
        assertTrue(store.isGone)
        assertTrue(groups.isPersonal)
        h.assertGroupClean()
    }

    @Test
    fun disbandPostsGraceNoticeAndCloses(): Unit = runTest {
        var rows = listOf(row("g-1", "새벽반", role = "owner"), row("g-2", "점심반"))
        val (h, groups) = make({ mine(rows) }) { r ->
            if (r.rpcName == "team_disband") {
                rows = listOf(row("g-2", "점심반"))
                status("ok", ""","purge_at":"2026-12-08T03:00:00+00:00"""")
            } else null
        }
        val store = GroupSettingsStore(groups, "g-1")
        store.disband()
        advanceUntilIdle()
        assertEquals("""{"p_team_id":"g-1"}""", h.bodyOf("team_disband"))
        assertEquals("‘새벽반’ 그룹을 해산했어요 · 7일 뒤 지워져요", groups.notice)
        assertTrue(store.isGone)
        h.assertGroupClean()
    }

    // ================================================================ 내 설정 — 낙관 · 되돌림

    @Test
    fun myPrefsAreOptimisticAndRollBackOnFailure(): Unit = runTest {
        val gate = CompletableDeferred<Unit>()
        var reply: Reply = Reply.Gate(gate, status("ok", ""","prefs":{"show_work":false,"notify_muted":false,"chat_muted":false,"celebrate":true}"""))
        var serverShowWork = true // 서버(team_mine)의 내 설정 — 저장이 끝나면 따라온다
        val (h, groups) = make({
            mine(listOf(row("g-1", "새벽반", prefs = """{"show_work":$serverShowWork,"notify_muted":false,"chat_muted":false,"celebrate":true}""")))
        }) { r -> if (r.rpcName == "team_set_my_prefs") reply else null }
        val store = GroupSettingsStore(groups, "g-1")
        assertTrue(store.showWork)
        store.setShowWork(false)
        runCurrent()
        assertFalse(store.showWork, "서버 답 전에 바뀐다(낙관)")
        assertTrue(store.isSaving(GroupPrefField.ShowWork))
        assertNull(store.setShowWork(true), "저장 중인 칸은 다시 못 누른다")
        assertEquals("""{"p_team_id":"g-1","p_patch":{"show_work":false}}""", h.bodyOf("team_set_my_prefs"), "그 키 하나만 · celebrate 없음(A-26)")
        serverShowWork = false
        gate.complete(Unit)
        advanceUntilIdle()
        assertFalse(store.showWork)
        assertNull(store.prefsNotice)

        reply = Reply.serverDown
        store.setNotifyMuted(true)
        assertTrue(store.notifyMuted, "낙관(부르기 전에 이미)")
        advanceUntilIdle()
        assertFalse(store.notifyMuted, "실패 → 되돌림")
        assertEquals(GroupManageText.prefsFailed, store.prefsNotice)
        assertFalse(store.showWork, "다른 칸은 그대로")

        reply = status("not_member")
        val mines = h.teamMines()
        store.setChatMuted(true)
        advanceUntilIdle()
        assertFalse(store.chatMuted, "not_member → 되돌림")
        assertEquals(mines + 1, h.teamMines(), "not_member → team_mine 다시")
        h.assertGroupClean()
    }

    /** 내 설정 덮개는 team_mine 이 따라오면 걷힌다 — 뒤에 다른 기기에서 바꾼 값(실시간 team prefs → team_mine)이 보인다. */
    @Test
    fun myPrefOverrideYieldsToTeamMineAfterCatchUp(): Unit = runTest {
        var showWork = true
        val (h, groups) = make({
            mine(listOf(row("g-1", "새벽반", prefs = """{"show_work":$showWork,"notify_muted":false,"chat_muted":false,"celebrate":true}""")))
        }) { r ->
            if (r.rpcName == "team_set_my_prefs") {
                showWork = false
                status("ok", ""","prefs":{"show_work":false,"notify_muted":false,"chat_muted":false,"celebrate":true}""")
            } else null
        }
        val store = GroupSettingsStore(groups, "g-1")
        store.setShowWork(false)
        advanceUntilIdle()
        assertFalse(store.showWork)
        assertNull(store.prefsOverride.showWork, "team_mine 이 따라와 덮개를 걷었다")

        showWork = true // 다른 기기에서 다시 켬
        groups.handleTeamSignal()
        advanceUntilIdle()
        assertTrue(store.showWork, "덮개가 남아 옛 값(false)을 가리지 않는다")
        h.assertGroupClean()
    }

    // ================================================================ 가입 요청

    private val requestRows = listOf(
        "r-1" to """{"request_id":"r-1","user":{"user_id":"u-9","display_name":"구름","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null},"created_at":"2026-12-01T02:00:00+00:00"}""",
        "r-2" to """{"request_id":"r-2","user":{"user_id":"u-8","display_name":"바다","avatar_url":null,"character":null,"status_message":null,"focus_mode":null,"center":null,"badge":null},"created_at":"2026-12-01T02:30:00+00:00"}""",
        "r-3" to """{"request_id":"r-3","user":null,"created_at":null}""",
    )

    /** 기다리는 요청(서버에서 처리 · 거둠 · 만료된 [closed] 는 빠진다). */
    private fun requestsBody(closed: Set<String> = emptySet()): Reply = Reply.Json(
        """{"status":"ok","items":[""" + requestRows.filter { it.first !in closed }.joinToString(",") { it.second } + "]}",
    )

    private val requestsBody: Reply get() = requestsBody()

    @Test
    fun requestDecisionTexts(): Unit = runTest {
        val decide = mutableMapOf("r-1" to "full", "r-2" to "limit_teams", "r-3" to "not_found")
        val closed = mutableSetOf<String>() // 서버에서 끝난 요청(받음 · 거절 · 다른 부그룹장이 먼저 처리) — 다시 읽으면 빠진다
        val (h, groups) = make({ mine(listOf(row("g-1", "새벽반", role = "deputy", joinPolicy = "approval"))) }) { r ->
            when (r.rpcName) {
                "team_requests" -> requestsBody(closed)
                "team_request_decide" -> {
                    val id = Regex("\"p_request_id\":\"([^\"]+)\"").find(r.bodyText)!!.groupValues[1]
                    decide.getValue(id).also { if (it == "ok" || it == "not_found") closed += id }.let(::status)
                }
                else -> null
            }
        }
        val store = GroupRequestsStore(groups, "g-1")
        store.load()
        advanceUntilIdle()
        assertEquals(GroupLoadState.Loaded, store.loadState)
        assertEquals(listOf("r-1", "r-2", "r-3"), store.items.map { it.requestId })
        assertEquals(GroupManageText.unknownPerson, GroupRequestsStore.personName(store.items[2]), "사람 줄이 null 이어도 요청 줄은 남는다")

        store.accept("r-1")
        advanceUntilIdle()
        assertEquals("인원이 꽉 차서 받을 수 없어요", store.rowNotices["r-1"])
        store.accept("r-2")
        advanceUntilIdle()
        assertEquals("그 사람은 이미 그룹이 5개예요", store.rowNotices["r-2"])
        assertEquals(listOf("r-1", "r-2", "r-3"), store.items.map { it.requestId }, "full · limit_teams 는 줄을 남긴다")
        assertEquals("""{"p_request_id":"r-2","p_approve":true}""", h.bodyOf("team_request_decide"))

        store.reject("r-3")
        advanceUntilIdle()
        assertEquals(listOf("r-1", "r-2"), store.items.map { it.requestId })
        assertEquals(GroupManageText.requestGone, store.notice)

        decide["r-1"] = "ok"
        val mines = h.teamMines()
        store.reject("r-1")
        advanceUntilIdle()
        assertEquals("""{"p_request_id":"r-1","p_approve":false}""", h.bodyOf("team_request_decide"))
        assertEquals("‘구름’님의 요청을 거절했어요", store.notice)
        assertEquals(listOf("r-2"), store.items.map { it.requestId })
        assertNull(store.rowNotices["r-1"])
        assertEquals(mines + 1, h.teamMines(), "처리 뒤 team_mine(pending_requests)")

        decide["r-2"] = "forbidden"
        store.accept("r-2")
        advanceUntilIdle()
        assertEquals(GroupManageText.forbidden, store.notice)
        assertEquals(mines + 2, h.teamMines(), "forbidden → team_mine 다시")

        decide["r-2"] = "invalid" // 요청한 사람이 정지 중(초안 G04 — 요청은 대기로 남는다)
        store.accept("r-2")
        advanceUntilIdle()
        assertEquals("지금은 이 사람을 받을 수 없어요", store.rowNotices["r-2"])
        assertEquals(listOf("r-2"), store.items.map { it.requestId }, "줄은 남긴다")
        h.assertGroupClean()
    }

    @Test
    fun requestsForbiddenRereadsTeamMine(): Unit = runTest {
        var forbidden = true
        val (h, groups) = make({ mine(listOf(row("g-1", "새벽반", role = "owner"))) }) { r ->
            if (r.rpcName == "team_requests") (if (forbidden) status("forbidden") else requestsBody) else null
        }
        val store = GroupRequestsStore(groups, "g-1")
        assertFalse(store.forbidden)
        val mines = h.teamMines()
        store.load()
        advanceUntilIdle()
        assertEquals(GroupLoadState.Failed, store.loadState)
        assertEquals(GroupManageText.requestsForbidden, store.notice)
        assertEquals(mines + 1, h.teamMines())
        // 〔WP-18〕 역할을 잃음 깃발 — 가입 요청 화면 목적지가 이 값을 보고 그 그룹 상세로 돌아간다(가입 요청 푸시를 눌러 왔어도).
        assertTrue(store.forbidden)
        // 다음 읽기가 ok 면 내린다(역할을 되찾음).
        forbidden = false
        store.load()
        advanceUntilIdle()
        assertFalse(store.forbidden)
        h.assertGroupClean()
    }

    // ================================================================ 그룹원

    @Test
    fun membersRosterBadgesAndDeputyKicksMembersOnly(): Unit = runTest {
        var kicked = false
        val (h, groups) = make({ mine(listOf(row("g-1", "새벽반", role = "deputy"))) }) { r ->
            when (r.rpcName) {
                "team_status_board" -> if (kicked) board(member("u-1", "왕", "owner"), member(me, "나", "deputy"))
                else board(member("u-2", "민트", "member"), member(me, "나", "deputy"), member("u-1", "왕", "owner"))
                "team_kick" -> {
                    kicked = true
                    status("ok")
                }
                else -> null
            }
        }
        val store = GroupMembersStore(groups, "g-1")
        store.load()
        advanceUntilIdle()
        assertEquals(listOf("u-1", me, "u-2"), store.members.map { it.userId }, "그룹장 → 부그룹장 → 그룹원")
        val owner = store.members[0]
        val mint = store.members[2]
        assertEquals(emptyList(), store.actionsFor(owner), "부그룹장은 그룹장을 못 건드린다")
        assertEquals(emptyList(), store.actionsFor(store.members[1]), "나")
        assertEquals(listOf(GroupMemberAction.Kick), store.actionsFor(mint))
        assertNull(store.perform(GroupMemberAction.TransferOwner, mint), "표 밖은 부르지 않는다")
        assertNull(store.perform(GroupMemberAction.Kick, owner))
        assertEquals(0, h.count("team_transfer_owner") + h.count("team_kick"))

        val mines = h.teamMines()
        store.perform(GroupMemberAction.Kick, mint)
        advanceUntilIdle()
        assertEquals("""{"p_team_id":"g-1","p_user_id":"u-2"}""", h.bodyOf("team_kick"))
        assertEquals("‘민트’님을 내보냈어요", store.notice)
        assertEquals(listOf("u-1", me), store.members.map { it.userId })
        assertEquals(mines + 1, h.teamMines())
        h.assertGroupClean()
    }

    @Test
    fun ownerSetsRoleAndHandlesNotMember(): Unit = runTest {
        var roleReply = "ok"
        val (h, groups) = make({ mine(listOf(row("g-1", "새벽반", role = "owner"))) }) { r ->
            when (r.rpcName) {
                "team_status_board" -> board(member(me, "나", "owner"), member("u-2", "민트", "member"), member("u-3", "달토끼", "deputy"))
                "team_set_role" -> status(roleReply)
                else -> null
            }
        }
        val store = GroupMembersStore(groups, "g-1")
        store.load()
        advanceUntilIdle()
        val mint = store.members.first { it.userId == "u-2" }
        val moon = store.members.first { it.userId == "u-3" }
        assertEquals(listOf(GroupMemberAction.MakeDeputy, GroupMemberAction.TransferOwner, GroupMemberAction.Kick), store.actionsFor(mint))
        store.perform(GroupMemberAction.MakeDeputy, mint)
        advanceUntilIdle()
        assertEquals("""{"p_team_id":"g-1","p_user_id":"u-2","p_role":"deputy"}""", h.bodyOf("team_set_role"))
        assertEquals("‘민트’님을 부그룹장으로 지정했어요", store.notice)
        roleReply = "not_member"
        store.perform(GroupMemberAction.RemoveDeputy, moon)
        advanceUntilIdle()
        assertEquals("""{"p_team_id":"g-1","p_user_id":"u-3","p_role":"member"}""", h.bodyOf("team_set_role"))
        assertEquals(GroupManageText.memberGone, store.notice)
        h.assertGroupClean()
    }

    /** 내보내기 전에 떠난 명단 읽기가 늦게 와도 내보낸 사람을 되살리지 않는다(바꾼 뒤 다시 읽기가 앞 읽기를 멈춘다). */
    @Test
    fun staleRosterReadDoesNotResurrectKickedMember(): Unit = runTest {
        var boards = 0
        val staleGate = CompletableDeferred<Unit>()
        val (h, groups) = make({ mine(listOf(row("g-1", "새벽반", role = "owner"))) }) { r ->
            when (r.rpcName) {
                "team_status_board" -> {
                    boards += 1
                    val withMint = board(member(me, "나", "owner"), member("u-2", "민트", "member"))
                    when (boards) {
                        1 -> withMint
                        2 -> Reply.Gate(staleGate, withMint) // 내보내기 전에 떠난 읽기
                        else -> board(member(me, "나", "owner"))
                    }
                }
                "team_kick" -> status("ok")
                else -> null
            }
        }
        val store = GroupMembersStore(groups, "g-1")
        store.load()
        advanceUntilIdle()
        val mint = store.members.first { it.userId == "u-2" }
        store.load() // 인원이 바뀌어 화면이 다시 읽는 중(붙잡힘)
        runCurrent()
        store.perform(GroupMemberAction.Kick, mint)
        runCurrent()
        assertEquals(listOf(me), store.members.map { it.userId })
        staleGate.complete(Unit)
        advanceUntilIdle()
        assertEquals(listOf(me), store.members.map { it.userId }, "늦게 온 옛 명단이 덮지 않는다")
        h.assertGroupClean()
    }

    // ================================================================ team 신호 → 화면 닫힘

    @Test
    fun teamSignalClosesScreensWithOneLine(): Unit = runTest {
        var rows = listOf(row("g-1", "새벽반"), row("g-2", "점심반"))
        val (h, groups) = make({ mine(rows) })
        assertEquals("g-1", groups.selectedGroupID)
        val lunch = GroupSettingsStore(groups, "g-2")
        val lunchMembers = GroupMembersStore(groups, "g-2")
        assertFalse(lunch.isGone)

        // 고르지 않은 그룹에서 내보내짐 → 그 그룹 화면 닫힘 + '나가게 됐어요'.
        rows = listOf(row("g-1", "새벽반"))
        groups.handleTeamSignal()
        advanceUntilIdle()
        assertTrue(lunch.isGone)
        assertTrue(lunchMembers.isGone)
        assertNull(groups.notice, "고른 그룹이 아니면 GroupsStore 는 말하지 않는다")
        lunch.noteGone()
        lunchMembers.noteGone()
        assertEquals("‘점심반’ 그룹에서 나가게 됐어요", groups.notice, "두 화면이 닫혀도 한 줄")

        // 고른 그룹 해산 → GroupsStore 의 자세한 줄을 덮지 않는다.
        groups.dismissNotice()
        val dawn = GroupSettingsStore(groups, "g-1")
        rows = emptyList()
        groups.handleTeamSignal()
        advanceUntilIdle()
        assertTrue(dawn.isGone)
        val detailed = groups.notice
        assertEquals("‘새벽반’ 그룹에서 나가게 됐어요 · 개인으로 돌아왔어요", detailed)
        dawn.noteGone()
        assertEquals(detailed, groups.notice)
        h.assertGroupClean()
    }

    // ================================================================ legacy — 숨김 · 호출 0

    @Test
    fun legacyMakesZeroGroupCalls(): Unit = runTest {
        val (h, groups) = make({ Reply.Json("""{"status":"ok","mode":"legacy","teams":[${row("team-1", "옛팀", role = "owner")}],"requests_out":[]}""") }, mode = TestServerMode.legacy)
        assertFalse(groups.isOpen)
        val settings = GroupSettingsStore(groups, "team-1")
        val requests = GroupRequestsStore(groups, "team-1")
        val members = GroupMembersStore(groups, "team-1")
        assertTrue(settings.isGone, "문이 닫혀 있으면 화면을 닫는다")
        assertNull(requests.load())
        assertNull(members.load())
        assertNull(settings.setShowWork(false))
        settings.leave()
        settings.disband()
        settings.setPublic(false)
        settings.rotateCode(null, null)
        advanceUntilIdle()
        assertEquals(emptyList(), h.groupCalls(), "legacy 에서 새 그룹 RPC 0")
        settings.noteGone()
        assertNull(groups.notice, "문이 닫힌 것은 나가게 된 것이 아니다")
        h.assertClean()
    }

    @Test
    fun inviteTextsUseServerLinkAsIs() {
        val now = com.yehsung.aingcheck.core.wire.SwiftDate(1_800_000_000.0)
        assertEquals("만료 없음", GroupManageText.expiryLine(null, now))
        assertEquals("오늘 만료돼요", GroupManageText.expiryLine(iso(1_800_000_000 + 3_600), now))
        assertEquals("7일 뒤 만료", GroupManageText.expiryLine(iso(1_800_000_000 + 6 * 86_400 + 60), now))
        assertEquals("만료된 코드예요", GroupManageText.expiryLine(iso(1_800_000_000 - 60), now))
        assertEquals("10번 중 3번 썼어요", GroupManageText.usesLine(10, 3))
        assertEquals("횟수 제한 없음 · 0번 썼어요", GroupManageText.usesLine(null, null))
        val link = "https://aing-check.vercel.app/g/ABCD2345"
        assertEquals("아잉체크 ‘새벽반’ 그룹에 초대해요\n$link\n초대 코드 ABCD2345", GroupManageText.shareText("새벽반", link, "ABCD2345"))
        assertEquals("아잉체크 ‘새벽반’ 그룹에 초대해요\n초대 코드 ABCD2345", GroupManageText.shareText("새벽반", null, "ABCD2345"), "링크를 짓지 않는다(◇38)")
    }

    private fun iso(seconds: Long): String = com.yehsung.aingcheck.core.wire.SwiftISO8601.format(com.yehsung.aingcheck.core.wire.SwiftDate(seconds.toDouble()))
}
