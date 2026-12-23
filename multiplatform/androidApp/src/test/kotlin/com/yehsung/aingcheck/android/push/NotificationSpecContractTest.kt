// W1-g 완료 기준 ④: contract/push/payloads 5종(서버 트리거 실출력, W0-c) → K7 data 맵 → NotificationSpec 기대 사양.
// 정본 폴더가 없으면 **빨강**이다(건너뛰지 않는다) — 이 폴더는 W0-c 가 낸다(병합 순서는 완료 보고에 적었다).
package com.yehsung.aingcheck.android.push

import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class NotificationSpecContractTest {
    private val kinds = listOf("message", "gomoku_invite", "chess_invite", "feedback_reply", "work_check")

    private fun data(kind: String): Map<String, String> =
        K7DataMessage.fromSqlPayload(RepoFiles.readText("contract/push/payloads/$kind.json"), kind)

    private fun post(kind: String, viewing: AingRoute? = null): NotificationSpec {
        val d = decideFor(kind, viewing)
        assertTrue("$kind 는 게시돼야 한다: $d", d is PushDecision.Post)
        return (d as PushDecision.Post).spec
    }

    private fun decideFor(kind: String, viewing: AingRoute?, duelsEnabled: Boolean = true) = NotificationSpecs.decide(data(kind), viewing, duelsEnabled)

    /**
     * §8-17 #1(W2-f 검증 7차 지적): 판돈 깃발이 꺼진 빌드는 오목 신청 알림에 [수락]을 달지 않는다 — 본문 탭만 남는다. 기준선(다른 입력): 켠 빌드는
     * 단추 하나(아래 오목 시험의 기대 사양). 깃발을 넘기지 않은 호출(기본값)도 꺼짐이다. 〔판 10 · WP-18 검토〕 체스는 대결 신청 일곱의 하나라
     * 깃발과 상관없이 단추가 없다(A-17 · 아이폰 CHESS_INVITE 카테고리) — [chessInviteSpecHasNoAccept].
     */
    @Test
    fun lockedBuildPostsInvitesWithoutAccept() {
        for (kind in listOf("gomoku_invite")) {
            val locked = (decideFor(kind, null, duelsEnabled = false) as PushDecision.Post).spec
            assertEquals("$kind 꺼진 빌드에 [수락]", emptyList<NotificationActionSpec>(), locked.actions)
            assertEquals(locked, (NotificationSpecs.decide(data(kind), null) as PushDecision.Post).spec)
            val open = (decideFor(kind, null, duelsEnabled = true) as PushDecision.Post).spec
            assertEquals("기준선: 켠 빌드는 [수락] 하나", 1, open.actions.size)
            assertEquals("단추 말고는 같은 알림이다", open.copy(actions = emptyList()), locked)
        }
    }

    /**
     * 정본 폴더(서버 트리거 실출력)는 판 9 다섯을 담는다. 〔WP-18〕 판 10 의 새 아홉은 G07 · 07a 재생 하네스 실출력이 이 폴더에 오기 전까지
     * NotificationSpecWp18Test 가 초안 골든(server-drafts edge/push-send fcm-golden)의 data 로 잰다 — 폴더에 새 파일이 오면 모두 아는 kind 여야 한다
     * (report_admin 은 판정이 버리는 kind — A-18).
     */
    @Test
    fun contractFolderKindsAreAllKnownChannels() {
        val dir = File(System.getProperty("aingcheck.repoRoot"), "contract/push/payloads")
        assertTrue("정본 폴더가 없다: $dir (W0-c 병합 전이면 빨강이 맞다)", dir.isDirectory)
        val names = dir.listFiles()!!.filter { it.name.endsWith(".json") }.map { it.name.removeSuffix(".json") }.toSet()
        assertTrue("판 9 다섯이 빠졌다: $names", names.containsAll(kinds))
        for (name in names - NotificationSpecs.REPORT_ADMIN) assertTrue("모르는 kind 파일 $name", AingChannel.fromId(name) != null)
        // 채널 = 판 9 다섯 + 판 10 아홉(K7 · E§6.5 · 계약 §5-2). report_admin 은 채널이 없다.
        assertEquals(kinds.toSet() + NotificationSpecWp18Test.NEW_KINDS, AingChannel.entries.map { it.id }.toSet())
        assertTrue(AingChannel.fromId(NotificationSpecs.REPORT_ADMIN) == null)
    }

    @Test
    fun messageSpec() {
        val spec = post("message")
        assertEquals(
            NotificationSpec(
                channel = AingChannel.MESSAGE,
                title = "보낸사람",
                body = "오늘 회의 몇 시예요?",
                tag = "message-0a11ce00-0000-4000-8000-00000000a501",
                group = NotificationSpecs.MESSAGE_GROUP,
                tap = RouteRequest(AingRoute.Message("0a11ce00-0000-4000-8000-00000000a501")),
                actions = emptyList(),
                category = NotificationSpecs.CATEGORY_MESSAGE,
                sweepKey = NotificationSweep.messageKey("0a11ce00-0000-4000-8000-00000000a501"), // 〔판 16 · 4번〕 읽으면 저절로 지운다
            ),
            spec,
        )
        // 서버의 thread_id 와 앱이 짓는 태그가 같은 묶음을 가리킨다.
        assertEquals(data("message")["thread_id"], spec.tag)
    }

    @Test
    fun gomokuInviteSpecCarriesAccept() {
        val match = "0f0f0000-0000-4000-8000-00000000f506"
        val route = AingRoute.GomokuInvite(match)
        assertEquals(
            NotificationSpec(
                AingChannel.GOMOKU_INVITE, "오목 신청", "보낸사람님이 오목 대결을 신청했어요 · 루비 3", "gomoku-$match", null,
                RouteRequest(route),
                listOf(NotificationActionSpec(NotificationSpecs.ACCEPT_ACTION_ID, "수락", RouteRequest(route, accept = true))),
                NotificationSpecs.CATEGORY_SOCIAL,
            ),
            post("gomoku_invite"),
        )
    }

    /** 〔판 10 · WP-18 검토 — 아이폰 맞춤〕 체스 = 대결 신청 일곱의 하나: 글자 `chess/invite/<match_id>` · 태그 `chess_invite:<판>` · [수락] 없음(켠 빌드여도). */
    @Test
    fun chessInviteSpecHasNoAccept() {
        val match = "1a1a0000-0000-4000-8000-00000001a507"
        val want = NotificationSpec(
            AingChannel.CHESS_INVITE, "체스 신청", "보낸사람님이 체스 대결을 신청했어요 · 루비 5", "chess_invite:$match", null,
            RouteRequest(AingRoute.ChessInvite(match)), emptyList(), NotificationSpecs.CATEGORY_SOCIAL,
        )
        assertEquals(want, post("chess_invite"))
        assertEquals(want, (decideFor("chess_invite", null, duelsEnabled = false) as PushDecision.Post).spec)
        assertEquals("aingcheck://chess/invite/$match", want.tap.route.url)
    }

    @Test
    fun feedbackReplySpec() {
        val report = "1b1b0000-0000-4000-8000-00000001b508"
        assertEquals(
            NotificationSpec(
                AingChannel.FEEDBACK_REPLY, "제보에 답장이 왔어요", "확인했어요. 다음 판에서 고칠게요.", "feedback-$report", null,
                RouteRequest(AingRoute.Feedback(report)), emptyList(), NotificationSpecs.CATEGORY_SOCIAL,
            ),
            post("feedback_reply"),
        )
    }

    @Test
    fun workCheckSpecOpensNow() {
        assertEquals(
            NotificationSpec(
                AingChannel.WORK_CHECK, "아직 근무 중이에요?", "10분 안에 앱을 열면 근무가 이어져요", "work-check", null,
                RouteRequest(AingRoute.Now), emptyList(), NotificationSpecs.CATEGORY_REMINDER,
                sweepKey = NotificationSweep.WORK_ASK, // 〔판 16 · 4번〕 답하거나 근무가 끝나면 저절로 지운다
            ),
            post("work_check"),
        )
        // 서버 collapse_id 와 같은 태그(같은 근무 확인은 하나만 보인다).
        assertEquals("work-check", data("work_check")["thread_id"])
    }

    /**
     * 〔판 16 · 12-18 기능 조사 13번〕 서버가 폰 근무를 '확인 알림에 답이 없어' 닫으면 같은 kind 로 한 번 더 보낸다(state=ended — 계약 ④).
     * 같은 태그 · 같은 id 라 떠 있는 '아직 근무 중이에요?'를 그 자리에서 갈아 끼우고(알림 수가 늘지 않는다), 글은 서버 글 그대로다.
     */
    @Test
    fun anEndedWorkCheckReplacesTheAskInPlace() {
        val ended = data("work_check") + mapOf(
            "state" to "ended", "ended_at" to "2026-12-18T04:20:00+00:00",
            "title" to "근무를 끝냈어요", "body" to "확인 알림에 답이 없어 13:20에 자동 종료됐어요",
        )
        val ask = post("work_check")
        val spec = (NotificationSpecs.decide(ended, null, true) as PushDecision.Post).spec
        assertEquals(ask.tag, spec.tag)
        assertEquals(ask.channel, spec.channel)
        assertEquals("근무를 끝냈어요", spec.title)
        assertEquals("확인 알림에 답이 없어 13:20에 자동 종료됐어요", spec.body)
        assertEquals(RouteRequest(AingRoute.Now), spec.tap)
        assertEquals("끝냈다는 알림은 소리 · 진동 없이(계약 ④)", true, spec.silent)
        assertEquals("'아직 근무 중이에요?'는 그대로 운다", false, ask.silent)
    }

    @Test
    fun viewingTheSameConversationHidesOnlyThatMessage() {
        val peer = "0a11ce00-0000-4000-8000-00000000a501"
        assertEquals(PushDecision.Hide(AingRoute.Message(peer), AingChannel.MESSAGE), decideFor("message", AingRoute.Message(peer)))
        // 기준선: 다른 대화·다른 화면을 보고 있으면 숨기기만 하지 않는다 — 〔판 14 · B10〕 앞이면 미리보기와 게시할 알림(뒤에서 게시했을 그것)을 넘긴다.
        val background = (decideFor("message", null) as PushDecision.Post).spec
        for (other in listOf(AingRoute.Message("someone-else"), AingRoute.Messages)) {
            val d = decideFor("message", other) as PushDecision.Hide
            assertEquals(background, d.fallback)
            assertEquals(background.title, d.preview?.title)
        }
        // 메시지가 아닌 종류는 보고 있는 화면과 상관없이 게시한다.
        assertTrue(decideFor("work_check", AingRoute.Now) is PushDecision.Post)
        assertTrue(decideFor("gomoku_invite", AingRoute.GomokuInvite("0f0f0000-0000-4000-8000-00000000f506")) is PushDecision.Post)
    }

    @Test
    fun everyPayloadIsDataOnlyStrings() {
        for (kind in kinds) {
            val d = data(kind)
            assertEquals(kind, d["type"])
            assertTrue("$kind 에 title·body 가 없다", d["title"]!!.isNotBlank() && d["body"]!!.isNotBlank())
            assertTrue("$kind data 에 notification·aps 가 섞였다", d.keys.none { it == "aps" || it == "_apns" || it == "notification" })
        }
    }
}
