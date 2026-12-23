// 원본: 없음 — W3-b 화면 스냅숏 장면(시험 도구). 스토어를 데모 픽스처로 돌려 채운 뒤 공용 화면을 그린다.
//
// 장면마다 "한 군데만 다른" 짝(음성 기준선 — 기억 comparison-baseline-must-differ)을 같이 낸다: 같은 크기 · 같은 스토어 · 한 값만 다르다.
package com.yehsung.aingcheck.ui.screens.settingscommon

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import com.yehsung.aingcheck.core.stores.me.loadSignedInDevices
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.padding
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.me.AILimitFetchedRow
import com.yehsung.aingcheck.core.stores.me.MeStageMood
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.loadFeedback
import com.yehsung.aingcheck.core.stores.me.loadSettings
import com.yehsung.aingcheck.core.stores.me.loadStatusMessage
import com.yehsung.aingcheck.core.stores.messages.loadBlocks
import com.yehsung.aingcheck.core.stores.rankings.RankingsBoard
import com.yehsung.aingcheck.core.stores.rankings.RankingsStore
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardScope
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.PushPrefs
import com.yehsung.aingcheck.ui.components.CharacterExpression
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.CharacterStageMetrics
import com.yehsung.aingcheck.ui.components.RubyGlyph
import com.yehsung.aingcheck.ui.screens.me.MeAILimitsScenes
import com.yehsung.aingcheck.ui.screens.me.MeAILimitsTable
import com.yehsung.aingcheck.ui.screens.me.MeHomeScreen
import com.yehsung.aingcheck.ui.screens.rankings.RankingsMyFace
import com.yehsung.aingcheck.ui.screens.rankings.RankingsScreen
import com.yehsung.aingcheck.ui.theme.AingAppearanceMode
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest

/** 저장소 원본 그림을 **동기로** 읽는 그림 창구(플랫폼 시험 소스셋이 PNG 디코더를 넘긴다). */
class RepoScreenArt(private val density: Float, private val load: (String) -> ImageBitmap) : ScreenArt {
    private val cache = HashMap<String, ImageBitmap>()
    private fun image(path: String): ImageBitmap = cache.getOrPut(path) { load(path) }

    fun portraitPath(id: String, expression: CharacterExpression): String =
        if (id.startsWith("aing")) "Sources/check/Resources/$id-${expression.fileSuffix}.png"
        else "Sources/check/Characters/$id/portrait-${expression.fileSuffix}.png"

    @Composable
    override fun portrait(characterId: String, mood: CharacterMood?): ImageBitmap? = image(portraitPath(characterId, ScreenArt.expressionOf(mood)))

    @Composable
    override fun stage(characterId: String, mood: CharacterMood?, size: Dp): ImageBitmap? {
        val expression = ScreenArt.expressionOf(mood)
        return if (CharacterStageMetrics.prefersStageArt(characterId, expression, size.value, density)) image("Sources/CheckMobileKit/Resources/Art/stage-$characterId-neutral.png")
        else image(portraitPath(characterId, expression))
    }

    @Composable
    override fun ruby(pointSize: Float): ImageBitmap? = image("Sources/CheckMobileKit/Resources/Art/${RubyGlyph.assetName(pointSize, density)}.png")
}

/** 알림 절 고정 모델(스냅숏 — 플랫폼 읽기 없음). */
class FixedNotificationSettings(
    override val permission: NotificationPermission,
    override val prefs: PushPrefs?,
    override val blockedChannels: Set<String>,
) : NotificationSettingsModel {
    override val isSavingPrefs: Boolean = false
    override val isRequestingPermission: Boolean = false
    override val prefsNotice: String? = null
    override fun setEnabled(kind: NotificationKind, enabled: Boolean) {}
    override fun requestPermission() {}
    override fun openSystemSettings() {}
    override fun openChannelSettings(kind: NotificationKind) {}
}

object NoSettingsActions : SettingsActions {
    override fun openBlockedPeople() {}
    override fun openAccountDeletion() {}
    override fun confirmSignOut() {}
    override fun openUrl(url: String) {}
    override fun share(text: String) {}
}

/** 〔판 10 · WP-10〕 legacy 순위 장면의 서버 몫(데모 픽스처에는 team_league 가 없다 — 하네스의 '픽스처 없음' 404 는 함수 없음으로 읽히지 않는다). */
object RankingsLegacyScene {
    const val teamLeagueNotEnabled: String = """{"status":"not_enabled"}"""
}

/** 스냅숏 장면 묶음. 스토어 준비는 runTest 안에서 끝내고(가상 시간 — 데모 시각), 그리기는 그 뒤 값으로만 한다. */
@OptIn(ExperimentalCoroutinesApi::class)
object ScreenScenes {
    /** 순위 장면: 데모 픽스처로 판 하나를 채운 스토어. */
    fun rankings(
        board: RankingsBoard,
        miniGame: MiniGameKind = MiniGameKind.timingBar,
        oneMinuteMore: Boolean = false,
        topNameChanged: Boolean = false,
        allTime: Boolean = false,
        allTimeTopBumped: Boolean = false,
    ): RankingsStore {
        lateinit var store: RankingsStore
        runTest {
            val scenario = when (board) {
                RankingsBoard.league -> null
                RankingsBoard.tokens -> "rankings-tokens"
                RankingsBoard.minigame -> "rankings-minigame"
            }
            val h = ScreenHarness(this, DemoFixtures(DemoFixtures.rankings), scenario)
            // 〔판 10 · WP-10〕 legacy 서버가 team_league 를 아직 안 연다(not_enabled) — 리그는 옛 team_weekly_leaderboard 픽스처로 한 번 접힌다(WBS §1-1).
            h.override = { r -> if (r.rpcName == "team_league") RankingsLegacyScene.teamLeagueNotEnabled else null }
            // 음성 기준선: 1위 팀 합계에 60초만 더한다(행 하나의 숫자 한 칸만 바뀐다 — "25시간 07분" → "25시간 08분").
            if (oneMinuteMore) h.override = { r ->
                when (r.rpcName) {
                    "team_league" -> RankingsLegacyScene.teamLeagueNotEnabled
                    "team_weekly_leaderboard" -> DemoFixture("rankings/rpc.team_weekly_leaderboard.json").read().replace("452100", "452400")
                    else -> null
                }
            }
            // 음성 기준선(안드로이드 — 새 디자인 0단계): 1위 팀 이름만 같은 길이의 다른 이름으로(행 하나의 이름 칸만 바뀐다 — 줄바꿈 없이). 숫자 한 칸 바꿈은 새 글 단(16/500)에서
            // 굵은 대조의 문턱(64) 아래로 옅어졌다 — 글자가 모두 바뀌는 이름 칸은 또렷하다.
            if (topNameChanged) h.override = { r ->
                when (r.rpcName) {
                    "team_league" -> RankingsLegacyScene.teamLeagueNotEnabled
                    "team_weekly_leaderboard" -> DemoFixture("rankings/rpc.team_weekly_leaderboard.json").read().replace("새벽 커피단", "한밤 라면클럽")
                    else -> null
                }
            }
            // 역대 표는 데모 픽스처(iOS 1.0.16 과 같은 파일). 음성 기준선: 1위 이름만 바꾼다(행 하나).
            if (allTime) h.override = { r ->
                when (r.rpcName) {
                    "team_league" -> RankingsLegacyScene.teamLeagueNotEnabled
                    "minigame_alltime_board" -> {
                        val body = DemoFixture("rankings/_rankings-minigame/rpc.minigame_alltime_board.json").read()
                        if (allTimeTopBumped) body.replace("구름", "구름구름구름") else body
                    }
                    else -> null
                }
            }
            h.signIn()
            advanceUntilIdle()
            store = RankingsStore(h.context, h.storeScope, ScreenTestCollation)
            if (allTime) store.select(MiniGameBoardScope.allTime)
            store.tabDidAppear()
            advanceUntilIdle()
            if (board != RankingsBoard.league) {
                store.select(board)
                advanceUntilIdle()
            }
            if (miniGame != MiniGameKind.timingBar) {
                store.select(miniGame)
                advanceUntilIdle()
            }
        }
        return store
    }

    /** 나 탭 장면: 루트 새로고침을 끝낸 스토어(머리 · 상점 · 착용 · 기록 · 리밋 · 주간 · 미션). */
    /**
     * @param todayShorter 음성 기준선: 오늘(9/17) 근무 한 건을 2시간 30분 → 2시간으로(잔디 칸 하나의 단계 · 막대 글자만 바뀐다).
     * @param statusGlyph 상태메시지 픽스처의 그림 글자(📝)를 이 글자로(서버값 · 초안이 같이 바뀐다) — 데스크톱 프로필 스냅숏은 "" 로 OS 그림 글자
     *   의존을 뺀다(ScreenSnapshotDesktopTest.profileLight 머리말).
     */
    fun me(
        rubyOverride: Long? = null, settings: Boolean = false, subScreens: Boolean = false, todayShorter: Boolean = false, statusGlyph: String? = null,
        /** 〔판 14 · B15〕 feedback_threads 응답(null = 데모 서버에 함수 없음 → 404 · 지금처럼). [B15_THREADS_OFF] · [B15_THREADS_ON]. */
        feedbackThreads: String? = null,
        /** 〔판 14 · A45〕 my_devices 응답(null = 함수 없음 → 404 · 메뉴 숨김). 주면 로그인 뒤 한 번 받아 둔다. [A45_DEVICES]. */
        myDevices: String? = null,
        /** 〔판 14 · A48〕 my_weekly_goal 응답(null = 설정 줄을 모르는 조립 — 지금 설정 화면). 주면 받아 둔 한 벌을 `weeklyGoal` 로 잇는다. */
        weeklyGoal: String? = null,
        weeklyGoalPreview: Boolean = false,
        /** 〔B47 · 맥 글 맞추기 12-18〕 내 근무 기록 응답 맨 앞에 덧붙일 행들(JSON 객체를 쉼표로 이은 글). 구간이 많은 날·까닭 줄 시험용. */
        extraWorkSessions: String? = null,
    ): MeStore {
        lateinit var store: MeStore
        runTest {
            val h = ScreenHarness(this, DemoFixtures(DemoFixtures.me), scenario = "me")
            h.override = { r ->
                when {
                    r.rpcName == "register_device_fcm" -> REGISTER_OK
                    feedbackThreads != null && r.rpcName == "feedback_threads" -> feedbackThreads
                    myDevices != null && r.rpcName == "my_devices" -> myDevices
                    weeklyGoal != null && r.rpcName == "my_weekly_goal" -> weeklyGoal
                    // 장면 폴더(_me-settings)의 공개 설정 — 이 조립은 장면 하나(me)만 고르므로 바늘로 직접 집는다.
                    r.path == "/rest/v1/profiles" && r.query.any { it.second.contains("minigame_public") } ->
                        DemoFixture("me/_me-settings/rest.profiles.get@select=minigame_public.json").read()
                    // 데모 리밋 픽스처에는 device_id 가 없다(0.3.47 전 모양) — 기기 신원을 지어내지 않는 스토어가 줄을 다 버린다.
                    // 카드 줄이 서는 모양을 보려고 맥 한 대의 이름·id 를 덧붙인다(값은 픽스처 그대로).
                    statusGlyph != null && r.path == "/rest/v1/profiles" && r.query.any { it.second.contains("status_message") } ->
                        DemoFixture("me/rest.profiles.get@select=status_message.json").read()
                            .also { check(it.contains("📝")) { "상태메시지 그림 글자를 못 찾았다 — 픽스처가 바뀌었다" } }
                            .replace("📝", statusGlyph)
                    // 줄 끝을 LF 로 접고 바꾼다: Windows 러너의 체크아웃은 core.autocrlf 로 픽스처가 CRLF 라 "\n" 을 낀 바늘이 빗나간다
                    // (7차 CI — 바꾸기 실패 → 이 응답이 던져져 잔디가 통째로 비어 음성 기준선이 화면 절반 이상 달랐다).
                    extraWorkSessions != null && r.path == "/rest/v1/work_sessions" && r.query.any { it.first == "limit" } ->
                        DemoFixture("me/rest.work_sessions.get@limit=5000.json").read().replace("\r\n", "\n")
                            .replaceFirst("[", "[$extraWorkSessions,")
                    todayShorter && r.path == "/rest/v1/work_sessions" && r.query.any { it.first == "limit" } ->
                        DemoFixture("me/rest.work_sessions.get@limit=5000.json").read().replace("\r\n", "\n")
                            .replace("\"ended_at\": \"2026-09-17T03:30:00+00:00\",\n  \"duration_seconds\": 9000", "\"ended_at\": \"2026-09-17T03:00:00+00:00\",\n  \"duration_seconds\": 7200")
                            .also { check(it.contains("2026-09-17T03:00:00")) { "오늘 근무 줄을 못 찾았다 — 픽스처가 바뀌었다" } }
                    r.path == "/rest/v1/ai_limits" -> DemoFixture("me/rest.ai_limits.get.json").read()
                        .replace("\"provider\":", "\"device_id\": \"mac-a-1111\", \"device_label\": \"예성의 MacBook Pro\", \"provider\":")
                    else -> null
                }
            }
            h.signIn()
            advanceUntilIdle()
            store = h.meStore()
            store.refreshRoot()
            advanceUntilIdle()
            if (myDevices != null) {
                store.loadSignedInDevices()
                advanceUntilIdle()
            }
            if (weeklyGoal != null) {
                val goal = com.yehsung.aingcheck.core.stores.now.WeeklyGoalStore(h.context, h.storeScope, weeklyGoalPreview)
                goal.load(null)
                advanceUntilIdle()
                check(goal.goal != null) { "my_weekly_goal 을 받지 못했다 — 장면이 아무것도 재지 않는다" }
                store.weeklyGoal = goal
            }
            if (settings) {
                store.loadSettings()
                advanceUntilIdle()
            }
            // 하위 화면(제보 · 프로필) 장면: 화면이 설 때 부르는 조회를 미리 끝낸다(그리기 때는 스토어 범위가 이미 닫혀 있다).
            if (subScreens) {
                store.loadFeedback()
                store.loadStatusMessage()
                advanceUntilIdle()
            }
            if (rubyOverride != null) h.ruby.rubyBalance = rubyOverride
        }
        return store
    }

    /** 차단한 사람 장면: [count] 명(1 또는 2)을 돌려주는 list_blocks 로 채운 메시지 스토어. */
    fun blocked(count: Int): com.yehsung.aingcheck.core.stores.messages.MessagesStore {
        lateinit var store: com.yehsung.aingcheck.core.stores.messages.MessagesStore
        runTest {
            val rows = listOf(
                """{"user_id":"d0000000-0000-4000-8000-0000000000b9","display_name":"민트","avatar_url":null,"created_at":"2026-09-16T03:00:00+00:00"}""",
                """{"user_id":"d0000000-0000-4000-8000-0000000000c1","display_name":"노을","avatar_url":null,"created_at":"2026-09-10T03:00:00+00:00"}""",
            ).take(count)
            val h = ScreenHarness(this, DemoFixtures(DemoFixtures.me), scenario = "me")
            h.override = { r -> if (r.path == "/rest/v1/rpc/list_blocks") rows.joinToString(",", "[", "]") else null }
            h.signIn()
            advanceUntilIdle()
            store = com.yehsung.aingcheck.core.stores.messages.MessagesStore(h.context, h.storeScope, ScreenTestCollation)
            store.loadBlocks(force = true)
            advanceUntilIdle()
        }
        return store
    }

    // ---------------------------------------------------------------- 판 14 · A45 로그인한 기기(데모 시각 2026-09-17 05:05Z 기준)
    const val A45_ANDROID = "a0000000-0000-4000-8000-0000000000a1"
    const val A45_MAC = "a0000000-0000-4000-8000-0000000000a2"
    const val A45_IPHONE = "a0000000-0000-4000-8000-0000000000a3"
    private val a45Android = """{"device_id":"$A45_ANDROID","platform":"android","device_name":"내 갤럭시","device_model":"SM-S918N","os_version":"15",
      "app_version":"1.0.0","app_build":14,"last_seen_at":"2026-09-17T05:04:30+00:00","registered_at":"2026-09-01T00:00:00+00:00","is_current":true,"push_on":true,"login":"active"}"""
    private val a45Mac = """{"device_id":"$A45_MAC","platform":"macos","device_name":"작업용 MacBook","device_model":"Mac14,2","os_version":"15.2",
      "app_version":"0.4.6","app_build":150,"last_seen_at":"2026-09-17T02:05:00+00:00","registered_at":"2026-08-01T00:00:00+00:00","is_current":false,"push_on":false,"login":"active"}"""
    private val a45IPhone = """{"device_id":"$A45_IPHONE","platform":"ios","device_name":null,"device_model":"iPhone15,2","os_version":"18.2",
      "app_version":"1.0.25","app_build":40,"last_seen_at":"2026-09-14T05:05:00+00:00","registered_at":"2026-07-01T00:00:00+00:00","is_current":false,"push_on":true,"login":"ended"}"""
    /** 이 폰(안드로이드 · 이름 있음) · 맥(로그인 중) · 아이폰(이름 없음 → '아이폰' · 로그아웃됨 · 알림 받음). 서버 차례 그대로(이 기기가 맨 앞). */
    val A45_DEVICES = """{"status":"ok","devices":[$a45Android,$a45Mac,$a45IPhone]}"""
    /** 아이폰을 뺀 뒤. */
    val A45_DEVICES_TWO = """{"status":"ok","devices":[$a45Android,$a45Mac]}"""
    /** 맥을 뺀 뒤(누름 시험의 다시 읽기). */
    val A45_DEVICES_NO_MAC = """{"status":"ok","devices":[$a45Android,$a45IPhone]}"""

    // ---------------------------------------------------------------- 판 14 · A48 내 주간 목표(운영 12-08 08:33 · 스위치 꺼짐)
    /** 내 주간 목표 장면 하나: [response] 를 받은 WeeklyGoalStore(설정 화면은 [preview] 일 때 디버그 빌드 모습). */
    fun weeklyGoal(response: String, preview: Boolean): com.yehsung.aingcheck.core.stores.now.WeeklyGoalStore {
        lateinit var store: com.yehsung.aingcheck.core.stores.now.WeeklyGoalStore
        runTest {
            val h = ScreenHarness(this, DemoFixtures(DemoFixtures.me), scenario = "me")
            h.override = { r -> if (r.rpcName == "my_weekly_goal") response else if (r.rpcName == "register_device_fcm") REGISTER_OK else null }
            h.signIn()
            advanceUntilIdle()
            store = com.yehsung.aingcheck.core.stores.now.WeeklyGoalStore(h.context, h.storeScope, preview)
            store.load(null)
            advanceUntilIdle()
            check(store.goal != null) { "my_weekly_goal 을 받지 못했다" }
        }
        return store
    }

    private const val a48Group = """{"source":"group","goal_hours":20,"team_id":"g-1","team_name":"주말 스터디","name_hidden":false}"""
    private const val a48Groups = """[{"team_id":"g-1","name":"주말 스터디","name_hidden":false,"role":"owner","weekly_goal_hours":20,"joined_at":"2026-09-01T00:00:00+00:00"}]"""
    private fun a48(enabled: Boolean, goal: Int?, whenOn: String) =
        """{"status":"ok","enabled":$enabled,"goal_hours":${goal ?: "null"},"goal_updated_at":null,"effective":$a48Group,"effective_when_on":$whenOn,""" +
            """"groups":$a48Groups,"week_start":"2026-09-14","week_seconds":36000,"today_seconds":7200,"is_working":false,"working_since":null,"stale":false,"server_now":"2026-09-17T05:05:00+00:00"}"""

    /** 운영 지금(스위치 꺼짐) · 내 목표 30시간을 정해 둔 시험 계정 — 고리는 그룹 20, 켠 뒤면 내 30. */
    val A48_OFF_30 = a48(false, 30, """{"source":"personal","goal_hours":30,"team_id":null,"team_name":null,"name_hidden":false}""")
    /** 운영 지금(스위치 꺼짐) · 내 목표 없음. */
    val A48_OFF_NONE = a48(false, null, a48Group)
    /** 켠 뒤 · 내 목표 30시간. */
    val A48_ON_30 = a48(true, 30, """{"source":"personal","goal_hours":30,"team_id":null,"team_name":null,"name_hidden":false}""").replace(
        """"effective":$a48Group""", """"effective":{"source":"personal","goal_hours":30,"team_id":null,"team_name":null,"name_hidden":false}""",
    )

    // ---------------------------------------------------------------- 판 14 · B15 제보 답장 이력(데모 제보 셋 fb03 · fb02 · fb01 — me/rpc.feedback_list.json)
    const val FB02 = "d0000000-0000-4000-8000-00000000fb02"

    /** 운영 지금 모습(12-08): 이어 쓰기 꺼짐 · 답장이 있던 제보마다 옮긴 운영자 줄 하나(답장 칸 그대로 · 시각 = 답 시각). */
    const val B15_THREADS_OFF = """{"status":"ok","followup_on":false,"body_max":1000,"threads":[
      {"report_id":"d0000000-0000-4000-8000-00000000fb03","report_status":"open","can_follow_up":false,"block":"off","reopens":false,"lines":[]},
      {"report_id":"d0000000-0000-4000-8000-00000000fb02","report_status":"doing","can_follow_up":false,"block":"off","reopens":false,"lines":[
        {"line_id":102,"from":"admin","body":"알려 주셔서 고마워요! 원인을 찾았고 다음 버전에서 고칠게요.","created_at":"2026-09-16T08:00:00+00:00"}]},
      {"report_id":"d0000000-0000-4000-8000-00000000fb01","report_status":"done","can_follow_up":false,"block":"off","reopens":true,"lines":[
        {"line_id":101,"from":"admin","body":"반영했어요.","created_at":"2026-09-02T01:00:00+00:00"}]}]}"""

    /** 스위치를 켠 뒤: fb02 에 운영자 답 → 내 글 → 운영자 답(세 줄) · 이어 쓸 수 있음. fb01 은 처리 끝 — 이어 쓰면 다시 열린다. */
    const val B15_THREADS_ON = """{"status":"ok","followup_on":true,"body_max":1000,"threads":[
      {"report_id":"d0000000-0000-4000-8000-00000000fb03","report_status":"open","can_follow_up":true,"block":null,"reopens":false,"lines":[]},
      {"report_id":"d0000000-0000-4000-8000-00000000fb02","report_status":"doing","can_follow_up":true,"block":null,"reopens":false,"lines":[
        {"line_id":102,"from":"admin","body":"알려 주셔서 고마워요! 원인을 찾았고 다음 버전에서 고칠게요.","created_at":"2026-09-16T08:00:00+00:00"},
        {"line_id":201,"from":"reporter","body":"고마워요! 다음 버전은 언제쯤 나오나요?","created_at":"2026-09-16T09:10:00+00:00"},
        {"line_id":202,"from":"admin","body":"이번 주 안에 나와요.","created_at":"2026-09-17T01:00:00+00:00"}]},
      {"report_id":"d0000000-0000-4000-8000-00000000fb01","report_status":"done","can_follow_up":true,"block":null,"reopens":true,"lines":[
        {"line_id":101,"from":"admin","body":"반영했어요.","created_at":"2026-09-02T01:00:00+00:00"}]}]}"""

    private const val REGISTER_OK = """{"status":"ok","device_id":"dev-1","push_prefs":{"message":true,"gomoku_invite":true,"feedback_reply":false}}"""

    /** 맥 두 대 · 이름 겹침 · 상한 길이 이름 겹침(Swift MeAILimitsPreviewCatalog 의 장면 — 같은 두 함수로 묶는다). */
    fun aiLimitGroups(kind: String): List<com.yehsung.aingcheck.core.stores.me.AILimitDeviceDisplayGroup> {
        val now = SwiftDate(1_789_621_500.0)
        fun rows(device: String, label: String?, ago: Double, fiveHour: Double = 27.0, weekly: Double = 60.0): List<AILimitFetchedRow> {
            val observed = SwiftDate(now.timeIntervalSince1970 - ago)
            return listOf(
                AILimitFetchedRow(device, label, "claude", fiveHour, SwiftDate(now.timeIntervalSince1970 + 9_000), weekly, SwiftDate(now.timeIntervalSince1970 + 450_000), "max", observed),
                AILimitFetchedRow(device, label, "codex", 0.0, null, 94.0, SwiftDate(now.timeIntervalSince1970 + 200_000), "plus", observed),
                AILimitFetchedRow(device, label, "antigravity", null, null, 8.0, SwiftDate(now.timeIntervalSince1970 + 500_000), null, observed),
            )
        }
        val fetched = when (kind) {
            "two-devices" -> rows("mac-a-1111", "예성의 MacBook Pro", 120.0) + rows("mac-b-2222", "사무실 iMac", 1_800.0, 91.0, 44.0).take(1)
            // 음성 기준선: 둘째 맥 5시간 91 → 41(숫자 한 칸 — 위험색이 평온색으로).
            "two-devices-alt" -> rows("mac-a-1111", "예성의 MacBook Pro", 120.0) + rows("mac-b-2222", "사무실 iMac", 1_800.0, 41.0, 44.0).take(1)
            // 없는 칸(5시간 없음 · 해치) vs 0% 칸(음성 기준선 — 같은 줄에 값 0 만 다르다). 트랙·해치·글자가 달라야 한다.
            "absent" -> rows("mac-a-1111", "예성의 MacBook Pro", 120.0).drop(2)
            "absent-zero" -> rows("mac-a-1111", "예성의 MacBook Pro", 120.0).drop(2).map { it.copy(fiveHourPercent = 0.0) }
            "absent-filled" -> rows("mac-a-1111", "예성의 MacBook Pro", 120.0).drop(2).map { it.copy(fiveHourPercent = 95.0) }
            "twin-names" -> rows("twin-aaaa-a1b2", "Mac mini", 120.0).take(2) + rows("twin-bbbb-c3d4", "Mac mini", 600.0, 91.0, 44.0).take(1) +
                rows("nameless-9f8e", null, 900.0, 12.0, 5.0).take(1)
            "twin-long-names" -> {
                val head = "거실에 둔 맥 미니 "
                val name = head + "길".repeat(64 - head.length)
                rows("twin-aaaa-a1b2", name, 120.0).take(2) + rows("twin-bbbb-c3d4", name, 600.0, 91.0, 44.0).take(1)
            }
            else -> rows("mac-a-1111", "예성의 MacBook Pro", 120.0)
        }
        return MeAILimitsScenes.fold(fetched, now)
    }
}

/** 장면 그리기 공통: 테마 + 그림 창구 + 고정 크기. */
@Composable
fun ScreenScene(dark: Boolean, art: ScreenArt, modifier: Modifier, content: @Composable (Modifier) -> Unit) {
    AingTheme(dark = dark) {
        CompositionLocalProvider(LocalScreenArt provides art) { content(modifier) }
    }
}

@Composable
fun RankingsScene(store: RankingsStore, me: RankingsMyFace, modifier: Modifier, isPhone: Boolean = false) {
    val scope = rememberCoroutineScope()
    RankingsScreen(store, me, scope, onSelectBoard = {}, modifier = modifier, scrollable = false, isPhone = isPhone)
}

@Composable
fun MeHomeScene(store: MeStore, presence: MeStageMood?, modifier: Modifier, myGroups: com.yehsung.aingcheck.ui.screens.me.MeMyGroupsRow? = null) {
    val scope = rememberCoroutineScope()
    MeHomeScreen(store, presence, open = {}, scope = scope, modifier = modifier, scrollable = false, myGroups = myGroups)
}

@Composable
fun SettingsScene(store: MeStore, mode: AingAppearanceMode, notifications: NotificationSettingsModel, modifier: Modifier, androidRows: Boolean = false) {
    val appearance = remember(mode) { AppearanceStore(ScreenMemoryPrefs().apply { putString(AingAppearanceMode.STORAGE_KEY, mode.storedValue) }) }
    SettingsScreen(store, appearance, NoSettingsActions, modifier, notifications = { NotificationSettingsSection(notifications) }, scrollable = false, showsTermsRow = androidRows, showsCenterRow = androidRows)
}

@Composable
fun AccountDeletionScene(store: MeStore, modifier: Modifier) {
    AccountDeletionScreen(store, onDelete = {}, onClose = {}, modifier = modifier)
}

/** 「AI 리밋」 카드 한 장(Swift MeAILimitsPreviewCatalog.card — 제목 · 표 · 캡션). */
@Composable
fun AILimitsTableScene(kind: String, modifier: Modifier) {
    val groups = remember(kind) { ScreenScenes.aiLimitGroups(kind) }
    val colors = AingTheme.colors
    androidx.compose.foundation.layout.Box(modifier.background(colors.background).padding(horizontal = 16.dp, vertical = 12.dp)) {
        androidx.compose.foundation.layout.Column(
            Modifier.background(colors.surface, androidx.compose.foundation.shape.RoundedCornerShape(22.dp)).padding(16.dp),
            verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(12.dp),
        ) {
            com.yehsung.aingcheck.ui.screens.me.MeAILimitsTitle(null)
            MeAILimitsTable(groups, showsDeviceNames = kind != "one-device" && !kind.startsWith("absent"))
            androidx.compose.material3.Text(
                com.yehsung.aingcheck.core.stores.me.MeAILimitsText.aiLimitsCaption,
                style = androidx.compose.material3.MaterialTheme.typography.bodySmall,
                color = colors.label2,
            )
        }
    }
}

@Composable
fun GrassDetailScene(store: MeStore, axis: com.yehsung.aingcheck.core.stores.me.MeGrassAxis, modifier: Modifier) {
    val scope = rememberCoroutineScope()
    com.yehsung.aingcheck.ui.screens.me.GrassDetailScreen(store, axis, scope, modifier)
}

@Composable
fun CharacterPickerScene(store: MeStore, modifier: Modifier, heroCharacter: String? = null) {
    com.yehsung.aingcheck.ui.screens.me.CharacterPickerScreen(
        store, openShop = {}, openGachaMachine = {}, modifier = modifier, scrollable = false,
        // 스냅숏 기준선: 머리 그림만 다른 캐릭터로(한 군데만 다르다 — 〔B12〕 머리 판이 커져 루비 모자람 색만으로는 굵은 대조가 못 가른다).
        hero = if (heroCharacter == null) com.yehsung.aingcheck.ui.screens.me.CharacterPickerHero.Static
        else { spec, m -> com.yehsung.aingcheck.ui.screens.me.CharacterPickerHero.Static(spec.copy(characterId = heroCharacter), m) },
    )
}

@Composable
fun ProfileScene(store: MeStore, modifier: Modifier, showsAvatarRemoval: Boolean = false) {
    val scope = rememberCoroutineScope()
    com.yehsung.aingcheck.ui.screens.me.ProfileScreen(store, scope, onPickPhoto = {}, openCharacters = {}, modifier = modifier, scrollable = false, showsAvatarRemoval = showsAvatarRemoval)
}

@Composable
fun FeedbackScene(store: MeStore, modifier: Modifier) {
    val scope = rememberCoroutineScope()
    com.yehsung.aingcheck.ui.screens.me.FeedbackScreen(store, scope, modifier)
}

@Composable
fun SignedInDevicesScene(store: MeStore, modifier: Modifier) {
    SignedInDevicesScreen(store, confirmSignOut = {}, modifier = modifier, scrollable = false)
}

@Composable
fun WeeklyGoalScene(store: com.yehsung.aingcheck.core.stores.now.WeeklyGoalStore, modifier: Modifier) {
    WeeklyGoalScreen(store, modifier, scrollable = false)
}

@Composable
fun BlockedPeopleScene(store: com.yehsung.aingcheck.core.stores.messages.MessagesStore, modifier: Modifier) {
    BlockedPeopleScreen(store, modifier, scrollable = false)
}

/** 설명 시트 장면 내용(시험 픽스처 — iOS PushText · PushKind 와 같은 글자. 화면 상수는 조립이 W2-f 에서 넘긴다). */
object PrimerFixture {
    fun content(withChess: Boolean = true, groups: Boolean = false) = NotificationPrimerContent(
        title = "알림을 켜 둘까요?",
        body = "앱을 닫아 두어도 이런 소식을 바로 알려 드려요.",
        macNote = "맥에서 근무 중이고 방금 입력이 있었다면 메시지·오목 신청 알림은 폰에 보내지 않아요.",
        settingsNote = "종류별로 끄는 것은 나 탭 설정에서 할 수 있어요.",
        allow = "알림 켜기",
        later = "나중에",
        // 〔판 14 출시 전 R27〕 [groups] = 그룹 문이 열린 앱이 넘기는 묶음 다섯 줄(PhonePushKind.primerKinds · primerTitle · primerDetail — 아이폰
        // 1.0.25 B02). 기본(legacy)은 판 9 다섯 줄 그대로(DV-09 — 기준 그림 notification-primer-light 가 그 판이다).
        kinds = if (groups) listOf(
            NotificationPrimerContent.Kind("message", "메시지", "누가 나에게 메시지를 보내면"),
            NotificationPrimerContent.Kind("team_chat", "그룹", "그룹 대화방에 새 글이 오거나 가입 요청 · 결과가 오면"),
            NotificationPrimerContent.Kind("gomoku_invite", "대결 신청", "누가 1:1 대결을 신청하거나 방에 초대하면"),
            NotificationPrimerContent.Kind("feedback_reply", "제보 답장", "보낸 제보에 답장이 오면"),
            NotificationPrimerContent.Kind("work_check", "근무 확인", "폰으로 연 근무를 오래 확인하지 않으면"),
        ) else listOfNotNull(
            NotificationPrimerContent.Kind("message", "메시지", "누가 나에게 메시지를 보내면"),
            NotificationPrimerContent.Kind("gomoku_invite", "오목 신청", "누가 오목 대결을 신청하면"),
            if (withChess) NotificationPrimerContent.Kind("chess_invite", "체스 신청", "누가 체스 대결을 신청하면") else null,
            NotificationPrimerContent.Kind("feedback_reply", "제보 답장", "보낸 제보에 답장이 오면"),
            NotificationPrimerContent.Kind("work_check", "근무 확인", "폰으로 연 근무를 오래 확인하지 않으면"),
        ),
    )
}

@Composable
fun NotificationPrimerScene(content: NotificationPrimerContent, requesting: Boolean, modifier: Modifier) {
    NotificationPrimerSheet(content, isRequesting = requesting, onAllow = {}, onLater = {}, modifier = modifier)
}
