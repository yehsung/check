// 원본: 없음 — W3-b 화면 스냅숏(데스크톱 오프스크린 배율 2 · 밝음·어두움). 데모 픽스처로 채운 진짜 스토어를 그린다.
//
// 골든: ui/snapshots/screens/{rankings,me,settingscommon}/desktop/<장면>.png. 장면마다 진열장 시험(GallerySnapshotDesktopTest)과 같은 세 가지를 잰다:
//  ① 새로 세 번 그려도 같다 ② 골든과 같다(기록 기계 = 픽셀 그대로, 다른 러너 = 굵은 대조) ③ 같은 크기에 한 군데만 다른 장면은 다르다.
package com.yehsung.aingcheck.ui.screens.settingscommon

import com.yehsung.aingcheck.core.stores.me.startSuspensionAppeal
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.me.MeStageMood
import com.yehsung.aingcheck.core.stores.rankings.RankingsBoard
import com.yehsung.aingcheck.core.wire.models.PushPrefs
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.SnapshotCompare
import com.yehsung.aingcheck.ui.components.SnapshotPolicy
import com.yehsung.aingcheck.ui.screens.rankings.RankingsMyFace
import com.yehsung.aingcheck.ui.theme.AingAppearanceMode
import java.io.File
import com.yehsung.aingcheck.core.stores.me.setFollowUpDraft
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.test.assertNotNull
import kotlin.test.fail
import androidx.compose.runtime.CompositionLocalProvider

class ScreenSnapshotDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }
    private val width = 380
    private val meFace = RankingsMyFace("fox", CharacterMood.Working)
    private val notifications = FixedNotificationSettings(NotificationPermission.Granted, PushPrefs(message = true, gomokuInvite = true, feedbackReply = false), setOf("chess_invite"))

    private fun scene(dark: Boolean, height: Int, content: @Composable (Modifier) -> Unit): @Composable () -> Unit = {
        ScreenScene(dark, art, Modifier.size(width.dp, height.dp), content)
    }

    private val league by lazy { ScreenScenes.rankings(RankingsBoard.league) }
    private val pastLeague by lazy { ScreenScenes.rankings(RankingsBoard.league, oneMinuteMore = true) }
    private val me by lazy { ScreenScenes.me() }
    private val meOther by lazy { ScreenScenes.me(rubyOverride = (me.rubyBalance ?: 0) + 1) }
    private val settingsStore by lazy { ScreenScenes.me(settings = true) }

    private fun rankingsLeague(dark: Boolean) = check(
        "screens/rankings", "rankings-league-${theme(dark)}", RANKINGS_H,
        scene(dark, RANKINGS_H) { RankingsScene(league, meFace, it) },
        scene(dark, RANKINGS_H) { RankingsScene(pastLeague, meFace, it) },
    )

    private val allTime by lazy { ScreenScenes.rankings(RankingsBoard.minigame, allTime = true) }
    private val allTimeBumped by lazy { ScreenScenes.rankings(RankingsBoard.minigame, allTime = true, allTimeTopBumped = true) }

    /** 폰 경로의 [역대] 판: 전환 · 역대 제목 · 날짜 · 바닥 두 줄 · 어제 1등·상금 없음. 기준선 = 1위 이름만 다르다. */
    private fun rankingsAllTime(dark: Boolean) = check(
        "screens/rankings", "rankings-minigame-alltime-${theme(dark)}", RANKINGS_H,
        scene(dark, RANKINGS_H) { RankingsScene(allTime, meFace, it, isPhone = true) },
        scene(dark, RANKINGS_H) { RankingsScene(allTimeBumped, meFace, it, isPhone = true) },
    )

    private fun meHome(dark: Boolean) = check(
        "screens/me", "me-home-${theme(dark)}", ME_H,
        scene(dark, ME_H) { MeHomeScene(me, MeStageMood.working, it) },
        scene(dark, ME_H) { MeHomeScene(meOther, MeStageMood.working, it) },
    )

    private fun settings(dark: Boolean) = check(
        "screens/settingscommon", "settings-${theme(dark)}", SETTINGS_H,
        scene(dark, SETTINGS_H) { SettingsScene(settingsStore, AingAppearanceMode.Dark, notifications, it) },
        scene(dark, SETTINGS_H) { SettingsScene(settingsStore, AingAppearanceMode.Light, notifications, it) },
    )

    /** 〔판 22〕 안쪽 화면: 알림(기준선 = 오목 신청만 끔). */
    private fun settingsNotifications(dark: Boolean) = check(
        "screens/settingscommon", "settings-notifications-${theme(dark)}", NOTIFICATIONS_H,
        scene(dark, NOTIFICATIONS_H) { NotificationSettingsScreen(notifications, it, scrollable = false) },
        scene(dark, NOTIFICATIONS_H) {
            NotificationSettingsScreen(FixedNotificationSettings(NotificationPermission.Granted, PushPrefs(message = true, gomokuInvite = false, feedbackReply = false), setOf("chess_invite")), it, scrollable = false)
        },
    )

    /** 〔판 22〕 안쪽 화면: 화면 모드(기준선 = 고른 줄만 다름). */
    private fun settingsAppearance(dark: Boolean) {
        fun chosen(mode: AingAppearanceMode) = AppearanceStore(ScreenMemoryPrefs().apply { putString(AingAppearanceMode.STORAGE_KEY, mode.storedValue) })
        check(
            "screens/settingscommon", "settings-appearance-${theme(dark)}", APPEARANCE_H,
            scene(dark, APPEARANCE_H) { AppearanceScreen(chosen(AingAppearanceMode.Dark), it, scrollable = false) },
            scene(dark, APPEARANCE_H) { AppearanceScreen(chosen(AingAppearanceMode.Light), it, scrollable = false) },
        )
    }

    @Test fun settingsNotificationsLight() = settingsNotifications(false)
    @Test fun settingsNotificationsDark() = settingsNotifications(true)
    @Test fun settingsAppearanceLight() = settingsAppearance(false)
    @Test fun settingsAppearanceDark() = settingsAppearance(true)

    // ---------------------------------------------------------------- 나 탭 하위 화면(잔디 상세 · 캐릭터 고르기 · 프로필 · 제보 · 차단한 사람)

    private val sub by lazy { ScreenScenes.me(subScreens = true) }
    private val subTyped by lazy { ScreenScenes.me(subScreens = true).also { it.displayNameDraft = "새벽이"; it.feedbackDraft = "위젯이 안 보여요" } }

    /** 떠날 때 상태를 바꾸는 화면(제보 — 떠나면 새 답장을 '봤음'으로 적는다)은 그릴 때마다 새 스토어를 쓴다(세 번 그려 같은지 재는 자리). */
    private fun fresh(make: () -> com.yehsung.aingcheck.core.stores.me.MeStore): () -> com.yehsung.aingcheck.core.stores.me.MeStore {
        val stores = ArrayDeque(List(3) { make() })
        return { stores.removeFirst() }
    }

    /** 잔디 상세(오늘에 링 · 아래 막대에 오늘 값). 기준선 = 오늘 근무만 2시간 30분 → 2시간(칸 하나 · 막대 글자). */
    @Test
    fun grassDetailLight() {
        val shorter = ScreenScenes.me(subScreens = true, todayShorter = true)
        check(
            "screens/me", "me-grass-detail-light", GRASS_H,
            scene(false, GRASS_H) { GrassDetailScene(sub, com.yehsung.aingcheck.core.stores.me.MeGrassAxis.work, it) },
            scene(false, GRASS_H) { GrassDetailScene(shorter, com.yehsung.aingcheck.core.stores.me.MeGrassAxis.work, it) },
        )
    }

    /** 캐릭터 고르기(착용 중 여우 · 가진 것 먼저 · 가격 · 뽑기 · 선물). 기준선 = 루비 10(가격 줄이 '모자라요'로 흐려진다). */
    @Test
    fun characterPickerLight() = check(
        "screens/me", "me-character-picker-light", PICKER_H,
        scene(false, PICKER_H) { CharacterPickerScene(sub, it) },
        scene(false, PICKER_H) { CharacterPickerScene(sub, it, heroCharacter = "shiba") },
    )

    /**
     * 프로필(착용 캐릭터 얼굴 · 별명 · 상태메시지 · 착용 캐릭터 줄). 기준선 = 별명 칸에 "새벽이"(글자 수 · [저장]이 켜진다).
     * 상태메시지는 픽스처 끝의 그림 글자(📝)를 뺀 값이다: 그림 글자는 OS 글꼴로 그려지고(맥 Apple Color Emoji · Windows Segoe UI Emoji)
     * 그 글꼴의 줄 높이 · 기준선이 줄 전체를 옮긴다(7차 CI windows — 그림 글자 칸 최대 141, 칸을 덮어도 같은 줄 글자가 3px 내려 69).
     * 줄 하나(화면의 1.2%)는 W4c 의 그림 글자 칸 덮기(1% 이하)로 못 덮으니 입력에서 OS 글꼴 의존을 뺀다 — 그림 글자 렌더는 우리 코드가 아니다.
     */
    @Test
    fun profileLight() = check(
        "screens/me", "me-profile-light", PROFILE_H,
        scene(false, PROFILE_H) { ProfileScene(subProfile, it) },
        scene(false, PROFILE_H) { ProfileScene(subProfileTyped, it) },
    )
    private val subProfile by lazy { ScreenScenes.me(subScreens = true, statusGlyph = "") }
    private val subProfileTyped by lazy { ScreenScenes.me(subScreens = true, statusGlyph = "").also { it.displayNameDraft = "새벽이" } }

    /** 제보(쓰기 카드 · 내가 보낸 제보 세 줄 · 답장). 기준선 = 초안을 쓴 뒤(글자 수 · [보내기]가 켜진다). */
    @Test
    fun feedbackLight() {
        val next = fresh { ScreenScenes.me(subScreens = true) }
        check(
            "screens/me", "me-feedback-light", FEEDBACK_H,
            scene(false, FEEDBACK_H) { FeedbackScene(androidx.compose.runtime.remember { next() }, it) },
            scene(false, FEEDBACK_H) { FeedbackScene(subTyped, it) },
        )
    }

    /**
     * 〔판 16 다음 · A15〕 정지 중 제보 화면 — 맨 위 '이용이 정지된 계정이에요 · 잘못 막혔다면 알려 주세요' + [이의 신청](새 띠 없음).
     * 장면 = [이의 신청]을 누른 뒤(종류 요청 · 머리 채움). 기준선 = 같은 정지 화면에서 누르기 전(쓰기 칸 · 종류만 다름).
     */
    private fun feedbackSuspended(dark: Boolean) {
        val appealed = fresh {
            ScreenScenes.me(subScreens = true).also { it.feedbackDraft = "어제부터 갑자기 메시지가 안 보내져요"; it.startSuspensionAppeal(); it.feedbackAppealFocusPending = false }
        }
        val before = fresh { ScreenScenes.me(subScreens = true) }
        check(
            "screens/me", "me-feedback-suspended-${theme(dark)}", FEEDBACK_H,
            scene(dark, FEEDBACK_H) { m ->
                CompositionLocalProvider(com.yehsung.aingcheck.ui.components.kit.LocalSuspensionAppeal provides {}) { FeedbackScene(androidx.compose.runtime.remember { appealed() }, m) }
            },
            scene(dark, FEEDBACK_H) { m ->
                CompositionLocalProvider(com.yehsung.aingcheck.ui.components.kit.LocalSuspensionAppeal provides {}) { FeedbackScene(androidx.compose.runtime.remember { before() }, m) }
            },
        )
    }

    @Test fun feedbackSuspendedLight() = feedbackSuspended(false)
    @Test fun feedbackSuspendedDark() = feedbackSuspended(true)

    /**
     * 〔판 14 · B15〕 이어 쓰기 스위치가 꺼진 운영 지금 모습(옮긴 운영자 줄만 있는 이력을 받은 뒤)은 지금 제보 화면과 **한 점도 다르지 않다** —
     * 같은 골든 `me-feedback-light` 에 댄다. 이력을 정말 받았는지 먼저 잰다(안 받았으면 이 시험은 아무것도 재지 않는다).
     */
    @Test
    fun feedbackThreadsSwitchedOffLooksLikeToday() {
        val probe = ScreenScenes.me(subScreens = true, feedbackThreads = ScreenScenes.B15_THREADS_OFF)
        val held = assertNotNull(probe.feedbackThreads, "이력을 받지 못했다 — 장면이 feedback_threads 를 부르지 않았다")
        assertFalse(held.followUpOn)
        assertEquals(1, held.thread(ScreenScenes.FB02)?.lines?.size)
        val next = fresh { ScreenScenes.me(subScreens = true, feedbackThreads = ScreenScenes.B15_THREADS_OFF) }
        check(
            "screens/me", "me-feedback-light", FEEDBACK_H,
            scene(false, FEEDBACK_H) { FeedbackScene(androidx.compose.runtime.remember { next() }, it) },
            scene(false, FEEDBACK_H) { FeedbackScene(subTyped, it) },
        )
    }

    /**
     * 〔판 14 · B15〕 스위치를 켠 뒤 fb02 를 펼친 모습: 운영자 답 → 내가 이어 쓴 글 → 운영자 답(오래된 것부터) · 이어 쓰기 칸 · 글자 수 · [이어 쓰기].
     * 기준선 = 같은 장면에 이어 쓸 글을 적은 것(칸 글 · 글자 수만 바뀐다). 꺼짐과 켜짐의 차이는 `feedbackThreadsSwitchedOffLooksLikeToday` 와 상호작용 시험이 잰다.
     */
    private fun feedbackThread(dark: Boolean) {
        val on = fresh { ScreenScenes.me(subScreens = true, feedbackThreads = ScreenScenes.B15_THREADS_ON).also { it.open(com.yehsung.aingcheck.core.stores.me.MeRoute.Feedback(ScreenScenes.FB02)) } }
        val typed = ScreenScenes.me(subScreens = true, feedbackThreads = ScreenScenes.B15_THREADS_ON).also {
            it.open(com.yehsung.aingcheck.core.stores.me.MeRoute.Feedback(ScreenScenes.FB02))
            it.setFollowUpDraft(ScreenScenes.FB02, "네 기다릴게요")
        }
        check(
            "screens/me", "b15-feedback-thread-${theme(dark)}", FEEDBACK_H,
            scene(dark, FEEDBACK_H) { FeedbackScene(androidx.compose.runtime.remember { on() }, it) },
            scene(dark, FEEDBACK_H) { FeedbackScene(typed, it) },
        )
    }

    @Test fun feedbackThreadLight() = feedbackThread(false)
    @Test fun feedbackThreadDark() = feedbackThread(true)

    /**
     * 〔판 14 · A45〕 설정 > 로그인한 기기: 이 폰(이 기기 · 알림 받음 · [로그아웃]) · 맥([빼기]) · 이름 없는 아이폰('아이폰' · 알림 받음 · 로그아웃됨 · [빼기]).
     * 기준선 = 아이폰을 뺀 뒤(줄 하나가 빠진다). 어두운 · 밝은 모드는 색만 다르다(#r_HxsSbcUerv2o).
     */
    private fun signedInDevices(dark: Boolean) {
        val three = ScreenScenes.me(myDevices = ScreenScenes.A45_DEVICES)
        val two = ScreenScenes.me(myDevices = ScreenScenes.A45_DEVICES_TWO)
        check(
            "screens/settingscommon", "a45-signed-in-devices-${theme(dark)}", DEVICES_H,
            scene(dark, DEVICES_H) { SignedInDevicesScene(three, it) },
            scene(dark, DEVICES_H) { SignedInDevicesScene(two, it) },
        )
    }

    @Test fun signedInDevicesLight() = signedInDevices(false)
    @Test fun signedInDevicesDark() = signedInDevices(true)

    /**
     * 〔판 14 · A48〕 설정 > 내 주간 목표, 디버그 빌드 미리 보기(스위치 꺼짐): 미리 보기 한 줄 · 설명 · 한 주에 30시간 고르개 · [저장](같은 값이라 잠김) ·
     * [내 목표 없애기]. 기준선 = 내 목표 31시간(고르개 숫자만 바뀐다). 목표 없음 모습(그룹 목표 20 에서 시작 · '지금은 내 목표가 없어요' ·
     * [내 목표 없애기] 없음)은 누름 시험(A48WeeklyGoalDesktopTest)이 잰다. 두 모드는 색만 다르다.
     */
    private fun weeklyGoal(dark: Boolean) {
        val set = ScreenScenes.weeklyGoal(ScreenScenes.A48_OFF_30, preview = true)
        val other = ScreenScenes.weeklyGoal(ScreenScenes.A48_OFF_30.replace("\"goal_hours\":30", "\"goal_hours\":31"), preview = true)
        check(31 == other.goal?.goalHours) { "기준선 응답을 못 바꿨다" }
        check(
            "screens/settingscommon", "a48-weekly-goal-${theme(dark)}", WEEKLY_GOAL_H,
            scene(dark, WEEKLY_GOAL_H) { WeeklyGoalScene(set, it) },
            scene(dark, WEEKLY_GOAL_H) { WeeklyGoalScene(other, it) },
        )
    }

    @Test fun weeklyGoalLight() = weeklyGoal(false)
    @Test fun weeklyGoalDark() = weeklyGoal(true)

    /**
     * 〔판 14 · A48〕 출시 빌드 · 서버 스위치 꺼짐(운영 지금): 내 주간 목표를 받아 둔 설정 화면은 지금 설정 화면과 **한 점도 다르지 않다** — 같은 골든
     * `settings-light` · `settings-dark` 에 댄다. 응답을 정말 받았는지 먼저 잰다(안 받았으면 이 시험은 아무것도 재지 않는다).
     */
    private fun settingsWithWeeklyGoalOff(dark: Boolean) {
        val probe = ScreenScenes.me(settings = true, weeklyGoal = ScreenScenes.A48_OFF_30)
        val held = assertNotNull(probe.weeklyGoal?.goal, "my_weekly_goal 을 받지 못했다")
        assertFalse(held.enabled)
        assertEquals(30, held.goalHours, "내 목표를 정해 둔 계정이어도")
        check(
            "screens/settingscommon", "settings-${theme(dark)}", SETTINGS_H,
            scene(dark, SETTINGS_H) { SettingsScene(probe, AingAppearanceMode.Dark, notifications, it) },
            scene(dark, SETTINGS_H) { SettingsScene(probe, AingAppearanceMode.Light, notifications, it) },
        )
    }

    @Test fun settingsWithWeeklyGoalOffLooksLikeTodayLight() = settingsWithWeeklyGoalOff(false)
    @Test fun settingsWithWeeklyGoalOffLooksLikeTodayDark() = settingsWithWeeklyGoalOff(true)

    /** 차단한 사람 두 명. 기준선 = 한 명(줄 하나가 빠진다). */
    @Test
    fun blockedPeopleLight() {
        val two = ScreenScenes.blocked(2)
        val one = ScreenScenes.blocked(1)
        check(
            "screens/settingscommon", "blocked-people-light", BLOCKED_H,
            scene(false, BLOCKED_H) { BlockedPeopleScene(two, it) },
            scene(false, BLOCKED_H) { BlockedPeopleScene(one, it) },
        )
    }

    /** 알림 설명 시트(종 든 아잉 · 종류 다섯 · 아래 막대). 기준선 = 권한 창이 떠 있는 동안(두 단추가 잠긴다). */
    @Test
    fun notificationPrimerLight() = check(
        "screens/settingscommon", "notification-primer-light", PRIMER_H,
        scene(false, PRIMER_H) { NotificationPrimerScene(PrimerFixture.content(), requesting = false, it) },
        // 한 군데 다른 기준선: 제목 한 글자. '켜는 중' 단추(옅은 라벤더)는 새 디자인 밝은 판에서 칸 평균 차가 작아 굵은 대조의 기준선으로 약하다(12-08).
        scene(false, PRIMER_H) { NotificationPrimerScene(PrimerFixture.content().copy(title = "알림을 켜 둘래요?"), requesting = false, it) },
    )

    @Test fun rankingsLeagueLight() = rankingsLeague(false)
    @Test fun rankingsLeagueDark() = rankingsLeague(true)
    @Test fun rankingsAllTimeLight() = rankingsAllTime(false)
    @Test fun rankingsAllTimeDark() = rankingsAllTime(true)
    @Test fun meHomeLight() = meHome(false)
    @Test fun meHomeDark() = meHome(true)

    /**
     * 〔판 10 · WP-03〕 그룹 화면 문이 열린 나 탭(B안): 팀 이름 줄 자리가 '내 그룹 3개 · 그룹1 ›'. 기준선 = 그룹 하나(머리 수만 다르다).
     * 문이 닫힌 legacy 는 위 meHome* 이 지금 골든 그대로 잰다(팀 이름 줄).
     */
    @Test
    fun meHomeGroupsLight() {
        fun group(n: Int) = com.yehsung.aingcheck.core.wire.models.GroupSummary(teamId = "g-$n", name = "그룹$n")
        val three = com.yehsung.aingcheck.ui.screens.me.MeHomeRules.myGroupsRow(true, listOf(group(1), group(2), group(3)), "g-1")
        val one = com.yehsung.aingcheck.ui.screens.me.MeHomeRules.myGroupsRow(true, listOf(group(1)), "g-1")
        check(
            "screens/me", "me-home-groups-light", ME_H,
            scene(false, ME_H) { MeHomeScene(me, MeStageMood.working, it, myGroups = three) },
            scene(false, ME_H) { MeHomeScene(me, MeStageMood.working, it, myGroups = one) },
        )
    }
    @Test fun settingsLight() = settings(false)
    @Test fun settingsDark() = settings(true)

    /**
     * 〔새 디자인 4단계 · §7〕 폰 설정(폰 셸이 주는 LocalPhoneDesign): 로그아웃 = 계정 칸 안 빨간 글 줄(옛 토널 단추). 나머지는 위 settings 와 같은 장면.
     * 기준선 = 모양 고르기만 다름(위와 같은 한 군데).
     */
    private fun phoneSettings(dark: Boolean) = check(
        "screens/settingscommon", "phone-settings-${theme(dark)}", SETTINGS_H,
        scene(dark, SETTINGS_H) { m ->
            CompositionLocalProvider(com.yehsung.aingcheck.ui.components.kit.LocalPhoneDesign provides true) { SettingsScene(settingsStore, AingAppearanceMode.Dark, notifications, m) }
        },
        scene(dark, SETTINGS_H) { m ->
            CompositionLocalProvider(com.yehsung.aingcheck.ui.components.kit.LocalPhoneDesign provides true) { SettingsScene(settingsStore, AingAppearanceMode.Light, notifications, m) }
        },
    )

    @Test fun phoneSettingsLight() = phoneSettings(false)
    @Test fun phoneSettingsDark() = phoneSettings(true)

    private fun theme(dark: Boolean) = if (dark) "dark" else "light"

    private fun check(group: String, name: String, heightDp: Int, scene: @Composable () -> Unit, other: @Composable () -> Unit) {
        val renders = List(3) { DesktopSnapshots.render(width, heightDp, content = scene) }
        val out = DesktopSnapshots.outDir()
        for (i in 1..2) {
            val d = SnapshotCompare.diff(renders[0], renders[i])
            if (!d.identical) {
                DesktopSnapshots.writePng(renders[i], File(out, "$name-render${i + 1}.png"))
                fail("$name: 1장과 ${i + 1}장이 다르다($d) — 렌더가 굳지 않았다")
            }
        }
        val actual = renders[0]
        assertTrue(actual.distinctColors() >= 64, "$name: 색이 ${actual.distinctColors()}개뿐 — 장면이 그려지지 않았다")
        val golden = DesktopSnapshots.golden(group, name)
        if (DesktopSnapshots.recording()) {
            DesktopSnapshots.writePng(actual, golden)
            fail("$name: 골든을 기록했다(${golden.path}) — 기록 실행은 실패로 끝난다. 기록 변수 없이 다시 돌려 대조한다.")
        }
        assertTrue(golden.isFile, "$name: 골든이 없다(${golden.path}) — 이 맥에서 ${SnapshotCompare.RECORD_ENV}=1 로 기록한다")
        val expected = DesktopSnapshots.readPng(golden)
        val exact = SnapshotPolicy.isRecordingHost(System.getProperty("os.name"), System.getProperty("os.arch"))
        val diff = SnapshotCompare.diff(expected, actual)
        val coarse = SnapshotCompare.coarse(expected, actual)
        println("AINGCHECK-SNAPSHOT desktop $name mode=${if (exact) "exact" else "coarse"} ${actual.width}x${actual.height} diff=$diff coarse=$coarse")
        if (!(if (exact) diff.identical else coarse.withinTolerance)) {
            DesktopSnapshots.writePng(actual, File(out, "$name-actual.png"))
            SnapshotCompare.diffImage(expected, actual)?.let { DesktopSnapshots.writePng(it, File(out, "$name-diff.png")) }
            fail("$name: 골든과 다르다($diff · $coarse) — build/aingcheck-snapshots/desktop/$name-{actual,diff}.png")
        }
        val baseline = DesktopSnapshots.render(width, heightDp, content = other)
        assertEquals(actual.width to actual.height, baseline.width to baseline.height)
        val negative = SnapshotCompare.diff(actual, baseline)
        val negativeCoarse = SnapshotCompare.coarse(actual, baseline)
        println("AINGCHECK-SNAPSHOT-NEGATIVE desktop $name diff=$negative coarse=$negativeCoarse")
        assertFalse(negative.identical, "$name: 다른 입력인데 같은 픽셀 — 비교가 내용을 못 본다")
        assertTrue(negative.differingPixels in 1 until actual.argb.size / 4, "$name: 기준선 차이 ${negative.differingPixels}px — 한 군데만 달라야 한다")
        assertFalse(negativeCoarse.withinTolerance, "$name: 굵은 대조가 다른 입력을 못 잡는다($negativeCoarse)")
    }

    companion object {
        const val RANKINGS_H = 660
        const val ME_H = 1400
        const val SETTINGS_H = 1100
        const val NOTIFICATIONS_H = 640
        const val APPEARANCE_H = 260
        const val GRASS_H = 860
        const val PICKER_H = 980
        const val PROFILE_H = 940
        const val FEEDBACK_H = 1000
        const val BLOCKED_H = 300
        const val DEVICES_H = 420
        const val WEEKLY_GOAL_H = 420
        const val PRIMER_H = 820
    }
}
