// 원본: Tests/CheckMobileKitTests/V1024FeedbackDiagnosticsTests.swift(아이폰 1.0.24 51fa6a0a — B49) · 맥 FeedbackDiagnostics.marker
// 〔판 14 · B49 · #d_8TIkINy21S33〕 폰 제보 진단 줄: 맥과 같은 표식 · 사람 글 먼저(자리가 모자라면 뒤에서부터 빠짐) · 내 제보 목록은 사람 글만 ·
// 초인종 어휘 = 맥 · 데스크톱 · 알림 기기 = 토큰 있음/없음 + 서울 등록 시각 · 안내 줄이 '연결 상태'를 밝힘 · 보낼 때 본문 뒤에 붙음.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.net.realtime.Backoff
import com.yehsung.aingcheck.core.net.realtime.IdleReason
import com.yehsung.aingcheck.core.net.realtime.RealtimeFailure
import com.yehsung.aingcheck.core.net.realtime.RealtimeState
import com.yehsung.aingcheck.core.session.DeviceRegistrationStatus
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.FeedbackComposer
import com.yehsung.aingcheck.core.wire.models.FeedbackText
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
class MeFeedbackDiagnosticsTest {
    private val lines = listOf("알림 권한 허용", "알림 기기 토큰 있음 · 서버 등록 12-06 03:12", "초인종 subscribed")

    @Test
    fun markerAndLabelsMatchTheMacWords() {
        // 맥 WorkTimerStoreFeedback.swift FeedbackDiagnostics.marker · 아이폰 MeFeedbackDiagnostics.marker 와 한 글자도 다르면 안 된다.
        assertEquals("— 자동 첨부(연결 상태) —", MeFeedbackDiagnostics.marker)
        assertEquals("초인종", MeFeedbackDiagnostics.realtimeLabel)
        assertEquals("알림 권한", MeFeedbackDiagnostics.pushAuthorizationLabel)
        assertEquals("알림 기기", MeFeedbackDiagnostics.deviceLabel)
        assertNull(MeFeedbackDiagnostics.line("알림 권한", "  "), "값이 비면 줄이 없다")
        assertEquals("알림 권한 허용", MeFeedbackDiagnostics.line("알림 권한", " 허용 "))
    }

    @Test
    fun composeKeepsTheUserTextAndDropsLinesFromTheEnd() {
        val full = MeFeedbackDiagnostics.compose("  알림이 안 와요  ", lines)
        assertEquals("알림이 안 와요\n\n— 자동 첨부(연결 상태) —\n" + lines.joinToString("\n"), full)
        assertEquals("알림이 안 와요", MeFeedbackDiagnostics.compose("알림이 안 와요", emptyList()), "줄이 없으면 표식도 없다")

        // 자리가 모자라면 뒤에서부터 — 초인종이 먼저 빠진다.
        val attachTwo = "\n\n${MeFeedbackDiagnostics.marker}\n${lines[0]}\n${lines[1]}"
        val body = "가".repeat(FeedbackComposer.maxBodyLength - attachTwo.length)
        val two = MeFeedbackDiagnostics.compose(body, lines)
        assertEquals(body + attachTwo, two)
        assertTrue(two.length <= FeedbackComposer.maxBodyLength)

        // 한 줄도 못 들어가면 글만 — 사람 글은 자르지 않는다(자리가 꽉 찬 글 · 넘친 글도 한 글자도 안 바뀐다).
        val long = "가".repeat(FeedbackComposer.maxBodyLength - 5)
        assertEquals(long, MeFeedbackDiagnostics.compose(long, lines))
        val brim = "가".repeat(FeedbackComposer.maxBodyLength)
        assertEquals(brim, MeFeedbackDiagnostics.compose(brim, lines))
        assertEquals(brim, MeFeedbackDiagnostics.compose(brim, emptyList()))

        // 피부색 이모지(코드포인트 둘 · 자소 하나)는 서버 기준(코드포인트)으로 잰다 — 진단 때문에 서버가 통째로 거절하지 않게.
        assertEquals(1, MeFeedbackDiagnostics.measured("👍"), "코드포인트 하나(UTF-16 둘)는 하나")
        assertEquals(2, MeFeedbackDiagnostics.measured("👍🏽"))
        val emoji = "👍🏽".repeat((FeedbackComposer.maxBodyLength - attachTwo.length) / 2 + 1)
        assertFalse(MeFeedbackDiagnostics.compose(emoji, lines).contains(lines[1]), "코드포인트로 넘치는데 둘째 줄을 실었다")
    }

    @Test
    fun myReportListShowsOnlyTheUserText() {
        val sent = MeFeedbackDiagnostics.compose("앱이 멈춰요", lines)
        assertEquals("앱이 멈춰요", MeFeedbackDiagnostics.userText(sent))
        // 표식 뒤가 비었거나 표식이 없으면 통째로 사람 글.
        assertEquals("글\n\n— 자동 첨부(연결 상태) —\n  ", MeFeedbackDiagnostics.userText("글\n\n— 자동 첨부(연결 상태) —\n  "))
        assertEquals("그냥 글", MeFeedbackDiagnostics.userText("그냥 글"))
        // 사람이 표식을 적어 넣었어도 **마지막** 표식에서 자른다.
        val twice = "인용: \n\n— 자동 첨부(연결 상태) —\n내 글" + "\n\n— 자동 첨부(연결 상태) —\n초인종 subscribed"
        assertEquals("인용: \n\n— 자동 첨부(연결 상태) —\n내 글", MeFeedbackDiagnostics.userText(twice))
    }

    @Test
    fun realtimeWordsMatchTheDesktopVocabulary() {
        val t = SwiftDate(1_800_000_000.0)
        val backoff = Backoff(3, t, t)
        assertEquals("idle(signedOut)", MeFeedbackDiagnostics.realtime(RealtimeState.Idle(IdleReason.signedOut), true))
        assertEquals("idle(suspended)", MeFeedbackDiagnostics.realtime(RealtimeState.Idle(IdleReason.suspended), true))
        assertEquals("idle(disabled)", MeFeedbackDiagnostics.realtime(RealtimeState.Idle(IdleReason.disabled), true))
        assertEquals("connecting(2)", MeFeedbackDiagnostics.realtime(RealtimeState.Connecting(2, t), true))
        assertEquals("subscribed", MeFeedbackDiagnostics.realtime(RealtimeState.Subscribed(t, t), true))
        assertEquals("reconnecting(3)", MeFeedbackDiagnostics.realtime(RealtimeState.Reconnecting(backoff), true))
        assertEquals("failed(topicDenied)", MeFeedbackDiagnostics.realtime(RealtimeState.Failed(backoff, RealtimeFailure.topicDenied), true))
        assertEquals("idle(signedOut) · 전송자 없음", MeFeedbackDiagnostics.realtime(RealtimeState.Idle(IdleReason.signedOut), false))
    }

    @Test
    fun deviceLineSaysTokenPresenceAndSeoulRegistrationTimeOnly() {
        // 2026-12-05T18:12:00Z = 서울 12-06 03:12.
        val at = SwiftDate(1_796_494_320.0)
        assertEquals("12-06 03:12", MeFeedbackDiagnostics.registeredAt(at))
        assertEquals("토큰 있음 · 서버 등록 12-06 03:12", MeFeedbackDiagnostics.device(DeviceRegistrationStatus(true, at), tokenFetchFailed = false))
        assertEquals("토큰 없음 · 서버 등록 안 됨", MeFeedbackDiagnostics.device(DeviceRegistrationStatus(false, null), tokenFetchFailed = false))
        assertEquals("토큰 없음 · 서버 등록 안 됨 · FCM 실패", MeFeedbackDiagnostics.device(DeviceRegistrationStatus(false, null), tokenFetchFailed = true))
    }

    @Test
    fun noticeLineNamesTheConnectionStateOnlyWhenItIsSent() {
        assertEquals("앱 0.2.0 (7) · Android 15 · 연결 상태 정보가 함께 전송돼요", MeText.feedbackAutoAttach("Android 0.2.0 (7)", "Android 15", includesDiagnostics = true))
        assertEquals("앱 0.2.0 (7) · Android 15 정보가 함께 전송돼요", MeText.feedbackAutoAttach("Android 0.2.0 (7)", "Android 15"))
    }

    @Test
    fun sendingAttachesTheLinesAfterTheUserTextAndTheNoticeSaysSo() = runTest {
        val h = MeHarness(this) { r ->
            when (r.rpcName) {
                "submit_feedback" -> MeReply.Json("\"r-1\"")
                "feedback_list" -> MeReply.Json("[]")
                "feedback_reply_latest" -> MeReply.Json("null")
                else -> null
            }
        }
        h.signIn()
        advanceUntilIdle()
        assertFalse("연결 상태" in h.store.feedbackAutoAttachNotice, "자리를 꽂지 않았으면 밝히지 않는다")
        h.store.feedbackDiagnostics = { lines + "  " }
        assertTrue(" · 연결 상태 정보가 함께 전송돼요" in h.store.feedbackAutoAttachNotice, h.store.feedbackAutoAttachNotice)

        h.store.feedbackDraft = "알림이 안 와요"
        h.store.sendFeedback()
        advanceUntilIdle()
        assertEquals(FeedbackText.sendSuccess, h.store.feedbackNotice)
        val payload = Json.parseToJsonElement(h.server.bodies("submit_feedback").single()) as JsonObject
        val sent = payload.values.mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content }.single { it.startsWith("알림이 안 와요") }
        assertEquals("알림이 안 와요\n\n— 자동 첨부(연결 상태) —\n" + lines.joinToString("\n"), sent)
    }
}
