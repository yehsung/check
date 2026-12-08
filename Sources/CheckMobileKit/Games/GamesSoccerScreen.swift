#if os(iOS)
import CheckCore
import SwiftUI

// 아잉 박치기 축구 폰 화면(1:1 되감기 실시간 + 컴퓨터와 연습 — 계약 CONTRACT-bump-soccer.md · RULES §5.3 · 맥 68919eac 와 같은 코어 스토어).
// 로비(받은 신청 → 보낸 신청 → 대기방 → 상대 고르기 → 컴퓨터와 연습 → 내 전적 · 하는 법 → 순위) → 판(준비 · 느린 연결 · 3-2-1 · 판 · 가림막 ·
// 결과) 또는 연습 판. 상태 · 판정 · 보고 · 입력 채널은 전부 코어다. 이 파일은 손짓 · 탐색 · 시트만 한다 — 판 몸통은 `GamesSoccerStage`
// (플랫폼 없는 파일 · 맥 스위트가 그대로 굽는다). 얼굴 규칙(12-06): 로비 · 신청 줄 · 순위는 **사진**(`PersonAvatar`), 판 사람 줄은 **캐릭터**.
struct GamesSoccerScreen: View {
    let store: GamesStore
    @State private var stakeTarget: BumpSoccerDuelUserRow?

    var body: some View {
        let duel = store.bumpSoccer
        Group {
            if duel.match != nil {
                GamesSoccerDuelMatchScreen(store: store)
            } else if store.soccerPractice.isActive {
                GamesSoccerPracticeScreen(store: store)
            } else {
                lobby
            }
        }
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(GamesSoccerText.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            store.bumpSoccerScreenDidAppear()
            GamesSoccerArt.shared.refreshIfNeeded(projectURL: store.context.service.projectURL, isDemo: store.context.isDemo)
        }
        .onDisappear { store.bumpSoccerScreenDidDisappear() }
        .sheet(item: $stakeTarget) { user in
            GamesSoccerStakeSheet(store: store, target: user)
        }
    }

    // MARK: 로비

    private var lobby: some View {
        let duel = store.bumpSoccer
        let blockedBy = store.bumpSoccerEntryBlock
        let showsDuel = store.showsBumpSoccerDuel
        return ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                // 규칙 한 줄은 판 행 규칙 값에서(12-08 · 맥 머리 글과 같은 식) — 판 안 시계 · 끝 사유와 같은 숫자를 말한다.
                Text(BumpSoccerNoticeText.rulesLine(duel.match?.rules?.engineRules ?? .duel))
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label2)
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                if let notice = duel.notice {
                    InlineNotice(text: notice, kind: .info)
                }
                if showsDuel, let line = ChessPhoneText.entryBlockNotice(playing: blockedBy?.text, blocked: .bumpSoccer) {
                    InlineNotice(text: line, kind: .info)
                }
                if duel.updateRequired {
                    InlineNotice(text: BumpSoccerDuelText.updateRequired, kind: .error)
                }
                if showsDuel {
                    // 받은 신청 · 보낸 신청은 60초를 산다 — 남은 초를 1초마다 다시 쓴다.
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        invites(blockedBy: blockedBy)
                    }
                    // 1:1 대기방(맥과 같은 코어 `DuelRoomStore` — 게임 id `bump_soccer`). 시간이 흐르는 신청 바로 아래 · 사람 목록 위.
                    GamesDuelRoomsSection(store: store.context.duelRooms, game: .bumpSoccer, parentSpaced: true)
                    SectionHeader(BumpSoccerDuelText.peopleHeading)
                    InsetGroup { users(blockedBy: blockedBy) }
                }
                practiceSection
                SectionHeader(showsDuel ? BumpSoccerDuelText.recordHeading : GamesSoccerText.howToHeading)
                InsetGroup {
                    VStack(alignment: .leading, spacing: 8) {
                        if showsDuel {
                            Text(BumpSoccerDuelText.record(wins: duel.lobby?.me?.wins ?? 0, losses: duel.lobby?.me?.losses ?? 0,
                                                           draws: duel.lobby?.me?.draws ?? 0)
                                 + (duel.ranking?.me?.rank.map { " · \($0)등" } ?? ""))
                                .font(.headline)
                                .monospacedDigit()
                            Text(GamesSoccerText.howToHeading)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(MobileTheme.label2)
                        }
                        ForEach(GamesSoccerText.howTo, id: \.self) { line in
                            Text("· " + line)
                                .font(.footnote)
                                .foregroundStyle(MobileTheme.label2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(MobileTheme.cardPadding)
                }
                if showsDuel {
                    GamesSoccerRankingSection(store: store)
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

    /// 컴퓨터와 연습 — 세기 셋(하늘 셋) 고르기 + [연습 시작]. 서버 없음 · 로그아웃 · 오프라인에서도 된다(RULES §3).
    private var practiceSection: some View {
        let practice = store.soccerPractice
        let lock = store.bumpSoccer.practiceLockReason
        return VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
            SectionHeader(GamesSoccerText.practiceHeading)
            InsetGroup {
                VStack(alignment: .leading, spacing: 12) {
                    Text(BumpSoccerPracticeText.lobbyLine)
                        .font(.subheadline)
                        .foregroundStyle(MobileTheme.label2)
                    HStack(spacing: 8) {
                        ForEach(BumpSoccerPracticeLevel.allCases, id: \.self) { level in
                            let chosen = practice.level == level
                            Button { practice.choose(level) } label: {
                                VStack(spacing: 2) {
                                    Text(BumpSoccerNoticeText.levelName(level))
                                        .font(.subheadline.weight(.bold))
                                    Text(BumpSoccerPracticeText.skyName(level))
                                        .font(.caption)
                                        .foregroundStyle(MobileTheme.label2)
                                }
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(RoundedRectangle(cornerRadius: MobileTheme.tileRadius, style: .continuous)
                                    .fill(chosen ? MobileTheme.accentTint : MobileTheme.fill))
                                .overlay(RoundedRectangle(cornerRadius: MobileTheme.tileRadius, style: .continuous)
                                    .strokeBorder(chosen ? MobileTheme.accent : .clear, lineWidth: 1.5))
                                .contentShape(RoundedRectangle(cornerRadius: MobileTheme.tileRadius, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(GamesSoccerText.levelOption(level))
                            .accessibilityAddTraits(chosen ? .isSelected : [])
                        }
                    }
                    if let lock {
                        Label(lock, systemImage: "lock.fill")
                            .font(.footnote)
                            .foregroundStyle(MobileTheme.label2)
                    }
                    AingButton(GamesSoccerText.practiceStart, kind: .filled, size: .lg, fillsWidth: true) {
                        practice.start()
                    }
                    .disabled(lock != nil)
                }
                .padding(MobileTheme.cardPadding)
            }
        }
    }

    @ViewBuilder
    private func invites(blockedBy: GamesBusyGame?) -> some View {
        let duel = store.bumpSoccer
        let nowMs = duel.estimatedServerNowMs
        VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
            let incoming = duel.visibleInvites
            if !incoming.isEmpty {
                SectionHeader(BumpSoccerDuelText.incomingHeading)
                ForEach(incoming) { row in
                    let canAccept = blockedBy == nil && !duel.isWorking && !duel.updateRequired
                        && (store.rubyBalance.map { $0 >= row.stake } ?? true)
                    GamesSoccerInviteRow(row: row, serverNowMs: nowMs, incoming: true, enabled: canAccept, isWorking: duel.isWorking,
                                         onPrimary: { Task { await duel.respond(matchID: row.matchId, accept: true) } },
                                         onSecondary: { Task { await duel.respond(matchID: row.matchId, accept: false) } })
                }
            }
            if let out = duel.outgoing {
                SectionHeader(BumpSoccerDuelText.outgoingHeading)
                GamesSoccerInviteRow(row: out, serverNowMs: nowMs, incoming: false, enabled: !duel.isWorking, isWorking: duel.isWorking,
                                     onPrimary: {}, onSecondary: { Task { await duel.cancelChallenge() } })
            }
        }
    }

    @ViewBuilder
    private func users(blockedBy: GamesBusyGame?) -> some View {
        let duel = store.bumpSoccer
        let hidden = store.context.links.messages?.hiddenBlockedPeerIDs ?? []
        let users = duel.visibleUsers.filter { !hidden.contains($0.id) }
        if users.isEmpty, duel.lobbyLoadFailed {
            LoadFailureRow(BumpSoccerDuelText.checkConnection, isRetrying: duel.isWorking) {
                Task { await duel.refreshLobby() }
            }
        } else if users.isEmpty {
            Text(BumpSoccerDuelText.noPeople)
                .font(.footnote)
                .foregroundStyle(MobileTheme.label2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(MobileTheme.cardPadding)
        } else {
            ForEach(Array(users.enumerated()), id: \.element.id) { offset, user in
                let enabled = user.canBeChallenged && blockedBy == nil && duel.outgoing == nil && !duel.isWorking
                    && !duel.updateRequired && duel.match == nil
                GroupRow(divider: offset == users.count - 1 ? .none : .inset(MobileTheme.cardPadding + 36 + MobileTheme.space3), minHeight: 56) {
                    PersonAvatar(name: user.name, colorSeed: user.id, status: user.isWorking == true ? .working : nil,
                                 url: user.avatarUrl.flatMap(URL.init(string:)), userID: user.id, size: 36,
                                 characterHint: user.character)
                    VStack(alignment: .leading, spacing: 1) {
                        PersonName(user.name)
                        Text(GamesSoccerText.userStatus(user))
                            .font(MobileTheme.rowSubtitle)
                            .foregroundStyle(MobileTheme.label2)
                    }
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: 8)
                    AingButton(BumpSoccerDuelText.challenge, kind: enabled ? .tinted : .gray, size: .sm) {
                        challenge(user)
                    }
                    .disabled(!enabled)
                    .fixedSize()
                }
            }
        }
    }

    /// 판돈이 [0] 하나뿐이면(처음 여는 순서 — RULES §2.4) 고르기 없이 바로 신청한다. 여럿이면 시트.
    private func challenge(_ user: BumpSoccerDuelUserRow) {
        let duel = store.bumpSoccer
        let stakes = duel.stakes
        if stakes.count <= 1 {
            duel.selectedStake = stakes.first ?? 0
            Task { await duel.challenge(userID: user.id) }
        } else {
            stakeTarget = user
        }
    }
}

extension GamesSoccerText {
    /// 사람 줄 둘째 줄(맥 로비와 같은 순서 — 업데이트 전 · 할 수 없음 · 대결 중 · 집중 중 · 근무 중) + 기기 글자.
    static func userStatus(_ user: BumpSoccerDuelUserRow) -> String {
        let state: String? = if !(user.capable ?? false) {
            BumpSoccerDuelText.outdated
        } else if user.gameBlocked == true {
            BumpSoccerDuelText.cannotPlay
        } else if user.inMatch == true {
            BumpSoccerDuelText.inMatch
        } else if user.focusMode == true {
            BumpSoccerDuelText.focused
        } else if user.isWorking == true {
            BumpSoccerDuelText.working
        } else {
            nil
        }
        return [device(user.platform), state].compactMap { $0 }.joined(separator: " · ")
    }
}

/// 받은 신청(수락 · 거절) · 보낸 신청(취소) 한 장. 얼굴은 사진(목록이다).
struct GamesSoccerInviteRow: View {
    let row: BumpSoccerDuelInviteRow
    let serverNowMs: Double
    let incoming: Bool
    let enabled: Bool
    let isWorking: Bool
    let onPrimary: () -> Void
    let onSecondary: () -> Void

    var body: some View {
        let peer = row.peer
        let name = BumpSoccerDuelText.displayName(peer?.displayName)
        let left = Int(((row.expiresAtMs ?? serverNowMs) - serverNowMs) / 1000)
        InsetGroup {
            HStack(spacing: MobileTheme.space3) {
                PersonAvatar(name: name, colorSeed: peer?.id ?? row.matchId,
                             url: peer?.avatarUrl.flatMap(URL.init(string:)), userID: peer?.id, size: 40,
                             characterHint: peer?.character)
                VStack(alignment: .leading, spacing: 2) {
                    Text(GamesSoccerText.nameWithDevice(name, platform: peer?.platform))
                        .font(MobileTheme.rowTitle)
                        .foregroundStyle(MobileTheme.label)
                        .lineLimit(1)
                    Text(GamesSoccerText.inviteLine(stake: row.stake, secondsLeft: left))
                        .font(MobileTheme.rowSubtitle)
                        .monospacedDigit()
                        .foregroundStyle(MobileTheme.label2)
                }
                Spacer(minLength: 6)
                if incoming {
                    AingButton(BumpSoccerDuelText.decline, kind: .gray, size: .sm, action: onSecondary)
                        .disabled(isWorking)
                        .fixedSize()
                    AingButton(BumpSoccerDuelText.accept, kind: enabled ? .filled : .gray, size: .sm, action: onPrimary)
                        .disabled(!enabled)
                        .fixedSize()
                } else {
                    AingButton(BumpSoccerDuelText.cancel, kind: .gray, size: .sm, action: onSecondary)
                        .disabled(!enabled)
                        .fixedSize()
                }
            }
            .padding(.horizontal, MobileTheme.cardPadding)
            .padding(.vertical, 12)
        }
    }
}

// MARK: - 1:1 판 화면

struct GamesSoccerDuelMatchScreen: View {
    let store: GamesStore
    @State private var confirmingResign = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let duel = store.bumpSoccer
        let screen = duel.screen
        let live = screen == .countdown || screen == .playing
        let finished = duel.match?.isFinished ?? false
        let backdrop = duel.match?.backdrop ?? .dusk
        GeometryReader { geo in
            ScrollView {
                TimelineView(.animation(minimumInterval: live ? nil : 0.5, paused: finished)) { context in
                    // 손가락이 쥔 ◀ ▶ 를 코어가 듣기 시작했으면(3-2-1) 다시 건넨다(준비 기다림 중 누름은 코어가 버렸다).
                    let _ = store.syncSoccerButtons()
                    let model = GamesSoccerMatchModel.duel(store: duel, now: duel.uptime(), myName: myName, myCharacter: myCharacter)
                    Group {
                        if let model {
                            GamesSoccerMatchColumn(
                                model: model, sprites: GamesSoccerArt.shared.sprites(for: backdrop), players: GamesSoccerFaces.players(),
                                screenWidth: geo.size.width,
                                onButton: { button, pressed in store.setSoccerButton(button, pressed: pressed) },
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
        // 판 중(3-2-1 · 판)에는 뒤로 가기를 숨긴다 — 나가는 길은 [기권] 하나(손가락으로 밀다 나가면 자리 비움이 된다 · RULES §2.6).
        .navigationBarBackButtonHidden(live)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // 기권은 코어 `canResign` 하나로 선다 — 끝난 판 · 다른 기기 판 · **내 최종 보고 뒤**(이 실행이 냈든 앞 실행이 냈든 —
                // 서버 `me.final_sent`)에는 단추 자체가 없다(계약 §6-9 '결과를 기다리는 중만 보인다 · 기권 단추 없음' · K4).
                if duel.canResign {
                    Button(BumpSoccerDuelText.resign) { confirmingResign = true }
                        .foregroundStyle(MobileTheme.danger)
                        .disabled(duel.isWorking)
                }
            }
        }
        // 확인은 **불투명 시트**(`.confirmationDialog` 는 iOS 26 에서 말풍선으로 떠 단추를 가린 선례 — RULES §2.6).
        .sheet(isPresented: $confirmingResign) {
            GamesSoccerResignSheet(stake: duel.match?.stake ?? 0) {
                confirmingResign = false
                Task { await duel.resign() }
            } onCancel: {
                confirmingResign = false
            }
        }
        // 골 햅틱 — 넣을 때 · 먹을 때 한 번씩, **확정 뒤에만**(코어 `goalFlash` 는 확정 걸음에서만 선다).
        .sensoryFeedback(.impact(weight: .heavy), trigger: duel.goalFlash?.tick)
        // 누름 굳음 막기: 비활성(전화 · 제어 센터 · 앱 전환기)으로 가면 놓음이 안 올 수 있다(앱 모델 `sceneWillResignActive` 와 짝).
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { store.releaseSoccerButtons() }
        }
    }

    private var myCharacter: String? {
        guard let me = store.context.links.me, me.equippedLoaded else { return nil }
        return me.equippedCharacterID
    }

    private var myName: String { BumpSoccerDuelText.me }
}

/// 기권 확인(불투명 시트).
struct GamesSoccerResignSheet: View {
    let stake: Int
    let onResign: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MobileTheme.space4) {
            Text(GamesSoccerText.resignTitle)
                .font(.title3.weight(.bold))
                .foregroundStyle(MobileTheme.label)
                .fixedSize(horizontal: false, vertical: true)
            Text(stake > 0 ? GamesSoccerText.resignNote : BumpSoccerDuelText.recordFootnote)
                .font(.subheadline)
                .foregroundStyle(MobileTheme.label2)
            Spacer(minLength: 0)
            AingButton(BumpSoccerDuelText.resign, kind: .destructive, size: .lg, fillsWidth: true, action: onResign)
            AingButton(BumpSoccerDuelText.cancel, kind: .gray, size: .lg, fillsWidth: true, action: onCancel)
        }
        .padding(MobileTheme.sideMargin)
        .presentationDetents([.height(280)])
        .presentationBackground(MobileTheme.background)
    }
}

// MARK: - 연습 판 화면

struct GamesSoccerPracticeScreen: View {
    let store: GamesStore
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let practice = store.soccerPractice
        let backdrop = practice.run.map { BumpSoccerBackdrop.practice($0.level) } ?? .dusk
        GeometryReader { geo in
            ScrollView {
                TimelineView(.animation(paused: !practice.runsFrameLoop)) { context in
                    Group {
                        if let model = GamesSoccerMatchModel.practice(practice, players: GamesSoccerFaces.players(),
                                                                      myName: BumpSoccerDuelText.me, myCharacter: myCharacter) {
                            GamesSoccerMatchColumn(
                                model: model, sprites: GamesSoccerArt.shared.sprites(for: backdrop), players: GamesSoccerFaces.players(),
                                screenWidth: geo.size.width,
                                onButton: { button, pressed in store.setSoccerButton(button, pressed: pressed) },
                                onPrimary: { practice.again() },
                                onSecondary: { practice.toLobby() },
                                onQuit: { practice.quit() },
                                onResume: { practice.resume() })
                        }
                    }
                    .onChange(of: context.date) { _, date in practice.frame(at: date) }
                }
                .frame(maxWidth: .infinity)
            }
            .scrollDisabled(practice.runsFrameLoop)
        }
        .hidesTabBar(for: .miniGamePlay)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if practice.phase != .finished {
                    Button(practice.phase == .paused ? BumpSoccerPracticeText.resume : GamesSoccerText.pause) {
                        practice.togglePause()
                    }
                }
            }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: practice.goalSerial)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                store.releaseSoccerButtons()
                practice.pause()
            }
        }
    }

    private var myCharacter: String? {
        guard let me = store.context.links.me, me.equippedLoaded else { return nil }
        return me.equippedCharacterID
    }
}

// MARK: - 판돈 시트 · 순위

/// 판돈 고르기(서버 값 — 켜진 뒤 [0, 3, 5, 10]) → 신청. 잔액이 모자라는 칸은 흐리다(서버도 막는다).
struct GamesSoccerStakeSheet: View {
    let store: GamesStore
    let target: BumpSoccerDuelUserRow

    @Environment(\.dismiss) private var dismiss
    @State private var selected: Int?

    var body: some View {
        let duel = store.bumpSoccer
        let balance = store.rubyBalance
        VStack(spacing: 0) {
            SheetHeader(BumpSoccerDuelText.stakeHeading, subtitle: target.name, onClose: { dismiss() })
            VStack(alignment: .leading, spacing: MobileTheme.space4) {
                HStack(spacing: 10) {
                    ForEach(duel.stakes, id: \.self) { stake in
                        let affordable = stake <= 0 || (balance.map { $0 >= stake } ?? true)
                        Button { selected = stake } label: {
                            VStack(spacing: 4) {
                                if stake <= 0 {
                                    Text(BumpSoccerDuelText.noStake).font(.headline)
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
                        .accessibilityLabel(Text(stake <= 0 ? BumpSoccerDuelText.noStake : "판돈 \(stake)"))
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(MobileTheme.sideMargin)
            AingButton(BumpSoccerDuelText.challenge, kind: .filled, size: .lg, fillsWidth: true) {
                guard let stake = selected else { return }
                dismiss()
                duel.selectedStake = stake
                Task { await duel.challenge(userID: target.id) }
            }
            .disabled(selected == nil || store.bumpSoccerEntryBlock != nil || duel.isWorking)
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.bottom, MobileTheme.space4)
        }
        .presentationDetents([.medium])
    }
}

/// 순위(승점) — 맥과 같은 서버(`bump_soccer_ranking`). 얼굴은 사진(목록이다).
struct GamesSoccerRankingSection: View {
    let store: GamesStore

    var body: some View {
        let duel = store.bumpSoccer
        VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
            SectionHeader(BumpSoccerDuelText.rankingHeading)
            InsetGroup {
                let rows = Array((duel.ranking?.rows ?? []).prefix(20))
                if rows.isEmpty {
                    Text(GamesSoccerText.noRanking)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(MobileTheme.cardPadding)
                } else {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { offset, entry in
                        let name = BumpSoccerDuelText.displayName(entry.displayName)
                        GroupRow(divider: offset == rows.count - 1 ? .none : .inset(MobileTheme.cardPadding + 28 + MobileTheme.space3),
                                 minHeight: 48) {
                            Text("\(entry.rank)")
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(MobileTheme.label2)
                                .frame(width: 22, alignment: .leading)
                            PersonAvatar(name: name, colorSeed: entry.id, url: entry.avatarUrl.flatMap(URL.init(string:)),
                                         userID: entry.id, size: 28, characterHint: entry.character)
                            PersonName(name)
                            Spacer(minLength: 6)
                            Text(GamesSoccerText.rankingLine(wins: entry.wins, losses: entry.losses, draws: entry.draws,
                                                             points: entry.points))
                                .font(MobileTheme.rowSubtitle)
                                .monospacedDigit()
                                .foregroundStyle(MobileTheme.label2)
                        }
                    }
                }
            }
        }
        .task { await store.bumpSoccer.loadRanking() }
    }
}
#endif
