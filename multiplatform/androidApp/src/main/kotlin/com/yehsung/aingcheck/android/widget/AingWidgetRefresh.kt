// 〔판 16 · 12-18 기능 조사 5번 · 대표 #d_MLDlyb896lxD〕 홈 화면 위젯이 멈춘 시계나 이미 끝난 근무를 계속 보이지 않게.
// 위젯은 앱이 스냅숏을 쓸 때만 다시 그려졌다(updatePeriodMillis=0) — 앱을 닫으면 숫자가 그 순간에 멈춘 고장 난 시계처럼 보였다.
// 이제 (1) '내 오늘' 큰 시계는 Chronometer 로 스스로 흐르고, (2) 아래 [AingWidgetRefreshPlan] 이 고른 때에 위젯을 다시 그린다:
//   근무가 끝났을 수 있는 때(stopAt — 그때 '앱을 열면 새로 받아요') · 명단이 낡는 때(스냅숏 + 2시간 30분) · 한국 자정 · 움직이는 값이 있으면 1분 뒤.
// 알람은 기기를 깨우지 않는다(RTC) — 화면이 꺼져 있는 동안은 미뤘다가 켜질 때 한 번 그린다(아이폰의 1분 칸 타임라인과 같은 몫, 배터리 부담 없이).
package com.yehsung.aingcheck.android.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.TeamWeeklyGoal

/** 다음에 다시 그릴 때(순수 — 시험이 잰다). */
object AingWidgetRefreshPlan {
    /** 움직이는 값(내 오늘 이번 주 줄 · 명단의 경과 'H:MM' · 'N분 전')을 맞추는 간격. */
    const val TICK_SECONDS: Double = 60.0

    fun next(kind: AingWidgetKind, snapshot: AingWidgetInput, at: SwiftDate): SwiftDate? = when (kind) {
        AingWidgetKind.WorkingNow -> {
            val stale = AingWidgetWorking.staleAt(snapshot.generatedAt)
            when {
                at >= stale -> null
                snapshot.working.isEmpty() -> stale
                else -> minOf(stale, at.addingTimeInterval(TICK_SECONDS))
            }
        }
        AingWidgetKind.MyToday -> when (val state = AingWidgetMyTodayState.of(snapshot, at)) {
            is AingWidgetMyTodayState.Me -> {
                val me = state.me
                val midnight = TeamWeeklyGoal.koreanDayStart(at).addingTimeInterval(86_400.0)
                when {
                    me.isTicking -> minOf(me.stopAt, midnight, at.addingTimeInterval(TICK_SECONDS))
                    me.isWorking && !me.isExpired -> minOf(me.stopAt, midnight)
                    // 멈춘 값 — 자정에 오늘이 0 으로 넘어간다.
                    else -> midnight
                }
            }
            else -> null
        }
        else -> null
    }
}

/** 다시 그리기 알람(위젯 종류마다 하나 — 다시 걸면 앞 알람을 갈아 끼운다). */
object AingWidgetRefreshAlarm {
    private fun receiver(kind: AingWidgetKind): Class<*>? = when (kind) {
        AingWidgetKind.WorkingNow -> WorkingNowWidgetReceiver::class.java
        AingWidgetKind.MyToday -> MyTodayWidgetReceiver::class.java
        else -> null
    }

    fun schedule(context: Context, kind: AingWidgetKind, atMillis: Long?) {
        val type = receiver(kind) ?: return
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        val component = ComponentName(context, type)
        val ids = try {
            AppWidgetManager.getInstance(context)?.getAppWidgetIds(component) ?: IntArray(0)
        } catch (_: RuntimeException) {
            IntArray(0)
        }
        // 시스템이 보내는 갱신과 같은 모양 — 수신자(GlanceAppWidgetReceiver)가 그 칸들을 다시 그린다.
        val intent = Intent(AppWidgetManager.ACTION_APPWIDGET_UPDATE).setComponent(component)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
        val pending = PendingIntent.getBroadcast(
            context, kind.ordinal + REQUEST_BASE, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (atMillis == null || ids.isEmpty()) {
            alarms.cancel(pending)
            return
        }
        alarms.set(AlarmManager.RTC, atMillis, pending)
    }

    private const val REQUEST_BASE = 0x5A10
}
