// 원본: Sources/CheckCore 의 1:1 두 화면 맞추기(LockstepSession)가 쓰는 1초 사슬 — Android
//
// 두 화면 맞추기(LockstepSession)의 1초 사슬. 게임을 가리지 않는다 — 확정 상태 지문만 이어 넣는다.
package com.yehsung.aingcheck.core.rules.lockstep

/** 1초 사슬: 한 토막마다(걸음 > 0) 확정 상태 지문을 걸음 순서로 FNV-1a 64 에 이어 넣는다(Long 은 작은 끝 8바이트). */
class LockstepChain {
    var value: ULong = OFFSET
        private set
    var count: Int = 0
        private set

    fun add(checkpoint: ULong) {
        var x = checkpoint
        repeat(8) {
            value = value xor (x and 0xFFuL)
            value *= PRIME
            x = x shr 8
        }
        count += 1
    }

    fun copy(): LockstepChain = LockstepChain().also { it.value = value; it.count = count }

    override fun equals(other: Any?): Boolean = other is LockstepChain && value == other.value && count == other.count
    override fun hashCode(): Int = value.hashCode() * 31 + count

    companion object {
        private const val OFFSET: ULong = 0xcbf29ce484222325uL
        private const val PRIME: ULong = 0x00000100000001b3uL

        /** [LockstepConfig.checkpointEvery] 의 기본값과 같은 120걸음. */
        const val DEFAULT_EVERY: Long = 120L

        fun isCheckpoint(tick: Long, every: Long = DEFAULT_EVERY): Boolean = tick > 0 && tick % every == 0L

        fun of(checkpoints: List<ULong>): ULong {
            val c = LockstepChain()
            for (v in checkpoints) c.add(v)
            return c.value
        }
    }
}
