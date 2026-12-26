// 원본: Sources/CheckWidgetsKit/Widgets/AingWidgets.swift @ 3bd04bd (위젯 셋 — 지금 근무 중 S·M · 내 오늘 S · 오늘 할 일 M·L, ToggleTodoIntent)
// 원본: Sources/CheckWidgetsKit/Widgets/AingLimitsWidget.swift @ 3bd04bd (AI 리밋 M) · 없는 칸 글자·해치 @ 4137751e
// 원본: ios/Widgets/AingCheckWidgetsBundle.swift @ 3bd04bd (위젯 묶음 — 넷을 나열)
//
// Glance 위젯 4종(E§7.1). 그리는 값은 [AingWidgetRuntime.faces](조립이 W2-f 스냅숏으로 꽂는다)뿐이고, 네트워크는 할 일 체크의 `todo_sync` 한 번뿐이다
// (WidgetTodoToggle — 토큰 갱신 없음). 칸 밖을 누르면 앱의 지금 탭(명시적 Intent + 라우트 extra — E§4.6).
// 색은 ui 토큰(AingColors.Light/Dark)의 낮·밤 짝이다 — 위젯은 앱 화면 모드가 아니라 **기기 설정**을 따른다(AppearanceText.widgetNote).
// 수신자 클래스 이름은 AingWidgetKind 표에 고정돼 있다(바꾸면 홈 화면 위젯이 사라진다). 매니페스트 선언·위젯 정보 XML 은 조정자 패치(0001).
package com.yehsung.aingcheck.android.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.ActionParameters
import androidx.glance.action.actionParametersOf
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.LinearProgressIndicator
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.appwidget.updateAll
import androidx.glance.background
import androidx.glance.color.ColorProvider
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.layout.wrapContentHeight
import androidx.glance.semantics.contentDescription
import androidx.glance.semantics.semantics
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextDecoration
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.yehsung.aingcheck.android.R
import com.yehsung.aingcheck.android.routing.RouteIntents
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.core.rules.ailimit.AILimitFreshnessRule
import com.yehsung.aingcheck.ui.screens.me.AILimitUsageStage
import com.yehsung.aingcheck.ui.screens.me.MeAILimitColumnColor
import com.yehsung.aingcheck.ui.theme.AingColors
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

/**
 * 위젯의 프로세스 자리(조립 K11 이 Application.onCreate 에서 채운다 — assembly.md). 위젯 콜백이 콜드 스타트한 프로세스도 같은 Application 을 지나므로
 * 같은 값을 본다(E§5.2 "프로세스 안 조정자 하나만 갱신").
 */
object AingWidgetRuntime {
    /** 그릴 얼굴의 원천. 조립 전 · 로그아웃이면 로그인 안내(남의 지난 값을 그리지 않는다). */
    @Volatile
    var faces: AingWidgetFaceSource = AingWidgetFaces.SignedOut

    /** 할 일 체크 한 번(조립이 WidgetTodoToggle.run 에 앱의 창구·서비스를 묶어 꽂는다). null 이면 체크는 아무 일도 안 한다. */
    @Volatile
    var toggleTodo: (suspend (todoID: String) -> WidgetTodoToggle.Outcome)? = null

    /** 렌더 순간(앱 모듈 main 은 벽시계를 만들 수 있다 — 구조 시험 R2. 시험은 고정 시각을 꽂는다). */
    @Volatile
    var nowMillis: () -> Long = { System.currentTimeMillis() }

    private val revisions = MutableStateFlow(0L)

    /**
     * 〔판 23〕 '다시 읽어라' 번호. Glance 는 위젯을 한 번 그린 뒤 한동안(약 50초) 그 그림을 살려 두는데, 그동안 온 `updateAll` 은 provideGlance 를
     * 다시 부르지 않는다. 얼굴([faces])은 Compose 가 지켜보는 값이 아니라서 번호가 없으면 새 값을 읽지 않는다 — 근무를 시작해도 위젯이
     * '근무 안 함'에 머물고 앱을 다시 열어야 바뀌었다(12-24 판 22 손가락 확인).
     */
    val revision: StateFlow<Long> = revisions.asStateFlow()

    fun markChanged() = revisions.update { it + 1 }
}

/** 위젯 넷을 다시 그린다(앱이 스냅숏을 쓴 뒤 — W2-f 쓰기 창구의 30초 스로틀 뒤 · 할 일 체크 뒤 · 로그아웃 뒤). */
object AingWidgetUpdater {
    suspend fun updateAll(context: Context) {
        AingWidgetRuntime.markChanged()   // 살아 있는 그림이 새 값을 읽는다. 아래 넷은 잠든 그림을 깨운다.
        WorkingNowWidget().updateAll(context)
        MyTodayWidget().updateAll(context)
        TodosWidget().updateAll(context)
        AILimitsWidget().updateAll(context)
    }

    /** 홈 화면에 놓인 위젯 수(kind 별) — 진단·기기 시나리오가 읽는다. */
    suspend fun placedCount(context: Context, kind: AingWidgetKind): Int {
        val manager = GlanceAppWidgetManager(context)
        val type = when (kind) {
            AingWidgetKind.WorkingNow -> WorkingNowWidget::class.java
            AingWidgetKind.MyToday -> MyTodayWidget::class.java
            AingWidgetKind.Todos -> TodosWidget::class.java
            AingWidgetKind.AILimits -> AILimitsWidget::class.java
        }
        return manager.getGlanceIds(type).size
    }
}

/** 칸 크기(iOS systemSmall · systemMedium · systemLarge 자리 — dp). */
object AingWidgetSizes {
    val small = DpSize(170.dp, 170.dp)
    val medium = DpSize(360.dp, 170.dp)
    val large = DpSize(360.dp, 380.dp)

    fun isSmall(size: DpSize): Boolean = size.width < 250.dp
    fun isLarge(size: DpSize): Boolean = size.height >= 300.dp
}

// ---------------------------------------------------------------- 위젯 넷 + 수신자 넷

/**
 * 그릴 얼굴 — 번호([AingWidgetRuntime.revision])가 오를 때마다 다시 읽고, 다음에 다시 그릴 때(〔판 16 · 12-18 5번〕 명단이 낡는 때 · 근무가 끝났을
 * 수 있는 때 · 자정 · 1분 뒤)도 그 값으로 다시 건다.
 */
@Composable
private fun <Face> liveFace(context: Context, kind: AingWidgetKind, read: AingWidgetFaceSource.(Long) -> Face): Face {
    val revision by AingWidgetRuntime.revision.collectAsState()
    LaunchedEffect(revision) {
        val now = AingWidgetRuntime.nowMillis()
        AingWidgetRefreshAlarm.schedule(context, kind, AingWidgetRuntime.faces.nextRefreshMillis(kind, now))
    }
    return remember(revision) { AingWidgetRuntime.faces.read(AingWidgetRuntime.nowMillis()) }
}

class WorkingNowWidget : GlanceAppWidget() {
    override val sizeMode: SizeMode = SizeMode.Responsive(setOf(AingWidgetSizes.small, AingWidgetSizes.medium))
    override suspend fun provideGlance(context: Context, id: GlanceId) = provideContent {
        val face = liveFace(context, AingWidgetKind.WorkingNow) { workingNow(it) }
        WidgetContainer { WorkingNowContent(face) }
    }
}

class MyTodayWidget : GlanceAppWidget() {
    override val sizeMode: SizeMode = SizeMode.Single
    override suspend fun provideGlance(context: Context, id: GlanceId) = provideContent {
        val face = liveFace(context, AingWidgetKind.MyToday) { myToday(it) }
        WidgetContainer { MyTodayContent(face) }
    }
}

class TodosWidget : GlanceAppWidget() {
    override val sizeMode: SizeMode = SizeMode.Responsive(setOf(AingWidgetSizes.medium, AingWidgetSizes.large))
    override suspend fun provideGlance(context: Context, id: GlanceId) = provideContent {
        val face = liveFace(context, AingWidgetKind.Todos) { todos(it) }
        WidgetContainer { TodosContent(face) }
    }
}

class AILimitsWidget : GlanceAppWidget() {
    override val sizeMode: SizeMode = SizeMode.Single
    override suspend fun provideGlance(context: Context, id: GlanceId) = provideContent {
        val face = liveFace(context, AingWidgetKind.AILimits) { aiLimits(it) }
        WidgetContainer { AILimitsContent(face) }
    }
}

/** 알람 · 시스템이 보낸 갱신도 살아 있는 그림에게는 닿지 않는다 — 번호부터 올린다. */
abstract class AingWidgetReceiver : GlanceAppWidgetReceiver() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        AingWidgetRuntime.markChanged()
        super.onUpdate(context, appWidgetManager, appWidgetIds)
    }
}

class WorkingNowWidgetReceiver : AingWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = WorkingNowWidget()
}

class MyTodayWidgetReceiver : AingWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = MyTodayWidget()
}

class TodosWidgetReceiver : AingWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = TodosWidget()
}

class AILimitsWidgetReceiver : AingWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = AILimitsWidget()
}

/** 할 일 줄 체크(iOS ToggleTodoIntent). 위젯 프로세스(= 앱 프로세스)의 다른 스레드에서 돈다 — 본문은 WidgetTodoToggle(토큰 갱신 없음). */
class ToggleTodoAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val id = parameters[TODO_ID] ?: return
        AingWidgetRuntime.toggleTodo?.invoke(id)
        AingWidgetUpdater.updateAll(context)
    }

    companion object {
        val TODO_ID = ActionParameters.Key<String>("todoID")
    }
}

// ---------------------------------------------------------------- 색(ui 토큰의 낮·밤 짝)

internal object WidgetInk {
    private fun pair(pick: (AingColors) -> androidx.compose.ui.graphics.Color): ColorProvider =
        ColorProvider(day = pick(AingColors.Light), night = pick(AingColors.Dark))

    val background = pair { it.widgetBackground }
    val primary = pair { it.label }
    val secondary = pair { it.label2 }
    val tertiary = pair { it.label3Text }
    val separator = pair { it.separator }
    val fill = pair { it.fill }
    val accent = pair { it.accent }
    val accentFill = pair { it.accentFill }
    val onAccentFill = pair { it.onAccentFill }
    val working = pair { it.working }
    val workingDot = pair { it.workingDot }
    val pending = pair { it.pending }
    val offWork = pair { it.offWork }
    val offWorkDot = pair { it.offWorkDot }
    val aiToken = pair { it.aiToken }
    val danger = pair { it.danger }

    /** 그 창이 없는 칸 — 폰 카드와 **같은 한 표**(`MeAILimitColumnColor`)다. */
    val limitAbsentText = pair { MeAILimitColumnColor.absentText(it) }
    val limitAbsentTrack = pair { MeAILimitColumnColor.absentTrack(it) }

    fun tone(tone: WidgetTone): ColorProvider = when (tone) {
        WidgetTone.Working -> working
        WidgetTone.Lost -> pending
        WidgetTone.Off -> offWork
    }
}

private fun style(size: Int, weight: FontWeight = FontWeight.Normal, color: ColorProvider = WidgetInk.primary, decoration: TextDecoration? = null) =
    TextStyle(color = color, fontSize = size.sp, fontWeight = weight, textDecoration = decoration)

// ---------------------------------------------------------------- 공통 껍데기

/** 바탕(흰색 / 남색) · 모서리 · 탭하면 지금 탭. */
@Composable
private fun WidgetContainer(content: @Composable () -> Unit) {
    val context = LocalContext.current
    val open = RouteIntents.explicit(context, RouteRequest(AingWidgetLinks.now), proof = null)
    Box(
        GlanceModifier
            .fillMaxSize()
            .background(WidgetInk.background)
            .cornerRadius(22.dp)
            .padding(14.dp)
            .clickable(actionStartActivity(open)),
    ) { content() }
}

@Composable
private fun Head(title: String, active: Boolean) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(GlanceModifier.size(7.dp).cornerRadius(4.dp).background(if (active) WidgetInk.workingDot else WidgetInk.offWorkDot)) {}
        Spacer(GlanceModifier.width(5.dp))
        Text(title, style = style(13, FontWeight.Medium, WidgetInk.secondary), maxLines = 1)
    }
}

@Composable
private fun SignedOutContent(hint: String?) {
    Column(GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically, horizontalAlignment = Alignment.Start) {
        Text(AingWidgetText.signedOut, style = style(15, FontWeight.Bold), maxLines = 2)
        if (hint != null) {
            Spacer(GlanceModifier.height(4.dp))
            Text(hint, style = style(12, color = WidgetInk.secondary), maxLines = 2)
        }
    }
}

// ---------------------------------------------------------------- 지금 근무 중

@Composable
private fun WorkingNowContent(face: WorkingNowFace) {
    when (face) {
        is WorkingNowFace.SignedOut -> SignedOutContent(face.hint)
        is WorkingNowFace.Message -> Column(GlanceModifier.fillMaxSize()) {
            Head(AingWidgetText.workingTitle, false)
            Spacer(GlanceModifier.defaultWeight())
            Text(face.text, style = style(14, FontWeight.Bold), maxLines = 2)
            Spacer(GlanceModifier.defaultWeight())
        }
        is WorkingNowFace.People -> if (AingWidgetSizes.isSmall(LocalSize.current)) WorkingSmall(face) else WorkingMedium(face)
    }
}

@Composable
private fun WorkingSmall(face: WorkingNowFace.People) {
    Column(GlanceModifier.fillMaxSize()) {
        Head(AingWidgetText.workingTitle, face.total > 0)
        Spacer(GlanceModifier.height(6.dp))
        Text(AingWidgetText.people(face.total), style = style(34, FontWeight.Bold), maxLines = 1)
        if (face.total == 0) {
            Text(AingWidgetText.workingEmpty, style = style(12, color = WidgetInk.secondary), maxLines = 2)
        } else {
            Spacer(GlanceModifier.height(6.dp))
            Text(face.namesLine, style = style(13, FontWeight.Medium), maxLines = 1)
        }
        Spacer(GlanceModifier.defaultWeight())
        Row(GlanceModifier.fillMaxWidth()) {
            Text(face.footer ?: "", style = style(11, color = WidgetInk.secondary), maxLines = 1, modifier = GlanceModifier.defaultWeight())
            Text(face.ago, style = style(11, color = WidgetInk.secondary), maxLines = 1)
        }
    }
}

@Composable
private fun WorkingMedium(face: WorkingNowFace.People) {
    Row(GlanceModifier.fillMaxSize()) {
        Column(GlanceModifier.width(84.dp)) {
            Head(AingWidgetText.workingShortTitle, face.total > 0)
            Spacer(GlanceModifier.height(6.dp))
            Text(AingWidgetText.people(face.total), style = style(34, FontWeight.Bold), maxLines = 1)
            // 〔판 10 · WP-15〕 group 스냅숏은 '이 그룹 N · 다른 그룹 N'(legacy 는 판 9 '우리 팀 N · 다른 팀 N').
            if (face.teammateCount > 0) Text(AingWidgetText.firstGroupCount(face.teammateCount, face.groupWords), style = style(12, color = WidgetInk.secondary), maxLines = 1)
            if (face.otherCount > 0) Text(AingWidgetText.otherGroupCount(face.otherCount, face.groupWords), style = style(12, color = WidgetInk.secondary), maxLines = 1)
            Spacer(GlanceModifier.defaultWeight())
            Text(face.ago, style = style(11, color = WidgetInk.secondary), maxLines = 1)
        }
        Spacer(GlanceModifier.width(14.dp))
        Box(GlanceModifier.width(1.dp).fillMaxHeight().background(WidgetInk.separator)) {}
        Spacer(GlanceModifier.width(14.dp))
        if (face.total == 0) {
            Column(GlanceModifier.defaultWeight(), verticalAlignment = Alignment.CenterVertically) {
                Text(AingWidgetText.workingEmptyTitle, style = style(14, FontWeight.Bold), maxLines = 1)
                Text(AingWidgetText.workingEmptyHint, style = style(12, color = WidgetInk.secondary), maxLines = 2)
            }
        } else {
            WorkingGrid(face.shown, face.groupWords, GlanceModifier.defaultWeight())
        }
    }
}

/** 2×3 사람 칸(열 먼저 — 왼쪽 열이 우리 팀 · 〔판 10〕 고른 그룹). */
@Composable
private fun WorkingGrid(people: List<WorkingPersonFace>, groupWords: Boolean, modifier: GlanceModifier) {
    val columns = WorkingGridLayout.columns(people)
    Row(modifier) {
        columns.forEachIndexed { index, column ->
            if (index > 0) Spacer(GlanceModifier.width(12.dp))
            Column(GlanceModifier.defaultWeight()) {
                column.forEach { person ->
                    Row(GlanceModifier.fillMaxWidth().height(40.dp).semantics { contentDescription = WorkingGridLayout.spoken(person, groupWords) }, verticalAlignment = Alignment.CenterVertically) {
                        Text(person.name, style = style(14, FontWeight.Medium), maxLines = 1, modifier = GlanceModifier.defaultWeight())
                        if (person.detail != null) Text(person.detail, style = style(12, color = WidgetInk.secondary), maxLines = 1)
                    }
                }
            }
        }
    }
}

/** 사람 칸 배치(순수 — iOS AingWidgetLayout.workingMedium* · AingWidgetWorking.columns). */
object WorkingGridLayout {
    const val COLUMNS = 2
    const val ROWS = 3

    /** 열 먼저 채운다(위→아래, 왼쪽 열부터) — 칸 수(6)를 넘는 사람은 버린다(머리 숫자가 전체를 말한다). */
    fun columns(people: List<WorkingPersonFace>): List<List<WorkingPersonFace>> =
        people.take(COLUMNS * ROWS).chunked(ROWS)

    /** 칸 하나의 소리(이름 · 우리 팀 · 경과/센터). 〔판 10 · WP-15〕 group 스냅숏은 '우리 팀' 대신 '이 그룹'(톡백도 화면 글자와 같은 낱말). */
    fun spoken(person: WorkingPersonFace, groupWords: Boolean = false): String =
        listOfNotNull(person.name, if (person.isTeammate) AingWidgetText.firstGroupLabel(groupWords) else null, person.detail).joinToString(" · ")
}

// ---------------------------------------------------------------- 내 오늘

@Composable
private fun MyTodayContent(face: MyTodayFace) {
    when (face) {
        MyTodayFace.SignedOut -> SignedOutContent(null)
        is MyTodayFace.Message -> Column(GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically) {
            Text(face.text, style = style(14, FontWeight.Bold), maxLines = 3)
        }
        is MyTodayFace.Me -> Column(GlanceModifier.fillMaxSize()) {
            if (face.isExpired) {
                // 〔판 16 · 12-18 5번〕 근무가 끝났을 수 있는 때를 지났다 — 상태 두 줄 대신 한 마디(아래 값은 멈춘 채로 · 아이폰과 같은 자리).
                Text(AingWidgetText.reopenToRefresh, style = style(12, FontWeight.Medium, WidgetInk.secondary), maxLines = 2)
            } else {
                Column {
                    Text(face.stateTitle, style = style(13, FontWeight.Bold, WidgetInk.tone(face.tone)), maxLines = 1)
                    Text(face.stateSubtitle, style = style(11, color = WidgetInk.secondary), maxLines = 1)
                }
            }
            Spacer(GlanceModifier.height(12.dp))
            val start = face.timerStartEpochMillis
            if (start != null) {
                // 〔판 16 · 5번〕 세는 중이면 위젯이 스스로 흐르는 시계(앱이 닫혀 있어도) — 멈춤 때에 다시 그려 멈춘 값으로 바뀐다.
                TodayTimer(start)
            } else {
                Text(face.todayText, style = style(24, FontWeight.Bold), maxLines = 1)
            }
            Spacer(GlanceModifier.defaultWeight())
            if (!face.hasGoal) {
                // 〔판 10 · WP-15〕 group 개인(목표 없음 — PR-04): 이번 주 시간만. % · 막대를 그리지 않는다(지어낸 목표 고리 없음).
                Text(face.weekCaption, style = style(11, color = WidgetInk.secondary), maxLines = 1)
            } else {
                Row(GlanceModifier.fillMaxWidth()) {
                    Text(face.weekCaption, style = style(11, color = WidgetInk.secondary), maxLines = 1, modifier = GlanceModifier.defaultWeight())
                    Text("${face.percent}%", style = style(11, FontWeight.Bold), maxLines = 1)
                }
                Spacer(GlanceModifier.height(5.dp))
                LinearProgressIndicator(
                    progress = face.progress.coerceIn(0f, 1f),
                    modifier = GlanceModifier.fillMaxWidth().height(5.dp),
                    color = if (face.isGoalComplete) WidgetInk.workingDot else WidgetInk.accentFill,
                    backgroundColor = WidgetInk.fill,
                )
            }
        }
    }
}

/**
 * 〔판 16 · 12-18 5번〕 스스로 흐르는 큰 시계(Chronometer — Glance 에 없는 칸이라 RemoteViews 로 넣는다). 시작점은 렌더 순간 기준
 * '오늘 누적이 시작된 시각'이라 시계가 오늘 누적을 센다(아이폰 Text(timerInterval:) 과 같은 값 · 한 시간 안쪽은 "10:00"). 색은 낮·밤 짝.
 */
@Composable
private fun TodayTimer(startEpochMillis: Long) {
    val context = LocalContext.current
    val views = android.widget.RemoteViews(context.packageName, R.layout.aing_widget_today_timer).apply {
        val elapsed = (AingWidgetRuntime.nowMillis() - startEpochMillis).coerceAtLeast(0)
        setChronometer(R.id.aing_widget_today_timer, android.os.SystemClock.elapsedRealtime() - elapsed, null, true)
        val day = AingColors.Light.label.toArgb()
        val night = AingColors.Dark.label.toArgb()
        if (android.os.Build.VERSION.SDK_INT >= 31) {
            setColorInt(R.id.aing_widget_today_timer, "setTextColor", day, night)
        } else {
            val isNight = (context.resources.configuration.uiMode and android.content.res.Configuration.UI_MODE_NIGHT_MASK) ==
                android.content.res.Configuration.UI_MODE_NIGHT_YES
            setTextColor(R.id.aing_widget_today_timer, if (isNight) night else day)
        }
    }
    androidx.glance.appwidget.AndroidRemoteViews(views, GlanceModifier.wrapContentHeight())
}

// ---------------------------------------------------------------- 오늘 할 일

@Composable
private fun TodosContent(face: TodosFace) {
    when (face) {
        is TodosFace.SignedOut -> SignedOutContent(face.hint)
        is TodosFace.Rows -> {
            val large = AingWidgetSizes.isLarge(LocalSize.current)
            if (face.rows.isEmpty()) {
                Column(GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically) {
                    Text(if (large) AingWidgetText.todoEmptyLarge else AingWidgetText.todoEmpty, style = style(15, FontWeight.Bold), maxLines = 2)
                    if (!large) Text(AingWidgetText.todoEmptyHint, style = style(12, color = WidgetInk.secondary), maxLines = 1)
                }
            } else {
                Column(GlanceModifier.fillMaxSize()) {
                    Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Column(GlanceModifier.defaultWeight()) {
                            Text(AingWidgetText.todoTitle, style = style(if (large) 17 else 15, FontWeight.Bold), maxLines = 1)
                            if (large) Text(face.largeSubtitle, style = style(12, color = WidgetInk.secondary), maxLines = 1)
                        }
                        Text(if (large) AingWidgetText.todoRemaining(face.remaining) else face.mediumTrailing, style = style(12, color = WidgetInk.secondary), maxLines = 1)
                    }
                    Spacer(GlanceModifier.height(4.dp))
                    val limit = if (large) TodoRowLimits.LARGE else TodoRowLimits.MEDIUM
                    face.rows.take(limit).forEach { row -> TodoRow(row, large) }
                    if (large) {
                        Spacer(GlanceModifier.defaultWeight())
                        Row(GlanceModifier.fillMaxWidth()) {
                            Text(face.largeFooter, style = style(11, color = WidgetInk.secondary), maxLines = 1, modifier = GlanceModifier.defaultWeight())
                            Text("+ ${AingWidgetText.todoAddInApp}", style = style(11, FontWeight.Medium, WidgetInk.accent), maxLines = 1)
                        }
                    }
                }
            }
        }
    }
}

/** 줄 전체가 체크 단추(체크 → ToggleTodoAction). 끝난 줄은 3단 글자 + 취소선, 이월 배지는 회색 칩. */
@Composable
private fun TodoRow(row: TodoRowFace, large: Boolean) {
    Row(
        GlanceModifier
            .fillMaxWidth()
            .height(if (large) TodoRowLimits.LARGE_HEIGHT.dp else TodoRowLimits.MEDIUM_HEIGHT.dp)
            .clickable(actionRunCallback<ToggleTodoAction>(actionParametersOf(ToggleTodoAction.TODO_ID to row.id)))
            .semantics { contentDescription = TodoRowLimits.spoken(row) },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            GlanceModifier.size(18.dp).cornerRadius(9.dp).background(if (row.isCompleted) WidgetInk.accentFill else WidgetInk.fill),
            contentAlignment = Alignment.Center,
        ) { if (row.isCompleted) Text("✓", style = style(11, FontWeight.Bold, WidgetInk.onAccentFill)) }
        Spacer(GlanceModifier.width(10.dp))
        Text(
            row.title,
            style = style(if (large) 15 else 14, color = if (row.isCompleted) WidgetInk.tertiary else WidgetInk.primary, decoration = if (row.isCompleted) TextDecoration.LineThrough else null),
            maxLines = 1,
            modifier = GlanceModifier.defaultWeight(),
        )
        if (row.carryBadge != null) {
            Box(GlanceModifier.background(WidgetInk.fill).cornerRadius(9.dp).padding(horizontal = 6.dp, vertical = 2.dp)) {
                Text(row.carryBadge, style = style(11, FontWeight.Medium, WidgetInk.secondary), maxLines = 1)
            }
        }
    }
}

/** 줄 수·높이(iOS AingWidgetLayout.todoRows* · todoRowHeight*). */
object TodoRowLimits {
    const val MEDIUM = 3
    const val LARGE = 6
    const val MEDIUM_HEIGHT = 34
    const val LARGE_HEIGHT = 46

    /** 줄 하나의 소리: 할 일 제목 + 무엇을 하는 단추인지(완료로 표시 · 완료 취소). */
    fun spoken(row: TodoRowFace): String = "${row.title}, ${if (row.isCompleted) AingWidgetText.todoMarkUndone else AingWidgetText.todoMarkDone}"
}

// ---------------------------------------------------------------- AI 리밋

@Composable
private fun AILimitsContent(face: AILimitsFace) {
    when (face) {
        is AILimitsFace.SignedOut -> SignedOutContent(face.hint)
        is AILimitsFace.Message -> Column(GlanceModifier.fillMaxSize()) {
            Text(AingWidgetText.limitsTitle, style = style(13, FontWeight.Bold), maxLines = 1)
            Spacer(GlanceModifier.defaultWeight())
            Text(face.text, style = style(13, color = WidgetInk.secondary), maxLines = 3)
            Spacer(GlanceModifier.defaultWeight())
        }
        is AILimitsFace.Limits -> Column(GlanceModifier.fillMaxSize()) {
            // 머리 줄(Swift AingWidgetLimitsHeaderLine): [AI 리밋] [· 이름 (꼬리)] ……… [관측 나이]. 나이는 줄지 않는다(낡음을 알리는 글자).
            Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(AingWidgetText.limitsTitle, style = style(13, FontWeight.Bold), maxLines = 1)
                val device = LimitsHeaderLine.deviceText(face.deviceName, face.deviceTail)
                if (device != null) {
                    Spacer(GlanceModifier.width(4.dp))
                    Text(
                        device,
                        style = style(11, color = WidgetInk.secondary),
                        maxLines = 1,
                        modifier = GlanceModifier.defaultWeight().semantics { contentDescription = face.deviceSpoken ?: device },
                    )
                } else {
                    Spacer(GlanceModifier.defaultWeight())
                }
                if (face.ago != null) {
                    Spacer(GlanceModifier.width(6.dp))
                    Text(face.ago, style = style(11, color = WidgetInk.secondary), maxLines = 1)
                }
            }
            Spacer(GlanceModifier.height(6.dp))
            // 열 머리(한 번만 — 칸의 자리가 창을 말한다). 값 칸과 같은 폭으로 오른쪽 끝을 맞춘다.
            Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Spacer(GlanceModifier.defaultWeight())
                Box(GlanceModifier.width(62.dp), contentAlignment = Alignment.CenterEnd) {
                    Text(AingWidgetText.limitsFiveHour, style = style(11, FontWeight.Medium, WidgetInk.accent), maxLines = 1)
                }
                Spacer(GlanceModifier.width(10.dp))
                Box(GlanceModifier.width(62.dp), contentAlignment = Alignment.CenterEnd) {
                    Text(AingWidgetText.limitsWeekly, style = style(11, FontWeight.Medium, WidgetInk.aiToken), maxLines = 1)
                }
            }
            face.rows.take(AingWidgetLayout.LIMIT_ROWS_MEDIUM).forEach { row ->
                Row(GlanceModifier.fillMaxWidth().height(28.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(row.providerName, style = style(13, FontWeight.Medium), maxLines = 1, modifier = GlanceModifier.defaultWeight())
                    LimitValue(row.fiveHourText, row.fiveHourPercent, row.fiveHourAbsent)
                    Spacer(GlanceModifier.width(10.dp))
                    LimitValue(row.weeklyText, row.weeklyPercent, row.weeklyAbsent)
                }
            }
            Spacer(GlanceModifier.defaultWeight())
            // 토큰 줄(계정 전체 합 — 리밋과 다른 축). 모르면 줄을 만들지 않는다(0 은 "안 썼다"는 거짓이다).
            if (face.tokenToday != null) {
                Text(
                    listOfNotNull("${AingWidgetText.limitsTokenToday} ${face.tokenToday}", face.tokenRecent?.let { "${AingWidgetText.limitsTokenRecent} $it" }).joinToString(" · "),
                    style = style(11, color = WidgetInk.secondary),
                    maxLines = 1,
                )
            }
        }
    }
}

/**
 * 리밋 머리의 맥 이름 한 줄. RemoteViews 에는 "이름은 줄이고 꼬리는 지킨다"(Swift layoutPriority · fixedSize)를 말할 수단이 없어 **글자 단계에서**
 * 지킨다: 이름이 [MAX_NAME] 글자(코드 포인트)를 넘으면 그 안에서 말줄임하고 꼬리를 그 뒤에 붙인다 — 두 쌍둥이를 가르는 꼬리가 말줄임에 먹히지 않는다.
 */
object LimitsHeaderLine {
    const val MAX_NAME = 16

    fun deviceText(name: String?, tail: String?): String? {
        val visible = name ?: return null
        val points = visible.codePoints().toArray()
        val clipped = if (points.size <= MAX_NAME) visible else String(points, 0, MAX_NAME - 1) + "…"
        return if (tail != null) "$clipped $tail" else clipped
    }
}

/**
 * 값 칸(글자 — 사용량 단계는 글자 색이 말한다: 70 이상 주의 · 90 이상 위험, 모르는 값은 평온).
 * 그 창이 **없는** 칸만 글자 앞에 사선 해치 트랙을 둔다([absent] — `display == null`. 0% · 판정 불가는 값이 있거나 창이 있는 칸이라 안 받는다).
 * 이 위젯의 값 칸에는 바가 없어(글자만) 해치가 바를 대신해 색이 아닌 단서가 된다.
 */
@Composable
private fun LimitValue(text: String, percent: Double?, absent: Boolean) {
    // 경계·반올림은 폰 카드와 한 벌(ui AILimitUsageStage · 코어 wholePercent) — 글자가 `90%` 라고 적으면 색도 거기서 갈린다.
    val color = when {
        absent -> WidgetInk.limitAbsentText
        percent == null -> WidgetInk.tertiary
        else -> when (AILimitUsageStage.stage(AILimitFreshnessRule.wholePercent(percent))) {
            AILimitUsageStage.calm -> WidgetInk.primary
            AILimitUsageStage.warn -> WidgetInk.pending
            AILimitUsageStage.danger -> WidgetInk.danger
        }
    }
    Box(GlanceModifier.width(62.dp), contentAlignment = Alignment.CenterEnd) {
        if (absent) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                LimitAbsentHatch()
                Spacer(GlanceModifier.width(4.dp))
                Text(text, style = style(12, FontWeight.Bold, color), maxLines = 1)
            }
        } else {
            Text(text, style = style(12, FontWeight.Bold, color), maxLines = 1)
        }
    }
}

/**
 * 없는 칸의 트랙 + 45° 사선(폰 카드 `MeAILimitBar` 와 같은 세 수 — 4 · 1 · 0.45). 위젯은 RemoteViews 라 Canvas 가 없어 벡터 자원이다. 사선의 불투명도는 자원 안에 있고
 * 틴트는 불투명한 `없음` 글자 색이다(ImageView 색 필터는 SRC_ATOP — 자원의 알파가 그대로 남는다). 수는 시험(AingWidgetRenderTest)이 자원 글자에서 되묻는다.
 */
@Composable
private fun LimitAbsentHatch() {
    Box(GlanceModifier.size(AingWidgetLayout.LIMIT_HATCH_WIDTH.dp, AingWidgetLayout.LIMIT_HATCH_HEIGHT.dp).cornerRadius((AingWidgetLayout.LIMIT_HATCH_HEIGHT / 2).dp).background(WidgetInk.limitAbsentTrack)) {
        Image(
            provider = ImageProvider(R.drawable.widget_ailimit_absent_hatch),
            contentDescription = null,
            modifier = GlanceModifier.fillMaxSize(),
            colorFilter = ColorFilter.tint(WidgetInk.limitAbsentText),
        )
    }
}
