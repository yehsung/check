// 원본: 없음 — 그림 캐시 규칙(6차 int-h 이월 '그림 캐시'): 같은 열쇠 동시 요청 1회 · 실패 기억 · LRU 상한 · 취소는 실패가 아니다.
package com.yehsung.aingcheck.ui.screens.session.kit

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.yield
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.seconds
import kotlin.time.TestTimeSource

class ArtCacheTest {
    @Test
    fun concurrentRequestsForOneKeyLoadOnce() = runTest {
        val gate = CompletableDeferred<Unit>()
        val calls = mutableListOf<String>()
        val cache = ArtCache<String>(capacity = 8) { key -> calls += key; gate.await(); "img:$key" }
        val ten = List(10) { async { cache.get("fox") } }
        yield()
        gate.complete(Unit)
        assertEquals(List(10) { "img:fox" }, ten.awaitAll())
        assertEquals(listOf("fox"), calls, "목록 열 줄이 같은 초상을 청했는데 디코드가 여러 번 돌았다")
        assertEquals(1, cache.loadCount)
        // 이미 든 값은 다시 부르지 않는다(다시 그리기 · 스크롤).
        assertEquals("img:fox", cache.peek("fox"))
        assertEquals("img:fox", cache.get("fox"))
        assertEquals(1, cache.loadCount)
    }

    @Test
    fun failuresAreRememberedAndNotRetried() = runTest {
        var calls = 0
        val cache = ArtCache<String>(capacity = 8) { key -> calls += 1; if (key == "broken") null else error("boom") }
        assertNull(cache.get("broken"))
        assertNull(cache.get("throws"))
        assertTrue(cache.hasFailed("broken"))
        assertTrue(cache.hasFailed("throws"))
        // 오프라인에서 줄마다 사진 요청이 쌓이지 않게 — 다시 묻지 않는다.
        assertNull(cache.get("broken"))
        assertEquals(2, calls)
    }

    // 〔판 13 · F14〕 원격 사진은 60초가 지나면 다시 묻는다(아이폰과 같은 60초). 없으면: 한 번 못 받은 얼굴이 앱을 끌 때까지 캐릭터로 남는다.
    @Test
    fun failureWithRetryWindowIsAskedAgainAfterTheWindow() = runTest {
        val clock = TestTimeSource()
        var calls = 0
        val cache = ArtCache<String>(capacity = 8, retryFailedAfter = 60.seconds, timeSource = clock) { key -> calls += 1; if (calls == 1) null else "v:$key" }
        assertNull(cache.get("face"))
        assertTrue(cache.hasFailed("face"))
        // 60초 안에는 다시 묻지 않는다(줄마다 요청이 쌓이지 않게).
        clock += 59.seconds
        assertNull(cache.get("face"))
        assertEquals(1, calls)
        clock += 2.seconds
        assertFalse(cache.hasFailed("face"))
        assertEquals("v:face", cache.get("face"))
        assertEquals(2, calls)
        // 받은 뒤에는 다시 부르지 않는다.
        clock += 120.seconds
        assertEquals("v:face", cache.get("face"))
        assertEquals(2, calls)
    }

    @Test
    fun leastRecentlyUsedIsEvictedAtCapacity() = runTest {
        val cache = ArtCache<String>(capacity = 2) { "v:$it" }
        cache.get("a")
        cache.get("b")
        cache.get("a") // a 를 최근으로
        cache.get("c") // b 가 나간다
        assertEquals("v:a", cache.peek("a"))
        assertNull(cache.peek("b"))
        assertEquals("v:c", cache.peek("c"))
        assertEquals(2, cache.size)
    }

    // 없으면: 먼저 부탁한 줄이 화면에서 사라지면, 같은 얼굴을 기다리던 보이는 줄까지 빈손으로 끝난다.
    @Test
    fun aWaiterTakesOverWhenTheFirstAskerLeaves() = runTest {
        val gate = CompletableDeferred<Unit>()
        var calls = 0
        val cache = ArtCache<String>(capacity = 4) { key -> calls += 1; if (calls == 1) gate.await(); "v:$key" }
        val first = launch { cache.get("k") }
        yield()
        val second = async { cache.get("k") }
        yield()
        first.cancel(CancellationException("화면이 사라졌다"))
        assertEquals("v:k", second.await())
        assertEquals(2, calls)
    }

    @Test
    fun cancellationIsNotAFailure() = runTest {
        val gate = CompletableDeferred<Unit>()
        var calls = 0
        val cache = ArtCache<String>(capacity = 4) { key -> calls += 1; if (calls == 1) gate.await(); "v:$key" }
        val first = launch { cache.get("k") }
        yield()
        first.cancel(CancellationException("화면이 사라졌다"))
        first.join()
        assertFalse(cache.hasFailed("k"), "취소를 실패로 기억하면 그 그림은 다시 열어도 영영 안 나온다")
        assertEquals("v:k", cache.get("k"))
        assertEquals(2, calls)
    }
}
