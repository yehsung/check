// 〔판 16 다음 · 미룬 A06 둘째 판〕 길게 누르기 덮개의 [번역] — 기기 번역 창을 띄운다(아이폰은 시스템 번역 창). 기기에 번역할 곳이 없으면 null → 줄 없음.
//  ① 시스템 번역 동작(ACTION_TRANSLATE · API 29+)을 받는 앱이 있으면 그것.
//  ② 없으면 글 처리(PROCESS_TEXT) 가운데 구글 번역 — 예전 글 도구 막대의 [번역]이 이 길이었다.
// 둘 다 매니페스트 <queries> 에 적혀 있어야 보인다(안드로이드 11+ 패키지 보기 제한).
package com.yehsung.aingcheck.android.screens.messages

import android.content.Context
import android.content.Intent
import android.os.Build

internal object ChatTranslateIntent {
    private const val GOOGLE_TRANSLATE = "com.google.android.apps.translate"

    fun find(context: Context): ((String) -> Unit)? {
        val pm = context.packageManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val probe = Intent(Intent.ACTION_TRANSLATE).putExtra(Intent.EXTRA_TEXT, "a")
            if (runCatching { pm.queryIntentActivities(probe, 0) }.getOrNull().orEmpty().isNotEmpty()) {
                return { text -> launch(context, Intent(Intent.ACTION_TRANSLATE).putExtra(Intent.EXTRA_TEXT, text)) }
            }
        }
        val process = Intent(Intent.ACTION_PROCESS_TEXT).setType("text/plain")
        val hit = runCatching { pm.queryIntentActivities(process, 0) }.getOrNull().orEmpty()
            .firstOrNull { it.activityInfo?.packageName == GOOGLE_TRANSLATE } ?: return null
        val pkg = hit.activityInfo.packageName
        val cls = hit.activityInfo.name
        return { text ->
            launch(
                context,
                Intent(Intent.ACTION_PROCESS_TEXT).setType("text/plain").setClassName(pkg, cls)
                    .putExtra(Intent.EXTRA_PROCESS_TEXT, text)
                    .putExtra(Intent.EXTRA_PROCESS_TEXT_READONLY, true),
            )
        }
    }

    private fun launch(context: Context, intent: Intent) {
        if (context !is android.app.Activity) intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        runCatching { context.startActivity(intent) }
    }
}
