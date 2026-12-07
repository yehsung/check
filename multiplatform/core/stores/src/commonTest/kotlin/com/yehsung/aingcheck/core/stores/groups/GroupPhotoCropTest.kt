// 〔판 13 · 그룹 사진〕 자르기 셈(HANDOFF-android 4-5 · 계약 §8-2-1).
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.stores.groups.GroupPhotoCrop.Frame
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class GroupPhotoCropTest {
    private val v = 300f

    private fun near(expected: Float, actual: Float, what: String) =
        assertTrue(abs(expected - actual) < 0.01f, "$what: 기대 $expected, 실제 $actual")

    @Test
    fun startsFilledAndCentered() {
        // 가로 1200 × 세로 600 → 짧은 변 600 이 창 300 에 맞는다(0.5). 가로 600px 를 넘쳐 가운데.
        val f = GroupPhotoCrop.initial(1200, 600, v)
        near(0.5f, f.scale, "꽉 채우기")
        near(-150f, f.x, "가로 가운데")
        near(0f, f.y, "세로는 딱 맞음")
    }

    @Test
    fun fitIsLongSideAndMaxIsFiveTimesFill() {
        near(0.25f, GroupPhotoCrop.fit(1200, 600, v), "전체 보이기 = 긴 변")
        near(2.5f, GroupPhotoCrop.maxScale(1200, 600, v), "가장 크게 = 꽉 채우기 × 5")
    }

    @Test
    fun clampKeepsWindowCoveredWhenImageIsLarger() {
        // 오른쪽으로 너무 끌면 왼쪽에 빈 곳이 생긴다 → 0 으로 막는다. 왼쪽으로 너무 끌면 v-d 로.
        val f = GroupPhotoCrop.clamp(Frame(0.5f, 40f, 0f), 1200, 600, v)
        near(0f, f.x, "왼쪽 빈 곳 없음")
        val g = GroupPhotoCrop.clamp(Frame(0.5f, -999f, 0f), 1200, 600, v)
        near(v - 600f, g.x, "오른쪽 빈 곳 없음")
    }

    @Test
    fun smallerAxisIsAlwaysCentered() {
        // 전체 보이기(0.25): 그림 300×150 — 세로가 창보다 작아 늘 가운데(끌어도 그대로).
        val f = GroupPhotoCrop.gesture(GroupPhotoCrop.toFit(1200, 600, v), 1200, 600, v, panX = 0f, panY = 80f, zoom = 1f)
        near(75f, f.y, "작은 축은 가운데")
        near(0f, f.x, "큰 축은 꽉")
    }

    @Test
    fun pinchZoomsAroundWindowCenterNotFingers() {
        // 정사각 600 → fill = 0.5, 가운데(0,0). 두 배로 키우면 창 가운데(150,150)가 그림의 같은 곳(300,300)을 짚는다.
        val start = GroupPhotoCrop.initial(600, 600, v)
        val f = GroupPhotoCrop.gesture(start, 600, 600, v, 0f, 0f, zoom = 2f)
        near(1f, f.scale, "두 배")
        val centerOnImage = (v / 2f - f.x) / f.scale
        near(300f, centerOnImage, "창 가운데가 그림 가운데 그대로")
        near(-150f, f.x, "가운데 기준 확대")
    }

    @Test
    fun zoomIsBoundedBetweenFitAndMax() {
        val start = GroupPhotoCrop.initial(1200, 600, v)
        near(2.5f, GroupPhotoCrop.gesture(start, 1200, 600, v, 0f, 0f, zoom = 100f).scale, "위 끝")
        near(0.25f, GroupPhotoCrop.gesture(start, 1200, 600, v, 0f, 0f, zoom = 0.01f).scale, "아래 끝")
    }

    @Test
    fun doubleTapTogglesFillAndFit() {
        val fill = GroupPhotoCrop.initial(1200, 600, v)
        val fit = GroupPhotoCrop.doubleTap(fill, 1200, 600, v)
        near(0.25f, fit.scale, "꽉 → 전체")
        near(75f, fit.y, "전체도 가운데")
        val back = GroupPhotoCrop.doubleTap(fit, 1200, 600, v)
        near(0.5f, back.scale, "전체 → 꽉")
        // 키운 상태에서 두 번 누르면 꽉 채우기로 돌아온다.
        val zoomed = GroupPhotoCrop.gesture(fill, 1200, 600, v, 0f, 0f, 3f)
        near(0.5f, GroupPhotoCrop.doubleTap(zoomed, 1200, 600, v).scale, "키운 뒤 → 꽉")
        // 정사각 그림은 꽉 = 전체라 그대로.
        val sq = GroupPhotoCrop.initial(500, 500, v)
        assertEquals(sq, GroupPhotoCrop.doubleTap(sq, 500, 500, v))
    }

    @Test
    fun resizedKeepsTheSameCrop() {
        val f = GroupPhotoCrop.gesture(GroupPhotoCrop.initial(1200, 600, v), 1200, 600, v, -60f, 0f, 2f)
        val g = GroupPhotoCrop.resized(f, 1200, 600, v, 200f)
        near(f.scale * 200f / v, g.scale, "비율째")
        // 창 가운데가 짚는 그림 자리가 같다.
        near((v / 2f - f.x) / f.scale, (100f - g.x) / g.scale, "자른 자리 그대로")
    }

    @Test
    fun outputTransformScalesToThe384Side() {
        val f = Frame(0.5f, -150f, 0f)
        val (s, tx, ty) = GroupPhotoCrop.outputTransform(f, v)
        val k = 384f / v
        near(0.5f * k, s, "scale")
        near(-150f * k, tx, "tx")
        near(0f, ty, "ty")
    }
}
