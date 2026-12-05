// 〔다음 판 · 프로필 12-05〕 프로필 판정(PersonProfileRules) — 인계 .claude/profile-1205/handoff-android.md §2 · §5 · §8.
// 기대값은 글자 리터럴로 쓴다(구현 상수로 기대값을 만들지 않는다). 장면마다 기준선과 **한 값만** 다르게 둔다 — 같은 입력끼리 비교하면 늘 초록이다.
package com.yehsung.aingcheck.core.stores.profile

import com.yehsung.aingcheck.core.session.app.SessionClock
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftURL
import com.yehsung.aingcheck.core.stores.now.NowBoardAdapter
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.core.wire.models.GroupBoardMember
import com.yehsung.aingcheck.core.wire.models.MemberWork
import com.yehsung.aingcheck.core.wire.models.PersonCard
import com.yehsung.aingcheck.core.wire.models.TeamWeeklyGoal
import com.yehsung.aingcheck.core.wire.models.PersonRankRow
import com.yehsung.aingcheck.core.wire.models.TeamMemberStatus
import com.yehsung.aingcheck.core.wire.models.WorkStatus
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class PersonProfileRulesTest {
    private val now = SessionClock.demoInstant
    private fun ago(seconds: Int): SwiftDate = now.addingTimeInterval(-seconds.toDouble())

    private fun member(
        id: String = "u-2",
        name: String = "민지",
        working: Boolean = true,
        seenAgo: Int = 10,
        startedAgo: Int = 3_600,
        week: Long = 7_200,
        visible: Boolean = true,
        suspended: Boolean = false,
        status: String? = "오늘도 화이팅",
        role: String? = "member",
        center: String? = null,
        focus: Boolean? = null,
        character: String? = "cat",
        avatar: String? = "https://example.invalid/a.png",
    ) = TeamMemberStatus(
        id = id, name = name, status = if (working) WorkStatus.working else WorkStatus.offWork,
        updatedAt = ago(seenAgo), currentSessionStartedAt = if (working) ago(startedAgo) else null,
        weeklyDurationSeconds = week, lastSeenAt = ago(seenAgo), avatarURL = SwiftURL.parse(avatar),
        workVisible = visible && !suspended, role = role, character = character, statusMessage = status, center = center, focusMode = focus,
        suspended = suspended,
    )

    private val loadedBlocks = PersonProfileBlocks(loaded = true, loading = false, failed = false, blockedIDs = emptySet(), hiddenIDs = emptySet())
    private val groups = listOf(
        PersonProfileMyGroup("g-a", "개발팀", weeklyGoalHours = 40),
        PersonProfileMyGroup("g-b", "독서 모임"),
        PersonProfileMyGroup("g-c", "러닝"),
    )

    /** 기준선: 같은 그룹(g-a) 그룹원 화면에서 연 근무 중인 다른 사람 · 차단 목록 받음 · 순위 받음. */
    private fun input(
        userID: String = "u-2",
        myUserID: String? = "me",
        origin: PersonProfileOrigin = PersonProfileOrigin.Members,
        gateOpen: Boolean = true,
        deleted: Boolean = false,
        context: PersonProfileContext = PersonProfileContext.Group("g-a"),
        boardLoad: PersonProfileLoad = PersonProfileLoad.Loaded,
        member: TeamMemberStatus? = member(),
        blocks: PersonProfileBlocks = loadedBlocks,
        unblocking: Boolean = false,
        rankLoad: PersonProfileLoad = PersonProfileLoad.Loaded,
        rankRows: List<PersonRankRow> = listOf(rankRow("u-1", 1), rankRow("u-2", 2), rankRow("u-3", 3)),
        goalHours: Long? = 40,
        myGroups: List<PersonProfileMyGroup> = groups,
        directory: Set<String>? = setOf("G-A", "g-c"),
        inDirectory: Boolean? = true,
        focusedElsewhere: Boolean = false,
        fetchedAt: SwiftDate = now,
        presenceAt: SwiftDate? = now,
        at: SwiftDate = now,
    ) = PersonProfileInput(
        userID = userID, myUserID = myUserID, origin = origin, gateOpen = gateOpen, deleted = deleted,
        fallbackName = "연 자리 이름", fallbackAvatarURL = "https://example.invalid/fallback.png", fallbackCharacter = "dog",
        context = context, boardLoad = boardLoad, member = member, fetchedAt = fetchedAt, presenceAt = presenceAt,
        blocks = blocks, unblocking = unblocking, rankLoad = rankLoad, rankRows = rankRows, goalHours = goalHours,
        myGroups = myGroups, directoryTeamIDs = directory, inDirectory = inDirectory, focusedElsewhere = focusedElsewhere, now = at,
    )

    private fun rankRow(id: String, rank: Long?) = PersonRankRow(PersonCard(userId = id, displayName = id), weekSeconds = 0, rank = rank)

    private val normalMenu = listOf(PersonProfileMenuItem.Report, PersonProfileMenuItem.Block, PersonProfileMenuItem.ReportAndBlock)

    // ---------------------------------------------------------------- 입구

    @Test
    fun opensOnlyWithGateAndLivePerson() {
        assertTrue(PersonProfileRules.opens(gateOpen = true, deleted = false, userID = "u-2"))
        assertFalse(PersonProfileRules.opens(gateOpen = false, deleted = false, userID = "u-2"), "그룹 문이 닫히면 입구가 없다")
        assertFalse(PersonProfileRules.opens(gateOpen = true, deleted = true, userID = "u-2"), "탈퇴한 사람은 열지 않는다")
        assertFalse(PersonProfileRules.opens(gateOpen = true, deleted = false, userID = ""), "id 를 모르면 열지 않는다")
        assertFalse(PersonProfileRules.opens(gateOpen = true, deleted = false, userID = null))
        assertTrue(PersonProfileRules.model(input()).opens)
        assertFalse(PersonProfileRules.model(input(gateOpen = false)).opens)
    }

    // ---------------------------------------------------------------- 맥락 그룹

    @Test
    fun contextKeepsOpenedGroupUntilItIsAbsent() {
        val base = PersonProfileRules.context("g-b", emptySet(), "g-a", groups.map { it.teamID }, setOf("g-c"), directoryFailed = false)
        assertEquals(PersonProfileContext.Group("g-b"), base, "연 그룹이 먼저다(디렉터리와 상관없이)")
        val absent = PersonProfileRules.context("g-b", setOf("G-B"), "g-a", groups.map { it.teamID }, setOf("g-c"), directoryFailed = false)
        assertEquals(PersonProfileContext.Group("g-c"), absent, "board 에 없던 그룹은 버리고 디렉터리 겹침으로 다시 고른다")
    }

    @Test
    fun contextPrefersSelectedGroupThenMyGroupOrder() {
        val ids = groups.map { it.teamID }
        assertEquals(PersonProfileContext.Group("g-a"), PersonProfileRules.context(null, emptySet(), null, ids, setOf("g-c", "g-a"), false), "내 그룹 순서로 첫 겹침")
        assertEquals(PersonProfileContext.Group("g-c"), PersonProfileRules.context(null, emptySet(), "g-c", ids, setOf("g-c", "g-a"), false), "겹침 중 고른 그룹이 먼저")
        assertEquals(PersonProfileContext.Outside, PersonProfileRules.context(null, emptySet(), "g-a", ids, setOf("g-zz"), false), "겹침이 없으면 같은 그룹 아님")
        assertEquals(PersonProfileContext.Outside, PersonProfileRules.context(null, emptySet(), "g-a", ids, emptySet(), false), "디렉터리에 없는 사람")
    }

    @Test
    fun contextWaitsForDirectoryAndNeverInventsOnFailure() {
        val ids = groups.map { it.teamID }
        assertEquals(PersonProfileContext.Pending, PersonProfileRules.context(null, emptySet(), "g-a", ids, null, directoryFailed = false))
        // 〔검토 B-6〕 이 시트가 부른 디렉터리 받기가 실패하면 '같은 그룹 아님'으로 접지 않고 받기 실패 모양이다.
        assertEquals(PersonProfileContext.Failed, PersonProfileRules.context(null, emptySet(), "g-a", ids, null, directoryFailed = true))
        val failed = PersonProfileRules.model(input(origin = PersonProfileOrigin.Conversation, context = PersonProfileContext.Failed, member = null))
        assertEquals(PersonProfileShape.Failed, failed.shape)
        assertTrue(failed.retryLine, "다시 시도 줄이 선다")
        assertEquals(normalMenu, failed.menu, "신고 · 차단은 그대로 열려 있다(모르는 사람처럼 막지 않는다)")
        assertEquals(PersonProfileMainButton.CloseOnly, failed.mainButton)
        val outside = PersonProfileRules.model(input(origin = PersonProfileOrigin.Conversation, context = PersonProfileContext.Outside, member = null))
        assertEquals(PersonProfileShape.Outside, outside.shape, "기준선: 받은 뒤 겹침이 없을 때만 같은 그룹 아님")
        assertFalse(outside.retryLine)
    }

    @Test
    fun contextUsesNowBoardWhenThePersonIsOnIt() {
        val ids = groups.map { it.teamID }
        val withBoard = PersonProfileRules.context(null, emptySet(), "g-a", ids, null, false, nowBoardGroupID = "g-b", nowBoardHasPerson = true)
        assertEquals(PersonProfileContext.Group("g-b"), withBoard, "지금 탭 board 에 그 사람이 있으면 디렉터리를 기다리지 않는다")
        val notOnBoard = PersonProfileRules.context(null, emptySet(), "g-a", ids, null, false, nowBoardGroupID = "g-b", nowBoardHasPerson = false)
        assertEquals(PersonProfileContext.Pending, notOnBoard)
        val boardAbsent = PersonProfileRules.context(null, setOf("g-b"), "g-a", ids, setOf("g-c"), false, nowBoardGroupID = "g-b", nowBoardHasPerson = true)
        assertEquals(PersonProfileContext.Group("g-c"), boardAbsent, "없던 그룹으로 되돌아가지 않는다(고리 막기)")
    }

    // ---------------------------------------------------------------- 차단 판정

    @Test
    fun blockedIsUnknownUntilTheListArrives() {
        val unknown = PersonProfileBlocks(loaded = false, loading = true, failed = false, blockedIDs = emptySet(), hiddenIDs = emptySet())
        assertNull(PersonProfileRules.blocked("u-2", unknown))
        assertEquals(true, PersonProfileRules.blocked("u-2", unknown.copy(hiddenIDs = setOf("U-2"))), "막 차단한 사람은 목록 전에도 차단")
        assertEquals(false, PersonProfileRules.blocked("u-2", loadedBlocks))
        assertEquals(true, PersonProfileRules.blocked("u-2", loadedBlocks.copy(blockedIDs = setOf("U-2"))), "목록 id 는 대소문자를 접는다")
        assertEquals(false, PersonProfileRules.blocked("u-2", unknown.copy(loading = false, failed = true)), "받기 실패 → 막 차단한 사람만으로")
    }

    // ---------------------------------------------------------------- 모양 · 단추 · ⋯

    @Test
    fun normalPersonShowsMessageAndFullMenu() {
        val m = PersonProfileRules.model(input())
        assertEquals(PersonProfileShape.Normal, m.shape)
        assertEquals("민지", m.name)
        assertEquals("https://example.invalid/a.png", m.avatarURL)
        assertEquals("cat", m.characterID)
        assertEquals("member", m.role)
        assertEquals("오늘도 화이팅", m.statusMessage)
        assertEquals(PersonProfileMainButton.Message, m.mainButton)
        assertTrue(m.mainEnabled)
        assertEquals(normalMenu, m.menu)
        assertTrue(m.menuEnabled)
        assertNull(m.tag)
        assertEquals("개발팀", m.contextGroupName)
        assertFalse(m.loadingLine)
        assertFalse(m.retryLine)
    }

    @Test
    fun conversationHeaderOnlyClosesTheSheet() {
        assertEquals(PersonProfileMainButton.CloseOnly, PersonProfileRules.model(input(origin = PersonProfileOrigin.Conversation)).mainButton)
        assertEquals(PersonProfileMainButton.Message, PersonProfileRules.model(input(origin = PersonProfileOrigin.TeamChat)).mainButton)
    }

    @Test
    fun meGetsEditProfileAndNoMenuEvenWhileLoading() {
        val me = PersonProfileRules.model(input(userID = "ME", member = member(id = "me")))
        assertEquals(PersonProfileShape.Me, me.shape, "내 id 는 대소문자를 접어 비교한다")
        assertEquals(PersonProfileMainButton.EditProfile, me.mainButton)
        assertTrue(me.mainEnabled)
        assertEquals(emptyList(), me.menu)
        assertEquals(emptyList(), me.sharedGroups, "나는 같이 있는 그룹 줄이 없다")
        assertNotNull(me.tiles)
        val loading = PersonProfileRules.model(input(userID = "me", boardLoad = PersonProfileLoad.Loading, member = null))
        assertEquals(PersonProfileShape.Me, loading.shape, "'나'는 board 를 기다리지 않는다")
        assertEquals(PersonProfileMainButton.EditProfile, loading.mainButton)
        assertTrue(loading.loadingLine)
        assertNull(loading.tiles)
        val failed = PersonProfileRules.model(input(userID = "me", boardLoad = PersonProfileLoad.Failed, member = null))
        assertTrue(failed.retryLine)
    }

    @Test
    fun meWithWorkHiddenInThatGroupGetsTheLineInsteadOfTiles() {
        val hiddenGroups = listOf(PersonProfileMyGroup("g-a", "개발팀", showWork = false, weeklyGoalHours = 40))
        val m = PersonProfileRules.model(input(userID = "me", member = member(id = "me"), myGroups = hiddenGroups))
        assertEquals("이 그룹엔 근무를 안 보여요", m.myWorkHiddenLine)
        assertNull(m.tiles)
        val shown = PersonProfileRules.model(input(userID = "me", member = member(id = "me")))
        assertNull(shown.myWorkHiddenLine)
    }

    @Test
    fun boardLoadingDisablesButtonsAndShowsFallbackFace() {
        val m = PersonProfileRules.model(input(boardLoad = PersonProfileLoad.Loading, member = null))
        assertEquals(PersonProfileShape.Loading, m.shape)
        assertEquals("연 자리 이름", m.name)
        assertEquals("https://example.invalid/fallback.png", m.avatarURL)
        assertEquals("dog", m.characterID)
        assertEquals(PersonProfileMainButton.Message, m.mainButton)
        assertFalse(m.mainEnabled)
        assertFalse(m.menuEnabled)
        assertTrue(m.loadingLine)
        assertNull(m.workLine)
        assertNull(m.tiles)
        assertEquals(emptyList(), m.sharedGroups)
        // 받았는데 그 사람이 없는 순간도 받는 중(시트가 맥락을 다시 고른다) — '같은 그룹 아님'이나 '근무 숨김'으로 읽지 않는다.
        assertEquals(PersonProfileShape.Loading, PersonProfileRules.model(input(member = null)).shape)
        assertEquals(PersonProfileShape.Loading, PersonProfileRules.model(input(context = PersonProfileContext.Pending)).shape)
    }

    @Test
    fun boardFailureShowsRetryAndJudgesButtonsByBlocksOnly() {
        val m = PersonProfileRules.model(input(boardLoad = PersonProfileLoad.Failed, member = null))
        assertEquals(PersonProfileShape.Failed, m.shape)
        assertTrue(m.retryLine)
        assertEquals(PersonProfileMainButton.Message, m.mainButton)
        assertTrue(m.mainEnabled)
        assertEquals(normalMenu, m.menu)
        val unknown = PersonProfileBlocks(loaded = false, loading = true, failed = false, blockedIDs = emptySet(), hiddenIDs = emptySet())
        val locked = PersonProfileRules.model(input(boardLoad = PersonProfileLoad.Failed, member = null, blocks = unknown))
        assertFalse(locked.mainEnabled, "차단 여부를 모르면 단추를 끈다")
        assertFalse(locked.menuEnabled)
        val blocked = PersonProfileRules.model(input(boardLoad = PersonProfileLoad.Failed, member = null, blocks = loadedBlocks.copy(blockedIDs = setOf("u-2"))))
        assertEquals(PersonProfileMainButton.None, blocked.mainButton)
        assertEquals(listOf(PersonProfileMenuItem.Unblock), blocked.menu)
        assertEquals(PersonProfileTag.Blocked, blocked.tag)
    }

    @Test
    fun suspendedShowsOnlyNameCharacterAndTag() {
        val m = PersonProfileRules.model(input(member = member(suspended = true)))
        assertEquals(PersonProfileShape.Suspended, m.shape)
        assertEquals(PersonProfileTag.Suspended, m.tag)
        assertEquals("민지", m.name)
        assertEquals("cat", m.characterID)
        assertNull(m.avatarURL, "정지된 남은 사진을 그리지 않는다")
        assertNull(m.statusMessage)
        assertNull(m.role)
        assertNull(m.workLine)
        assertNull(m.tiles)
        assertEquals(PersonProfileStage.Quiet, m.stage)
        assertEquals(PersonProfileMainButton.None, m.mainButton)
        assertEquals(listOf(PersonProfileMenuItem.Block), m.menu)
        assertTrue(m.menuEnabled)
        assertEquals(emptyList(), m.sharedGroups)
    }

    @Test
    fun suspendedWinsOverBlocked() {
        val both = PersonProfileRules.model(input(member = member(suspended = true), blocks = loadedBlocks.copy(blockedIDs = setOf("u-2"))))
        assertEquals(PersonProfileShape.Suspended, both.shape)
    }

    @Test
    fun blockedShowsUnblockOnly() {
        val m = PersonProfileRules.model(input(blocks = loadedBlocks.copy(hiddenIDs = setOf("u-2"))))
        assertEquals(PersonProfileShape.Blocked, m.shape)
        assertEquals(PersonProfileTag.Blocked, m.tag)
        assertEquals(PersonProfileMainButton.None, m.mainButton)
        assertEquals(listOf(PersonProfileMenuItem.Unblock), m.menu)
        assertTrue(m.menuEnabled)
        assertNull(m.avatarURL)
        assertNull(m.statusMessage)
        assertNull(m.tiles)
        assertFalse(PersonProfileRules.model(input(blocks = loadedBlocks.copy(hiddenIDs = setOf("u-2")), unblocking = true)).menuEnabled, "해제하는 동안 ⋯ 를 끈다")
    }

    @Test
    fun blocksUnknownKeepsNormalShapeButLocksButtons() {
        val unknown = PersonProfileBlocks(loaded = false, loading = true, failed = false, blockedIDs = emptySet(), hiddenIDs = emptySet())
        val m = PersonProfileRules.model(input(blocks = unknown))
        assertEquals(PersonProfileShape.Normal, m.shape)
        assertFalse(m.mainEnabled)
        assertFalse(m.menuEnabled)
    }

    @Test
    fun outsideShowsCloseOnlyInConversationAndNothingElsewhere() {
        val chat = PersonProfileRules.model(input(context = PersonProfileContext.Outside, member = null, origin = PersonProfileOrigin.TeamChat))
        assertEquals(PersonProfileShape.Outside, chat.shape)
        assertEquals(PersonProfileMainButton.None, chat.mainButton, "대화방에서 나간 사람: 메시지 단추 없음")
        assertEquals(listOf(PersonProfileMenuItem.Block), chat.menu)
        assertEquals("연 자리 이름", chat.name)
        assertNull(chat.avatarURL)
        assertNull(chat.workLine)
        val dm = PersonProfileRules.model(input(context = PersonProfileContext.Outside, member = null, origin = PersonProfileOrigin.Conversation))
        assertEquals(PersonProfileMainButton.CloseOnly, dm.mainButton)
        assertTrue(dm.mainEnabled)
    }

    // ---------------------------------------------------------------- 근무 줄 축

    @Test
    fun workLineFollowsTheWorkAxis() {
        val working = PersonProfileRules.model(input())
        assertEquals(PersonProfileWork.Working, working.work)
        assertEquals("근무 중 · 1시간째", working.workLine)
        assertEquals(PersonProfileStage.Working, working.stage)
        val just = PersonProfileRules.model(input(member = member(startedAgo = 30)))
        assertEquals("근무 중 · 방금 시작했어요", just.workLine)
        val resting = PersonProfileRules.model(input(member = member(working = false)))
        assertEquals(PersonProfileWork.Resting, resting.work)
        assertEquals("쉬는 중", resting.workLine)
        assertEquals(PersonProfileStage.Resting, resting.stage)
        val stale = PersonProfileRules.model(input(member = member(seenAgo = 600)))
        assertEquals(PersonProfileWork.Stale, stale.work)
        assertEquals("연결 끊김", stale.workLine)
        assertEquals(PersonProfileStage.Lost, stale.stage)
    }

    @Test
    fun hiddenWorkKeepsNameButDropsWorkAndShowsStatusOnlyFromDirectory() {
        val hidden = PersonProfileRules.model(input(member = member(visible = false)))
        assertEquals(PersonProfileShape.Normal, hidden.shape, "근무 숨김은 모양을 바꾸지 않는다(메시지는 보낼 수 있다)")
        assertEquals(PersonProfileWork.Hidden, hidden.work)
        assertNull(hidden.workLine)
        assertNull(hidden.tiles)
        assertEquals(PersonProfileStage.Quiet, hidden.stage)
        assertEquals("오늘도 화이팅", hidden.statusMessage, "디렉터리에 있으면 '보이기 끔'이다 — 상태메시지는 보인다")
        assertNull(PersonProfileRules.model(input(member = member(visible = false), inDirectory = false)).statusMessage, "디렉터리에 없으면 차단 사이일 수 있다")
        assertNull(PersonProfileRules.model(input(member = member(visible = false), inDirectory = null)).statusMessage, "모르면 보이지 않는다")
        assertEquals(PersonProfileMainButton.Message, hidden.mainButton)
    }

    // ---------------------------------------------------------------- 세 칸

    @Test
    fun tilesCarryWeekGoalAndRank() {
        val m = PersonProfileRules.model(input())
        val tiles = assertNotNull(m.tiles)
        assertEquals(PersonProfileRankTile.Shown(2, 3), tiles.rank)
        assertNotNull(tiles.goalProgress)
        assertFalse(tiles.goalReached)
        val noGoal = assertNotNull(PersonProfileRules.model(input(goalHours = null)).tiles)
        assertNull(noGoal.goalProgress, "목표를 모르면 막대가 없다(기본값으로 메우지 않는다)")
        val reached = assertNotNull(PersonProfileRules.model(input(member = member(week = 3 * 3_600L), goalHours = 1)).tiles)
        assertTrue(reached.goalReached)
    }

    @Test
    fun rankTileFollowsTheRankLoad() {
        assertEquals(PersonProfileRankTile.Loading, PersonProfileRules.model(input(rankLoad = PersonProfileLoad.Loading)).tiles?.rank)
        assertNull(PersonProfileRules.model(input(rankLoad = PersonProfileLoad.Failed)).tiles?.rank, "실패면 칸을 뺀다(두 칸)")
        assertNull(PersonProfileRules.model(input(rankRows = listOf(rankRow("u-1", 1)))).tiles?.rank, "순위 줄에 없으면 칸을 뺀다")
    }

    @Test
    fun rankUsesServerRankOrFallsBackToOrder() {
        assertEquals(PersonProfileRankTile.Shown(2, 3), PersonProfileRules.rank("u-2", listOf(rankRow("u-3", 3), rankRow("u-2", 2), rankRow("u-1", 1))))
        assertEquals(PersonProfileRankTile.Shown(2, 2), PersonProfileRules.rank("U-2", listOf(rankRow("u-1", null), rankRow("u-2", null))), "rank 가 없으면 차례")
        assertNull(PersonProfileRules.rank("u-9", listOf(rankRow("u-1", 1))))
    }

    // ---------------------------------------------------------------- 같이 있는 그룹 · 집중

    @Test
    fun sharedGroupsPutContextFirstAndOnlyMyGroups() {
        val m = PersonProfileRules.model(input(context = PersonProfileContext.Group("g-c"), directory = setOf("g-a", "g-c", "g-zz")))
        assertEquals(listOf("g-c" to true, "g-a" to false), m.sharedGroups.map { it.teamID to it.isContext })
        assertEquals(listOf("러닝", "개발팀"), m.sharedGroups.map { it.name })
        val beforeDirectory = PersonProfileRules.model(input(directory = null))
        assertEquals(listOf("g-a"), beforeDirectory.sharedGroups.map { it.teamID }, "디렉터리 전에는 연 그룹 하나만")
    }

    @Test
    fun focusComesFromBoardOrMessages() {
        assertFalse(PersonProfileRules.model(input()).focused)
        assertTrue(PersonProfileRules.model(input(member = member(focus = true))).focused)
        assertTrue(PersonProfileRules.model(input(focusedElsewhere = true)).focused)
        assertFalse(PersonProfileRules.model(input(member = member(suspended = true), focusedElsewhere = true)).focused, "정지 모양에는 집중 칩이 없다")
    }

    // ---------------------------------------------------------------- 〔검토 C-1〕 실제 board 줄(NowBoardAdapter) 로 근무 줄 · 오늘 · 이번 주

    /** 그룹 현황(team_status_board) 한 줄을 지금 탭 어댑터로 바꾼 것 — 시트가 실제로 넣는 모양(boardFetchedAt 이 있는 길). */
    private fun boardRow(
        fetchedAt: SwiftDate = now,
        working: Boolean = true,
        visible: Boolean? = true,
        today: Long = 3_000,
        week: Long = 9_000,
        stale: Boolean? = false,
        sinceAgo: Int = 3_600,
        withWork: Boolean = true,
        id: String = "u-2",
    ): TeamMemberStatus = NowBoardAdapter.member(
        GroupBoardMember(
            userId = id, displayName = "민지", role = "member", character = "cat", statusMessage = "오늘도 화이팅",
            work = if (withWork) {
                MemberWork(
                    visible = visible, isWorking = working, workingSince = SwiftISO8601.format(fetchedAt.addingTimeInterval(-sinceAgo.toDouble())),
                    todaySeconds = today, weekSeconds = week, stale = stale,
                )
            } else null,
        ),
        fetchedAt, "me",
    )

    private fun board(member: TeamMemberStatus, fetchedAt: SwiftDate, presenceAt: SwiftDate?, at: SwiftDate, userID: String = "u-2") =
        PersonProfileRules.model(input(userID = userID, member = member, fetchedAt = fetchedAt, presenceAt = presenceAt, at = at))

    @Test
    fun boardWorkingRowGrowsOnlyByTimeSinceFetch() {
        val fetched = now
        val base = board(boardRow(fetched), fetched, fetched, fetched)
        assertEquals(PersonProfileWork.Working, base.work)
        assertEquals(3_000, base.tiles!!.todaySeconds)
        assertEquals(9_000, base.tiles!!.weekSeconds)
        assertEquals("근무 중 · 1시간째", base.workLine)
        // (a) 받은 뒤 600초 — 받은 시각으로 끊김을 재면(앞 받기가 성공) 아직 살아 있고 정확히 600초씩만 더한다.
        val later = board(boardRow(fetched), fetched, fetched, fetched.addingTimeInterval(600.0))
        assertEquals(PersonProfileWork.Working, later.work)
        assertEquals(3_600, later.tiles!!.todaySeconds)
        assertEquals(9_600, later.tiles!!.weekSeconds)
        assertEquals("근무 중 · 1시간 10분째", later.workLine)
    }

    @Test
    fun boardServerStaleShowsConnectionLostAndStopsGrowing() {
        val fetched = now
        // (b) 서버 stale → '연결 끊김', 600초 뒤에도 서버 값 그대로.
        val m = board(boardRow(fetched, stale = true), fetched, fetched, fetched.addingTimeInterval(600.0))
        assertEquals(PersonProfileWork.Stale, m.work)
        assertEquals("연결 끊김", m.workLine)
        assertEquals(3_000, m.tiles!!.todaySeconds)
        assertEquals(9_000, m.tiles!!.weekSeconds)
        val fresh = board(boardRow(fetched, stale = false), fetched, fetched, fetched.addingTimeInterval(600.0))
        assertEquals(3_600, fresh.tiles!!.todaySeconds, "기준선: stale 하나만 다르면 자란다")
    }

    @Test
    fun boardRestingRowKeepsServerValues() {
        val fetched = now
        // (c) 쉬는 중 → 서버 값 그대로(600초 뒤에도).
        val m = board(boardRow(fetched, working = false), fetched, fetched, fetched.addingTimeInterval(600.0))
        assertEquals(PersonProfileWork.Resting, m.work)
        assertEquals("쉬는 중", m.workLine)
        assertEquals(3_000, m.tiles!!.todaySeconds)
        assertEquals(9_000, m.tiles!!.weekSeconds)
    }

    @Test
    fun boardFetchedBeforeMidnightCountsOnlyAfterMidnightAsToday() {
        // (d) KST 23:55 에 받고 다음 날 00:05 에 본다 → 어제 서버 초는 오늘에 넣지 않고 자정 뒤 300초만.
        val dayStart = TeamWeeklyGoal.koreanDayStart(now)
        val fetched = dayStart.addingTimeInterval(-300.0)
        val at = dayStart.addingTimeInterval(300.0)
        val m = board(boardRow(fetched), fetched, fetched, at)
        assertEquals(PersonProfileWork.Working, m.work)
        assertEquals(300, m.tiles!!.todaySeconds)
        val sameDay = board(boardRow(fetched), fetched, fetched, fetched.addingTimeInterval(240.0))
        assertEquals(3_240, sameDay.tiles!!.todaySeconds, "기준선: 자정을 넘지 않으면 서버 초 + 흐른 시간")
    }

    @Test
    fun boardRefreshFailureJudgesPresenceAtNow() {
        val fetched = now
        val at = fetched.addingTimeInterval(120.0)
        // (e) 다시 받기가 실패해 끊김을 지금 시각으로 재면(presenceAt = now) 120초 뒤 끊김 — 값이 더 자라지 않는다.
        val failed = board(boardRow(fetched), fetched, at, at)
        assertEquals(PersonProfileWork.Stale, failed.work)
        assertEquals("연결 끊김", failed.workLine)
        assertEquals(3_000, failed.tiles!!.todaySeconds)
        val ok = board(boardRow(fetched), fetched, fetched, at)
        assertEquals(PersonProfileWork.Working, ok.work, "기준선: 받은 시각으로 재면 아직 살아 있다")
        assertEquals(3_120, ok.tiles!!.todaySeconds)
    }

    @Test
    fun boardHiddenWorkFromMissingOrInvisibleWork() {
        val fetched = now
        // (f) work 가 없는 줄과 visible=false 줄은 따로 — 둘 다 근무 숨김(근무 줄 · 세 칸 없음).
        val noWork = board(boardRow(fetched, withWork = false), fetched, fetched, fetched)
        assertEquals(PersonProfileWork.Hidden, noWork.work)
        assertNull(noWork.workLine)
        assertNull(noWork.tiles)
        val invisible = board(boardRow(fetched, visible = false), fetched, fetched, fetched)
        assertEquals(PersonProfileWork.Hidden, invisible.work)
        assertNull(invisible.workLine)
        assertNull(invisible.tiles)
        assertEquals(PersonProfileWork.Working, board(boardRow(fetched, visible = true), fetched, fetched, fetched).work, "기준선: 보이면 근무 중")
    }

    @Test
    fun boardMyRestingRowIsMeShapeWithEditOnly() {
        val fetched = now
        // (g) 내 줄이 쉬는 중 → 나 모양 · '쉬는 중' · [내 프로필 고치기]만(⋯ 없음).
        val m = board(boardRow(fetched, working = false, id = "me"), fetched, fetched, fetched, userID = "me")
        assertEquals(PersonProfileShape.Me, m.shape)
        assertEquals("쉬는 중", m.workLine)
        assertEquals(PersonProfileMainButton.EditProfile, m.mainButton)
        assertTrue(m.menu.isEmpty())
    }

    // ---------------------------------------------------------------- 〔검토 D〕 정지 + 이미 차단 · 받는 중의 차단한 사람

    @Test
    fun suspendedAndAlreadyBlockedOffersUnblockOnly() {
        val blocked = PersonProfileBlocks(loaded = true, loading = false, failed = false, blockedIDs = setOf("u-2"), hiddenIDs = emptySet())
        val m = PersonProfileRules.model(input(member = member(suspended = true), blocks = blocked))
        assertEquals(PersonProfileShape.Suspended, m.shape)
        assertEquals(listOf(PersonProfileMenuItem.Unblock), m.menu)
        assertTrue(m.menuEnabled)
        assertFalse(PersonProfileRules.model(input(member = member(suspended = true), blocks = blocked, unblocking = true)).menuEnabled, "푸는 중엔 꺼진다")
        val notBlocked = PersonProfileRules.model(input(member = member(suspended = true)))
        assertEquals(listOf(PersonProfileMenuItem.Block), notBlocked.menu, "기준선: 차단하지 않았으면 [차단]")
        assertTrue(notBlocked.menuEnabled)
    }

    @Test
    fun loadingOrFailedShapeHidesPhotoOfBlockedPerson() {
        val blocked = PersonProfileBlocks(loaded = true, loading = false, failed = false, blockedIDs = setOf("u-2"), hiddenIDs = emptySet())
        assertNull(PersonProfileRules.model(input(boardLoad = PersonProfileLoad.Loading, blocks = blocked)).avatarURL)
        assertNull(PersonProfileRules.model(input(boardLoad = PersonProfileLoad.Failed, blocks = blocked)).avatarURL)
        assertEquals("https://example.invalid/fallback.png", PersonProfileRules.model(input(boardLoad = PersonProfileLoad.Loading)).avatarURL, "기준선: 차단하지 않았으면 연 자리 사진")
    }
}
