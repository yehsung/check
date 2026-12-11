// 원본: Sources/CheckMobileKit/Me/MeFeedbackView.swift · MeProfileView.swift · MeCharacterViews.swift:383-684 · MeBlockedPeopleView.swift @ 3bd04bd
//
// 나 탭 하위 화면의 누름이 제 길로 가는지 데모 픽스처 스텁 서버(ScreenHarness — 요청을 기록한다)로 잰다(java.awt.headless=true).
// 스토어의 일은 시험 스케줄러에서 돈다 — 누른 뒤 advanceUntilIdle 로 돌리고, 서버에 나간 요청(경로 · 본문)과 화면에 남은 글자를 본다.
// 기준선(다른 입력): 빈 초안의 [보내기] · 확인을 취소한 [차단 해제] · 안 가진 캐릭터 누름은 요청을 보내지 않는다.
package com.yehsung.aingcheck.ui.screens.me

import com.yehsung.aingcheck.core.stores.me.MeCharacterName
import com.yehsung.aingcheck.core.stores.me.equippedCharacterID
import com.yehsung.aingcheck.core.stores.me.feedbackDidDisappear
import com.yehsung.aingcheck.core.stores.me.feedbackDidAppear
import com.yehsung.aingcheck.core.stores.me.attachFeedbackShots
import com.yehsung.aingcheck.core.stores.me.followUpDraft
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScenes
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.blockedAtLine
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.FeedbackText
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.assertTextEquals
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.ui.screens.settingscommon.AppearanceStore
import com.yehsung.aingcheck.ui.screens.settingscommon.BlockedPeopleScreen
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenMemoryPrefs
import com.yehsung.aingcheck.ui.screens.settingscommon.SettingsActions
import com.yehsung.aingcheck.ui.screens.settingscommon.SettingsScreen
import com.yehsung.aingcheck.ui.screens.settingscommon.SettingsTags
import com.yehsung.aingcheck.ui.screens.settingscommon.BlockedPeopleTags
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenTestCollation
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class MeSubScreensInteractionDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun ComposeUiTest.show(content: @Composable () -> Unit) {
        setContent { ScreenScene(false, art, Modifier) { Box(Modifier.size(380.dp, 900.dp)) { content() } } }
    }

    private fun TestScope.signedIn(override: (com.yehsung.aingcheck.testkit.mock.RecordedRequest) -> String? = { null }): ScreenHarness {
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.me), scenario = "me", override = override)
        h.signIn()
        return h
    }

    private fun ScreenHarness.calls(path: String): Int = requests.count { it.path == path }

    @Test
    fun feedbackSendsOnlyWithTextThenClearsTheDraft() = runTest {
        val h = signedIn()
        advanceUntilIdle()
        val store = h.meStore()
        runComposeUiTest {
            show { FeedbackScreen(store, h.storeScope) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            // 데모 목록 세 줄이 선다(접힌 줄엔 버전이 없다 → 누르면 펼쳐 버전 줄).
            val row = "d0000000-0000-4000-8000-00000000fb02"
            onNodeWithTag(FeedbackTags.LIST).performScrollToNode(hasTestTag(FeedbackTags.row(row)))
            onNodeWithText("0.3.31 (84) · 15.6.1", substring = true).assertDoesNotExist()
            onNodeWithTag(FeedbackTags.row(row)).performClick()
            waitForIdle()
            onNodeWithText("0.3.31 (84) · 15.6.1", substring = true).assertExists()

            // 기준선: 빈 초안은 못 보낸다.
            onNodeWithTag(FeedbackTags.LIST).performScrollToNode(hasTestTag(FeedbackTags.SEND))
            onNodeWithTag(FeedbackTags.SEND).assertIsNotEnabled()
            assertEquals(0, h.calls("/rest/v1/rpc/submit_feedback"))
            onNodeWithTag(FeedbackTags.EDITOR).performTextInput("위젯이 안 보여요")
            waitForIdle()
            onNodeWithText("9/1000").assertExists()
            onNodeWithTag(FeedbackTags.SEND).assertIsEnabled().performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(1, h.calls("/rest/v1/rpc/submit_feedback"))
            val body = h.requests.last { it.path == "/rest/v1/rpc/submit_feedback" }.bodyText
            assertTrue("위젯이 안 보여요" in body && "\"p_app_version\":\"Android 0.1.0 (1)\"" in body, "보낸 본문 · 앱 버전: $body")
            assertEquals("", store.feedbackDraft, "보낸 뒤에만 초안을 비운다")
            onNodeWithText(FeedbackText.sendSuccess).assertExists()
        }
    }

    /** 〔판 14 · B49〕 내 제보 목록은 사람 글만 — 기계가 붙인 진단 줄(표식 뒤)은 그리지 않는다. 안내 줄은 '연결 상태'를 밝힌다. */
    @Test
    fun myReportShowsOnlyTheUserTextAndTheNoticeNamesTheConnectionState() = runTest {
        var me = ""
        val body = "알림이 안 와요\n\n— 자동 첨부(연결 상태) —\n알림 권한 거부\n초인종 subscribed"
        val h = signedIn { r ->
            if (r.path == "/rest/v1/rpc/feedback_list") {
                """[{"id":"e0000000-0000-4000-8000-0000000000b9","user_id":"$me","kind":"bug","body":"$body","status":"open","created_at":"2026-12-07T01:00:00Z"}]"""
            } else {
                null
            }
        }
        me = h.meStore().context.sessionStore.userID.orEmpty()
        advanceUntilIdle()
        val store = h.meStore()
        store.feedbackDiagnostics = { listOf("알림 권한 거부") }
        runComposeUiTest {
            show { FeedbackScreen(store, h.storeScope) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(FeedbackTags.LIST).performScrollToNode(hasTestTag(FeedbackTags.row("e0000000-0000-4000-8000-0000000000b9")))
            onNodeWithText("알림이 안 와요").assertExists()
            onNodeWithText("초인종", substring = true).assertDoesNotExist()
            onNodeWithText("자동 첨부", substring = true).assertDoesNotExist()
            onNodeWithTag(FeedbackTags.LIST).performScrollToNode(hasTestTag(FeedbackTags.SEND))
            onNodeWithText("연결 상태 정보가 함께 전송돼요", substring = true).assertExists()
        }
    }

    /**
     * 판 9 — 제보 화면 캡처(아이폰 1.0.19 V1019FeedbackShotTests.wiring 의 짝). 사진 고르기 자리를 넘긴 Android 껍데기에서만 캡처 줄이 서고,
     * [이미지 고르기]가 그 자리를 부르며, 붙인 동안 경고 한 줄 · 목록 줄에 "캡처 N장" 칩. 기준선 = 고르기 자리가 없는 데스크톱(Windows v1)은 줄도 칩도 없다.
     */
    @Test
    fun feedbackShotsRowAndChipAppearOnlyWherePhotosCanBePicked() = runTest {
        val report = "d0000000-0000-4000-8000-00000000fb02"
        val h = signedIn { r ->
            if (r.path == "/rest/v1/rpc/feedback_shots") """[{"report_id":"$report","attachment_id":"a1","path":"u/$report/a.jpg","width":40,"height":30,"created_epoch_ms":1}]""" else null
        }
        advanceUntilIdle()
        val store = h.meStore()
        var picks = 0
        var pickable by mutableStateOf(false)
        runComposeUiTest {
            show { FeedbackScreen(store, h.storeScope, onPickShots = if (pickable) ({ picks += 1 }) else null) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            // 기준선: 줄이기도 고르기도 없으면 캡처 줄 · 칩 · 조회가 없다.
            onNodeWithTag(FeedbackTags.SHOTS).assertDoesNotExist()
            assertEquals(0, h.calls("/rest/v1/rpc/feedback_shots"))

            store.photoEncoder = com.yehsung.aingcheck.core.stores.me.PhotoEncoding { data -> com.yehsung.aingcheck.core.stores.me.EncodedPhoto(data, 40, 30) }
            pickable = true
            store.feedbackDidDisappear()
            store.feedbackDidAppear()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(FeedbackTags.SHOTS).assertExists()
            onNodeWithText(com.yehsung.aingcheck.core.wire.models.FeedbackShotText.attachedCount(0)).assertExists()
            onNodeWithText(com.yehsung.aingcheck.core.wire.models.FeedbackShotText.privacyWarning).assertDoesNotExist()
            onNodeWithTag(FeedbackTags.SHOT_PICK).performClick()
            assertEquals(1, picks, "[이미지 고르기]가 사진 고르기를 열지 않았다")
            store.attachFeedbackShots(listOf(byteArrayOf(1, 2, 3)))
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithText(com.yehsung.aingcheck.core.wire.models.FeedbackShotText.attachedCount(1)).assertExists()
            onNodeWithText(com.yehsung.aingcheck.core.wire.models.FeedbackShotText.privacyWarning).assertExists()
            onNodeWithContentDescription(com.yehsung.aingcheck.core.wire.models.FeedbackShotText.removeAction).performClick()
            waitForIdle()
            assertEquals(0, store.feedbackShots.size, "✕ 가 캡처를 빼지 않았다")
            // 목록 줄의 칩.
            assertEquals(1, h.calls("/rest/v1/rpc/feedback_shots"))
            onNodeWithTag(FeedbackTags.LIST).performScrollToNode(hasTestTag(FeedbackTags.row(report)))
            onNodeWithText(com.yehsung.aingcheck.core.wire.models.FeedbackShotText.chip(1)).assertExists()
        }
    }

    /** 딥링크 feedback/<id> → 그 제보만 펼쳐 보인다(버전 줄은 펼친 줄에만). 기준선 = 가리키지 않은 다른 제보는 접힌 채. */
    @Test
    fun deepLinkedReportOpensExpanded() = runTest {
        val h = signedIn()
        advanceUntilIdle()
        val store = h.meStore()
        store.open(com.yehsung.aingcheck.core.stores.me.MeRoute.Feedback("d0000000-0000-4000-8000-00000000fb02"))
        runComposeUiTest {
            show { FeedbackScreen(store, h.storeScope) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(FeedbackTags.LIST).performScrollToNode(hasTestTag(FeedbackTags.row("d0000000-0000-4000-8000-00000000fb02")))
            onNodeWithText("0.3.31 (84) · 15.6.1", substring = true).assertExists()
            // 가리키지 않은 첫 제보(iOS 0.1.0)는 접힌 채 — 버전 줄이 없다.
            onNodeWithTag(FeedbackTags.LIST).performScrollToNode(hasTestTag(FeedbackTags.row("d0000000-0000-4000-8000-00000000fb03")))
            onNodeWithText("0.1.0 (1) · iOS 26.5", substring = true).assertDoesNotExist()
        }
    }

    @Test
    fun pickerChoosesOwnedAndExplainsLocked() = runTest {
        val h = signedIn()
        advanceUntilIdle()
        val store = h.meStore()
        runComposeUiTest {
            show { CharacterPickerScreen(store, openShop = {}, openGachaMachine = {}) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            // 기준선: 안 가진(값 있는) 다람쥐 — 서버에 묻지 않고 얻는 길을 말한다.
            onNodeWithTag(CharacterPickerTags.tile("squirrel")).performScrollTo().performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(0, h.calls("/rest/v1/rpc/set_character"))
            assertTrue(store.characterNotice?.contains("상점에서 살 수 있어요") == true, "잠긴 캐릭터 안내: ${store.characterNotice}")
            // 〔B12〕 가진 시바 칸 → 고르기만(서버에 묻지 않는다) · 머리 판이 시바 + [착용].
            onNodeWithTag(CharacterPickerTags.tile("shiba")).performScrollTo().performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(0, h.calls("/rest/v1/rpc/set_character"), "칸 누름은 입지 않는다")
            onNodeWithTag(CharacterPickerTags.HERO).assert(hasAnyDescendant(hasText(MeCharacterName.display("shiba"))))
            onNodeWithTag(CharacterPickerTags.tile("shiba")).assertIsSelected()
            // [착용] → set_character 한 번(지금과 같은 호출) → 같은 자리가 '착용 중'(누름 없음).
            onNodeWithTag(CharacterPickerTags.WEAR).performScrollTo().assertTextEquals(MeText.wear).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(1, h.calls("/rest/v1/rpc/set_character"))
            assertTrue("\"shiba\"" in h.requests.last { it.path == "/rest/v1/rpc/set_character" }.bodyText)
            onNodeWithTag(CharacterPickerTags.WEAR).assertTextEquals(MeText.equipped).assertIsNotEnabled()
        }
    }

    /** 〔B12〕 처음 열면 지금 입은 캐릭터가 골라져 있고 단추 자리는 '착용 중'(누름 없음) — 서버에 아무것도 보내지 않는다. */
    @Test
    fun pickerOpensWithTheWornCharacterSelected() = runTest {
        val h = signedIn()
        advanceUntilIdle()
        val store = h.meStore()
        runComposeUiTest {
            show { CharacterPickerScreen(store, openShop = {}, openGachaMachine = {}) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            val worn = store.equippedCharacterID
            onNodeWithTag(CharacterPickerTags.tile(worn)).performScrollTo().assertIsSelected()
            onNodeWithTag(CharacterPickerTags.WEAR).performScrollTo().assertTextEquals(MeText.equipped).assertIsNotEnabled()
            assertEquals(0, h.calls("/rest/v1/rpc/set_character"))
        }
    }

    @Test
    fun profileStatusCounterAndSave() = runTest {
        val h = signedIn()
        advanceUntilIdle()
        val store = h.meStore()
        runComposeUiTest {
            show { ProfileScreen(store, h.storeScope, onPickPhoto = {}, openCharacters = {}) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            // 저장된 상태가 있으면 입력이 그 값으로 차고 [지우기]가 선다.
            assertEquals("오후엔 리뷰 몰아서 해요 📝", store.statusMessageDraft)
            onNodeWithTag(ProfileTags.STATUS_CLEAR).performScrollTo().assertExists()
            onNodeWithTag(ProfileTags.STATUS_SAVE).assertIsNotEnabled()
            onNodeWithTag(ProfileTags.STATUS_FIELD).performTextInput("!")
            waitForIdle()
            onNodeWithText("16/40").assertExists()
            onNodeWithTag(ProfileTags.STATUS_SAVE).assertIsEnabled().performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(1, h.calls("/rest/v1/rpc/set_status_message"))
        }
    }

    /** 원본: Tests/checkTests/V0336AvatarRemovalTests.swift:348 · :469 — 2단 확인 · 설명 줄이 곧 결과 줄. 기본값은 꺼짐(Windows 프로필에 안 선다). */
    @Test
    fun avatarRemovalIsOffByDefaultAndTakesTwoSteps() = runTest {
        val h = signedIn { r ->
            when {
                r.method == "DELETE" && r.path.startsWith("/storage/v1/object/avatars/") -> "{}"
                r.method == "PATCH" && r.path == "/rest/v1/profiles" -> ""
                else -> null
            }
        }
        advanceUntilIdle()
        val store = h.meStore()
        fun deletes() = h.requests.count { it.method == "DELETE" }
        runComposeUiTest {
            var shows by mutableStateOf(false)
            show { ProfileScreen(store, h.storeScope, onPickPhoto = {}, openCharacters = {}, showsAvatarRemoval = shows) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(ProfileTags.AVATAR_REMOVE).assertDoesNotExist()
            shows = true
            waitForIdle()
            onNodeWithTag(ProfileTags.AVATAR_REMOVE).performScrollTo().assertIsEnabled()
            onNodeWithTag(ProfileTags.AVATAR_REMOVE_NOTICE).assertTextEquals("지우면 내 자리에 착용한 캐릭터가 대신 보여요.")

            // 한 번 눌러서는 아무것도 안 나간다 — 같은 자리가 확인으로 바뀐다.
            onNodeWithTag(ProfileTags.AVATAR_REMOVE).performClick()
            waitForIdle()
            assertEquals(0, deletes())
            onNodeWithTag(ProfileTags.AVATAR_REMOVE).assertDoesNotExist()
            onNodeWithTag(ProfileTags.AVATAR_REMOVE_NOTICE).assertTextEquals("지운 사진은 되돌릴 수 없어요. 다시 쓰려면 새로 올려야 해요.")

            // [취소]는 평상으로.
            onNodeWithTag(ProfileTags.AVATAR_REMOVE_CANCEL).performClick()
            waitForIdle()
            onNodeWithTag(ProfileTags.AVATAR_REMOVE).assertExists()
            assertEquals(0, deletes())

            onNodeWithTag(ProfileTags.AVATAR_REMOVE).performClick()
            waitForIdle()
            onNodeWithTag(ProfileTags.AVATAR_REMOVE_CONFIRM).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(1, deletes())
            onNodeWithTag(ProfileTags.AVATAR_REMOVE_NOTICE).assertTextEquals("기본 캐릭터로 되돌렸어요")
            onNodeWithTag(ProfileTags.AVATAR_REMOVE).assertExists()
        }
    }

    /** 설정의 이용약관 줄 · 소속 센터 줄: 기본값은 꺼짐(Windows). 켜면 서고, 약관 줄은 약관 주소를 연다. */
    @Test
    fun settingsTermsAndCenterRowsAreOptIn() = runTest {
        val h = signedIn { r ->
            if (r.path == "/rest/v1/profiles" && r.query.any { it.second == "center" }) """[{"center":"seoul"}]""" else null
        }
        advanceUntilIdle()
        val store = h.meStore()
        val opened = ArrayList<String>()
        val actions = object : SettingsActions {
            override fun openBlockedPeople() {}
            override fun openAccountDeletion() {}
            override fun confirmSignOut() {}
            override fun openUrl(url: String) { opened += url }
            override fun share(text: String) {}
        }
        val appearance = AppearanceStore(ScreenMemoryPrefs())
        runComposeUiTest {
            var shows by mutableStateOf(false)
            show { SettingsScreen(store, appearance, actions, showsTermsRow = shows, showsCenterRow = shows) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(SettingsTags.TERMS).assertDoesNotExist()
            onNodeWithTag(SettingsTags.CENTER_ROW).assertDoesNotExist()
            onNodeWithTag(SettingsTags.PRIVACY_POLICY).performScrollTo().performClick()
            assertEquals(listOf(MeText.privacyPolicyURL), opened)
            shows = true
            testScheduler.advanceUntilIdle()
            waitForIdle()
            // 행이 선 뒤에야 행의 조회(LaunchedEffect)가 떠난다 — 한 번 더 민다.
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(SettingsTags.TERMS).performScrollTo().performClick()
            assertEquals("https://yehsung.github.io/check/terms", opened.last())
            onNodeWithTag(SettingsTags.CENTER_ROW).performScrollTo()
            onNodeWithText("소속 센터").assertExists()
            onNodeWithText("서울").assertExists()
            onNodeWithText("이름 옆에 배지로 보여요. 바꾸려면 운영자에게.").assertExists()
        }
    }

    @Test
    fun unblockGoesThroughConfirmation() = runTest {
        val listJson = """[{"user_id":"d0000000-0000-4000-8000-0000000000b9","display_name":"민트","avatar_url":null,"created_at":"2026-09-16T03:00:00+00:00"},
            {"user_id":"d0000000-0000-4000-8000-0000000000c1","display_name":"노을","avatar_url":null,"created_at":"2026-09-10T03:00:00+00:00"}]"""
        val h = signedIn { r ->
            when (r.path) {
                "/rest/v1/rpc/list_blocks" -> listJson
                "/rest/v1/rpc/unblock_user" -> "null"
                else -> null
            }
        }
        advanceUntilIdle()
        val messages = MessagesStore(h.context, h.storeScope, ScreenTestCollation)
        runComposeUiTest {
            show { BlockedPeopleScreen(messages) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithText("민트").assertExists()
            // 2026-09-16 03:00Z 차단 · 지금 2026-09-17 05:05Z — 시각 줄은 메시지 스토어의 상대 시각 눈금 그대로.
            onNodeWithText(BlockReportText.blockedAtLine(SwiftDate(1_789_527_600.0), h.clock.now())).assertExists()
            // 기준선: 확인을 취소하면 풀리지 않는다.
            onNodeWithTag(BlockedPeopleTags.unblock("d0000000-0000-4000-8000-0000000000b9")).performClick()
            waitForIdle()
            onNodeWithText(BlockReportText.unblockConfirmTitle("민트")).assertExists()
            onNodeWithText(BlockReportText.blockCancel).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(0, h.calls("/rest/v1/rpc/unblock_user"))
            // 확인을 지나면 그 사람만 풀린다.
            onNodeWithTag(BlockedPeopleTags.unblock("d0000000-0000-4000-8000-0000000000b9")).performClick()
            waitForIdle()
            onNodeWithTag(BlockedPeopleTags.CONFIRM).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(1, h.calls("/rest/v1/rpc/unblock_user"))
            onNodeWithText("민트").assertDoesNotExist()
            onNodeWithText("노을").assertExists()
        }
    }

    // ---------------------------------------------------------------- 판 14 · B15 제보 답장 이력

    /**
     * 〔판 14 · B15〕 운영 지금 모습(이어 쓰기 꺼짐): 이력은 목록 뒤 한 번 받지만 화면은 지금과 같다 — 펼쳐도 답장 한 줄 · 이어 쓰기 칸 없음 · 못 쓰는 까닭 줄 없음.
     */
    @Test
    fun switchedOffKeepsTodaysReplyAndNoComposer() = runTest {
        val report = ScreenScenes.FB02
        val h = signedIn { r -> if (r.path == "/rest/v1/rpc/feedback_threads") ScreenScenes.B15_THREADS_OFF else null }
        advanceUntilIdle()
        val store = h.meStore()
        runComposeUiTest {
            show { FeedbackScreen(store, h.storeScope) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertTrue(h.calls("/rest/v1/rpc/feedback_list") >= 1)
            assertEquals(h.calls("/rest/v1/rpc/feedback_list"), h.calls("/rest/v1/rpc/feedback_threads"), "이력은 목록 한 번에 한 번")
            assertEquals(false, store.feedbackThreads?.followUpOn, "이력을 받았어야 한다(꺼짐)")
            onNodeWithTag(FeedbackTags.LIST).performScrollToNode(hasTestTag(FeedbackTags.row(report)))
            onNodeWithTag(FeedbackTags.row(report)).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithText("원인을 찾았고", substring = true).assertExists()
            // 줄 태그는 눌러 접기 영역(자손을 합치는 마디) 안에 있다 — 합치지 않은 나무에서 찾는다(합친 나무에서는 늘 '없음'이라 아무것도 못 잰다).
            onNodeWithTag(FeedbackTags.row(report), useUnmergedTree = true).assertExists()
            onNodeWithTag(FeedbackTags.line(102), useUnmergedTree = true).assertDoesNotExist()
            onNodeWithTag(FeedbackTags.followUp(report), useUnmergedTree = true).assertDoesNotExist()
            onNodeWithTag(FeedbackTags.FOLLOW_UP_BLOCK, useUnmergedTree = true).assertDoesNotExist()
            assertEquals(0, h.calls("/rest/v1/rpc/feedback_follow_up"))
        }
    }

    /**
     * 〔판 14 · B15 · 뮤테이션 M17 메움〕 스위치가 꺼져 있으면 펼친 줄 아래에 빈 자리도 생기지 않는다 — 접었을 때와 펼쳤을 때 이 줄(눌러 접기 영역)
     * 아래 끝에서 다음 제보까지의 틈이 같다(꺼짐 화면이 지금 화면과 같다는 약속의 크기 쪽).
     */
    @Test
    fun switchedOffExpandedRowAddsNoFooterSpace() = runTest {
        val report = ScreenScenes.FB02
        val next = "d0000000-0000-4000-8000-00000000fb01"
        val h = signedIn { r -> if (r.path == "/rest/v1/rpc/feedback_threads") ScreenScenes.B15_THREADS_OFF else null }
        advanceUntilIdle()
        val store = h.meStore()
        runComposeUiTest {
            show { FeedbackScreen(store, h.storeScope) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(false, store.feedbackThreads?.followUpOn, "이력을 받았어야 한다(꺼짐)")
            fun gap(): Float {
                onNodeWithTag(FeedbackTags.LIST).performScrollToNode(hasTestTag(FeedbackTags.row(next)))
                waitForIdle()
                val upper = onNodeWithTag(FeedbackTags.row(report), useUnmergedTree = true).fetchSemanticsNode().boundsInRoot.bottom
                val lower = onNodeWithTag(FeedbackTags.row(next), useUnmergedTree = true).fetchSemanticsNode().boundsInRoot.top
                return lower - upper
            }
            val collapsed = gap()
            onNodeWithTag(FeedbackTags.LIST).performScrollToNode(hasTestTag(FeedbackTags.row(report)))
            onNodeWithTag(FeedbackTags.row(report)).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithText("원인을 찾았고", substring = true).assertExists()
            assertEquals(collapsed, gap(), 0.5f, "꺼짐이면 펼쳐도 줄 아래 자리가 늘지 않는다")
        }
    }

    /** 〔판 14 · B15 · 뮤테이션 M18 메움〕 켜짐 · 접은 줄은 마지막 줄 하나와 "주고받은 글 N개"만 — 펼쳐야 모든 줄이 선다. */
    @Test
    fun collapsedRowShowsOnlyTheLastLine() = runTest {
        val report = ScreenScenes.FB02
        val h = signedIn { r -> if (r.path == "/rest/v1/rpc/feedback_threads") ScreenScenes.B15_THREADS_ON else null }
        advanceUntilIdle()
        val store = h.meStore()
        runComposeUiTest {
            show { FeedbackScreen(store, h.storeScope) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(FeedbackTags.LIST).performScrollToNode(hasTestTag(FeedbackTags.row(report)))
            onNodeWithTag(FeedbackTags.line(202), useUnmergedTree = true).assertExists()
            onNodeWithTag(FeedbackTags.line(102), useUnmergedTree = true).assertDoesNotExist()
            onNodeWithTag(FeedbackTags.line(201), useUnmergedTree = true).assertDoesNotExist()
            onNodeWithText("주고받은 글 3개", useUnmergedTree = true).assertExists()
            onNodeWithTag(FeedbackTags.row(report)).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(FeedbackTags.line(102), useUnmergedTree = true).assertExists()
            onNodeWithTag(FeedbackTags.line(201), useUnmergedTree = true).assertExists()
            onNodeWithTag(FeedbackTags.line(202), useUnmergedTree = true).assertExists()
        }
    }

    /**
     * 〔판 14 · B15〕 스위치가 켜지면 펼친 제보 아래 이어 쓰기 칸: 빈 칸이면 [이어 쓰기]가 잠긴다(기준선) → 쓰고 누르면 feedback_follow_up 한 번 ·
     * 서버가 준 줄이 붙고 칸이 빈다. 줄은 오래된 것부터(운영자 · 나 · 운영자 · 방금 쓴 글).
     */
    @Test
    fun switchedOnFollowUpSendsAndAppendsTheLine() = runTest {
        val report = ScreenScenes.FB02
        val h = signedIn { r ->
            when (r.path) {
                "/rest/v1/rpc/feedback_threads" -> ScreenScenes.B15_THREADS_ON
                "/rest/v1/rpc/feedback_follow_up" ->
                    """{"status":"ok","duplicate":false,"reopened":false,"report_status":"doing","line":{"line_id":203,"from":"reporter","body":"네 기다릴게요","created_at":"2026-09-17T02:00:00+00:00"}}"""
                else -> null
            }
        }
        advanceUntilIdle()
        val store = h.meStore()
        runComposeUiTest {
            show { FeedbackScreen(store, h.storeScope) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(FeedbackTags.LIST).performScrollToNode(hasTestTag(FeedbackTags.row(report)))
            onNodeWithTag(FeedbackTags.row(report)).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(FeedbackTags.line(201), useUnmergedTree = true).assertExists()
            onNodeWithTag(FeedbackTags.LIST).performScrollToNode(hasTestTag(FeedbackTags.FOLLOW_UP_SEND))
            onNodeWithTag(FeedbackTags.FOLLOW_UP_SEND).assertIsNotEnabled()
            onNodeWithTag(FeedbackTags.FOLLOW_UP_EDITOR).performTextInput("  네 기다릴게요\n")
            waitForIdle()
            onNodeWithTag(FeedbackTags.FOLLOW_UP_SEND).assertIsEnabled().performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(1, h.calls("/rest/v1/rpc/feedback_follow_up"))
            val body = h.requests.last { it.path == "/rest/v1/rpc/feedback_follow_up" }.bodyText
            assertEquals("""{"p_report_id":"$report","p_body":"네 기다릴게요"}""", body, "앞뒤 빈칸 · 줄바꿈을 걷어 보낸다")
            assertEquals(listOf(102L, 201L, 202L, 203L), store.feedbackThreads?.thread(report)?.lines?.map { it.id })
            assertEquals("", store.followUpDraft(report), "보낸 뒤 칸이 빈다")
            onNodeWithTag(FeedbackTags.line(203), useUnmergedTree = true).assertExists()
        }
    }
}
