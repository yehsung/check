// 원본: Tests/checkTests/BumpSoccerTestSupport.swift @ fbf6b878(대본 입력 줄기 · 대본 돌리기) · BumpSoccerSceneTests.swift(장면 돌리기)
package com.yehsung.aingcheck.core.rules.minigame.bumpsoccer

import com.yehsung.aingcheck.core.rules.lockstep.LockstepChain

/** 1초 사슬 — 두 화면을 맞추는 공용 사슬과 같은 셈이다. 축구 골든은 이 이름으로 부른다(규칙 소스는 밖을 부르지 않으므로 시험 쪽에 둔다). */
internal typealias BumpSoccerChain = LockstepChain

/**
 * 시험 · 골든이 같이 쓰는 대본(입력 줄기). 입력은 판 상태와 무관한 순수 함수다(mix64 줄기) — 골든의 `phases` · `styles` 와 아래 식만으로
 * Swift 와 같은 입력을 다시 만든다.
 *
 *   자리 s(0 L · 1 R)의 n번째 토막: r = mix64(key + 0x9E3779B97F4A7C15 * (2n + s + 1))
 *   길이 = 1 + (r & 0xFFFF) % maxLen(국면 끝에서 잘림) · 방향 = (r >> 16) & 1023 · 점프 = ((r >> 26) & 1023) < pJump · 차기 = ((r >> 36) & 1023) < pKick
 */
internal object BumpSoccerScriptKit {
    class Style(val maxLen: ULong, val pLeft: ULong, val pRight: ULong, val pJump: ULong, val pKick: ULong)

    val styles: List<Pair<String, Style>> = listOf(
        "idle" to Style(240u, 0u, 0u, 0u, 0u),
        "rushR" to Style(24u, 100u, 820u, 120u, 500u),
        "rushL" to Style(24u, 820u, 100u, 120u, 500u),
        "brawl" to Style(12u, 400u, 400u, 250u, 350u),
        "jumpy" to Style(8u, 300u, 300u, 700u, 700u),
        "drift" to Style(60u, 300u, 300u, 50u, 100u),
    )

    fun style(name: String): Style = styles.firstOrNull { it.first == name }?.second ?: error("모르는 꼴 $name")

    const val END: Long = 1_000_000
    const val GAMMA: ULong = 0x9E3779B97F4A7C15uL

    fun mix64(value: ULong): ULong {
        var z = value
        z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL
        z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
        return z xor (z shr 31)
    }

    class Phase(val until: Long, val left: String, val right: String)

    /** "until:L:R" 띄어쓰기 목록. */
    fun phases(text: String): List<Phase> = text.split(' ').map {
        val p = it.split(':')
        Phase(p[0].toLong(), p[1], p[2])
    }

    /** 자리 하나의 입력 줄기. */
    class Stream(private val key: ULong, private val seat: ULong, private val phases: List<Phase>) {
        private var n: ULong = 0u
        private var segEnd: Long = 0
        private var dir = 0
        private var t0: Long = 0
        private var jump = false
        private var kick = false

        fun bits(t: Long): Int {
            if (t > segEnd) {
                var name = "idle"
                var until = END
                val p = phases.firstOrNull { t <= it.until }
                if (p != null) {
                    name = if (seat == 0uL) p.left else p.right
                    until = p.until
                }
                val s = style(name)
                val r = mix64(key + GAMMA * (2uL * n + seat + 1uL))
                n += 1u
                val len = (1uL + (r and 0xFFFFuL) % s.maxLen).toLong()
                t0 = t
                segEnd = minOf(t + len - 1, until)
                val d = (r shr 16) and 1023uL
                dir = if (d < s.pLeft) 1 else if (d < s.pLeft + s.pRight) 2 else 0
                jump = ((r shr 26) and 1023uL) < s.pJump
                kick = ((r shr 36) and 1023uL) < s.pKick
            }
            var b = dir
            if (t == t0) b = b or (if (jump) 4 else 0) or (if (kick) 8 else 0)
            return b
        }
    }

    fun rules(name: String): BumpSoccerRules = when (name) {
        "duel" -> BumpSoccerRules.duel
        "practice" -> BumpSoccerRules.practice
        else -> BumpSoccerRules.prototypeParity
    }

    class Case(val id: String, val rules: String, val seed: ULong, val cpuLeft: Int, val cpuRight: Int, val key: ULong, val phases: List<Phase>) {
        fun newGame(): BumpSoccerGame =
            BumpSoccerGame(rules(rules), seed, cpuLeft.takeIf { it != 0 }, cpuRight.takeIf { it != 0 })
    }

    class Run(val game: BumpSoccerGame) {
        val every120 = mutableListOf<ULong>()
        val chain = BumpSoccerChain()
        val events = BumpSoccerFNV()
        var eventTicks = 0
        val inputs = mutableListOf<Pair<Int, Int>>()
    }

    /** 대본을 끝까지 돌린다(`maxTicks` 에서 멈출 수 있다). `each` 는 걸음마다(걸은 뒤) 불린다. */
    fun run(c: Case, maxTicks: Long = 200_000, keepInputs: Boolean = false, each: ((BumpSoccerGame, Int) -> Unit)? = null): Run {
        val run = Run(c.newGame())
        val sl = Stream(c.key, 0u, c.phases)
        val sr = Stream(c.key, 1u, c.phases)
        var t = 0L
        while (!run.game.isOver) {
            t += 1
            if (t > maxTicks) break
            val a = sl.bits(t)
            val b = sr.bits(t)
            if (keepInputs) run.inputs += a to b
            val ev = run.game.tick(BumpSoccerInput.ofBits(a), BumpSoccerInput.ofBits(b))
            if (BumpSoccerChain.isCheckpoint(run.game.tickNo)) {
                val fp = run.game.fingerprint()
                run.every120 += fp
                run.chain.add(fp)
            }
            if (ev != 0) {
                run.events.add(run.game.tickNo)
                run.events.add(ev.toULong())
                run.eventTicks += 1
            }
            each?.invoke(run.game, ev)
        }
        return run
    }

    fun hex(v: ULong): String = "0x" + v.toString(16).padStart(16, '0')

    /** 장면 시작: 1:1 규칙 · 씨앗 0 · 두 자리 사람, 그리고 `name=value` 를 차례로 쓴다. */
    fun sceneStart(set: String): BumpSoccerGame {
        val g = BumpSoccerGame(BumpSoccerRules.duel)
        if (set.isEmpty()) return g
        for (kv in set.split(' ')) {
            val (name, value) = kv.split('=')
            val f = BumpSoccerGame.stateFields.firstOrNull { it.name == name } ?: error("모르는 칸 $name")
            f.write(g, value.toLong())
        }
        return g
    }

    /** "n:L:R" 이어짐 → 걸음별 (L, R). */
    fun sceneInputs(text: String): List<Pair<Int, Int>> = text.split(' ').flatMap {
        val p = it.split(':')
        List(p[0].toInt()) { _ -> p[1].toInt() to p[2].toInt() }
    }
}
