// 계약: .claude/group-photo-1206/CONTRACT.md §4 · §8-2-1(확대 기준점 = 창 가운데) · HANDOFF-android 4-5
// 〔판 13 · 그룹 사진〕 자르기 셈(순수 — 시험이 잰다). 아이폰 B3-3 · 맥 5-4 와 같은 규칙.
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.wire.messages.GroupPhotoPath
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * 정사각 창(한 변 v px) 안에서 원본 그림(w×h px)을 옮기고 키우는 셈.
 * - 처음 = 꽉 채우기(짧은 변이 창에 맞음) · 가장 작게 = 전체 보이기(긴 변이 창에 맞음) · 가장 크게 = 꽉 채우기의 5배.
 * - 그림이 창보다 크면 창 안에 빈 곳이 생기지 않게 막고, 창보다 작은 축은 늘 가운데(흰 여백은 이때만).
 * - 두 손가락은 **창 가운데**를 기준으로 키운다(손가락 자리를 보지 않는다 — 세 기기 같음).
 */
object GroupPhotoCrop {
    const val MAX_ZOOM_OVER_FILL: Float = 5f

    /** 두 번 누르기가 '지금 꽉 채우기'로 보는 폭(±1%). */
    private const val FILL_TOLERANCE: Float = 0.01f

    /** 그림 왼쪽 위 = 창 왼쪽 위 + (x, y) · 화면에 그린 크기 = 원본 픽셀 × scale. 단위는 창과 같은 px. */
    data class Frame(val scale: Float, val x: Float, val y: Float)

    /** 꽉 채우기(짧은 변 = 창). */
    fun fill(w: Int, h: Int, v: Float): Float = v / min(w, h)

    /** 전체 보이기(긴 변 = 창 — 가장 작게). */
    fun fit(w: Int, h: Int, v: Float): Float = v / max(w, h)

    fun maxScale(w: Int, h: Int, v: Float): Float = fill(w, h, v) * MAX_ZOOM_OVER_FILL

    fun initial(w: Int, h: Int, v: Float): Frame = centered(fill(w, h, v), w, h, v)

    fun clamp(f: Frame, w: Int, h: Int, v: Float): Frame {
        val s = f.scale.coerceIn(fit(w, h, v), maxScale(w, h, v))
        return Frame(s, axis(f.x, w * s, v), axis(f.y, h * s, v))
    }

    /** 한 축: 그림이 창보다 작거나 같으면 가운데 · 크면 창 안에 빈 곳이 생기지 않게 [v-d, 0]. */
    private fun axis(o: Float, d: Float, v: Float): Float = if (d <= v) (v - d) / 2f else o.coerceIn(v - d, 0f)

    private fun centered(s: Float, w: Int, h: Int, v: Float): Frame = Frame(s, (v - w * s) / 2f, (v - h * s) / 2f)

    /** 두 손가락(계약 §8-2-1): 창 가운데 (v/2, v/2)가 그림의 같은 곳을 짚도록 키운 뒤 끈 만큼 옮기고 clamp. */
    fun gesture(f: Frame, w: Int, h: Int, v: Float, panX: Float, panY: Float, zoom: Float): Frame {
        val s2 = (f.scale * zoom).coerceIn(fit(w, h, v), maxScale(w, h, v))
        val k = s2 / f.scale
        val c = v / 2f
        return clamp(Frame(s2, c - (c - f.x) * k + panX, c - (c - f.y) * k + panY), w, h, v)
    }

    /** 지금이 꽉 채우기(±1%)인가. */
    fun isAtFill(f: Frame, w: Int, h: Int, v: Float): Boolean {
        val fill = fill(w, h, v)
        return abs(f.scale - fill) <= fill * FILL_TOLERANCE
    }

    /** 두 번 누르기: 지금이 꽉 채우기면 전체 보이기, 아니면 꽉 채우기 — 둘 다 가운데. 정사각 그림은 둘이 같아 그대로다. */
    fun doubleTap(f: Frame, w: Int, h: Int, v: Float): Frame =
        if (isAtFill(f, w, h, v)) centered(fit(w, h, v), w, h, v) else centered(fill(w, h, v), w, h, v)

    /** TalkBack '꽉 채우기' · '전체 보이기'(두 번 누르기와 같은 일을 방향을 정해서). */
    fun toFill(w: Int, h: Int, v: Float): Frame = centered(fill(w, h, v), w, h, v)
    fun toFit(w: Int, h: Int, v: Float): Frame = centered(fit(w, h, v), w, h, v)

    /** 창 한 변이 v → newV 로 바뀜(화면 돌림): 같은 곳을 보도록 비율째 옮긴 뒤 clamp — 자른 자리가 그대로. */
    fun resized(f: Frame, w: Int, h: Int, v: Float, newV: Float): Frame {
        if (v <= 0f || newV <= 0f) return initial(w, h, max(newV, 1f))
        val r = newV / v
        return clamp(Frame(f.scale * r, f.x * r, f.y * r), w, h, newV)
    }

    /** 결과 한 변 [out](384)에 그릴 때의 행렬 값: (scale, tx, ty) = (f.scale·k, f.x·k, f.y·k), k = out / v. */
    fun outputTransform(f: Frame, v: Float, out: Int = GroupPhotoPath.side): Triple<Float, Float, Float> {
        val k = out / v
        return Triple(f.scale * k, f.x * k, f.y * k)
    }
}
