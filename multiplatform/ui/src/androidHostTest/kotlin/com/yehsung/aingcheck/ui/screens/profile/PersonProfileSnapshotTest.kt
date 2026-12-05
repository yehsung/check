// 〔다음 판 · 프로필 12-05〕 프로필 시트 몸통 스냅숏(Roborazzi 판정 — ScreenSnapshots). 골든: ui/snapshots/screens/profile/android/.
// 장면 일곱(근무 중 · 쉬는 중 · 끊김 · 근무 숨김 · 정지 · 차단 · 나) × 밝음 · 어두움 + 근무 중 큰 글자(1.3) · 중간 글자(1.15) · 좁은 폭(320dp). 무대는 정지 초상(MeStageDefaults.Static).
// 모델은 판정 한 곳(PersonProfileRules.model)에서 만든다 — 시트가 판정을 그대로 그리는지 본다. 음성 기준선은 한 칸만 다른 입력(이번 주 시간 · 이름 한 글자).
package com.yehsung.aingcheck.ui.screens.profile

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.session.app.SessionClock
import com.yehsung.aingcheck.core.stores.profile.PersonProfileBlocks
import com.yehsung.aingcheck.core.stores.profile.PersonProfileContext
import com.yehsung.aingcheck.core.stores.profile.PersonProfileInput
import com.yehsung.aingcheck.core.stores.profile.PersonProfileLoad
import com.yehsung.aingcheck.core.stores.profile.PersonProfileModel
import com.yehsung.aingcheck.core.stores.profile.PersonProfileMyGroup
import com.yehsung.aingcheck.core.stores.profile.PersonProfileOrigin
import com.yehsung.aingcheck.core.stores.profile.PersonProfileRules
import com.yehsung.aingcheck.core.stores.profile.PersonProfileShape
import com.yehsung.aingcheck.core.stores.profile.PersonProfileWork
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.PersonCard
import com.yehsung.aingcheck.core.wire.models.PersonRankRow
import com.yehsung.aingcheck.core.wire.models.TeamMemberStatus
import com.yehsung.aingcheck.core.wire.models.WorkStatus
import com.yehsung.aingcheck.ui.screens.me.MeStageDefaults
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenFrame
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenSnapshots
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w360dp-h800dp-xhdpi")
class PersonProfileSnapshotTest {
    private val art = ScreenArt.bundledOnly()
    private val now = SessionClock.demoInstant
    private fun ago(seconds: Int): SwiftDate = now.addingTimeInterval(-seconds.toDouble())

    private fun member(
        id: String = "u-2",
        name: String = "민지",
        working: Boolean = true,
        seenAgo: Int = 10,
        week: Long = 13 * 3_600L + 20 * 60L,
        visible: Boolean = true,
        suspended: Boolean = false,
        role: String? = "deputy",
    ) = TeamMemberStatus(
        id = id, name = name, status = if (working) WorkStatus.working else WorkStatus.offWork,
        updatedAt = ago(seenAgo), currentSessionStartedAt = if (working) ago(2 * 3_600 + 13 * 60) else null,
        weeklyDurationSeconds = week, todayDurationSeconds = 3 * 3_600L, lastSeenAt = ago(seenAgo),
        workVisible = visible && !suspended, role = role, character = "fox", statusMessage = "오늘은 발표 준비 중이에요",
        center = "seoul", suspended = suspended,
    )

    private val groups = listOf(
        PersonProfileMyGroup("g-a", "새벽반", weeklyGoalHours = 40),
        PersonProfileMyGroup("g-b", "독서 모임"),
        PersonProfileMyGroup("g-c", "러닝 크루"),
    )

    private fun model(
        userID: String = "u-2",
        member: TeamMemberStatus? = member(),
        blocked: Boolean = false,
    ): PersonProfileModel = PersonProfileRules.model(
        PersonProfileInput(
            userID = userID, myUserID = "me", origin = PersonProfileOrigin.Members, gateOpen = true, deleted = false,
            fallbackName = "민지", context = PersonProfileContext.Group("g-a"),
            boardLoad = PersonProfileLoad.Loaded, member = member, fetchedAt = now, presenceAt = now,
            blocks = PersonProfileBlocks(true, false, false, if (blocked) setOf(userID) else emptySet(), emptySet()),
            rankLoad = PersonProfileLoad.Loaded,
            rankRows = listOf("u-1", "u-2", "me", "u-4", "u-5").mapIndexed { i, id -> PersonRankRow(PersonCard(userId = id), 0, (i + 1).toLong()) },
            goalHours = 40, myGroups = groups, directoryTeamIDs = setOf("g-a", "g-c"), inDirectory = true, now = now,
        ),
    )

    private fun scene(dark: Boolean, model: PersonProfileModel, userID: String = "u-2", fontScale: Float? = null, width: Dp? = null): @Composable () -> Unit = {
        ScreenSnapshots.Frame(dark, art, null) {
            val body: @Composable () -> Unit = {
                if (width == null) {
                    PersonProfileContent(model, userID, MeStageDefaults.Static, fillsHeight = true)
                } else {
                    // 좁은 폰(폭만 줄인다 — 틀은 360dp 그대로, 오른쪽은 빈 바탕).
                    Box(Modifier.width(width).fillMaxHeight()) { PersonProfileContent(model, userID, MeStageDefaults.Static, fillsHeight = true) }
                }
            }
            if (fontScale == null) {
                body()
            } else {
                val d = LocalDensity.current
                CompositionLocalProvider(LocalDensity provides Density(d.density, fontScale)) { body() }
            }
        }
    }

    /** 밝음 · 어두움을 둘 다 잰다(기록 실행은 판마다 실패로 끝나므로 둘 다 돈 뒤 첫 실패를 던진다 — 어두움이 기록되지 않는 일이 없게). */
    private fun check(name: String, model: PersonProfileModel, other: PersonProfileModel, userID: String = "u-2", fontScale: Float? = null, width: Dp? = null) {
        val failures = mutableListOf<Throwable>()
        for (dark in listOf(false, true)) {
            if ((fontScale != null || width != null) && dark) continue
            val suffix = if (dark) "dark" else "light"
            runCatching {
                ScreenSnapshots.check(
                    "screens/profile", "profile-$name-$suffix", ScreenFrame.Phone, art,
                    scene(dark, model, userID, fontScale, width), scene(dark, other, userID, fontScale, width),
                )
            }.exceptionOrNull()?.let { failures += it }
        }
        failures.firstOrNull()?.let { throw it }
    }

    @Test
    fun working() {
        val m = model()
        assertEquals(PersonProfileWork.Working, m.work)
        // 기준선은 이번 주 시간 하나만 — 값 글자가 작아져(labelLarge) 12시간은 어두움 굵은 대조에 못 미쳐 39시간(막대 길이도 크게 다르다).
        check("working", m, model(member = member(week = 39 * 3_600L)))
    }

    @Test
    fun workingLargeText() {
        check("working-large", model(), model(member = member(week = 12 * 3_600L)), fontScale = 1.3f)
    }

    /** 〔재검토 R-2〕 이번 주 '15시간 33분' — 360dp · 글자 1.0 에서 한 줄에 겨우 드는 값(검토가 잰 80dp / 칸 안 88dp). */
    private val wideWeek = 15 * 3_600L + 33 * 60L

    /** 〔재검토 R-2〕 중간 글자(1.15 — 픽셀 '크게' · 삼성 한두 단계) · 360dp: 값이 한 줄에 안 들면 세 칸을 세로로 쌓아 '분'까지 보인다. */
    @Test
    fun workingMidText() {
        check("working-mid-text", model(member = member(week = wideWeek)), model(member = member(week = 39 * 3_600L)), fontScale = 1.15f)
    }

    /** 〔재검토 R-2〕 좁은 폭(320dp · 글자 1.0 — '화면 크게 보기'로 창이 좁아진 폰). */
    @Test
    fun workingNarrow() {
        check("working-narrow-320", model(member = member(week = wideWeek)), model(member = member(week = 39 * 3_600L)), width = 320.dp)
    }

    /**
     * 〔재검토 R-2〕 세 칸은 값이 칸에 들면 가로 한 줄, 안 들면 세로로 쌓는다(글자 크기 1.3 이 아니어도). 진짜 안드로이드 글자 재기(Robolectric NATIVE)로
     * 칸의 자리를 잰다 — 쌓이지 않았는데 값이 넘치면 끝 '분'이 잘린 채 그려졌다.
     */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun tilesStackOnlyWhenAValueDoesNotFit() {
        data class Case(val label: String, val width: Dp, val fontScale: Float, val week: Long, val stacks: Boolean)
        val cases = listOf(
            Case("360dp · 글자 1.0 (기준선 — 든다)", 360.dp, 1f, wideWeek, false),
            Case("360dp · 글자 1.15", 360.dp, 1.15f, wideWeek, true),
            Case("360dp · 글자 1.2", 360.dp, 1.2f, wideWeek, true),
            Case("320dp · 글자 1.0", 320.dp, 1f, wideWeek, true),
            Case("360dp · 글자 1.0 · 한 주 123시간", 360.dp, 1f, 123 * 3_600L + 45 * 60L, true),
        )
        for (c in cases) {
            runComposeUiTest {
                setContent { scene(false, model(member = member(week = c.week)), fontScale = c.fontScale, width = c.width)() }
                waitForIdle()
                val today = onNodeWithTag(PersonProfileTags.TILE_TODAY).getBoundsInRoot()
                val week = onNodeWithTag(PersonProfileTags.TILE_WEEK).getBoundsInRoot()
                val stacked = week.top >= today.bottom
                assertEquals("${c.label}: 세 칸이 ${if (c.stacks) "쌓이지 않아 값이 잘린다" else "들어가는데도 쌓였다"}", c.stacks, stacked)
            }
        }
    }

    @Test
    fun resting() {
        val m = model(member = member(working = false))
        assertEquals(PersonProfileWork.Resting, m.work)
        check("resting", m, model(member = member(working = false, week = 12 * 3_600L)))
    }

    @Test
    fun stale() {
        val m = model(member = member(seenAgo = 600))
        assertEquals(PersonProfileWork.Stale, m.work)
        check("stale", m, model(member = member(seenAgo = 600, week = 12 * 3_600L)))
    }

    @Test
    fun hidden() {
        val m = model(member = member(visible = false))
        assertEquals(PersonProfileWork.Hidden, m.work)
        check("hidden", m, model(member = member(visible = false, name = "민주")))
    }

    @Test
    fun suspended() {
        val m = model(member = member(suspended = true))
        assertEquals(PersonProfileShape.Suspended, m.shape)
        check("suspended", m, model(member = member(suspended = true, name = "민주")))
    }

    @Test
    fun blocked() {
        val m = model(blocked = true)
        assertEquals(PersonProfileShape.Blocked, m.shape)
        check("blocked", m, model(blocked = true, member = member(name = "민주")))
    }

    @Test
    fun me() {
        val m = model(userID = "me", member = member(id = "me", name = "새벽"))
        assertEquals(PersonProfileShape.Me, m.shape)
        check("me", m, model(userID = "me", member = member(id = "me", name = "새벽", week = 39 * 3_600L)), userID = "me")
    }

    /** 〔검토 B-1〕 같은 그룹 아님 · 캐릭터 모름(1:1 머리) — 무대를 접고 얼굴(이니셜) · 이름 · ⋯[차단]만. 기준선 = 이름 한 글자만 다른 같은 장면. */
    private fun outside(name: String): PersonProfileModel = PersonProfileRules.model(
        PersonProfileInput(
            userID = "u-9", myUserID = "me", origin = PersonProfileOrigin.Conversation, gateOpen = true, deleted = false,
            fallbackName = name, context = PersonProfileContext.Outside, boardLoad = PersonProfileLoad.Loaded, member = null,
            blocks = PersonProfileBlocks(true, false, false, emptySet(), emptySet()), myGroups = groups, directoryTeamIDs = emptySet(),
            inDirectory = true, now = now,
        ),
    )

    @Test
    fun outsideUnknownCharacter() {
        val m = outside("하늘")
        assertEquals(PersonProfileShape.Outside, m.shape)
        assertEquals(null, m.characterID)
        check("outside-unknown", m, outside("하은"), userID = "u-9")
    }
}
