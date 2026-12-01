// 〔다음 판 · 대표 12-01 "채팅칠때 보내는 사람 프로필 사진도 좀 뜨게해줘 카톡방 참고해봐"〕 증거(에뮬레이터 — 창 없이 띄운 것):
// 그룹 대화방을 스텁 서버(ScreenHarness — group 모드 · 운영 호출 없음)로 채워 카톡 꼴 줄을 밝음 · 어두움으로 찍는다. 얼굴은 셋 갈래가 다 보이게 —
// 올린 사진(가짜 읽개가 그린 그림) · 착용 캐릭터 · 탈퇴한 사람 기본 그림. 이름 · 글은 지어낸 것이다(실제 사용자 아님).
// 〔다음 판 · #d_BsLT4asPOLPq〕 아잉이 이모티콘 말풍선(내 하트 · 아잉팬 기쁨)과 메시지 탭 맨 위 대화방 줄(마지막 글 시각 · 이모티콘 미리보기)도 찍는다.
// 찍기는 UiAutomation.takeScreenshot(화면 전체). PNG 는 앱 외부 파일 폴더 evidence/ 에 두고 호스트가 adb pull 한다(am instrument 로 돌린다).
package com.yehsung.aingcheck.android.screens.groupchat

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Shader
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.screens.groups.TeamChatListSection
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.groupchat.TeamChatRoomScreen
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.session.kit.AvatarPhotoLoader
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
class TeamChatAvatarEvidenceDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    @Test fun lightRoom() = room(dark = false)
    @Test fun darkRoom() = room(dark = true)
    @Test fun lightMessagesList() = list(dark = false)

    /** 메시지 탭 맨 위 대화방 줄 — 마지막 글이 이모티콘(아잉이 하트) · 오늘 13:58 · 안 읽은 3. */
    private fun list(dark: Boolean) {
        val scope = TestScope()
        val (store, _) = stores(scope)
        compose.setContent {
            AingTheme(dark = dark) {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    Column(Modifier.fillMaxSize().background(AingTheme.colors.background).systemBarsPadding()) {
                        Text(
                            "메시지", style = MaterialTheme.typography.headlineMedium.copy(fontWeight = FontWeight.Bold), color = AingTheme.colors.label,
                            modifier = Modifier.padding(start = 20.dp, top = 16.dp, bottom = 8.dp),
                        )
                        TeamChatListSection(store, onOpen = {})
                    }
                }
            }
        }
        pump(scope)
        compose.waitUntil(15_000) { exists(TeamChatTags.roomTime(TEAM)) }
        compose.waitForIdle()
        Thread.sleep(600)
        shot("team-chat-list-${if (dark) "dark" else "light"}")
    }

    /** 스텁 서버 하네스 + 그룹 · 대화방 스토어(로그인까지). */
    private fun stores(scope: TestScope): Pair<TeamChatStore, ScreenHarness> {
        // 픽스처 파일 없음(기기에는 저장소가 없다) — 방이 부르는 것은 override 가 다 답하고, 나머지는 404(접힘)다.
        val h = ScreenHarness(scope, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$ME","bootstrap":${ServerModeFixtures.appBootstrapGroup}}""")
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> TEAM_MINE
                "team_chat_page" -> PAGE
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> UNREAD
                else -> null
            }
        }
        val groups = GroupsStore(h.context, h.storeScope)
        val store = TeamChatStore(h.context, groups, h.storeScope)
        instrumentation.runOnMainSync { h.signIn(ME) }
        pump(scope)
        return store to h
    }

    private fun room(dark: Boolean) {
        val scope = TestScope()
        val (store, _) = stores(scope)
        val art = ScreenArt(AvatarPhotoLoader { url -> fakePhoto(url).asImageBitmap() })
        compose.setContent {
            AingTheme(dark = dark) {
                CompositionLocalProvider(LocalScreenTicking provides false, LocalScreenArt provides art) {
                    // 앱 셸이 하던 몫(상태 표시줄 · 제스처 막대 자리 비우기)을 시험 그릇이 대신한다.
                    Box(Modifier.fillMaxSize().background(AingTheme.colors.background).systemBarsPadding()) {
                        TeamChatRoomScreen(store, TEAM, onBack = {})
                    }
                }
            }
        }
        pump(scope)
        compose.waitUntil(15_000) { exists(TeamChatTags.avatar(11)) && exists(TeamChatTags.sticker(7)) && exists(TeamChatTags.sticker(8)) }
        compose.waitForIdle()
        Thread.sleep(1200) // 얼굴 사진 · 캐릭터 그림이 다 그려지게
        // 화면 판정 몇 개(규칙 시험은 코어 · 데스크톱에 있다 — 여기선 찍은 장면이 그 규칙대로인지만 본다).
        assertEquals(listOf(true, false, false, false, false), (3L..7L).map { exists(TeamChatTags.avatar(it)) })
        assertEquals(listOf(false, true, true, false, true), (3L..7L).map { exists(TeamChatTags.time(it)) })
        shot("team-chat-avatars-${if (dark) "dark" else "light"}")
    }

    private fun pump(scope: TestScope) {
        repeat(6) {
            instrumentation.runOnMainSync { scope.testScheduler.advanceUntilIdle() }
            compose.waitForIdle()
        }
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun shot(name: String) {
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        File(dir, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${File(dir, "$name.png").path}")
    }

    /** 가짜 '올린 사진'(256px — 하늘 · 해 · 언덕). 주소마다 빛깔만 다르다. */
    private fun fakePhoto(url: String): Bitmap {
        val warm = url.contains("mint")
        val side = 256
        val bitmap = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val sky = Paint().apply {
            shader = LinearGradient(
                0f, 0f, 0f, side.toFloat(),
                if (warm) 0xFFFFB38A.toInt() else 0xFF7CC4FF.toInt(), if (warm) 0xFFFFE3B3.toInt() else 0xFFD9F0FF.toInt(), Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRect(0f, 0f, side.toFloat(), side.toFloat(), sky)
        canvas.drawCircle(side * 0.68f, side * 0.36f, side * 0.14f, Paint().apply { isAntiAlias = true; color = if (warm) 0xFFFF7A45.toInt() else 0xFFFFF4C2.toInt() })
        canvas.drawCircle(side * 0.25f, side * 1.05f, side * 0.55f, Paint().apply { isAntiAlias = true; color = if (warm) 0xFF4E9F6A.toInt() else 0xFF3E8E5E.toInt() })
        canvas.drawCircle(side * 0.85f, side * 1.12f, side * 0.5f, Paint().apply { isAntiAlias = true; color = if (warm) 0xFF6DBB82.toInt() else 0xFF5BAA74.toInt() })
        return bitmap
    }

    private companion object {
        const val ME = DemoFixtures.DEMO_USER
        const val TEAM = "team-1"

        val TEAM_MINE =
            """{"status":"ok","mode":"group","teams":[{"team_id":"$TEAM","name":"소마","role":"member","visibility":"public","join_policy":"open",""" +
                """"admin_managed":false,"member_count":80,"member_cap":80,"weekly_goal_hours":40,"joined_at":"2026-12-01T03:00:00+00:00",""" +
                """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0}],"requests_out":[]}"""

        private fun card(id: String, name: String, character: String, photo: String? = null) =
            """{"user_id":"$id","display_name":"$name","avatar_url":${photo?.let { "\"$it\"" } ?: "null"},"character":"$character",""" +
                """"status_message":null,"focus_mode":null,"center":null,"badge":null}"""

        private val MINT = card("a1111111-1111-4111-8111-111111111111", "민트초코", "aing", "https://photos.invalid/mint.jpg")
        private val DAWN = card("b2222222-2222-4222-8222-222222222222", "새벽코더", "fox")
        private val FAN = card("c3333333-3333-4333-8333-333333333333", "아잉팬", "shiba")
        private val RUN = card("d4444444-4444-4444-8444-444444444444", "달리기왕", "robot", "https://photos.invalid/run.jpg")
        private val MYSELF = card(ME, "나", "aing")

        /** KST hh:mm:ss → UTC 글자(KST = UTC+9). */
        private fun at(kst: String): String {
            val (hh, mm, ss) = kst.split(":").map(String::toInt)
            return "2026-12-01T%02d:%02d:%02dZ".format(hh - 9, mm, ss)
        }

        private fun line(id: Long, from: String?, body: String, kst: String, deleted: Boolean = false) =
            """{"message_id":$id,"from":${from ?: "null"},"from_deleted":$deleted,"body":"$body","photo":null,"created_at":"${at(kst)}","hidden":false}"""

        /** 메시지 탭 대화방 줄 재료 — 마지막 글 = 민트초코의 하트 이모티콘 · 데모 시계(2026-09-17 14:05 KST)의 같은 날 13:58 · 안 읽은 3. */
        val UNREAD =
            """{"status":"ok","items":[{"team_id":"$TEAM","unread":3,"last":{"message_id":12,"from_display_name":"민트초코",""" +
                """"preview":"[아잉:하트]","created_at":"2026-09-17T04:58:00Z"}}]}"""

        val PAGE = """{"status":"ok","items":[""" + listOf(
            line(1, MINT, "안녕하세요!", "13:05:01"),
            line(2, MINT, "오늘 저녁 같이 공부하실 분 계세요?", "13:05:20"),
            line(3, DAWN, "저요!", "13:06:02"),
            line(4, DAWN, "센터 3층에 있어요", "13:06:30"),
            line(5, DAWN, "도착하면 말해 주세요", "13:07:10"),
            line(6, MYSELF, "좋아요 금방 갈게요", "13:08:00"),
            line(7, MYSELF, "[아잉:하트]", "13:08:15"),
            line(8, FAN, "[아잉:기쁨]", "13:09:00"),
            line(9, null, "잘 지내요", "13:10:00", deleted = true),
            line(10, MINT, "그럼 7시에 봬요", "13:11:00"),
            line(11, RUN, "저도 갈게요", "13:11:30"),
        ).joinToString(",") + """],"next":null}"""
    }
}
