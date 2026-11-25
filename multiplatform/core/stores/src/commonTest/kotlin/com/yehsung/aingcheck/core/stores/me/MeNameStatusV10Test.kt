// 계약: server-contract.md §3-1 set_display_name + forbidden_word · impersonation(group 모드) · set_status_message + forbidden_word · WBS WP-04
// (Kotlin 전용 — Swift 골든에 아직 없는 상태값) 나 → 프로필의 별명 · 상태메시지 저장이 새 상태값을 한국어 이유로 보인다. 별명 이유는 가입 화면과 같은 문장.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.rules.text.StatusMessageSaveOutcome
import com.yehsung.aingcheck.core.rules.text.StatusMessageText
import com.yehsung.aingcheck.core.session.signup.DisplayNameText
import com.yehsung.aingcheck.core.wire.models.DisplayNameChangeOutcome
import com.yehsung.aingcheck.core.wire.models.DisplayNameChangeResponse
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MeNameStatusV10Test {
    /** 와이어: 새 상태값 둘이 제 갈래로 접힌다(판 9 는 Invalid 로 접혀 '지금은 별명을 바꿀 수 없어요'라고 했다). */
    @Test
    fun outcomeMapsNewStatuses() {
        assertEquals(DisplayNameChangeOutcome.ForbiddenWord, DisplayNameChangeOutcome.of(DisplayNameChangeResponse("forbidden_word")))
        assertEquals(DisplayNameChangeOutcome.Impersonation, DisplayNameChangeOutcome.of(DisplayNameChangeResponse("impersonation")))
        assertEquals(DisplayNameChangeOutcome.Invalid, DisplayNameChangeOutcome.of(DisplayNameChangeResponse("brand_new")))
        assertEquals(StatusMessageSaveOutcome.forbiddenWord, StatusMessageSaveOutcome.from("forbidden_word", null, null))
        assertEquals(StatusMessageText.forbiddenWord to true, StatusMessageText.notice(StatusMessageSaveOutcome.forbiddenWord))
    }

    /** 문구: 해요체 · 가입 화면 별명 이유와 같은 문장(한 곳 — DisplayNameText). 상태메시지 금칙어도 같은 낱말. */
    @Test
    fun textsMatchSignUpReasons() {
        assertEquals("쓸 수 없는 말이 들어 있어요", MeText.displayNameForbiddenWord)
        assertEquals("운영자로 오해할 수 있는 별명은 쓸 수 없어요", MeText.displayNameImpersonation)
        assertEquals(DisplayNameText.forbiddenWord, MeText.displayNameForbiddenWord)
        assertEquals(DisplayNameText.impersonation, MeText.displayNameImpersonation)
        assertEquals(DisplayNameText.taken, MeText.displayNameTaken)
        assertEquals(DisplayNameText.forbiddenWord, StatusMessageText.forbiddenWord)
    }

    @Test
    fun saveDisplayNameShowsForbiddenAndImpersonation() = runTest {
        var status = "forbidden_word"
        val h = MeHarness(this) { r: RecordedRequest ->
            if (r.rpcName == "set_display_name") MeReply.Json("""{"status":"$status"}""") else null
        }
        h.signIn()
        advanceUntilIdle()
        h.store.displayNameDraft = "운영자"
        assertFalse(h.store.saveDisplayName())
        assertEquals(MeText.displayNameForbiddenWord, h.store.displayNameNotice)
        assertTrue(h.store.isDisplayNameNoticeError)
        status = "impersonation"
        assertFalse(h.store.saveDisplayName())
        assertEquals(MeText.displayNameImpersonation, h.store.displayNameNotice)
        assertTrue(h.store.isDisplayNameNoticeError)
        assertEquals(2, h.server.count("set_display_name"))
        h.assertClean()
    }

    @Test
    fun saveStatusMessageShowsForbiddenWord() = runTest {
        val h = MeHarness(this) { r: RecordedRequest ->
            if (r.rpcName == "set_status_message") MeReply.Json("""{"status":"forbidden_word"}""") else null
        }
        h.signIn()
        advanceUntilIdle()
        h.store.statusMessageDraft = "나쁜 말"
        assertFalse(h.store.saveStatusMessage())
        assertEquals(StatusMessageText.forbiddenWord, h.store.statusMessageNotice)
        assertTrue(h.store.isStatusMessageNoticeError)
        h.assertClean()
    }
}
