#if os(iOS)
import CheckCore
import CheckMobileShared
import SwiftUI

// MARK: - 아잉 탱크 1:1 — 폰 화면(12-18 · #d_n2D4WxXkAbNo 세 기기 넓히기)
//
// 한 판에서 서로 쏘는 1:1 · 경쟁만(연습 칸 없음 — #d_ykh6WskGW6Vy). 탄은 세 번 튕기고 1초에 한 발(#d_QVMdmxxNberz).
// 로비(받은 신청 → 보낸 신청 → 대기방 → 신청할 사람 → 내 전적 · 하는 법) → 판(준비 · 느린 연결 · 3-2-1 · 판 · 가림막 · 결과).
// 상태 · 판정 · 보고 · 입력 채널은 전부 코어 `TankDuelStore`(맥과 같은 스토어). 이 파일은 손짓 · 탐색 · 시트만 한다 — 판 몸통은
// `GamesTankDuelStage`(플랫폼 없는 파일 · 맥 스위트가 그대로 굽는다). 얼굴 규칙: 로비 · 신청 줄은 사진, 판 사람 줄은 캐릭터.
struct GamesTankDuelScreen: View {
    let store: GamesStore
    @State private var stakeTarget: TankDuelUserRow?

    var body: some View {
        Group {
            #if DEBUG
            // 데모(출시 전 실제 화면 캡처): 판 진행 · 결과 장면은 기기 안 판을 그린다(`Demo/MobileDemoTankDuelRoute.swift`).
            if let route = store.demoTankDuelRoute, route.showsBoard {
                GamesTankDuelDemoMatchScreen(store: store, scene: route.scene)
            } else if store.demoTankDuelTouch {
                // 손가락 시험 장면: 진짜 판 화면 위에 엿보기 한 줄(내 탱크 자리 · 쥔 막대 · 코어 걸쇠 — XCUITest 가 읽는다).
                content.overlay(alignment: .top) { GamesTankDuelTouchProbe(store: store) }
            } else {
                content
            }
            #else
            content
            #endif
        }
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(GamesTankDuelText.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            store.tankDuelScreenDidAppear()
            GamesTankArt.shared.refreshIfNeeded(projectURL: store.context.service.projectURL, isDemo: store.context.isDemo)
        }
        .onDisappear { store.tankDuelScreenDidDisappear() }
        .sheet(item: $stakeTarget) { user in
            GamesTankDuelStakeSheet(store: store, target: user)
        }
    }

    /// 판이 있으면 판 화면, 없으면 로비.
    @ViewBuilder
    private var content: some View {
        if store.tankDuel.match != nil {
            GamesTankDuelMatchScreen(store: store)
        } else {
            lobby
        }
    }

    // MARK: 로비

    private var lobby: some View {
        let duel = store.tankDuel
        let blockedBy = store.tankDuelEntryBlock
        return ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                // 규칙 한 줄(먼저 5점 · 90초 · 같으면 30초 더) — 판 안 시계 · 끝 사유와 같은 코어 글.
                Text(TankDuelText.tagline)
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label2)
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                if let notice = duel.notice {
                    InlineNotice(text: notice, kind: .info)
                }
                if let line = ChessPhoneText.entryBlockNotice(playing: blockedBy?.text, blocked: .tankDuel) {
                    InlineNotice(text: line, kind: .info)
                }
                if duel.updateRequired {
                    InlineNotice(text: TankDuelText.updateRequired, kind: .error)
                }
                // 받은 신청 · 보낸 신청은 60초를 산다 — 남은 초를 1초마다 다시 쓴다.
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    invites(blockedBy: blockedBy)
                }
                GamesDuelRoomsSection(store: store.context.duelRooms, game: .tankDuel, parentSpaced: true)
                SectionHeader(TankDuelText.peopleHeading)
                InsetGroup { users(blockedBy: blockedBy) }
                SectionHeader(TankDuelText.recordHeading)
                InsetGroup {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(TankDuelText.record(wins: duel.lobby?.me?.wins ?? 0, losses: duel.lobby?.me?.losses ?? 0,
                                                 draws: duel.lobby?.me?.draws ?? 0))
                            .font(.headline)
                            .monospacedDigit()
                        Text(GamesSoccerText.howToHeading)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(MobileTheme.label2)
                        ForEach(GamesTankDuelText.howTo, id: \.self) { line in
                            Text("· " + line)
                                .font(.footnote)
                                .foregroundStyle(MobileTheme.label2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(MobileTheme.cardPadding)
                }
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.rowSpacing)
        }
        .refreshable {
            await duel.refreshDoor(force: true)
            await duel.refreshLobby()
        }
    }

    @ViewBuilder
    private func invites(blockedBy: GamesBusyGame?) -> some View {
        let duel = store.tankDuel
        let nowMs = duel.estimatedServerNowMs
        VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
            let incoming = duel.visibleInvites
            if !incoming.isEmpty {
                SectionHeader(TankDuelText.incomingHeading)
                ForEach(incoming) { row in
                    let canAccept = blockedBy == nil && !duel.isWorking && !duel.updateRequired
                        && (store.rubyBalance.map { $0 >= row.stake } ?? true)
                    GamesTankDuelInviteRow(row: row, serverNowMs: nowMs, incoming: true, enabled: canAccept, isWorking: duel.isWorking,
                                           onPrimary: { Task { await duel.respond(matchID: row.matchId, accept: true) } },
                                           onSecondary: { Task { await duel.respond(matchID: row.matchId, accept: false) } },
                                           blockReason: duel.inviteBlockReason(row.matchId))
                }
            }
            if let out = duel.outgoing {
                SectionHeader(TankDuelText.outgoingHeading)
                GamesTankDuelInviteRow(row: out, serverNowMs: nowMs, incoming: false, enabled: !duel.isWorking, isWorking: duel.isWorking,
                                       onPrimary: {}, onSecondary: { Task { await duel.cancelChallenge() } })
            }
        }
    }

    @ViewBuilder
    private func users(blockedBy: GamesBusyGame?) -> some View {
        let duel = store.tankDuel
        let hidden = store.context.links.messages?.hiddenBlockedPeerIDs ?? []
        let users = duel.visibleUsers.filter { !hidden.contains($0.id) }
        if users.isEmpty, duel.lobbyLoadFailed {
            LoadFailureRow(TankDuelText.checkConnection, isRetrying: duel.isWorking) {
                Task { await duel.refreshLobby() }
            }
        } else if users.isEmpty {
            Text(TankDuelText.noPeople)
                .font(.footnote)
                .foregroundStyle(MobileTheme.label2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(MobileTheme.cardPadding)
        } else {
            ForEach(Array(users.enumerated()), id: \.element.id) { offset, user in
                let enabled = user.canBeChallenged && blockedBy == nil && duel.outgoing == nil && !duel.isWorking
                    && !duel.updateRequired && duel.match == nil
                GroupRow(divider: offset == users.count - 1 ? .none : .inset(MobileTheme.cardPadding + 36 + MobileTheme.space3), minHeight: 56) {
                    GamesTankDuelUserLine(
                        user: user,
                        avatar: PersonAvatar(name: user.name, colorSeed: user.id, status: user.isWorking == true ? .working : nil,
                                             url: user.avatarUrl.flatMap(URL.init(string:)), userID: user.id, size: 36,
                                             characterHint: user.character),
                        name: PersonName(user.name),
                        action: AingButton(TankDuelText.challenge, kind: enabled ? .tinted : .gray, size: .sm) {
                            challenge(user)
                        }
                        .disabled(!enabled)
                        .fixedSize())
                }
            }
        }
    }

    /// 판돈이 [0] 하나뿐이면 고르기 없이 바로 신청한다. 여럿이면 시트.
    private func challenge(_ user: TankDuelUserRow) {
        let duel = store.tankDuel
        let stakes = duel.stakes
        if stakes.count <= 1 {
            duel.selectedStake = stakes.first ?? 0
            Task { await duel.challenge(userID: user.id) }
        } else {
            stakeTarget = user
        }
    }
}

/// 받은 신청(수락 · 거절) · 보낸 신청(취소) 한 장. 얼굴은 사진(목록이다).
struct GamesTankDuelInviteRow: View {
    let row: TankDuelInviteRow
    let serverNowMs: Double
    let incoming: Bool
    let enabled: Bool
    let isWorking: Bool
    let onPrimary: () -> Void
    let onSecondary: () -> Void
    var blockReason: String? = nil

    var body: some View {
        let peer = row.peer
        let name = TankDuelText.displayName(peer?.displayName)
        InsetGroup {
            GamesTankDuelInviteLine(
                row: row, serverNowMs: serverNowMs,
                avatar: PersonAvatar(name: name, colorSeed: peer?.id ?? row.matchId,
                                     url: peer?.avatarUrl.flatMap(URL.init(string:)), userID: peer?.id, size: 40,
                                     characterHint: peer?.character),
                decline: incoming
                    ? AingButton(TankDuelText.decline, kind: .gray, size: .sm, action: onSecondary).disabled(isWorking).fixedSize()
                    : AingButton(TankDuelText.cancel, kind: .gray, size: .sm, action: onSecondary).disabled(!enabled).fixedSize(),
                accept: incoming
                    ? AingButton(TankDuelText.accept, kind: enabled ? .filled : .gray, size: .sm, action: onPrimary)
                        .disabled(!enabled).fixedSize()
                    : nil,
                blockReason: incoming ? blockReason : nil)
            .padding(.horizontal, MobileTheme.cardPadding)
            .padding(.vertical, 12)
        }
    }
}

// MARK: - 1:1 판 화면

struct GamesTankDuelMatchScreen: View {
    let store: GamesStore
    @State private var confirmingResign = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let duel = store.tankDuel
        let screen = duel.screen
        let live = screen == .countdown || screen == .playing
        let finished = duel.match?.isFinished ?? false
        GeometryReader { geo in
            ScrollView {
                TimelineView(.animation(minimumInterval: live ? nil : 0.5, paused: finished)) { context in
                    // 손가락이 쥔 이동 막대를 코어가 듣기 시작했으면(3-2-1) 다시 건넨다(준비 기다림 중 누름은 코어가 버렸다).
                    let _ = store.syncTankDuelMoves()
                    let model = GamesTankDuelMatchModel.duel(store: duel, now: duel.uptime(), myName: TankDuelText.me,
                                                             myCharacter: myCharacter)
                    Group {
                        if let model {
                            GamesTankDuelMatchColumn(
                                model: model, sprites: GamesTankArt.shared.sprites(), screenWidth: geo.size.width,
                                onMove: { store.setTankDuelMoves($0) },
                                onAim: { duel.aim(screenDirection: $0) },
                                onFire: { duel.pressFire() },
                                onMine: { duel.pressMine() },
                                onPrimary: { Task { await duel.rematch() } },
                                onSecondary: { _ = duel.leaveResult() },
                                onSlowAnswer: { duel.answerSlowLink(continuePlay: $0) })
                        }
                    }
                    .onChange(of: context.date) { _, _ in
                        if live { duel.pump(now: duel.uptime()) }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .scrollDisabled(live)
        }
        .hidesTabBar(for: .miniGamePlay)
        // 판 중(3-2-1 · 판)에는 뒤로 가기를 숨긴다 — 나가는 길은 [기권] 하나.
        .navigationBarBackButtonHidden(live)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if duel.canResign {
                    Button(TankDuelText.resign) { confirmingResign = true }
                        .foregroundStyle(MobileTheme.danger)
                        .disabled(duel.isWorking)
                }
            }
        }
        .aingCenterConfirm(isPresented: $confirmingResign) {
            AingCenterConfirm(
                title: GamesSoccerText.resignTitle,
                message: (duel.match?.stake ?? 0) > 0 ? GamesSoccerText.resignNote : TankDuelText.recordFootnote,
                confirmTitle: TankDuelText.resign,
                cancelTitle: TankDuelText.cancel,
                onConfirm: {
                    confirmingResign = false
                    Task { await duel.resign() }
                },
                onCancel: { confirmingResign = false })
        }
        // 맞힘 햅틱 — 내가 맞힐 때 · 맞을 때 한 번씩, 확정 뒤에만(코어 `pointFlash` 는 확정 걸음에서만 선다).
        .sensoryFeedback(.impact(weight: .heavy), trigger: duel.pointFlash?.tick)
        // 누름 굳음 막기: 비활성으로 가면 놓음이 안 올 수 있다.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { store.releaseTankDuelMoves() }
        }
    }

    private var myCharacter: String? {
        guard let me = store.context.links.me, me.equippedLoaded else { return nil }
        return me.equippedCharacterID
    }
}

/// 판돈 고르기 시트(축구 시트와 같은 모양).
struct GamesTankDuelStakeSheet: View {
    let store: GamesStore
    let target: TankDuelUserRow

    @Environment(\.dismiss) private var dismiss
    @State private var selected: Int?

    var body: some View {
        let duel = store.tankDuel
        let balance = store.rubyBalance
        VStack(spacing: 0) {
            SheetHeader(TankDuelText.stakeHeading, subtitle: target.name, onClose: { dismiss() })
            VStack(alignment: .leading, spacing: MobileTheme.space4) {
                HStack(spacing: 10) {
                    ForEach(duel.stakes, id: \.self) { stake in
                        let affordable = stake <= 0 || (balance.map { $0 >= stake } ?? true)
                        Button { selected = stake } label: {
                            VStack(spacing: 4) {
                                if stake <= 0 {
                                    Text(TankDuelText.noStake).font(.headline)
                                } else {
                                    HStack(spacing: 3) {
                                        RubyIcon(size: 16)
                                        Text("\(stake)").font(.title3.weight(.bold)).monospacedDigit()
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .background(RoundedRectangle(cornerRadius: MobileTheme.tileRadius, style: .continuous)
                                .fill(selected == stake ? MobileTheme.accentTint : MobileTheme.surface))
                            .overlay(RoundedRectangle(cornerRadius: MobileTheme.tileRadius, style: .continuous)
                                .strokeBorder(selected == stake ? MobileTheme.accent : .clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                        .disabled(!affordable)
                        .opacity(affordable ? 1 : 0.45)
                        .accessibilityLabel(Text(stake <= 0 ? TankDuelText.noStake : "판돈 \(stake)"))
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(MobileTheme.sideMargin)
            AingButton(TankDuelText.challenge, kind: .filled, size: .lg, fillsWidth: true) {
                guard let stake = selected else { return }
                dismiss()
                duel.selectedStake = stake
                Task { await duel.challenge(userID: target.id) }
            }
            .disabled(selected == nil || store.tankDuelEntryBlock != nil || duel.isWorking)
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.bottom, MobileTheme.space4)
        }
        .presentationDetents([.medium])
    }
}
#endif
