// 계약: server-contract.md §3-1 · §3-2 · §3-3 · §3-6 · §3-8 · §3-11 · §3-12 · §13-2 ◇31 · §13-6 J (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §4-1~§4-5
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.SupabaseSession
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.WireTextRules
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.GroupPatch
import com.yehsung.aingcheck.core.wire.models.GroupPrefs
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.RankBoardKind
import com.yehsung.aingcheck.core.wire.models.RankScope
import com.yehsung.aingcheck.core.wire.models.ReportTargetKind
import com.yehsung.aingcheck.testkit.mock.MockRouter
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.StubResponse
import io.ktor.client.HttpClient
import io.ktor.http.HttpMethod
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNotNull
import kotlin.test.assertNull

/**
 * WP-02 계약 층 래퍼 전부 — 실제로 나간 요청(경로 · 방법 · 본문 키 집합과 값 · anon/로그인 토큰)을 MockRouter 로 잰다(망 0).
 * ① 경로는 `/rest/v1/rpc/<계약 이름>` 그대로 ② 본문은 정렬 키 글자로 **통째** 견준다(키 하나 많거나 적어도 빨강 — PostgREST 는 키 집합으로 함수를 고른다)
 * ③ 기본값 있는 인자는 값이 있을 때만 키(report_target 의 넷 · team_chat_send_photo 의 p_body 포함 — §13-6 J · §13-7 고친 서명 · checkcore P6 · §8)
 *   · 기본값 없는 인자는 늘 ④ 로그인 전 함수(team_preview ·
 * check_display_name)는 anon 키로 ⑤ 함수 없는 서버(404 · PGRST202) = null, 그 밖 오류(500)는 던진다.
 */
class GroupLayerRpcRequestTest {
    private object UnusedTextRules : WireTextRules {
        override fun sanitized(raw: String): String = error("GroupLayerRpcRequestTest 는 글자 규칙을 쓰지 않는다")
        override fun hasVisibleContent(text: String): Boolean = error("GroupLayerRpcRequestTest 는 글자 규칙을 쓰지 않는다")
        override fun statusMessageSanitized(raw: String): String = error("GroupLayerRpcRequestTest 는 글자 규칙을 쓰지 않는다")
    }

    private fun service(router: MockRouter): SupabaseWorkService {
        val client = HttpClient(router.engine) { SupabaseWorkService.clientConfig(this) }
        return SupabaseWorkService("https://golden.invalid", ANON, client, { SwiftDate(1_796_083_200.0) }, UnusedTextRules) { "ABCDEF12-0000-4000-8000-000000000000" }
    }

    /** 한 경우: 부르는 길 · 기대 RPC 이름 · 기대 본문(정렬 키) · anon 인지. */
    private class Case(val label: String, val rpc: String, val body: String, val anon: Boolean = false, val call: suspend (SupabaseWorkService) -> Any?)

    private val cases: List<Case> = listOf(
        // §3-2 그룹
        Case("fetchGroups", "team_mine", "{}") { it.fetchGroups(TOKEN) },
        Case("previewGroup anon", "team_preview", """{"p_code":"ABCD"}""", anon = true) { it.previewGroup(" ab-cd ") },
        Case("previewGroup 로그인", "team_preview", """{"p_code":"ABCD"}""") { it.previewGroup("ABCD", accessToken = TOKEN) },
        Case("fetchPublicGroups 기본", "team_public_list", "{}") { it.fetchPublicGroups(TOKEN) },
        Case("fetchPublicGroups 글자 커서", "team_public_list", """{"p_after":"opaque","p_limit":20,"p_query":"소마"}""") {
            it.fetchPublicGroups(TOKEN, "소마", 20, JsonPrimitive("opaque"))
        },
        Case("fetchPublicGroups 수 커서", "team_public_list", """{"p_after":12}""") { it.fetchPublicGroups(TOKEN, after = JsonPrimitive(12)) },
        Case("createGroup 기본값", "team_create", """{"p_name":"우리","p_request_id":"r1"}""") { it.createGroup(TOKEN, "우리", requestID = "r1") },
        Case("createGroup 전부", "team_create", """{"p_join_policy":"approval","p_name":"우리","p_request_id":"r1","p_visibility":"private","p_weekly_goal_hours":40}""") {
            it.createGroup(TOKEN, "우리", 40, "private", "approval", "r1")
        },
        Case("joinGroup", "team_join", """{"p_code":"ABCD"}""") { it.joinGroup(TOKEN, "ab cd") },
        Case("joinPublicGroup", "team_join_public", """{"p_team_id":"t1"}""") { it.joinPublicGroup(TOKEN, "t1") },
        Case("cancelJoinRequest", "team_request_cancel", """{"p_team_id":"t1"}""") { it.cancelJoinRequest(TOKEN, "t1") },
        Case("fetchJoinRequests", "team_requests", """{"p_team_id":"t1"}""") { it.fetchJoinRequests(TOKEN, "t1") },
        Case("decideJoinRequest", "team_request_decide", """{"p_approve":true,"p_request_id":"q1"}""") { it.decideJoinRequest(TOKEN, "q1", true) },
        Case("leaveGroup", "team_leave", """{"p_team_id":"t1"}""") { it.leaveGroup(TOKEN, "t1") },
        Case("kickMember", "team_kick", """{"p_team_id":"t1","p_user_id":"u1"}""") { it.kickMember(TOKEN, "t1", "u1") },
        Case("setMemberRole", "team_set_role", """{"p_role":"deputy","p_team_id":"t1","p_user_id":"u1"}""") { it.setMemberRole(TOKEN, "t1", "u1", GroupRole.deputy) },
        Case("transferOwnership", "team_transfer_owner", """{"p_team_id":"t1","p_user_id":"u1"}""") { it.transferOwnership(TOKEN, "t1", "u1") },
        Case("disbandGroup", "team_disband", """{"p_team_id":"t1"}""") { it.disbandGroup(TOKEN, "t1") },
        Case("updateGroup 목표", "team_update", """{"p_patch":{"weekly_goal_hours":40},"p_team_id":"t1"}""") {
            it.updateGroup(TOKEN, "t1", GroupPatch(weeklyGoalHours = 40))
        },
        Case("updateGroup 설정", "team_update", """{"p_patch":{"invite_by_members":true,"join_policy":"approval","name":"새 이름","visibility":"private"},"p_team_id":"t1"}""") {
            it.updateGroup(TOKEN, "t1", GroupPatch(name = "새 이름", visibility = "private", joinPolicy = "approval", inviteByMembers = true))
        },
        Case("rotateInviteCode 기본", "team_rotate_code", """{"p_team_id":"t1"}""") { it.rotateInviteCode(TOKEN, "t1") },
        Case("rotateInviteCode 만료·횟수", "team_rotate_code", """{"p_expires_at":"2026-12-01T00:00:00Z","p_max_uses":5,"p_team_id":"t1"}""") {
            it.rotateInviteCode(TOKEN, "t1", SwiftDate(1_796_083_200.0), 5)
        },
        Case("setMyGroupPrefs", "team_set_my_prefs", """{"p_patch":{"chat_muted":true},"p_team_id":"t1"}""") {
            it.setMyGroupPrefs(TOKEN, "t1", GroupPrefs(chatMuted = true))
        },
        Case("hideGroupMegaphone", "team_megaphone_hide", """{"p_megaphone_id":"m1"}""") { it.hideGroupMegaphone(TOKEN, "m1") },
        // §3-3 현황·리그·사람별 순위·내 근무
        Case("fetchGroupBoard", "team_status_board", """{"p_team_id":"t1"}""") { it.fetchGroupBoard(TOKEN, "t1") },
        // 〔WP-20 골든〕 이번 주(0)는 키를 뺀다(서버 기본값 0 · Swift 공용 층과 같은 바이트 — wire/requests fetchLeague).
        Case("fetchLeague 이번 주", "team_league", "{}") { it.fetchLeague(TOKEN, 0) },
        Case("fetchLeague 지난 주", "team_league", """{"p_week_offset":2}""") { it.fetchLeague(TOKEN, 2) },
        Case("fetchPersonRanking 이번 주", "team_person_ranking", """{"p_team_id":"t1"}""") { it.fetchPersonRanking(TOKEN, "t1", 0) },
        Case("fetchPersonRanking", "team_person_ranking", """{"p_team_id":"t1","p_week_offset":2}""") { it.fetchPersonRanking(TOKEN, "t1", 2) },
        Case("fetchMyWorkState", "my_work_state", "{}") { it.fetchMyWorkState(TOKEN) },
        // §3-6 대화방
        Case("sendGroupChat", "team_chat_send", """{"p_body":"안녕","p_client_message_id":"c1","p_team_id":"t1"}""") { it.sendGroupChat(TOKEN, "t1", "안녕", "c1") },
        // 〔판 13 · 멘션〕 빈 목록이면 키 없음(위 줄과 같은 바이트) · 있으면 p_mentions 배열.
        Case("sendGroupChat 멘션 빈 목록", "team_chat_send", """{"p_body":"안녕","p_client_message_id":"c1","p_team_id":"t1"}""") {
            it.sendGroupChat(TOKEN, "t1", "안녕", "c1", emptyList())
        },
        Case("sendGroupChat 멘션", "team_chat_send", """{"p_body":"@가 안녕","p_client_message_id":"c1","p_mentions":["u1"],"p_team_id":"t1"}""") {
            it.sendGroupChat(TOKEN, "t1", "@가 안녕", "c1", listOf("u1"))
        },
        // 〔판 13 · 반응 REACTIONS-HIDE-contract §2-2 · §2-3 · §2-5 · §3-1 · §3-2〕 p_on 은 떼기 · 달기 모두 늘 싣는다.
        Case("reactGroupChat 달기", "team_chat_react", """{"p_key":"heart","p_message_id":42,"p_on":true,"p_team_id":"t1"}""") {
            it.reactGroupChat(TOKEN, "t1", 42, "heart", true)
        },
        Case("reactGroupChat 떼기", "team_chat_react", """{"p_key":"heart","p_message_id":42,"p_on":false,"p_team_id":"t1"}""") {
            it.reactGroupChat(TOKEN, "t1", 42, "heart", false)
        },
        Case("fetchGroupChatReactionPeople", "team_chat_reaction_people", """{"p_message_id":42,"p_team_id":"t1"}""") {
            it.fetchGroupChatReactionPeople(TOKEN, "t1", 42)
        },
        Case("fetchGroupChatItems", "team_chat_items", """{"p_ids":[9,8],"p_team_id":"t1"}""") { it.fetchGroupChatItems(TOKEN, "t1", listOf(9, 8)) },
        Case("reactMessage", "message_react", """{"p_key":"check","p_message_id":"m1","p_on":false}""") { it.reactMessage(TOKEN, "m1", "check", false) },
        Case("fetchMessageReactions", "message_reactions", """{"p_ids":["m1","m2"],"p_peer":"u2"}""") {
            it.fetchMessageReactions(TOKEN, "u2", listOf("m1", "m2"))
        },
        Case("sendGroupChatPhoto 글 없음", "team_chat_send_photo",
            """{"p_client_message_id":"c1","p_height":480,"p_photo_path":"t1/u1/f1.jpg","p_team_id":"t1","p_width":640}""") {
            it.sendGroupChatPhoto(TOKEN, "t1", "t1/u1/f1.jpg", 640, 480, null, "c1")
        },
        Case("sendGroupChatPhoto 글", "team_chat_send_photo",
            """{"p_body":"설명","p_client_message_id":"c1","p_height":480,"p_photo_path":"t1/u1/f1.jpg","p_team_id":"t1","p_width":640}""") {
            it.sendGroupChatPhoto(TOKEN, "t1", "t1/u1/f1.jpg", 640, 480, "설명", "c1")
        },
        Case("fetchGroupChatPage 기본", "team_chat_page", """{"p_team_id":"t1"}""") { it.fetchGroupChatPage(TOKEN, "t1") },
        Case("fetchGroupChatPage 커서", "team_chat_page", """{"p_before":120,"p_limit":30,"p_team_id":"t1"}""") { it.fetchGroupChatPage(TOKEN, "t1", 120, 30) },
        Case("markGroupChatRead", "team_chat_mark_read", """{"p_team_id":"t1","p_up_to":9007199254740993}""") {
            it.markGroupChatRead(TOKEN, "t1", 9_007_199_254_740_993L)
        },
        Case("fetchGroupChatUnread", "team_chat_unread", "{}") { it.fetchGroupChatUnread(TOKEN) },
        // §3-1 계정 · §3-12 공지
        Case("checkDisplayName anon", "check_display_name", """{"p_name":" 가나다 "}""", anon = true) { it.checkDisplayName(" 가나다 ") },
        Case("completeProfile", "complete_profile", """{"p_age_confirmed":true,"p_display_name":"가","p_terms_version":"2026-12-01"}""") {
            it.completeProfile(TOKEN, "가", true, "2026-12-01")
        },
        Case("confirmAge 판 없음", "confirm_age", "{}") { it.confirmAge(TOKEN) },
        Case("confirmAge 판", "confirm_age", """{"p_terms_version":"2026-12-01"}""") { it.confirmAge(TOKEN, "2026-12-01") },
        Case("fetchMyAccount", "my_account", "{}") { it.fetchMyAccount(TOKEN) },
        Case("setFocusMode", "set_focus_mode", """{"p_on":true}""") { it.setFocusMode(TOKEN, true) },
        Case("setRankVisibility", "set_rank_visibility", """{"p_board":"minigame","p_on":false,"p_scope":"global"}""") {
            it.setRankVisibility(TOKEN, RankBoardKind.minigame, RankScope.global, false)
        },
        Case("fetchAppNoticeFeed", "app_notice_feed", """{"p_platform":"android"}""") { it.fetchAppNoticeFeed(TOKEN, "android") },
        // §3-11 · §13-6 J 신고 — p_kind · p_reason 늘, 기본값 있는 넷은 값이 있을 때만 키(JSON null 을 싣지 않는다)
        Case("reportTarget 대화방", "report_target", """{"p_kind":"team_chat","p_reason":"spam","p_ref":"123","p_team_id":"t1"}""") {
            it.reportTarget(TOKEN, ReportTargetKind.teamChat, null, "123", "t1", "spam", null)
        },
        Case("reportTarget 사람", "report_target", """{"p_detail":"설명","p_kind":"profile","p_reason":"other","p_target_user":"u1"}""") {
            it.reportTarget(TOKEN, ReportTargetKind.profile, "u1", null, null, "other", "설명")
        },
        Case("reportTarget 최소", "report_target", """{"p_kind":"team_name","p_reason":"other"}""") {
            it.reportTarget(TOKEN, ReportTargetKind.teamName, reason = "other")
        },
    )

    private fun sortedJson(element: JsonElement): String = sorted(element).toString()

    private fun sorted(element: JsonElement): JsonElement = when (element) {
        is JsonObject -> JsonObject(element.entries.sortedBy { it.key }.associateTo(LinkedHashMap()) { it.key to sorted(it.value) })
        is JsonArray -> JsonArray(element.map { sorted(it) })
        else -> element
    }

    private fun RecordedRequest.authorization(): String? = headers.entries.firstOrNull { it.key.equals("Authorization", ignoreCase = true) }?.value?.single()

    // 없으면: 경로·본문 키가 계약 함수와 한 글자만 달라도(PGRST202) 스토어 스텁 시험은 전부 초록이다. null 키 정책(뺄 것 · 늘 실을 것)도 여기서만 잡힌다
    // — report_target 은 값 있는 키만(§13-6 J), team_chat_send_photo 의 p_body 도 값 있을 때만(§13-7 · checkcore §8).
    @Test
    fun everyWrapperPostsTheContractPathAndExactBody() = runBlocking<Unit> {
        assertEquals(56, cases.size, "경우 수(〔WP-20〕 리그 · 사람별 순위 이번 주 둘 더함 · 〔판 13〕 멘션 보내기 둘 · 반응 여섯 더함)")
        for (case in cases) {
            val router = MockRouter().rpc(case.rpc, StubResponse.Json("""{"status":"ok"}"""))
            val result = case.call(service(router))
            router.assertAllRouted()
            assertNotNull(result, "${case.label}: ok 응답은 값이다")
            val request = router.requests.single()
            assertEquals("POST", request.method, case.label)
            assertEquals("/rest/v1/rpc/${case.rpc}", request.path, case.label)
            assertEquals(emptyList(), request.query, "${case.label}: 쿼리 없음")
            assertEquals(case.body, sortedJson(SwiftJson.parse(request.bodyText)), "${case.label} 본문")
            assertEquals(if (case.anon) "Bearer $ANON" else "Bearer $TOKEN", request.authorization(), "${case.label} 토큰")
        }
        // 경로 상수 전부(35)가 경우로 덮이고, 경우가 부른 경로가 곧 상수다(상수만 바꾸고 시험을 안 고치거나 경우가 빠지는 일을 막는다).
        val constants = listOf(
            GroupRPCPaths.teamMine, GroupRPCPaths.teamPreview, GroupRPCPaths.teamPublicList, GroupRPCPaths.teamCreate, GroupRPCPaths.teamJoin,
            GroupRPCPaths.teamJoinPublic, GroupRPCPaths.teamRequestCancel, GroupRPCPaths.teamRequests, GroupRPCPaths.teamRequestDecide,
            GroupRPCPaths.teamLeave, GroupRPCPaths.teamKick, GroupRPCPaths.teamSetRole, GroupRPCPaths.teamTransferOwner, GroupRPCPaths.teamDisband,
            GroupRPCPaths.teamUpdate, GroupRPCPaths.teamRotateCode, GroupRPCPaths.teamSetMyPrefs, GroupRPCPaths.teamMegaphoneHide,
            GroupWorkRPCPaths.teamStatusBoard, GroupWorkRPCPaths.teamLeague, GroupWorkRPCPaths.teamPersonRanking, GroupWorkRPCPaths.myWorkState,
            GroupChatRPCPaths.teamChatSend, GroupChatRPCPaths.teamChatSendPhoto, GroupChatRPCPaths.teamChatPage, GroupChatRPCPaths.teamChatMarkRead,
            GroupChatRPCPaths.teamChatUnread,
            AccountRPCPaths.checkDisplayName, AccountRPCPaths.completeProfile, AccountRPCPaths.confirmAge, AccountRPCPaths.myAccount,
            AccountRPCPaths.setFocusMode, AccountRPCPaths.setRankVisibility, AccountRPCPaths.appNoticeFeed,
            ReportRPCPaths.reportTarget,
            ChatReactionRPCPaths.teamChatReact, ChatReactionRPCPaths.teamChatReactionPeople, ChatReactionRPCPaths.teamChatItems,
            ChatReactionRPCPaths.messageReact, ChatReactionRPCPaths.messageReactions,
        )
        assertEquals(40, constants.toSet().size)
        assertEquals(constants.map { it.removePrefix(RecordedRequest.RPC_PREFIX) }.toSet(), cases.map { it.rpc }.toSet())
    }

    // 없으면: 아직 함수가 없는 서버(배포 전 · 옛 서버)에서 화면이 오류 문구를 띄운다 — checkcore 규칙은 null('아직 없음')로 접고 입구를 숨긴다.
    @Test
    fun missingFunctionIsNull() = runBlocking<Unit> {
        for (case in cases) {
            val router = MockRouter().rpc(case.rpc, StubResponse.missingFunction(case.rpc))
            assertNull(case.call(service(router)), "${case.label}: PGRST202 = null")
            val bare = MockRouter().rpc(case.rpc, StubResponse.Json("", status = 404))
            assertNull(case.call(service(bare)), "${case.label}: 404 = null")
        }
    }

    // 없으면: 서버 장애(500) · 만료 토큰까지 '함수 없음'으로 삼켜져 입구가 조용히 사라진다. 그 밖 오류는 던진다.
    @Test
    fun otherErrorsThrow() = runBlocking<Unit> {
        for (case in cases) {
            val router = MockRouter().rpc(case.rpc, StubResponse.Json("""{"code":"XX000","message":"boom"}""", status = 500))
            assertFailsWith<SupabaseWorkServiceError>(case.label) { case.call(service(router)) }
        }
    }

    // 없으면: 응답이 서버 모양 그대로 모델에 들어가는지(경로만 맞고 디코더가 엇갈리는지) 래퍼 쪽에서 한 번은 본다.
    @Test
    fun responsesDecodeThroughTheWrappers() = runBlocking<Unit> {
        val preview = MockRouter().rpc("team_preview", StubResponse.Json("""{"status":"not_enabled"}"""))
        assertEquals("not_enabled", service(preview).previewGroup("ABCD")?.status)
        val mine = MockRouter().rpc("team_mine", StubResponse.Json("""{"status":"ok","mode":"legacy","teams":[{"team_id":"t1","role":"owner"}]}"""))
        assertEquals(listOf("t1"), service(mine).fetchGroups(TOKEN)?.groups?.map { it.teamId })
        val page = MockRouter().rpc("team_chat_page", StubResponse.Json("""{"status":"ok","items":[{"message_id":5,"body":"a"}],"next":4}"""))
        assertEquals(4L, service(page).fetchGroupChatPage(TOKEN, "t1")?.nextBefore)
        val report = MockRouter().rpc("report_target", StubResponse.Json("""{"status":"ok","report_id":"r9"}"""))
        assertEquals("r9", service(report).reportTarget(TOKEN, ReportTargetKind.teamName, null, null, "t1", "spam", null)?.reportId)
    }

    // 없으면: 새 가입 본문이 `age_14`·`terms_version` 을 싣지 않거나 center 를 싣고, 이미 있는 계정·확인 메일 갈래가 지금 signUp 과 갈린다.
    @Test
    fun signUpWithTermsBodyAndOutcomes() = runBlocking<Unit> {
        val ok = MockRouter().on(HttpMethod.Post, "/auth/v1/signup", StubResponse.Json("""{"access_token":"at","refresh_token":"rt","user":{"id":"u1"}}"""))
        assertEquals(SupabaseSession("at", "rt", "u1"), service(ok).signUpWithTerms("a@example.invalid", "pw", "가", "2026-12-01"))
        val req = ok.requests.single()
        assertEquals("""{"data":{"age_14":true,"display_name":"가","terms_version":"2026-12-01"},"email":"a@example.invalid","password":"pw"}""",
            sortedJson(SwiftJson.parse(req.bodyText)))
        assertEquals("Bearer $ANON", req.authorization())
        val mail = MockRouter().on(HttpMethod.Post, "/auth/v1/signup", StubResponse.Json("""{"user":{"id":"u1","identities":[{"id":"i"}]}}"""))
        assertNull(service(mail).signUpWithTerms("a@example.invalid", "pw", "가", "2026-12-01"), "세션 없음 = 확인 메일")
        val exists = MockRouter().on(HttpMethod.Post, "/auth/v1/signup", StubResponse.Json("""{"user":{"id":"u1","identities":[]}}"""))
        assertFailsWith<SupabaseWorkServiceError.EmailAlreadyRegistered> { service(exists).signUpWithTerms("a@example.invalid", "pw", "가", "2026-12-01") }
    }

    // 없으면: 대화방 사진이 다른 버킷·대문자 경로로 올라가 서버 정책(경로의 team_id·uid 비교)에 막힌다.
    // 〔WP-12〕 올리기 전 세 마디 소문자 uuid 검사가 붙어 id 도 실제 모양(uuid)으로 — 글자 id(t1 · u1)는 이제 요청 없이 invalidPath.
    @Test
    fun uploadGroupChatPhotoPath() = runBlocking<Unit> {
        val team = "aaaaaaaa-0000-4000-8000-000000000001"
        val user = "bbbbbbbb-0000-4000-8000-000000000002"
        val path = "/storage/v1/object/team-chat-photos/$team/$user/00000000-0000-4000-8000-00000000000a.jpg"
        val router = MockRouter().on(HttpMethod.Post, path, StubResponse.Json("""{"Key":"team-chat-photos/$team/$user/x.jpg"}"""))
        val uploaded = service(router).uploadGroupChatPhoto(TOKEN, team.uppercase(), user.uppercase(), "JPEG".encodeToByteArray(), "00000000-0000-4000-8000-00000000000A")
        router.assertAllRouted()
        assertEquals("$team/$user/00000000-0000-4000-8000-00000000000a.jpg", uploaded)
        assertEquals("JPEG", router.requests.single().bodyText)
        assertEquals("Bearer $TOKEN", router.requests.single().authorization())
    }

    private companion object {
        const val TOKEN = "token"
        const val ANON = "k"
    }
}
