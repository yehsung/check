// 〔판 13 · 얼굴 규칙 검토 꼭-1 · 세 기기 공통 판정 J3〕 마작 판 도중 계정을 지운 사람 자리 = 옛 꼴 그대로 흐린 '탈' 이니셜(아잉 캐릭터를 세우지 않는다).
// 기기 확인(에뮬레이터, 창 없이): 조립 셸과 같은 폰 스토어(AssembledStubApp — 소켓 0 · 운영 호출 없음)에 판 값을 직접 넣고 탁자를 가로로 그려 찍는다.
// 먼저 넷이 다 있는 판(기준선 — 상대 캐릭터 셋)을, 다음 seq 로 오른쪽 자리가 탈퇴한 판(상대 캐릭터 둘)을 넣는다. PNG 는 앱 외부 파일 폴더 evidence/.
package com.yehsung.aingcheck.android.screens.games.mahjong

import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.core.stores.mahjong.GamesMahjongText
import com.yehsung.aingcheck.core.stores.mahjong.MahjongActionResponse
import com.yehsung.aingcheck.core.stores.mahjong.MahjongStateApplyOutcome
import com.yehsung.aingcheck.core.stores.mahjong.MahjongStatePayload
import com.yehsung.aingcheck.core.stores.mahjong.applyState
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.ui.components.PortraitSubject
import com.yehsung.aingcheck.ui.games.mahjong.GamesMahjongTableView
import com.yehsung.aingcheck.ui.games.mahjong.MahjongTableTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.theme.AingTheme
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class MahjongDeletedSeatDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    @Test
    fun deletedSeatKeepsTheOldInitialNotACharacter() {
        landscape()
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = true)
        app = a
        val games = a.phone.games
        val mahjong = requireNotNull(games.mahjong) { "마작 스토어가 없다(대결 깃발)" }
        val full = SwiftJson.decode(MahjongActionResponse.Serializer, TABLE).state!!
        instrumentation.runOnMainSync {
            mahjong.timersEnabled = false
            assertEquals(MahjongStateApplyOutcome.applied, mahjong.applyState(full))
        }
        compose.setContent {
            AingTheme(dark = true) {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    GamesMahjongTableView(games, mahjong, "나", "shiba", onRules = {}, onLeaveTable = {})
                }
            }
        }
        compose.waitUntil(20_000) { compose.onAllNodesWithTag(MahjongTableTags.TABLE).fetchSemanticsNodes().isNotEmpty() }
        compose.waitUntil(20_000) { opponents() == 3 }
        settle()
        assertEquals("기준선: 초상 넷(나 포함)", 4, portraits())
        shot("mj-0-everyone-seated")

        instrumentation.runOnMainSync { assertEquals(MahjongStateApplyOutcome.applied, mahjong.applyState(leftAt(full, seat = 1))) }
        compose.waitUntil(20_000) { opponents() == 2 }
        settle()
        assertEquals("탈퇴 자리는 캐릭터를 세우지 않는다(상대 캐릭터 셋 → 둘)", 2, opponents())
        assertEquals("어느 주어로도 캐릭터를 세우지 않는다(초상 넷 → 셋)", 3, portraits())
        val left = compose.onAllNodes(hasText(GamesMahjongText.deletedChip)).fetchSemanticsNodes()
        assertTrue("탈퇴 자리 카드가 보인다", left.isNotEmpty())
        shot("mj-1-left-seat-initial")
    }

    /** 오른쪽 자리([seat])가 판 도중 계정을 지웠다 — 서버가 주는 꼴(user 없음 · deleted 참), 다음 seq. */
    private fun leftAt(p: MahjongStatePayload, seat: Int) = p.copy(
        match = p.match!!.copy(seq = (p.match!!.seq ?: 0) + 1),
        seats = p.seats!!.map { if (it.seatNo == seat) it.copy(user = null, deleted = true) else it },
    )

    private fun portraits() = compose.onAllNodes(
        SemanticsMatcher("캐릭터 초상") { n ->
            (n.config.getOrElseNullable(SemanticsProperties.ContentDescription) { null } ?: emptyList())
                .any { it == PortraitSubject.MINE || it == PortraitSubject.OPPONENT || it == PortraitSubject.PLAYER }
        },
        useUnmergedTree = true,
    ).fetchSemanticsNodes().size

    private fun opponents() = compose.onAllNodes(hasContentDescription(PortraitSubject.OPPONENT), useUnmergedTree = true).fetchSemanticsNodes().size

    /** 판은 가로에서만 선다(세로는 '돌려 주세요' 안내). 시험 Activity 를 가로로 돌리고 실제로 돌 때까지 기다린다. */
    private fun landscape() {
        instrumentation.runOnMainSync { compose.activity.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE }
        repeat(100) {
            instrumentation.waitForIdleSync()
            if (compose.activity.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE) return
            Thread.sleep(100)
        }
        throw AssertionError("가로로 돌지 않았다")
    }

    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(900)
        compose.waitForIdle()
    }

    private fun shot(name: String) {
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        val file = File(dir, "$name.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${file.path}")
        assertTrue(file.length() > 0)
    }

    private companion object {
        /** Tests/checkTests/Fixtures/mahjong-rpc/mahjong_state__turn_mine.json 에서 이름 · 착용값만 바꾸고 사건 꼬리를 뺀 것(내 차례 · 넷이 앉은 판). */
        const val TABLE = """{"state":{"match":{"id":"a8a52c55-1eea-4325-923e-bd415682a3ce","seq":1,"host":{"id":"6a99287b-6ff9-47ee-b336-7ff7b7ad280e","character":null,"avatar_url":null,"display_name":"mjt-6a99287b-6ff9-47ee-b336-7ff7b7ad280e"},"honba":0,"phase":"turn","round":0,"stake":3,"format":"tonpuu","status":"active","base_ms":5000,"hand_no":0,"kyotaku":0,"grace_ms":1000,"extension":false,"is_public":false,"kan_count":0,"turn_seat":0,"wake_seat":1,"created_ms":1793699167234,"end_reason":null,"hand_index":0,"started_ms":1793699167246,"wake_at_ms":1793699173249,"dealer_seat":0,"finished_ms":null,"backup_at_ms":1793699196249,"bank_full_ms":20000,"next_hand_ms":null,"wall_remaining":69,"dora_indicators":[78],"room_expires_ms":1793699767233},"seats":[{"away":false,"user":{"center":null,"user_id":"03bfb832-9c03-492f-b401-2cfe07a8e771","character":"shiba","avatar_url":null,"display_name":"나"},"wind":"E","melds":[],"score":25000,"payout":null,"riichi":false,"deleted":false,"seat_no":0,"discards":[],"is_dealer":true,"final_rank":null,"hand_count":14,"final_score":null},{"away":false,"user":{"center":null,"user_id":"5d419d6e-57a2-4629-8a0d-83b81b16843f","character":null,"avatar_url":null,"display_name":"소라"},"wind":"S","melds":[],"score":25000,"payout":null,"riichi":false,"deleted":false,"seat_no":1,"discards":[],"is_dealer":false,"final_rank":null,"hand_count":13,"final_score":null},{"away":false,"user":{"center":null,"user_id":"6a99287b-6ff9-47ee-b336-7ff7b7ad280e","character":"fox","avatar_url":null,"display_name":"바다"},"wind":"W","melds":[],"score":25000,"payout":null,"riichi":false,"deleted":false,"seat_no":2,"discards":[],"is_dealer":false,"final_rank":null,"hand_count":13,"final_score":null},{"away":false,"user":{"center":null,"user_id":"ee406eca-034e-49e1-979a-e5f8a29f0f9b","character":null,"avatar_url":null,"display_name":"하늘"},"wind":"N","melds":[],"score":25000,"payout":null,"riichi":false,"deleted":false,"seat_no":3,"discards":[],"is_dealer":false,"final_rank":null,"hand_count":13,"final_score":null}],"events":[],"members":[],"my_away":null,"my_hand":[18,31,45,49,54,58,61,86,91,105,106,122,123],"my_seat":0,"my_drawn":124,"my_waits":[],"last_hand":null,"reactions":[],"my_furiten":[],"my_decision":{"seq":1,"kind":"turn","ankan":[],"kakan":[],"tsumo":false,"riichi":[],"bank_ms":20000,"discard":[18,31,45,49,54,58,61,86,91,105,106,122,123,124],"kyuushu":false,"started_ms":1793699167249,"deadline_ms":1793699192249,"decision_seq":1,"not_before_ms":null},"ruby_balance":97,"server_now_ms":1793699167276},"status":"ok"}"""
    }
}
