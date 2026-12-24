// 원본: 없음(안드로이드 판 20 · 전체 점검 12-23 — 신고 창에 쓰던 글)
package com.yehsung.aingcheck.ui.components

import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.snapshotFlow
import com.yehsung.aingcheck.core.session.outlivingTheScreen
import com.yehsung.aingcheck.ui.components.kit.LocalPhoneDesign

/**
 * 신고 창에 고른 이유 · 쓰던 글을 신고 대상마다 쥔다(메모리만 · 폰만). 1:1 판이 열리거나 다른 탭으로 가면 창이 통째로 걷혀 쓴 글이 사라졌다 — 같은 대상을
 * 다시 신고하면 그대로 이어 쓴다. 보낸 글은 지운다. 로그인이 끝나면(직접 · 저절로) 모두 지운다(다음 계정에 보이지 않게 — AppScreens 의 로그아웃 사슬).
 */
object ReportDrafts {
    private val drafts = HashMap<String, Pair<String?, String>>()

    fun reason(key: String): String? = drafts[key]?.first
    fun text(key: String): String = drafts[key]?.second ?: ""

    fun put(key: String, reason: String?, text: String) {
        if (reason == null && text.isEmpty()) drafts.remove(key) else drafts[key] = reason to text
    }

    fun clear(key: String) {
        drafts.remove(key)
    }

    fun clearAll() = drafts.clear()

    /** 신고 한 건을 보낸다 — 창이 걷혀도 끝까지 가고, 받아들여졌을 때만 쥔 글을 지운다. */
    suspend fun sending(key: String, send: suspend () -> Boolean): Boolean = outlivingTheScreen { send().also { if (it) clear(key) } }
}

/** 신고 창의 두 칸(고른 이유 · 직접 적기). */
class ReportDraftFields(val reason: MutableState<String?>, val detail: TextFieldState)

@Composable
fun rememberReportDraft(key: String): ReportDraftFields {
    val keeps = LocalPhoneDesign.current
    val reason = rememberSaveable(key) { mutableStateOf(if (keeps) ReportDrafts.reason(key) else null) }
    val detail = rememberTextFieldState(if (keeps) ReportDrafts.text(key) else "")
    if (keeps) LaunchedEffect(key) { snapshotFlow { reason.value to detail.text.toString() }.collect { (r, t) -> ReportDrafts.put(key, r, t) } }
    return ReportDraftFields(reason, detail)
}
