// 계약: .claude/group-photo-1206/CONTRACT.md §8-3-1 · 아이폰 1.0.24 결과 RESULT-group-photo-B-ios-1207.md §1 · §2 · 맥 group-photo-edit-mac-result-1207.md 차이 #1 · #2
// 〔판 13 · 그룹 사진 — 세 기기 맞춤〕 올리기가 끝난 꼴(자르기 화면을 닫을지)과 '서버가 닫음 → 이번 로그인 동안 입구 닫기'.
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.rules.text.GroupReportTarget
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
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
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class GroupPhotoEndTest {
    private val me = StoreHarness.ME
    private val oldPath = "11111111-1111-4111-8111-111111111111.jpg"
    private val newPath = "0f8fad5b-d9cb-469f-a165-70867728950e.jpg"
    private val storagePrefix = "/storage/v1/object/team-photos/"
    private val jpeg = ByteArray(2_000) { 3 }

    private fun row(role: String = "owner", photo: String? = oldPath): String =
        """{"team_id":"g-1","name":"새벽반","role":"$role","visibility":"private","join_policy":"open","admin_managed":false,""" +
            """"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-11-01T00:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,""" +
            """"pending_requests":0,"chat_unread":0,"invite_by_members":false,"photo_path":${photo?.let { "\"$it\"" } ?: "null"},""" +
            """"photo_hidden":false,"photo_locked":false,"photo_mine":false}"""

    private fun mine(): Reply = Reply.Json("""{"status":"ok","mode":"group","teams":[${row()}],"requests_out":[]}""")
    private fun status(s: String, extra: String = ""): Reply = Reply.Json("""{"status":"$s"$extra}""")
    private val beginOk: Reply get() = Reply.Json("""{"status":"ok","path":"$newPath","expires_at":"2026-12-07T01:00:00Z"}""")
    private val setOk: Reply get() = Reply.Json("""{"status":"ok","team":{"team_id":"g-1","name":"새벽반","photo_path":"$newPath"}}""")
    private val photoBoot = ServerModeFixtures.withTeamPhoto(ServerModeFixtures.appBootstrapGroup)

    private suspend fun TestScope.make(extra: (RecordedRequest) -> Reply?): Pair<StoreHarness, GroupSettingsStore> {
        val h = StoreHarness(this) { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> mine()
                ServerModeFixtures.APP_BOOTSTRAP -> Reply.Json(photoBoot)
                else -> extra(r)
            }
        }
        h.serverMode = TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$me","bootstrap":$photoBoot}""")
        val groups = GroupsStore(h.context, h.storeScope)
        h.signIn(me)
        advanceUntilIdle()
        return h to GroupSettingsStore(groups, "g-1")
    }

    /** 올리기 한 번의 끝(onEnd 로 받은 값) · 그 뒤 한 줄 · 사진 문. */
    private data class Outcome(val end: GroupPhotoUploadEnd?, val notice: String?, val doorOpen: Boolean, val cardShown: Boolean)

    private suspend fun TestScope.upload(encode: ByteArray? = jpeg, extra: (RecordedRequest) -> Reply?): Outcome {
        val (h, store) = make(extra)
        assertTrue(h.context.serverGate.teamPhotoOpen, "시험 조립: 사진 문이 열려 있다")
        var end: GroupPhotoUploadEnd? = null
        val job = assertNotNull(store.uploadPhoto(onEnd = { end = it }) { encode })
        job.join()
        advanceUntilIdle()
        val gate = h.context.serverGate.state
        return Outcome(end, store.photoNotice, gate.teamPhotoOpen, store.photoCardShown(gate))
    }

    private fun path(r: RecordedRequest, reply: (String) -> Reply?): Reply? = when {
        r.rpcName != null -> reply(r.rpcName!!)
        r.path.startsWith(storagePrefix) -> reply("upload")
        else -> null
    }

    // 없으면: 바뀐 뒤에도 자르기 화면이 남거나(아이폰 · 맥은 닫는다), 다시 할 수 있는 실패에 화면이 닫혀 자른 자리를 잃는다(아이폰 · 맥은 남긴다).
    @Test
    fun uploadEndTellsTheCropScreenWhetherToStay(): Unit = runTest {
        val ok = upload { r -> path(r) { when (it) { "team_photo_begin" -> beginOk; "upload" -> Reply.Json("{}"); "team_set_photo" -> setOk; else -> null } } }
        assertEquals(GroupPhotoUploadEnd.Changed, ok.end, "바뀜 = 닫음")
        assertEquals(GroupPhotoText.changed, ok.notice)

        val storage = upload { r -> path(r) { when (it) { "team_photo_begin" -> beginOk; "upload" -> Reply.Json("""{"statusCode":"500","error":"x"}""", 500); else -> null } } }
        assertEquals(GroupPhotoUploadEnd.Retry, storage.end, "올리기 실패 = 남음(다시 [완료])")
        assertEquals(GroupPhotoText.uploadFailed, storage.notice)
        assertTrue(storage.doorOpen, "올리기 실패는 문을 닫지 않는다")

        val limited = upload { r -> path(r) { if (it == "team_photo_begin") status("rate_limited", ""","retry_after_seconds":3600""") else null } }
        assertEquals(GroupPhotoUploadEnd.Retry, limited.end, "하루 한도 = 남음(화면 안 한 줄)")
        assertEquals(GroupPhotoText.rateLimited, limited.notice)
        assertTrue(limited.doorOpen)

        val badEncode = upload(encode = null) { null }
        assertEquals(GroupPhotoUploadEnd.Retry, badEncode.end, "굽기 실패 = 남음")
        assertEquals(GroupPhotoText.uploadFailed, badEncode.notice)

        val locked = upload { r -> path(r) { if (it == "team_photo_begin") status("forbidden", ""","reason":"photo_locked"""") else null } }
        assertEquals(GroupPhotoUploadEnd.Closed, locked.end, "잠김 = 닫음")
        assertEquals(GroupPhotoText.locked, locked.notice)
        assertTrue(locked.doorOpen, "잠김은 서버가 닫은 것이 아니다(칸은 남고 단추만 꺼진다)")

        val role = upload { r -> path(r) { if (it == "team_photo_begin") status("forbidden", ""","reason":"role"""") else null } }
        assertEquals(GroupPhotoUploadEnd.Closed, role.end, "역할 거절 = 닫음")
        assertEquals(GroupPhotoText.forbiddenRole, role.notice)
    }

    // 없으면: [완료] 뒤 사진을 굽는 사이 다른 사람이 로그인하면, 앞 사람이 고른 사진이 다음 사람의 이름으로 올라간다.
    @Test
    fun aPhotoStillBeingEncodedIsDroppedWhenSomeoneElseSignsIn(): Unit = runTest {
        for (changes in listOf(false, true)) {
            var begins = 0
            val (h, store) = make { r -> path(r) { when (it) { "team_photo_begin" -> { begins += 1; beginOk }; "upload" -> Reply.Json("{}"); "team_set_photo" -> setOk; else -> null } } }
            val baked = kotlinx.coroutines.CompletableDeferred<ByteArray>()
            var end: GroupPhotoUploadEnd? = null
            assertNotNull(store.uploadPhoto(onEnd = { end = it }) { baked.await() })
            advanceUntilIdle()
            if (changes) {
                h.signInAs("22222222-0000-4000-8000-000000000002")
            }
            baked.complete(jpeg)
            advanceUntilIdle()
            assertEquals(if (changes) 0 else 1, begins, "로그인 바뀜=$changes")
            assertEquals(if (changes) GroupPhotoUploadEnd.Closed else GroupPhotoUploadEnd.Changed, end)
        }
    }

    // 없으면: 앱이 문을 열린 것으로 읽었는데 서버가 사진 함수를 닫으면(스위치를 다시 끔 · 함수 없음) 그룹장이 누를 때마다 같은 실패를 본다(#d_7oTkpPLM8cQ6).
    // 기준선: 같은 자리에 다른 낱말(rate_limited · 연결 실패)은 문을 닫지 않는다.
    @Test
    fun serverClosedShutsThePhotoDoorForThisLogin(): Unit = runTest {
        val notEnabled = upload { r -> path(r) { if (it == "team_photo_begin") status("not_enabled") else null } }
        assertEquals(GroupPhotoUploadEnd.Closed, notEnabled.end)
        assertEquals(GroupPhotoText.uploadFailed, notEnabled.notice, "한 줄은 지금 '올리지 못했어요…' 그대로")
        assertFalse(notEnabled.doorOpen, "이번 로그인 동안 입구를 닫는다")
        assertFalse(notEnabled.cardShown, "사진 칸도 사라진다")

        val missing = upload { r -> path(r) { if (it == "team_photo_begin") Reply.missingFunction else null } }
        assertEquals(GroupPhotoUploadEnd.Closed, missing.end, "함수 없음도 닫음")
        assertFalse(missing.doorOpen)

        val unauthorized = upload { r -> path(r) { if (it == "team_photo_begin") status("unauthorized") else null } }
        assertFalse(unauthorized.doorOpen, "올리기의 unauthorized 도 닫음(아이폰 · 맥과 같음)")

        val setNotEnabled = upload { r -> path(r) { when (it) { "team_photo_begin" -> beginOk; "upload" -> Reply.Json("{}"); "team_set_photo" -> status("not_enabled"); else -> null } } }
        assertFalse(setNotEnabled.doorOpen, "걸기(set)에서 닫혀도 같다")

        val offline = upload { r -> path(r) { if (it == "team_photo_begin") Reply.Offline else null } }
        assertTrue(offline.doorOpen, "기준선: 연결 실패는 문을 닫지 않는다")
        assertEquals(GroupPhotoUploadEnd.Retry, offline.end)
    }

    // 없으면: 서버가 닫은 뒤에도 그룹원 신고 고르기에 [그룹 사진]이 남아 서버에 not_enabled 를 또 부른다.
    @Test
    fun serverClosedDropsThePhotoReportTargetToo(): Unit = runTest {
        // 〔판 14〕 [지우기]를 뺐다 — 서버가 닫는 길은 올리기(begin not_enabled) 하나다.
        val (h, store) = make { r -> if (r.rpcName == "team_photo_begin") status("not_enabled") else null }
        val before = store.reportTargets(h.context.serverGate.state)
        assertEquals(listOf(GroupReportTarget.Photo), before, "기준선: 그룹장 · 남이 올린 사진 — [그룹 사진]만")
        assertNotNull(store.uploadPhoto { jpeg }).join()
        advanceUntilIdle()
        assertFalse(GroupReportTarget.Photo in store.reportTargets(h.context.serverGate.state))
    }
}
