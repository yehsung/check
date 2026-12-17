import AppKit
import CheckCore
import SwiftUI

// MARK: - 옛 판 막기 화면 (그룹 개편 맥 M5 — 계약 판 1 §7-2)
//
// 막혔으면(WorkTimerStoreBootstrap — 서버가 이 판을 426 으로 거절 중 · 또는 내 판 < min_build) 팝오버 **전체**가 이 화면
// 하나다(`UpdateGatedMenuContent`). 레일 · 패널 · 설정 문이 없으니 다른 화면으로 못 간다. 로그아웃 단추도 없다 — 막기는
// 로그아웃이 아니다(업데이트한 판이 같은 로그인으로 이어 쓴다).
//
// 본보기: AppStoreEditionRetirement.swift(물러남 창) — 문구는 순수 값 enum 한 곳(시험이 글자 그대로 되묻는다), 본문 뷰는
// 창 없이 그릴 수 있게(ImageRenderer) 바깥 효과를 주입으로 받는다.
//
// [업데이트]는 **기존 흐름 그대로**다 — 새 버전 배너(CheckMenuView `UpdateBanner`)와 같은 `UpdateRunner.runUpgrade()`
// (brew 가 이 번들을 관리하면 `brew upgrade --cask`, 직접 깔렸으면 새 DMG 를 받아 번들 교체 · 둘 다 앱을 끄고 새로 켠다),
// 같은 폴백(brew = 명령 복사 · 직접 설치 = 받을 곳 열기), 같은 안내 문장 규칙(`UpdateRequiredText.fallbackHint`).
// 맥 앱스토어 판(CHECK_MAS)에는 자가 업데이트가 없어 문구와 [앱 끄기]만 그린다(UpdateRunner 가 컴파일되지 않는다).

/// 막기 화면의 문구 한 벌(순수 값 — 시험이 글자 그대로 되묻는다). 영어 낱말 · 내부 용어(빌드 · 걸쇠 · 서버)를 쓰지 않는다.
enum UpdateRequiredText {
    static let title = "새 버전으로 업데이트해야 써요"
    /// 막혀도 잃는 것이 없다는 한 줄(로그아웃 안 함 · 대기열 남김과 같은 약속). '팀'·'그룹' 어느 쪽도 쓰지 않는다 — 켜는 날 전후 둘 다 맞게.
    /// 맥 셋째 판(인계 §6 decl-20): 안심 두 줄을 한 줄로.
    static let keepsData = "기록과 루비는 그대로예요"

    /// 본문 첫 줄을 그리는가(맥 셋째 판 decl-20). 기본 문구('메뉴에서 …')는 제목과 같은 말이라 뺀다 — 서버가 따로 준 말만 그린다.
    /// 앱스토어 판은 [업데이트] 단추가 없어 그 문구가 할 일을 말하는 유일한 줄이라 늘 그린다.
    static func showsMessage(for block: UpdateBlock) -> Bool {
        #if CHECK_MAS
        return true
        #else
        guard let server = block.serverMessage?.trimmingCharacters(in: .whitespacesAndNewlines), !server.isEmpty else { return false }
        return server != UpdateGate.defaultMessage(for: .macos)
        #endif
    }

    /// [업데이트] 단추 말풍선 — 버전 번호는 이리로 왔다(decl-20). 판 이름이 없으면 nil.
    static func updateHelp(_ latestVersion: String?) -> String? {
        versionLine(latestVersion)
    }
    static let update = "업데이트"
    static let updating = "업데이트 중…"
    static let quit = "앱 끄기"

    /// 본문 첫 줄: 서버가 준 문구(426 본문 message — 계약 ◇33), 없으면 이 기기의 기본 문구(서버 문구와 같은 글자).
    static func message(for block: UpdateBlock) -> String {
        block.serverMessage ?? UpdateGate.defaultMessage(for: .macos)
    }

    /// '새 버전 0.4.0'. 서버가 판 이름을 안 줬으면 nil(줄을 그리지 않는다). 앞의 'v' 는 뗀다(영어 낱말 금지 — 숫자만).
    static func versionLine(_ latestVersion: String?) -> String? {
        guard var version = latestVersion?.trimmingCharacters(in: .whitespacesAndNewlines), !version.isEmpty else { return nil }
        if version.first == "v" || version.first == "V" { version.removeFirst() }
        guard !version.isEmpty else { return nil }
        return "새 버전 \(version)"
    }

    #if !CHECK_MAS
    /// [직접 받기 · 명령 복사]를 세우는가 — 업데이트가 실패했을 때만(맥 셋째 판 decl-20).
    @MainActor
    static func showsFallback(_ runner: UpdateRunner) -> Bool {
        runner.status == .unavailable || runner.status == .failed
    }

    /// 실행 실패 · 못 찾음일 때만 띄우는 안내(정상 경로는 단추만). **새 버전 배너(`UpdateBanner.fallbackHint`)와 같은 갈래**다 —
    /// 사유마다 할 일이 다르다(그 주석 참고). 문장도 같되 영어 낱말 · 내부 용어 둘만 바꿨다('brew' → '업데이트 도구', '빌드' → '판').
    @MainActor
    static func fallbackHint(_ runner: UpdateRunner) -> String? {
        switch runner.status {
        case .unavailable:
            switch runner.installSource {
            case .brew: return "업데이트 도구를 찾지 못했어요 — 아래 명령을 복사해 실행해 주세요"
            case .standalone:
                if runner.isRunningFromReadOnlyLocation {
                    return "앱이 디스크 이미지에서 실행 중이에요 — 먼저 응용 프로그램 폴더로 옮겨 주세요"
                }
                if !runner.canReplaceBundle {
                    return "이 앱을 바꿀 권한이 없어요 — 아래에서 새 버전을 받아 덮어써 주세요"
                }
                return "이 판은 스스로 업데이트할 수 없어요 — 아래에서 새 버전을 받아 주세요"
            }
        case .failed:
            if let step = runner.progress.failedStep, let message = UpdateProgress.userMessage(forFailedStep: step) {
                return message
            }
            switch runner.installSource {
            case .brew: return "업데이트가 진행되지 않았어요 — 아래 명령을 복사해 실행하세요"
            case .standalone: return "업데이트가 진행되지 않았어요 — 아래에서 새 버전을 받아 덮어써 주세요"
            }
        case .idle, .running:
            return nil
        }
    }
    #endif
}

/// 막기 화면 본문(팝오버 전체). 창 없이도 그릴 수 있어(`ImageRenderer`) 시험이 그림으로 남긴다.
struct CheckUpdateRequiredView: View {
    let block: UpdateBlock
    /// [앱 끄기]. 기본은 평소 종료(근무 중이면 퇴근 정리 — 막힌 동안 그 기록은 대기열에 남는다).
    let onQuit: () -> Void
    #if !CHECK_MAS
    // runner 는 이 화면이 소유한다(새 버전 배너와 같은 규약). 시험은 파일 · 스폰을 주입한 runner 를 넘긴다.
    @State private var runner: UpdateRunner
    @State private var copied = false
    #endif

    /// 로그인 · 무소속 화면과 같은 팝오버 폭.
    static let width: CGFloat = CheckMenuView.compactWindowWidth

    #if !CHECK_MAS
    init(block: UpdateBlock, runner: UpdateRunner = UpdateRunner(),
         onQuit: @escaping () -> Void = { AppTerminationRequest.terminate() }) {
        self.block = block
        self.onQuit = onQuit
        _runner = State(initialValue: runner)
    }
    #else
    init(block: UpdateBlock, onQuit: @escaping () -> Void = { AppTerminationRequest.terminate() }) {
        self.block = block
        self.onQuit = onQuit
    }
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(CheckTheme.accent)
                Text(UpdateRequiredText.title)
                    .font(.headline)
                    .foregroundStyle(CheckTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // 맥 셋째 판(decl-20): 제목 + 안심 한 줄 + [업데이트]. '메뉴에서 …' 줄은 제목과 같은 말이라 서버가 따로 준 말일 때만,
            // 버전 번호는 [업데이트] 말풍선으로.
            if UpdateRequiredText.showsMessage(for: block) {
                Text(UpdateRequiredText.message(for: block))
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(UpdateRequiredText.keepsData)
                .font(.caption)
                .foregroundStyle(CheckTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            #if !CHECK_MAS
            updateButtons
            // [직접 받기]와 실패 안내는 업데이트가 실패했을 때만(decl-20) — 정상 경로는 단추 하나.
            if let hint = UpdateRequiredText.fallbackHint(runner) {
                Text(hint)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            #endif
            HStack {
                Spacer(minLength: 0)
                Button(UpdateRequiredText.quit, action: onQuit)
                    .buttonStyle(.plain)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
            }
        }
        .padding(16)
        .frame(width: Self.width, alignment: .topLeading)
        .background(CheckTheme.background)
        .foregroundStyle(CheckTheme.primaryText)
    }

    #if !CHECK_MAS
    /// [업데이트](원클릭 — 새 버전 배너와 같은 `runUpgrade`) + 폴백(brew = 명령 복사 · 직접 설치 = 받을 곳 열기).
    private var updateButtons: some View {
        VStack(spacing: 8) {
            Button {
                copied = false
                runner.runUpgrade()
            } label: {
                Text(runner.status == .running
                     ? (runner.progress.stage?.userText ?? UpdateRequiredText.updating)
                     : UpdateRequiredText.update)
                    .font(.callout.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
                    .background(RoundedRectangle(cornerRadius: 9).fill(CheckTheme.accent))
                    .opacity(runner.status == .running ? 0.7 : 1)
            }
            .buttonStyle(.plain)
            .disabled(runner.status == .running)
            .keyboardShortcut(.defaultAction)
            .checkTooltip(UpdateRequiredText.updateHelp(block.latestVersion) ?? "")

            if showsFallback {
            Button {
                switch runner.installSource {
                case .brew:
                    CheckPasteboard.copy(UpdateRunner.copyCommand)
                    copied = true
                case .standalone:
                    if let url = URL(string: UpdateRunner.dmgURL) { NSWorkspace.shared.open(url) }
                }
            } label: {
                Label(fallbackTitle, systemImage: fallbackIcon)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(CheckTheme.accent)
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(CheckTheme.accent.opacity(0.14))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.accent.opacity(0.35), lineWidth: 1))
                    )
            }
            .buttonStyle(.plain)
            }
        }
    }

    /// [직접 받기 · 명령 복사]는 업데이트가 실패했을 때만(맥 셋째 판 decl-20 — 실행 실패 · 못 찾음). 실패 안내 줄과 같은 판정이다.
    private var showsFallback: Bool {
        UpdateRequiredText.showsFallback(runner)
    }

    private var fallbackTitle: String {
        switch runner.installSource {
        case .brew: return copied ? "복사됨" : "명령 복사"
        case .standalone: return "직접 받기"
        }
    }

    private var fallbackIcon: String {
        switch runner.installSource {
        case .brew: return copied ? "checkmark" : "doc.on.doc"
        case .standalone: return "arrow.down.circle"
        }
    }
    #endif
}

/// 팝오버 본문 문지기 — 막혔으면 막기 화면 **하나만**, 아니면 평소 본문(`CheckMenuView`). 두 판의 `MenuBarExtra` 가 같은
/// 본문(`CheckApp.menuContent`)을 쓰므로 여기 한 곳으로 둘 다 막힌다. 팝오버가 뜰 때마다 '앞으로 옴'으로 부트를 다시 묻는다(1분 하한).
struct UpdateGatedMenuContent<Content: View>: View {
    let store: WorkTimerStore
    @ViewBuilder let content: () -> Content

    var body: some View {
        if let block = store.updateGate.block {
            CheckUpdateRequiredView(block: block)
                .onAppear { store.requestClientGateRefresh(.foreground) }
        } else if store.showsGroupConsentCover {
            // 기존 사용자 나이 · 약관 한 번 확인(그룹 모드에서만 · 대결 판이 흐르면 끝난 뒤) — 팝오버 전체를 덮는 닫을 수 없는 화면.
            // 막기와 같은 자리라 레일 · 패널 · 설정으로 비켜 가지 못한다(CheckGroupConsentCover.swift).
            CheckGroupConsentCover(store: store)
                .onAppear { store.requestClientGateRefresh(.foreground) }
        } else {
            content()
                .onAppear { store.requestClientGateRefresh(.foreground) }
        }
    }
}
