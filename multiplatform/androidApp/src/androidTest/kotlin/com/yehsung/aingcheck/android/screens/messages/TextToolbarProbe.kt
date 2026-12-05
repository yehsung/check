// 〔판 13〕 시스템 글 도구 막대(글을 길게 눌러 고르면 뜨는 [복사] · [모두 선택] · … 막대)를 기기 시험에서 읽고 누른다.
// 도구 막대는 Compose 화면 밖의 따로 뜬 창이라 Compose 시험 규칙으로는 보이지 않는다 — 접근성 창 목록(UiAutomation)으로 찾는다.
// [복사] · [모두 선택] 이름은 기기 언어를 따른다(영어 기기면 Copy · Select all). 우리 앱이 붙이는 [신고] · [차단] · [이 메시지 신고하기]는 늘 한국어다.
package com.yehsung.aingcheck.android.screens.messages

import android.accessibilityservice.AccessibilityServiceInfo
import android.app.Instrumentation
import android.view.accessibility.AccessibilityNodeInfo

internal object TextToolbarProbe {
    val COPY = setOf("복사", "Copy")
    val SELECT_ALL = setOf("모두 선택", "Select all")

    private fun windows(instrumentation: Instrumentation): List<AccessibilityNodeInfo> {
        val ua = instrumentation.uiAutomation
        val info = ua.serviceInfo
        if (info.flags and AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS == 0) {
            info.flags = info.flags or AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS
            ua.serviceInfo = info
        }
        return ua.windows.mapNotNull { it.root }
    }

    private fun walk(node: AccessibilityNodeInfo?, out: MutableList<AccessibilityNodeInfo>) {
        if (node == null) return
        // 막대 창의 항목은 뜨는 움직임이 끝난 뒤에야 채워진다 — 묵은 접근성 사본이 아니라 지금 모습을 다시 읽는다.
        node.refresh()
        out += node
        for (i in 0 until node.childCount) walk(node.getChild(i), out)
    }

    private fun nodes(instrumentation: Instrumentation): List<AccessibilityNodeInfo> {
        val out = ArrayList<AccessibilityNodeInfo>()
        for (root in windows(instrumentation)) walk(root, out)
        return out
    }

    /** 창 목록 한 줄 요약(시험이 실패할 때 무엇이 떠 있었는지 남긴다). */
    fun describe(instrumentation: Instrumentation): String {
        windows(instrumentation)
        return instrumentation.uiAutomation.windows.joinToString(" | ") { "${it.type}:${it.title}:${it.root?.childCount}" }
    }

    /** 화면에 떠 있는 모든 창의 글자(도구 막대 항목 포함). */
    fun labels(instrumentation: Instrumentation): Set<String> =
        nodes(instrumentation).mapNotNull { it.text?.toString() ?: it.contentDescription?.toString() }.toSet()

    /** 도구 막대가 [label] 항목을 내놓았는가(여러 이름 가운데 하나). */
    fun has(instrumentation: Instrumentation, label: Set<String>): Boolean = labels(instrumentation).any { it in label }

    fun has(instrumentation: Instrumentation, label: String): Boolean = has(instrumentation, setOf(label))

    /** [label] 항목을 누른다(누를 수 있는 가장 가까운 조상까지 올라가 누른다). 못 찾으면 false. */
    fun click(instrumentation: Instrumentation, label: Set<String>): Boolean {
        val node = nodes(instrumentation).firstOrNull { (it.text?.toString() ?: it.contentDescription?.toString()) in label } ?: return false
        var target: AccessibilityNodeInfo? = node
        while (target != null && !target.isClickable) target = target.parent
        return (target ?: node).performAction(AccessibilityNodeInfo.ACTION_CLICK)
    }

    fun click(instrumentation: Instrumentation, label: String): Boolean = click(instrumentation, setOf(label))

    /** 막대가 뜰 때까지(또는 사라질 때까지) 기다린다 — 막대는 길게 누름이 끝난 뒤 다음 프레임들에서 뜬다. */
    fun waitFor(instrumentation: Instrumentation, label: Set<String>, shown: Boolean = true, timeoutMillis: Long = 10_000): Boolean {
        val until = android.os.SystemClock.uptimeMillis() + timeoutMillis
        while (android.os.SystemClock.uptimeMillis() < until) {
            if (has(instrumentation, label) == shown) return true
            Thread.sleep(250)
        }
        return has(instrumentation, label) == shown
    }
}
