// 계약: server-contract.md §0-2·§3-1·§13-2(◇41·◇42·◇33)·§13-7 · checkcore-group-layer.md §2-3 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
// 시험 하네스 공용: 판 10 서버 문(app_bootstrap) 기본 응답과 모드 스위치. 하네스마다 `launchDefaults` 에 한 줄씩 더한다(WBS WP-01 ⑥).
package com.yehsung.aingcheck.testkit.mock

/** 하네스 스텁 서버의 모드(`legacy` = 켜는 날 전 — 판 9 와 같은 화면, `group` = 켜는 날부터). */
@Suppress("EnumEntryName")
enum class TestServerMode { legacy, group }

object ServerModeFixtures {
    /** 계약 §3-1 예 + 고정 판 1 칸(server_bundle · features 일곱 · terms_version) — legacy · 문 전부 꺼짐(켜는 날 전, G01 적용). */
    const val appBootstrapLegacy: String =
        """{"status":"ok","contract":1,"mode":"legacy","gate":"off","switch_at":null,"server_bundle":1,""" +
            """"release":{"min_build":0,"latest_build":1,"latest_version":"0.1.0","download_url":null,"terms_version":"2026-12-01"},""" +
            """"features":{"groups_ui":false,"team_chat":false,"global_rank":false,"social_login":false,"stake_free":false,"person_work":false,"avatar_folder":false},""" +
            """"me":{"can_create_team":true,"age_confirmed":false,"display_name_pending":false,"token_consent_needed":true,"suspended":null,"is_admin":false,"terms_version":null},""" +
            """"limits":{"teams_max":5,"team_member_cap_default":50}}"""

    /** 켜는 날 뒤(group · 문 전부 열림 · 문지기 block — 이 빌드는 막지 않는다: min_build 0 · 서버 묶음 끝까지). */
    const val appBootstrapGroup: String =
        """{"status":"ok","contract":1,"mode":"group","gate":"block","switch_at":"2026-12-01T03:00:00+00:00","server_bundle":9,""" +
            """"release":{"min_build":0,"latest_build":1,"latest_version":"0.1.0","download_url":null,"terms_version":"2026-12-01"},""" +
            """"features":{"groups_ui":true,"team_chat":true,"global_rank":true,"social_login":true,"stake_free":true,"person_work":true,"avatar_folder":true},""" +
            """"me":{"can_create_team":true,"age_confirmed":true,"display_name_pending":false,"token_consent_needed":false,"suspended":null,"is_admin":false,"terms_version":"2026-12-01"},""" +
            """"limits":{"teams_max":5,"team_member_cap_default":50}}"""

    /** 고정 판 1 의 거절 본문(◇33 — 안드로이드 문구). */
    const val updateRequiredBody: String =
        """{"code":"AING_UPDATE_REQUIRED","message":"플레이 스토어에서 새 버전으로 업데이트해 주세요.","details":null,"hint":null}"""

    fun appBootstrap(mode: TestServerMode): String = when (mode) {
        TestServerMode.legacy -> appBootstrapLegacy
        TestServerMode.group -> appBootstrapGroup
    }

    /** 〔WP-19〕 서버 묶음 표시(◇41 `server_bundle`)만 바꾼 본문 — G06 뒤 기능(`set_focus_mode` 등)을 legacy 에서 재는 시험. */
    fun withServerBundle(body: String, bundle: Int): String = body.replace(Regex("\"server_bundle\":\\d+"), "\"server_bundle\":$bundle")

    /**
     * 〔판 13 · 계약 MARKDOWN-SWITCH〕 `features.chat_group_format` 칸을 더한 본문(그룹 대화방 굵게 · 제목 스위치). [value] 는 JSON 값 글자 그대로
     * (`true` · `false` · `"true"` · `null`) — 이상한 값이 꺼짐으로 읽히는지 재려고 글자로 받는다.
     */
    fun withChatGroupFormat(body: String, value: String): String = body.replace("\"features\":{", "\"features\":{\"chat_group_format\":$value,")

    /**
     * 〔판 13 · 그룹 사진〕 `features.team_photo` 칸을 더한 본문 — 사진 시험만 쓴다. [appBootstrapGroup] 글자는 고치지 않는다(그 재료를 쓰는
     * 다른 시험 장면에 사진 칸 · 고르기가 갑자기 서지 않게 — HANDOFF-android 8절).
     */
    fun withTeamPhoto(body: String, on: Boolean = true): String = body.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"team_photo\":$on")

    /** `set_focus_mode` 가 실린 묶음(G06 — 계약 §10-2). */
    const val FOCUS_BUNDLE: Int = 6

    /** 하네스 기본 응답 한 줄: `app_bootstrap` 이면 그 모드의 본문, 아니면 null(다음 기본으로). */
    fun bootstrapBody(r: RecordedRequest, mode: TestServerMode = TestServerMode.legacy): String? =
        if (r.rpcName == APP_BOOTSTRAP) appBootstrap(mode) else null

    /** 서버 문 요청(재확인 한 바퀴 — 요청 수를 재는 시험이 걸러 낼 때). */
    fun isServerGateRequest(r: RecordedRequest): Boolean = r.rpcName == APP_BOOTSTRAP || r.rpcName == CLIENT_RELEASE

    const val APP_BOOTSTRAP: String = "app_bootstrap"
    const val CLIENT_RELEASE: String = "client_release"

    // ---------------------------------------------------------------- 〔판 10 · WP-03〕 내 소속(team_mine)

    const val TEAM_MINE: String = "team_mine"

    /** 함수 없음(404 · PGRST202) — `team_mine` 이 아직 없는 판 9 서버. 세션은 legacy 동안 옛 길(memberships 끼워 읽기)로 접는다. */
    const val teamMineMissingBody: String =
        """{"code":"PGRST202","message":"Could not find the function public.team_mine in the schema cache","details":null,"hint":null}"""

    /** group 모드 기본: 그룹 하나(하네스 옛 길 픽스처와 같은 id `team-1` · 이름 '아잉 데모팀' · 목표 40). */
    const val teamMineGroup: String =
        """{"status":"ok","mode":"group","teams":[{"team_id":"team-1","name":"아잉 데모팀","role":"member","visibility":"public",""" +
            """"join_policy":"open","admin_managed":false,"member_count":3,"member_cap":50,"weekly_goal_hours":40,""" +
            """"joined_at":"2026-12-01T03:00:00+00:00","prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},""" +
            """"invite":null,"pending_requests":0,"chat_unread":0,"invite_by_members":false}],"requests_out":[]}"""

    /** legacy 서버(G01 뒤)의 '소속 없음' — 글자 본문만 돌려주는 하네스(상태 200 고정)가 옛 길 `[]` 대신 쓴다. */
    const val teamMineLegacyNoTeam: String = """{"status":"ok","mode":"legacy","teams":[],"requests_out":[]}"""

    /**
     * 하네스 기본 응답(`team_mine` — 로그인 직후 소속 읽기 · 그룹 스토어 다시 읽기): legacy = **함수 없음**(판 9 서버 — 옛 길로 접혀 지금 시험의
     * memberships 기대가 그대로 선다) · group = [teamMineGroup]. `team_mine` 이 아니면 null(다음 기본으로). 값은 (HTTP 상태, 본문).
     */
    fun teamMineDefault(r: RecordedRequest, mode: TestServerMode = TestServerMode.legacy): Pair<Int, String>? {
        if (r.rpcName != TEAM_MINE) return null
        return when (mode) {
            TestServerMode.legacy -> 404 to teamMineMissingBody
            TestServerMode.group -> 200 to teamMineGroup
        }
    }
}
