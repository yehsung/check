// 원본: Tests/CheckMobileKitTests/V1024FeedbackDiagnosticsTests.swift(아이폰 1.0.24 51fa6a0a — B49)
// 〔판 14 · B49 · #d_8TIkINy21S33〕 폰 조립이 제보에 진단 줄 셋(알림 권한 · 알림 기기 · 초인종)을 꽂는다 — 보낸 본문에 실리고, 토큰 값은 없다.
// 등록 서명이 지금 토큰과 다르면(토큰이 바뀐 뒤 아직 못 보냄) '서버 등록 안 됨'.
package com.yehsung.aingcheck.feature.phone.push

import com.yehsung.aingcheck.core.stores.me.sendFeedback
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneFeedbackDiagnosticsTest {
    private val token = "fcm:" + "A".repeat(40) + "-Bb_9"

    @Test
    fun permissionWords() {
        assertEquals("허용", PhoneFeedbackDiagnostics.pushAuthorization(PhonePushAuthorization.authorized))
        assertEquals("거부", PhoneFeedbackDiagnostics.pushAuthorization(PhonePushAuthorization.denied))
        assertEquals("안 물음", PhoneFeedbackDiagnostics.pushAuthorization(PhonePushAuthorization.notDetermined))
        assertEquals("모름", PhoneFeedbackDiagnostics.pushAuthorization(PhonePushAuthorization.unknown))
    }

    @Test
    fun sentFeedbackCarriesTheThreeLinesWithoutTheToken() = runTest {
        val h = PhoneHarness(this) { r ->
            when (r.rpcName) {
                "submit_feedback" -> Reply.Json("\"r-1\"")
                "feedback_list" -> Reply.Json("[]")
                "feedback_reply_latest" -> Reply.Json("null")
                "message_unread_summary" -> Reply.Json("""{"status":"ok","total":0,"peers":[]}""")
                "work_phone_touch" -> Reply.Json("""{"status":"not_working"}""")
                else -> null
            }
        }
        h.pushSystem.status = PhonePushAuthorization.authorized
        h.app.push.attach(h.pushSystem)
        h.signIn()
        advanceUntilIdle()
        assertFalse(h.app.session.deviceRegistrationStatus.hasToken, "전제: 아직 토큰 없음")
        h.app.push.didReceivePushToken(token)
        advanceUntilIdle()
        val status = h.app.session.deviceRegistrationStatus
        assertTrue(status.hasToken)
        assertTrue(status.registeredAt != null, "지금 토큰으로 등록됐다")

        h.app.me.feedbackDraft = "알림이 안 와요"
        h.app.me.sendFeedback()
        advanceUntilIdle()
        val payload = Json.parseToJsonElement(h.server.requests.last { it.rpcName == "submit_feedback" }.bodyText) as JsonObject
        val sent = payload.values.mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content }.single { it.startsWith("알림이 안 와요") }
        val tail = sent.substringAfter("알림이 안 와요\n\n— 자동 첨부(연결 상태) —\n").lines()
        assertEquals(3, tail.size, sent)
        assertEquals("알림 권한 허용", tail[0])
        assertTrue(Regex("""알림 기기 토큰 있음 · 서버 등록 \d\d-\d\d \d\d:\d\d""").matches(tail[1]), tail[1])
        assertTrue(tail[2].startsWith("초인종 "), tail[2])
        assertFalse(token in sent || "A".repeat(20) in sent, "토큰 값이 실렸다")
        assertFalse(PhoneHarness.INSTALLATION in sent, "설치 id 가 실렸다")
    }

    @Test
    fun aTokenThatChangedAfterTheLastRegistrationSaysNotRegistered() = runTest {
        var registerOK = true
        val h = PhoneHarness(this) { r ->
            when (r.rpcName) {
                "register_device_fcm" -> if (registerOK) null else Reply.Json("""{"message":"upstream"}""", 503)
                "message_unread_summary" -> Reply.Json("""{"status":"ok","total":0,"peers":[]}""")
                "work_phone_touch" -> Reply.Json("""{"status":"not_working"}""")
                else -> null
            }
        }
        h.pushSystem.status = PhonePushAuthorization.authorized
        h.app.push.attach(h.pushSystem)
        h.signIn()
        advanceUntilIdle()
        h.app.push.didReceivePushToken(token)
        advanceUntilIdle()
        assertTrue(h.app.session.deviceRegistrationStatus.registeredAt != null, "전제: 첫 토큰은 등록됐다")
        registerOK = false
        h.app.push.didReceivePushToken(token.replace("A", "C"))
        advanceUntilIdle()
        val status = h.app.session.deviceRegistrationStatus
        assertTrue(status.hasToken)
        assertNull(status.registeredAt, "새 토큰은 아직 서버에 없다 — 앞 등록 시각을 지금 것으로 말하면 안 된다")
    }
}
