// 원본: Sources/CheckCore/DuelRematchStores.swift @ c90421bb0
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiNoticeText
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiOnlineStore
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiStake
import com.yehsung.aingcheck.core.stores.chess.ChessStake
import com.yehsung.aingcheck.core.stores.chess.ChessStore
import com.yehsung.aingcheck.core.stores.chess.isAIMatch
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelStake
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelStore
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStake
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStore
import com.yehsung.aingcheck.core.stores.gomoku.isAIMatch
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelStore
import com.yehsung.aingcheck.core.stores.reversi.ReversiStake
import com.yehsung.aingcheck.core.stores.reversi.ReversiStore
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelStore
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStake
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStore
import com.yehsung.aingcheck.core.stores.tug.TugStore
import com.yehsung.aingcheck.core.wire.games.AlkkagiMatchPhase
import com.yehsung.aingcheck.core.wire.games.AlkkagiPlayerWire
import com.yehsung.aingcheck.core.wire.games.AlkkagiRPCStatus

// 1:1 스토어마다 [다시 신청]의 재료(규칙은 `DuelRematch.kt`). 스토어는 끝난 판의 판돈 · 상대를 받는 신청 문과 [DuelResultLock] 만 갖는다.

fun ChessStore.rematching(): DuelRematching = object : DuelRematching {
    private val store = this@rematching
    override val scope get() = store.scope
    override val finishedMatchID get() = store.match?.takeIf { it.isFinished }?.id
    override val rematchOffer: DuelRematchOffer?
        get() {
            val match = store.match ?: return null
            if (!match.isFinished || store.isAIMatch || store.duelsLocked) return null
            val peer = match.opponent
            if (peer.id.isEmpty() || store.hiddenPeerIDs.any { DuelRematchRules.same(it, peer.id) }) return null
            ChessStake.fromRawValue(match.stake) ?: return null
            return DuelRematchOffer(peer.id, peer.displayName, match.stake.toLong())
        }
    override val rematchInvites get() = listOfNotNull(store.visibleIncoming).map {
        DuelRematchInvite(it.id, it.peer.id, it.peer.displayName, it.stake.toLong(), it.expiresAt.timeIntervalSince(store.clock()))
    }
    override val isRematchBusy get() = store.isBusy || store.outgoing != null
    override val isRematchBusyAnswering get() = store.isBusy
    override val rematchLockMillis get() = store.resultLock.millisLeft
    override val rematchNotice get() = store.notice
    override suspend fun sendRematch(offer: DuelRematchOffer) {
        val peer = store.match?.opponent ?: return
        val stake = ChessStake.fromRawValue(offer.stake) ?: return
        store.backToLobby()
        store.challenge(offer.opponentID, stake, peerHint = peer)
    }
    override suspend fun answerRematch(inviteID: String, accept: Boolean) = store.respond(inviteID, accept)
}

fun ReversiStore.rematching(): DuelRematching = object : DuelRematching {
    private val store = this@rematching
    override val scope get() = store.scope
    override val finishedMatchID get() = store.match?.takeIf { it.isFinished }?.id
    override val rematchOffer: DuelRematchOffer?
        get() {
            val match = store.match ?: return null
            if (!match.isFinished || match.isAI || store.duelsLocked) return null
            val peer = match.opponent
            if (peer.id.isEmpty() || store.hiddenPeerIDs.any { DuelRematchRules.same(it, peer.id) }) return null
            ReversiStake.of(match.stake) ?: return null
            return DuelRematchOffer(peer.id, peer.displayName, match.stake.toLong())
        }
    override val rematchInvites get() = store.visibleIncomingInvites.map {
        DuelRematchInvite(it.id, it.peer.id, it.peer.displayName, it.stake.toLong(), it.expiresAt.timeIntervalSince(store.clock()))
    }
    override val isRematchBusy get() = store.isBusy || store.outgoing != null
    override val isRematchBusyAnswering get() = store.isBusy
    override val rematchLockMillis get() = store.resultLock.millisLeft
    override val rematchNotice get() = store.notice
    override suspend fun sendRematch(offer: DuelRematchOffer) {
        val peer = store.match?.opponent ?: return
        val stake = ReversiStake.of(offer.stake.toInt()) ?: return
        store.backToLobby()
        store.challenge(offer.opponentID, stake, peerHint = peer)
    }
    override suspend fun answerRematch(inviteID: String, accept: Boolean) = store.respond(inviteID, accept)
}

fun CrossyDuelStore.rematching(): DuelRematching = object : DuelRematching {
    private val store = this@rematching
    override val scope get() = store.scope
    override val finishedMatchID get() = store.match?.takeIf { it.isFinished }?.id
    override val rematchOffer: DuelRematchOffer?
        get() {
            val match = store.match ?: return null
            if (!match.isFinished || !store.duelsEnabled || store.resultLock.wasPlayedElsewhere(match.id)) return null
            val peer = match.opponent
            if (peer.id.isEmpty() || store.hiddenPeerIDs.any { DuelRematchRules.same(it, peer.id) }) return null
            CrossyDuelStake.of(match.stake) ?: return null
            return DuelRematchOffer(peer.id, peer.displayName, match.stake.toLong())
        }
    override val rematchInvites get() = store.visibleIncomingInvites.map {
        DuelRematchInvite(it.id, it.peer.id, it.peer.displayName, it.stake.toLong(), it.expiresAt.timeIntervalSince(store.clock()))
    }
    override val isRematchBusy get() = store.isBusy || store.outgoing != null
    override val isRematchBusyAnswering get() = store.isBusy
    override val rematchLockMillis get() = store.resultLock.millisLeft
    override val rematchNotice get() = store.notice
    override suspend fun sendRematch(offer: DuelRematchOffer) {
        val peer = store.match?.opponent ?: return
        val stake = CrossyDuelStake.of(offer.stake.toInt()) ?: return
        store.backToLobby()
        store.challenge(offer.opponentID, stake, peerHint = peer)
    }
    override suspend fun answerRematch(inviteID: String, accept: Boolean) = store.respond(inviteID, accept)
}

fun TetrisDuelStore.rematching(): DuelRematching = object : DuelRematching {
    private val store = this@rematching
    override val scope get() = store.scope
    override val finishedMatchID get() = store.match?.takeIf { it.isFinished }?.id
    override val rematchOffer: DuelRematchOffer?
        get() {
            val match = store.match ?: return null
            if (!match.isFinished || !store.duelsEnabled || store.resultLock.wasPlayedElsewhere(match.id)) return null
            val peer = match.opponent
            if (peer.id.isEmpty() || store.hiddenPeerIDs.any { DuelRematchRules.same(it, peer.id) }) return null
            TetrisDuelStake.fromRawValue(match.stake) ?: return null
            return DuelRematchOffer(peer.id, peer.displayName, match.stake.toLong())
        }
    override val rematchInvites get() = store.visibleIncomingInvites.map {
        DuelRematchInvite(it.id, it.peer.id, it.peer.displayName, it.stake.toLong(), it.expiresAt.timeIntervalSince(store.clock()))
    }
    override val isRematchBusy get() = store.isBusy || store.outgoing != null
    override val isRematchBusyAnswering get() = store.isBusy
    override val rematchLockMillis get() = store.resultLock.millisLeft
    override val rematchNotice get() = store.notice
    override suspend fun sendRematch(offer: DuelRematchOffer) {
        val peer = store.match?.opponent ?: return
        val stake = TetrisDuelStake.fromRawValue(offer.stake.toInt()) ?: return
        store.backToLobby()
        store.challenge(offer.opponentID, stake, peerHint = peer)
    }
    override suspend fun answerRematch(inviteID: String, accept: Boolean) = store.respond(inviteID, accept)
}

/**
 * 알까기만 **끝난 판을 서버에 '나감'으로 먼저 보낸다** — 판이 남아 있으면 신청이 아무 말 없이 끝난다. 나가기가 안 되면 신청하지 않고
 * 스토어 안내(까닭)를 결과 화면에 남긴다.
 */
fun AlkkagiOnlineStore.rematching(): DuelRematching = object : DuelRematching {
    private val store = this@rematching
    override val scope get() = store.scope
    override val finishedMatchID get() = store.state?.takeIf { it.phase == AlkkagiMatchPhase.finished }?.id
    override val rematchOffer: DuelRematchOffer?
        get() {
            val state = store.state ?: return null
            if (state.phase != AlkkagiMatchPhase.finished || !store.duelsEnabled) return null
            val peer = if (state.myColor == AlkkagiPlayerWire.black) state.white else state.black
            if (peer.id.isEmpty() || store.hiddenPeerIDs.any { DuelRematchRules.same(it, peer.id) }) return null
            val stake = AlkkagiStake.of((state.stake ?: 0L).toInt()) ?: return null
            return DuelRematchOffer(peer.id, peer.displayName, stake.rawValue.toLong())
        }
    override val rematchInvites get() = store.visibleIncomingInvites.map {
        DuelRematchInvite(it.id, it.opponent.id, it.opponent.displayName, (it.stake ?: 0).toLong(), (it.expiresAtMs - store.estimatedServerNowMs) / 1000)
    }
    override val isRematchBusy get() = store.isBusy || store.outgoing != null
    override val isRematchBusyAnswering get() = store.isBusy
    override val rematchLockMillis get() = store.resultLock.millisLeft
    override val rematchNotice get() = store.notice
    override suspend fun sendRematch(offer: DuelRematchOffer) {
        val stake = AlkkagiStake.of(offer.stake.toInt()) ?: return
        store.leaveFinishedMatch()
        if (store.state != null) return
        // 나가며 읽은 로비에서 상대가 못 받는 사람이면 스토어가 말없이 돌아선다 — 로비에 까닭을 남긴다.
        val peer = store.users.firstOrNull { DuelRematchRules.same(it.id, offer.opponentID) }
        if (peer != null && !peer.canBeChallenged) {
            store.notice = AlkkagiNoticeText.challenge(
                when {
                    peer.isGameBlocked -> AlkkagiRPCStatus.targetGameBlocked
                    !peer.isCapable -> AlkkagiRPCStatus.targetOutdated
                    peer.isFocused -> AlkkagiRPCStatus.targetFocused
                    else -> AlkkagiRPCStatus.targetBusy
                },
            )
            return
        }
        store.challenge(offer.opponentID, stake)
    }
    override suspend fun answerRematch(inviteID: String, accept: Boolean) = store.respond(inviteID, accept)
}

fun TugStore.rematching(): DuelRematching = object : DuelRematching {
    private val store = this@rematching
    override val scope get() = store.scope
    override val finishedMatchID get() = store.match?.takeIf { it.isFinished }?.id
    override val rematchOffer: DuelRematchOffer?
        get() {
            val match = store.match ?: return null
            if (!match.isFinished || match.isPractice || !store.duelsEnabled || match.otherDevice || match.opponentID.isEmpty()) return null
            if (store.hiddenPeerIDs.any { DuelRematchRules.same(it, match.opponentID) }) return null
            return DuelRematchOffer(match.opponentID, match.opponentName, match.stake)
        }
    override val rematchInvites get() = store.visibleInvites.mapNotNull { row ->
        DuelRematchInvite(row.matchId ?: return@mapNotNull null, row.from?.id.orEmpty(), row.from?.displayName.orEmpty(), row.stake ?: 0, row.expiresAtMs?.let { (it - store.estimatedServerNowMs) / 1000 })
    }
    override val isRematchBusy get() = store.isWorking || store.outgoing != null
    override val isRematchBusyAnswering get() = store.isWorking
    override val rematchLockMillis get() = store.resultLock.millisLeft
    override val rematchNotice get() = store.notice
    override suspend fun sendRematch(offer: DuelRematchOffer) {
        store.backToLobby()
        store.challenge(offer.opponentID, offer.stake)
    }
    override suspend fun answerRematch(inviteID: String, accept: Boolean) = store.respond(inviteID, accept)
}

fun HillDuelStore.rematching(): DuelRematching = object : DuelRematching {
    private val store = this@rematching
    override val scope get() = store.scope
    override val finishedMatchID get() = store.match?.takeIf { it.isFinished }?.id
    override val rematchOffer: DuelRematchOffer?
        get() {
            val match = store.match ?: return null
            if (!match.isFinished || !store.doorOpen || !store.duelsEnabled || match.otherDevice || match.opponentID.isEmpty()) return null
            if (store.hiddenPeerIDs.any { DuelRematchRules.same(it, match.opponentID) }) return null
            return DuelRematchOffer(match.opponentID, match.opponentName, match.stake)
        }
    override val rematchInvites get() = store.visibleInvites.mapNotNull { row ->
        DuelRematchInvite(row.matchId ?: return@mapNotNull null, row.from?.id.orEmpty(), row.from?.displayName.orEmpty(), row.stake ?: 0, row.expiresAtMs?.let { (it - store.estimatedServerNowMs) / 1000 })
    }
    override val isRematchBusy get() = store.isWorking || store.outgoing != null
    override val isRematchBusyAnswering get() = store.isWorking
    override val rematchLockMillis get() = store.resultLock.millisLeft
    override val rematchNotice get() = store.notice
    override suspend fun sendRematch(offer: DuelRematchOffer) {
        store.backToLobby()
        store.challenge(offer.opponentID, offer.stake)
    }
    override suspend fun answerRematch(inviteID: String, accept: Boolean) = store.respond(inviteID, accept)
}

// 탱크 · 오목은 단추가 이미 있다 — 같은 규칙(와 있는 신청 받기 · 받은 신청 띠)만 더한다. 잠금은 탱크 제 것, 오목은 없던 그대로.

fun TankDuelStore.rematching(): DuelRematching = object : DuelRematching {
    private val store = this@rematching
    override val scope get() = store.scope
    override val finishedMatchID get() = store.match?.takeIf { it.isFinished }?.id
    override val rematchOffer: DuelRematchOffer?
        get() {
            val match = store.match ?: return null
            if (!match.isFinished || match.otherDevice || match.opponentID.isEmpty()) return null
            return DuelRematchOffer(match.opponentID, match.opponentName, match.stake)
        }
    override val rematchInvites get() = store.visibleInvites.map { row ->
        DuelRematchInvite(row.matchId, row.from?.id.orEmpty(), row.from?.displayName.orEmpty(), row.stake, row.expiresAtMs?.let { (it - store.estimatedServerNowMs) / 1000 })
    }
    override val isRematchBusy get() = store.isWorking || store.outgoing != null
    override val isRematchBusyAnswering get() = store.isWorking
    override val rematchLockMillis get() = if (store.acceptsResultButton) 0L else (DuelRematchRules.LOCK_SECONDS * 1000).toLong()
    override val rematchNotice get() = store.notice
    override suspend fun sendRematch(offer: DuelRematchOffer) {
        store.rematch()
    }
    override suspend fun answerRematch(inviteID: String, accept: Boolean) = store.respond(inviteID, accept)
}

fun GomokuStore.rematching(): DuelRematching = object : DuelRematching {
    private val store = this@rematching
    override val scope get() = store.scope
    override val finishedMatchID get() = store.match?.takeIf { it.isFinished }?.id
    override val rematchOffer: DuelRematchOffer?
        get() {
            val match = store.match ?: return null
            if (!match.isFinished || store.isAIMatch || store.duelsLocked) return null
            val peer = match.opponent
            if (peer.id.isEmpty()) return null
            GomokuStake.fromRawValue(match.stake) ?: return null
            return DuelRematchOffer(peer.id, peer.displayName, match.stake.toLong())
        }
    override val rematchInvites get() = store.visibleIncoming.map {
        DuelRematchInvite(it.id, it.peer.id, it.peer.displayName, it.stake.toLong(), it.expiresAt.timeIntervalSince(store.clock()))
    }
    override val isRematchBusy get() = store.isBusy || store.outgoing != null
    override val isRematchBusyAnswering get() = store.isBusy
    override val rematchLockMillis get() = 0L
    override val rematchNotice get() = store.notice
    override suspend fun sendRematch(offer: DuelRematchOffer) {
        store.rematch()
    }
    override suspend fun answerRematch(inviteID: String, accept: Boolean) = store.respond(inviteID, accept)
}
