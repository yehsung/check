// 〔판 10 · WP-18〕 새 푸시 아홉(+ report_admin) 순수 판정: kind 별 data 글자 → 채널 · 태그 · 라우트 · 제목 대체 · 모르는/위험 id 버림.
// 입력: 서버 초안 골든(.claude/restructure-1125/server-drafts/edge/push-send/fixtures/fcm-golden/*.json — G07 20261127100700 · 07a 20261127100750
// 초안 트리거 실출력을 push-send 가 FCM data 로 옮긴 글자, 11-26 하네스)의 `message.data` 와 `message.android.collapse_key` 를 그대로 옮겼다.
// 저장소 정본(contract/push/payloads)에 판 10 실출력이 오면 그 파일로 바꾼다(NotificationSpecContractTest 머리말).
package com.yehsung.aingcheck.android.push

import com.yehsung.aingcheck.android.routing.AingDuelGame
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class NotificationSpecWp18Test {
    companion object {
        /** 판 10 새 채널 아홉(계약 §5-2 kind 글자 그대로 — report_admin 은 채널이 아니다). */
        val NEW_KINDS: Set<String> = setOf(
            "team_chat", "team_join_request", "team_join_result",
            "tetris_invite", "reversi_invite", "crossy_duel_invite", "alkkagi_invite", "rummy_invite", "mahjong_invite",
        )

        const val TEAM = "0c0c0000-0000-4000-8000-00000000c701"
        const val SENDER = "dddd0000-0000-4000-8000-000000000002"

        /** 초안 골든 data(전부 문자열 — push-send buildFcmMessage). */
        val TEAM_CHAT = mapOf(
            "body" to "보낸사람: 오늘 저녁 같이 먹어요", "category" to "TEAM_CHAT", "from_display_name" to "보낸사람", "message_id" to "7001",
            "preview" to "오늘 저녁 같이 먹어요", "team_id" to TEAM, "team_name" to "우리 그룹", "thread_id" to "team_chat:$TEAM",
            "title" to "우리 그룹", "type" to "team_chat",
        )
        val TEAM_JOIN_REQUEST = mapOf(
            "body" to "요청한사람님이 우리 그룹에 들어오고 싶어 해요", "category" to "TEAM_JOIN_REQUEST",
            "request_id" to "0c0c0000-0000-4000-8000-00000000c702", "requester_display_name" to "요청한사람", "team_id" to TEAM,
            "team_name" to "우리 그룹", "thread_id" to "team_join_request:$TEAM", "title" to "가입 요청", "type" to "team_join_request",
        )
        val TEAM_JOIN_RESULT = mapOf(
            "approved" to "true", "body" to "우리 그룹에 들어갔어요", "category" to "TEAM_JOIN_RESULT", "team_id" to TEAM, "team_name" to "우리 그룹",
            "thread_id" to "team_join_result:$TEAM", "title" to "가입 승인", "type" to "team_join_result",
        )
        val REPORT_ADMIN = mapOf(
            "body" to "사용자 신고 · 처리 안 한 신고 1건", "category" to "REPORT_ADMIN", "count" to "1",
            "report_id" to "0c0c0000-0000-4000-8000-00000000c703", "target_key" to "user:dddd0000-0000-4000-8000-000000000003",
            "thread_id" to "report_admin", "title" to "새 신고", "type" to "report_admin",
        )

        /** 대결 여섯: kind → (게임 라우트 · 판 id · 제목 · 본문 · 판돈). */
        data class Duel(val kind: String, val game: AingDuelGame, val gameRaw: String, val match: String, val title: String, val body: String, val stake: String)

        val DUELS = listOf(
            Duel("tetris_invite", AingDuelGame.TETRIS, "tetris", "0f0f0000-0000-4000-8000-00000000f601", "테트리스 신청", "보낸사람님이 테트리스 대결을 신청했어요 · 루비 3", "3"),
            Duel("reversi_invite", AingDuelGame.REVERSI, "reversi", "0f0f0000-0000-4000-8000-00000000f602", "아잉 뒤집기 신청", "보낸사람님이 아잉 뒤집기 대결을 신청했어요 · 루비 3", "3"),
            Duel("crossy_duel_invite", AingDuelGame.CROSSY, "crossy_duel", "0f0f0000-0000-4000-8000-00000000f603", "1:1 길건너 신청", "보낸사람님이 1:1 길건너 대결을 신청했어요 · 루비 3", "3"),
            Duel("alkkagi_invite", AingDuelGame.ALKKAGI, "alkkagi", "0f0f0000-0000-4000-8000-00000000f604", "알까기 신청", "보낸사람님이 알까기 대결을 신청했어요 · 루비 3", "3"),
            Duel("rummy_invite", AingDuelGame.RUMMY, "rummy", "0f0f0000-0000-4000-8000-00000000f605", "아잉 큐브 초대", "보낸사람님이 아잉 큐브 방에 초대했어요 · 루비 5", "5"),
            Duel("mahjong_invite", AingDuelGame.MAHJONG, "mahjong", "0f0f0000-0000-4000-8000-00000000f606", "아잉 마작 초대", "보낸사람님이 아잉 마작 방에 초대했어요 · 판돈 없이", "0"),
        )

        fun duelData(d: Duel): Map<String, String> = mapOf(
            "body" to d.body, "category" to d.kind.uppercase(), "from_display_name" to "보낸사람", "game" to d.gameRaw, "match_id" to d.match,
            "stake" to d.stake, "thread_id" to d.gameRaw, "title" to d.title, "type" to d.kind,
        )

        /** FCM android.collapse_key(초안 골든) = `<kind>:<보낸 사람>`. */
        fun duelCollapseKey(d: Duel): String = "${d.kind}:$SENDER"
    }

    private fun post(d: PushDecision): NotificationSpec {
        assertTrue("게시돼야 한다: $d", d is PushDecision.Post)
        return (d as PushDecision.Post).spec
    }

    private fun drop(d: PushDecision) = assertTrue("버려야 한다: $d", d is PushDecision.Drop)

    // ---------------------------------------------------------------- 그룹 대화방

    @Test
    fun teamChatDraftGoldenSpec() {
        val spec = post(NotificationSpecs.decide(TEAM_CHAT, viewing = null))
        assertEquals(
            NotificationSpec(
                channel = AingChannel.TEAM_CHAT,
                title = "우리 그룹",
                body = "보낸사람: 오늘 저녁 같이 먹어요",
                tag = "team_chat:$TEAM",
                group = NotificationSpecs.TEAM_CHAT_GROUP,
                tap = RouteRequest(AingRoute.TeamChat(TEAM)),
                actions = emptyList(),
                category = NotificationSpecs.CATEGORY_MESSAGE,
                sweepKey = NotificationSweep.teamKey(TEAM), // 〔판 16 · 4번〕 방을 읽으면 저절로 지운다
            ),
            spec,
        )
        // 방 하나에 알림 하나: 서버 thread_id · collapse_key 와 같은 글자.
        assertEquals(TEAM_CHAT["thread_id"], spec.tag)
        // 같은 방 다음 글은 같은 태그(갈아 끼움), 다른 방은 다른 태그.
        val next = post(NotificationSpecs.decide(TEAM_CHAT + ("body" to "둘째"), viewing = null))
        assertEquals(spec.tag, next.tag)
        val other = post(NotificationSpecs.decide(TEAM_CHAT + ("team_id" to "t-2"), viewing = null))
        assertEquals("team_chat:t-2", other.tag)
    }

    /** 앞에서 그 방을 보고 있으면 숨기고(방만 다시 읽음) · 다른 방 · 다른 화면 · 뒤면 게시. */
    @Test
    fun teamChatIsHiddenOnlyWhileViewingThatRoom() {
        assertEquals(
            PushDecision.Hide(AingRoute.TeamChat(TEAM), AingChannel.TEAM_CHAT),
            NotificationSpecs.decide(TEAM_CHAT, viewing = AingRoute.TeamChat(TEAM)),
        )
        // 라우트 글자가 대문자여도 같은 방이다(서버 id 는 소문자로 접는다).
        assertTrue(NotificationSpecs.decide(TEAM_CHAT, viewing = AingRoute.TeamChat(TEAM.uppercase())) is PushDecision.Hide)
        // 기준선: 다른 방 · 메시지 목록 · 같은 그룹 상세 · 라우트 없는 화면은 숨기기만 하지 않는다 — 〔판 14 · B10〕 앞이면 미리보기와 게시할 알림을
        // 넘긴다(조정자가 앱 안 배너로 띄우거나, 못 띄우면 다리가 게시). 뒤면 바로 게시한다.
        val background = post(NotificationSpecs.decide(TEAM_CHAT, viewing = null))
        for (viewing in listOf(AingRoute.TeamChat("t-2"), AingRoute.Messages, AingRoute.Group(TEAM), null)) {
            val d = NotificationSpecs.decide(TEAM_CHAT, viewing = viewing, isForeground = true) as PushDecision.Hide
            assertEquals(background, d.fallback)
            assertEquals(background.body, d.preview?.body)
        }
    }

    /**
     * 〔판 13 · 멘션 · MENTION-contract §4〕 나를 부른 글은 `mention="true"` — 태그를 글마다(`team_chat_mention:<message_id>` · 서버 collapse_key 와 같은 글자)
     * 따로 두어 다음 보통 글 알림(방 태그)이 덮지 않는다. 없으면: '○○님이 나를 불렀어요' 가 곧바로 온 다음 글 알림에 갈아 끼워져 사라진다.
     */
    @Test
    fun teamChatMentionGetsItsOwnTagPerMessage() {
        val mention = TEAM_CHAT + mapOf("mention" to "true", "body" to "보낸사람님이 나를 불렀어요: 회의 3시", "message_id" to "7002")
        val spec = post(NotificationSpecs.decide(mention, viewing = null))
        assertEquals("team_chat_mention:7002", spec.tag)
        assertEquals("보낸사람님이 나를 불렀어요: 회의 3시", spec.body)
        assertEquals(RouteRequest(AingRoute.TeamChat(TEAM)), spec.tap)
        assertEquals(NotificationSpecs.TEAM_CHAT_GROUP, spec.group)
        val next = post(NotificationSpecs.decide(TEAM_CHAT + ("message_id" to "7003"), viewing = null))
        assertEquals("다음 보통 글은 방 태그 — 멘션 알림과 다르다", "team_chat:$TEAM", next.tag)
        assertEquals("멘션끼리도 글마다", "team_chat_mention:7004", post(NotificationSpecs.decide(mention + ("message_id" to "7004"), null)).tag)
        // 모양이 틀리면 옛 판처럼 방 자리로 접는다.
        assertEquals("team_chat:$TEAM", post(NotificationSpecs.decide(mention - "message_id", null)).tag)
        assertEquals("team_chat:$TEAM", post(NotificationSpecs.decide(mention + ("message_id" to "../x"), null)).tag)
        assertEquals("team_chat:$TEAM", post(NotificationSpecs.decide(mention + ("mention" to "false"), null)).tag)
        assertEquals("team_chat_mention:7002", post(NotificationSpecs.decide(mention + ("mention" to "1"), null)).tag)
        // 그 방을 보고 있으면 멘션도 숨긴다(방이 다시 읽는다).
        assertEquals(
            PushDecision.Hide(AingRoute.TeamChat(TEAM), AingChannel.TEAM_CHAT),
            NotificationSpecs.decide(mention, viewing = AingRoute.TeamChat(TEAM)),
        )
    }

    @Test
    fun teamChatTitleAndBodyFallBack() {
        val bare = mapOf("type" to "team_chat", "team_id" to TEAM)
        val none = post(NotificationSpecs.decide(bare, null))
        assertEquals("제목 · 그룹 이름이 없으면 채널 제목", "그룹 대화방", none.title)
        assertEquals("", none.body)
        val named = post(NotificationSpecs.decide(bare + mapOf("team_name" to "우리 그룹", "from_display_name" to "가", "preview" to "안녕"), null))
        assertEquals("우리 그룹", named.title)
        assertEquals("가: 안녕", named.body)
        assertEquals("안녕", post(NotificationSpecs.decide(bare + ("preview" to "안녕"), null)).body)
        // 빈 글자는 없는 것과 같다.
        assertEquals("그룹 대화방", post(NotificationSpecs.decide(bare + mapOf("title" to " ", "team_name" to ""), null)).title)
    }

    // ---------------------------------------------------------------- 가입 요청 · 결과

    @Test
    fun joinRequestOpensThatGroupsRequests() {
        val spec = post(NotificationSpecs.decide(TEAM_JOIN_REQUEST, null))
        assertEquals(
            NotificationSpec(
                AingChannel.TEAM_JOIN_REQUEST, "가입 요청", "요청한사람님이 우리 그룹에 들어오고 싶어 해요", "team_join_request:$TEAM", null,
                RouteRequest(AingRoute.GroupRequests(TEAM)), emptyList(), NotificationSpecs.CATEGORY_SOCIAL,
            ),
            spec,
        )
        assertEquals(TEAM_JOIN_REQUEST["thread_id"], spec.tag)
        // 대체: 채널 제목 + 이름.
        val bare = post(NotificationSpecs.decide(mapOf("type" to "team_join_request", "team_id" to TEAM, "requester_display_name" to "가", "team_name" to "나"), null))
        assertEquals("그룹 가입 요청", bare.title)
        assertEquals("가님이 나에 들어오고 싶어 해요", bare.body)
        // 그룹 상세를 보고 있어도 게시한다(숨김은 대화방 · 1:1 대화만).
        post(NotificationSpecs.decide(TEAM_JOIN_REQUEST, viewing = AingRoute.GroupRequests(TEAM)))
    }

    /**
     * 〔WP-18 검토 — 아이폰 맞춤〕 글자는 아이폰 PushPayload.route 와 같다: 승인 = `team/<id>`, 거절 · approved 없음 · 모양 틀림 = `teams`(버리지 않는다).
     * 탭에는 가입 결과 표식을 싣는다(앱은 승인 = 지금 탭에서 고르기, 거절 = 공개 찾기 — RouteTargetsTest.joinResultTapsUseIphoneLettersAndAMarker).
     */
    @Test
    fun joinResultUsesIphoneLettersApprovedGroupOtherwiseTeams() {
        val approved = post(NotificationSpecs.decide(TEAM_JOIN_RESULT, null))
        assertEquals(
            NotificationSpec(
                AingChannel.TEAM_JOIN_RESULT, "가입 승인", "우리 그룹에 들어갔어요", "team_join_result:$TEAM", null,
                RouteRequest(AingRoute.Group(TEAM), joinResult = true), emptyList(), NotificationSpecs.CATEGORY_SOCIAL,
            ),
            approved,
        )
        assertEquals("aingcheck://team/$TEAM", approved.tap.route.url)
        assertEquals(TEAM_JOIN_RESULT["thread_id"], approved.tag)
        val rejected = post(NotificationSpecs.decide(mapOf("type" to "team_join_result", "team_id" to TEAM, "team_name" to "우리 그룹", "approved" to "false"), null))
        assertEquals(RouteRequest(AingRoute.Groups, joinResult = true), rejected.tap)
        assertEquals("aingcheck://teams", rejected.tap.route.url)
        assertEquals("그룹 가입 결과", rejected.title)
        assertEquals("우리 그룹 가입 요청이 받아들여지지 않았어요", rejected.body)
        assertEquals("team_join_result:$TEAM", rejected.tag)
        assertEquals("우리 그룹에 들어갔어요", post(NotificationSpecs.decide(mapOf("type" to "team_join_result", "team_id" to TEAM, "team_name" to "우리 그룹", "approved" to "TRUE"), null)).body)
        // approved 가 없거나 모양이 틀리면 거절로 본다 — 버리지 않고 `teams`(아이폰 flag: 잘못 열어도 해가 없는 쪽).
        for (data in listOf(TEAM_JOIN_RESULT - "approved" - "body", TEAM_JOIN_RESULT - "body" + ("approved" to "maybe"))) {
            val missing = post(NotificationSpecs.decide(data, null))
            assertEquals(RouteRequest(AingRoute.Groups, joinResult = true), missing.tap)
            assertEquals("team_join_result:$TEAM", missing.tag)
            assertEquals("우리 그룹 가입 요청이 받아들여지지 않았어요", missing.body)
        }
        // 이름이 가려진 거절(team_name 없음)도 산다.
        assertEquals("그룹 가입 요청이 받아들여지지 않았어요", post(NotificationSpecs.decide(mapOf("type" to "team_join_result", "team_id" to TEAM, "approved" to "false"), null)).body)
    }

    // ---------------------------------------------------------------- 대결 여섯

    @Test
    fun duelInvitesDraftGoldenSpecsWithoutAccept() {
        assertEquals(6, DUELS.size)
        assertEquals(NEW_KINDS.filter { it.endsWith("_invite") }.toSet(), DUELS.map { it.kind }.toSet())
        for (d in DUELS) {
            // 판돈 깃발이 켜진 빌드여도 [수락] 이 없다(A-17).
            val spec = post(NotificationSpecs.decide(duelData(d), viewing = null, duelsEnabled = true, collapseKey = duelCollapseKey(d)))
            assertEquals(
                d.kind,
                NotificationSpec(
                    AingChannel.fromId(d.kind)!!, d.title, d.body, "${d.kind}:$SENDER", null,
                    RouteRequest(AingRoute.DuelInvite(d.game, d.match)), emptyList(), NotificationSpecs.CATEGORY_SOCIAL,
                ),
                spec,
            )
            assertEquals(d.kind, d.game, AingChannel.fromId(d.kind)!!.duelGame)
        }
    }

    /** 같은 보낸 사람 · 같은 게임 하나로: from_user_id → collapse_key → 판 id 순. */
    @Test
    fun duelTagPrefersSenderThenFallsBackToMatch() {
        val d = DUELS.first()
        val data = duelData(d)
        // data 에 보낸 사람이 실리면(Q-18 요청) 그 값이 이긴다.
        assertEquals("${d.kind}:u-9", post(NotificationSpecs.decide(data + ("from_user_id" to "U-9"), null, collapseKey = duelCollapseKey(d))).tag)
        // 같은 보낸 사람의 다른 판은 같은 태그(갈아 끼움).
        val other = post(NotificationSpecs.decide(data + ("match_id" to "m-2"), null, collapseKey = duelCollapseKey(d)))
        assertEquals("${d.kind}:$SENDER", other.tag)
        assertEquals(RouteRequest(AingRoute.DuelInvite(d.game, "m-2")), other.tap)
        // collapse_key 가 없거나 · 다른 kind 접두거나 · 모양이 틀리면 `<kind>:<판 id>`(Q-18 대체).
        assertEquals("${d.kind}:${d.match}", post(NotificationSpecs.decide(data, null)).tag)
        assertEquals("${d.kind}:${d.match}", post(NotificationSpecs.decide(data, null, collapseKey = "reversi_invite:$SENDER")).tag)
        assertEquals("${d.kind}:${d.match}", post(NotificationSpecs.decide(data, null, collapseKey = "${d.kind}:../x")).tag)
        assertEquals("${d.kind}:${d.match}", post(NotificationSpecs.decide(data + ("from_user_id" to "a b"), null)).tag)
    }

    /** 데이터 키는 `match_id` 하나(07a · 아이폰 — 큐브 · 마작도 방 id 가 match_id). 계약 §5-2 의 다른 이름(room_id · request_id)만 오면 버린다. */
    @Test
    fun duelTitleAndBodyFallBackAndMatchIdIsTheOnlyKey() {
        val bare = post(NotificationSpecs.decide(mapOf("type" to "rummy_invite", "match_id" to "R-1", "from_display_name" to "가"), null))
        assertEquals("아잉 큐브 초대", bare.title)
        assertEquals("가님이 아잉 큐브 방에 초대했어요", bare.body)
        assertEquals(RouteRequest(AingRoute.DuelInvite(AingDuelGame.RUMMY, "r-1")), bare.tap)
        val anon = post(NotificationSpecs.decide(mapOf("type" to "tetris_invite", "match_id" to "q-1"), null))
        assertEquals("누군가님이 테트리스 대결을 신청했어요", anon.body)
        assertEquals("tetris_invite:q-1", anon.tag)
        assertEquals("누군가님이 아잉 마작 방에 초대했어요", post(NotificationSpecs.decide(mapOf("type" to "mahjong_invite", "match_id" to "q-1"), null)).body)
        assertEquals("누군가님이 1:1 길건너 대결을 신청했어요", post(NotificationSpecs.decide(mapOf("type" to "crossy_duel_invite", "match_id" to "q-1"), null)).body)
        drop(NotificationSpecs.decide(mapOf("type" to "rummy_invite", "room_id" to "R-1"), null))
        drop(NotificationSpecs.decide(mapOf("type" to "tetris_invite", "request_id" to "q-1"), null))
    }

    /**
     * 〔WP-18 검토 — 아이폰 맞춤〕 대결 일곱(체스 포함)의 탭 글자 = 아이폰 `<게임>/invite/<match_id>`(게임 글자: chess · tetris · reversi · crossy ·
     * alkkagi · rummy · mahjong — 길건너 kind 는 crossy_duel_invite 지만 글자는 crossy).
     */
    @Test
    fun allSevenDuelTapsUseIphoneLetters() {
        val letters = mapOf(
            "chess_invite" to "chess", "tetris_invite" to "tetris", "reversi_invite" to "reversi", "crossy_duel_invite" to "crossy",
            "alkkagi_invite" to "alkkagi", "rummy_invite" to "rummy", "mahjong_invite" to "mahjong",
        )
        for ((kind, letter) in letters) {
            val spec = post(NotificationSpecs.decide(mapOf("type" to kind, "match_id" to "M-7"), null, duelsEnabled = true))
            assertEquals(kind, "aingcheck://$letter/invite/m-7", spec.tap.route.url)
            assertEquals(kind, AingRoute.parse(spec.tap.route.url), spec.tap.route)
            assertTrue("$kind 에 [수락](A-17)", spec.actions.isEmpty())
            assertEquals(kind, ChannelImportance.HIGH, spec.channel.importance)
            assertEquals(kind, kind, spec.channel.id)
        }
    }

    /**
     * 〔WP-18 검토 — 아이폰 맞춤〕 체스(서버가 지금도 보냄 — G07 min_build 0)는 대결 신청 일곱의 하나: 글자 `chess/invite/<match_id>`(판 9 부터의
     * [AingRoute.ChessInvite] — 체스 로비 받은 신청 · 다른 판이면 게임 탭 첫 화면), 자기 채널, 태그 `chess_invite:<보낸 사람 또는 판>`(체스 collapse_key 는
     * 판 id 라 판), 판돈 깃발과 상관없이 [수락] 없음. 입력은 초안 골든(fcm-golden/chess_invite.json — 판 9 정본과 같은 글자).
     */
    @Test
    fun chessInviteIsTheSeventhDuelWithoutAccept() {
        val match = "1a1a0000-0000-4000-8000-00000001a507"
        val data = mapOf(
            "body" to "보낸사람님이 체스 대결을 신청했어요 · 루비 5", "category" to "CHESS_INVITE", "match_id" to match, "thread_id" to "chess",
            "title" to "체스 신청", "type" to "chess_invite",
        )
        for (duels in listOf(true, false)) {
            assertEquals(
                "판돈 깃발 $duels",
                NotificationSpec(
                    AingChannel.CHESS_INVITE, "체스 신청", "보낸사람님이 체스 대결을 신청했어요 · 루비 5", "chess_invite:$match", null,
                    RouteRequest(AingRoute.ChessInvite(match)), emptyList(), NotificationSpecs.CATEGORY_SOCIAL,
                ),
                post(NotificationSpecs.decide(data, null, duelsEnabled = duels, collapseKey = match)),
            )
        }
        assertEquals(ChannelImportance.HIGH, AingChannel.CHESS_INVITE.importance)
        // 보낸 사람을 알면 같은 보낸 사람 하나로(다른 대결과 같은 규칙).
        assertEquals("chess_invite:u-9", post(NotificationSpecs.decide(data + ("from_user_id" to "U-9"), null)).tag)
        assertEquals("chess_invite:$SENDER", post(NotificationSpecs.decide(data, null, collapseKey = "chess_invite:$SENDER")).tag)
        // 제목 · 본문 대체 · 버림.
        val bare = post(NotificationSpecs.decide(mapOf("type" to "chess_invite", "match_id" to "C-1", "from_display_name" to "가"), null))
        assertEquals("체스 신청", bare.title)
        assertEquals("가님이 체스 대결을 신청했어요", bare.body)
        for (bad in listOf("../x", "a b", "", "x".repeat(65))) drop(NotificationSpecs.decide(data + ("match_id" to bad), null))
        drop(NotificationSpecs.decide(data - "match_id", null))
        // 기준선: 오목은 [수락]이 남는다(아이폰 GOMOKU_ACCEPT 와 같다 — 위 '없음'이 늘 없는 판정이 아니다).
        assertEquals(1, post(NotificationSpecs.decide(mapOf("type" to "gomoku_invite", "match_id" to "g-1"), null, duelsEnabled = true)).actions.size)
    }

    // ---------------------------------------------------------------- 버림

    @Test
    fun unsafeOrMissingIdsAreDropped() {
        for (bad in listOf("../x", "a b", "", " ", "x".repeat(65), "a%2Fb")) {
            drop(NotificationSpecs.decide(TEAM_CHAT + ("team_id" to bad), null))
            drop(NotificationSpecs.decide(TEAM_JOIN_REQUEST + ("team_id" to bad), null))
            drop(NotificationSpecs.decide(TEAM_JOIN_RESULT + ("team_id" to bad), null))
            for (d in DUELS) drop(NotificationSpecs.decide(duelData(d) + ("match_id" to bad), null, collapseKey = duelCollapseKey(d)))
        }
        drop(NotificationSpecs.decide(TEAM_CHAT - "team_id", null))
        drop(NotificationSpecs.decide(TEAM_JOIN_REQUEST - "team_id", null))
        drop(NotificationSpecs.decide(TEAM_JOIN_RESULT - "team_id", null))
        for (d in DUELS) drop(NotificationSpecs.decide(duelData(d) - "match_id", null))
        // 기준선: 모양이 맞으면 게시한다(위 버림이 늘 버리는 판정이 아니다).
        post(NotificationSpecs.decide(TEAM_CHAT + ("team_id" to " T-1 "), null))
    }

    /** report_admin(A-18): Android 에 운영 화면이 없다 — 모양이 맞아도 버리고, 채널도 없다. 모르는 kind 도 버린다. */
    @Test
    fun reportAdminAndUnknownKindsAreDropped() {
        val d = NotificationSpecs.decide(REPORT_ADMIN, viewing = null, isForeground = true)
        assertTrue(d is PushDecision.Drop)
        assertTrue((d as PushDecision.Drop).reason.contains("report_admin"))
        drop(NotificationSpecs.decide(REPORT_ADMIN + ("type" to " REPORT_ADMIN "), null))
        assertTrue(AingChannel.fromId("report_admin") == null)
        drop(NotificationSpecs.decide(mapOf("type" to "team_kick", "team_id" to TEAM), null))
        drop(NotificationSpecs.decide(mapOf("type" to "chess_duel_invite", "match_id" to "m"), null))
    }
}
