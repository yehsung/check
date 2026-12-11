// 계약: .claude/group-photo-required-1211/HANDOFF-common.md §1 · §2 · §3 · §6(시험 ①~⑥) · HANDOFF-android-v14.md 2 · 3 — 결재 #d_m5z8s2VhxRtW
// 〔판 14 · 그룹 만들 때 사진 필수〕 만들기 사진 필수 · 만든 뒤 올리기 순서 · 실패해도 그룹은 남고 사진을 든다 · 그룹 화면 띠 네 갈래.
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.assertGroupClean
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.calls
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.make
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.mine
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.status
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class GroupPhotoRequiredStoreTest {
    private val newPath = "0f8fad5b-d9cb-469f-a165-70867728950e.jpg"
    private val storagePrefix = "/storage/v1/object/team-photos/"
    private val jpeg = ByteArray(2_000) { 7 }
    private val photoBoot = ServerModeFixtures.withTeamPhoto(ServerModeFixtures.appBootstrapGroup)

    private fun row(
        id: String,
        role: String = "owner",
        photo: String? = null,
        hidden: Boolean = false,
        locked: Boolean = false,
    ): String =
        """{"team_id":"$id","name":"새벽반","role":"$role","visibility":"public","join_policy":"open","admin_managed":false,""" +
            """"member_count":1,"member_cap":50,"weekly_goal_hours":60,"joined_at":"2026-12-11T00:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,""" +
            """"pending_requests":0,"chat_unread":0,"invite_by_members":false,"photo_path":${photo?.let { "\"$it\"" } ?: "null"},""" +
            """"photo_hidden":$hidden,"photo_locked":$locked,"photo_mine":false}"""

    private val beginOk: Reply get() = Reply.Json("""{"status":"ok","path":"$newPath","expires_at":"2026-12-11T01:00:00Z"}""")
    private val setOk: Reply get() = Reply.Json("""{"status":"ok","team":{"team_id":"g-new","name":"새벽반","photo_path":"$newPath"}}""")

    /** 만들기 시험 판: team_create 가 ok 면 소속에 새 그룹이 들고, set 이 ok 면 그 줄에 사진이 선다. [photoStep] 이 begin · 올리기 · set 을 답한다. */
    private class World {
        var made = false
        var photo: String? = null
    }

    private suspend fun TestScope.world(
        boot: String? = photoBoot,
        photoStep: (World, String) -> Reply?,
    ): Triple<StoreHarness, GroupsStore, World> {
        val w = World()
        val (h, groups) = make(
            bootstrap = boot,
            teamMine = { mine(if (w.made) listOf(row("g-new", photo = w.photo)) else emptyList()) },
            route = { r -> route(w, r, photoStep) },
        )
        advanceUntilIdle()
        return Triple(h, groups, w)
    }

    private fun route(w: World, r: RecordedRequest, photoStep: (World, String) -> Reply?): Reply? = when {
        r.rpcName == "team_create" -> {
            w.made = true
            status("ok", ""","team_id":"g-new","invite_code":"NEWCODE1"""")
        }
        r.rpcName == "team_photo_begin" || r.rpcName == "team_set_photo" -> photoStep(w, r.rpcName!!)
        r.path.startsWith(storagePrefix) -> photoStep(w, "upload")
        else -> null
    }

    private val allOk: (World, String) -> Reply? = { w, step ->
        when (step) {
            "team_photo_begin" -> beginOk
            "upload" -> Reply.Json("{}")
            "team_set_photo" -> {
                w.photo = newPath
                setOk
            }
            else -> null
        }
    }

    private fun StoreHarness.order(): List<String> = server.requests.mapNotNull { r ->
        when {
            r.rpcName in setOf("team_create", "team_photo_begin", "team_set_photo") -> r.rpcName
            r.path.startsWith(storagePrefix) -> "upload"
            else -> null
        }
    }

    // ① ② 없으면: 사진 없이 [만들기]가 켜지거나, 꺼진 단추를 눌렀을 때 흔들림 신호 없이 서버를 부른다.
    @Test
    fun photoIsRequiredBeforeCreatingAndAMissingPressOnlyNudges(): Unit = runTest {
        val (h, groups, _) = world(photoStep = allOk)
        val store = GroupCreateStore(groups, photoPicking = true)
        store.name = "새벽반"
        assertTrue(store.photoRequired, "고르기 길 + 사진 문 = 필수")
        assertTrue(store.photoMissing)
        assertFalse(store.canSubmit, "사진 없으면 [만들기] 꺼짐")
        assertFalse(store.photoMissingShown, "처음엔 빨갛지 않다")

        assertNull(store.submit(), "사진 없이 누르면 부르지 않는다")
        assertEquals(1, store.photoNudge, "한 번 흔들림")
        assertTrue(store.photoMissingShown, "빨간 테 · '그룹 사진을 올려 주세요'")
        store.nudgePhoto()
        assertEquals(2, store.photoNudge, "누를 때마다 다시 흔들린다")
        assertEquals(0, h.calls("team_create").size)

        store.setPhoto(jpeg)
        assertFalse(store.photoMissingShown, "사진을 고르면 원래대로")
        assertTrue(store.canSubmit, "사진 + 이름 = 켜짐")
        store.name = ""
        assertFalse(store.canSubmit, "기준선: 이름이 없으면 사진이 있어도 꺼짐")
        store.nudgePhoto()
        assertEquals(2, store.photoNudge, "사진이 있으면 흔들지 않는다")
        h.assertGroupClean()
    }

    // ③ 없으면: 만든 카드가 사진보다 먼저 서거나, 순서가 create → begin → 올리기 → set 이 아니다.
    @Test
    fun successRunsCreateThenBeginUploadSetAndOnlyThenShowsTheCreatedCard(): Unit = runTest {
        val (h, groups, _) = world(photoStep = allOk)
        val store = GroupCreateStore(groups, photoPicking = true)
        store.name = "새벽반"
        store.setPhoto(jpeg)
        assertNotNull(store.submit()).join()
        advanceUntilIdle()
        assertEquals(listOf("team_create", "team_photo_begin", "upload", "team_set_photo"), h.order())
        assertEquals(jpeg.decodeToString(), h.server.requests.single { it.path.startsWith(storagePrefix) }.bodyText, "고른 JPEG 그대로 올린다")
        assertEquals("g-new", store.created?.teamID)
        assertEquals(newPath, store.created?.photoPath, "만든 카드 표지 = 방금 올린 사진(아이폰 1.0.25 · 맥 0.4.5 와 같다)")
        assertFalse(store.isSubmitting)
        assertNull(groups.heldPhoto("g-new"), "올렸으면 들지 않는다")
        val settings = GroupSettingsStore(groups, "g-new")
        assertEquals(newPath, settings.displayPhotoPath)
        assertNull(settings.photoBand(h.context.serverGate.state), "사진이 있으면 띠 없음")
        h.assertGroupClean()
    }

    // 없으면: 올리는 동안(2~4) [만들기] 자리 진행 표시가 꺼지거나 만든 카드가 먼저 선다.
    @Test
    fun createdCardWaitsForThePhotoUpload(): Unit = runTest {
        val gate = kotlinx.coroutines.CompletableDeferred<Unit>()
        val (h, groups, _) = world(photoStep = { w, step ->
            if (step == "team_photo_begin") Reply.Gate(gate, beginOk) else allOk(w, step)
        })
        val store = GroupCreateStore(groups, photoPicking = true)
        store.name = "새벽반"
        store.setPhoto(jpeg)
        val job = assertNotNull(store.submit())
        // advanceUntilIdle 은 가상 시계를 끝까지 밀어 요청 시간 넘김이 난다 — 지금 시각의 일만 돌린다.
        repeat(20) { runCurrent() }
        assertEquals(listOf("team_create", "team_photo_begin"), h.order(), "기준선: begin 에서 멈췄다")
        assertTrue(store.isSubmitting, "begin 을 기다리는 동안 진행 표시")
        assertNull(store.created, "만든 카드는 올리기가 끝난 뒤")
        assertNull(store.submit(), "두 번 누름 막기")
        gate.complete(Unit)
        job.join()
        advanceUntilIdle()
        assertEquals("g-new", store.created?.teamID)
    }

    // ④ 없으면: 사진 올리기가 실패하면 만들기를 되돌리거나, 고른 사진을 잃어 [다시 올리기]가 고르기부터 다시 시킨다.
    @Test
    fun photoFailureKeepsTheGroupHoldsTheJpegAndRetryUploadsWithoutPicking(): Unit = runTest {
        var fail = true
        val (h, groups, _) = world(photoStep = { w, step ->
            if (fail && step == "team_photo_begin") status("rate_limited", ""","retry_after_seconds":60""") else allOk(w, step)
        })
        val store = GroupCreateStore(groups, photoPicking = true)
        store.name = "새벽반"
        store.setPhoto(jpeg)
        assertNotNull(store.submit()).join()
        advanceUntilIdle()
        assertEquals("g-new", store.created?.teamID, "그룹은 남는다(되돌리지 않는다)")
        assertNull(store.created?.photoPath, "올리기 실패 → 만든 카드 표지는 기본 아잉이(경로 없음)")
        assertEquals(1, h.calls("team_create").size)
        assertContentEquals(jpeg, groups.heldPhoto("g-new"), "고른 JPEG 을 그 그룹 id 로 든다")

        val settings = GroupSettingsStore(groups, "g-new")
        val gateState = h.context.serverGate.state
        assertEquals(GroupPhotoBand.Failed, settings.photoBand(gateState), "② 실패 띠")
        assertEquals("다시 올리기", GroupPhotoBand.Failed.button)

        fail = false
        assertNotNull(settings.retryHeldPhoto()).join()
        advanceUntilIdle()
        assertEquals(listOf("team_create", "team_photo_begin", "team_photo_begin", "upload", "team_set_photo"), h.order(), "고르기 없이 바로 올린다")
        assertNull(groups.heldPhoto("g-new"), "올라가면 버린다")
        assertNull(settings.photoBand(h.context.serverGate.state), "사진이 생기면 띠가 사라진다")
        assertNull(settings.retryHeldPhoto(), "든 사진이 없으면 다시 올리기 없음")
        h.assertGroupClean()
    }

    // ④ 다른 실패들도 같다(연결 · 올리기 500 · set invalid). 없으면: 실패 갈래마다 다르게 굴어 띠가 안 서는 판이 생긴다.
    @Test
    fun anyPhotoStepFailureKeepsTheGroupAndHoldsThePhoto(): Unit = runTest {
        val failures: List<Pair<String, Reply>> = listOf(
            "team_photo_begin" to Reply.Offline,
            "upload" to Reply.Json("""{"statusCode":"500","error":"x"}""", 500),
            "team_set_photo" to status("invalid_photo", ""","reason":"too_large""""),
        )
        for ((at, reply) in failures) {
            val (_, groups, _) = world(photoStep = { w, step -> if (step == at) reply else allOk(w, step) })
            val store = GroupCreateStore(groups, photoPicking = true)
            store.name = "새벽반"
            store.setPhoto(jpeg)
            assertNotNull(store.submit()).join()
            advanceUntilIdle()
            assertEquals("g-new", store.created?.teamID, "$at 실패에도 그룹은 남는다")
            assertNull(store.created?.photoPath, "$at 실패 → 만든 카드 표지는 기본 아잉이")
            assertNotNull(groups.heldPhoto("g-new"), "$at 실패 → 사진을 든다")
        }
    }

    // 없으면: 그 사이 문이 닫혀(not_enabled) 띠 없이 끝나야 할 때 사진을 들어 쓸모없는 [다시 올리기]가 남는다.
    @Test
    fun notEnabledAfterCreateEndsWithoutHoldingOrBand(): Unit = runTest {
        val (h, groups, _) = world(photoStep = { w, step -> if (step == "team_photo_begin") status("not_enabled") else allOk(w, step) })
        val store = GroupCreateStore(groups, photoPicking = true)
        store.name = "새벽반"
        store.setPhoto(jpeg)
        assertNotNull(store.submit()).join()
        advanceUntilIdle()
        assertEquals("g-new", store.created?.teamID, "사진 없이 그룹 화면으로")
        assertNull(groups.heldPhoto("g-new"), "들지 않는다")
        assertFalse(h.context.serverGate.teamPhotoOpen, "이번 로그인 동안 사진 문이 닫힌다")
        assertNull(GroupSettingsStore(groups, "g-new").photoBand(h.context.serverGate.state), "띠도 없다")
    }

    // ⑥ 없으면: 운영이 사진 스위치를 끄면 만들기가 막힌다(사진을 올릴 길이 없는데 필수).
    @Test
    fun closedPhotoDoorCreatesWithoutPhotoAsBefore(): Unit = runTest {
        val (h, groups, _) = world(boot = ServerModeFixtures.appBootstrapGroup, photoStep = allOk)
        assertFalse(h.context.serverGate.teamPhotoOpen, "기준선: 사진 문이 닫힌 판")
        val store = GroupCreateStore(groups, photoPicking = true)
        store.name = "새벽반"
        assertFalse(store.photoRequired, "문이 닫히면 사진 칸 · 필수 없음")
        assertTrue(store.canSubmit)
        assertNotNull(store.submit()).join()
        advanceUntilIdle()
        assertEquals(listOf("team_create"), h.order(), "사진 단계 없음")
        assertEquals("g-new", store.created?.teamID)
        assertNull(GroupSettingsStore(groups, "g-new").photoBand(h.context.serverGate.state), "문이 닫히면 띠 없음")
    }

    // 없으면: 고르기 길이 없는 판(Windows · 시험 기본)에서도 사진이 필수가 돼 만들 수 없다.
    @Test
    fun withoutAPickerNothingChanges(): Unit = runTest {
        val (h, groups, _) = world(photoStep = allOk)
        val store = GroupCreateStore(groups)
        store.name = "새벽반"
        assertTrue(h.context.serverGate.teamPhotoOpen, "기준선: 사진 문은 열려 있다")
        assertFalse(store.photoRequired)
        assertTrue(store.canSubmit)
        assertNotNull(store.submit()).join()
        advanceUntilIdle()
        assertEquals(listOf("team_create"), h.order())
    }

    // ⑤ 없으면: 그룹원에게 띠가 보이거나, 가림 · 잠금 · 사진 있음 갈래가 섞인다.
    @Test
    fun bandShowsOnlyToOwnerOrDeputyWithoutAPhotoInFourKinds(): Unit = runTest {
        suspend fun band(rowJson: String, boot: String = photoBoot): GroupPhotoBand? {
            val (h, groups) = make(bootstrap = boot, teamMine = { mine(listOf(rowJson)) })
            advanceUntilIdle()
            return GroupSettingsStore(groups, "g-1").photoBand(h.context.serverGate.state)
        }
        assertEquals(GroupPhotoBand.Prompt, band(row("g-1")), "① 사진 없음")
        assertEquals(GroupPhotoBand.Prompt, band(row("g-1", role = "deputy")), "부그룹장도")
        assertNull(band(row("g-1", role = "member")), "그룹원에게는 없다")
        assertEquals(GroupPhotoBand.Hidden, band(row("g-1", hidden = true)), "③ 가림")
        assertEquals(GroupPhotoBand.Locked, band(row("g-1", locked = true)), "④ 잠금")
        assertEquals(GroupPhotoBand.Locked, band(row("g-1", hidden = true, locked = true)), "잠금이 가림보다 먼저(맥 0.4.5 와 같은 차례)")
        assertNull(band(row("g-1", photo = newPath)), "사진이 있으면 없다")
        assertNull(band(row("g-1", photo = newPath, locked = true)), "사진이 있으면 잠겨도 없다")
        assertEquals(GroupPhotoBand.Prompt, band(row("g-1", photo = "../x.jpg")), "경로 꼴이 틀리면 사진 없음으로 본다")
        assertNull(band(row("g-1"), boot = ServerModeFixtures.appBootstrapGroup), "사진 문이 닫히면 없다")
    }

    // 없으면: 로그아웃 · 계정 바뀜 뒤에도 앞 계정의 사진을 들고 있다.
    @Test
    fun heldPhotosAreDroppedOnReset(): Unit = runTest {
        val (_, groups) = make()
        groups.holdPhoto("G-1", jpeg)
        assertContentEquals(jpeg, groups.heldPhoto("g-1"), "그룹 id 는 대소문자를 가리지 않는다")
        groups.reset()
        assertNull(groups.heldPhoto("g-1"))
    }

    // 세 기기 같은 글자(공통 §1 · §3 · §7).
    @Test
    fun requiredPhotoTextMatchesTheHandoff() {
        assertEquals("그룹 사진 고르기", GroupPhotoText.createPick)
        assertEquals("그룹 사진 · 눌러서 바꾸기", GroupPhotoText.createPicked)
        assertEquals("그룹 사진, 눌러서 바꾸기", GroupPhotoText.createPickedSpoken)
        assertEquals("그룹 사진을 올려 주세요", GroupPhotoText.createNeedPhoto)
        assertEquals("사진과 이름을 넣으면 만들 수 있어요", GroupPhotoText.createHint)
        assertEquals("그룹 사진을 올려 주세요" to "그룹장·부그룹장에게만 보여요", GroupPhotoBand.Prompt.title to GroupPhotoBand.Prompt.detail)
        assertEquals("그룹 사진을 올리지 못했어요" to "고른 사진을 다시 올릴 수 있어요", GroupPhotoBand.Failed.title to GroupPhotoBand.Failed.detail)
        assertEquals("운영자가 그룹 사진을 가렸어요" to "새 사진을 올릴 수 있어요", GroupPhotoBand.Hidden.title to GroupPhotoBand.Hidden.detail)
        assertEquals("운영자가 그룹 사진 바꾸기를 잠갔어요" to null, GroupPhotoBand.Locked.title to GroupPhotoBand.Locked.detail)
        assertEquals(listOf("올리기", "다시 올리기", "올리기", null), GroupPhotoBand.entries.map { it.button })
        assertEquals(listOf(false, true, false, false), GroupPhotoBand.entries.map { it.isError })
        assertEquals("그룹 사진 없음", GroupPhotoText.noPhotoSpoken)
    }
}
