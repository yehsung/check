// 원본: Sources/CheckMobileKit/Now/NowStore.swift:694-823(knownEquippedCharacterID · widgetNoTeamMe · widgetWorkState · writeWidgetSnapshot ·
//       touchWidgetSnapshot · widgetTodoPreviews) · Sources/CheckMobileKit/Now/NowStoreAILimits.swift ·
//       Sources/CheckWidgetsKit/WidgetTodoToggle.swift:77-89(patchSnapshot — 위젯 체크의 스냅숏 몫) @ 3bd04bd
// 〔판 10 · WP-15〕 위젯 범위 = 지금 탭 범위(WBS WP-15 · 가정 A-29 · DV-15): 재료는 `my_work_state`(내 카드) + 고른 그룹 `team_status_board`(경과 있음)
//   + `app_user_directory`(내 다른 그룹 — 경과 없음). 최상위 `scope` 로 legacy 소속 없음 · group 개인 · group 그룹을 가른다(판 9 센티넬과 따로).
package com.yehsung.aingcheck.feature.phone.widget

import com.yehsung.aingcheck.core.stores.me.MeAILimitWidgetPanel
import com.yehsung.aingcheck.core.stores.now.NowMyCard
import com.yehsung.aingcheck.core.stores.now.NowStore
import com.yehsung.aingcheck.core.stores.now.NowWidgetSink
import com.yehsung.aingcheck.core.wire.SwiftDate

/**
 * 지금 탭이 위젯 스냅숏을 쓰는 자리(W2-b [NowWidgetSink] 의 구현 — Swift `NowStore.writeWidgetSnapshot` · `touchWidgetSnapshot` ·
 * `noteAILimitPanel`). 지금 탭 스토어는 **언제** 쓸지만 알리고(로그아웃이면 부르지 않는다), 무엇을 쓸지는 여기서 그 스토어의 값으로 만든다.
 *
 * **쓰는 주체는 이것 하나다** — 나 탭(AI 리밋)·캐릭터 표·위젯 할 일 체크도 값만 넘기고 쓰기는 이 자리를 지난다([noteAILimitPanel] ·
 * [writeAfterDirectoryChange] · [patchTodo]). 소스 계약 시험(PhoneSourceContractTest)이 쓰기 창구를 부르는 파일을 이 하나로 잠근다.
 *
 * @param equippedCharacterID 나 탭이 **아는** 착용 캐릭터 id(Swift `knownEquippedCharacterID` — 나 탭이 착용값을 받기 전이면 null 이라 지난 값을 지킨다).
 * @param characterFor 근무 중인 사람 얼굴의 캐릭터(Swift `context.characters.directory.characterID(for:)` — 모르면 null → 이니셜).
 */
class NowWidgetSnapshotSink(
    private val now: NowStore,
    private val writer: WidgetSnapshotWriter,
    private val equippedCharacterID: () -> String? = { null },
    private val characterFor: (userID: String) -> String? = { null },
) : NowWidgetSink {
    /** 받은 값으로 스냅숏을 고친다(같은 값이면 쓰기·새로고침 없음 — 쓰기 창구가 가른다). 아직 모르는 칸은 건드리지 않는다. */
    override fun write(deferWhileRefreshing: Boolean) {
        val session = now.context.sessionStore
        if (!session.isSignedIn || session.userID == null) return
        val at = now.context.clock.now()
        // 새로고침이 도는데 받아 둔 팀 상태가 끊김 임계(90초)보다 낡았으면 미룬다 — background 에서 돌아온 직후의 추정을 먼저 쓰면 30초 스로틀이
        // 그 추정을 30초 동안 붙든다. 스냅숏의 me 누적은 generatedAt 기준이라 할 일만 따로 쓸 수 없다 — 통째로 미룬다.
        if (deferWhileRefreshing && now.shouldDeferWidgetWrite(at)) return
        // 〔판 10 · WP-15〕 위젯 = 지금 탭과 같은 범위(DV-15 · A-29). 모드는 지금 탭 새로고침 길과 같은 값 하나(모르면 legacy).
        val group = now.isGroupMode
        // 서버가 아직 안 받은 [근무 시작] · [근무 종료]는 싣지 않는다(실패하면 위젯만 틀린 채 남는다).
        val card = now.widgetCard(at)
        // 소속 없음(판 9 합류 안내)은 legacy 만 — group 은 개인도 근무를 연다(GR-02).
        val noTeam = now.hasNoTeam && !group
        val hasMembership = now.membership != null
        // 방금 팀에 들어갔다 — 소속을 읽는 동안 위젯에 "팀에 참여하면" 을 남기지 않는다(모름 = "앱을 열면 채워져요").
        val settling = now.isSettlingTeam
        // 지금 탭과 같은 판정(group 개인 포함 — 개인은 현황이 없어 '팀 상태를 받았나'만 보면 목록이 한 번도 안 쓰였다, followups WP-15 ②).
        val people = if (now.hasLoadedWorkingPeople) now.workingPeople(at) else null
        val previews = now.widgetTodoPreviewRows()
        val characterID = equippedCharacterID()
        writer.update { snapshot ->
            var next = snapshot
            if (characterID != null) next = next.copy(characterID = characterID)
            if (card != null) {
                // 〔판 16 · 5번〕 이 폰이 연 근무면 늦어도 끝나는 때를 함께 싣는다(위젯이 그때 세기를 멈춘다).
                val tickUntil = if (card.isWorking) now.phoneSession?.latestEnd else null
                next = next.copy(me = meOf(card, tickUntil), scope = scopeOf(card, group, hasMembership))
            } else if (noTeam) {
                next = next.copy(me = noTeamMe, scope = WidgetSnapshot.Scope.legacyNoTeam)
            } else if (isNoTeamMark(next) && (hasMembership || settling || group)) {
                // 소속이 생겼는데(또는 켜는 날 group 이 됐는데) 내 상태는 아직 모른다 — "팀에 참여하면" 안내를 남기지 않는다(모름 = "앱을 열면 채워져요").
                next = next.copy(me = null, scope = null)
            } else if (!group && next.scope?.isGroupMode == true) {
                // 되돌리는 날(switch_off) — group 때 쓴 내 카드를 legacy 뜻으로 그리지 않는다(모름). 판 9 스냅숏은 이 칸이 없어 여기 오지 않는다.
                next = next.copy(me = null, scope = null)
            }
            if (people != null) {
                next = next.copy(
                    working = people.map { person ->
                        WidgetSnapshot.WorkingPerson(
                            name = person.name,
                            center = person.center,
                            teammate = person.isTeammate,
                            startedAt = if (person.isTeammate) person.startedAt else null,
                            characterID = characterFor(person.id),
                        )
                    },
                )
            }
            if (previews != null) {
                next = next.copy(
                    todosPreview = previews.map { row ->
                        WidgetSnapshot.TodoPreview(row.id.lowercase(), row.title, row.isDone, row.carryOverDays)
                    },
                )
            }
            next
        }
    }

    /** 새로고침이 성공했는데 값이 같아 파일이 그대로면 generatedAt 만 옮긴다(60초 넘게 낡았을 때만 — now-verify R4). */
    override fun touch(at: SwiftDate) {
        if (!now.context.sessionStore.isSignedIn) return
        writer.touchGeneratedAt(at, NowStore.widgetTouchAgeSeconds)
    }

    /**
     * AI 리밋 칸만 고친다(Swift `NowStoreAILimits.noteAILimitPanel` — 나 탭이 값을 만들어 넘기고 쓰기는 여기서).
     * 로그아웃 상태에서는 아무것도 하지 않는다(지운 파일을 다시 만들지 않게).
     */
    fun noteAILimitPanel(panel: MeAILimitWidgetPanel) {
        if (!now.context.sessionStore.isSignedIn) return
        writer.update { it.copy(aiLimits = panel) }
    }

    /**
     * 위젯 할 일 체크(W3-b `WidgetSnapshotTodoPatcher` 의 구현 — 조립이 꽂는다)가 스냅숏의 그 줄 체크 표시만 바꾼다. 로그아웃이면 아무것도 하지
     * 않는다(지운 파일을 다시 만들지 않게). 위젯 콜백 스레드에서 오면 조립이 앱 디스패처로 옮겨 부른다(쓰기 창구는 한 디스패처 — 머리말).
     */
    fun patchTodo(id: String, isCompleted: Boolean): Boolean {
        if (!now.context.sessionStore.isSignedIn) return false
        return writer.patchTodoPreview(id, isCompleted)
    }

    /** 캐릭터 표가 바뀌었다 — 근무 중 얼굴을 다시 쓴다(Swift `characters.onDirectoryChange = { now?.writeWidgetSnapshot() }`). */
    fun writeAfterDirectoryChange() {
        write(deferWhileRefreshing = true)
    }

    companion object {
        /**
         * 소속 없음 표시(위젯 "내 오늘"이 "앱을 열면 채워져요" 대신 팀 참여 안내를 그린다). 판 9 스냅숏에는 소속 칸이 없어 **목표 0시간인 me** 로
         * 싣는다(서버 목표는 1~168 이고 소속 있는 카드는 `max(1, …)` 로 싣으므로 0 은 이 뜻으로만 쓰인다). 〔판 10 · WP-15〕 legacy 전용이고
         * 최상위 `scope = legacyNoTeam` 과 함께 싣는다 — group 개인의 목표 없는 카드도 0 시간이라, 위젯은 `scope` 로 둘을 가른다.
         */
        val noTeamMe: WidgetSnapshot.Me = WidgetSnapshot.Me(working = false, sessionStartedAt = null, todaySeconds = 0, weekSeconds = 0, goalHours = 0)

        /** 스냅숏이 판 9 소속 없음 표시를 들고 있나(새 판은 `scope`, 옛 판 파일은 센티넬 me — 둘 다 알아본다). */
        fun isNoTeamMark(snapshot: WidgetSnapshot): Boolean =
            snapshot.scope == WidgetSnapshot.Scope.legacyNoTeam || (snapshot.scope == null && snapshot.me == noTeamMe)

        /**
         * 내 카드 → 스냅숏 me. 목표 있는 카드는 `max(1, …)`(서버 목표 1~168 — 0 센티넬과 겹치지 않게), **목표 없는 카드(group 개인 — PR-04)는 0**
         * 이고 `scope = personal` 이 그 뜻을 말한다(followups WP-15 ①: `max(1, …)` 가 `hasGoal` 을 무시해 개인 위젯에 1시간 목표 고리를 그렸다).
         */
        fun meOf(card: NowMyCard, tickUntil: SwiftDate? = null): WidgetSnapshot.Me = WidgetSnapshot.Me(
            working = card.isWorking,
            // 신호가 끊긴 세션은 위젯이 스스로 세지 않게 시작 시각을 싣지 않는다(마지막 신호에서 멈춘 값만).
            sessionStartedAt = if (card.isStale) null else card.sessionStartedAt,
            todaySeconds = card.todaySeconds,
            weekSeconds = card.weekSeconds,
            goalHours = if (card.hasGoal) maxOf(1, card.goalHours) else 0,
            status = workState(card),
            tickUntil = tickUntil,
        )

        /**
         * 내 카드를 쓴 범위: legacy = null(판 9 뜻 — 같은 바이트) · group 은 고른 그룹이 있으면 group, 없으면 personal.
         * 〔판 14 · A48〕 범위는 소속으로만 가른다(전에는 '목표 있는 카드'로 갈랐다 — 그때는 둘이 같았다). 그룹 없이 내 목표만 있는 사람은
         * personal 범위 + 목표 시간(계약 7절 '위젯 스냅숏').
         */
        fun scopeOf(card: NowMyCard, groupMode: Boolean, hasMembership: Boolean): WidgetSnapshot.Scope? = when {
            !groupMode -> null
            hasMembership -> WidgetSnapshot.Scope.group
            else -> WidgetSnapshot.Scope.personal
        }

        /** 내 카드 → 위젯 근무 상태 3갈래. 연결 끊김 = 근무 중인데 신호가 끊긴 카드. */
        fun workState(card: NowMyCard): WidgetSnapshot.WorkState = when {
            !card.isWorking -> WidgetSnapshot.WorkState.off
            card.isStale -> WidgetSnapshot.WorkState.disconnected
            else -> WidgetSnapshot.WorkState.working
        }
    }
}
