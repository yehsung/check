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

    /** 하네스 기본 응답 한 줄: `app_bootstrap` 이면 그 모드의 본문, 아니면 null(다음 기본으로). */
    fun bootstrapBody(r: RecordedRequest, mode: TestServerMode = TestServerMode.legacy): String? =
        if (r.rpcName == APP_BOOTSTRAP) appBootstrap(mode) else null

    /** 서버 문 요청(재확인 한 바퀴 — 요청 수를 재는 시험이 걸러 낼 때). */
    fun isServerGateRequest(r: RecordedRequest): Boolean = r.rpcName == APP_BOOTSTRAP || r.rpcName == CLIENT_RELEASE

    const val APP_BOOTSTRAP: String = "app_bootstrap"
    const val CLIENT_RELEASE: String = "client_release"
}
