// 원본: Sources/CheckCore/HillGame.swift @ a1cb31d0(xplat/c-hilldrive — 맥 가지 feat/hill-drive-1206 4e4a0d89 를 cherry-pick)
package com.yehsung.aingcheck.core.rules.minigame.hill

/**
 * 아잉 언덕 드라이브 — 한 판(규칙 · 연료 · 끝 · 거리 · 카메라 · 젤리 · 1:1 유령 경주 몫). 설계서 §2 · §3 · §5.2 · §9.1 이 정본이고,
 * 결정 D1~D8 은 대표가 추천대로 확정했다(12-06, #d_BUsrA9tavC4Q).
 *
 * 규칙은 이 판(화면 · 스토어 · 시계 의존 0)에, 그림은 화면 쪽에 있다. **렌더러는 이 값만 읽는다** — [pose] · [previousPose](보간) ·
 * [interpolationPermille] · [events] · 연료 · 거리 · 다음 커피.
 *
 * 시간: 물리는 1/120초 고정 걸음([step])에서만 바뀐다. 화면은 프레임 시각 차를 1/120,000초 단위 정수로 바꿔 [advance] 에 넣는다
 * ([units]). 한 프레임 상한 [maxStepUnits](4,000 = 1/30초 = 4걸음). 그리기는 직전 걸음과 지금 걸음 사이를
 * `interpolationPermille / 1000` 으로 보간한다(1/60 상수를 쓰지 않는다 — 72 · 75 · 55 Hz 떨림 방지). 벽시계 · 부동소수가 없다.
 *
 * 시간 하한(서버 계약): 거리는 한 걸음에 [HillCar.vmaxPerStep](20 m/s) 만큼만 는다 → 서버 `minigame_min_seconds('hill', s)` =
 * s × 0.045. 점수 상한 10,000 m = 서버 `minigame_score_cap('hill')`.
 *
 * Swift 는 값 타입이다. Kotlin 은 참조라 복제가 필요하면 [copy] 를 부르고, [car] 는 읽을 때마다 사본이다(판 밖에서 차를 고쳐
 * 판을 바꾸지 못하게). 다시 만들 때(`restart`) Swift 처럼 eventCount · 누름 둘만 옮긴다.
 */
class HillGame(seed: ULong, mode: Mode = Mode.Solo, course: Course = Course.classic) {
    // MARK: 값 타입

    /** 판 종류. 1:1 은 길건너 1:1 꼴(설계서 §9.1) — 결승 거리 · 걸음 한도(`start_at` 부터). */
    sealed interface Mode {
        data object Solo : Mode

        data class Duel(val goalMeters: Int, val limitTicks: Int) : Mode

        val isDuel: Boolean get() = this is Duel

        /** 이 판의 점수 상한(혼자 = 코스 끝, 1:1 = 결승). */
        val scoreCap: Int
            get() = when (this) {
                Solo -> maxScore
                is Duel -> minOf(goalMeters, maxScore)
            }

        companion object {
            /** 결정 D6: 1,000 m 먼저 · 3분(21,600걸음). */
            val duelStandard: Mode = Duel(goalMeters = 1_000, limitTicks = 21_600)
        }
    }

    sealed interface Phase {
        /** 시작 전. 차가 출발선에 서 있다. 가속 · 브레이크를 처음 누르면 출발(1:1 은 action 만). */
        data object Ready : Phase

        data object Running : Phase

        /** 끝 연출(물리는 입력 없이 계속 — 넘어지는 모습). 점수는 이미 굳었다. 0 이 되면 결과. */
        data class Over(val ticksLeft: Int) : Phase

        /** 결과 카드. */
        data object Result : Phase

        /** 지문 · 골든용 번호(0 시작 전 · 1 달림 · 2 끝 연출 · 3 결과). */
        val code: Int
            get() = when (this) {
                Ready -> 0
                Running -> 1
                is Over -> 2
                Result -> 3
            }
    }

    /** 끝난 까닭. 화면 문구는 화면 쪽이 고른다(엔진엔 글자가 없다). */
    enum class EndReason(val rawValue: Int) {
        /** 머리가 땅에 닿음(혼자 판). */
        crashed(0),
        /** 커피가 떨어짐. */
        outOfCoffee(1),
        /** 코스 끝(10,000 m). */
        courseEnd(2),
        /** 1:1 결승(1,000 m). */
        goal(3),
        /** 1:1 3분 끝. */
        timeUp(4),
        /** 그만두기 · 창 닫기 · 정지 상한([interrupt]) — 그때까지 거리로 확정. */
        quit(5),
        /** 묘기 코스: 웅덩이 · 골짜기 · 다리 밑으로 빠짐 · 고리에서 떨어짐 · 웅덩이에 낌(혼자 판 끝). */
        pit(6),
    }

    /** 코스 단계(배너 1.5초 — 화면 몫). */
    /** 코스 종류. stunt = 12-18 묘기 코스(조각 여덟 · 공중 한 바퀴). classic = 맥 0.4.6 코스(골든 그대로). */
    enum class Course(val rawValue: Int) { classic(0), stunt(1) }

    enum class Stage(val rawValue: Int) {
        flat(0),
        hills(1),
        steep(2),
        ;

        companion object {
            fun forDistance(meters: Int): Stage {
                if (meters >= stageStartMeters[2]) return steep
                if (meters >= stageStartMeters[1]) return hills
                return flat
            }
        }
    }

    /**
     * 화면이 쓸 사건. [seq] 는 1부터 늘기만 하고 [다시] · 코스 바꾸기에도 이어진다. 화면은 본 마지막 seq 다음 것만 꺼낸다([events]).
     */
    data class Event(val seq: Int, val tick: Int, val kind: Kind) {
        sealed interface Kind {
            /** 커피 주움(컵 번호) — "커피 가득!" 팝. */
            data class Coffee(val index: Int) : Kind

            /** 커피를 날아 넘어 놓침(컵 번호) — 컵을 지운다. */
            data class CoffeeMissed(val index: Int) : Kind

            /** 착지(착지 직전 세로 속도 cm/s) — 먼지 · 젤리 그림. */
            data class Landing(val centimetersPerSecond: Int) : Kind

            /** 머리 닿음("머리가 닿았어요") · 빠짐. */
            data object Crash : Kind

            /** 1:1 다시 출발(순간이동 — 보간하지 않는다). */
            data object Respawn : Kind

            /** 코스 단계 바뀜(배너). */
            data class StageChanged(val stage: HillGame.Stage) : Kind

            /** 끝(까닭). */
            data class Ended(val reason: EndReason) : Kind

            /** 묘기 코스: 고리에 들어감 · 느려서 튕김 · 한 바퀴 다 돎 · 공중 한 바퀴(바퀴 수). */
            data object LoopIn : Kind

            data object LoopSlow : Kind

            data object Loop : Kind

            data class Flip(val turns: Int) : Kind
        }
    }

    /** 그리기 한 장(모두 정수 Q24 — 보간 · px 변환은 화면 몫). 차체 · 바퀴 · 젤리 · 카메라. */
    data class Pose(
        val cx: Long,
        val cy: Long,
        /** 차체 각(한 바퀴 2^24, 반시계 +). */
        val a: Long,
        val rearX: Long,
        val rearY: Long,
        val frontX: Long,
        val frontY: Long,
        /** 바퀴 그림 돌기(각 단위, 반시계 + — 앞으로 구르면 줄어든다). */
        val rearSpin: Long,
        val frontSpin: Long,
        /** 젤리 눌림(Q24): 그림은 발밑 기준 scaleY = 1 − wob, scaleX = 1 + 0.6·wob. */
        val wob: Long,
        val camX: Long,
        val camY: Long,
        /** 줌(Q24, 1 → 0.6). px/m = 30 × zoom. */
        val zoom: Long,
    ) {
        companion object {
            /** 각 `from` → `to` 의 짧은 쪽 차(각 단위, −2^23 … 2^23). 보간 · 1:1 유령 각도는 이 차로 섞는다. */
            fun angleDelta(from: Long, to: Long): Long {
                var d = (to - from) and HillFixed.turnMask
                if (d >= HillFixed.turn / 2) d -= HillFixed.turn
                return d
            }
        }
    }

    /** 1:1 진행 방송의 상태 칸(설계서 §9.3 `st`). */
    enum class DuelStatus(val rawValue: Int) { running(0), respawning(1), outOfCoffee(2), finished(3) }

    // MARK: 상태(전부 읽기 전용)

    var mode: Mode = mode
        private set
    /** 지형 씨앗(혼자 = [HillCourse] 서울 날짜, 1:1 = 서버가 판 행에 굳힌 값). */
    var seed: ULong = seed
        private set
    var course: Course = course
        private set
    var terrain: HillTerrain = HillTerrain(seed, if (course == Course.stunt) stuntCourse(seed) else null)
        private set
    /** 묘기 코스 몫 상태(맥 지문 밖). classic 이면 null. */
    private var stuntMut: HillStuntState? = if (course == Course.stunt) HillStuntState() else null
    /** 묘기 상태(읽을 때마다 사본). */
    val stunt: HillStuntState? get() = stuntMut?.copy()
    private var carState: HillCar = HillCar(terrain)
    /** 지금 차(읽을 때마다 사본). */
    val car: HillCar get() = carState.copy()
    var phase: Phase = Phase.Ready
        private set
    /** 지금 누르고 있는 입력(둘 다면 중립). */
    var gasHeld: Boolean = false
        private set
    var brakeHeld: Boolean = false
        private set
    /** `running` 에 들어간 뒤 돈 걸음 수(1:1 은 넘어짐 멈춤도 센다 — 3분 한도가 벽시계다). 끝 연출 걸음은 안 센다. */
    var tick: Int = 0
        private set
    /** 점수 = min(거리, 상한). 끝나면 굳는다. 뒤로 가도 줄지 않는다. */
    var score: Int = 0
        private set
    var endReason: EndReason? = null
        private set
    /** 다음에 볼 커피 컵 번호([coffeeMeters] 의 첨자). 다 지나면 그 개수. */
    var nextCoffee: Int = 0
        private set
    /** 연료 0 이 된 뒤 걸음 · 느린 걸음 연속(끝 조건 2). */
    var emptyTicks: Int = 0
        private set
    var stillTicks: Int = 0
        private set
    /** 젤리 눌림 · 눌림 속도(Q24). */
    var wob: Long = 0L
        private set
    var wobV: Long = 0L
        private set
    /** 카메라(정수 상태, §5.2). */
    var camX: Long = 0L
        private set
    var camY: Long = 0L
        private set
    var zoom: Long = HillFixed.one
        private set
    /** 바퀴 그림 돌기. */
    var rearSpin: Long = 0L
        private set
    var frontSpin: Long = 0L
        private set
    var stage: Stage = Stage.flat
        private set
    /** 1:1 넘어짐 멈춤 남은 걸음(0 = 달리는 중) · 다시 설 x · 넘어진 횟수. */
    var respawnTicksLeft: Int = 0
        private set
    var respawnX: Long = 0L
        private set
    var crashCount: Int = 0
        private set
    /** 1:1: 같은 곳에서 잇달아 넘어진 수(처음 = 0) · 마지막으로 넘어질 때까지 간 가장 먼 x. */
    var crashStreak: Int = 0
        private set
    var crashMaxX: Long = 0L
        private set
    private val recent: MutableList<Event> = mutableListOf()
    /** 최근 사건(최대 [eventKeep] 개). 지난 것은 [events] 로 꺼낸다. */
    val recentEvents: List<Event> get() = recent.toList()
    /** 지금까지 낸 사건 수(= 마지막 seq). [다시] · 코스 바꾸기에도 이어진다. */
    var eventCount: Int = 0
        private set
    /** 직전 걸음의 그리기 한 장(보간 시작점). 순간이동(다시 출발) 걸음 뒤에는 지금 장과 같다. */
    var previousPose: Pose = Pose(0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, HillFixed.one)
        private set
    /** 머리가 닿아 끝난 순간의 그리기 한 장(그 밖엔 없다). **그림만 읽는다** — 물리 · 거리 · 판정 · 견줌 지문에 안 들어간다. */
    var headTouchPose: Pose? = null
        private set
    /** 걸음 누적기(1/120,000초 단위, 0…999 — 다음 걸음까지 모인 몫). */
    var accumulator: Int = 0
        private set

    init {
        resetCamera()
        previousPose = pose
    }

    fun copy(): HillGame = HillGame(seed, mode, course).also { it.assign(this) }

    /** 다른 판의 상태를 통째로 옮긴다(복제 · [다시]). */
    private fun assign(from: HillGame) {
        mode = from.mode
        seed = from.seed
        course = from.course
        terrain = from.terrain
        stuntMut = from.stuntMut?.copy()
        carState = from.carState.copy()
        phase = from.phase
        gasHeld = from.gasHeld
        brakeHeld = from.brakeHeld
        tick = from.tick
        score = from.score
        endReason = from.endReason
        nextCoffee = from.nextCoffee
        emptyTicks = from.emptyTicks
        stillTicks = from.stillTicks
        wob = from.wob
        wobV = from.wobV
        camX = from.camX
        camY = from.camY
        zoom = from.zoom
        rearSpin = from.rearSpin
        frontSpin = from.frontSpin
        stage = from.stage
        respawnTicksLeft = from.respawnTicksLeft
        respawnX = from.respawnX
        crashCount = from.crashCount
        crashStreak = from.crashStreak
        crashMaxX = from.crashMaxX
        recent.clear()
        recent.addAll(from.recent)
        eventCount = from.eventCount
        previousPose = from.previousPose
        headTouchPose = from.headTouchPose
        accumulator = from.accumulator
    }

    // MARK: 파생(순수)

    val isPlaying: Boolean get() = phase == Phase.Running || phase is Phase.Over

    val isGameOver: Boolean get() = phase is Phase.Over || phase == Phase.Result

    /** 간 거리(정수 m). 점수([score]) 는 이 값을 상한에서 자른 것이다. */
    val distanceMeters: Int get() = carState.distanceMeters

    /** 남은 연료(걸음) · 가득 대비 천분율. */
    val fuel: Int get() = carState.fuel
    val fuelPermille: Int get() = carState.fuel * 1_000 / HillCar.fuelFull
    /** 연료 < 20% — 막대 빨강 · 깜박임. */
    val isFuelLow: Boolean get() = carState.fuel < fuelWarningTicks

    /** 다음 커피까지 남은 거리(m, 0 아래로 안 감). 다 지났으면 null. */
    val metersToNextCoffee: Int?
        get() {
            val cups = cupMeters
            if (nextCoffee >= cups.size) return null
            return maxOf(0, cups[nextCoffee] - distanceMeters)
        }

    /** 1:1 진행 방송 상태. */
    val duelStatus: DuelStatus
        get() {
            if (respawnTicksLeft > 0) return DuelStatus.respawning
            return when (endReason) {
                EndReason.goal -> DuelStatus.finished
                EndReason.outOfCoffee -> DuelStatus.outOfCoffee
                else -> DuelStatus.running
            }
        }

    /** 1:1 남은 걸음(혼자 판이면 null). */
    val duelTicksLeft: Int?
        get() {
            val m = mode as? Mode.Duel ?: return null
            return maxOf(0, m.limitTicks - tick)
        }

    /** 지금 그리기 한 장. */
    val pose: Pose
        get() = Pose(
            carState.cx, carState.cy, carState.a, carState.rear.x, carState.rear.y, carState.front.x, carState.front.y,
            rearSpin, frontSpin, wob, camX, camY, zoom,
        )

    /** 보간 비율(천분율): 직전 장 + (지금 장 − 직전 장) × 이 값 / 1000. */
    val interpolationPermille: Int get() = accumulator

    /** 커피 컵 `index` 의 세계 좌표(컵 바닥 중심: X = 출발 x + 거리, Y = 땅 + 0.55 m). 결과는 (x, y). */
    /** 이 판의 커피 컵 자리(m). 묘기 코스는 조각 위를 피해 옮긴 자리. */
    val cupMeters: List<Int> get() = terrain.stunt?.cups ?: coffeeMeters

    /** 묘기 코스: 넘어진 · 빠진 까닭(머리 닿음이면 null). 1:1 은 다시 출발 때 지운다. */
    val crashCause: HillStuntCause? get() = stuntMut?.crashCause

    fun coffeeWorld(index: Int): Pair<Long, Long> {
        val x = carState.originX + cupMeters[index].toLong() * HillFixed.one
        return Pair(x, terrain.ground(x) + coffeeLift)
    }

    /** `seq` 다음 사건들(오래된 것부터). 화면은 본 마지막 seq 를 들고 있다가 매 프레임 꺼낸다. */
    fun events(after: Int): List<Event> = recent.filter { it.seq > after }

    /** 골든 · 시험용 상태 지문 재료: 차 18칸 + 판 16칸. */
    val fingerprintFields: List<Long>
        get() {
            val overLeft = (phase as? Phase.Over)?.ticksLeft ?: 0
            return carState.fingerprintFields + listOf(
                phase.code.toLong(), overLeft.toLong(), tick.toLong(), score.toLong(), nextCoffee.toLong(), emptyTicks.toLong(),
                stillTicks.toLong(), wob, wobV, camX, camY, zoom, respawnTicksLeft.toLong(), rearSpin, frontSpin, eventCount.toLong(),
            )
        }

    // MARK: 입력

    /** 오늘 코스로 바꾼다 — **시작 전에만** 듣는다(출발하는 순간의 날짜가 그 판의 코스다, §2.6). 판 중 · 결과에선 무시. */
    fun setCourseSeed(newSeed: ULong) {
        if (phase != Phase.Ready || newSeed == seed) return
        restart(newSeed)
    }

    /**
     * 누르고 있는 입력(폰 페달 · 키).
     * - 혼자 판: 시작 전이면 어느 쪽이든 누르는 순간 출발한다(그 다음 걸음이 걸음 1, §2.1).
     * - 1:1: 시작 전에는 **저장만** 한다 — 출발은 서버 `start_at` 에 화면이 부르는 [action] 뿐이다(§9.1).
     * 끝 연출 · 결과에선 저장하지 않는다(죽는 순간 누르고 있던 손가락이 다음 판에 남지 않게).
     */
    fun setControls(gas: Boolean, brake: Boolean) {
        when (phase) {
            Phase.Ready -> {
                gasHeld = gas
                brakeHeld = brake
                if ((gas || brake) && !mode.isDuel) phase = Phase.Running
            }
            Phase.Running -> {
                gasHeld = gas
                brakeHeld = brake
            }
            is Phase.Over, Phase.Result -> {
                gasHeld = false
                brakeHeld = false
            }
        }
    }

    /** 모든 출구(정지 · 창 포커스 잃음 · 그만두기 · 뒤로 · 화면 내림 · 결과) 에서 부른다 — 누르고 있던 둘을 놓는다. */
    fun releaseControls() {
        gasHeld = false
        brakeHeld = false
    }

    /** 누름 · [시작] · [다시] · 1:1 `start_at`. 시작 전이면 출발, 결과면 같은 코스로 시작 전 화면(혼자 판만 — 1:1 은 다시 안 연다). */
    fun action() {
        when (phase) {
            Phase.Ready -> phase = Phase.Running
            Phase.Result -> {
                if (mode.isDuel) return
                restart(seed)
            }
            Phase.Running, is Phase.Over -> return
        }
    }

    /** 같은 판 종류로 시작 전 새 판. 사건 번호(eventCount)와 시작 전 누름은 **이어 간다**(Swift 와 같다). */
    private fun restart(newSeed: ULong) {
        val carriedEvents = eventCount
        val carriedGas = gasHeld
        val carriedBrake = brakeHeld
        assign(HillGame(newSeed, mode, course))
        eventCount = carriedEvents
        gasHeld = carriedGas
        brakeHeld = carriedBrake
    }

    /** 허브가 판을 끊을 때(화면 닫힘 · 게임 전환 · [그만두기] · 정지 상한). 진행 중이면 **그때까지 거리로 결과 확정**(끝 연출 없이). */
    fun interrupt() {
        when (phase) {
            Phase.Running, is Phase.Over -> {
                if (endReason == null) {
                    endReason = EndReason.quit
                    emit(Event.Kind.Ended(EndReason.quit))
                }
                phase = Phase.Result
                releaseControls()
                accumulator = 0
            }
            Phase.Ready, Phase.Result -> {}
        }
    }

    // MARK: 시간

    /** 화면 루프 한 프레임: 단위를 쌓고(상한 [maxStepUnits]) 1,000 단위마다 한 걸음. */
    fun advance(units: Int) {
        if (!isPlaying) {
            accumulator = 0
            return
        }
        accumulator += minOf(maxOf(0, units), maxStepUnits)
        while (accumulator >= unitsPerStep) {
            accumulator -= unitsPerStep
            step()
            if (!isPlaying) {
                accumulator = 0
                return
            }
        }
    }

    /** 1/120초 한 걸음. 시작 전 · 결과에선 아무것도 안 한다. */
    fun step() {
        when (val p = phase) {
            Phase.Ready, Phase.Result -> return
            is Phase.Over -> {
                previousPose = pose
                physics(gas = false, brake = false, live = false)
                settle()
                phase = if (p.ticksLeft <= 1) Phase.Result else Phase.Over(p.ticksLeft - 1)
                return
            }
            Phase.Running -> {}
        }

        previousPose = pose
        tick += 1

        if (respawnTicksLeft > 0) {
            // 1:1 넘어짐 멈춤: 입력 없이 구르는 모습만(연료 · 거리 그대로), 끝나면 4 m 뒤에서 똑바로.
            physics(gas = false, brake = false, live = false)
            settle()
            respawnTicksLeft -= 1
            if (respawnTicksLeft == 0) respawn()
            val m = mode
            if (m is Mode.Duel && tick >= m.limitTicks) end(EndReason.timeUp, timeUpHoldTicks)
            return
        }

        physics(gas = gasHeld, brake = brakeHeld, live = true)
        pickCoffee()
        val stuntCourse = terrain.stunt
        val s = stuntMut
        if (stuntCourse != null && s != null) {
            val io = HillStuntIO(terrain)
            stuntCourse.judge(s, carState, io, tick, respawnTicksLeft)
            terrain = io.terrain
            for (kind in io.events) emit(kind)
        }
        val distance = carState.distanceMeters
        score = minOf(distance, mode.scoreCap)
        val fell = s?.pitFall ?: false
        when (val m = mode) {
            Mode.Solo -> {
                if (fell) {
                    emit(Event.Kind.Crash)
                    end(EndReason.pit, crashHoldTicks)
                } else if (carState.crashed) {
                    emit(Event.Kind.Crash)
                    end(EndReason.crashed, crashHoldTicks)
                } else if (carState.fuel == 0) {
                    emptyTicks += 1
                    if (HillFixed.magnitude(carState.cvx) < stillSpeedPerStep) stillTicks += 1 else stillTicks = 0
                    if (stillTicks >= stillTicksToEnd || emptyTicks >= emptyTicksToEnd) {
                        end(EndReason.outOfCoffee, outOfCoffeeHoldTicks)
                    }
                }
                if (phase == Phase.Running && distance >= maxScore) end(EndReason.courseEnd, courseEndHoldTicks)
            }
            is Mode.Duel -> {
                if (distance >= m.goalMeters) {
                    end(EndReason.goal, goalHoldTicks)
                } else if (carState.crashed || fell) {
                    crashCount += 1
                    // 같은 곳에서 또 넘어졌나 — 앞 넘어짐 뒤로 10 m 를 못 나아갔으면 한 번 더, 나아갔으면 처음부터.
                    crashStreak = if (crashCount > 1 && carState.maxX - crashMaxX < duelProgress) crashStreak + 1 else 0
                    crashMaxX = carState.maxX
                    if (fell && stuntCourse != null && s != null) {
                        respawnX = stuntCourse.respawnX(s, carState)
                        s.pitFall = false
                    } else if (stuntCourse != null && s != null) {
                        respawnX = stuntCourse.crashRespawnX(s, carState, minOf(crashStreak, duelSetbackSteps) * duelSetback)
                    } else {
                        respawnX = carState.cx
                    }
                    respawnTicksLeft = duelRespawnTicks
                    emit(Event.Kind.Crash)
                } else if (carState.fuel == 0) {
                    end(EndReason.outOfCoffee, outOfCoffeeHoldTicks)
                }
                if (phase == Phase.Running && tick >= m.limitTicks) end(EndReason.timeUp, timeUpHoldTicks)
            }
        }
        settle()
        if (endReason == EndReason.crashed) headTouchPose = pose // 카메라까지 이 걸음으로 옮긴 뒤에 적는다
        val nextStage = Stage.forDistance(distance)
        if (nextStage != stage) {
            stage = nextStage
            emit(Event.Kind.StageChanged(nextStage))
        }
    }

    // MARK: 내부 — 한 걸음 조각

    /** 차 한 걸음 + 바퀴 그림 돌기 + 착지(젤리 차기 · 사건). `live` 가 false 면 연료 · 거리를 안 건드린다. */
    private fun physics(gas: Boolean, brake: Boolean, live: Boolean) {
        val stuntCourse = terrain.stunt
        val s = stuntMut
        if (stuntCourse != null && s != null) {
            stuntPhysics(stuntCourse, s, gas, brake, live)
            return
        }
        val preVy = carState.cvy
        val wasAirborne = carState.airborne
        carState.step(gas, brake, terrain, burnsFuel = live, tracksDistance = live)
        rearSpin = (rearSpin - HillFixed.fmul(carState.rear.psi, wheelSpinPerMeter)) and HillFixed.turnMask
        frontSpin = (frontSpin - HillFixed.fmul(carState.front.psi, wheelSpinPerMeter)) and HillFixed.turnMask
        if (wasAirborne && carState.contacts > 0) {
            val impact = HillFixed.magnitude(preVy)
            wobV += HillFixed.fmul(wobbleKick, impact)
            val centimeters = ((impact * 12_000L) shr 24).toInt()
            if (centimeters >= landingEventMinCentimetersPerSecond) emit(Event.Kind.Landing(centimeters))
        }
    }

    /** 묘기 코스 걸음(JS `physics` 그대로): 고리 안이면 원을 따라, 아니면 공중 돌기를 빠르게 한 물리 + 착지 기록. */
    private fun stuntPhysics(course: HillStuntCourse, s: HillStuntState, gas: Boolean, brake: Boolean, live: Boolean) {
        val io = HillStuntIO(terrain)
        if (course.loopStep(s, carState, gas, brake, live, tick, io)) {
            rearSpin = (rearSpin - io.spin) and HillFixed.turnMask
            frontSpin = (frontSpin - io.spin) and HillFixed.turnMask
            for (kind in io.events) emit(kind)
            return
        }
        val preVy = carState.cvy
        val wasAirborne = carState.airborne
        s.preA = carState.a
        carState.step(gas, brake, terrain, burnsFuel = live, tracksDistance = live,
            tiltAccel = HillStunt.AIR_TILT_ACCEL, tiltMax = HillStunt.AIR_TILT_MAX)
        rearSpin = (rearSpin - HillFixed.fmul(carState.rear.psi, wheelSpinPerMeter)) and HillFixed.turnMask
        frontSpin = (frontSpin - HillFixed.fmul(carState.front.psi, wheelSpinPerMeter)) and HillFixed.turnMask
        s.landed = false
        if (wasAirborne && carState.contacts > 0) {
            val impact = HillFixed.magnitude(preVy)
            wobV += HillFixed.fmul(wobbleKick, impact)
            val centimeters = ((impact * 12_000L) shr 24).toInt()
            s.landed = true
            if (centimeters >= landingEventMinCentimetersPerSecond) emit(Event.Kind.Landing(centimeters))
        }
        s.airTicks = if (carState.airborne) s.airTicks + 1 else 0
    }

    /** 젤리 출렁 → 카메라(매 물리 걸음 끝). */
    private fun settle() {
        wobV += -HillFixed.fmul(wobbleSpring, wob) - HillFixed.fmul(wobbleDamping, wobV)
        wob += wobV
        wob = maxOf(-wobbleLimit, minOf(wobbleLimit, wob))

        val speed = carState.cvx * stepsPerSecond.toLong()
        val lead = cameraLead(speed)
        val zoomTarget = HillFixed.one -
            HillFixed.fmul(cameraZoomDepth, minOf(HillFixed.fdivq(HillFixed.magnitude(speed), cameraZoomSpeed), HillFixed.one))
        camX += (carState.cx + lead - camX) shr 3
        camY += (cameraTargetY(lead) - camY) shr 4
        zoom += (zoomTarget - zoom) shr 6
    }

    private fun cameraLead(speed: Long): Long =
        maxOf(cameraLeadMin, minOf(cameraLeadMax, HillFixed.fmul(speed, cameraLeadSeconds)))

    /** 차 위 1.2 m 와 앞 땅 위 1.5 m 의 가운데. */
    private fun cameraTargetY(lead: Long): Long =
        HillFixed.tdiv((carState.cy + cameraCarLift) + (terrain.cameraGround(carState.cx + lead + cameraAhead) + cameraGroundLift), 2L)

    private fun resetCamera() {
        camX = carState.cx
        camY = cameraTargetY(0L)
        zoom = HillFixed.one
    }

    /** 커피 줍기(§2.4): 다음 컵 하나만 본다. */
    private fun pickCoffee() {
        if (nextCoffee >= cupMeters.size) return
        val cup = coffeeWorld(nextCoffee)
        val cupX = cup.first
        val cupY = cup.second
        if (HillFixed.magnitude(carState.cx - cupX) <= coffeeReach && cupY - coffeeBelow <= carState.cy && carState.cy <= cupY + coffeeAbove) {
            carState.fuel = HillCar.fuelFull
            emptyTicks = 0
            stillTicks = 0
            emit(Event.Kind.Coffee(nextCoffee))
            nextCoffee += 1
        } else if (carState.cx > cupX + coffeeReach) {
            emit(Event.Kind.CoffeeMissed(nextCoffee))
            nextCoffee += 1
        }
    }

    private fun end(reason: EndReason, hold: Int) {
        endReason = reason
        phase = Phase.Over(hold)
        releaseControls()
        emit(Event.Kind.Ended(reason))
    }

    /** 1:1 다시 출발: max(출발 x, 넘어진 x − 4 m) 에서 똑바로 · 속도 0. 연료 · 거리 그대로. 순간이동이라 보간하지 않는다. */
    private fun respawn() {
        carState.placeUpright(maxOf(carState.originX, respawnX - duelRespawnBack), terrain)
        wob = 0L
        wobV = 0L
        stuntMut?.let {
            it.airTicks = 0
            it.airRot = 0L // 넘어지기 전에 공중에서 돈 각 — 남기면 다시 선 차가 땅에 닿을 때 한 바퀴로 센다
            it.crashCause = null
        }
        emit(Event.Kind.Respawn)
        previousPose = pose
    }

    private fun emit(kind: Event.Kind) {
        eventCount += 1
        recent.add(Event(eventCount, tick, kind))
        if (recent.size > eventKeep) recent.subList(0, recent.size - eventKeep).clear()
    }

    // MARK: 시험용

    /** 차를 x 에 똑바로 세운 채 달리기 시작한다(10 km 근처 넘침 시험 — 출발 x · 거리 0 은 그대로라 거리가 바로 그만큼 뛴다). */
    fun startForTesting(placingCarAt: Long) {
        carState.placeUpright(placingCarAt, terrain)
        carState.maxX = placingCarAt
        resetCamera()
        previousPose = pose
        phase = Phase.Running
    }

    /** 시험용: 차 연료를 바꾼다(골든 대본의 '채우기'). */
    internal fun setFuelForTesting(fuel: Int) {
        carState.fuel = fuel
    }

    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other !is HillGame) return false
        return mode == other.mode && seed == other.seed && course == other.course && stuntMut == other.stuntMut &&
            terrain == other.terrain && carState == other.carState &&
            phase == other.phase && gasHeld == other.gasHeld && brakeHeld == other.brakeHeld && tick == other.tick &&
            score == other.score && endReason == other.endReason && nextCoffee == other.nextCoffee &&
            emptyTicks == other.emptyTicks && stillTicks == other.stillTicks && wob == other.wob && wobV == other.wobV &&
            camX == other.camX && camY == other.camY && zoom == other.zoom && rearSpin == other.rearSpin &&
            frontSpin == other.frontSpin && stage == other.stage && respawnTicksLeft == other.respawnTicksLeft &&
            respawnX == other.respawnX && crashCount == other.crashCount && crashStreak == other.crashStreak &&
            crashMaxX == other.crashMaxX && recent == other.recent &&
            eventCount == other.eventCount && previousPose == other.previousPose && headTouchPose == other.headTouchPose && accumulator == other.accumulator
    }

    override fun hashCode(): Int = (seed.hashCode() * 31 + tick) * 31 + eventCount

    companion object {
        /** 한 판 최대 점수(m) = 코스 끝 = 서버 `minigame_score_cap('hill')`. */
        const val maxScore: Int = 10_000
        /** 서버 시간 하한 배수(초/m) 의 근거: 1 / 20 m/s × 0.9 = 0.045. 엔진 상수 [HillCar.vmaxPerStep] 와 묶인다. */
        const val serverSecondsPerMeterNumerator: Int = 45
        const val serverSecondsPerMeterDenominator: Int = 1_000
        /** 1초 = 120걸음. 걸음 하나 = 1,000 단위(1/120,000초). */
        const val stepsPerSecond: Int = 120
        const val unitsPerStep: Int = 1_000
        /** 한 프레임에 넣을 수 있는 최대 단위(1/30초 = 4걸음). */
        const val maxStepUnits: Int = 4_000

        /** 끝 연출 걸음 수 — 머리 닿음 1.5초 · 커피 떨어짐 0.5초 · 코스 끝 1초 · 1:1 결승 1초 · 1:1 3분 끝 0.5초. */
        const val crashHoldTicks: Int = 180
        const val outOfCoffeeHoldTicks: Int = 60
        const val courseEndHoldTicks: Int = 120
        const val goalHoldTicks: Int = 120
        const val timeUpHoldTicks: Int = 60
        /** 연료 0 뒤 끝: |vx| < 0.3 m/s 가 90걸음 연속, 또는 빈 지 960걸음(8초). */
        const val stillSpeedPerStep: Long = 41_943L
        const val stillTicksToEnd: Int = 90
        const val emptyTicksToEnd: Int = 960
        /** 연료 경고(20%) — 막대가 빨개지고 깜박인다. */
        const val fuelWarningTicks: Int = 720

        /** 커피 줍기 창: 가로 ±1.4 m, 컵 높이(땅 + 0.55 m) 기준 아래 1.0 m ~ 위 4.0 m. */
        const val coffeeReach: Long = 23_488_102L
        const val coffeeBelow: Long = 16_777_216L
        const val coffeeAbove: Long = 67_108_864L
        const val coffeeLift: Long = 9_227_469L

        /** 카메라(§5.2): 앞당김 0.3초 · −1.5 ~ 4.5 m, 줌 1 − 0.4·min(|v|/14 m/s, 1), 차 위 1.2 m · 앞 3 m 땅 위 1.5 m 의 가운데. */
        const val cameraLeadSeconds: Long = 5_033_165L
        const val cameraLeadMin: Long = -25_165_824L
        const val cameraLeadMax: Long = 75_497_472L
        const val cameraZoomDepth: Long = 6_710_886L
        const val cameraZoomSpeed: Long = 234_881_024L
        const val cameraCarLift: Long = 20_132_659L
        const val cameraAhead: Long = 50_331_648L
        const val cameraGroundLift: Long = 25_165_824L
        /** 그리기 배율의 바탕(논리 px/m, zoom = 1 일 때) · 차 화면 자리(논리 292×302 판의 x 146 · y 157). */
        const val pixelsPerMeterAtZoomOne: Int = 30
        const val screenAnchorX: Int = 146
        const val screenAnchorY: Int = 157

        /** 젤리 출렁(§3.9): 3.2 Hz · 감쇠비 0.25 · 착지 세기 0.5배 · 눌림 ±0.25 안. */
        const val wobbleSpring: Long = 470_996L
        const val wobbleDamping: Long = 1_405_525L
        const val wobbleKick: Long = 8_388_608L
        const val wobbleLimit: Long = 4_194_304L
        /** 바퀴 그림 돌기: 테두리 1 m 당 각 단위 = 2^24 / (2π · 0.42 m). */
        const val wheelSpinPerMeter: Long = 6_357_564L
        /** 착지 사건을 내는 최소 세기(cm/s). 그 아래 착지도 젤리는 출렁인다(사건만 안 낸다). */
        const val landingEventMinCentimetersPerSecond: Int = 100

        /** 1:1 넘어짐 멈춤 3초 · 다시 출발은 넘어진 x 에서 4 m 뒤. */
        const val duelRespawnTicks: Int = 360
        const val duelRespawnBack: Long = 67_108_864L
        /** 같은 곳(앞 넘어짐 뒤 10 m 안)에서 또 넘어질 때마다 8 m 씩 더 뒤 — 많아야 세 번 몫(24 m). 10 m 넘게 나아가면 처음 거리로. */
        const val duelProgress: Long = 167_772_160L
        const val duelSetback: Long = 134_217_728L
        const val duelSetbackSteps: Int = 3

        /** 코스 단계 경계(m): 0 평지 · 200 언덕 · 1,000 가파른 언덕. */
        val stageStartMeters: List<Int> = listOf(0, 200, 1_000)
        /** 하늘 다섯(MiniGameStage 차례) 이 바뀌는 거리(m) · 섞는 길이(m). */
        val skyThresholdMeters: List<Int> = listOf(0, 250, 800, 1_600, 2_800)
        const val skyBlendMeters: Int = 30

        const val eventKeep: Int = 32

        /** 커피 컵 위치(출발 거리 기준 m): 첫 컵 150, 다음 간격 min(180 + 20·n, 420). 10,000 m 안에 28개 — 매일 같다. */
        /** 최근 묘기 코스 한 칸(같은 씨앗 [다시] · 사본이 거듭 만들지 않게 — 코스는 바뀌지 않는 값이라 겹쳐 써도 같다). */
        private var lastStunt: HillStuntCourse? = null

        private fun stuntCourse(seed: ULong): HillStuntCourse {
            lastStunt?.let { if (it.seed == seed) return it }
            return HillStuntCourse.course(seed).also { lastStunt = it }
        }

        val coffeeMeters: List<Int> = run {
            val out = mutableListOf<Int>()
            var c = 150
            var n = 0
            while (c <= maxScore) {
                out.add(c)
                c += minOf(180 + 20 * n, 420)
                n += 1
            }
            out.toList()
        }

        /** 프레임 시각 차(나노초) → 1/120,000초 단위(반올림). 음수는 0, 1초 넘게는 1초로(어차피 [maxStepUnits] 에서 잘린다). */
        fun units(nanoseconds: Long): Int {
            val clamped = minOf(maxOf(nanoseconds, 0L), 1_000_000_000L)
            return ((clamped * 12L + 50_000L) / 100_000L).toInt()
        }
    }
}

/**
 * 하루 한 코스(설계서 §2.6, 결정 D3): 오늘의 코스 씨앗 = 서울(Asia/Seoul) 날짜 정수 yyyymmdd. 출발하는 순간의 기기 시계로 정한다 —
 * 판 중에 자정이 지나도 그 판은 처음 코스 그대로([HillGame.setCourseSeed] 는 시작 전에만 듣는다).
 *
 * Swift 는 `Calendar(Asia/Seoul)` 로 날짜를 고른다. 규칙 패키지는 밖 의존(날짜 라이브러리 · 벽시계)을 못 들이므로 Kotlin 은 시각을
 * **받아서** 정수로만 센다: 서울은 1988 년 뒤 서머타임 없이 UTC+9 고정이다(골든 `hill/rules` course 가 Swift 와 맞춘다).
 * 시계를 읽는 것은 화면 쪽(앱 main)이다.
 */
object HillCourse {
    /** 새 앱이 쓰는 코스(12-18 묘기 코스 · #d_PZX2vbgQZGea). 옛 앱 · 골든은 classic. */
    val current: HillGame.Course = HillGame.Course.stunt

    /**
     * 1:1 판 번호(서버 `hill_duel_terrain_version()` · `hill_duel_physics_version()` 과 같아야 판이 선다). 고전 1 · 1, 묘기 2 · 4
     * (물리 3 = 12-24 넘어진 뒤 다시 서는 자리 · 4 = 12-25 머리가 땅에 닿을 때만 넘어짐 #d_SirxW9zVBNVU — 넘어지는 때가 다르면 한 판이 아니라
     * 서버가 4 가 되면 옛 앱의 신청 · 수락이 막힌다).
     */
    val terrainVersion: Int get() = if (current == HillGame.Course.stunt) 2 else 1
    val physicsVersion: Int get() = if (current == HillGame.Course.stunt) 4 else 1
    const val timeZoneIdentifier: String = "Asia/Seoul"
    private const val seoulOffsetSeconds: Long = 9L * 3_600L

    /** 2026-12-06 → 20261206. */
    fun seed(year: Int, month: Int, day: Int): ULong = (year * 10_000 + month * 100 + day).toULong()

    /** 그 순간(UTC 초)의 서울 날짜 씨앗. */
    fun seedForEpochSeconds(epochSeconds: Long): ULong {
        val days = HillFixed.floorDiv(epochSeconds + seoulOffsetSeconds, 86_400L)
        // 그레고리력 날짜(일수 → 연 · 월 · 일, 정수만 — civil from days).
        val z = days + 719_468L
        val era = (if (z >= 0L) z else z - 146_096L) / 146_097L
        val doe = z - era * 146_097L
        val yoe = (doe - doe / 1_460L + doe / 36_524L - doe / 146_096L) / 365L
        val doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
        val mp = (5L * doy + 2L) / 153L
        val day = doy - (153L * mp + 2L) / 5L + 1L
        val month = if (mp < 10L) mp + 3L else mp - 9L
        val year = yoe + era * 400L + (if (month <= 2L) 1L else 0L)
        return seed(year.toInt(), month.toInt(), day.toInt())
    }
}
