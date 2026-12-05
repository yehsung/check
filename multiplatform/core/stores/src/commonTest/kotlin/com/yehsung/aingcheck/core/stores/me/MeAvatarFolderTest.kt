// 계약: server-contract.md §1-11 avatars · §3-1 delete_my_account 안내 · §13-2 ◇41 · §13-7(avatar_folder ≥ 6) (g1)
// 〔판 10 · WP-09〕 나 탭 사진 올리기 · 되돌리기가 서버 문(`features.avatar_folder`)으로 길을 고르는지.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.wire.SwiftURL
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MeAvatarFolderTest {
    private val public = "https://golden.invalid/storage/v1/object/public/avatars"
    /** MeHarness 의 첫 요청 id(`AAAAAAAA-…-000000000001`)를 소문자로 — 사진 무작위 이름도 같은 만들개를 쓴다. */
    private val newFile = "user-1/aaaaaaaa-0000-4000-8000-000000000001.jpg"
    private val oldFile = "user-1/0ld00000-0000-4000-8000-000000000000.jpg"

    private fun RecordedRequest.header(name: String): String? = headers.entries.firstOrNull { it.key.equals(name, ignoreCase = true) }?.value?.single()

    private fun keys(h: MeHarness): List<String> = h.meRequests.map { "${it.method} ${it.path}" }

    private fun TestScope.harness(
        mode: TestServerMode,
        upload: MeReply = MeReply.Json("{}"),
        current: String? = "$public/$oldFile",
        legacyDelete: MeReply = MeReply.Json("{}"),
        legacyPublic: MeReply = MeReply.Json("", 404),
    ): MeHarness {
        val h = MeHarness(this) { r ->
            when {
                r.method == "DELETE" && r.path == "/storage/v1/object/avatars/user-1.jpg" -> legacyDelete
                r.method == "HEAD" && r.path == "/storage/v1/object/public/avatars/user-1.jpg" -> legacyPublic
                r.method == "POST" && r.path.startsWith("/storage/v1/object/avatars/") ->
                    if (r.path == "/storage/v1/object/avatars/user-1.jpg") MeReply.Json("{}") else upload
                r.method == "GET" && r.path == "/rest/v1/profiles" ->
                    MeReply.Json(if (current == null) """[{"avatar_url":null}]""" else """[{"avatar_url":"$current"}]""")
                r.method == "PATCH" && r.path == "/rest/v1/profiles" -> MeReply.Json("", 204)
                r.method == "DELETE" && r.path.startsWith("/storage/v1/object/avatars/") -> MeReply.Json("{}")
                else -> null
            }
        }
        h.serverMode = mode
        h.signIn()
        return h
    }

    // 없으면: 켜는 날 옛 `<uid>.jpg` 쓰기가 거둬져 사진 바꾸기가 멈춘다 · 옛 폴더 파일이 공개 주소로 남는다.
    @Test
    fun openGateUploadsToTheFolderAndDeletesTheOldFolderFile() = runTest {
        val h = harness(TestServerMode.group)
        advanceUntilIdle()
        h.store.uploadAvatar("RAW".encodeToByteArray()) { "JPEG".encodeToByteArray() }
        assertEquals(
            listOf("POST /storage/v1/object/avatars/$newFile", "GET /rest/v1/profiles", "PATCH /rest/v1/profiles", "DELETE /storage/v1/object/avatars/$oldFile"),
            keys(h),
        )
        assertNull(h.meRequests.first().header("x-upsert"), "새 경로는 덮어쓰기 없음")
        assertEquals("""{"avatar_url":"$public/$newFile"}""", h.meRequests[2].bodyText)
        assertEquals(SwiftURL.parse("$public/$newFile"), h.store.avatarURL)
        assertEquals(MeText.avatarSaved, h.store.avatarNotice)
        assertFalse(h.store.isAvatarNoticeError)
        h.assertClean()
    }

    // 기준선: 문이 닫힌 서버(판 9 · G06 전)는 판 9 길 그대로 — `<uid>.jpg` 덮어쓰기 + `?v=` 꼬리, 서버 값 읽기 · 지우기 없음.
    @Test
    fun closedGateKeepsThePan9Upload() = runTest {
        val h = harness(TestServerMode.legacy)
        advanceUntilIdle()
        h.store.uploadAvatar("RAW".encodeToByteArray()) { "JPEG".encodeToByteArray() }
        assertEquals(listOf("POST /storage/v1/object/avatars/user-1.jpg", "PATCH /rest/v1/profiles"), keys(h))
        assertEquals("true", h.meRequests.first().header("x-upsert"))
        assertTrue(h.store.avatarURL.toString().startsWith("$public/user-1.jpg?v="), "${h.store.avatarURL}")
        h.assertClean()
    }

    // 없으면: legacy 모드에서 문이 잘못 열렸을 때(정책 없음) 사진을 못 바꾼다 · group 모드에서 거둬진 옛 길로 접어 엉뚱한 실패 문구.
    @Test
    fun forbiddenFolderUploadFallsBackOnlyInLegacyMode() = runTest {
        val forbidden = MeReply.Json("""{"statusCode":"403","error":"Unauthorized","message":"new row violates row-level security policy"}""", 400)

        val legacy = harness(TestServerMode.legacy, upload = forbidden)
        advanceUntilIdle()
        // 켜기 전 서버가 G06 뒤라 문만 열렸다(◇41 문은 모드와 무관).
        val legacyWithFolder = ServerModeFixtures.appBootstrapLegacy.replace("\"avatar_folder\":false", "\"avatar_folder\":true")
        legacy.sessionStore.serverGate.applyBootstrap("user-1", SwiftJson.decode(AppBootstrap.serializer(), legacyWithFolder))
        legacy.store.uploadAvatar("RAW".encodeToByteArray()) { "JPEG".encodeToByteArray() }
        assertEquals(listOf("POST /storage/v1/object/avatars/$newFile", "POST /storage/v1/object/avatars/user-1.jpg", "PATCH /rest/v1/profiles"), keys(legacy))
        assertEquals(MeText.avatarSaved, legacy.store.avatarNotice)
        legacy.assertClean()

        val group = harness(TestServerMode.group, upload = forbidden)
        advanceUntilIdle()
        group.store.uploadAvatar("RAW".encodeToByteArray()) { "JPEG".encodeToByteArray() }
        assertEquals(listOf("POST /storage/v1/object/avatars/$newFile"), keys(group), "group 모드는 접지 않는다")
        assertTrue(group.store.isAvatarNoticeError)
        assertNull(group.store.avatarURL)
        group.assertClean()
    }

    // 없으면: 되돌리기가 옛 `<uid>.jpg` 만 지워 폴더의 얼굴이 공개 주소로 남는데 "되돌렸어요"라고 말한다.
    @Test
    fun openGateRemovalDeletesTheCurrentFolderFile() = runTest {
        val h = harness(TestServerMode.group)
        advanceUntilIdle()
        h.store.avatarURL = SwiftURL.parse("$public/$oldFile")
        assertTrue(h.store.performAvatarRemoval())
        assertEquals(
            listOf(
                "GET /rest/v1/profiles", "DELETE /storage/v1/object/avatars/$oldFile", "DELETE /storage/v1/object/avatars/user-1.jpg", "PATCH /rest/v1/profiles",
                "HEAD /storage/v1/object/public/avatars/user-1.jpg",
            ),
            keys(h),
        )
        assertEquals("""{"avatar_url":null}""", h.meRequests.single { it.method == "PATCH" }.bodyText)
        assertNull(h.store.avatarURL)
        assertEquals(AvatarRemovalText.successMessage, h.store.avatarRemovalNotice)
        h.assertClean()
    }

    // 〔판 13 · 아이폰 1.0.23 과 맞춤〕 없으면: 12-01 전에 올린 옛 경로 사진을 '사진 지우기' 하면 앱은 그 파일을 지울 수 없어(정책 없음 → not_found)
    // 공개 주소에 그대로 남는데 "되돌렸어요"라고 말한다. 공개 주소에 남았으면 '사진 파일이 아직 남아 있어요'(아이폰과 같은 문장)다.
    @Test
    fun legacyPhotoStillPublicSaysTheFileIsLeft() = runTest {
        val notFound = MeReply.Json("""{"statusCode":"404","error":"not_found","message":"Object not found"}""", 400)
        val h = harness(TestServerMode.group, current = "$public/user-1.jpg?v=1", legacyDelete = notFound, legacyPublic = MeReply.Json("", 200))
        advanceUntilIdle()
        h.store.avatarURL = SwiftURL.parse("$public/user-1.jpg?v=1")
        assertFalse(h.store.performAvatarRemoval())
        assertEquals(1, h.meRequests.count { it.method == "PATCH" }, "표는 비운다(화면은 기본 캐릭터로)")
        assertNull(h.store.avatarURL)
        assertEquals("사진 파일이 아직 남아 있어요. 잠시 후 다시 시도해 주세요", h.store.avatarRemovalNotice)
        assertEquals(AvatarRemovalNoticeTone.warning, h.store.avatarRemovalNoticeTone)
        h.assertClean()

        // 공개 주소에도 없으면 그대로 "되돌렸어요".
        val gone = harness(TestServerMode.group, current = "$public/user-1.jpg?v=1", legacyDelete = notFound)
        advanceUntilIdle()
        gone.store.avatarURL = SwiftURL.parse("$public/user-1.jpg?v=1")
        assertTrue(gone.store.performAvatarRemoval())
        assertEquals(AvatarRemovalText.successMessage, gone.store.avatarRemovalNotice)
        gone.assertClean()
    }
}
