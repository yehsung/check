// 〔판 14 · A04 · 대표 #d_L1GVZpIsbMRG〕 처음 쓰는 사람 첫 안내는 **이 기기에서 새로 가입한 계정에게 한 번만**:
// 이메일 가입(세션이 바로 온 가입 · 코드 확인 가입)이 세션을 넘기기 전에 적는다 · 보통 로그인(이미 있던 계정)은 적지 않는다 ·
// 끝내면 그 계정의 표만 지운다 · 기기 값이라 새 스토어(다음 실행)도 읽는다. 구글·애플 첫 로그인은 ProfileCompletionStoreTest 가 잰다.
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.session.SessionFixtures.auth
import com.yehsung.aingcheck.core.session.SessionFixtures.membershipOK
import com.yehsung.aingcheck.core.session.SessionFixtures.registerOK
import com.yehsung.aingcheck.core.session.SessionFixtures.releaseOK
import com.yehsung.aingcheck.core.session.onboarding.FirstRunGuideRules
import com.yehsung.aingcheck.core.session.onboarding.FirstRunGuideStore
import com.yehsung.aingcheck.core.session.signup.SignUpStore
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class FirstRunGuideStoreTest {
    private class Prefs : KeyValueStore {
        val values = HashMap<String, Any>()
        override fun getString(key: String) = values[key] as? String
        override fun putString(key: String, value: String) { values[key] = value }
        override fun getLong(key: String) = values[key] as? Long
        override fun putLong(key: String, value: Long) { values[key] = value }
        override fun getBoolean(key: String) = values[key] as? Boolean
        override fun putBoolean(key: String, value: Boolean) { values[key] = value }
        override fun remove(key: String) { values.remove(key) }
    }

    private fun base(r: RecordedRequest): Reply? = when {
        r.rpcName == "client_release" -> releaseOK
        r.rpcName == "register_device_fcm" -> registerOK
        r.path == "/rest/v1/memberships" -> membershipOK
        else -> null
    }

    private fun SignUpStore.fill() {
        displayName.value = "구름"
        email.value = "new@b.co"
        password.value = "secret1"
        ageConfirmed.value = true
        termsAgreed.value = true
    }

    // 없으면: 다른 계정 · 빈 값 · 로그아웃 상태에서 안내가 뜬다(이미 있던 사람이 본다).
    @Test
    fun pendingOnlyForTheSameAccount() {
        assertTrue(FirstRunGuideRules.pending("u-new", "u-new"))
        assertTrue(FirstRunGuideRules.pending("U-NEW", "u-new"), "서버 uuid 는 대소문자를 가리지 않는다")
        assertFalse(FirstRunGuideRules.pending("u-new", "u-other"))
        assertFalse(FirstRunGuideRules.pending("u-new", null), "로그아웃 상태")
        assertFalse(FirstRunGuideRules.pending(null, "u-new"), "적힌 것 없음 = 이미 있던 계정")
        assertFalse(FirstRunGuideRules.pending("", ""), "빈 값끼리 같다고 보지 않는다")
    }

    // 없으면: 안내를 끝내도 다시 뜨거나, 남의 표를 지우거나, 앱을 다시 켜면 표를 잊는다.
    @Test
    fun markFinishAndSurviveRelaunch() {
        val prefs = Prefs()
        val store = FirstRunGuideStore(prefs)
        assertNull(store.pendingUserFlow.value)
        store.markNewAccount("")
        assertNull(store.pendingUserFlow.value, "빈 id 는 적지 않는다")
        store.markNewAccount("u-new")
        assertTrue(store.isPending("u-new"))
        assertEquals("u-new", prefs.getString(FirstRunGuideRules.STORE_KEY))
        assertTrue(FirstRunGuideStore(prefs).isPending("u-new"), "다음 실행도 같은 표를 읽는다")
        store.finish("u-other")
        assertTrue(store.isPending("u-new"), "다른 계정의 끝내기는 이 표를 지우지 않는다")
        store.finish("u-new")
        assertFalse(store.isPending("u-new"))
        assertNull(store.pendingUserFlow.value)
        assertNull(prefs.getString(FirstRunGuideRules.STORE_KEY))
        assertFalse(FirstRunGuideStore(prefs).isPending("u-new"), "끝낸 뒤 다시 켜도 안 뜬다")
    }

    // 없으면: 이메일로 새로 가입한 사람이 안내 없이 탭으로 간다.
    @Test
    fun emailSignUpMarksTheNewAccount() = runTest {
        val h = SessionHarness(this) { r -> if (r.path == "/auth/v1/signup") auth("new-access", "new-refresh", "u-new") else base(r) }
        val store = SignUpStore(h.store)
        store.fill()
        assertFalse(h.store.firstRunGuide.isPending("u-new"))
        store.submit()!!.join()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        assertTrue(h.store.firstRunGuide.isPending("u-new"))
    }

    // 코드 확인을 켠 서버의 가입도 같은 마무리(코드 확인 뒤 세션 → 표).
    @Test
    fun codeConfirmedSignUpMarksToo() = runTest {
        val h = SessionHarness(this) { r ->
            when {
                r.path == "/auth/v1/signup" -> Reply.Json("""{"user":{"id":"u-new","identities":[{"id":"i1"}]}}""")
                r.path == "/auth/v1/verify" -> auth("verified-access", "verified-refresh", "u-new")
                else -> base(r)
            }
        }
        val store = SignUpStore(h.store)
        store.fill()
        store.submit()!!.join()
        assertEquals(SignUpStore.Stage.ConfirmCode, store.stage)
        assertFalse(h.store.firstRunGuide.isPending("u-new"), "코드 화면에서는 아직 계정에 들어가지 않았다")
        store.verifyCode("123456")
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        assertTrue(h.store.firstRunGuide.isPending("u-new"))
    }

    // 없으면: 예전에 가입한 사람이 이 폰에 처음 로그인했다고 안내를 본다(대표 카드: 이미 쓰던 사람은 보지 않는다).
    @Test
    fun plainSignInDoesNotMark() = runTest {
        val h = SessionHarness(this) { r -> if (r.path == "/auth/v1/token") auth("a1", "r1", "u-old") else base(r) }
        h.store.signIn("old@b.co", "pw")
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        assertFalse(h.store.firstRunGuide.isPending("u-old"))
        assertNull(h.store.firstRunGuide.pendingUserFlow.value)
    }
}
