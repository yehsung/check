import CheckCore
import SwiftUI

// MARK: - 설정 [원격 기계 연결] — 행(설정 본문) + 쪽(설정 창 본문 자리)
//
// 맥 0.4.5: AI 칸의 입구 줄 하나 + 그 줄을 누르면 AI 칸 자리에 서는 하위 화면(`showsRemoteScannerInSettings`).
// 연결 코드는 이 화면을 떠나면 지운다(closeRemoteScannerSettings).

struct RemoteScannerSettingsEntryRow: View {
    let store: WorkTimerStore

    var body: some View {
        Button {
            store.openRemoteScannerSettings()
        } label: {
            HStack(alignment: .center, spacing: 10) {
                SettingsRowLabel(title: SettingsPaneCopy.remote)
                Spacer(minLength: 8)
                if store.remoteScannerLoaded {
                    Text(SettingsPaneCopy.remoteCount(store.remoteScannerDevices.count))
                        .font(.system(size: 12.5))
                        .foregroundStyle(SettingsLook.secondaryText)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(SettingsLook.secondaryText)
                    .accessibilityHidden(true)
            }
            .settingsRow()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel(RemoteScannerText.entryTitle)
        .accessibilityHint(RemoteScannerText.entryDetail)
        // 대수를 보이려고 목록을 한 번 받는다(로그인한 사람만 · 이미 받았으면 그대로).
        .task { store.loadRemoteScannerDevices() }
    }
}

/// 목록 상태(순수). 빈 목록과 로드 전·실패를 가른다(차단 목록과 같은 규약).
enum RemoteScannerPageState: Equatable {
    case loading, failed, empty, list

    static func of(loaded: Bool, loading: Bool, failed: Bool, count: Int) -> RemoteScannerPageState {
        if count > 0 { return .list }
        if failed { return .failed }
        if !loaded || loading { return .loading }
        return .empty
    }
}

/// AI 칸 › 다른 기기 · 서버 연결(맥 0.4.5 하위 화면). 목차는 그대로, AI 칸 자리에 선다. ‹ 로 AI 칸에 돌아간다.
struct CheckRemoteScannerSettingsPage: View {
    let store: WorkTimerStore
    var now: () -> Date = { Date() }

    @State private var confirmingDeviceID: String?

    private var state: RemoteScannerPageState {
        RemoteScannerPageState.of(
            loaded: store.remoteScannerLoaded, loading: store.remoteScannerLoading,
            failed: store.remoteScannerFailed, count: store.remoteScannerDevices.count
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSubpageHeader(title: SettingsPaneCopy.remote, backHelp: SettingsPane.ai.title) {
                store.closeRemoteScannerSettings()
            }
            Text(SettingsPaneCopy.remoteLede)
                .font(.system(size: 12))
                .foregroundStyle(SettingsLook.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHint(RemoteScannerText.lede)
                .padding(.top, 8)

            SettingsGroup { commandCard.padding(12) }
                .padding(.top, SettingsLook.groupGap)

            if let notice = store.remoteScannerNotice {
                Text(notice)
                    .font(SettingsLook.smallFont)
                    .foregroundStyle(SettingsLook.error)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            if store.remoteScannerServerNotReady {
                Text(RemoteScannerText.serverNotReady)
                    .font(SettingsLook.smallFont)
                    .foregroundStyle(SettingsLook.warn)
                    .padding(.top, 8)
            }

            SettingsGroupHeader(title: RemoteScannerText.listTitle)
                .padding(.top, 16)
            SettingsGroup { listContent }

            Text(RemoteScannerText.thisMacNote + " " + RemoteScannerText.windowsLater)
                .font(SettingsLook.smallFont)
                .foregroundStyle(SettingsLook.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var commandCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let code = store.remoteScannerLinkCode {
                Text(code.command)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(SettingsLook.primaryText)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.34), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                HStack(spacing: 10) {
                    Text(RemoteScannerText.commandHelp + " " + RemoteScannerText.expiry(code.expiresAt, now: now()))
                        .font(SettingsLook.smallFont)
                        .foregroundStyle(SettingsLook.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    SettingsPillButton(title: RemoteScannerText.copy) { store.copyRemoteScannerCommand() }
                }
            } else {
                HStack(spacing: 10) {
                    Text(RemoteScannerText.commandHelp)
                        .font(SettingsLook.smallFont)
                        .foregroundStyle(SettingsLook.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    SettingsFilledButton(
                        title: store.remoteScannerMakingCode ? RemoteScannerText.makingCommand : RemoteScannerText.makeCommand,
                        enabled: !store.remoteScannerMakingCode && !store.remoteScannerServerNotReady
                    ) {
                        store.makeRemoteScannerLinkCode()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var listContent: some View {
        switch state {
        case .loading:
            Text("불러오는 중…")
                .font(SettingsLook.smallFont)
                .foregroundStyle(SettingsLook.secondaryText)
                .frame(maxWidth: .infinity, minHeight: SettingsLook.rowHeight)
        case .failed:
            HStack(spacing: 10) {
                Text(RemoteScannerText.failed)
                    .font(SettingsLook.rowFont)
                    .foregroundStyle(SettingsLook.primaryText)
                Spacer(minLength: 8)
                SettingsPillButton(title: "다시 시도") { store.loadRemoteScannerDevices(force: true) }
            }
            .settingsRow()
        case .empty:
            Text(RemoteScannerText.empty)
                .font(SettingsLook.smallFont)
                .foregroundStyle(SettingsLook.secondaryText)
                .frame(maxWidth: .infinity, minHeight: SettingsLook.rowHeight)
        case .list:
            VStack(spacing: 0) {
                ForEach(Array(store.remoteScannerDevices.enumerated()), id: \.element.id) { index, device in
                    if index > 0 { SettingsHairline() }
                    deviceRow(device)
                }
            }
        }
    }

    private func deviceRow(_ device: ScannerDevice) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: device.os.hasPrefix("linux") ? "server.rack" : "desktopcomputer")
                .font(.system(size: 14))
                .foregroundStyle(SettingsLook.secondaryText)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(device.name)
                    .font(SettingsLook.rowFont)
                    .foregroundStyle(SettingsLook.primaryText)
                    .lineLimit(1)
                Text("\(device.kindLabel) · \(RemoteScannerText.lastSeen(device, now: now())) · 이번 달 \(TokenNumberFormatter.compactKorean(device.monthTotal))")
                    .font(SettingsLook.smallFont)
                    .foregroundStyle(SettingsLook.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if store.revokingScannerDeviceIDs.contains(device.id) {
                Text("끊는 중…")
                    .font(SettingsLook.smallFont)
                    .foregroundStyle(SettingsLook.secondaryText)
            } else if confirmingDeviceID == device.id {
                SettingsFilledButton(title: RemoteScannerText.revokeConfirm, fill: SettingsLook.dangerFill, textColor: .white) {
                    confirmingDeviceID = nil
                    store.revokeRemoteScanner(device.id)
                }
            } else {
                SettingsPillButton(title: RemoteScannerText.revoke) { confirmingDeviceID = device.id }
            }
        }
        .settingsRow(vertical: 6)
    }
}

