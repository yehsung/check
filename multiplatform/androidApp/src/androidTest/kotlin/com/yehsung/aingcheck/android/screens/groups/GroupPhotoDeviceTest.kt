// 계약: .claude/group-photo-1206/CONTRACT.md §2 · §3 · §4 · §8-3 · §8-4 · §8-5 · HANDOFF-android 8절 '기기 확인'
// 〔판 13 · 그룹 사진〕 기기 확인(에뮬레이터, 창 없이). 조립 셸(AingShell — 앱과 같은 길)을 그룹 문 + team_photo 스위치가 켜진 기기 스텁 서버(소켓 0)에 잇는다.
// 시스템 사진 고르기는 자동으로 누를 수 없어 결과 등록부(ActivityResultRegistry)를 시험 것으로 바꿔 끼운다 — 고른 결과는 앱 캐시의 시험 그림 파일.
// 그림 받기는 스텁이 받은 바이트를 그대로 푼다(올린 그림 = 보이는 그림). 찍은 PNG 는 앱 외부 파일 폴더 evidence/ 에 둔다(이름 끝 = 화면 크기).
package com.yehsung.aingcheck.android.screens.groups

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Shader
import android.net.Uri
import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.activity.compose.LocalActivityResultRegistryOwner
import androidx.activity.result.ActivityResultRegistry
import androidx.activity.result.ActivityResultRegistryOwner
import androidx.activity.result.contract.ActivityResultContract
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.doubleClick
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pinch
import androidx.core.app.ActivityOptionsCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.android.shell.AingShell
import com.yehsung.aingcheck.android.shell.ShellPhases
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoText
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.ui.screens.groups.GroupManageTags
import com.yehsung.aingcheck.ui.screens.groups.GroupPhotoTags
import com.yehsung.aingcheck.ui.screens.groups.GroupReportTags
import com.yehsung.aingcheck.ui.screens.groups.GroupTags
import com.yehsung.aingcheck.ui.screens.me.MeHomeTags
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.AvatarPhotoLoader
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenArt
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import kotlin.math.abs

@RunWith(AndroidJUnit4::class)
class GroupPhotoDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    /** 화면 크기 꼬리(스크립트가 wm size 를 바꾸고 넘긴다 — 기본 411dp). */
    private val suffix: String get() = InstrumentationRegistry.getArguments().getString("aingcheckShotSuffix") ?: "411dp"

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    // ================================================================ 스텁 상태

    private class Stub {
        @Volatile var photo: String? = null
        @Volatile var role = "owner"
        @Volatile var adminManaged = false
        @Volatile var locked = false
        @Volatile var hidden = false
        @Volatile var photoMine = false
        @Volatile var removeFails = false
        /** 시작(begin)을 이 낱말로 거절한다(null = ok). */
        @Volatile var beginRefusal: String? = null
        @Volatile var visibility = "private"
        @Volatile var issued = 0
        /** 〔판 14 · 사진 필수〕 만들기로 생긴 새 그룹(team_create 뒤에만 내 그룹 목록에 선다) · 그 그룹의 사진. */
        @Volatile var created = false
        @Volatile var newPhoto: String? = null
        fun nextPath(): String = "%08x-0000-4000-8000-%012x.jpg".format(0x0f8fad5b + issued, ++issued)
    }

    private val st = Stub()

    private fun newTeamRow(): String =
        """{"team_id":"$NEW_TEAM","name":"$NEW_NAME","role":"owner","visibility":"public","join_policy":"open","admin_managed":false,"member_count":1,""" +
            """"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-12-11T03:00:00+00:00","prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},""" +
            """"invite":null,"pending_requests":0,"chat_unread":0,"invite_by_members":false,""" +
            """"photo_path":${st.newPhoto?.let { "\"$it\"" } ?: "null"},"photo_hidden":false,"photo_locked":false,"photo_mine":${st.newPhoto != null}},"""

    private fun teamMine(): String =
        """{"status":"ok","mode":"group","teams":[${if (st.created) newTeamRow() else ""}{"team_id":"$TEAM","name":"$NAME","role":"${st.role}","visibility":"${st.visibility}","join_policy":"open",""" +
            """"admin_managed":${st.adminManaged},"member_count":4,"member_cap":${if (st.adminManaged) 200 else 50},"weekly_goal_hours":40,""" +
            """"joined_at":"2026-12-01T03:00:00+00:00","prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},""" +
            """"invite":null,"pending_requests":0,"chat_unread":2,"invite_by_members":false,""" +
            """"photo_path":${st.photo?.let { "\"$it\"" } ?: "null"},"photo_hidden":${st.hidden},"photo_locked":${st.locked},"photo_mine":${st.photoMine}}],"requests_out":[]}"""

    private val otherPhoto = "7d2f3c1a-5b6e-4c7d-9e8f-0a1b2c3d4e5f.jpg"

    private fun publicList(): String =
        """{"status":"ok","items":[""" +
            """{"team_id":"$OTHER","name":"아침 달리기","member_count":12,"join_policy":"open","weekly_goal_hours":30,"created_at":"2026-12-01T00:00:00+00:00","photo_path":"$otherPhoto"},""" +
            """{"team_id":"$TEAM","name":"$NAME","member_count":4,"join_policy":"open","weekly_goal_hours":40,"created_at":"2026-12-01T00:00:00+00:00","photo_path":${st.photo?.let { "\"$it\"" } ?: "null"}}""" +
            """],"next":null}"""

    private val routes: (StubCall) -> Pair<Int, String>? = { call ->
        when {
            call.rpc == ServerModeFixtures.APP_BOOTSTRAP -> 200 to ServerModeFixtures.withTeamPhoto(ServerModeFixtures.appBootstrapGroup)
            call.rpc == ServerModeFixtures.TEAM_MINE -> 200 to teamMine()
            call.rpc == "team_public_list" -> 200 to publicList()
            call.rpc == "team_photo_begin" -> st.beginRefusal?.let { 200 to """{"status":"$it","retry_after_seconds":3600}""" }
                ?: (200 to """{"status":"ok","path":"${st.nextPath()}","expires_at":"2026-12-07T09:00:00Z"}""")
            call.path.startsWith("/storage/v1/object/team-photos/") -> 200 to """{"Key":"${call.path.removePrefix("/storage/v1/object/")}"}"""
            call.rpc == "team_create" -> {
                st.created = true
                200 to """{"status":"ok","team_id":"$NEW_TEAM","invite_code":"NEWCODE1"}"""
            }
            call.rpc == "team_set_photo" && call.field("p_team_id") == NEW_TEAM -> {
                st.newPhoto = call.field("p_path")
                200 to """{"status":"ok","team":{"team_id":"$NEW_TEAM","photo_path":"${st.newPhoto}"}}"""
            }
            call.rpc == "team_set_photo" -> {
                st.photo = call.field("p_path")
                st.hidden = false
                st.photoMine = true
                200 to """{"status":"ok","team":{"team_id":"$TEAM","photo_path":"${st.photo}"}}"""
            }
            call.rpc == "team_remove_photo" ->
                if (st.removeFails) 200 to """{"status":"invalid"}""" else {
                    st.photo = null
                    200 to """{"status":"ok","team":{"team_id":"$TEAM","photo_path":null}}"""
                }
            call.rpc == "report_target" -> 200 to """{"status":"ok","report_id":"r-1"}"""
            else -> null
        }
    }

    // ================================================================ 시험 그림 · 고르기

    /** 1600×1000 시험 그림(하늘 그라데이션 · 해 · 언덕 · 글자) — 자르기 · 흰 여백이 눈에 보이게. */
    private fun pickedFile(): Uri {
        val b = Bitmap.createBitmap(1600, 1000, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        c.drawRect(0f, 0f, 1600f, 1000f, Paint().apply { shader = LinearGradient(0f, 0f, 0f, 1000f, Color.rgb(255, 170, 90), Color.rgb(120, 80, 200), Shader.TileMode.CLAMP) })
        c.drawCircle(560f, 420f, 190f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.rgb(255, 230, 80) })
        c.drawOval(-200f, 700f, 1100f, 1400f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.rgb(70, 160, 90) })
        c.drawOval(700f, 760f, 1900f, 1400f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.rgb(50, 130, 75) })
        c.drawText("새벽", 1000f, 460f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE; textSize = 220f; isFakeBoldText = true })
        val f = File(instrumentation.targetContext.cacheDir, "group-photo-pick.jpg")
        f.outputStream().use { b.compress(Bitmap.CompressFormat.JPEG, 92, it) }
        return Uri.fromFile(f)
    }

    /** 사진 고르기 대신 — 띄우는 즉시 시험 그림 Uri 를 돌려준다. */
    private fun fakePicker(uri: Uri) = object : ActivityResultRegistryOwner {
        override val activityResultRegistry = object : ActivityResultRegistry() {
            override fun <I, O> onLaunch(requestCode: Int, contract: ActivityResultContract<I, O>, input: I, options: ActivityOptionsCompat?) {
                dispatchResult(requestCode, uri)
            }
        }
    }

    // ================================================================ 조립

    private fun signIn(dark: Boolean = false) {
        val loader = AvatarPhotoLoader { url ->
            val path = url.substringAfter("/storage/v1/object/public/team-photos/", "")
            val bytes = app?.server?.storageUploads?.lastOrNull { it.first.endsWith(path) }?.second
                ?: if (path == otherPhoto) otherBytes else null
            bytes?.let { BitmapFactory.decodeByteArray(it, 0, it.size)?.asImageBitmap() }
        }
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = false, extra = routes,
            screenArt = ScreenArt(loader, groupPhotoBase = "https://stub.invalid"))
        app = a
        val picker = fakePicker(pickedFile())
        compose.setContent {
            AingTheme(dark = dark) {
                CompositionLocalProvider(LocalScreenTicking provides false, LocalActivityResultRegistryOwner provides picker) {
                    val phase by a.phone.session.phaseFlow.collectAsState()
                    val flow = remember { a.requests.receiveAsFlow() }
                    AingShell(ShellPhases.of(phase), flow, onVisibleRoute = {}, onAccept = {}, app = a.screens)
                }
            }
        }
        instrumentation.runOnMainSync { a.phone.start() }
        waitFor(SessionTags.LOGIN_SCREEN)
        compose.onNodeWithTag(SessionTags.EMAIL).performTextInput("me@stub.invalid")
        compose.onNodeWithTag(SessionTags.PASSWORD).performTextInput("pw-123456")
        compose.onNodeWithTag(SessionTags.SIGN_IN).performClick()
        waitFor("tab-bar")
        waitFor(NowTags.SCREEN)
    }

    /** 남의 그룹 사진(공개 찾기) — 파랑 바탕에 흰 원. */
    private val otherBytes: ByteArray by lazy {
        val b = Bitmap.createBitmap(384, 384, Bitmap.Config.ARGB_8888)
        Canvas(b).apply {
            drawColor(Color.rgb(40, 110, 220))
            drawCircle(192f, 192f, 110f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE })
        }
        java.io.ByteArrayOutputStream().use { b.compress(Bitmap.CompressFormat.JPEG, 85, it); it.toByteArray() }
    }

    private fun open(route: AingRoute) {
        app!!.requests.trySend(RouteRequest(route, accept = false))
    }

    private fun openSettings() {
        open(AingRoute.Group(TEAM))
        waitFor(GroupManageTags.INFO)
        compose.onNodeWithTag(GroupManageTags.GEAR).performClick()
        waitFor(GroupManageTags.SETTINGS)
    }

    private fun count(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().size
    private fun shows(text: String) = compose.onAllNodesWithText(text, useUnmergedTree = true, substring = true).fetchSemanticsNodes().isNotEmpty()
    private fun waitFor(tag: String) = waitOrShot("tag-$tag") { count(tag) > 0 }
    private fun waitGone(tag: String) = waitOrShot("gone-$tag") { count(tag) == 0 }
    private fun waitText(text: String) = waitOrShot("text") { shows(text) }

    /** 못 기다리면 그 화면을 FAIL- 그림으로 남기고 던진다(무엇이 떠 있었는지 보려고). */
    private fun waitOrShot(what: String, condition: () -> Boolean) {
        try {
            compose.waitUntil(20_000, condition)
        } catch (e: Throwable) {
            runCatching { shot("FAIL-${what.take(40).replace(Regex("[^A-Za-z0-9-]"), "_")}") }
            throw e
        }
    }

    private fun waitPhoto() = waitOrShot("photo") { count(GroupPhotoTags.PHOTO) > 0 }

    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(900)
        compose.waitForIdle()
    }

    private fun shot(name: String) {
        settle()
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        val file = File(dir, "$name-$suffix.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${file.path}")
        assertTrue(file.length() > 0)
    }

    private fun lastUpload(): Bitmap {
        val bytes = app!!.server.storageUploads.last().second
        assertTrue("480KB 이하: ${bytes.size}", bytes.size in 1..480 * 1024)
        return requireNotNull(BitmapFactory.decodeByteArray(bytes, 0, bytes.size))
    }

    private fun near(a: Int, b: Int, tol: Int = 14) =
        abs(Color.red(a) - Color.red(b)) <= tol && abs(Color.green(a) - Color.green(b)) <= tol && abs(Color.blue(a) - Color.blue(b)) <= tol

    private fun scrollTo(tag: String) = compose.onNodeWithTag(tag, useUnmergedTree = true).performScrollTo()

    // ================================================================ 장면 1 · 10 — 그룹장이 바꾸고 모든 자리에 보인다

    @Test
    fun ownerChangesPhotoAndItShowsEverywhere() {
        signIn()
        openSettings()
        waitFor(GroupPhotoTags.CARD)
        scrollTo(GroupPhotoTags.CARD)
        shot("gp-01-settings-before")

        compose.onNodeWithTag(GroupPhotoTags.CHANGE).performClick()
        waitFor(GroupPhotoTags.CROP_AREA)
        // 장면 10: 자르기 영역 읽는 말 · 두 동작(꽉 채우기 · 전체 보이기).
        val area = compose.onNodeWithTag(GroupPhotoTags.CROP_AREA, useUnmergedTree = true).fetchSemanticsNode().config
        assertEquals(listOf(GroupPhotoText.cropAccessibility), area[SemanticsProperties.ContentDescription])
        assertEquals(listOf(GroupPhotoText.cropFill, GroupPhotoText.cropFit), area[androidx.compose.ui.semantics.SemanticsActions.CustomActions].map { it.label })
        shot("gp-02-crop-initial")

        // 창 왼쪽 위 구석에서 두 손가락을 벌린다 — 창 가운데 기준으로 커진다(계약 §8-2-1).
        compose.onNodeWithTag(GroupPhotoTags.CROP_AREA).performTouchInput {
            val w = width.toFloat()
            val h = height.toFloat()
            pinch(Offset(w * 0.22f, h * 0.22f), Offset(w * 0.05f, h * 0.05f), Offset(w * 0.30f, h * 0.30f), Offset(w * 0.47f, h * 0.47f), 500)
        }
        shot("gp-03-crop-zoomed")

        val before = app!!.server.calls.size
        compose.onNodeWithTag(GroupPhotoTags.CROP_DONE).performClick()
        waitText(GroupPhotoText.changed)
        // 〔세 기기 맞춤〕 바뀌면 자르기 화면이 닫힌다(올리는 동안은 열려 있다).
        waitGone(GroupPhotoTags.CROP)
        val order = app!!.server.calls.drop(before).mapNotNull {
            when {
                it.path.startsWith("/storage/v1/object/team-photos/") -> "upload:${it.method}"
                it.rpc in setOf("team_photo_begin", "team_set_photo") -> it.rpc
                else -> null
            }
        }
        assertEquals(listOf("team_photo_begin", "upload:POST", "team_set_photo"), order)
        val up = lastUpload()
        assertEquals(384 to 384, up.width to up.height)
        waitPhoto()
        scrollTo(GroupPhotoTags.CARD)
        shot("gp-04-settings-changed")

        // 그룹 화면: 정보 카드에 사진(위 막대에는 없음 — §8-3-3). 설정에서 뒤로.
        instrumentation.runOnMainSync { compose.activity.onBackPressedDispatcher.onBackPressed() }
        waitGone(GroupManageTags.SETTINGS)
        waitFor(GroupManageTags.INFO)
        // 그룹장이면 큰 표지가 단추라(누르면 바꾸기) 안쪽 PHOTO 태그가 단추 태그에 덮인다 — 단추 태그와 그림으로 잰다.
        waitFor(GroupPhotoTags.INFO_ICON)
        shot("gp-05-group-info")

        // 내 그룹 목록 · 대화방 줄.
        open(AingRoute.Groups)
        waitFor(GroupTags.LIST)
        waitPhoto()
        shot("gp-06-group-list")

        // 지금 탭 카드 · 근무 묶음 머리.
        open(AingRoute.Now)
        waitFor(NowTags.SCREEN)
        waitPhoto()
        shot("gp-07-now")

        // 나 탭 '내 그룹' 줄.
        open(AingRoute.Me)
        waitFor(MeHomeTags.MY_GROUPS)
        scrollTo(MeHomeTags.MY_GROUPS)
        waitPhoto()
        shot("gp-08-me")
    }

    // ================================================================ 장면 2 · 3 · 4 — 전체 보이기 흰 여백 · 뒤로 · [지우기] 없음(판 14)

    @Test
    fun fitLeavesWhiteEdgesBackClosesOnlyCropAndNoRemove() {
        signIn()
        openSettings()
        waitFor(GroupPhotoTags.CARD)
        compose.onNodeWithTag(GroupPhotoTags.CHANGE).performClick()
        waitFor(GroupPhotoTags.CROP_AREA)
        compose.onNodeWithTag(GroupPhotoTags.CROP_AREA).performTouchInput { doubleClick() }
        shot("gp-09-crop-fit")
        compose.onNodeWithTag(GroupPhotoTags.CROP_DONE).performClick()
        waitText(GroupPhotoText.changed)
        val up = lastUpload()
        assertTrue("위 가장자리 흰색: ${Integer.toHexString(up.getPixel(192, 3))}", near(up.getPixel(192, 3), Color.WHITE))
        assertTrue("아래 가장자리 흰색", near(up.getPixel(192, 380), Color.WHITE))
        assertFalse("가운데는 그림(기준선)", near(up.getPixel(192, 192), Color.WHITE))
        waitPhoto()
        scrollTo(GroupPhotoTags.CARD)
        shot("gp-10-settings-fit-result")

        // 장면 3: 자르기에서 뒤로 — 자르기만 닫히고 설정은 남는다(올리기 없음).
        val uploads = app!!.server.storageUploads.size
        compose.onNodeWithTag(GroupPhotoTags.CHANGE).performClick()
        waitFor(GroupPhotoTags.CROP_AREA)
        instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        waitGone(GroupPhotoTags.CROP_AREA)
        assertTrue(count(GroupManageTags.SETTINGS) > 0)
        assertEquals(uploads, app!!.server.storageUploads.size)

        // 장면 4: 〔판 14 · 공통 §4〕 사진이 있어도 [지우기]가 없다(서버 team_remove_photo 는 옛 앱용 그대로 — 새 앱은 부르지 않는다).
        assertFalse(shows("지우기"))
        assertEquals(0, app!!.server.calls.count { it.rpc == "team_remove_photo" })
    }

    // ================================================================ 장면 5 — 소마 두 상태

    @Test
    fun somaFlagOnCardAboveAdminNoteButtonsWork() {
        st.adminManaged = true
        st.photo = null
        signIn()
        openSettings()
        waitFor(GroupPhotoTags.CARD)
        waitFor(GroupManageTags.ADMIN_NOTE)
        assertEquals(0, count(GroupManageTags.MANAGE))
        val card = compose.onNodeWithTag(GroupPhotoTags.CARD, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        val note = compose.onNodeWithTag(GroupManageTags.ADMIN_NOTE, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        assertTrue("칸이 운영자 관리 안내 위", card.bottom <= note.top)
        assertTrue(shows(GroupManageText.adminManagedNote))
        compose.onNodeWithTag(GroupPhotoTags.CHANGE).assertIsEnabled()
        scrollTo(GroupPhotoTags.CARD)
        shot("gp-14-soma-flag-on")
        compose.onNodeWithTag(GroupPhotoTags.CHANGE).performClick()
        waitFor(GroupPhotoTags.CROP_AREA)
        compose.onNodeWithTag(GroupPhotoTags.CROP_DONE).performClick()
        waitText(GroupPhotoText.changed)
        waitPhoto()
        assertFalse("〔판 14〕 [지우기] 없음", shows("지우기"))
    }

    @Test
    fun somaFlagOffLooksLikeAnyOtherGroup() {
        st.adminManaged = false
        st.role = "deputy"
        signIn()
        openSettings()
        waitFor(GroupPhotoTags.CARD)
        waitFor(GroupManageTags.MANAGE)
        assertEquals(0, count(GroupManageTags.ADMIN_NOTE))
        val card = compose.onNodeWithTag(GroupPhotoTags.CARD, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        val manage = compose.onNodeWithTag(GroupManageTags.MANAGE, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        assertTrue("'그룹 관리' 칸이 사진 칸 아래", card.bottom <= manage.top)
        scrollTo(GroupPhotoTags.CARD)
        shot("gp-15-soma-flag-off-deputy")
        compose.onNodeWithTag(GroupPhotoTags.CHANGE).performClick()
        waitFor(GroupPhotoTags.CROP_AREA)
        compose.onNodeWithTag(GroupPhotoTags.CROP_DONE).performClick()
        waitText(GroupPhotoText.changed)
    }

    // ================================================================ 장면 6 — 잠금 · 가림

    // ================================================================ 장면 11 · 12 — 하루 한도는 자르기 화면에 남고, 서버가 닫으면 입구가 사라진다(아이폰 1.0.24 · 맥 0.4.4 맞춤)

    @Test
    fun rateLimitStaysInCropServerClosedShutsTheDoor() {
        signIn()
        openSettings()
        waitFor(GroupPhotoTags.CARD)
        compose.onNodeWithTag(GroupPhotoTags.CHANGE).performClick()
        waitFor(GroupPhotoTags.CROP_AREA)

        st.beginRefusal = "rate_limited"
        compose.onNodeWithTag(GroupPhotoTags.CROP_DONE).performClick()
        waitFor(GroupPhotoTags.CROP_NOTICE)
        assertTrue(shows(GroupPhotoText.rateLimited))
        assertEquals("하루 한도면 자르기 화면이 남는다", 1, count(GroupPhotoTags.CROP))
        shot("gp-27-crop-rate-limited")

        // 기준선과 한 칸만 다르다: 같은 화면에서 서버가 사진 함수를 닫았다(not_enabled).
        st.beginRefusal = "not_enabled"
        compose.onNodeWithTag(GroupPhotoTags.CROP_DONE).performClick()
        waitGone(GroupPhotoTags.CROP)
        waitGone(GroupPhotoTags.CARD)
        waitText(GroupPhotoText.uploadFailed)
        shot("gp-28-server-closed")
        val begins = app!!.server.calls.count { it.rpc == "team_photo_begin" }
        assertEquals("시작은 두 번만(닫힌 뒤 더 부르지 않는다)", 2, begins)
    }

    @Test
    fun lockedGuide() {
        st.locked = true
        st.photo = "0a0a0a0a-0000-4000-8000-000000000001.jpg"
        signIn()
        openSettings()
        waitFor(GroupPhotoTags.GUIDE)
        assertTrue(shows(GroupPhotoText.locked))
        scrollTo(GroupPhotoTags.CARD)
        shot("gp-16-locked")
    }

    @Test
    fun hiddenGuide() {
        st.hidden = true
        st.photo = null
        signIn()
        openSettings()
        compose.waitUntil(20_000) { shows(GroupPhotoText.hidden) }
        compose.onNodeWithTag(GroupPhotoTags.CHANGE).assertIsEnabled()
        assertFalse("〔판 14〕 [지우기] 없음", shows("지우기"))
        scrollTo(GroupPhotoTags.CARD)
        shot("gp-17-hidden")
    }

    // ================================================================ 장면 7 — 신고(공개 찾기 · 그룹원 설정 줄)

    @Test
    fun memberReportsPhotoFromDiscoverAndSettings() {
        st.role = "member"
        st.visibility = "public"
        st.photo = "0b0b0b0b-0000-4000-8000-000000000002.jpg"
        st.photoMine = false
        signIn()
        open(AingRoute.Groups)
        waitFor(GroupTags.FIND)
        compose.onNodeWithTag(GroupTags.FIND).performClick()
        waitFor(GroupTags.report(OTHER))
        waitPhoto()
        shot("gp-18-discover")
        compose.onNodeWithTag(GroupTags.report(OTHER)).performClick()
        waitFor(GroupReportTags.TARGET_SHEET)
        shot("gp-19-discover-pick")
        compose.onNodeWithTag(GroupReportTags.TARGET_PHOTO).performClick()
        waitText(GroupPhotoText.reportPhotoTitle)
        compose.onNodeWithTag(GroupReportTags.reason("inappropriate")).performClick()
        shot("gp-20-discover-photo-sheet")
        compose.onNodeWithTag(GroupReportTags.SUBMIT).performClick()
        compose.waitUntil(20_000) { app!!.server.rpcCalls("report_target").isNotEmpty() }
        val body = Json.parseToJsonElement(app!!.server.rpcCalls("report_target").last().body).jsonObject
        assertEquals("team_photo", body["p_kind"]?.jsonPrimitive?.content)
        assertEquals(OTHER, body["p_team_id"]?.jsonPrimitive?.content)
        assertFalse("p_ref" in body.keys)

        // 같은 계정의 공개 찾기 내 그룹 줄에는 깃발이 없다(계약 §8-7-1 · 아이폰 1.0.24 · 맥 0.4.4 와 같음 — 자기 그룹 신고는 그룹 설정으로만).
        compose.waitUntil(20_000) { count(GroupReportTags.SHEET) == 0 && count(GroupReportTags.TARGET_SHEET) == 0 }
        assertTrue("시험 조립: 내 그룹 줄이 목록에 있다", count(GroupTags.row(TEAM)) > 0 || shows(NAME))
        assertEquals(0, count(GroupTags.report(TEAM)))

        // 그룹원: 그룹 설정 맨 아래 [이 그룹 신고] → 고르기 → 그룹 사진 → 보냄(§8-5-2).
        openSettings()
        waitFor(GroupManageTags.ROW_REPORT)
        scrollTo(GroupManageTags.ROW_REPORT)
        shot("gp-21-member-settings-report-row")
        compose.onNodeWithTag(GroupManageTags.ROW_REPORT).performClick()
        waitFor(GroupReportTags.TARGET_SHEET)
        compose.onNodeWithTag(GroupReportTags.TARGET_PHOTO).performClick()
        waitText(GroupPhotoText.reportPhotoTitle)
        compose.onNodeWithTag(GroupReportTags.reason("inappropriate")).performClick()
        val sent = app!!.server.rpcCalls("report_target").size
        compose.onNodeWithTag(GroupReportTags.SUBMIT).performClick()
        compose.waitUntil(20_000) { app!!.server.rpcCalls("report_target").size > sent }
        val body2 = Json.parseToJsonElement(app!!.server.rpcCalls("report_target").last().body).jsonObject
        assertEquals("team_photo", body2["p_kind"]?.jsonPrimitive?.content)
        assertEquals(TEAM, body2["p_team_id"]?.jsonPrimitive?.content)
        shot("gp-22-member-settings-reported")
    }

    // ================================================================ 장면 8 · 9 — 큰 글자(스크립트가 font_scale 을 바꿔 돌린다) · 어두운 화면

    @Test
    fun cardAndCropFitOnScreen() {
        st.photo = null
        signIn()
        openSettings()
        waitFor(GroupPhotoTags.CARD)
        scrollTo(GroupPhotoTags.CARD)
        val root = compose.onAllNodesWithTag(GroupManageTags.SETTINGS, useUnmergedTree = true).fetchSemanticsNodes().first().boundsInRoot
        val change = compose.onNodeWithTag(GroupPhotoTags.CHANGE, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        assertTrue("[사진 바꾸기]가 화면 안: $change in $root", change.right <= root.right + 1f && change.width > 0f)
        shot("gp-23-card")
        compose.onNodeWithTag(GroupPhotoTags.CHANGE).performClick()
        waitFor(GroupPhotoTags.CROP_DONE)
        val done = compose.onNodeWithTag(GroupPhotoTags.CROP_DONE, useUnmergedTree = true).fetchSemanticsNode().boundsInWindow
        val metrics = instrumentation.targetContext.resources.displayMetrics
        assertTrue("[완료]가 화면 안: $done (${metrics.widthPixels}×${metrics.heightPixels})", done.bottom <= metrics.heightPixels && done.right <= metrics.widthPixels)
        shot("gp-24-crop")
    }

    @Test
    fun darkCardAndCrop() {
        st.photo = null
        signIn(dark = true)
        openSettings()
        waitFor(GroupPhotoTags.CARD)
        compose.onNodeWithTag(GroupPhotoTags.CHANGE).performClick()
        waitFor(GroupPhotoTags.CROP_AREA)
        compose.onNodeWithTag(GroupPhotoTags.CROP_DONE).performClick()
        waitText(GroupPhotoText.changed)
        waitPhoto()
        scrollTo(GroupPhotoTags.CARD)
        shot("gp-25-dark-card")
        open(AingRoute.Groups)
        waitFor(GroupTags.LIST)
        waitPhoto()
        shot("gp-26-dark-list")
    }

    // ================================================================ 판 14 · 만들 때 사진 필수(공통 §6 ① ② ③ ④ — HANDOFF-common.md)

    /** 사진 칸이 읽히는 말(칸 아래 글은 같은 말이라 읽기에서 숨긴다). */
    private fun slotSays(): String =
        compose.onNodeWithTag(GroupTags.PHOTO_SLOT, useUnmergedTree = true).fetchSemanticsNode()
            .config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString().orEmpty()

    private fun order(from: Int): List<String> = app!!.server.calls.drop(from).mapNotNull {
        when {
            it.path.startsWith("/storage/v1/object/team-photos/") -> "upload:${it.method}"
            it.rpc in setOf("team_create", "team_photo_begin", "team_set_photo") -> it.rpc
            else -> null
        }
    }

    // 없으면: 사진 없이 만들어지거나 · 고른 사진이 만들기 전에 올라가거나 · 올리기 실패가 그룹을 지우거나 · [다시 올리기]가 고르기부터 시킨다.
    @Test
    fun createNeedsAPhotoUploadsAfterCreateAndAFailureKeepsTheGroupWithARetryBand() {
        st.beginRefusal = "rate_limited"
        signIn()
        open(AingRoute.Groups)
        waitFor(GroupTags.LIST)
        scrollTo(GroupTags.CREATE)
        compose.onNodeWithTag(GroupTags.CREATE).performClick()
        waitFor(GroupTags.PHOTO_SLOT)
        compose.onNodeWithTag(GroupTags.NAME).performTextInput(NEW_NAME)
        assertEquals(GroupPhotoText.createPick, slotSays())

        // ① 사진 없으면 [만들기] 꺼짐 · 누르면 빨간 글(서버를 부르지 않는다).
        compose.onNodeWithTag(GroupTags.SUBMIT).assertIsNotEnabled()
        compose.onNodeWithTag(GroupTags.SUBMIT_NUDGE).performClick()
        waitOrShot("nudge") { slotSays() == GroupPhotoText.createNeedPhoto }
        assertEquals(0, app!!.server.calls.count { it.rpc == "team_create" })
        shot("gp-30-create-nudge")

        // ② 칸 → 고르기 → 자르기 [완료] → 칸에 미리보기 · [만들기] 켜짐(아직 올리지 않는다 — 그룹 id 가 없다).
        compose.onNodeWithTag(GroupTags.PHOTO_SLOT).performClick()
        waitFor(GroupPhotoTags.CROP_AREA)
        compose.onNodeWithTag(GroupPhotoTags.CROP_DONE).performClick()
        waitGone(GroupPhotoTags.CROP)
        waitOrShot("picked") { slotSays() == GroupPhotoText.createPickedSpoken }
        assertEquals(0, app!!.server.calls.count { it.rpc == "team_photo_begin" || it.path.startsWith("/storage/v1/object/team-photos/") })
        compose.onNodeWithTag(GroupTags.SUBMIT).assertIsEnabled()
        shot("gp-31-create-picked")

        // ③ ④ create → begin(거절) → 그룹은 남고 만든 카드 → 그룹 화면 실패 띠.
        val before = app!!.server.calls.size
        compose.onNodeWithTag(GroupTags.SUBMIT).performClick()
        waitFor(GroupTags.CREATED)
        assertEquals(listOf("team_create", "team_photo_begin"), order(before))
        compose.onNodeWithTag(GroupTags.OPEN_GROUP).performClick()
        waitFor(GroupManageTags.INFO)
        waitFor(GroupTags.PHOTO_BAND)
        assertTrue(shows(GroupPhotoText.bandFailedTitle))
        shot("gp-32-band-failed")

        // [다시 올리기] = 고르기 없이 든 사진으로 begin → 올리기 → set · 사진이 생기면 띠가 사라진다.
        st.beginRefusal = null
        val retry = app!!.server.calls.size
        compose.onNodeWithTag(GroupTags.PHOTO_BAND_BUTTON).performClick()
        waitGone(GroupTags.PHOTO_BAND)
        assertEquals(listOf("team_photo_begin", "upload:POST", "team_set_photo"), order(retry))
        val up = lastUpload()
        assertEquals(384 to 384, up.width to up.height)
        waitFor(GroupPhotoTags.INFO_ICON)
        shot("gp-33-band-gone")
    }

    private companion object {
        const val TEAM = "d0000000-0000-4000-8000-000000007ea1"
        const val OTHER = "d0000000-0000-4000-8000-000000007eb2"
        const val NAME = "새벽 커피단"
        const val NEW_TEAM = "d0000000-0000-4000-8000-000000007ec3"
        const val NEW_NAME = "한밤 라면단"
    }
}
