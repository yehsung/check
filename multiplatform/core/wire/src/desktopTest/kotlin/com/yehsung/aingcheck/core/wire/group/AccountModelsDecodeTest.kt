// 계약: server-contract.md §3-1 · §3-11 · §3-12 · §13-6 J (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §3-2 · §8
//   픽스처: checkcore 초안 ContractDecodeTests.swift(account · requestBodies 의 age_14 · register_device) · 계약 §3-1 my_account 칸 — 전부 합성.
package com.yehsung.aingcheck.core.wire.group

import com.yehsung.aingcheck.core.wire.models.AppNoticeFeed
import com.yehsung.aingcheck.core.wire.models.CompleteProfileRequest
import com.yehsung.aingcheck.core.wire.models.CompleteProfileResponse
import com.yehsung.aingcheck.core.wire.models.ConfirmAgeRequest
import com.yehsung.aingcheck.core.wire.models.DisplayNameCheckResponse
import com.yehsung.aingcheck.core.wire.models.DisplayNameRequest
import com.yehsung.aingcheck.core.wire.models.FocusModeResponse
import com.yehsung.aingcheck.core.wire.models.MyAccount
import com.yehsung.aingcheck.core.wire.models.NoticePlatform
import com.yehsung.aingcheck.core.wire.models.OnOffRequest
import com.yehsung.aingcheck.core.wire.models.PlatformRequest
import com.yehsung.aingcheck.core.wire.models.PushPrefs
import com.yehsung.aingcheck.core.wire.models.RankBoardKind
import com.yehsung.aingcheck.core.wire.models.RankScope
import com.yehsung.aingcheck.core.wire.models.RankSwitchPair
import com.yehsung.aingcheck.core.wire.models.RegisterDeviceRequest
import com.yehsung.aingcheck.core.wire.models.ReportTargetKind
import com.yehsung.aingcheck.core.wire.models.ReportTargetRequest
import com.yehsung.aingcheck.core.wire.models.ReportTargetResponse
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.RPCStatusWords
import com.yehsung.aingcheck.core.wire.models.SetRankVisibilityRequest
import com.yehsung.aingcheck.core.wire.models.SetRankVisibilityResponse
import com.yehsung.aingcheck.core.wire.models.SignUpMetadata
import com.yehsung.aingcheck.core.wire.models.SignUpWithTermsRequest
import com.yehsung.aingcheck.core.wire.models.Suspension
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class AccountModelsDecodeTest {
    // 없으면: 계정 화면이 my_account 를 못 읽거나 정지(until null = 무기한 제안) · 애플 가입 판정이 틀린다.
    @Test
    fun myAccountSwiftDraftFixture() {
        val a = decodeWire(
            MyAccount.serializer(),
            """{"status":"ok","user_id":"u","display_name":"가","display_name_pending":false,"providers":["email","apple"],"created_at":"2026-01-01T00:00:00Z",
             "age_confirmed":true,"can_create_team":false,"suspended":{"until":null,"reason":"스팸"},"is_admin":false}""",
        )
        assertTrue(a.signedInWithApple)
        assertEquals(Suspension(null, "스팸"), a.suspended)
        assertEquals(listOf("email", "apple"), a.providers)
        assertEquals(false, a.canCreateTeam)
        assertEquals(true, a.ageConfirmed)
        assertNull(a.rank)
        val plain = decodeWire(MyAccount.serializer(), """{"status":"ok","providers":["google",7],"suspended":null,"rank":{"token":{"group":true,"global":false},"duel":{}}}""")
        assertFalse(plain.signedInWithApple)
        assertEquals(listOf("google"), plain.providers, "글자가 아닌 원소는 버린다")
        assertNull(plain.suspended)
        assertEquals(RankSwitchPair(group = true, global = false), plain.rank?.token)
        assertEquals(RankSwitchPair(), plain.rank?.duel)
        assertNull(plain.rank?.minigame)
    }

    // 없으면(기존 모델 확인): 알림 설정 키가 없을 때 꺼짐으로 읽혀 알림이 조용히 꺼진다.
    @Test
    fun existingPushPrefsMissingKeyIsTrue() {
        assertEquals(PushPrefs(message = false, gomokuInvite = true, feedbackReply = true), decodeWire(PushPrefs.serializer(), """{"message":false}"""))
        assertEquals(PushPrefs(), decodeWire(PushPrefs.serializer(), """{"chess_invite":false}"""), "모르는 키는 버리고 나머지는 켜짐")
        assertEquals(PushPrefs(), decodeWire(PushPrefs.serializer(), """{}"""))
    }

    // 〔WP-18〕 없으면: 대화방 스위치를 끈 기기가 다시 켜짐으로 읽히거나(키를 버림), 스위치를 누른 적 없는 저장이 판 9 와 다른 바이트(키 넷)를 보낸다.
    @Test
    fun pushPrefsTeamChatMissingIsOnAndOmittedWhenUnknown() {
        val missing = decodeWire(PushPrefs.serializer(), """{"message":true,"gomoku_invite":true,"feedback_reply":true}""")
        assertNull(missing.teamChat)
        assertTrue(missing.isTeamChatOn, "키가 없으면 켜짐")
        val off = decodeWire(PushPrefs.serializer(), """{"team_chat":false}""")
        assertEquals(PushPrefs(teamChat = false), off)
        assertFalse(off.isTeamChatOn)
        assertTrue(decodeWire(PushPrefs.serializer(), """{"team_chat":true}""").isTeamChatOn)
        // 모양이 틀린 값은 lossy — 없는 것과 같다(켜짐).
        assertNull(decodeWire(PushPrefs.serializer(), """{"team_chat":"nope"}""").teamChat)
        // 보낼 때: 모르면 세 키(판 9 바이트) · 누르면 넷. 〔판 16 다음 · A09〕 report_done 도 null 이면 뺀다.
        assertEquals("""{"feedback_reply":true,"gomoku_invite":true,"message":false}""", sortedBody(PushPrefs.serializer(), PushPrefs(message = false)))
        assertEquals(
            """{"feedback_reply":true,"gomoku_invite":true,"message":true,"team_chat":false}""",
            sortedBody(PushPrefs.serializer(), PushPrefs(teamChat = false)),
        )
        // 되읽기: 보낸 값이 그대로 돌아온다.
        assertEquals(PushPrefs(gomokuInvite = false, teamChat = true), decodeWire(PushPrefs.serializer(), sortedBody(PushPrefs.serializer(), PushPrefs(gomokuInvite = false, teamChat = true))))
    }

    // 없으면: 상태값 하나의 칸 이름이 어긋나 별명 검사 · 프로필 완성 · 집중 · 스위치 · 신고 결과가 늘 실패로 그려진다.
    @Test
    fun statusResponses() {
        val taken = decodeWire(DisplayNameCheckResponse.serializer(), """{"status":"taken"}""")
        assertEquals(RPCStatus.taken, RPCStatus.recognized(taken.status, RPCStatusWords.checkDisplayName))
        assertNull(RPCStatus.recognized(decodeWire(DisplayNameCheckResponse.serializer(), """{"status":"too_cute"}""").status, RPCStatusWords.checkDisplayName))
        assertEquals(CompleteProfileResponse("ok", "가나다"), decodeWire(CompleteProfileResponse.serializer(), """{"status":"ok","display_name":"가나다"}"""))
        assertEquals("age_required", RPCStatus.recognized("age_required", RPCStatusWords.completeProfile))
        assertNull(RPCStatus.recognized("age_required", RPCStatusWords.checkDisplayName))
        assertEquals(FocusModeResponse("denied", null), decodeWire(FocusModeResponse.serializer(), """{"status":"denied"}"""))
        assertEquals(FocusModeResponse("ok", true), decodeWire(FocusModeResponse.serializer(), """{"status":"ok","focus_mode":true}"""))
        val vis = decodeWire(SetRankVisibilityResponse.serializer(), """{"status":"ok","rank":{"minigame":{"group":false,"global":true}}}""")
        assertEquals(RankSwitchPair(false, true), vis.rank?.minigame)
        assertEquals(ReportTargetResponse("ok", "r-1"), decodeWire(ReportTargetResponse.serializer(), """{"status":"ok","report_id":"r-1"}"""))
        assertEquals(ReportTargetResponse("rate_limit"), decodeWire(ReportTargetResponse.serializer(), """{"status":"rate_limit","blocked":false}"""))
    }

    // 없으면: 공지 묶음의 대상 그룹(team_ids) · 링크 칸이 빠진다. 모양은 §13-7(11-26 고정) `{status, items:[{v,id,title,body,link_url,link_label,team_ids}]}`.
    @Test
    fun appNoticeFeed() {
        val feed = decodeWire(
            AppNoticeFeed.serializer(),
            """{"status":"ok","items":[{"v":1,"id":"n1","title":"알림","body":"본문","link_url":"https://example.invalid","link_label":"보기","team_ids":["t1"]},{"v":2,"id":"n2","team_ids":null}]}""",
        )
        assertEquals(listOf("n1", "n2"), feed.items?.map { it.id })
        assertEquals(listOf("t1"), feed.items?.get(0)?.teamIds)
        assertEquals("보기", feed.items?.get(0)?.linkLabel)
        assertNull(feed.items?.get(1)?.teamIds, "null = 모두에게")
    }

    // 없으면: 가입 메타가 `age14`(밑줄 없음)로 나가 서버 트리거가 만 14세 확인을 못 찍는다. checkcore 초안 골든(정렬 키)과 같은 바이트.
    @Test
    fun signUpMetadataGolden() {
        assertEquals("""{"age_14":true,"display_name":"가","terms_version":"2026-12-01"}""",
            sortedBody(SignUpMetadata.serializer(), SignUpMetadata(displayName = "가", termsVersion = "2026-12-01")))
        assertEquals("""{"data":{"age_14":true,"display_name":"가","terms_version":"2026-12-01"},"email":"a@example.invalid","password":"pw"}""",
            sortedBody(SignUpWithTermsRequest.serializer(), SignUpWithTermsRequest("a@example.invalid", "pw", SignUpMetadata("가", termsVersion = "2026-12-01"))))
    }

    // 없으면(기존 모델 확인): checkcore 초안의 register_device 골든과 지금 Kotlin 본문이 갈린 것을 모른다 — nil 칸은 키가 빠진다.
    @Test
    fun existingRegisterDeviceMatchesDraftGolden() {
        assertEquals("""{"p_app_build":142,"p_installation_id":"i","p_platform":"macos"}""",
            sortedBody(RegisterDeviceRequest.serializer(), RegisterDeviceRequest("i", "macos", 142)))
    }

    // 없으면: report_target 키 정책이 흔들린다. 고정 서명(§13-6 J)은 p_kind · p_reason 만 기본값이 없고 넷은 default null —
    // checkcore P6 · wbs 덧붙임 3 ⑦ 대로 넷은 **값이 있을 때만 키**(JSON null 을 싣지 않는다), 둘은 늘.
    @Test
    fun reportTargetOptionalKeysOnlyWhenPresent() {
        assertEquals(
            """{"p_kind":"team_chat","p_reason":"spam","p_ref":"123","p_team_id":"t1"}""",
            sortedBody(ReportTargetRequest.serializer(), ReportTargetRequest(ReportTargetKind.teamChat, null, "123", "t1", "spam", null)),
        )
        assertEquals(
            """{"p_detail":"설명","p_kind":"profile","p_reason":"other","p_target_user":"u1"}""",
            sortedBody(ReportTargetRequest.serializer(), ReportTargetRequest(ReportTargetKind.profile, "u1", null, null, "other", "설명")),
        )
        assertEquals(
            """{"p_kind":"team_name","p_reason":"other"}""",
            sortedBody(ReportTargetRequest.serializer(), ReportTargetRequest(pKind = ReportTargetKind.teamName, pReason = "other")),
        )
        assertEquals(
            """{"p_detail":"d","p_kind":"duel_match","p_reason":"spam","p_ref":"m1","p_target_user":"u1","p_team_id":"t1"}""",
            sortedBody(ReportTargetRequest.serializer(), ReportTargetRequest(ReportTargetKind.duelMatch, "u1", "m1", "t1", "spam", "d")),
        )
    }

    @Test
    fun otherRequestBodies() {
        assertEquals("""{"p_age_confirmed":true,"p_display_name":"가","p_terms_version":"2026-12-01"}""",
            sortedBody(CompleteProfileRequest.serializer(), CompleteProfileRequest("가", true, "2026-12-01")))
        assertEquals("{}", sortedBody(ConfirmAgeRequest.serializer(), ConfirmAgeRequest()))
        assertEquals("""{"p_terms_version":"2026-12-01"}""", sortedBody(ConfirmAgeRequest.serializer(), ConfirmAgeRequest("2026-12-01")))
        assertEquals("""{"p_name":"가나다"}""", sortedBody(DisplayNameRequest.serializer(), DisplayNameRequest("가나다")))
        assertEquals("""{"p_on":false}""", sortedBody(OnOffRequest.serializer(), OnOffRequest(false)))
        assertEquals("""{"p_board":"token","p_on":true,"p_scope":"global"}""",
            sortedBody(SetRankVisibilityRequest.serializer(), SetRankVisibilityRequest(RankBoardKind.token, RankScope.global, true)))
        assertEquals("""{"p_platform":"android"}""", sortedBody(PlatformRequest.serializer(), PlatformRequest(NoticePlatform.android)))
    }

    /** 〔판 16 다음 · A09〕 report_done: 받으면 그 값 · 없으면 null · 보낼 때 null 이면 키를 뺀다(아이폰 1.0.27 PushPrefs.reportDone 과 같은 바이트). */
    @Test
    fun pushPrefsReportDoneIsOmittedUntilSet() {
        assertEquals(false, decodeWire(PushPrefs.serializer(), """{"report_done":false}""").reportDone)
        assertNull(decodeWire(PushPrefs.serializer(), """{"message":true}""").reportDone)
        assertEquals(
            """{"feedback_reply":false,"gomoku_invite":true,"message":true,"report_done":false}""",
            sortedBody(PushPrefs.serializer(), PushPrefs(feedbackReply = false, reportDone = false)),
        )
    }
}
