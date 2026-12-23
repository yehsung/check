// 원본: Sources/check/SantaBossWindow.swift @ bdf194765(맥 게임 창 — 웹뷰 하나에 번들 `santa-boss.html`) · 아이폰 판 화면 약속 PHONES-HANDOFF.md §5
//
// 산타 보스전 판 화면(12-21 · 대표 #d_DsRR0MIxBrlY). 미션 화면 '크리스마스 이벤트' 산타 줄의 [도전] → 이 목적지(Dest.SantaBoss).
//  - 웹뷰 하나에 assets 의 `santa-boss.html`(세 기기 같은 파일 · 그림 내장 · 외부 요청 0 — BRIDGE.md). 웹 → 앱은 `SantaAndroid.post(글)`,
//    앱 → 웹은 `SantaBoss.onHost(<JSON>)`(rules `SantaBossBridge`). 서버 호출 · 표(token)는 [SantaBossController] 가 쥔다(웹은 모른다).
//  - **판 화면만 가로**: 들어오면 `GamesStore.isSantaBossScreenVisible` 참 → 방향 답 하나(`rummyInterfaceOrientation`)가 가로 →
//    MainActivity 의 RummyOrientationDriver 가 옮긴다. 나가면 그 순간 세로(아잉 큐브 · 마작과 같은 길).
//  - 바탕 #0e1030 을 상태 바 · 내비 막대 뒤까지(ShellSystemBarRules.edgeToEdge) · 탭 막대 숨김 · 웹뷰는 안전 영역 안 · 가장자리 쓸기는 판 조작에 준다.
//  - 뒤로 = 닫기(판을 버린다 — 서버 표는 30분 뒤 저절로 죽는다). 앱이 뒤로 가면 `{"t":"pause"}`(눌린 키를 놓는다).
//  - 〔12-22 입력 연결 검토〕 잡기는 스토어 수명으로 보낸다(닫아도 끝까지 · C1) · 닫기는 한 번만(뒤로 + ✕ 겹쳐도 미션 화면까지 빼지 않게 · AND-F10) ·
//    웹 프로세스가 죽으면 받아서 판 화면을 닫는다(받지 않으면 앱 전체가 꺼진다 · C2/AND-F8).
//  - 웹뷰: 자바스크립트만 켜고 파일 · 콘텐츠 접근 · 확대 · 다른 주소로 가기는 끈다. 원격 디버깅은 켜지 않는다(출시 판).
package com.yehsung.aingcheck.android.screens.games.santa

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.view.View
import android.view.ViewGroup
import android.webkit.JavascriptInterface
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.yehsung.aingcheck.android.screens.shop.LightSystemBarIcons
import com.yehsung.aingcheck.core.rules.santa.SantaBoss
import com.yehsung.aingcheck.ui.games.santa.SantaBossPalette
import com.yehsung.aingcheck.core.rules.santa.SantaBossBridge
import com.yehsung.aingcheck.core.rules.santa.SantaBossWire
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.SantaBossClearResult
import com.yehsung.aingcheck.core.stores.me.SantaBossStartResult
import com.yehsung.aingcheck.core.stores.me.refreshSantaBossState
import com.yehsung.aingcheck.core.stores.me.santaBossClearDetached
import com.yehsung.aingcheck.core.stores.me.santaBossStart
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

object SantaBossTags {
    const val SCREEN = "santa.screen"
    const val WEB = "santa.web"
}

/**
 * 다리 한 벌(웹 ↔ 앱 · 서버) — 화면과 떨어진 순수 꼴이라 시험이 가짜 [send] · 가짜 서버로 흐름을 잰다(SantaBossControllerTest).
 * 표(token)는 여기 하나가 쥔다 — 새 시작이 오면 바뀐다(마지막 시작의 표만 유효 · 서버도 같다).
 */
class SantaBossController(
    private val scope: CoroutineScope,
    private val state: () -> com.yehsung.aingcheck.core.rules.santa.SantaBossState?,
    private val start: suspend () -> SantaBossStartResult,
    /** 잡기 — 부르는 쪽이 **화면보다 긴 수명**으로 보낸다(앱 = 스토어 수명 [santaBossClearDetached]). 답이 오면 [onResult] (화면이 남아 있으면 웹에 옮긴다). */
    private val clear: (token: String, stats: Map<String, Int>, onResult: (SantaBossClearResult) -> Unit) -> Unit,
    private val send: (String) -> Unit,
    private val close: () -> Unit,
) {
    /** 마지막 시작의 표. 화면이 쥐고 웹에는 넘기지 않는다. */
    var token: String? = null
        private set

    private var closing = false

    /** 판 화면 닫기 — 한 번만(웹 close · 뒤로 · 웹 프로세스 죽음이 겹쳐도 목적지를 두 번 빼지 않는다). */
    fun closeScreen() {
        if (closing) return
        closing = true
        close()
    }

    fun receive(text: String) {
        when (val message = SantaBossBridge.parse(text) ?: return) {
            SantaBossBridge.Inbound.Ready -> {
                val s = state()
                send(SantaBossBridge.boot(platform = "android", touch = true, owned = s?.owned ?: false, tries = s?.tries ?: 0, until = SantaBossWire.untilLabel(s?.endsAt)))
            }
            is SantaBossBridge.Inbound.Start -> scope.launch {
                val result = start()
                if (result.ok) token = result.token
                send(SantaBossBridge.started(req = message.req, ok = result.ok, status = result.status, tries = result.tries, owned = result.owned))
            }
            is SantaBossBridge.Inbound.Clear -> {
                val held = token
                if (held == null) {
                    send(SantaBossBridge.cleared(status = "bad_token", owned = false))
                } else {
                    clear(held, message.stats) { result -> send(SantaBossBridge.cleared(status = result.status, owned = result.owned)) }
                }
            }
            SantaBossBridge.Inbound.Close -> closeScreen()
        }
    }

    /** 앱이 뒤로 간다 — 웹이 눌린 키를 놓는다. */
    fun pause() = send(SantaBossBridge.pause)
}

/**
 * 판 화면의 다리 조립 — [SantaBossRoute] 가 이것만 부른다(SantaBossScreenWiringTest 가 진짜 스토어 · 가짜 서버로 잰다).
 * 시작은 화면 범위([screenScope] — 닫히면 끊겨도 된다), **잡기는 스토어 수명**([santaBossClearDetached] · 12-22 입력 연결 검토 C1):
 * 화면 범위로 되돌리면 첫 요청이 끊긴 뒤 화면을 닫는 순간 재시도가 사라져, 잡은 산타가 서버에 안 남는다.
 */
internal fun santaBossScreenController(me: MeStore, screenScope: CoroutineScope, send: (String) -> Unit, close: () -> Unit): SantaBossController =
    SantaBossController(
        scope = screenScope,
        state = { me.santaBossState },
        start = { me.santaBossStart() },
        clear = { token, stats, onResult -> me.santaBossClearDetached(token, stats, onResult) },
        send = send,
        close = close,
    )

/** 웹 → 앱 통로(`SantaAndroid.post(글)`). 웹뷰의 자바 다리 줄기에서 불리므로 메인으로 옮긴다. 글 길이는 웹 약속(통계 2KB 아래)보다 넉넉히 자른다. */
internal class SantaBossJsInterface(private val onMessage: (String) -> Unit) {
    private val main = Handler(Looper.getMainLooper())

    @JavascriptInterface
    fun post(json: String?) {
        val text = json?.takeIf { it.length <= MAX_MESSAGE_CHARS } ?: return
        main.post { onMessage(text) }
    }

    companion object {
        const val MAX_MESSAGE_CHARS = 8_192
    }
}

/** Dest.SantaBoss — [me] 가 서버 호출을, [games] 가 방향 답을 쥔다. [onClose] = 목적지에서 나가기. */
@Composable
fun SantaBossRoute(me: MeStore, games: GamesStore, onClose: () -> Unit) {
    val close by rememberUpdatedState(onClose)
    val scope = rememberCoroutineScope()
    var webView by remember { mutableStateOf<WebView?>(null) }
    val controller = remember(me) {
        santaBossScreenController(
            me = me,
            screenScope = scope,
            send = { message -> webView?.evaluateJavascript(SantaBossBridge.script(message), null) },
            close = { close() },
        )
    }

    // 판 화면만 가로 — 들어오면 참, 나가면 그 순간 거짓(방향 답이 세로로 돌아간다). 나가면 줄의 '잡았어요'를 상태 다시 읽기가 맞춘다.
    DisposableEffect(games, me) {
        games.isSantaBossScreenVisible = true
        onDispose {
            games.isSantaBossScreenVisible = false
            me.refreshSantaBossState()
        }
    }
    // 앱이 뒤로 가면 눌린 키를 놓는다(판은 웹이 잠깐 멈춤으로 그린다).
    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner, controller) {
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_PAUSE) controller.pause() }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }
    BackHandler { controller.closeScreen() }
    LightSystemBarIcons(LocalView.current)

    val context = LocalContext.current
    LaunchedEffect(webView) {
        val view = webView ?: return@LaunchedEffect
        val html = withContext(Dispatchers.IO) { readGameHtml(context) } ?: return@LaunchedEffect
        view.loadDataWithBaseURL(null, html, "text/html", "utf-8", null)
    }

    Box(
        Modifier
            .testTag(SantaBossTags.SCREEN)
            .fillMaxSize()
            .background(SantaBossPalette.backdrop)
            .systemGestureExclusion(),
    ) {
        AndroidView(
            factory = { ctx ->
                makeWebView(ctx, controller, onGone = {
                    webView = null
                    controller.closeScreen()
                }).also { webView = it }
            },
            onRelease = { view ->
                // 닫은 뒤 늦게 온 잡기 답은 웹에 옮기지 않는다(부서진 웹뷰를 부르지 않게).
                webView = null
                runCatching { view.removeJavascriptInterface(SantaBoss.androidInterfaceName) }
                view.destroy()
            },
            modifier = Modifier.testTag(SantaBossTags.WEB).fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing),
        )
    }
}

/** 번들 게임 파일(assets). 못 읽으면 null — 빈 남색 화면에 뒤로가 남는다. */
internal fun readGameHtml(context: Context): String? =
    runCatching { context.assets.open(SantaBoss.assetName).bufferedReader(Charsets.UTF_8).use { it.readText() } }.getOrNull()

@SuppressLint("SetJavaScriptEnabled")
private fun makeWebView(context: Context, controller: SantaBossController, onGone: () -> Unit): WebView = WebView(context).apply {
    // 꼭 MATCH_PARENT — AndroidView 는 붙인 뷰에 WRAP_CONTENT 를 준다. 그러면 웹뷰가 문서에 '높이 0'을 알려 html·body{height:100%} 가 0 이 되고,
    // 게임 캔버스(body 안 · overflow:hidden)가 통째로 잘려 빈 남색 화면만 남는다(에뮬레이터 실측 12-21 — 캔버스 top −180 · 떠 있는 ✕ 만 보임).
    layoutParams = ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
    setBackgroundColor(SantaBoss.backgroundArgb.toInt())
    isVerticalScrollBarEnabled = false
    isHorizontalScrollBarEnabled = false
    overScrollMode = View.OVER_SCROLL_NEVER
    isHapticFeedbackEnabled = false
    settings.apply {
        javaScriptEnabled = true
        allowFileAccess = false
        allowContentAccess = false
        setSupportZoom(false)
        builtInZoomControls = false
        displayZoomControls = false
        setSupportMultipleWindows(false)
        javaScriptCanOpenWindowsAutomatically = false
        mediaPlaybackRequiresUserGesture = true
        setGeolocationEnabled(false)
    }
    webViewClient = SantaBossWebClient(onGone)
    addJavascriptInterface(SantaBossJsInterface(controller::receive), SantaBoss.androidInterfaceName)
}

/**
 * 게임 파일은 한 장이다 — 다른 주소로 가지 않는다(링크 · 리디렉션 모두 막음).
 * 웹 프로세스가 죽으면(메모리 부족 · 오래 뒤 돌아옴) 참을 돌려 앱이 꺼지지 않게 하고 판 화면을 닫는다 — 다시 [도전] 하면 새 웹뷰로 연다(C2/AND-F8).
 */
internal class SantaBossWebClient(private val onGone: () -> Unit) : WebViewClient() {
    override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean = true

    override fun onRenderProcessGone(view: WebView?, detail: RenderProcessGoneDetail?): Boolean {
        onGone()
        return true
    }
}
