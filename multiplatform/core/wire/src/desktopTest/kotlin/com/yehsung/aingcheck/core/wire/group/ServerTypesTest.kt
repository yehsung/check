// 계약: server-contract.md §2-1 · §3 공통 규칙 · §13-6 I (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §3-1 · §8
package com.yehsung.aingcheck.core.wire.group

import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.GateMode
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.PersonCard
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.RPCStatusResponse
import com.yehsung.aingcheck.core.wire.models.RPCStatusWords
import com.yehsung.aingcheck.core.wire.models.ServerCursor
import com.yehsung.aingcheck.core.wire.models.ServerInstant
import com.yehsung.aingcheck.core.wire.models.ServerMode
import com.yehsung.aingcheck.core.wire.models.Suspension
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** 열린 낱말 접기 · 시각 · 커서 · 사람 줄(person__card) · {status}. 픽스처는 계약 예와 checkcore 초안 시험의 JSON 이다(합성). */
class ServerTypesTest {
    // 없으면: 서버가 새 모드 낱말을 내는 날 그룹 화면이 열리거나(모르는 값을 group 으로) 막힌다. checkcore 초안 `{"mode":"hybrid"}` → legacy.
    @Test
    fun unknownModeFoldsToLegacy() {
        assertEquals(ServerMode.group, ServerMode.resolve("group"))
        assertEquals(ServerMode.legacy, ServerMode.resolve("legacy"))
        assertEquals(ServerMode.legacy, ServerMode.resolve("hybrid"))
        assertEquals(ServerMode.legacy, ServerMode.resolve(null))
        assertTrue(ServerMode.isGroup("group"))
        assertFalse(ServerMode.isGroup("GROUP"), "대소문자도 서버 글자 그대로만")
    }

    // 없으면: 옛 판 시험 낱말 `probe` 가 막기로 읽혀 운영 확인 중에 새 판이 닫힌다. probe · 모르는 값 · 없음 = off.
    @Test
    fun gateModeProbeIsOff() {
        assertEquals(GateMode.block, GateMode.normalized("block"))
        assertEquals(GateMode.off, GateMode.normalized(GateMode.probe))
        assertEquals(GateMode.off, GateMode.normalized("off"))
        assertEquals(GateMode.off, GateMode.normalized("BLOCK"))
        assertEquals(GateMode.off, GateMode.normalized(null))
    }

    // 없으면: 모르는 역할(`vice_captain`)에 그룹장 단추가 보인다. 모르는 역할 = 그룹원(단추를 숨기는 쪽).
    @Test
    fun unknownRoleFoldsToMemberAndHidesButtons() {
        assertEquals(GroupRole.member, GroupRole.resolve("vice_captain"))
        assertEquals(GroupRole.member, GroupRole.resolve(null))
        assertEquals(GroupRole.deputy, GroupRole.resolve("deputy"))
        assertTrue(GroupRole.canEditGoal("owner") && GroupRole.canEditGoal("deputy"))
        assertFalse(GroupRole.canEditGoal("member") || GroupRole.canEditGoal("vice_captain") || GroupRole.canEditGoal(null))
        assertTrue(GroupRole.canManageRequests("deputy"))
        assertTrue(GroupRole.canEditSettings("owner"))
        assertFalse(GroupRole.canEditSettings("deputy"), "이름·공개·넘기기·해산은 그룹장만")
    }

    // 없으면: 모르는 status 가 특정 갈래(성공 · '승인 대기')로 잘못 그려진다. 모르는 낱말은 null → 화면의 일반 실패 문구.
    @Test
    fun unknownStatusIsNotRecognized() {
        assertEquals("requested", RPCStatus.recognized("requested", RPCStatusWords.teamJoin))
        assertNull(RPCStatus.recognized("brand_new_word", RPCStatusWords.teamJoin))
        assertNull(RPCStatus.recognized(null, RPCStatusWords.teamJoin))
        assertNull(RPCStatus.recognized("invalid_photo", RPCStatusWords.teamChatSend), "글 보내기에는 사진 낱말이 없다")
        assertEquals("invalid_photo", RPCStatus.recognized("invalid_photo", RPCStatusWords.teamChatSendPhoto))
        assertEquals(RPCStatusWords.teamJoin, RPCStatusWords.teamJoinPublic)
        // §13-6 A: legacy 에서 not_enabled 를 내는 함수들
        for (words in listOf(RPCStatusWords.teamPreview, RPCStatusWords.teamStatusBoard, RPCStatusWords.teamPersonRanking,
            RPCStatusWords.teamCreate, RPCStatusWords.teamKick, RPCStatusWords.teamChatPage)) {
            assertTrue(RPCStatus.notEnabled in words)
        }
        assertFalse(RPCStatus.notEnabled in RPCStatusWords.teamLeague, "team_league 는 legacy 에서도 ok")
        assertTrue(RPCStatus.isOK("ok") && !RPCStatus.isOK("OK") && !RPCStatus.isOK(null))
    }

    // 없으면: 마이크로초 · +00:00 꼴 시각이 null 이 되어 '근무 중 몇 분'이 사라진다(Swift 기본 ISO 포매터 함정).
    @Test
    fun serverInstantReadsMicrosecondsAndOffsets() {
        val plain = assertNotNull(ServerInstant.parse("2026-12-01T00:00:00Z"))
        assertEquals(1_796_083_200.0, plain.timeIntervalSince1970)
        val offset = assertNotNull(ServerInstant.parse("2026-12-01T09:00:00+09:00"))
        assertEquals(plain, offset)
        val micro = assertNotNull(ServerInstant.parse("2026-12-01T00:00:00.123456+00:00"))
        assertTrue(abs(micro.timeIntervalSince(plain) - 0.123456) < 0.001, "소수초 ${micro.timeIntervalSince(plain)}")
        assertNull(ServerInstant.parse("어제"))
        assertNull(ServerInstant.parse(null))
    }

    // 없으면: 커서가 글자로 오는 서버에서 다음 쪽이 끊기거나, 불·null 이 커서로 실려 PostgREST 가 400 을 낸다.
    @Test
    fun opaqueCursorKeepsTextOrNumber() {
        assertEquals(JsonPrimitive("opaque-abc"), ServerCursor.of(JsonPrimitive("opaque-abc")))
        assertEquals(JsonPrimitive(12), ServerCursor.of(JsonPrimitive(12)))
        assertNull(ServerCursor.of(JsonNull))
        assertNull(ServerCursor.of(JsonPrimitive(true)))
        assertNull(ServerCursor.of(JsonObject(emptyMap())))
        assertEquals(12L, ServerCursor.long(JsonPrimitive(12)))
        assertEquals(9_007_199_254_740_993L, ServerCursor.long(JsonPrimitive(9_007_199_254_740_993L)))
        assertEquals(34L, ServerCursor.long(JsonPrimitive("34")))
        assertNull(ServerCursor.long(JsonPrimitive("opaque-abc")))
        assertNull(ServerCursor.long(JsonPrimitive("١٢")), "ASCII 숫자만(플랫폼 숫자 판정 금지)")
        assertNull(ServerCursor.long(null))
    }

    // 없으면: 그룹 밖 사람(사진·상태메시지·집중 null)의 줄이 디코드 실패로 사라진다 — §13-6 I '키는 늘 다 있고 값만 null'.
    @Test
    fun personCardOutsideGroupHasNullsAndOperatorBadge() {
        val outside = decodeWire(
            PersonCard.serializer(),
            """{"user_id":"u1","display_name":"가","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}""",
        )
        assertEquals(PersonCard(userId = "u1", displayName = "가", character = "fox"), outside)
        assertFalse(outside.isOperator)
        val op = decodeWire(PersonCard.serializer(), """{"user_id":"u2","display_name":"운영자","badge":"operator","focus_mode":"yes","future":1}""")
        assertTrue(op.isOperator)
        assertNull(op.focusMode, "형이 틀린 칸은 그 칸만 null")
        assertFailsWith<Exception> { decodeWire(PersonCard.serializer(), """{"display_name":"id 없음"}""") }
    }

    @Test
    fun suspensionAndStatusResponse() {
        assertEquals(Suspension(until = null, reason = "스팸"), decodeWire(Suspension.serializer(), """{"until":null,"reason":"스팸"}"""))
        assertEquals("2026-12-31T00:00:00Z", decodeWire(Suspension.serializer(), """{"until":"2026-12-31T00:00:00Z"}""").until)
        // 쓰기 길(서버 문 계정별 저장본) — 값이 있는 칸만 싣고, 같은 직렬화기로 다시 읽으면 같다.
        for (s in listOf(Suspension(), Suspension(reason = "스팸"), Suspension("2026-12-31T00:00:00Z", "스팸"))) {
            assertEquals(s, decodeWire(Suspension.serializer(), SwiftJson.encode(Suspension.serializer(), s)))
            assertEquals(s.toJson().toString(), SwiftJson.encode(Suspension.serializer(), s))
        }
        assertEquals("""{"reason":"스팸"}""", SwiftJson.encode(Suspension.serializer(), Suspension(null, "스팸")))
        assertTrue(decodeWire(RPCStatusResponse.serializer(), """{"status":"ok","extra":true}""").isOK)
        assertEquals(RPCStatusResponse(null), decodeWire(RPCStatusResponse.serializer(), """{"status":7}"""))
        assertFalse(decodeWire(RPCStatusResponse.serializer(), """{}""").isOK)
    }
}
