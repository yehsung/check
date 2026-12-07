// 계약: .claude/group-photo-1206/CONTRACT.md §2-2 · §4 · §8-2-3 · §8-3-1 · §8-3-2 · §8-5-2 · HANDOFF-android 4-7 · 6절 · 8절 core/stores
// 〔판 13 · 그룹 사진〕 올리기 · 지우기 · 신고 스토어 시험(스텁 서버). 기준선은 늘 한 칸만 다른 입력.
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.core.rules.text.GroupReportRules
import com.yehsung.aingcheck.core.rules.text.GroupReportTarget
import com.yehsung.aingcheck.core.rules.text.GroupReportText
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.core.wire.models.PublicGroupItem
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
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class GroupPhotoStoreTest {
    private val me = StoreHarness.ME
    private val oldPath = "11111111-1111-4111-8111-111111111111.jpg"
    private val newPath = "0f8fad5b-d9cb-469f-a165-70867728950e.jpg"
    private val nextPath = "22222222-2222-4222-a222-222222222222.jpg"
    private val storagePrefix = "/storage/v1/object/team-photos/"

    private fun row(role: String = "owner", photo: String? = oldPath, extra: String = "", adminManaged: Boolean = false): String =
        """{"team_id":"g-1","name":"새벽반","role":"$role","visibility":"private","join_policy":"open","admin_managed":$adminManaged,""" +
            """"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-11-01T00:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,""" +
            """"pending_requests":0,"chat_unread":0,"invite_by_members":false,"photo_path":${photo?.let { "\"$it\"" } ?: "null"}$extra}"""

    private fun mine(vararg rows: String): Reply = Reply.Json("""{"status":"ok","mode":"group","teams":[${rows.joinToString(",")}],"requests_out":[]}""")
    private fun status(s: String, extra: String = ""): Reply = Reply.Json("""{"status":"$s"$extra}""")
    private fun begin(path: String = newPath): Reply = Reply.Json("""{"status":"ok","path":"$path","expires_at":"2026-12-07T01:00:00Z"}""")
    private val setOk: Reply get() = Reply.Json("""{"status":"ok","team":{"team_id":"g-1","name":"새벽반","photo_path":"$newPath"}}""")

    private val photoBoot = ServerModeFixtures.withTeamPhoto(ServerModeFixtures.appBootstrapGroup)

    private suspend fun TestScope.make(
        teamMine: () -> Reply?,
        bootstrap: String = photoBoot,
        extra: (RecordedRequest) -> Reply? = { null },
    ): Pair<StoreHarness, GroupSettingsStore> {
        val h = StoreHarness(this) { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> teamMine()
                ServerModeFixtures.APP_BOOTSTRAP -> Reply.Json(bootstrap)
                else -> extra(r)
            }
        }
        h.serverMode = TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$me","bootstrap":$bootstrap}""")
        val groups = GroupsStore(h.context, h.storeScope)
        h.signIn(me)
        advanceUntilIdle()
        return h to GroupSettingsStore(groups, "g-1")
    }

    private fun StoreHarness.calls(rpc: String) = storeRequests.filter { it.rpcName == rpc }
    private fun StoreHarness.uploads() = server.requests.filter { it.path.startsWith(storagePrefix) }
    private fun StoreHarness.order(): List<String> = server.requests.mapNotNull {
        when {
            it.path.startsWith(storagePrefix) -> "upload"
            it.rpcName in setOf("team_photo_begin", "team_set_photo", "team_remove_photo", ServerModeFixtures.TEAM_MINE) -> it.rpcName
            else -> null
        }
    }

    private fun StoreHarness.assertGroupClean() {
        assertClean()
        assertEquals(emptyList(), PhoneForbiddenCalls.violations(server.requests, TestServerMode.group), "group 모드 금지 호출(teams 표 직접 GET 등)")
    }

    private val jpeg = ByteArray(2_000) { 3 }

    // ================================================================ 올리기

    // 없으면: 차례가 어긋나(set 먼저 · 덮어쓰기 머리글) 서버가 거절하거나 남의 파일을 덮는다. set 직후 새 사진이 바로 보이고, 다시 읽은 뒤 덮개가 걷힌다.
    @Test
    fun uploadRunsBeginPostSetThenRereadAndShowsAtOnce(): Unit = runTest {
        val reread = CompletableDeferred<Unit>()
        var reads = 0
        val (h, store) = make({
            reads += 1
            if (reads <= 1) mine(row()) else Reply.Gate(reread, mine(row(photo = newPath)))
        }) { r ->
            when {
                r.rpcName == "team_photo_begin" -> begin()
                r.path.startsWith(storagePrefix) -> Reply.Json("""{"Key":"team-photos/$newPath"}""")
                r.rpcName == "team_set_photo" -> setOk
                else -> null
            }
        }
        assertEquals(oldPath, store.displayPhotoPath)
        val job = assertNotNull(store.uploadPhoto { jpeg })
        assertEquals(GroupPhotoWork.Uploading, store.photoWork, "누르는 순간 진행 글")
        assertEquals("사진을 올리는 중…", GroupPhotoText.progress(assertNotNull(store.photoWork)))
        assertNull(store.uploadPhoto { jpeg }, "올리는 중 두 번째는 겹치지 않는다")
        runCurrent()
        assertEquals(newPath, store.displayPhotoPath, "set 직후 새 사진(다시 읽기 전)")
        assertEquals(GroupPhotoText.changed, store.photoNotice)
        assertFalse(store.photoNoticeIsError)
        reread.complete(Unit)
        job.join()
        advanceUntilIdle()
        assertNull(store.photoOverlay, "다시 읽은 뒤 덮개를 걷는다")
        assertEquals(newPath, store.displayPhotoPath)
        assertNull(store.photoWork)
        assertEquals(listOf("team_photo_begin", "upload", "team_set_photo", ServerModeFixtures.TEAM_MINE), h.order().dropWhile { it != "team_photo_begin" })
        val up = h.uploads().single()
        assertEquals("POST", up.method)
        assertEquals("$storagePrefix$newPath", up.path)
        assertFalse(up.headers.keys.any { it.equals("x-upsert", true) }, "같은 경로를 덮지 않는다")
        assertFalse(up.headers.keys.any { it.equals("cache-control", true) })
        assertEquals("""{"p_team_id":"g-1","p_path":"$newPath"}""", h.calls("team_set_photo").single().bodyText)
        h.assertGroupClean()
    }

    // 없으면: 굽기가 실패한 그림이나 480KB 를 넘는 그림으로 서버 자리를 받아 하루 한도만 쓴다.
    @Test
    fun badEncodeNeverCallsBegin(): Unit = runTest {
        val (h, store) = make({ mine(row()) })
        store.uploadPhoto { null }!!.join()
        assertEquals(GroupPhotoText.uploadFailed, store.photoNotice)
        assertTrue(store.photoNoticeIsError)
        store.uploadPhoto { ByteArray(491_521) }!!.join()
        assertEquals(GroupPhotoText.uploadFailed, store.photoNotice)
        store.uploadPhoto { ByteArray(0) }!!.join()
        assertEquals(0, h.calls("team_photo_begin").size, "begin 0번")
        assertEquals("올리지 못했어요. 다시 시도해 주세요", store.photoNotice)
        h.assertGroupClean()
    }

    // 없으면: 받은 자리가 시간이 지나 거절되면 그대로 실패하거나, 반대로 끝없이 다시 한다. 다시 하기는 begin 부터 한 번만.
    @Test
    fun expiredRetriesFromBeginOnceOnly(): Unit = runTest {
        suspend fun scenario(setReplies: List<Reply>, check: (StoreHarness, GroupSettingsStore) -> Unit) {
            val queue = ArrayDeque(setReplies)
            val paths = ArrayDeque(listOf(newPath, nextPath, oldPath))
            val (h, store) = make({ mine(row()) }) { r ->
                when {
                    r.rpcName == "team_photo_begin" -> begin(paths.removeFirst())
                    r.path.startsWith(storagePrefix) -> Reply.Json("{}")
                    r.rpcName == "team_set_photo" -> queue.removeFirst()
                    else -> null
                }
            }
            store.uploadPhoto { jpeg }!!.join()
            advanceUntilIdle()
            check(h, store)
        }
        scenario(listOf(status("invalid_photo", ""","reason":"expired""""), setOk)) { h, store ->
            assertEquals(2, h.calls("team_photo_begin").size)
            assertEquals(GroupPhotoText.changed, store.photoNotice)
            assertEquals("""{"p_team_id":"g-1","p_path":"$nextPath"}""", h.calls("team_set_photo").last().bodyText, "새 자리로 다시")
        }
        scenario(listOf(status("invalid_photo", ""","reason":"used""""), status("invalid_photo", ""","reason":"expired""""))) { h, store ->
            assertEquals(2, h.calls("team_photo_begin").size, "셋째 begin 없음")
            assertEquals(GroupPhotoText.uploadFailed, store.photoNotice)
        }
        // 기준선과 한 칸 다름: reason 이 bad_file 이면 다시 하지 않는다.
        scenario(listOf(status("invalid_photo", ""","reason":"bad_file""""), setOk)) { h, store ->
            assertEquals(1, h.calls("team_photo_begin").size, "bad_file 은 다시 하지 않는다")
            assertEquals(GroupPhotoText.uploadFailed, store.photoNotice)
        }
    }

    // 없으면: Storage 가 거절한 파일로 set 을 불러 서버가 missing 을 돌려주거나, 이미 올라간(재시도) 파일을 실패로 본다.
    @Test
    fun storageRefusalStopsBeforeSetButAlreadyExistsGoesOn(): Unit = runTest {
        suspend fun scenario(storage: Reply, setCalls: Int, notice: String) {
            val (h, store) = make({ mine(row()) }) { r ->
                when {
                    r.rpcName == "team_photo_begin" -> begin()
                    r.path.startsWith(storagePrefix) -> storage
                    r.rpcName == "team_set_photo" -> setOk
                    else -> null
                }
            }
            store.uploadPhoto { jpeg }!!.join()
            advanceUntilIdle()
            assertEquals(setCalls, h.calls("team_set_photo").size, "set 호출 수")
            assertEquals(notice, store.photoNotice)
        }
        scenario(Reply.Json("""{"statusCode":"403","error":"Unauthorized","message":"new row violates row-level security policy"}""", 400), 0, GroupPhotoText.uploadFailed)
        scenario(Reply.Json("""{"statusCode":"413","error":"Payload too large"}""", 413), 0, GroupPhotoText.uploadFailed)
        scenario(Reply.Json("""{"statusCode":"409","error":"Duplicate","message":"The resource already exists"}""", 409), 1, GroupPhotoText.changed)
    }

    // 없으면: 서버 거절이 모두 '다시 시도해 주세요'로 뭉개져 그룹장이 잠금 · 권한 · 정지 · 하루 한도를 모른다.
    @Test
    fun refusalsSayTheirOwnLineAndRereadWhenRolesMayHaveChanged(): Unit = runTest {
        suspend fun scenario(beginReply: Reply, setReply: Reply, notice: String, rereads: Int, after: String = "owner") {
            var reads = 0
            val (h, store) = make({ reads += 1; mine(row(role = if (reads <= 1) "owner" else after)) }) { r ->
                when {
                    r.rpcName == "team_photo_begin" -> beginReply
                    r.path.startsWith(storagePrefix) -> Reply.Json("{}")
                    r.rpcName == "team_set_photo" -> setReply
                    else -> null
                }
            }
            val before = h.calls(ServerModeFixtures.TEAM_MINE).size
            store.uploadPhoto { jpeg }!!.join()
            advanceUntilIdle()
            assertEquals(notice, store.photoNotice)
            assertTrue(store.photoNoticeIsError)
            assertEquals(rereads, h.calls(ServerModeFixtures.TEAM_MINE).size - before, "team_mine 다시 읽기($notice)")
            if (after == "member") assertFalse(store.photoCardShown(h.context.serverGate.state), "다시 읽은 뒤 그룹원이면 칸이 없다")
        }
        scenario(begin(), status("forbidden", ""","reason":"photo_locked""""), "운영자가 그룹 사진 바꾸기를 잠갔어요", 1)
        scenario(status("forbidden", ""","reason":"role""""), setOk, "그룹장·부그룹장만 바꿀 수 있어요", 1, after = "member")
        scenario(status("suspended"), setOk, GroupManageText.suspended, 0)
        scenario(status("rate_limited", ""","retry_after_seconds":3600"""), setOk, "오늘은 그룹 사진을 더 바꿀 수 없어요", 0)
        // 기준선: 같은 not_enabled 가 올리기에서는 올리기 실패 글자.
        scenario(status("not_enabled"), setOk, GroupPhotoText.uploadFailed, 0)
    }

    // ================================================================ 지우기

    @Test
    fun removeShowsInitialAtOnceAndFailureHasItsOwnLine(): Unit = runTest {
        suspend fun scenario(reply: Reply, check: (GroupSettingsStore) -> Unit) {
            var reads = 0
            val (_, store) = make({ reads += 1; mine(row(photo = if (reads <= 1) oldPath else null)) }) { r ->
                if (r.rpcName == "team_remove_photo") reply else null
            }
            val job = assertNotNull(store.removePhoto())
            assertEquals(GroupPhotoWork.Removing, store.photoWork)
            assertEquals("사진을 지우는 중…", GroupPhotoText.progress(GroupPhotoWork.Removing))
            job.join()
            advanceUntilIdle()
            assertNull(store.photoWork)
            check(store)
        }
        scenario(Reply.Json("""{"status":"ok","team":{"team_id":"g-1","photo_path":null}}""")) { store ->
            assertNull(store.displayPhotoPath)
            assertEquals("그룹 사진을 지웠어요", store.photoNotice)
            assertFalse(store.photoNoticeIsError)
        }
        for (bad in listOf(status("not_enabled"), status("invalid"), Reply.Offline)) {
            scenario(bad) { store ->
                assertEquals("지우지 못했어요. 다시 시도해 주세요", store.photoNotice, "지우기 실패는 올리기 실패와 다른 글자 ($bad)")
                assertTrue(store.photoNoticeIsError)
            }
        }
    }

    // ================================================================ 권한 · 칸

    private fun perms(role: String, adminManaged: Boolean = false, suspended: Boolean = false) =
        GroupPermissions.of(GroupSummary(teamId = "t", role = role, adminManaged = adminManaged), suspended)

    // 없으면: 사진 판정이 isStaff(관리 절)를 따라가 소마 그룹장이 사진을 못 바꾸거나, 정지 계정에 칸이 통째로 사라진다.
    @Test
    fun canEditGroupPhotoIsOwnerOrDeputyEvenWhenAdminManagedOrSuspended() {
        assertTrue(perms(GroupRole.owner).canEditGroupPhoto)
        assertTrue(perms(GroupRole.deputy).canEditGroupPhoto)
        assertTrue(perms(GroupRole.owner, adminManaged = true).canEditGroupPhoto, "소마 깃발 켜짐")
        assertFalse(perms(GroupRole.owner, adminManaged = true).showsManageSection, "그때도 관리 절은 없다(기준선)")
        assertTrue(perms(GroupRole.owner, adminManaged = false).showsManageSection, "깃발이 꺼지면 관리 절도 선다")
        assertTrue(perms(GroupRole.deputy, suspended = true).canEditGroupPhoto, "정지 — 칸은 서고 단추만 끈다")
        assertFalse(perms(GroupRole.member).canEditGroupPhoto)
        assertFalse(perms("captain").canEditGroupPhoto)
    }

    // 없으면: 스위치가 꺼진 서버에서 사진 칸이 서서 그룹장이 not_enabled 오류를 본다(#d_7oTkpPLM8cQ6).
    @Test
    fun photoCardNeedsTheSwitch(): Unit = runTest {
        val (h, store) = make({ mine(row()) }, bootstrap = ServerModeFixtures.withTeamPhoto(ServerModeFixtures.appBootstrapGroup, on = false))
        assertFalse(store.photoCardShown(h.context.serverGate.state), "스위치 꺼짐 = 칸 없음")
        assertEquals(emptyList(), store.reportTargets(h.context.serverGate.state), "그룹장 + 스위치 꺼짐 = 고를 것 없음")
        val (h2, store2) = make({ mine(row()) })
        assertTrue(store2.photoCardShown(h2.context.serverGate.state), "기준선: 스위치만 켬")
    }

    @Test
    fun lockedDisablesButtonsHiddenStaysPickable(): Unit = runTest {
        val (h, locked) = make({ mine(row(extra = ""","photo_locked":true""")) })
        assertFalse(locked.photoButtonsEnabled(h.context.serverGate.state))
        val (h2, hidden) = make({ mine(row(photo = null, extra = ""","photo_hidden":true""")) })
        assertTrue(hidden.photoButtonsEnabled(h2.context.serverGate.state), "가림은 새 사진을 올릴 수 있다")
        assertNull(hidden.displayPhotoPath)
    }

    // ================================================================ 신고 고르기 · 보내기

    @Test
    fun reportTargetsTable() {
        val p = newPath
        assertEquals(listOf(GroupReportTarget.Name, GroupReportTarget.Photo), GroupReportRules.targets(true, p, true, false))
        assertEquals(listOf(GroupReportTarget.Photo), GroupReportRules.targets(false, p, true, false), "가린 이름 → 사진만")
        assertEquals(listOf(GroupReportTarget.Name), GroupReportRules.targets(true, p, false, false), "문 꺼짐")
        assertEquals(listOf(GroupReportTarget.Name), GroupReportRules.targets(true, "a/$p", true, false), "꼴 틀린 경로")
        assertEquals(listOf(GroupReportTarget.Name), GroupReportRules.targets(true, p, true, true), "내가 올린 사진은 뺀다(기준선: photoMine 만 다름)")
        assertEquals(emptyList(), GroupReportRules.targets(false, null, true, false), "가린 이름 + 사진 없음 = 깃발 없음")
    }

    @Test
    fun settingsReportTargetsFollowRoleAndPhotoMine(): Unit = runTest {
        suspend fun targets(role: String, extra: String = "", photo: String? = newPath, boot: String = photoBoot, admin: Boolean = false): List<GroupReportTarget> {
            val (h, store) = make({ mine(row(role = role, photo = photo, extra = extra, adminManaged = admin)) }, bootstrap = boot)
            return store.reportTargets(h.context.serverGate.state)
        }
        val both = listOf(GroupReportTarget.Name, GroupReportTarget.Photo)
        assertEquals(both, targets("member", ""","photo_mine":false"""), "그룹원이 자기 그룹 사진 신고")
        assertEquals(listOf(GroupReportTarget.Photo), targets("owner", ""","photo_mine":false"""), "그룹장은 이름을 빼고 부그룹장이 올린 사진")
        assertEquals(emptyList(), targets("owner", ""","photo_mine":true"""), "그룹장 + 내 사진 = 줄 없음")
        assertEquals(listOf(GroupReportTarget.Name), targets("member", ""","photo_mine":true"""), "기준선: photoMine 만 다름")
        assertEquals(listOf(GroupReportTarget.Name), targets("member", ""","photo_hidden":true""", photo = null), "가림 = 이름만")
        assertEquals(listOf(GroupReportTarget.Name), targets("member", boot = ServerModeFixtures.withTeamPhoto(ServerModeFixtures.appBootstrapGroup, on = false)))
        assertEquals(both, targets("member", ""","photo_mine":false""", admin = true), "소마도 같다")
    }

    // 없으면: 사진 신고가 이름 신고 종류로 가거나, 대상 그룹이 빠져 운영자가 무엇을 봐야 할지 모른다.
    @Test
    fun settingsReportSendsKindAndTeam(): Unit = runTest {
        var reply: Reply = status("ok")
        val (h, store) = make({ mine(row(role = "member")) }) { r -> if (r.rpcName == "report_target") reply else null }
        assertTrue(store.report("team_photo", ContentReportReason.inappropriate))
        val body = Json.parseToJsonElement(h.calls("report_target").last().bodyText).jsonObject
        assertEquals("team_photo", body["p_kind"]?.jsonPrimitive?.content)
        assertEquals("g-1", body["p_team_id"]?.jsonPrimitive?.content)
        assertFalse("p_ref" in body.keys)
        assertEquals(GroupReportText.done, store.notice)
        assertFalse(store.noticeIsError)
        assertTrue(store.report("team_name", ContentReportReason.inappropriate))
        assertEquals("team_name", Json.parseToJsonElement(h.calls("report_target").last().bodyText).jsonObject["p_kind"]?.jsonPrimitive?.content)
        reply = status("invalid")
        assertFalse(store.report("team_name", ContentReportReason.inappropriate))
        assertEquals(GroupReportText.result("invalid"), store.notice)
        assertTrue(store.noticeIsError)
        h.assertGroupClean()
    }

    @Test
    fun settingsReportSuspendedNeverCalls(): Unit = runTest {
        val boot = ServerModeFixtures.withTeamPhoto(ServerModeFixtures.appBootstrapGroup).replace("\"suspended\":null", "\"suspended\":{\"until\":null,\"reason\":\"시험\"}")
        val (h, store) = make({ mine(row(role = "member")) }, bootstrap = boot)
        assertFalse(store.report("team_photo", ContentReportReason.inappropriate))
        assertEquals(BlockReportText.reportSuspended, store.notice)
        assertEquals(0, h.calls("report_target").size)
    }

    @Test
    fun discoverReportTargetsSkipMyOwnRow(): Unit = runTest {
        val (h, groups) = run {
            val h = StoreHarness(this) { r ->
                when (r.rpcName) {
                    ServerModeFixtures.TEAM_MINE -> mine(row(role = "member"))
                    ServerModeFixtures.APP_BOOTSTRAP -> Reply.Json(photoBoot)
                    else -> null
                }
            }
            h.serverMode = TestServerMode.group
            h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$me","bootstrap":$photoBoot}""")
            val groups = GroupsStore(h.context, h.storeScope)
            h.signIn(me)
            advanceUntilIdle()
            h to groups
        }
        val discover = GroupDiscoverStore(groups)
        val other = PublicGroupItem(teamId = "p-1", name = "남의 그룹", photoPath = newPath)
        assertEquals(listOf(GroupReportTarget.Name, GroupReportTarget.Photo), discover.reportTargets(other, photoGateOpen = true))
        val mineRow = other.copy(teamId = "g-1")
        // 〔아이폰 1.0.24 · 맥 0.4.4 맞춤〕 내 그룹 줄은 깃발이 아예 없다(이름 신고도 — 자기 그룹 신고는 그룹 설정으로만).
        assertEquals(emptyList(), discover.reportTargets(mineRow, photoGateOpen = true), "내 그룹 줄은 깃발 없음(기준선: id 만 다름)")
        assertEquals(emptyList(), discover.reportTargets(mineRow, photoGateOpen = false), "문이 꺼져도 내 그룹 줄은 깃발 없음")
        val hiddenName = other.copy(name = null, nameHidden = true)
        assertEquals(listOf(GroupReportTarget.Photo), discover.reportTargets(hiddenName, photoGateOpen = true))
        assertEquals(emptyList(), discover.reportTargets(hiddenName.copy(photoPath = null), photoGateOpen = true), "가린 이름 + 사진 없음 = 깃발 없음")
        assertEquals(listOf(GroupReportTarget.Name), discover.reportTargets(other, photoGateOpen = false), "문 꺼짐 = 지금 그대로")
        h.assertClean()
    }

    // 세 기기 같은 글자(계약 §8-2-3 — §8-3-1 · §8-3-2 로 덮은 값).
    @Test
    fun photoTextMatchesTheContract() {
        assertEquals("사진 바꾸기", GroupPhotoText.change)
        assertEquals("그룹 사진을 바꿨어요", GroupPhotoText.changed)
        assertEquals("그룹 사진을 지웠어요", GroupPhotoText.removed)
        assertEquals("이 사진은 쓸 수 없어요. 다른 사진을 골라 주세요", GroupPhotoText.unusable)
        assertEquals("그룹장·부그룹장만 바꿀 수 있어요", GroupPhotoText.forbiddenRole)
        assertEquals("운영자가 그룹 사진 바꾸기를 잠갔어요", GroupPhotoText.locked)
        assertEquals("운영자가 그룹 사진을 가렸어요. 새 사진을 올릴 수 있어요", GroupPhotoText.hidden)
        assertEquals("오늘은 그룹 사진을 더 바꿀 수 없어요", GroupPhotoText.rateLimited)
        assertEquals("올리지 못했어요. 다시 시도해 주세요", GroupPhotoText.uploadFailed)
        assertEquals("지우지 못했어요. 다시 시도해 주세요", GroupPhotoText.removeFailed)
        assertEquals("사진을 올리는 중…", GroupPhotoText.progress(GroupPhotoWork.Uploading))
        assertEquals("사진을 지우는 중…", GroupPhotoText.progress(GroupPhotoWork.Removing))
        assertEquals("끌어서 옮기고, 두 손가락으로 크기를 맞춰요", GroupPhotoText.cropHint)
        assertEquals("사진 맞추기, 끌어서 옮기고, 두 손가락으로 크기를 맞춰요", GroupPhotoText.cropAccessibility)
        assertEquals("소마 그룹 사진", GroupPhotoText.iconDescription("소마"))
        assertEquals("무엇을 신고할까요?", GroupPhotoText.reportPickTitle)
        assertEquals("그룹 사진을 신고할까요?", GroupPhotoText.reportPhotoTitle)
    }
}
