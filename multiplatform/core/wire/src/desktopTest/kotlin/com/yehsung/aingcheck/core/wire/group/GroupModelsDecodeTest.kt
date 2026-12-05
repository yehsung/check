// 계약: server-contract.md §3-2 · §13-2 ◇38·◇39 · §13-6 B (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §3-3 · §8
// 계약: server-contract.md §13-7 (team_preview team.id · team.is_member · team_rotate_code invite — 11-26 서버 안정화 더함, G04b) — WP-22 시험
//   픽스처: 계약 §3-2 `team_mine` 한 줄 예 · checkcore 초안 ContractDecodeTests.swift(teamMineRow · chat 의 글자 커서 · requestBodies) — 전부 합성 JSON.
package com.yehsung.aingcheck.core.wire.group

import com.yehsung.aingcheck.core.wire.models.GroupCreateResponse
import com.yehsung.aingcheck.core.wire.models.GroupDisbandResponse
import com.yehsung.aingcheck.core.wire.models.GroupInvite
import com.yehsung.aingcheck.core.wire.models.GroupJoinRequestList
import com.yehsung.aingcheck.core.wire.models.GroupJoinResponse
import com.yehsung.aingcheck.core.wire.models.GroupLeaveResponse
import com.yehsung.aingcheck.core.wire.models.GroupList
import com.yehsung.aingcheck.core.wire.models.GroupPatch
import com.yehsung.aingcheck.core.wire.models.GroupPrefs
import com.yehsung.aingcheck.core.wire.models.GroupPrefsResponse
import com.yehsung.aingcheck.core.wire.models.GroupPreviewResponse
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.GroupRotateCodeResponse
import com.yehsung.aingcheck.core.wire.models.GroupUpdateResponse
import com.yehsung.aingcheck.core.wire.models.PersonCard
import com.yehsung.aingcheck.core.wire.models.PublicGroupPage
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.RPCStatusWords
import com.yehsung.aingcheck.core.wire.models.ServerInstant
import com.yehsung.aingcheck.core.wire.models.ServerMode
import com.yehsung.aingcheck.core.wire.models.TeamCodeRequest
import com.yehsung.aingcheck.core.wire.models.TeamCreateRequest
import com.yehsung.aingcheck.core.wire.models.TeamIDRequest
import com.yehsung.aingcheck.core.wire.models.TeamMegaphoneHideRequest
import com.yehsung.aingcheck.core.wire.models.TeamMemberRequest
import com.yehsung.aingcheck.core.wire.models.TeamPatchRequest
import com.yehsung.aingcheck.core.wire.models.TeamPublicListRequest
import com.yehsung.aingcheck.core.wire.models.TeamRequestDecideRequest
import com.yehsung.aingcheck.core.wire.models.TeamRotateCodeRequest
import com.yehsung.aingcheck.core.wire.models.TeamSetRoleRequest
import kotlinx.serialization.json.JsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class GroupModelsDecodeTest {
    /** checkcore 초안 `teamMineRow` 와 같은 글자(계약 §3-2 예 + 모르는 역할 줄). */
    private val teamMine = """
        {"status":"ok","mode":"group","teams":[{"team_id":"t1","name":"소마","role":"member","visibility":"private","join_policy":"approval",
         "admin_managed":true,"member_count":79,"member_cap":200,"weekly_goal_hours":60,"joined_at":"2026-12-01T00:00:00.123456+00:00",
         "prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},
         "invite":null,"pending_requests":0,"chat_unread":4},
         {"team_id":"t2","role":"vice_captain","invite":{"code":"ABCD","expires_at":null,"max_uses":null,"uses":0,"link":"https://example.invalid/g/ABCD"}}]}
    """.trimIndent()

    // 〔판 13 · F25〕 없으면: 서버가 그룹원에게 켜 주는 name_hidden 을 버려 그룹장이 왜 바깥에서 이름이 안 보이는지 모른다.
    @Test
    fun nameHiddenReadsTrueFalseMissingAndWrongShape() {
        fun row(extra: String) = decodeWire(GroupList.serializer(), """{"status":"ok","mode":"group","teams":[{"team_id":"t1","name":"우리"$extra}]}""").groups.single()
        assertEquals(true, row(""","name_hidden":true""").nameHidden)
        assertEquals("우리", row(""","name_hidden":true""").name, "그룹원에게는 이름이 그대로 온다")
        assertEquals(false, row(""","name_hidden":false""").nameHidden)
        assertNull(row("").nameHidden)
        assertNull(row(""","name_hidden":"yes"""").nameHidden)
    }

    // 〔판 13 · 소마 인계 A4 · CONTRACT §8-6〕 없으면: 소마 깃발을 끈 뒤 소마를 가를 칸이 없다(설정 '소속 센터' 줄이 사라진다).
    @Test
    fun isSomaReadsTrueFalseMissingAndWrongShape() {
        fun row(extra: String) = decodeWire(GroupList.serializer(), """{"status":"ok","mode":"group","teams":[{"team_id":"t1"$extra}]}""").groups.single().isSoma
        assertEquals(true, row(""","is_soma":true"""))
        assertEquals(false, row(""","is_soma":false"""))
        assertNull(row(""))
        assertNull(row(""","is_soma":"yes""""))
        assertNull(row(""","is_soma":null"""))
    }

    // 없으면: 계약 예 그대로의 team_mine 이 디코드되지 않거나 칸이 엇갈려(avatar_url↔avatarURL 같은 이름 함정) 그룹 목록이 빈다.
    @Test
    fun teamMineContractExample() {
        val list = decodeWire(GroupList.serializer(), teamMine)
        assertEquals("ok", list.status)
        assertEquals(ServerMode.group, list.resolvedMode)
        assertEquals(2, list.groups.size)
        val soma = list.groups[0]
        assertEquals("t1", soma.teamId)
        assertEquals("member", soma.role)
        assertEquals("private", soma.visibility)
        assertEquals("approval", soma.joinPolicy)
        assertEquals(true, soma.adminManaged)
        assertEquals(79L, soma.memberCount)
        assertEquals(200L, soma.memberCap)
        assertEquals(60L, soma.weeklyGoalHours)
        assertEquals(GroupPrefs(showWork = true, notifyMuted = false, chatMuted = false, celebrate = true), soma.prefs)
        assertNull(soma.invite)
        assertEquals(0L, soma.pendingRequests)
        assertEquals(4L, soma.chatUnread)
        assertNotNull(ServerInstant.parse(soma.joinedAt), "마이크로초 timestamptz 도 읽는다")
        val second = list.groups[1]
        assertEquals("vice_captain", second.role, "모르는 역할도 원문을 들고 있다")
        assertEquals(GroupRole.member, second.resolvedRole)
        assertTrue(!GroupRole.canEditGoal(second.role))
        val invite = assertNotNull(second.invite)
        assertEquals("ABCD", invite.code)
        assertTrue(invite.link?.endsWith("/g/ABCD") == true)
        assertEquals(0L, invite.uses)
    }

    // 없으면: 줄 하나가 깨졌을 때(team_id 없음 · 칸 형 틀림) 목록 전체가 실패해 내 그룹이 다 사라진다. 모르는 키 · 모르는 모드도 견딘다.
    @Test
    fun teamMineIsLossyPerRowAndPerField() {
        val list = decodeWire(
            GroupList.serializer(),
            """{"status":"ok","mode":"hybrid","teams":[{"name":"id 없음"},{"team_id":"t1","member_count":"많음","prefs":{"show_work":"yes","celebrate":false},"new_key":1},7]}""",
        )
        assertEquals(ServerMode.legacy, list.resolvedMode)
        assertEquals("hybrid", list.mode)
        assertEquals(listOf("t1"), list.groups.map { it.teamId })
        assertNull(list.groups[0].memberCount)
        assertEquals(GroupPrefs(celebrate = false), list.groups[0].prefs)
        assertEquals(emptyList(), decodeWire(GroupList.serializer(), """{"status":"ok"}""").groups)
        assertEquals(emptyList(), decodeWire(GroupList.serializer(), """{"status":"ok","teams":null}""").groups)
    }

    // 없으면: legacy 동안의 team_mine(§13-6 B — 옛 팀 한 줄, invite 는 그룹원 모두에게)이 새 판에서 읽히지 않는다.
    @Test
    fun legacyTeamMineShape() {
        val list = decodeWire(
            GroupList.serializer(),
            """{"status":"ok","mode":"legacy","teams":[{"team_id":"t9","name":"옛 팀","role":"owner","visibility":"public","join_policy":"open",
              "admin_managed":false,"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-09-01T00:00:00+00:00",
              "prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},
              "invite":{"code":"K7Q2XY","link":"https://aing-check.vercel.app/g/K7Q2XY","expires_at":null,"max_uses":null,"uses":0},
              "pending_requests":0,"chat_unread":0}]}""",
        )
        val row = list.groups.single()
        assertEquals(ServerMode.legacy, list.resolvedMode)
        assertEquals(GroupRole.owner, row.resolvedRole)
        assertEquals("https://aing-check.vercel.app/g/K7Q2XY", row.invite?.link)
        assertNull(row.invite?.expiresAt)
        assertNull(row.invite?.maxUses)
    }

    // 없으면: §13-7(11-26 고정 뒤 더함)의 team_mine 칸 — 내가 낸 대기 요청(requests_out) · 그룹원 초대 허용(invite_by_members) — 이
    // 버려져, 앱을 다시 켜면 '승인 기다리는 중'·[요청 거두기]가 사라지고 설정 스위치의 지금 값을 모른다. 깨진 요청 줄만 버린다.
    @Test
    fun teamMineRequestsOutAndInviteByMembers() {
        val list = decodeWire(
            GroupList.serializer(),
            """{"status":"ok","mode":"group","teams":[{"team_id":"t1","role":"member","invite_by_members":true},{"team_id":"t2","invite_by_members":"yes"}],
              "requests_out":[{"request_id":"q1","team_id":"t9","name":"기다리는 그룹","created_at":"2026-12-01T00:00:00.5+00:00"},
                {"request_id":"q2"},{"team_id":"t8"},{"request_id":"q3","team_id":"t7","name":null}]}""",
        )
        assertEquals(true, list.groups[0].inviteByMembers)
        assertNull(list.groups[1].inviteByMembers, "형이 틀린 칸은 그 칸만 null")
        assertEquals(listOf("q1" to "t9", "q3" to "t7"), list.outgoingRequests.map { it.requestId to it.teamId })
        assertEquals("기다리는 그룹", list.outgoingRequests[0].name)
        assertNotNull(ServerInstant.parse(list.outgoingRequests[0].createdAt))
        assertNull(list.outgoingRequests[1].name)
        val legacy = decodeWire(GroupList.serializer(), """{"status":"ok","mode":"legacy","teams":[],"requests_out":[]}""")
        assertEquals(emptyList(), legacy.outgoingRequests)
        assertEquals(emptyList(), decodeWire(GroupList.serializer(), """{"status":"ok"}""").outgoingRequests, "옛 서버(칸 없음) = 빈 목록")
        assertNull(decodeWire(GroupList.serializer(), """{"status":"ok","requests_out":{}}""").requestsOut, "배열이 아니면 칸만 null")
    }

    // 없으면: 미리보기가 team_id 를 기대해 실패하거나, 가린 이름(name null + name_hidden)·not_enabled(빈 team)가 깨진다.
    @Test
    fun teamPreviewShapes() {
        val ok = decodeWire(
            GroupPreviewResponse.serializer(),
            """{"status":"ok","team":{"name":"우리","name_hidden":false,"member_count":12,"weekly_goal_hours":40,"join_policy":"open","visibility":"public"}}""",
        )
        assertEquals("우리", ok.team?.name)
        assertEquals(12L, ok.team?.memberCount)
        assertEquals(false, ok.team?.nameHidden)
        val hidden = decodeWire(GroupPreviewResponse.serializer(), """{"status":"ok","team":{"name":null,"name_hidden":true,"member_count":3}}""")
        assertNull(hidden.team?.name)
        assertEquals(true, hidden.team?.nameHidden)
        val off = decodeWire(GroupPreviewResponse.serializer(), """{"status":"not_enabled"}""")
        assertEquals(RPCStatus.notEnabled, RPCStatus.recognized(off.status, RPCStatusWords.teamPreview))
        assertNull(off.team)
    }

    // 〔WP-22〕 없으면: 로그인한 사람의 미리보기에 오는 team.id · team.is_member 를 버려 '이미 든 그룹이에요 [열기]'를 못 그리거나, anon 답(두 칸 없음)이
    // 깨진다. 칸이 깨지면 그 칸만 null(미리보기는 그대로). id 글자는 받은 그대로 둔다(소문자 맞춤은 화면 규칙 몫).
    @Test
    fun teamPreviewSignedInIdAndIsMember() {
        val member = decodeWire(
            GroupPreviewResponse.serializer(),
            """{"status":"ok","team":{"id":"6F1C2D3E-0000-4000-8000-00000000AB12","is_member":true,"name":"우리","name_hidden":false,"member_count":12,""" +
                """"weekly_goal_hours":40,"join_policy":"approval","visibility":"private"}}""",
        )
        assertEquals("6F1C2D3E-0000-4000-8000-00000000AB12", member.team?.id)
        assertEquals(true, member.team?.isMember)
        assertEquals("우리", member.team?.name)
        val outsider = decodeWire(GroupPreviewResponse.serializer(), """{"status":"ok","team":{"id":"t-9","is_member":false,"name":"밖"}}""")
        assertEquals("t-9", outsider.team?.id)
        assertEquals(false, outsider.team?.isMember)
        val anon = decodeWire(GroupPreviewResponse.serializer(), """{"status":"ok","team":{"name":"랜딩","member_count":3}}""")
        assertNull(anon.team?.id, "anon 에는 id 가 없다")
        assertNull(anon.team?.isMember, "anon 에는 is_member 가 없다")
        val broken = decodeWire(GroupPreviewResponse.serializer(), """{"status":"ok","team":{"id":42,"is_member":"yes","name":"깨짐"}}""")
        assertNull(broken.team?.id, "깨진 칸은 그 칸만 null")
        assertNull(broken.team?.isMember)
        assertEquals("깨짐", broken.team?.name)
    }

    // 〔WP-22〕 없으면: 코드 바꾸기 답의 invite(team_mine.invite 와 같은 모양)를 버려 새 링크를 받으려고 team_mine 을 또 읽거나, 옛 서버 답(invite 없음)이 깨진다.
    @Test
    fun rotateCodeAnswerCarriesInvite() {
        val link = "https://aing-check.vercel.app/g/NEWC0DE2"
        val withInvite = decodeWire(
            GroupRotateCodeResponse.serializer(),
            """{"status":"ok","invite_code":"NEWC0DE2","invite":{"code":"NEWC0DE2","link":"$link","expires_at":"2026-12-08T00:00:00Z","max_uses":10,"uses":0}}""",
        )
        assertEquals(
            GroupRotateCodeResponse("ok", "NEWC0DE2", GroupInvite(code = "NEWC0DE2", expiresAt = "2026-12-08T00:00:00Z", maxUses = 10, uses = 0, link = link)),
            withInvite,
        )
        val unlimited = decodeWire(
            GroupRotateCodeResponse.serializer(),
            """{"status":"ok","invite_code":"Q2","invite":{"code":"Q2","link":null,"expires_at":null,"max_uses":null,"uses":0}}""",
        )
        assertEquals(GroupInvite(code = "Q2", uses = 0), unlimited.invite, "만료 · 횟수 없음 = null")
        assertNull(decodeWire(GroupRotateCodeResponse.serializer(), """{"status":"ok","invite_code":"OLD1"}""").invite, "옛 서버 답 = invite 없음")
        assertNull(decodeWire(GroupRotateCodeResponse.serializer(), """{"status":"ok","invite_code":"X","invite":"bad"}""").invite, "깨진 invite 는 그 칸만 null")
        assertEquals(GroupRotateCodeResponse("forbidden"), decodeWire(GroupRotateCodeResponse.serializer(), """{"status":"forbidden"}"""))
    }

    // 없으면: 다음 쪽 커서가 글자인 서버(text 로 적힘)나 수인 서버 한쪽에서 '더 보기'가 끊긴다.
    @Test
    fun publicListCursorTextOrNumber() {
        val text = decodeWire(PublicGroupPage.serializer(), """{"status":"ok","items":[],"next":"opaque-abc"}""")
        assertEquals(JsonPrimitive("opaque-abc"), text.next)
        val number = decodeWire(
            PublicGroupPage.serializer(),
            """{"status":"ok","items":[{"team_id":"t1","name":"공개","member_count":5,"join_policy":"approval","weekly_goal_hours":30,"created_at":"2026-12-02T00:00:00Z"},{"name":"id 없음"}],"next":12}""",
        )
        assertEquals(JsonPrimitive(12), number.next)
        assertEquals(listOf("t1"), number.items?.map { it.id })
        assertEquals("approval", number.items?.single()?.joinPolicy)
        assertNull(decodeWire(PublicGroupPage.serializer(), """{"status":"ok","items":[],"next":null}""").next)
        assertNull(decodeWire(PublicGroupPage.serializer(), """{"status":"ok","next":false}""").next)
    }

    // 없으면: 서버 초안 G04 가 실제로 주는 칸(공개 줄 name_hidden · is_member · requested, 만들기 link — ◇38)을 버려, 가린 이름이 '이름 없음'으로 ·
    // 이미 낸 요청이 [가입 요청]으로 · 만든 직후 공유 글이 링크 없이 나간다. 칸이 없거나 깨지면 그 칸만 null(옛 모양 그대로 읽힘).
    @Test
    fun serverDraftExtraFieldsDecode() {
        val page = decodeWire(
            PublicGroupPage.serializer(),
            """{"status":"ok","items":[{"team_id":"t1","name":null,"name_hidden":true,"member_count":3,"member_cap":50,"join_policy":"approval",""" +
                """"weekly_goal_hours":40,"created_at":"2026-12-02T00:00:00+00:00","admin_managed":false,"is_member":false,"requested":true},""" +
                """{"team_id":"t2","name":"둘","is_member":"yes"}],"next":"1764633600000000:t2"}""",
        )
        val (hidden, plain) = assertNotNull(page.items)
        assertNull(hidden.name)
        assertEquals(true, hidden.nameHidden)
        assertEquals(false, hidden.isMember)
        assertEquals(true, hidden.requested)
        assertNull(plain.nameHidden)
        assertNull(plain.isMember, "깨진 칸은 그 칸만 null")
        assertNull(plain.requested)
        val link = "https://aing-check.vercel.app/g/K7Q2XY9A"
        assertEquals(
            GroupCreateResponse("ok", "t1", "K7Q2XY9A", link),
            decodeWire(GroupCreateResponse.serializer(), """{"status":"ok","team_id":"t1","invite_code":"K7Q2XY9A","link":"$link","replayed":true}"""),
        )
    }

    // 없으면: 쓰기 응답 하나(만들기 · 들어가기 · 나가기 …)의 칸 이름이 어긋나 성공이 실패로 그려진다. requested 에도 team_id(§13-7) ·
    // 혼자 남은 그룹장의 나가기 = {ok, disbanded, purge_at}(§13-7).
    @Test
    fun writeResponses() {
        assertEquals(GroupCreateResponse("ok", "t1", "K7Q2XY"), decodeWire(GroupCreateResponse.serializer(), """{"status":"ok","team_id":"t1","invite_code":"K7Q2XY"}"""))
        assertEquals(GroupJoinResponse("requested", "t1"), decodeWire(GroupJoinResponse.serializer(), """{"status":"requested","team_id":"t1"}"""))
        assertEquals(GroupLeaveResponse("ok", true, "2027-01-01T00:00:00Z"), decodeWire(GroupLeaveResponse.serializer(), """{"status":"ok","disbanded":true,"purge_at":"2027-01-01T00:00:00Z"}"""))
        assertEquals(GroupLeaveResponse("owner_must_transfer"), decodeWire(GroupLeaveResponse.serializer(), """{"status":"owner_must_transfer"}"""))
        assertEquals(GroupDisbandResponse("ok", "2027-01-01T00:00:00Z"), decodeWire(GroupDisbandResponse.serializer(), """{"status":"ok","purge_at":"2027-01-01T00:00:00Z"}"""))
        val updated = decodeWire(GroupUpdateResponse.serializer(), """{"status":"ok","team":{"team_id":"t1","name":"새 이름","weekly_goal_hours":50}}""")
        assertEquals(50L, updated.team?.weeklyGoalHours)
        assertNull(decodeWire(GroupUpdateResponse.serializer(), """{"status":"ok","team":{"name":"id 없음"}}""").team, "깨진 team 은 그 칸만 null")
        assertEquals(GroupRotateCodeResponse("ok", "NEW123"), decodeWire(GroupRotateCodeResponse.serializer(), """{"status":"ok","invite_code":"NEW123"}"""))
        assertEquals(GroupPrefsResponse("ok", GroupPrefs(chatMuted = true)), decodeWire(GroupPrefsResponse.serializer(), """{"status":"ok","prefs":{"chat_muted":true}}"""))
    }

    // 없으면: 모르는 status(새 판 서버의 새 낱말)가 '승인 대기' 같은 아는 갈래로 그려진다 — 아는 낱말 밖은 일반 실패.
    @Test
    fun unknownJoinStatusFoldsToGenericFailure() {
        val r = decodeWire(GroupJoinResponse.serializer(), """{"status":"waitlisted","team_id":"t1"}""")
        assertEquals("waitlisted", r.status)
        assertNull(RPCStatus.recognized(r.status, RPCStatusWords.teamJoin))
        assertNull(RPCStatus.recognized(decodeWire(GroupJoinResponse.serializer(), """{"status":3}""").status, RPCStatusWords.teamJoin))
    }

    // 없으면: 그룹 밖 사람(별명·캐릭터만)이나 사람 칸 null 인 요청 줄이 사라져 승인할 수 없다.
    @Test
    fun joinRequestsKeepRowsWithPartialOrNullPerson() {
        val list = decodeWire(
            GroupJoinRequestList.serializer(),
            """{"status":"ok","items":[
              {"request_id":"r1","user":{"user_id":"u1","display_name":"가","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null},"created_at":"2026-12-01T00:00:00Z"},
              {"request_id":"r2","user":null},
              {"request_id":"r3","user":{"display_name":"id 없음"}},
              {"user":{"user_id":"u4"}}]}""",
        )
        assertEquals(listOf("r1", "r2", "r3"), list.items?.map { it.id })
        assertEquals(PersonCard(userId = "u1", displayName = "가", character = "fox"), list.items?.get(0)?.user)
        assertNull(list.items?.get(1)?.user)
        assertNull(list.items?.get(2)?.user)
    }

    // 없으면: 요청 본문 바이트가 Swift 초안(골든 씨앗 — 정렬 키)과 갈린다. 패치는 값 있는 칸만, null 은 키째 빠진다(서버 기본값).
    @Test
    fun requestBodiesMatchSwiftDraftGoldens() {
        assertEquals("""{"p_patch":{"weekly_goal_hours":40},"p_team_id":"t"}""",
            sortedBody(TeamPatchRequest.serializer(GroupPatch.serializer()), TeamPatchRequest("t", GroupPatch(weeklyGoalHours = 40))))
        assertEquals("""{"p_patch":{"show_work":false},"p_team_id":"t"}""",
            sortedBody(TeamPatchRequest.serializer(GroupPrefs.serializer()), TeamPatchRequest("t", GroupPrefs(showWork = false))))
        assertEquals("""{"p_name":"우리","p_request_id":"r"}""", sortedBody(TeamCreateRequest.serializer(), TeamCreateRequest("우리", pRequestId = "r")))
        assertEquals("""{"p_role":"deputy","p_team_id":"t","p_user_id":"u"}""",
            sortedBody(TeamSetRoleRequest.serializer(), TeamSetRoleRequest("t", "u", GroupRole.deputy)))
    }

    @Test
    fun requestBodiesKeySets() {
        assertEquals("""{"p_join_policy":"approval","p_name":"우리","p_request_id":"r","p_visibility":"private","p_weekly_goal_hours":40}""",
            sortedBody(TeamCreateRequest.serializer(), TeamCreateRequest("우리", 40, "private", "approval", "r")))
        assertEquals("""{"invite_by_members":true,"join_policy":"approval","name":"새 이름","visibility":"private"}""",
            sortedBody(GroupPatch.serializer(), GroupPatch(name = "새 이름", visibility = "private", joinPolicy = "approval", inviteByMembers = true)))
        assertEquals("{}", sortedBody(GroupPatch.serializer(), GroupPatch()))
        assertEquals("{}", sortedBody(GroupPrefs.serializer(), GroupPrefs()))
        assertEquals("{}", sortedBody(TeamPublicListRequest.serializer(), TeamPublicListRequest()))
        assertEquals("""{"p_after":"opaque","p_limit":20,"p_query":"소마"}""",
            sortedBody(TeamPublicListRequest.serializer(), TeamPublicListRequest("소마", 20, JsonPrimitive("opaque"))))
        assertEquals("""{"p_after":12}""", sortedBody(TeamPublicListRequest.serializer(), TeamPublicListRequest(pAfter = JsonPrimitive(12))))
        assertEquals("""{"p_team_id":"t"}""", sortedBody(TeamRotateCodeRequest.serializer(), TeamRotateCodeRequest("t")))
        assertEquals("""{"p_expires_at":"2026-12-01T00:00:00Z","p_max_uses":5,"p_team_id":"t"}""",
            sortedBody(TeamRotateCodeRequest.serializer(), TeamRotateCodeRequest("t", "2026-12-01T00:00:00Z", 5)))
        assertEquals("""{"p_team_id":"t"}""", sortedBody(TeamIDRequest.serializer(), TeamIDRequest("t")))
        assertEquals("""{"p_code":"ABCD"}""", sortedBody(TeamCodeRequest.serializer(), TeamCodeRequest("ABCD")))
        assertEquals("""{"p_team_id":"t","p_user_id":"u"}""", sortedBody(TeamMemberRequest.serializer(), TeamMemberRequest("t", "u")))
        assertEquals("""{"p_approve":false,"p_request_id":"r"}""", sortedBody(TeamRequestDecideRequest.serializer(), TeamRequestDecideRequest("r", false)))
        assertEquals("""{"p_megaphone_id":"m"}""", sortedBody(TeamMegaphoneHideRequest.serializer(), TeamMegaphoneHideRequest("m")))
    }
}
