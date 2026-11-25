// 계약: server-contract.md §1-11 avatars · §3-1 delete_my_account(`<uid>/` 폴더 · 옛 `<uid>.jpg`) · §13-2 ◇41 · §13-7(avatar_folder ≥ 6) (g1)
// 〔판 10 · WP-09〕 계정 삭제 순서: 재인증 → 옛 `<uid>.jpg` 선삭제(판 9 그대로) → (문이 열렸으면) 지금 폴더 사진 지우기(따로 선 최선 노력) →
// delete_my_account. 문이 닫힌 서버는 판 9 요청 모음 그대로(골든 delete-account-order 와 같은 꼴 — 기준선).
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.session.SessionFixtures.auth
import com.yehsung.aingcheck.core.session.SessionFixtures.membershipOK
import com.yehsung.aingcheck.core.session.SessionFixtures.registerOK
import com.yehsung.aingcheck.core.session.SessionFixtures.releaseOK
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalCoroutinesApi::class)
class SessionAccountDeletionAvatarFolderTest {
    private val folderURL = "https://golden.invalid/storage/v1/object/public/avatars/user-1/0ld00000-0000-4000-8000-000000000000.jpg"

    private fun deletionRoute(profiles: Reply, bootstrap: Reply?): (RecordedRequest) -> Reply? = { r ->
        when {
            bootstrap != null && r.rpcName == ServerModeFixtures.APP_BOOTSTRAP -> bootstrap
            r.rpcName == "client_release" -> releaseOK
            r.rpcName == "register_device_fcm" -> registerOK
            r.path == "/rest/v1/memberships" -> membershipOK
            r.path == "/auth/v1/token" && r.queryValue("grant_type") == "password" -> auth("reauth-access", "reauth-refresh")
            r.method == "DELETE" && r.path.startsWith("/storage/v1/object/avatars/") -> SessionFixtures.emptyObject
            r.method == "GET" && r.path == "/rest/v1/profiles" -> profiles
            r.rpcName == "delete_my_account" -> Reply.Json("null")
            else -> null
        }
    }

    /** 삭제를 돌리고 삭제가 낸 요청만 "METHOD 경로"(RPC 는 rpc/이름)로 돌려준다. */
    private suspend fun TestScope.runDeletion(mode: TestServerMode, profiles: Reply, bootstrap: Reply? = null): Pair<AccountDeletionOutcome, List<RecordedRequest>> {
        val h = SessionHarness(this, route = deletionRoute(profiles, bootstrap))
        h.server.serverMode = mode
        h.seed(access = "access-0", refresh = "r0")
        h.store.launch()
        advanceUntilIdle()
        val before = h.server.requests.size
        val outcome = h.store.deleteAccount("pw")
        advanceUntilIdle()
        h.assertClean()
        return outcome to h.server.requests.drop(before)
    }

    private fun keys(requests: List<RecordedRequest>): List<String> = requests.map { r -> "${r.method} ${r.rpcName?.let { "rpc/$it" } ?: r.path}" }

    // 없으면: 폴더 사진이 탈퇴 뒤 매일 청소까지 공개 주소로 남는다 · 그 단계가 재인증 토큰이 아닌 옛 토큰으로 나간다 · RPC 뒤로 밀려 토큰이 죽은 뒤 나간다.
    @Test
    fun openFolderGateDeletesTheCurrentFolderPhotoAsASeparateStepBeforeTheRpc() = runTest {
        val (outcome, requests) = runDeletion(TestServerMode.group, Reply.Json("""[{"avatar_url":"$folderURL"}]"""))
        assertEquals(AccountDeletionOutcome.Deleted, outcome)
        assertEquals(
            listOf(
                "POST /auth/v1/token",
                "DELETE /storage/v1/object/avatars/user-1.jpg",
                "GET /rest/v1/profiles",
                "DELETE /storage/v1/object/avatars/user-1/0ld00000-0000-4000-8000-000000000000.jpg",
                "POST rpc/delete_my_account",
            ),
            keys(requests),
        )
        assertEquals(listOf("Bearer reauth-access"), requests.drop(1).map { it.authorization }.distinct(), "모두 재인증 토큰")
    }

    // 없으면: 문은 모드와 무관한데(◇41) legacy 모드 서버(G06 뒤 · 켜기 전)에서 폴더 사진을 남긴다.
    @Test
    fun theStepFollowsTheFolderGateNotTheMode() = runTest {
        val legacyWithFolder = Reply.Json(ServerModeFixtures.appBootstrapLegacy.replace("\"avatar_folder\":false", "\"avatar_folder\":true"))
        val (outcome, requests) = runDeletion(TestServerMode.legacy, Reply.Json("""[{"avatar_url":"$folderURL"}]"""), bootstrap = legacyWithFolder)
        assertEquals(AccountDeletionOutcome.Deleted, outcome)
        assertEquals(2, keys(requests).count { it.startsWith("DELETE /storage/v1/object/avatars/") })
    }

    // 없으면: 폴더 사진을 못 읽거나 못 지운 것이 계정 삭제를 막는다(최선 노력이어야 한다) · 옛 경로 사진을 폴더 단계가 또 지운다.
    @Test
    fun theFolderStepNeverBlocksDeletion() = runTest {
        val (failedRead, readRequests) = runDeletion(TestServerMode.group, Reply.Json("""{"message":"boom"}""", 500))
        assertEquals(AccountDeletionOutcome.Deleted, failedRead)
        assertEquals(listOf("POST /auth/v1/token", "DELETE /storage/v1/object/avatars/user-1.jpg", "GET /rest/v1/profiles", "POST rpc/delete_my_account"), keys(readRequests))

        val (legacyPhoto, legacyRequests) = runDeletion(TestServerMode.group, Reply.Json("""[{"avatar_url":"https://golden.invalid/storage/v1/object/public/avatars/user-1.jpg?v=1-AB"}]"""))
        assertEquals(AccountDeletionOutcome.Deleted, legacyPhoto)
        assertEquals(1, keys(legacyRequests).count { it.startsWith("DELETE ") }, "옛 경로는 판 9 선삭제 한 번뿐")
    }

    // 기준선: 문이 닫힌 서버(판 9 · G06 전)는 판 9 요청 모음 그대로 — 폴더 단계가 요청을 하나도 더하지 않는다(골든 delete-account-order 와 같은 꼴).
    @Test
    fun closedFolderGateKeepsThePan9RequestList() = runTest {
        val (outcome, requests) = runDeletion(TestServerMode.legacy, Reply.Json("""[{"avatar_url":"$folderURL"}]"""))
        assertEquals(AccountDeletionOutcome.Deleted, outcome)
        assertEquals(listOf("POST /auth/v1/token", "DELETE /storage/v1/object/avatars/user-1.jpg", "POST rpc/delete_my_account"), keys(requests))
    }
}
