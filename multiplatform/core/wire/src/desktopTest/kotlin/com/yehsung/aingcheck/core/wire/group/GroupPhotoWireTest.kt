// 계약: .claude/group-photo-1206/CONTRACT.md §2-1 · §2-2 · §2-4 · §8-3-12 · HANDOFF-android 8절 core/wire
// 〔판 13 · 그룹 사진〕 경로 꼴 · 공개 주소 · 응답 칸 읽기. 비교 기준선은 늘 한 칸만 다른 입력.
package com.yehsung.aingcheck.core.wire.group

import com.yehsung.aingcheck.core.wire.messages.GroupPhotoPath
import com.yehsung.aingcheck.core.wire.models.GroupList
import com.yehsung.aingcheck.core.wire.models.GroupPhotoBeginResponse
import com.yehsung.aingcheck.core.wire.models.GroupPhotoResponse
import com.yehsung.aingcheck.core.wire.models.GroupPhotoReason
import com.yehsung.aingcheck.core.wire.models.GroupPreviewResponse
import com.yehsung.aingcheck.core.wire.models.LeaguePage
import com.yehsung.aingcheck.core.wire.models.PublicGroupPage
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.RPCStatusWords
import com.yehsung.aingcheck.core.wire.models.ReportTargetKind
import com.yehsung.aingcheck.core.wire.models.TeamSetPhotoRequest
import com.yehsung.aingcheck.core.wire.models.toLeaderboardPage
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class GroupPhotoWireTest {
    private val good = "0f8fad5b-d9cb-469f-a165-70867728950e.jpg"

    // 없으면: 서버가 내준 경로가 아닌 글자(폴더 · 다른 확장자 · 대문자)로 공개 주소를 지어 남의 파일이나 없는 파일을 부른다.
    @Test
    fun pathShapeAcceptsOnlyServerV4Jpg() {
        assertTrue(GroupPhotoPath.isServerShaped(good), "기준선")
        for (bad in listOf(
            good.uppercase().replace(".JPG", ".jpg"), // 대문자
            good.replaceRange(14, 15, "1"),          // 셋째 묶음 첫 글자 1(v1)
            good.replaceRange(19, 20, "c"),          // 넷째 묶음 첫 글자 c
            good.replace(".jpg", ".png"),
            "a/$good",
            "$good\n",
            "/$good",
            "",
        )) assertFalse(GroupPhotoPath.isServerShaped(bad), "거절: '$bad'")
        assertFalse(GroupPhotoPath.isServerShaped(null))
    }

    @Test
    fun publicUrlNeedsBaseAndShape() {
        assertEquals("https://golden.invalid/storage/v1/object/public/team-photos/$good", GroupPhotoPath.publicURL("https://golden.invalid", good))
        assertNull(GroupPhotoPath.publicURL(null, good))
        assertNull(GroupPhotoPath.publicURL("", good))
        assertNull(GroupPhotoPath.publicURL("https://golden.invalid", "a/$good"), "꼴 틀리면 짓지 않는다")
        assertEquals("/storage/v1/object/team-photos/$good", GroupPhotoPath.objectEndpoint(good))
        assertEquals(491_520, GroupPhotoPath.maxUploadBytes)
        assertEquals(listOf(85, 80, 75, 70), GroupPhotoPath.qualities)
        assertEquals(384, GroupPhotoPath.side)
    }

    // 없으면: team_mine 의 사진 칸이 버려져 그룹 표지가 늘 첫 글자 네모다. 형 틀린 칸은 그 칸만 null(줄은 산다).
    @Test
    fun teamMinePhotoFields() {
        fun row(extra: String) = decodeWire(GroupList.serializer(), """{"status":"ok","mode":"group","teams":[{"team_id":"t1","name":"우리"$extra}]}""").groups.single()
        val full = row(""","photo_path":"$good","photo_hidden":false,"photo_locked":true,"photo_mine":true""")
        assertEquals(good, full.photoPath)
        assertEquals(false, full.photoHidden)
        assertEquals(true, full.photoLocked)
        assertEquals(true, full.photoMine)
        val none = row("")
        assertNull(none.photoPath); assertNull(none.photoHidden); assertNull(none.photoLocked); assertNull(none.photoMine)
        val wrong = row(""","photo_path":3,"photo_locked":"yes"""")
        assertEquals("t1", wrong.teamId, "형 틀려도 줄은 산다")
        assertNull(wrong.photoPath); assertNull(wrong.photoLocked)
        // 가린 모양(§8-3-12): 경로 없이 가림. 기준선은 photo_hidden 만 거짓.
        val hidden = row(""","photo_path":null,"photo_hidden":true""")
        assertNull(hidden.photoPath); assertEquals(true, hidden.photoHidden)
        assertEquals(false, row(""","photo_path":null,"photo_hidden":false""").photoHidden)
        // 보낸 요청 줄.
        val out = decodeWire(GroupList.serializer(), """{"status":"ok","teams":[],"requests_out":[{"request_id":"r1","team_id":"p","name":"남","photo_path":"$good"}]}""")
        assertEquals(good, out.requestsOut?.single()?.photoPath)
    }

    @Test
    fun previewPublicListAndLeagueCarryPhotoPath() {
        val preview = decodeWire(GroupPreviewResponse.serializer(), """{"status":"ok","team":{"name":"소마","member_count":79,"visibility":"private","photo_path":"$good"}}""")
        assertEquals(good, preview.team?.photoPath)
        val page = decodeWire(PublicGroupPage.serializer(), """{"status":"ok","items":[{"team_id":"a","name":"가","photo_path":"$good"},{"team_id":"b","name":"나"}]}""")
        assertEquals(listOf(good, null), page.items?.map { it.photoPath })
        val league = decodeWire(LeaguePage.serializer(), """{"status":"ok","rows":[{"team_id":"t1","name":"우리","photo_path":"$good"},{"team_id":"t2","name":"남"}]}""")
        assertEquals(listOf(good, null), league.toLeaderboardPage(0).entries.map { it.photoPath }, "기준선: 키만 뺀 줄은 null")
    }

    @Test
    fun beginAndSetResponses() {
        val ok = decodeWire(GroupPhotoBeginResponse.serializer(), """{"status":"ok","path":"$good","expires_at":"2026-12-07T01:00:00Z"}""")
        assertEquals(RPCStatus.ok, RPCStatus.recognized(ok.status, RPCStatusWords.teamPhotoBegin))
        assertEquals(good, ok.path)
        val limited = decodeWire(GroupPhotoBeginResponse.serializer(), """{"status":"rate_limited","retry_after_seconds":3600}""")
        assertEquals(RPCStatus.rateLimited, RPCStatus.recognized(limited.status, RPCStatusWords.teamPhotoBegin))
        assertEquals(3600L, limited.retryAfterSeconds)
        assertNull(decodeWire(GroupPhotoBeginResponse.serializer(), """{"status":"rate_limited","retry_after_seconds":"x"}""").retryAfterSeconds)

        val set = decodeWire(GroupPhotoResponse.serializer(), """{"status":"ok","team":{"team_id":"t1","name":"우리","photo_path":"$good"}}""")
        assertEquals(good, assertNotNull(set.team).photoPath)
        val locked = decodeWire(GroupPhotoResponse.serializer(), """{"status":"forbidden","reason":"photo_locked"}""")
        assertEquals(RPCStatus.forbidden, RPCStatus.recognized(locked.status, RPCStatusWords.teamSetPhoto))
        assertEquals(GroupPhotoReason.photoLocked, locked.reason)
        val bad = decodeWire(GroupPhotoResponse.serializer(), """{"status":"invalid_photo","reason":"bad_file"}""")
        assertEquals(RPCStatus.invalidPhoto, RPCStatus.recognized(bad.status, RPCStatusWords.teamSetPhoto))
        assertEquals(GroupPhotoReason.badFile, bad.reason)
    }

    @Test
    fun setPhotoBodyAndReportKind() {
        assertEquals("""{"p_path":"$good","p_team_id":"t"}""", sortedBody(TeamSetPhotoRequest.serializer(), TeamSetPhotoRequest("t", good)))
        assertEquals("team_photo", ReportTargetKind.teamPhoto)
    }
}
