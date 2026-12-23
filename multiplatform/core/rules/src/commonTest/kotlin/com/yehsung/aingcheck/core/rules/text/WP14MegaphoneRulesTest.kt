// 계약: server-contract.md §3-8 · §1-1(megaphone_team_cooldown_s 300 · megaphone_user_cooldown_s 600) · §5-1 · §13-6 F · §13-7 ⑦ (g1) ·
//       서버 초안 G05 send_megaphone · megaphone_info · megaphone_inbox · megaphone_feed 응답 모양 · WBS WP-14 시험
// 〔판 10 · WP-14〕 확성기 규칙 — 그룹 대기를 사람당으로 접지 않는다(회귀) · 새 상태값 문구 · p_team_id 는 값이 있을 때만 · 범위 막기 · quiet · 탈퇴한 보낸 사람.
// 비교 기준선은 언제나 다른 입력이다(memory comparison-baseline-must-differ): 같은 응답의 scope team/self · quiet true/false · from_deleted true/false.
package com.yehsung.aingcheck.core.rules.text

import com.yehsung.aingcheck.core.rules.format.parseSwiftJson
import com.yehsung.aingcheck.core.wire.messages.MegaphoneFeedRow
import kotlinx.serialization.json.Json
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class WP14MegaphoneRulesTest {
    private val now = 1_796_083_200.0

    private fun send(json: String) = MegaphoneSendResponse.decode(parseSwiftJson(json))
    private fun info(json: String) = MegaphoneInfoResponse.decode(parseSwiftJson(json))

    /** group 모드 서버(G05) 정보 — 그룹 대기 [team] 초 · 사람 대기 [self] 초(긴 쪽이 cooldown_remaining_seconds · cooldown_scope). */
    private fun groupInfo(team: Long, self: Long): String {
        val remaining = maxOf(team, self)
        val scope = when {
            team > 0 && team >= self -> "\"team\""
            self > 0 -> "\"self\""
            else -> "null"
        }
        return """{"status":"ok","enabled":true,"price":30,"cooldown_seconds":600,"cooldown_remaining_seconds":$remaining,""" +
            """"global_cooldown_seconds":0,"global_cooldown_remaining_seconds":0,"team_id":"g-1","team_cooldown_seconds":300,""" +
            """"team_cooldown_remaining_seconds":$team,"cooldown_scope":$scope,"recipients":5,"max_length":197,"ruby_balance":90}"""
    }

    // ---------------------------------------------------------------- 그룹 대기 — 사람당으로 접지 않는다(회귀)

    @Test
    fun teamCooldownSendIsNotFoldedIntoPersonal() {
        // G05 send_megaphone 의 group 모드 cooldown 응답 그대로(scope · cooldown_scope 둘 다).
        val team = MegaphoneSendOutcome.from(send("""{"status":"cooldown","scope":"team","cooldown_scope":"team","cooldown_seconds":300,"retry_after_seconds":200}"""))
        assertEquals(MegaphoneSendOutcome.cooldown(200, MegaphoneCooldownScope.team), team)
        team as MegaphoneSendOutcome.cooldown
        assertTrue(team.scope.isShared)
        val before = MegaphoneInfo.from(info(groupInfo(team = 0, self = 0)), now)!!
        val left = MegaphoneRules.cooldownSecondsAfter(team, before)
        assertEquals("이 그룹 다음 확성기까지 4분" to true, MegaphoneText.notice(team, left))
        val after = MegaphoneRules.infoAfter(team, before, now)!!
        assertNull(after.cooldownEndsAt, "그룹 대기가 사람당 칸으로 접혔다")
        assertEquals(now + 200, after.teamCooldownEndsAt)
        assertEquals("이 그룹 다음 확성기까지 4분", after.cooldownLine(now))
        assertEquals("이 그룹 다음 확성기까지 4분", MegaphoneRules.infoLine(false, after, false, now))

        // 기준선: 같은 응답인데 scope self — 사람당 문구 · 사람당 칸.
        val self = MegaphoneSendOutcome.from(send("""{"status":"cooldown","scope":"self","cooldown_scope":"self","cooldown_seconds":600,"retry_after_seconds":200}"""))
        assertEquals(MegaphoneSendOutcome.cooldown(200, MegaphoneCooldownScope.personal), self)
        assertEquals("4분 뒤에 다시 보낼 수 있어요" to true, MegaphoneText.notice(self, 200))
        val selfAfter = MegaphoneRules.infoAfter(self, before, now)!!
        assertEquals(now + 200, selfAfter.cooldownEndsAt)
        assertNull(selfAfter.teamCooldownEndsAt)
    }

    @Test
    fun cooldownScopeKeyAloneIsRead() {
        // scope 키 없이 cooldown_scope 만 와도 그룹 대기(계약 글자) — 남은 초가 없으면 아는 정보의 그룹 대기(300)로 센다.
        val outcome = MegaphoneSendOutcome.from(send("""{"status":"cooldown","cooldown_scope":"team"}""")) as MegaphoneSendOutcome.cooldown
        assertEquals(MegaphoneCooldownScope.team, outcome.scope)
        val known = MegaphoneInfo.from(info(groupInfo(team = 0, self = 0)), now)!!
        assertEquals(300, MegaphoneRules.cooldownSecondsAfter(outcome, known))
        // 옛 서버(키 둘 다 없음)는 그대로 사람당.
        assertEquals(MegaphoneCooldownScope.personal, (MegaphoneSendOutcome.from(send("""{"status":"cooldown"}""")) as MegaphoneSendOutcome.cooldown).scope)
        assertEquals(MegaphoneCooldownScope.team, MegaphoneCooldownScope.of("team"))
        assertEquals(MegaphoneCooldownScope.personal, MegaphoneCooldownScope.of("weird"))
    }

    @Test
    fun groupInfoLineSaysWhichWindowBlocks() {
        // 그룹 대기가 더 길다 → 그룹 문구.
        val teamLonger = MegaphoneInfo.from(info(groupInfo(team = 250, self = 100)), now)!!
        assertEquals(250, teamLonger.teamCooldownRemaining(now))
        assertEquals(250, teamLonger.cooldownRemaining(now))
        assertEquals("이 그룹 다음 확성기까지 5분", MegaphoneRules.infoLine(false, teamLonger, false, now))
        // 기준선: 사람 대기가 더 길다 → 사람당 문구(그룹 몫 100 은 덮인다).
        val selfLonger = MegaphoneInfo.from(info(groupInfo(team = 100, self = 250)), now)!!
        assertEquals("5분 뒤에 다시 보낼 수 있어요", MegaphoneRules.infoLine(false, selfLonger, false, now))
        // 둘 다 끝났다 → 받는 사람 수.
        val open = MegaphoneInfo.from(info(groupInfo(team = 0, self = 0)), now)!!
        assertEquals("지금 보내면 5명의 화면에 떠요", MegaphoneRules.infoLine(false, open, false, now))
        // 새 칸 없이 scope 'team' 만 와도 남은 시간 전부가 그룹 몫.
        val scopeOnly = MegaphoneInfo.from(info("""{"status":"ok","price":30,"recipients":5,"cooldown_remaining_seconds":61,"cooldown_scope":"team"}"""), now)!!
        assertEquals("이 그룹 다음 확성기까지 2분", scopeOnly.cooldownLine(now))
        // 보낸 뒤: 사람당 600 · 그룹 300 두 창이 함께 선다(긴 사람당이 말한다).
        val sent = MegaphoneRules.infoAfter(MegaphoneSendOutcome.sent(5, false), open, now)!!
        assertEquals(now + 300, sent.teamCooldownEndsAt)
        assertEquals("10분 뒤에 다시 보낼 수 있어요", sent.cooldownLine(now))
        // legacy 서버 정보(새 칸 없음)는 판 9 와 같은 값.
        val legacy = info("""{"status":"ok","enabled":true,"price":30,"cooldown_seconds":600,"cooldown_remaining_seconds":0,"recipients":9,"max_length":197}""")
        assertNull(legacy.teamId)
        assertNull(legacy.teamCooldownSeconds)
        assertNull(MegaphoneInfo.from(legacy, now)!!.teamCooldownEndsAt)
        // 새 칸 모양이 틀려도 옛 칸 디코드는 산다(관대).
        val odd = info("""{"status":"ok","price":30,"recipients":9,"team_cooldown_seconds":"x","team_id":5}""")
        assertNull(odd.teamCooldownSeconds)
        assertEquals(30, odd.price)
    }

    // ---------------------------------------------------------------- 새 상태값

    @Test
    fun newStatusesHaveTheirOwnTexts() {
        val notMember = MegaphoneSendOutcome.from(send("""{"status":"not_member"}"""))
        assertEquals(MegaphoneSendOutcome.notMember, notMember)
        assertEquals("그 그룹에 없어요" to true, MegaphoneText.notice(notMember, 0))
        val forbidden = MegaphoneSendOutcome.from(send("""{"status":"forbidden_word"}"""))
        assertEquals(MegaphoneSendOutcome.forbiddenWord, forbidden)
        assertEquals(MessageNoticeText.forbiddenWord to true, MegaphoneText.notice(forbidden, 0))
        val suspended = MegaphoneSendOutcome.from(send("""{"status":"suspended"}"""))
        assertEquals(MegaphoneSendOutcome.suspended, suspended)
        assertEquals("계정이 정지돼 지금은 확성기를 보낼 수 없어요" to true, MegaphoneText.notice(suspended, 0))
        // 기준선: 모르는 값은 여전히 일반 실패.
        assertEquals(MegaphoneSendOutcome.failed, MegaphoneSendOutcome.from(send("""{"status":"weird"}""")))
        assertEquals(MegaphoneText.failed, MegaphoneText.notice(MegaphoneSendOutcome.failed, 0).first)
        // 새 상태값은 정보를 바꾸지 않는다.
        val known = MegaphoneInfo.from(info(groupInfo(team = 0, self = 0)), now)!!
        for (o in listOf(notMember, forbidden, suspended)) assertEquals(known, MegaphoneRules.infoAfter(o, known, now))
    }

    @Test
    fun groupConfirmNamesTheGroup() {
        assertEquals("루비 30개로 '호두 연구소' 5명에게 보낼까요?", MegaphoneText.confirmGroup(30, "호두 연구소", 5))
        assertEquals("루비 30개로 5명에게 보낼까요?", MegaphoneText.confirm(30, 5))
        assertEquals("고른 그룹 사람들 화면에 크게 떠요 · 집중 중인 사람은 빼요", MegaphoneText.groupExplainer)
        assertEquals("그룹에 들어가면 보낼 수 있어요", MegaphoneText.personal)
    }

    // ---------------------------------------------------------------- p_team_id 는 값이 있을 때만

    @Test
    fun teamKeyOnlyWhenPresent() {
        assertEquals(Json.parseToJsonElement("""{"p_body":"안녕","p_request_id":"r1"}"""), SendMegaphoneRequest("안녕", "r1").body())
        assertEquals(setOf("p_body", "p_request_id"), SendMegaphoneRequest("안녕", "r1").body().keys)
        assertEquals(Json.parseToJsonElement("""{"p_body":"안녕","p_request_id":"r1","p_team_id":"g-1"}"""), SendMegaphoneRequest("안녕", "r1", "g-1").body())
    }

    // ---------------------------------------------------------------- 범위 막기(정지 · 개인 · 그룹 모름)

    @Test
    fun scopeBlockOrderAndGate() {
        assertEquals(MegaphoneText.suspended, MegaphoneRules.scopeBlock(groupMode = false, groupsLoaded = true, groupCount = 1, suspended = true, teamID = null))
        assertEquals(MegaphoneText.suspended, MegaphoneRules.scopeBlock(groupMode = true, groupsLoaded = true, groupCount = 0, suspended = true, teamID = null))
        assertEquals(MegaphoneText.personal, MegaphoneRules.scopeBlock(groupMode = true, groupsLoaded = true, groupCount = 0, suspended = false, teamID = null))
        assertEquals(MegaphoneText.loadingGroups, MegaphoneRules.scopeBlock(groupMode = true, groupsLoaded = false, groupCount = 0, suspended = false, teamID = null))
        assertNull(MegaphoneRules.scopeBlock(groupMode = true, groupsLoaded = true, groupCount = 2, suspended = false, teamID = "g-1"))
        // legacy 는 소속과 무관(판 9 — 팀 없는 사람도 앱 전체로 보낸다).
        assertNull(MegaphoneRules.scopeBlock(groupMode = false, groupsLoaded = true, groupCount = 0, suspended = false, teamID = null))

        val open = MegaphoneInfo.from(info(groupInfo(team = 0, self = 0)), now)!!
        val blocked = MegaphoneRules.requestSend(false, true, false, "안녕", open, false, 100, now, MegaphoneText.personal)
        assertEquals(MegaphoneSendGate.notice(MegaphoneText.personal, true), blocked)
        assertEquals(MegaphoneText.personal, MegaphoneRules.infoLine(false, open, false, now, MegaphoneText.personal))
        // 기준선: 막기가 없으면 확인 단계.
        assertEquals(MegaphoneSendGate.confirm, MegaphoneRules.requestSend(false, true, false, "안녕", open, false, 100, now))
    }

    // ---------------------------------------------------------------- 배너 quiet(A-19)

    @Test
    fun inboxQuietReachesTheBanner() {
        fun row(id: String, quiet: String?) = """{"message_id":"msg-$id","megaphone_id":"mega-$id","sender_id":"s","sender_display_name":"보낸이",""" +
            """"sender_avatar_url":null,"body":"안녕","created_at":null,"created_epoch":1796083100""" + (quiet?.let { ""","quiet":$it""" } ?: "") + "}"
        val banners = MegaphoneInboxItem.banners(parseSwiftJson("[" + listOf(row("a", "true"), row("b", "false"), row("c", null), row("d", "\"x\"")).joinToString(",") + "]"))
        assertEquals(listOf("mega-a", "mega-b", "mega-c", "mega-d"), banners.map { it.megaphoneID }, "모양이 틀린 quiet 가 줄을 버렸다")
        assertEquals(listOf(true, false, false, false), banners.map { it.isQuiet })
        // false · 없음 · 이상함은 모두 false(〔WP-20〕 공용 층 Swift `MegaphoneBanner.quiet: Bool` 과 같은 꼴 — 다시 뽑은 골든이 싣는다).
        assertEquals(listOf(true, false, false, false), banners.map { it.quiet })
        // 같은 확성기를 푸시 자리값(quiet 모름 = false) 위에 얹어도 조용함이 남는다 — 어느 쪽 차례로 얹어도(Swift `quiet || newer.quiet`).
        val pushed = banners[0].copy(quiet = false)
        assertTrue(pushed.merged(banners[0]).isQuiet)
        assertTrue(banners[0].merged(pushed).isQuiet, "푸시 자리값이 inbox 의 조용함을 지웠다")
        assertFalse(banners[1].merged(pushed.copy(megaphoneID = "mega-b")).isQuiet)
    }

    // ---------------------------------------------------------------- 지난 확성기 줄(탈퇴한 보낸 사람 · 그룹)

    @Test
    fun feedRowDeletedSenderAndTeam() {
        val deleted = MegaphoneFeedDecode.item(
            MegaphoneFeedRow(megaphoneId = "m1", senderId = null, senderDisplayName = "탈퇴한 사용자", body = "안녕", createdEpochUs = 5_000_000,
                isMine = false, fromDeleted = true, teamId = "g-1"),
            me = "me",
        )!!
        assertTrue(deleted.fromDeleted)
        assertNull(deleted.senderID)
        assertEquals("탈퇴한 사용자", deleted.senderName)
        assertEquals("g-1", deleted.teamID)
        assertFalse(deleted.isOwn)
        // 서버가 이름을 비워도 '탈퇴한 사용자'(사람 이름 기본값 '사용자'가 아니다) · 남은 id 는 버린다.
        val blankName = MegaphoneFeedDecode.item(MegaphoneFeedRow(megaphoneId = "m2", senderId = "x", body = "안녕", createdEpochUs = 5, fromDeleted = true), "me")!!
        assertEquals(MegaphoneFeedText.deletedSender, blankName.senderName)
        assertNull(blankName.senderID)
        // 기준선: 탈퇴 아님 — 이름 · id 그대로, legacy 줄은 그룹 없음.
        val alive = MegaphoneFeedDecode.item(MegaphoneFeedRow(megaphoneId = "m3", senderId = "s", senderDisplayName = "보낸이", body = "안녕", createdEpochUs = 5), "me")!!
        assertFalse(alive.fromDeleted)
        assertEquals("s", alive.senderID)
        assertNull(alive.teamID)
    }
}
