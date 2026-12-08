// 계약: server-contract.md §3-2 · §13-5(못 만듦 = 중립 한 줄) · §13-6 A · ◇38 · ◇39 (g1) · WBS WP-07 시험(UI 스냅숏: 목록 0/1/5 · 만들기 · 못 만듦 안내 · 찾기 줄 ·
//       미리보기) · layout-B.md · 가정 A-27
//
// 〔판 10 · WP-07〕 데스크톱 오프스크린(java.awt.headless=true) 두 갈래:
//  ① 스냅숏(밝음 — W4c 하네스의 세 판정: 세 번 그려 같다 · 골든과 같다 · 한 군데 다른 기준선은 다르다). 골든: ui/snapshots/screens/groups/desktop/.
//  ② 화면 의미: 목록 줄 누름 = 상세 · 동그라미 = 고르기 · 코드가 있어야 [들어가기] · 정지면 입구가 꺼짐 · 문 닫힘(legacy)은 안내만 하고 새 RPC 0회 ·
//     못 만듦은 양식 없이 중립 한 줄 · 요청 보냄이면 [요청 거두기] · 들어옴이면 [그룹 보기] + 내 근무 줄.
// 〔판 10 · WP-22〕 계약 §13-7(team_preview is_member — 11-26 서버 안정화 더함): 이미 든 그룹이면 들어가기 대신 '이미 든 그룹이에요 [열기]' — 서버 id 로
//     그 그룹 · id 가 없으면 그룹 목록 · 승인제 줄 없음 · 기다리는 동안 [열기] 돌림표.
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupAlreadyMember
import com.yehsung.aingcheck.core.stores.groups.GroupCancelResult
import com.yehsung.aingcheck.core.stores.groups.GroupCreateStore
import com.yehsung.aingcheck.core.stores.groups.GroupDiscoverStore
import com.yehsung.aingcheck.core.stores.groups.GroupJoinOutcome
import com.yehsung.aingcheck.core.stores.groups.GroupJoinStore
import com.yehsung.aingcheck.core.stores.groups.GroupListRow
import com.yehsung.aingcheck.core.stores.groups.GroupListRules
import com.yehsung.aingcheck.core.stores.groups.GroupListStore
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.groups.PublicGroupRowState
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.GroupPreview
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingDimens
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class GroupScreensDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun frame(heightDp: Int, content: @Composable () -> Unit): @Composable () -> Unit = W4cDesktopSnapshots.frame(false, W, heightDp, content)

    private val open = GroupListGate(open = true, entriesOpen = true, suspended = false)

    private fun summary(i: Int, role: String = "member", pending: Long = 0, unread: Long = 0, visibility: String = "public", policy: String = "open") =
        GroupSummary(
            teamId = "g-$i", name = listOf("아잉 개발", "디자인 스터디", "새벽 코딩", "주말 프로젝트", "소마")[i - 1], role = role,
            visibility = visibility, joinPolicy = policy, memberCount = (3 + i).toLong(), weeklyGoalHours = (20 + 10 * i).toLong(),
            pendingRequests = pending, chatUnread = unread, adminManaged = i == 5,
        )

    private val five: List<GroupSummary> = listOf(
        summary(1, role = "owner", pending = 2, unread = 4),
        summary(2, role = "deputy", visibility = "private", policy = "approval", pending = 1),
        summary(3, unread = 12),
        summary(4),
        summary(5, visibility = "private"),
    )

    @Composable
    private fun list(
        rows: List<GroupListRow>,
        gate: GroupListGate = open,
        pending: List<GroupPendingRow> = emptyList(),
        code: String = "",
        cancelNotice: GroupCancelResult? = null,
        actions: GroupListActions = GroupListActions.None,
        onSelect: (String) -> Unit = {},
    ) {
        val state = remember { TextFieldState(code) }
        GroupListContent(
            gate = gate, rows = rows, pending = pending, teamsMax = 5, loadFailed = false, cancelNotice = cancelNotice,
            code = state, canEnter = code.isNotEmpty(), onSelect = onSelect, onCancelRequest = {}, onRetry = {}, actions = actions,
        )
    }

    // ---------------------------------------------------------------- ① 스냅숏

    /** 목록 0개: 빈 안내 + 그룹 더하기(코드 · 찾기 · 만들기). 기준선 = 코드 칸에 코드가 들어 있는 판([들어가기]가 켜진다). */
    @Test
    fun listEmptyLight() = W4cDesktopSnapshots.check(
        "screens/groups", "group-list-0-light", W, LIST_H,
        frame(LIST_H) { list(emptyList()) },
        frame(LIST_H) { list(emptyList(), code = "ABCD1234") },
    )

    /** 목록 1개(고른 그룹 · 그룹원). 기준선 = 같은 줄이 고르지 않은 판. */
    @Test
    fun listOneLight() = W4cDesktopSnapshots.check(
        "screens/groups", "group-list-1-light", W, LIST_H,
        frame(LIST_H) { list(GroupListRules.rows(listOf(summary(1)), "g-1", chatOpen = true)) },
        frame(LIST_H) { list(GroupListRules.rows(listOf(summary(1)), null, chatOpen = true)) },
    )

    /** 목록 5개(역할 배지 · 가입 요청 수 · 새 글 · 비공개 · 승인제 · 운영자 관리 · 상한 한 줄 · 승인 기다리는 요청). 기준선 = 대화방 문이 닫힌 판(새 글 배지 없음). */
    @Test
    fun listFiveLight() {
        val pending = listOf(GroupPendingRow("g-9", "기다리는 그룹", isCancelling = false))
        W4cDesktopSnapshots.check(
            "screens/groups", "group-list-5-light", W, LIST5_H,
            frame(LIST5_H) { list(GroupListRules.rows(five, "g-2", chatOpen = true), pending = pending) },
            frame(LIST5_H) { list(GroupListRules.rows(five, "g-2", chatOpen = false), pending = pending) },
            // 〔판 13 · 그룹 사진〕 줄 앞 표지가 폭을 잡아 첫 줄 배지가 두 줄로 접힌다 — 기준선(새 글 배지 없음)은 그 둘째 줄이 빠져
            //   아래 줄이 모두 올라간다(차이 약 28%). 한 군데(새 글 배지)만 다른 장면은 그대로다.
            maxChangedFraction = 0.4,
        )
    }

    /** 만들기 양식. 기준선 = 승인제를 켠 판. */
    @Test
    fun createFormLight() = W4cDesktopSnapshots.check(
        "screens/groups", "group-create-light", W, CREATE_H,
        frame(CREATE_H) { createForm(approval = false) },
        frame(CREATE_H) { createForm(approval = true) },
    )

    @Composable
    private fun createForm(approval: Boolean) {
        val name = remember { TextFieldState("아잉 개발") }
        Column {
            GroupTopBar(GroupListText.createTitle, {})
            Column(Modifier.padding(horizontal = AingDimens.sideMargin), verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing)) {
                GroupCreateForm(
                    name = name, nameLength = 5, nameProblem = null, goalHours = 60, isPublic = true, requiresApproval = approval, notice = null,
                    canSubmit = true, isSubmitting = false, onStepGoal = {}, onPublic = {}, onApproval = {}, onSubmit = {},
                )
            }
        }
    }

    /** 못 만듦(`can_create_team=false`) — 진짜 스토어 · 서버 문으로 그린다. 양식 없이 중립 한 줄. 기준선 = 정지 안내(같은 자리 다른 한 줄). */
    @Test
    fun createUnavailableLight() = runTest {
        val unavailable = createStore(canCreate = false)
        val suspended = createStore(canCreate = true, suspended = true)
        W4cDesktopSnapshots.check(
            "screens/groups", "group-create-unavailable-light", W, SMALL_H,
            frame(SMALL_H) { GroupCreateScreen(unavailable, NoCreateActions) },
            frame(SMALL_H) { GroupCreateScreen(suspended, NoCreateActions) },
            maxChangedFraction = 0.4, // 작은 판(110dp)에서 안내 한 줄이 통째로 다르다
        )
    }

    /** 만든 뒤 공유 카드(코드 · 서버 링크 그대로 · 내 근무 보이기 줄). 기준선 = 내 근무를 끈 판(그 줄 글자 · 단추만 다르다). */
    @Test
    fun createdCardLight() = W4cDesktopSnapshots.check(
        "screens/groups", "group-created-light", W, CREATED_H,
        frame(CREATED_H) { created(showWork = true) },
        frame(CREATED_H) { created(showWork = false) },
    )

    @Composable
    private fun created(showWork: Boolean) {
        Column(Modifier.padding(AingDimens.sideMargin), verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing)) {
            GroupCreatedCard("아잉 개발", "NEWCODE1", "https://aing-check.vercel.app/g/NEWCODE1", onCopy = {}, onShare = {})
            GroupShowWorkRow(
                if (showWork) GroupListText.showWorkOn else GroupListText.showWorkOff, if (showWork) GroupListText.turnOff else GroupListText.turnOn,
                isSaving = false, failure = null, onToggle = {},
            )
        }
    }

    /** 찾기 줄(들어가기 · 승인제 요청 · 승인 기다리는 중 · 든 그룹 · 줄 아래 막힘 · 가린 이름 · 신고 깃발 · 더 보기). 기준선 = 한 줄이 들어가는 중. */
    @Test
    fun discoverRowsLight() = W4cDesktopSnapshots.check(
        "screens/groups", "group-discover-light", W, DISCOVER_H,
        frame(DISCOVER_H) { discover(joining = false) },
        // 한 군데 다른 기준선: 첫 줄 그룹 이름(굵은 글). '들어가는 중' 단추는 새 디자인 밝은 판에서 칸 평균 차가 작아 굵은 대조의 기준선으로 약하다(12-08).
        frame(DISCOVER_H) { discover(joining = false, firstName = "아잉 기획") },
    )

    @Composable
    private fun discover(joining: Boolean, firstName: String = "아잉 개발") {
        val query = remember { TextFieldState("아잉") }
        val rows = listOf(
            DiscoverRowModel("p-1", firstName, "7명 · 주 40시간", approval = false,
                state = if (joining) PublicGroupRowState.Joining else PublicGroupRowState.Joinable, notice = null, isCancelling = false),
            DiscoverRowModel("p-2", "아잉 디자인", "12명 · 주 30시간", approval = true, state = PublicGroupRowState.Joinable, notice = null, isCancelling = false),
            DiscoverRowModel("p-3", "아잉 새벽반", "4명 · 주 20시간", approval = true, state = PublicGroupRowState.Requested,
                notice = GroupListText.requested, isCancelling = false),
            // 〔판 13 · 세 기기 맞춤〕 깃발은 스토어가 정한다 — 내 그룹 줄 · 이름 가린 줄(사진 없음)은 깃발 없음(GroupDiscoverStore.reportTargets).
            DiscoverRowModel("p-4", "아잉 스터디", "9명 · 주 25시간", approval = false, state = PublicGroupRowState.Member, notice = null, isCancelling = false,
                reportTargets = emptyList()),
            DiscoverRowModel("p-5", GroupListText.hiddenName, "50명 · 주 60시간", approval = false, state = PublicGroupRowState.Joinable,
                notice = GroupListText.full, isCancelling = false, reportTargets = emptyList()),
        )
        GroupDiscoverContent(
            query = query, body = DiscoverBody.Rows, rows = rows, loadedQuery = "아잉", notice = null, noticeIsError = false, showWork = null,
            reportAvailable = true, hasMore = true, isLoadingMore = false, loadMoreFailed = false, isLoading = false,
            onBack = {}, onJoin = {}, onCancel = {}, onReport = {}, onMore = {}, onRetry = {},
        )
    }

    /** 코드 미리보기(요약 · 승인제 줄 · [가입 요청 보내기]). 기준선 = 인원이 하나 다른 판(요약 줄의 숫자만). */
    @Test
    fun joinPreviewLight() = W4cDesktopSnapshots.check(
        "screens/groups", "group-join-preview-light", W, JOIN_H,
        frame(JOIN_H) { join(policy = "approval") },
        frame(JOIN_H) { join(policy = "approval", members = 8) },
    )

    @Composable
    private fun join(policy: String, members: Long = 7) {
        val code = remember { TextFieldState("ABCD1234") }
        GroupJoinContent(
            open = true, suspended = false, code = code, isChecking = false,
            preview = GroupPreview(name = "아잉 개발", memberCount = members, weeklyGoalHours = 40, joinPolicy = policy, visibility = "public"),
            previewFailure = null, canJoin = true, isJoining = false, result = null, isCancelling = false, cancelNotice = null, showWork = null,
            onPreview = {}, onJoin = {}, onCancel = {}, onClose = {}, onOpenGroup = {},
        )
    }

    // ---------------------------------------------------------------- ② 의미

    /** 줄 누름 = 상세 · 동그라미 = 고르기 · 코드가 있어야 [들어가기] · 찾기 · 만들기 · 배지. */
    @Test
    fun listRowTapsOpenDetailAndCircleSelects(): Unit = runComposeUiTest {
        val opened = mutableListOf<String>()
        val selected = mutableListOf<String>()
        val joins = mutableListOf<String?>()
        var finds = 0
        var creates = 0
        val actions = object : GroupListActions {
            override fun back() {}
            override fun openGroup(teamID: String) { opened += teamID }
            override fun openJoin(code: String?) { joins += code }
            override fun openFind() { finds += 1 }
            override fun openCreate() { creates += 1 }
        }
        val code = mutableStateOf("")
        setContent {
            frame(LIST5_H) {
                val field = remember { TextFieldState("") }
                GroupListContent(
                    gate = open, rows = GroupListRules.rows(five.take(2), "g-1", chatOpen = true), pending = emptyList(), teamsMax = 5,
                    loadFailed = false, cancelNotice = null, code = field, canEnter = code.value.isNotEmpty(),
                    onSelect = { selected += it }, onCancelRequest = {}, onRetry = {}, actions = actions,
                )
                androidx.compose.runtime.LaunchedEffect(field) {
                    androidx.compose.runtime.snapshotFlow { field.text.toString() }.collect { code.value = it }
                }
            }()
        }
        waitForIdle()
        onNodeWithTag(GroupTags.row("g-2")).performClick()
        onNodeWithTag(GroupTags.select("g-2")).performClick()
        assertEquals(listOf("g-2"), opened, "줄 누름 = 상세(WP-08)")
        assertEquals(listOf("g-2"), selected, "동그라미 = 고르기")
        onNodeWithTag(GroupTags.ENTER).assertIsNotEnabled()
        onNodeWithTag(GroupTags.CODE).performTextInput("abcd-1234")
        waitForIdle()
        assertEquals("ABCD1234", code.value, "정규화해서 되쓴다(대문자 · 하이픈 제거)")
        onNodeWithTag(GroupTags.ENTER).assertIsEnabled().performClick()
        assertEquals(listOf<String?>("ABCD1234"), joins)
        onNodeWithTag(GroupTags.FIND).performClick()
        onNodeWithTag(GroupTags.CREATE).performClick()
        assertEquals(1, finds)
        assertEquals(1, creates)
        onNodeWithText("가입 요청 2").assertExists()
        onNodeWithText("그룹장").assertExists()
        onNodeWithText("2/5").assertExists()
    }

    /** 정지: 입구가 꺼지고 한 줄. */
    @Test
    fun suspendedDisablesEntries(): Unit = runComposeUiTest {
        var finds = 0
        val actions = object : GroupListActions by GroupListActions.None {
            override fun openFind() { finds += 1 }
        }
        setContent { frame(LIST_H) { list(emptyList(), gate = GroupListGate(open = true, entriesOpen = false, suspended = true), code = "ABCD1234", actions = actions) }() }
        waitForIdle()
        onNodeWithTag(GroupTags.SUSPENDED).assertExists()
        onNodeWithTag(GroupTags.ENTER).assertIsNotEnabled()
        onNodeWithTag(GroupTags.FIND).performClick()
        assertEquals(0, finds, "꺼진 줄은 누르지 못한다")
    }

    /**
     * 문 닫힘(legacy): 목록 · 만들기 · 찾기 · 코드 화면 모두 안내만 그리고, 진짜 스토어가 새 RPC 를 한 번도 부르지 않는다(입구는 숨겨져 있지만
     * 링크 · 저장된 경로로 들어온 경우).
     */
    @Test
    fun legacyScreensShowClosedAndMakeNoNewCalls() = runTest {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        val groups = GroupsStore(h.context, h.storeScope)
        val listStore = GroupListStore(groups)
        val createStore = GroupCreateStore(groups)
        val discover = GroupDiscoverStore(groups)
        val join = GroupJoinStore(groups, "ABCD1234")
        runComposeUiTest {
            setContent {
                frame(4 * 300) {
                    Column {
                        Box(Modifier.fillMaxWidth().height(300.dp)) { GroupListScreen(listStore, GroupListActions.None) }
                        Box(Modifier.fillMaxWidth().height(300.dp)) { GroupCreateScreen(createStore, NoCreateActions) }
                        Box(Modifier.fillMaxWidth().height(300.dp)) { GroupDiscoverScreen(discover, onBack = {}) }
                        Box(Modifier.fillMaxWidth().height(300.dp)) { GroupJoinSheet(join, onClose = {}, onOpenGroup = {}) }
                    }
                }()
            }
            waitForIdle()
            onAllNodesWithTag(GroupTags.CLOSED).assertCountEquals(4)
            onNodeWithTag(GroupTags.NAME).assertDoesNotExist()
            onNodeWithTag(GroupTags.SEARCH).assertDoesNotExist()
            onNodeWithTag(GroupTags.JOIN_CODE).assertDoesNotExist()
        }
        advanceUntilIdle()
        assertEquals(emptyList(), h.requests.filter { it.rpcName in NEW_GROUP_RPCS }.map { it.rpcName }, "legacy 는 새 그룹 RPC 0회")
        assertEquals(0, h.requests.count { it.rpcName == "join_team" || it.rpcName == "create_team" || it.rpcName == "lookup_team_by_code" })
    }

    /** 못 만듦: 양식(이름 칸 · [만들기]) 없이 중립 한 줄 — 이메일 · 구글 · 애플 가입 이야기를 하지 않는다(§13-5). */
    @Test
    fun cannotCreateShowsNeutralLineOnly() = runTest {
        val store = createStore(canCreate = false)
        runComposeUiTest {
            setContent { frame(SMALL_H) { GroupCreateScreen(store, NoCreateActions) }() }
            waitForIdle()
            onNodeWithTag(GroupTags.UNAVAILABLE).assertExists()
            onNodeWithText(GroupListText.createUnavailable).assertExists()
            onNodeWithTag(GroupTags.NAME).assertDoesNotExist()
            onNodeWithTag(GroupTags.SUBMIT).assertDoesNotExist()
            onNodeWithText("이메일", substring = true).assertDoesNotExist()
            onNodeWithText("구글", substring = true).assertDoesNotExist()
        }
    }

    /** 만들 수 있을 때: 이름을 쳐야 [만들기]가 켜진다. 21자면 까닭 줄 · 꺼짐. PR-05 두 줄. */
    @Test
    fun createFormEnablesSubmitOnValidName() = runTest {
        val store = createStore(canCreate = true)
        runComposeUiTest {
            setContent { frame(CREATE_H) { GroupCreateScreen(store, NoCreateActions) }() }
            waitForIdle()
            onNodeWithTag(GroupTags.SUBMIT).assertIsNotEnabled()
            onNodeWithTag(GroupTags.NAME).performTextInput("아잉 개발")
            waitForIdle()
            assertEquals("아잉 개발", store.name)
            onNodeWithTag(GroupTags.SUBMIT).assertIsEnabled()
            onNodeWithText(GroupListText.notAttendance).assertExists()
            onNodeWithText(GroupListText.leagueNotice).assertExists()
            onNodeWithTag(GroupTags.NAME).performTextInput("가".repeat(20))
            waitForIdle()
            onNodeWithText(GroupListText.nameTooLong).assertExists()
            onNodeWithTag(GroupTags.SUBMIT).assertIsNotEnabled()
        }
    }

    /** 코드 결과: 요청 보냄이면 [들어가기] 대신 [요청 거두기] · 들어옴이면 [그룹 보기] + 내 근무 줄. */
    @Test
    fun joinResultButtons(): Unit = runComposeUiTest {
        var cancels = 0
        val opened = mutableListOf<String>()
        val requested = GroupJoinSheetRules.result(GroupJoinOutcome.Requested("g-2"), GroupListText.requested)
        val joined = GroupJoinSheetRules.result(GroupJoinOutcome.Joined("g-2"), GroupListText.joined("아잉 개발"))
        val which = mutableStateOf(requested)
        setContent {
            frame(JOIN_TALL_H) {
                val code = remember { TextFieldState("ABCD1234") }
                GroupJoinContent(
                    open = true, suspended = false, code = code, isChecking = false,
                    preview = GroupPreview(name = "아잉 개발", joinPolicy = "approval"), previewFailure = null, canJoin = false, isJoining = false,
                    result = which.value, isCancelling = false, cancelNotice = null,
                    showWork = if (which.value === joined) GroupShowWorkModel(GroupListText.showWorkOn, GroupListText.turnOff, false, null) {} else null,
                    onPreview = {}, onJoin = {}, onCancel = { cancels += 1 }, onClose = {}, onOpenGroup = { opened += it },
                )
            }()
        }
        waitForIdle()
        onNodeWithTag(GroupTags.JOIN_SUBMIT).assertDoesNotExist()
        onNodeWithTag(GroupTags.JOIN_CANCEL).performClick()
        assertEquals(1, cancels)
        onNodeWithTag(GroupTags.OPEN_GROUP).assertDoesNotExist()
        which.value = joined
        waitForIdle()
        onNodeWithTag(GroupTags.JOIN_CANCEL).assertDoesNotExist()
        onNodeWithTag(GroupTags.SHOW_WORK).assertExists()
        onNodeWithTag(GroupTags.OPEN_GROUP).performClick()
        assertEquals(listOf("g-2"), opened)
    }

    /** 〔WP-22〕 이미 든 그룹(미리보기 ok + is_member): [들어가기] 없음 · '이미 든 그룹이에요' · [열기] = 서버 id(없으면 그룹 목록) · 승인제 줄 없음. */
    @Test
    fun alreadyMemberSheetOpensByServerID(): Unit = runComposeUiTest {
        val opened = mutableListOf<String>()
        var lists = 0
        val member = mutableStateOf(GroupJoinSheetRules.alreadyMember(GroupAlreadyMember("g-2"), pending = false))
        setContent {
            frame(JOIN_TALL_H) {
                val code = remember { TextFieldState("ABCD1234") }
                GroupJoinContent(
                    open = true, suspended = false, code = code, isChecking = false,
                    preview = GroupPreview(name = "아잉 개발", memberCount = 7, joinPolicy = "approval", id = "g-2", isMember = true),
                    previewFailure = null, canJoin = false, isJoining = false, result = member.value, isCancelling = false, cancelNotice = null, showWork = null,
                    onPreview = {}, onJoin = {}, onCancel = {}, onClose = {}, onOpenGroup = { opened += it }, onOpenGroups = { lists += 1 },
                )
            }()
        }
        waitForIdle()
        onNodeWithTag(GroupTags.JOIN_SUBMIT).assertDoesNotExist()
        onNodeWithText(GroupListText.alreadyMember).assertExists()
        onNodeWithText("이미 든 그룹이에요").assertExists()
        onNodeWithText(GroupListText.previewPolicy(GroupPreview(joinPolicy = "approval"))!!).assertDoesNotExist()
        onNodeWithText(GroupListText.open).assertExists()
        onNodeWithTag(GroupTags.OPEN_GROUP).assertIsEnabled().performClick()
        assertEquals(listOf("g-2"), opened, "서버 id 로 그 그룹을 연다")
        assertEquals(0, lists)

        member.value = GroupJoinSheetRules.alreadyMember(GroupAlreadyMember("g-2"), pending = true)
        waitForIdle()
        onNodeWithTag(GroupTags.OPEN_GROUP).assertIsNotEnabled()

        member.value = GroupJoinSheetRules.alreadyMember(GroupAlreadyMember(null), pending = false)
        waitForIdle()
        onNodeWithTag(GroupTags.OPEN_GROUP).performClick()
        assertEquals(1, lists, "id 를 모르면 그룹 목록(짐작하지 않는다)")
        assertEquals(listOf("g-2"), opened)
    }

    /** 〔WP-22〕 들어가기 결과 already_member 도 같은 글자 · [열기](들어옴은 [그룹 보기] 그대로). */
    @Test
    fun joinAlreadyMemberResultUsesOpenButton() {
        val already = assertNotNullModel(GroupJoinSheetRules.result(GroupJoinOutcome.AlreadyMember("g-2"), GroupListText.alreadyMember))
        assertTrue(already.alreadyMember)
        assertEquals("g-2", already.openTeamID)
        assertEquals(false, already.opensGroupList)
        val joined = assertNotNullModel(GroupJoinSheetRules.result(GroupJoinOutcome.Joined("g-2"), GroupListText.joined("아잉 개발")))
        assertEquals(false, joined.alreadyMember, "들어옴은 [그룹 보기] 그대로")
        assertEquals(null, GroupJoinSheetRules.alreadyMember(null, pending = false))
    }

    private fun assertNotNullModel(model: GroupJoinResultModel?): GroupJoinResultModel = kotlin.test.assertNotNull(model)

    // ---------------------------------------------------------------- 조립

    /** 서버 문을 [canCreate] · [suspended] 로 세운 진짜 만들기 스토어(로그인 없이 — 서버 문 계정 값만 심는다, 부르지 않는다). */
    private fun TestScope.createStore(canCreate: Boolean, suspended: Boolean = false): GroupCreateStore {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        val boot = ServerModeFixtures.appBootstrapGroup
            .replace("\"can_create_team\":true", "\"can_create_team\":$canCreate")
            .replace("\"suspended\":null", if (suspended) "\"suspended\":{\"until\":null,\"reason\":\"시험\"}" else "\"suspended\":null")
        h.session.serverGate.applyBootstrap(DemoFixtures.DEMO_USER, SwiftJson.decode(AppBootstrap.serializer(), boot))
        assertTrue(h.session.serverGate.groupsOpen)
        return GroupCreateStore(GroupsStore(h.context, h.storeScope))
    }

    private object NoCreateActions : GroupCreateActions {
        override fun back() {}
        override fun openGroup(teamID: String) {}
        override fun copy(text: String) {}
        override fun share(text: String) {}
    }

    companion object {
        const val W = 380
        const val LIST_H = 440
        const val LIST5_H = 880
        const val CREATE_H = 500
        const val SMALL_H = 110
        const val CREATED_H = 340
        const val DISCOVER_H = 560
        const val JOIN_H = 300
        const val JOIN_TALL_H = 640

        val NEW_GROUP_RPCS = setOf(
            "team_preview", "team_public_list", "team_create", "team_join", "team_join_public", "team_request_cancel", "team_set_my_prefs", "report_target",
        )
    }
}
