import Observation
import SwiftUI
import CheckCore

// MARK: - Switch (커스텀 토글)
//
// 왜 macOS 기본 스위치를 쓰지 않는가.
// 기본 스위치는 시스템 강조색(대개 파랑) 알약 하나다 — 어느 앱에나 있는 얼굴이라, 설정 창만
// "다른 앱에서 오려 붙인 화면"처럼 보인다. 이 앱은 이미 진행 게이지·주간 목표 바에 초록→파랑
// 그라디언트(CheckTheme.gaugeGradient)를 쓴다. 켜짐 트랙에 **같은 그라디언트**를 깔면
// 설정 창이 앱의 일부로 읽히고, "켜짐 = 이 앱에서 초록→파랑으로 차오르는 것"이라는 기존 문법과도 붙는다.
//
// 색 근거(전부 CheckTheme 토큰):
//  - 꺼짐 트랙: trackFill(검정 28%) + border(흰색 14%) 미세 스트로크. 게이지의 '빈 트랙'과 같은 재질이라
//    화면 안에서 스위치가 처음 보는 물건이 아니다.
//  - 켜짐 트랙: gaugeGradient(초록 → 파랑, 가로). 손잡이가 도착하는 오른쪽 끝이 파랑(accent)이라
//    켜짐 상태의 글로우도 accent 로 맞춘다 — 그라디언트 자체엔 그림자 색을 줄 수 없으니 도착점 색을 쓴다.
//  - 손잡이: 흰색 계열(꺼짐 0.90→0.76, 켜짐 1.0→0.90 세로 그라디언트). 켜질 때 살짝 '불이 들어온다'.

/// 스위치의 **그림 전부**. ToggleStyle/ButtonStyle 안이 아니라 값만 받는 순수 뷰로 떼어 둔 이유가 있다:
/// 눌림 상태(`isPressed`)는 ButtonStyle 안에서만 알 수 있어서, 그림을 그 안에 묻으면 '눌린 스위치'를
/// ImageRenderer 로 그려 볼 방법이 사라진다. 꺼짐/켜짐/눌림 세 상태를 전부 픽셀로 검증하려면
/// 그림이 바깥에서 **값으로** 만들어져야 한다(이 저장소의 렌더 검증 관례).
struct CheckSwitchTrack: View {
    let isOn: Bool
    /// 마우스를 누르고 있는 동안 true. 손잡이가 진행 방향으로 살짝 늘어난다.
    var isPressed: Bool = false
    /// 시스템 '동작 줄이기'. true 면 스프링 없이 즉시 전환한다(호출부가 환경값을 읽어 넘긴다 —
    /// 스타일 구조체 안에서 @Environment 를 읽는 대신 값으로 받아야 렌더 스냅샷이 두 모드를 다 그릴 수 있다).
    var reduceMotion: Bool = false

    static let width: CGFloat = 44
    static let height: CGFloat = 26
    static let knobSize: CGFloat = 22
    static let inset: CGFloat = 2
    /// 손잡이가 실제로 미끄러지는 거리(pt). 렌더 검증이 "꺼짐/켜짐의 손잡이 위치가 다른가"를 이 값으로 잰다.
    static var travel: CGFloat { width - knobSize - inset * 2 }

    /// 0 = 꺼짐, 1 = 켜짐. 손잡이 위치와 트랙 색이 **같은 값**에서 나오는 것이 요점이다 —
    /// 둘을 따로 애니메이션하면 미끄러짐과 색 변화가 어긋나 싸구려로 보인다.
    private var progress: CGFloat { isOn ? 1 : 0 }

    var body: some View {
        ZStack(alignment: .leading) {
            // 꺼짐 트랙은 항상 깔려 있고, 켜짐 그라디언트가 그 위에서 페이드인한다.
            // (SwiftUI 는 Color → LinearGradient 를 보간하지 못한다. 두 겹 크로스페이드가 유일하게
            //  정직한 방법이고, 같은 트랜잭션 안이라 손잡이 이동과 정확히 같은 커브를 탄다.)
            Capsule()
                .fill(CheckTheme.trackFill)
                .overlay(Capsule().strokeBorder(CheckTheme.border, lineWidth: 1))
            Capsule()
                .fill(CheckTheme.gaugeGradient)
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
                // 켜짐 글로우. 근무 알약(WorkTogglePill)이 쓰는 것과 같은 문법 — 상태색 후광.
                .shadow(color: CheckTheme.accent.opacity(0.34), radius: 6, y: 1)
                .opacity(progress)
            knob
                .padding(.leading, Self.inset)
                .offset(x: progress * Self.travel)
        }
        .frame(width: Self.width, height: Self.height)
        // 트랙 색(opacity)과 손잡이 위치(offset)가 이 한 줄 아래에 함께 있어 같은 스프링을 탄다.
        .animation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.70), value: isOn)
        // 눌림은 더 짧고 더 단단한 스프링 — 손끝에 붙는 반응이지 이동이 아니다.
        .animation(reduceMotion ? nil : .spring(response: 0.17, dampingFraction: 0.80), value: isPressed)
    }

    private var knob: some View {
        ZStack {
            Circle().fill(
                LinearGradient(
                    colors: [Color(white: 0.90), Color(white: 0.76)],
                    startPoint: .top, endPoint: .bottom
                )
            )
            Circle().fill(
                LinearGradient(
                    colors: [Color(white: 1.0), Color(white: 0.90)],
                    startPoint: .top, endPoint: .bottom
                )
            )
            .opacity(progress)
        }
        .frame(width: Self.knobSize, height: Self.knobSize)
        .shadow(color: .black.opacity(0.38), radius: 2.5, y: 1)
        // 누르면 진행 방향으로만 늘어난다(꺼짐이면 왼쪽 고정→오른쪽으로, 켜짐이면 반대).
        // 앵커를 고정하지 않으면 손잡이가 트랙 밖으로 삐져나온다.
        // 배율은 4배 확대 렌더로 눈금을 맞췄다: 1.10 은 확대해서 보면 계란처럼 읽히고, 1.08/0.95 는
        // 실제 크기(22pt)에서 '눌렸다'만 전하고 지나간다.
        .scaleEffect(
            x: isPressed ? 1.08 : 1.0,
            y: isPressed ? 0.95 : 1.0,
            anchor: isOn ? .trailing : .leading
        )
    }
}

/// 스위치의 버튼 껍데기. 그림은 `CheckSwitchTrack` 이 다 그리고, 여기서는 눌림/호버만 얹는다.
/// hover 를 위해 @State 가 필요한데 ButtonStyle 자체는 상태를 못 가지므로 한 겹 뷰로 감싼다.
private struct CheckSwitchButtonStyle: ButtonStyle {
    let isOn: Bool
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        Face(isOn: isOn, isPressed: configuration.isPressed, reduceMotion: reduceMotion)
    }

    private struct Face: View {
        let isOn: Bool
        let isPressed: Bool
        let reduceMotion: Bool
        @State private var hovering = false

        var body: some View {
            CheckSwitchTrack(isOn: isOn, isPressed: isPressed, reduceMotion: reduceMotion)
                .brightness(hovering ? 0.05 : 0)
                // 알약 모양이 아니라 사각형으로 잡는다 — 모서리 근처 클릭이 빗나가지 않게.
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}

/// 설정 행 전용 ToggleStyle: `[라벨(+설명)]  ······  [스위치]`.
/// 라벨은 호출부가 넘긴 Toggle 라벨을 그대로 쓴다 — 행이 라벨을, 스타일이 스위치를 각자 그리면
/// 접근성에서 둘이 따로 놀아 "무엇의 스위치인지" 읽히지 않는다.
struct CheckSettingsToggleStyle: ToggleStyle {
    /// 환경값을 스타일 안에서 읽지 않고 값으로 받는다(CheckSwitchTrack 주석과 같은 이유).
    var reduceMotion: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .center, spacing: 12) {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                configuration.isOn.toggle()
            } label: {
                EmptyView()
            }
            .buttonStyle(CheckSwitchButtonStyle(isOn: configuration.isOn, reduceMotion: reduceMotion))
            // 이 저장소의 실사고 재발 방지: macOS 는 창이 열릴 때 첫 포커스를 받은 컨트롤에 파란 포커스 링을
            // 그린다(v0.2.29 근무 버튼 신고). 알약/스위치처럼 자기 테두리를 가진 컨트롤 위에 사각 링이
            // 겹치면 고장난 것처럼 보인다. **범위를 이 버튼 하나로 좁힌 것이 요점** — 창 루트나 컨테이너에
            // 걸면 아래 별명 입력칸의 커서 표시까지 함께 죽는다(어디에 타이핑되는지 모르는 화면이 된다).
            // focusable(false) 가 아닌 이유도 같다: 키보드 도달은 남기고 **그리는 것만** 끈다.
            .focusEffectDisabled()
        }
        .contentShape(Rectangle())
        // 커스텀 ToggleStyle 은 기본 스위치의 접근성을 물려받지 않는다 — 라벨+값+동작을 직접 세워 준다.
        .accessibilityElement(children: .combine)
        // isToggle 만 주면 VoiceOver 에서 활성화 방법이 흐려진다 — isButton 을 함께 준다.
        .accessibilityAddTraits([.isButton, .isToggle])
        .accessibilityValue(configuration.isOn ? "켜짐" : "꺼짐")
        .accessibilityAction { configuration.isOn.toggle() }
    }
}

// MARK: - Rows

/// 설정 한 행: 굵은 제목 + 한 줄 설명 + 오른쪽 스위치.
/// 설명이 **필수 인자**인 것이 의도다 — "AI 토큰 사용량 공개" 같은 라벨은 제목만으로 무슨 일이
/// 벌어지는지 알 수 없고, 그걸 모르는 채 켜고 끄는 것이 이 창을 만든 이유(숨은 설정)와 같은 실패다.
struct CheckSettingsToggleRow: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    // 창을 좁혀도 말줄임 대신 줄바꿈한다 — 설명은 잘리면 존재 의의가 없다.
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(CheckSettingsToggleStyle(reduceMotion: reduceMotion))
    }
}

// MARK: - 왼쪽 목차 창의 줄 (맥 0.4.5)
//
// 설명 글은 줄에서 빠져 (?) 말풍선과 접근성 힌트로 갔다(인계 `HANDOFF-A.md` §3). 줄 이름 · 말풍선 글 가운데 줄인 곳은
// 화면 정본 html 의 글자를 쓰고, 접근성 힌트에는 예전 설명 글 전부(각 상수)를 그대로 단다.

/// 줄 이름 · 말풍선 · 한 줄 안내(html 정본 `mac-settings-a-detail.html` 의 글자).
enum SettingsPaneCopy {
    static let photo = "사진"
    static let photoTip = "지우면 내 자리에 착용한 캐릭터가 보여요. 올리기는 팝오버 내 자리에서."
    static let photoAction = "기본 캐릭터로"
    static let photoConfirm = "지운 사진은 되돌릴 수 없어요"
    static let name = "별명"
    static let nameTip = "일주일에 한 번 · 다른 사람과 겹칠 수 없어요"
    static func nameEditing(_ maxLength: Int) -> String { "\(maxLength)자까지 · ⏎ 로 저장" }
    static let enterSaves = "⏎ 로 저장돼요."
    static let center = "소속 센터"
    static let somaOnly = "소마만"
    static let character = "캐릭터"
    static let characterDetail = "오버레이와 메뉴바에 나오는 내 캐릭터예요."
    static let adminOnly = "관리자만"
    static let signedOutTitle = "로그인하면 바꿀 수 있어요"
    static let signedOutDetail = "사진 · 별명 · 상태메시지"

    static let autoStart = "자동 근무 시작"
    static let autoStartNote = "5분쯤 쓰면"
    static let autoStartDetail = "컴퓨터를 5분쯤 쓰면 알아서 근무를 시작해요. 끄면 직접 눌러야 해요."
    static let shortcut = "단축키로 시작·종료"
    static let shortcutDetail = "메뉴바를 열지 않아도 이 키로 근무를 시작하거나 끝내요."
    static let shortcutReset = "기본으로"
    /// 0.4.9 A14 '팝업 열기' 단축키 줄(#d_VM4YJpeQ0ITm — 처음엔 꺼짐 · 키를 정하면 켜짐).
    static let popoverShortcut = "단축키로 팝업 열기"
    static let popoverShortcutSet = "키 정하기"
    static let popoverShortcutOff = "끄기"
    /// 줄 이름 말풍선(한 단계 안 — 줄에는 늘어놓지 않는다 · r_eoxzJ).
    static let popoverShortcutTip = "누르면 팝업이 첫 화면으로 열리고, 열려 있으면 닫혀요. 다른 앱이 전체 화면일 때는 열리지 않아요."
    static let launchAtLogin = "로그인할 때 열기"
    static let launchAtLoginDetail = "맥에 로그인하면 메뉴바에 자동으로 올라와요."
    static let todo = "캐릭터 누르면 할 일"
    static let todoTip = "끄면 캐릭터가 콕 반응만 해요"
    static let todoDetail = "켜면 캐릭터 클릭이 할 일 보드를 열고, 끄면 캐릭터가 콕 반응만 해요."

    static let rankHeader = "내 기록을"
    static let rankGroup = "내 그룹"
    static let rankGlobal = "전체"
    static let rankLegacy = "공개"
    static let rankToken = "AI 토큰"
    static let rankMini = "미니게임"
    static let rankPending = "···"
    static let rankNote = "전체를 켜면 그룹 밖 사람에게도 별명·캐릭터가 보여요. 하루 상금은 켠 사람끼리."
    static let legacyTokenDetail = "끄면 AI 토큰 순위판에서 내 사용량이 다른 사람에게 보이지 않아요."
    static let legacyMiniDetail = "끄면 내 최고기록이 순위표에 안 보이고 올라가지도 않아요."

    static let consentTip = "이 맥의 AI 코딩 도구 기록에서 토큰 숫자만 세요. 끄면 읽지도 올리지도 않아요."
    static let tokenCollect = "토큰 숫자 모으기"
    static let tokenCollectTip = "끄면 올리지 않고, 올린 숫자도 지워요"
    static let remote = "다른 기기 · 서버 연결"
    static let remoteLede = "다른 컴퓨터의 Claude Code · Codex 토큰 숫자만 이 계정에 올려요. 대화·코드는 보내지 않아요."
    static func remoteCount(_ count: Int) -> String { count > 0 ? "\(count)대" : "없음" }
    static let limits = "리밋 보기"
    static let limitsDetail = "끄면 사용량을 읽지도 올리지도 않아요. 아이폰·위젯에서도 사라져요."
    static let limitTools = "보일 도구"
    static let limitsEmpty = "Claude Code · Codex 를 쓰면 여기 생겨요"
    static let widgetMac = "위젯에 보일 맥"
    static let widgetMacTip = "아이폰 위젯은 맥 한 대만 보여줘요"
    static let widgetMacDetail = "아이폰 위젯은 맥 한 대만 보여줘요. 맥 팝오버는 늘 그 맥 자신의 값이에요."

    static let blockedTip = "메시지·콕 찌르기를 주고받을 수 없고, 찌르기 목록과 오목 신청에서도 서로 안 보여요"
    static let accountHeader = "계정"
    static let deleteTip = "근무 기록·대화·루비가 모두 지워져요"
    static let deleteButton = "계정 삭제…"

    static var iphoneApp: String { CheckIOSAppText.settingsTitle }
    /// 시안의 짧은 한 줄. 검색어 · 최소 iOS 는 공지 카드와 같은 상수에서 받는다(등록명이 바뀌면 함께 바뀐다).
    /// 0.4.9: 두 QR 이 나란히 서서 칸이 반으로 줄었다 — 검색어 한 줄 · 최소 버전 한 줄로 나눈다.
    static var iphoneDetail: String {
        "앱스토어 '\(CheckIOSAppText.storeSearchName)'\n\(CheckAppLinks.iosMinimumVersionText)"
    }
    /// 0.4.9 안드로이드 QR 옆 한 줄(아이폰 줄과 같은 꼴).
    static var androidDetail: String {
        "Play 스토어 '\(CheckIOSAppText.storeSearchName)'"
    }
}

/// 스위치 한 줄(44pt). 이름 왼쪽 · 스위치 오른쪽. 설명(`detail`)은 접근성 힌트, (?) 말풍선은 `tip`.
struct SettingsSwitchRow: View {
    let title: String
    let detail: String
    var tip: String? = nil
    var note: String? = nil
    @Binding var isOn: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: 8) {
                SettingsRowLabel(title: title, tip: tip)
                if let note {
                    Text(note)
                        .font(SettingsLook.smallFont)
                        .foregroundStyle(SettingsLook.secondaryText)
                        .lineLimit(1)
                }
            }
        }
        .toggleStyle(SettingsToggleStyle(reduceMotion: reduceMotion))
        .settingsRow()
        .accessibilityHint(detail)
    }
}

/// 줄 아래 한 줄 안내(오른쪽 맞춤 · 11.5pt). 저장됨이면 앞에 ✓.
private struct SettingsRowHint: View {
    let text: String
    let color: Color
    var showsCheck = false

    var body: some View {
        HStack(spacing: 4) {
            if showsCheck {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .semibold))
                    .accessibilityHidden(true)
            }
            Text(text)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .font(SettingsLook.smallFont)
        .foregroundStyle(color)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// 입력칸 테두리(html `.in` · 고치는 중 = 강조색 · 잘못 = 빨강 · 잠김 = 흐림).
private struct SettingsFieldFrame: ViewModifier {
    let focused: Bool
    let error: Bool
    let disabled: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        content
            .frame(width: SettingsLook.fieldWidth, height: SettingsLook.fieldHeight)
            .background(shape.fill(Color.black.opacity(0.28)))
            .overlay(
                shape.strokeBorder(
                    error ? SettingsLook.error : (focused ? SettingsLook.accent : Color.white.opacity(0.10)),
                    lineWidth: 1
                )
            )
            .shadow(color: focused && !error ? SettingsLook.accent.opacity(0.16) : .clear, radius: 3)
            .opacity(disabled ? 0.5 : 1)
    }
}

/// 입력칸 오른쪽 글자 수(예: 3/12).
private struct SettingsFieldCounter: View {
    let text: String
    let over: Bool

    var body: some View {
        Text(text)
            .font(.system(size: 11).monospacedDigit())
            .foregroundStyle(over ? SettingsLook.error : Color(settingsHex: 0x7E7F87))
            .fixedSize()
    }
}

/// 입력칸 안 [저장] 작은 알약.
private struct SettingsFieldSaveButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(SettingsLook.background)
                .padding(.horizontal, 9)
                .frame(height: 20)
                .background(Capsule().fill(SettingsLook.accent))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }
}

// MARK: - AI 리밋 묶음 (v0.3.47 → 0.4.5 칩)

/// AI 칸의 리밋 묶음. 마스터 스위치 · 보일 도구(칩) · 위젯에 보일 맥(맥 두 대 이상). 연동한 도구가 없으면 호출부가 한 줄 안내로 바꾼다.
private struct AILimitVisibilitySettingsRows: View {
    let store: WorkTimerStore

    var body: some View {
        SettingsSwitchRow(
            title: SettingsPaneCopy.limits,
            detail: SettingsPaneCopy.limitsDetail,
            tip: SettingsPaneCopy.limitsDetail,
            isOn: masterBinding
        )
        SettingsHairline()
        HStack(spacing: 12) {
            SettingsRowLabel(title: SettingsPaneCopy.limitTools)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                ForEach(store.aiLimits.configurableProviders, id: \.self) { provider in
                    AILimitProviderChip(title: provider.displayName, isOn: providerBinding(provider))
                        // 맥 셋째 판(decl-02 3): 한 번도 못 읽은 도구의 할 일 문장('…를 한 번 실행해 주세요')은 첫 화면에서 빠지고 여기 남는다.
                        .checkTooltip(store.aiLimits.noticeText(provider: provider) ?? "")
                }
            }
            .disabled(!store.aiLimits.visibility.masterEnabled)
            .opacity(store.aiLimits.visibility.masterEnabled ? 1 : 0.4)
        }
        .settingsRow()
        .task { await store.loadAILimitDevicesIfNeeded() }
        if store.aiLimits.showsMainDevicePicker {
            SettingsHairline()
            AILimitMainDeviceSettingsRow(store: store)
        }
    }

    private var masterBinding: Binding<Bool> {
        Binding(
            get: { store.aiLimits.visibility.masterEnabled },
            set: { store.setAILimitsVisible($0) }
        )
    }

    private func providerBinding(_ provider: AILimitProvider) -> Binding<Bool> {
        Binding(
            get: { store.aiLimits.visibility.isProviderOn(provider) },
            set: { store.setAILimitProviderEnabled(provider, $0) }
        )
    }
}

/// 도구 칩 하나(켜면 강조색 테두리 + ✓).
private struct AILimitProviderChip: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: 5) {
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(SettingsLook.accent)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(SettingsLook.buttonFont)
                    .foregroundStyle(isOn ? SettingsLook.primaryText : SettingsLook.navText)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(
                Capsule().fill(Color.white.opacity(0.06))
                    .overlay(Capsule().strokeBorder(isOn ? SettingsLook.accent : Color.white.opacity(0.10), lineWidth: 1))
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "켜짐" : "꺼짐")
        .accessibilityAddTraits(.isToggle)
    }
}

/// 위젯에 보일 맥(맥 두 대 이상). 팝업 하나 — 이름이 같은 두 대는 꼬리 `(A1B2)` 로 갈린다(`menuTitle`).
struct AILimitMainDeviceSettingsRow: View {
    let store: WorkTimerStore

    var body: some View {
        HStack(spacing: 12) {
            SettingsRowLabel(title: SettingsPaneCopy.widgetMac, tip: SettingsPaneCopy.widgetMacTip)
            Spacer(minLength: 8)
            devicePicker
        }
        .settingsRow()
        .accessibilityElement(children: .contain)
        .accessibilityHint(SettingsPaneCopy.widgetMacDetail)
    }

    var devicePicker: some View {
        let names = AILimitDeviceRoster.displayNameParts(store.aiLimits.devices)
        let selected = store.aiLimits.effectiveMainDevice?.deviceID
        return Menu {
            ForEach(store.aiLimits.devices) { device in
                let title = Self.menuTitle(names[device.deviceID]
                    ?? AILimitDeviceNameParts(base: device.baseName, tail: nil), nameLimit: Self.menuNameLimit)
                Button {
                    Task { await store.setAILimitMainDevice(device.deviceID) }
                } label: {
                    if device.deviceID == selected {
                        Label(title, systemImage: "checkmark")
                    } else {
                        Text(title)
                    }
                }
            }
        } label: {
            Text(selectedTitle(names: names, selected: selected))
                .font(.system(size: 12.5))
                .lineLimit(1)
        }
        .menuIndicator(.visible)
        .fixedSize()
        .accessibilityLabel(SettingsPaneCopy.widgetMac)
    }

    private func selectedTitle(names: [String: AILimitDeviceNameParts], selected: String?) -> String {
        guard let selected, let device = store.aiLimits.devices.first(where: { $0.deviceID == selected }) else {
            return "고르기"
        }
        return Self.menuTitle(names[selected] ?? AILimitDeviceNameParts(base: device.baseName, tail: nil),
                              nameLimit: Self.labelNameLimit)
    }

    /// 단추(고른 맥)에 보일 이름 글자 수 상한. 이름은 64자까지 올 수 있어서(서버 CHECK) 자르지 않으면 단추가 칸 폭을 밀어낸다.
    static let labelNameLimit = 12
    /// 메뉴 줄 이름 글자 수 상한(메뉴는 넓어도 되지만 64자 한 줄은 화면을 가로지른다).
    static let menuNameLimit = 32

    /// 단추 · 메뉴 줄 글: 이름(상한을 넘으면 `…`로 자름) + (쌍둥이면) 꼬리. **꼬리는 자르지 않는다** —
    /// 같은 이름 두 대를 가르는 것이 이 고르개의 존재 이유다(v0.3.47 P2: 꼬리부터 잘려 두 맥이 똑같이 보이던 결함).
    static func menuTitle(_ parts: AILimitDeviceNameParts, nameLimit: Int) -> String {
        let base = parts.base.count > nameLimit
            ? String(parts.base.prefix(max(1, nameLimit - 1))) + "…"
            : parts.base
        guard let tail = parts.tail else { return base }
        return "\(base) \(AILimitDeviceNameParts.tailText(tail))"
    }
}

/// 별명 설명 한 줄(순수 — 문 두 갈래).
enum DisplayNameSettingsCopy {
    static func caption(groupWording: Bool) -> String {
        groupWording
            ? "그룹 현황과 순위판에 보이는 이름이에요. 한 번 바꾸면 일주일 동안 다시 못 바꿔요."
            : "팀 목록과 순위판에 보이는 이름이에요. 한 번 바꾸면 일주일 동안 다시 못 바꿔요."
    }
}

/// 별명 줄. **토글이 아니다** — 주 1회 쿨타임과 중복 금지가 걸린 서버 검증 값이다.
/// 스토어 편집 상태(`isEditingDisplayName`)는 공유하지 않는다 — 로컬 초안을 쓰고 스토어에는 규칙(잠금·저장)만 묻는다.
/// 고칠 때만 칸 안에 [저장]이 서고, 그 밖에는 글자 수가 선다. 안내 한 줄은 할 말이 있을 때만(고치는 중 · 잠김 · 결과).
private struct DisplayNameSettingsRow: View {
    let store: WorkTimerStore

    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            HStack(spacing: 12) {
                SettingsRowLabel(title: SettingsPaneCopy.name, tip: SettingsPaneCopy.nameTip)
                Spacer(minLength: 8)
                field
            }
            if let hint {
                SettingsRowHint(text: hint.text, color: hint.color, showsCheck: hint.check)
            }
        }
        .settingsRow(vertical: 8)
        .onAppear {
            draft = store.displayName
            store.refreshDisplayNameLock()
        }
        .onChange(of: store.displayName) { old, new in
            if normalizedDraft == WorkTimerStore.normalizedDisplayName(old) { draft = new }
        }
    }

    private var field: some View {
        HStack(spacing: 8) {
            TextField("별명", text: $draft)
                .textFieldStyle(.plain)
                .font(SettingsLook.rowFont)
                .foregroundStyle(SettingsLook.primaryText)
                .tint(SettingsLook.accent)
                .lineLimit(1)
                .disabled(isFieldDisabled)
                .focused($focused)
                .background(FeedbackReplyWindowAnchor(slot: .settingsDisplayName).frame(width: 0, height: 0))
                .onSubmit(save)
                .accessibilityLabel("별명")
                .accessibilityHint(DisplayNameSettingsCopy.caption(groupWording: store.showsGroupScreens))
            if canSave {
                saveButton
            } else {
                SettingsFieldCounter(
                    text: "\(normalizedDraft.unicodeScalars.count)/\(WorkTimerStore.displayNameMaxLength)",
                    over: isOverLength
                )
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, canSave ? 4 : 10)
        .modifier(SettingsFieldFrame(focused: focused, error: isNoticeError, disabled: isFieldDisabled))
    }

    @ViewBuilder
    private var saveButton: some View {
        SettingsFieldSaveButton(title: "저장", action: save)
            .checkTooltip(store.isDisplayNameLocked ? "일주일에 한 번만 바꿀 수 있어요" : "별명 저장")
    }

    private var normalizedDraft: String {
        WorkTimerStore.normalizedDisplayName(draft)
    }

    private var isOverLength: Bool {
        normalizedDraft.unicodeScalars.count > WorkTimerStore.displayNameMaxLength
    }

    private var isDirty: Bool {
        normalizedDraft != WorkTimerStore.normalizedDisplayName(store.displayName)
    }

    private var isFieldDisabled: Bool {
        store.isDisplayNameLocked || store.isUpdatingDisplayName
    }

    private var canSave: Bool {
        guard !isFieldDisabled, !normalizedDraft.isEmpty, !isOverLength else { return false }
        return isDirty
    }

    private var unlockDate: Date? {
        store.displayNameAvailableAt
            ?? store.displayNameChangedAt.map { WorkTimerStore.displayNameUnlockDate(changedAt: $0) }
    }

    /// 줄 아래 한 줄. 결과 > 잠김 > 너무 김 > 고치는 중 차례.
    private var hint: (text: String, color: Color, check: Bool)? {
        if let stored = store.displayNameNotice {
            let error = store.isDisplayNameNoticeError
            return (stored, error ? SettingsLook.error : SettingsLook.ok, !error)
        }
        if store.isDisplayNameLocked, let unlockDate {
            return (WorkTimerStore.displayNameCooldownMessage(availableAt: unlockDate), SettingsLook.secondaryText, false)
        }
        if isOverLength {
            return (SettingsPaneCopy.nameEditing(WorkTimerStore.displayNameMaxLength), SettingsLook.error, false)
        }
        if isDirty {
            return (SettingsPaneCopy.nameEditing(WorkTimerStore.displayNameMaxLength), SettingsLook.secondaryText, false)
        }
        return nil
    }

    private var isNoticeError: Bool {
        if store.displayNameNotice != nil { return store.isDisplayNameNoticeError }
        return isOverLength
    }

    private func save() {
        FeedbackReplySend.commitActiveComposition(slot: .settingsDisplayName)
        guard canSave else { return }
        Task { @MainActor in
            if await store.updateDisplayName(draft) {
                draft = store.displayName
            }
        }
    }
}

// MARK: - 상태메시지 줄 (v0.3.51)

/// 상태메시지 줄. 별명 줄과 같은 모양이다 — 고칠 때만 칸 안에 [저장](비우면 [지우기]), 그 밖에는 글자 수.
/// 창을 열 때마다 서버에서 다시 받는다(`CheckSettingsWindowController.show`).
struct StatusMessageSettingsRow: View {
    let store: WorkTimerStore

    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            HStack(spacing: 12) {
                SettingsRowLabel(title: StatusMessageText.title)
                Spacer(minLength: 8)
                field
            }
            if let hint {
                SettingsRowHint(text: hint.text, color: hint.color, showsCheck: hint.check)
            }
        }
        .settingsRow(vertical: 8)
        .onAppear {
            draft = store.myStatusMessage ?? ""
        }
        .onChange(of: store.myStatusMessage) { old, new in
            if StatusMessage.sanitized(draft) == (old ?? "") { draft = new ?? "" }
        }
    }

    private var field: some View {
        HStack(spacing: 8) {
            TextField(StatusMessageText.placeholder, text: $draft)
                .textFieldStyle(.plain)
                .font(SettingsLook.rowFont)
                .foregroundStyle(SettingsLook.primaryText)
                .tint(SettingsLook.accent)
                .lineLimit(1)
                .disabled(store.isUpdatingStatusMessage)
                .focused($focused)
                .background(FeedbackReplyWindowAnchor(slot: .settingsStatusMessage).frame(width: 0, height: 0))
                .onSubmit(save)
                .accessibilityLabel(StatusMessageText.title)
                .accessibilityHint(StatusMessageText.hint)
            if canSave {
                if isClearing { clearButton } else { saveButton }
            } else {
                SettingsFieldCounter(text: StatusMessage.counterText(draft), over: isOverLength)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, canSave ? 4 : 10)
        .modifier(SettingsFieldFrame(focused: focused, error: isNoticeError, disabled: store.isUpdatingStatusMessage))
    }

    private var hasStoredStatus: Bool { store.myStatusMessage != nil }

    /// 칸을 비우고 [지우기]를 누르는 갈래(저장된 상태메시지가 있을 때만).
    private var isClearing: Bool { hasStoredStatus && StatusMessage.sanitized(draft).isEmpty }

    private var isOverLength: Bool { StatusMessage.length(draft) > StatusMessage.maxLength }

    private var isDirty: Bool { StatusMessage.sanitized(draft) != (store.myStatusMessage ?? "") }

    private var canSave: Bool {
        guard !store.isUpdatingStatusMessage, !isOverLength else { return false }
        let next: String? = {
            if case .ok(let normalized) = StatusMessage.validate(draft) { return normalized }
            return nil
        }()
        return next != store.myStatusMessage
    }

    private var hint: (text: String, color: Color, check: Bool)? {
        if let stored = store.statusMessageNotice {
            let error = store.isStatusMessageNoticeError
            return (stored, error ? SettingsLook.error : SettingsLook.ok, !error)
        }
        if isOverLength { return (StatusMessageText.tooLong(StatusMessage.maxLength), SettingsLook.error, false) }
        if isDirty { return (StatusMessageText.hint, SettingsLook.secondaryText, false) }
        return nil
    }

    private var isNoticeError: Bool {
        if store.statusMessageNotice != nil { return store.isStatusMessageNoticeError }
        return isOverLength
    }

    @ViewBuilder
    private var saveButton: some View {
        SettingsFieldSaveButton(title: StatusMessageText.save, action: save)
            .checkTooltip("상태메시지 저장")
    }

    @ViewBuilder
    private var clearButton: some View {
        SettingsFieldSaveButton(title: StatusMessageText.clear, action: clear)
            .checkTooltip("상태메시지 지우기")
    }

    private func save() {
        FeedbackReplySend.commitActiveComposition(slot: .settingsStatusMessage)
        guard canSave else { return }
        let text = draft
        Task { @MainActor in
            if await store.updateStatusMessage(text) {
                draft = store.myStatusMessage ?? ""
            }
        }
    }

    private func clear() {
        FeedbackReplySend.commitActiveComposition(slot: .settingsStatusMessage)
        draft = ""
        Task { @MainActor in
            if await store.updateStatusMessage("") { draft = store.myStatusMessage ?? "" }
        }
    }
}


// MARK: - 프로필 사진 삭제 행 (v0.3.36)

// 문구 한 벌(`AvatarRemovalText`)은 코어에 있다(폰 프로필 화면도 같은 문장을 쓴다 — 폰 1.0.16).

/// 사진 되돌리기 결과 한 줄의 색 갈래. Bool 이 아닌 이유는 `WorkTimerStore.avatarRemovalNoticeTone` 주석에 있다.
enum AvatarRemovalNoticeTone {
    /// 표도 파일도 비었다.
    case success
    /// 표는 비웠는데 파일이 남았다 — 실패는 아니지만 성공이라고 말하면 안 되는 자리.
    case warning
    /// 아무것도 못 했다.
    case failure

    var color: Color {
        switch self {
        case .success: return CheckTheme.working
        case .warning: return CheckTheme.pending
        case .failure: return CheckTheme.danger
        }
    }
}

extension AvatarRemovalNoticeTone {
    /// 설정 창 색표의 같은 갈래(성공 = 초록 · 남음 = 노랑 · 실패 = 빨강).
    var settingsColor: Color {
        switch self {
        case .success: return SettingsLook.ok
        case .warning: return SettingsLook.warn
        case .failure: return SettingsLook.error
        }
    }
}

/// 사진 줄 — [기본 캐릭터로] 한 번, 확인 한 번(되돌릴 수 없다). 확인 · 결과는 이 줄 안에서만 바뀐다.
/// 올리기는 팝오버 내 자리에 있다(말풍선 글).
struct AvatarRemovalSettingsRow: View {
    let store: WorkTimerStore

    var body: some View {
        let isRemoving = store.isRemovingAvatar
        let confirming = store.isConfirmingAvatarRemoval
        HStack(alignment: .center, spacing: 12) {
            CheckAvatarView(
                name: store.displayName,
                userID: store.session?.userID,
                avatarURL: store.settingsMyAvatarURL,
                size: 44
            )
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                SettingsRowLabel(title: SettingsPaneCopy.photo, tip: confirming ? nil : SettingsPaneCopy.photoTip)
                if let notice {
                    Text(notice.text)
                        .font(SettingsLook.smallFont)
                        .foregroundStyle(notice.color)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if confirming {
                SettingsPillButton(title: AvatarRemovalText.cancel) {
                    store.isConfirmingAvatarRemoval = false
                }
                SettingsFilledButton(
                    title: AvatarRemovalText.confirm, fill: SettingsLook.dangerFill, textColor: .white,
                    enabled: !isRemoving
                ) {
                    store.isConfirmingAvatarRemoval = false
                    store.removeAvatar()
                }
            } else {
                SettingsPillButton(
                    title: isRemoving ? AvatarRemovalText.inFlight : SettingsPaneCopy.photoAction,
                    enabled: !isRemoving && store.session != nil
                ) {
                    store.avatarRemovalNotice = nil
                    store.isConfirmingAvatarRemoval = true
                }
                .checkTooltip(store.session == nil ? AvatarRemovalText.signedOutMessage : AvatarRemovalText.detail)
                .accessibilityLabel(AvatarRemovalText.action)
            }
        }
        .settingsRow(vertical: 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AvatarRemovalText.title)
        .accessibilityHint(AvatarRemovalText.detail)
    }

    private var notice: (text: String, color: Color)? {
        if let result = store.avatarRemovalNotice { return (result, store.avatarRemovalNoticeTone.settingsColor) }
        if store.isConfirmingAvatarRemoval { return (SettingsPaneCopy.photoConfirm, SettingsLook.warn) }
        return nil
    }
}

// MARK: - 폰 앱 설치 QR (v0.3.40 아이폰 · 0.4.9 안드로이드 나란히)

/// 폰 앱 QR 묶음('폰 앱 · 약관' 칸 맨 위). 아이폰 QR 옆에 안드로이드(Play) QR 이 같은 꼴로 나란히 선다
/// (0.4.9 · 12-18 기능 조사 21 — 대표 #d_bjulQAWRXGu3 "지금 하기" · 컴퓨터에서는 두 스토어 함께 #d_88MQEAwesX78).
struct IOSAppInstallSettingsRow: View {
    static let qrSide: CGFloat = AppNoticeCard.qrSide
    private static let qrImage: CGImage? = CheckQRCode.image(for: CheckAppLinks.iosAppStore.absoluteString)
    private static let androidQRImage: CGImage? = CheckQRCode.image(for: CheckAppLinks.androidPlayStore.absoluteString)

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            cell(image: Self.qrImage, qrLabel: "아이폰 앱 설치 QR 코드", title: CheckIOSAppText.settingsTitle,
                 detail: SettingsPaneCopy.iphoneDetail, hint: CheckIOSAppText.settingsDetail)
            cell(image: Self.androidQRImage, qrLabel: "안드로이드 앱 설치 QR 코드", title: CheckIOSAppText.androidSettingsTitle,
                 detail: SettingsPaneCopy.androidDetail, hint: "QR 을 찍거나 Play 스토어에서 \(CheckIOSAppText.storeSearchName)를 검색하세요")
        }
        .padding(12)
    }

    private func cell(image: CGImage?, qrLabel: String, title: String, detail: String, hint: String) -> some View {
        HStack(alignment: .center, spacing: 10) {
            if let image {
                CheckQRCodeView(image: image, side: Self.qrSide)
                    .accessibilityLabel(qrLabel)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(SettingsLook.rowFont)
                    .foregroundStyle(SettingsLook.primaryText)
                    .lineLimit(1)
                Text(detail)
                    .font(SettingsLook.smallFont)
                    .foregroundStyle(SettingsLook.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityHint(hint)
    }
}


// MARK: - 근무 시작·종료 단축키 기록 행 (v0.3.23)

/// 기록 행 아래 **상태 한 줄**. 순수 값이라 테스트가 상태마다 문구를 글자 그대로 되묻는다.
/// 할 말이 없는 상태(등록됨·꺼짐)에는 줄 자체가 없다 — 창 높이 계약은 줄이 있는 가장 높은 상태로 잰다
/// (`CheckSettingsWindowController.defaultContentSize` 주석).
enum WorkShortcutRecorderNotice: Equatable {
    case recording
    /// 기록 중 거절: ⌃⌥⌘ 중 두 개 이상이 아니다.
    case rejected
    /// 기록 중 거절: 모양은 되지만 켜진 macOS 단축키와 겹친다.
    case rejectedSystem
    /// 기록 중 거절: 이 앱의 다른 단축키(근무 ↔ 팝업 열기 · 0.4.9)와 겹친다.
    case rejectedTaken
    /// 저장된 조합이 켜진 macOS 단축키와 겹쳐 걸지 않았다(`WorkShortcutStatus.conflict`). 다른 **앱**과의 겹침은
    /// 감지할 수 없어서 이 문구가 그것을 약속하지 않는다.
    case conflict
    case failed

    enum Tone: Equatable {
        /// 안내(회색).
        case hint
        /// 다시 해 보라(주황) — 실패가 아니라 고른 조합을 못 받는 것이라 빨강으로 겁주지 않는다.
        case retry
        /// 등록이 안 됐다(빨강). 누르면 근무가 안 바뀐다는 뜻이라 눈에 띄어야 한다.
        case danger
    }

    static func of(
        isRecording: Bool,
        lastRejection: WorkShortcutRecorder.Rejection?,
        isEnabled: Bool,
        status: WorkShortcutStatus
    ) -> WorkShortcutRecorderNotice? {
        if isRecording {
            switch lastRejection {
            case nil: return .recording
            case .shape: return .rejected
            case .system: return .rejectedSystem
            case .taken: return .rejectedTaken
            }
        }
        // 스위치를 끈 사람에게 옛 겹침을 계속 빨갛게 보이면 "꺼도 뭔가 고장"으로 읽힌다.
        guard isEnabled else { return nil }
        switch status {
        case .conflict: return .conflict
        case .failed: return .failed
        case .active, .off, .paused: return nil
        }
    }

    var text: String {
        switch self {
        case .recording: return "⌃ ⌥ ⌘ 중 두 개 이상과 함께 눌러요 · esc 취소"
        case .rejected: return "⌃ ⌥ ⌘ 중 두 개 이상을 함께 눌러 주세요"
        case .rejectedSystem: return "macOS 단축키와 겹쳐요. 다른 조합을 눌러 주세요"
        case .rejectedTaken: return "다른 단축키와 겹쳐요. 다른 조합을 눌러 주세요"
        case .conflict: return "macOS 단축키와 겹쳐요. 다른 키로 바꿔 주세요."
        case .failed: return "단축키를 등록하지 못했어요."
        }
    }

    var tone: Tone {
        switch self {
        case .recording: return .hint
        case .rejected, .rejectedSystem, .rejectedTaken: return .retry
        case .conflict, .failed: return .danger
        }
    }
}

/// 키캡 그림. 값만 받는 순수 뷰로 떼어 둔 이유는 스위치(`CheckSwitchTrack`)와 같다 — 눌림 상태는 ButtonStyle 안에서만
/// 알 수 있어서, 그림을 그 안에 묻으면 '눌린 키캡'을 렌더로 그려 볼 방법이 사라진다.
struct WorkShortcutKeycapFace: View {
    let isRecording: Bool
    var isPressed: Bool = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        shape
            .fill(
                LinearGradient(
                    colors: [Color.white.opacity(isPressed ? 0.04 : 0.09), Color.white.opacity(0.05)],
                    startPoint: .top, endPoint: .bottom
                )
            )
            // 기록 중 테두리·후광은 켜짐 스위치의 도착점 색(accent)과 같은 문법 — "지금 이 칸이 듣고 있다".
            .overlay(shape.strokeBorder(isRecording ? SettingsLook.accent : Color.white.opacity(0.12), lineWidth: isRecording ? 1.5 : 1))
            // 키캡의 아랫면. 눌리면 사라져 손끝에 '들어갔다'가 붙는다.
            .shadow(color: .black.opacity(isPressed ? 0 : 0.50), radius: 0, x: 0, y: 1.5)
            .shadow(color: SettingsLook.accent.opacity(isRecording ? 0.24 : 0), radius: 6)
    }
}

private struct WorkShortcutKeycapButtonStyle: ButtonStyle {
    let isRecording: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background { WorkShortcutKeycapFace(isRecording: isRecording, isPressed: configuration.isPressed) }
            .contentShape(Rectangle())
    }
}

/// 단축키 줄: 이름 · [기본으로](바꾼 사람만) · 키캡(누르면 새 조합 듣기) · 스위치. 안내 한 줄(듣는 중 · 거절 · 겹침 · 실패)은 이 줄 아래에만.
/// 키캡을 누르면 기록을 시작하고(`WorkShortcutRecordingSession`), esc 나 다시 누르면 그만둔다.
struct WorkShortcutRecorderRow: View {
    let store: WorkTimerStore
    let session: WorkShortcutRecordingSession

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(store: WorkTimerStore, session: WorkShortcutRecordingSession = .shared) {
        self.store = store
        self.session = session
    }

    private var isRecording: Bool { store.isRecordingWorkShortcut }
    private var isEnabled: Bool { store.workShortcutEnabled }

    private var notice: WorkShortcutRecorderNotice? {
        WorkShortcutRecorderNotice.of(
            isRecording: isRecording,
            lastRejection: session.lastRejection,
            isEnabled: isEnabled,
            status: store.workShortcutStatus
        )
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            HStack(spacing: 8) {
                SettingsRowLabel(title: SettingsPaneCopy.shortcut)
                Spacer(minLength: 8)
                if store.workShortcut != .default {
                    resetButton
                }
                keycap
                switchButton
            }
            if let notice {
                SettingsRowHint(text: notice.text, color: color(for: notice.tone))
            }
        }
        .settingsRow(vertical: 9)
        .onChange(of: store.isRecordingWorkShortcut) { _, recording in
            if !recording { session.end() }
        }
        .onChange(of: store.workShortcutEnabled) { _, enabled in
            if !enabled { session.end() }
        }
        .onDisappear { session.end() }
        .onAppear { store.requestWorkShortcutReapply() }
    }

    private var keycap: some View {
        Button {
            if isRecording {
                session.end()
            } else {
                session.begin(store: store)
            }
        } label: {
            Text(isRecording ? "새 조합을 누르세요" : store.workShortcut.displayString)
                .font(.system(size: 12, weight: .semibold))
                .tracking(isRecording ? 0 : 0.7)
                .foregroundStyle(isRecording ? SettingsLook.accent : SettingsLook.primaryText)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 10)
                .frame(height: 26)
        }
        .buttonStyle(WorkShortcutKeycapButtonStyle(isRecording: isRecording))
        .focusEffectDisabled()
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityLabel(isRecording ? "새 조합을 누르세요" : store.workShortcut.spokenDescription)
        .accessibilityHint(isRecording ? "esc 로 취소해요" : "눌러서 새 조합을 기록해요")
    }

    private var resetButton: some View {
        SettingsPillButton(title: SettingsPaneCopy.shortcutReset, enabled: isEnabled) {
            session.end()
            store.resetWorkShortcut()
        }
        .checkTooltip("\(WorkShortcut.default.displayString) 로 되돌려요")
        .accessibilityLabel("기본값으로 되돌리기")
        .accessibilityValue(WorkShortcut.default.spokenDescription)
    }

    private var switchButton: some View {
        Button {
            store.setWorkShortcutEnabled(!isEnabled)
        } label: {
            SettingsSwitchTrack(isOn: isEnabled, reduceMotion: reduceMotion)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel(SettingsPaneCopy.shortcut)
        .accessibilityValue(isEnabled ? "켜짐" : "꺼짐")
        .accessibilityAddTraits(.isToggle)
        .accessibilityHint(SettingsPaneCopy.shortcutDetail)
    }

    private func color(for tone: WorkShortcutRecorderNotice.Tone) -> Color {
        switch tone {
        case .hint: return SettingsLook.secondaryText
        case .retry: return SettingsLook.warn
        case .danger: return SettingsLook.error
        }
    }
}

/// 0.4.9 A14 '단축키로 팝업 열기' 줄: 이름(말풍선에 동작 · 전체 화면 한계) · [끄기](정한 사람만) · 키캡(처음엔 '키 정하기' — 누르면 새 조합 듣기).
/// 처음엔 꺼져 있고 키를 정하면 켜진다(#d_VM4YJpeQ0ITm) — 그래서 스위치가 없다. 안내 한 줄(듣는 중 · 거절 · 겹침 · 실패)은 근무 줄과 같은 글.
struct PopoverShortcutRecorderRow: View {
    let store: WorkTimerStore
    let session: WorkShortcutRecordingSession

    init(store: WorkTimerStore, session: WorkShortcutRecordingSession = .popover) {
        self.store = store
        self.session = session
    }

    private var isRecording: Bool { store.isRecordingPopoverShortcut }

    private var notice: WorkShortcutRecorderNotice? {
        WorkShortcutRecorderNotice.of(
            isRecording: isRecording,
            lastRejection: session.lastRejection,
            isEnabled: store.popoverShortcut != nil,
            status: store.popoverShortcutStatus
        )
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            HStack(spacing: 8) {
                SettingsRowLabel(title: SettingsPaneCopy.popoverShortcut)
                    .checkTooltip(SettingsPaneCopy.popoverShortcutTip)
                Spacer(minLength: 8)
                if store.popoverShortcut != nil, !isRecording {
                    SettingsPillButton(title: SettingsPaneCopy.popoverShortcutOff, enabled: true) {
                        session.end()
                        store.clearPopoverShortcut()
                    }
                    .accessibilityLabel("팝업 열기 단축키 끄기")
                }
                keycap
            }
            if let notice {
                SettingsRowHint(text: notice.text, color: Self.color(for: notice.tone))
            }
        }
        .settingsRow(vertical: 9)
        .onChange(of: store.isRecordingPopoverShortcut) { _, recording in
            if !recording { session.end() }
        }
        .onDisappear { session.end() }
    }

    nonisolated static func keycapTitle(isRecording: Bool, shortcut: WorkShortcut?) -> String {
        if isRecording { return "새 조합을 누르세요" }
        return shortcut?.displayString ?? SettingsPaneCopy.popoverShortcutSet
    }

    private var keycap: some View {
        Button {
            if isRecording { session.end() } else { session.begin(store: store) }
        } label: {
            Text(Self.keycapTitle(isRecording: isRecording, shortcut: store.popoverShortcut))
                .font(.system(size: 12, weight: .semibold))
                .tracking(isRecording || store.popoverShortcut == nil ? 0 : 0.7)
                .foregroundStyle(isRecording ? SettingsLook.accent : SettingsLook.primaryText)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 10)
                .frame(height: 26)
        }
        .buttonStyle(WorkShortcutKeycapButtonStyle(isRecording: isRecording))
        .focusEffectDisabled()
        .accessibilityLabel(isRecording ? "새 조합을 누르세요" : (store.popoverShortcut?.spokenDescription ?? "팝업 열기 단축키 정하기"))
        .accessibilityHint(isRecording ? "esc 로 취소해요" : "눌러서 새 조합을 기록해요")
    }

    private static func color(for tone: WorkShortcutRecorderNotice.Tone) -> Color {
        switch tone {
        case .hint: return SettingsLook.secondaryText
        case .retry: return SettingsLook.warn
        case .danger: return SettingsLook.error
        }
    }
}

// MARK: - 소속 센터 줄 (v0.3.13) — 읽기 전용

/// 소속 센터(읽기만). **센터가 있는 사람에게만** 선다 — 앱에 '소마 사람' 표시 값이 없어 `myCenter != nil` 로 가른다(인계 §2 제안).
/// 센터를 받는 일은 프로필 칸이 한다(줄이 없을 때도 받아야 줄이 생긴다).
private struct CenterSettingsRow: View {
    let store: WorkTimerStore

    private var state: CenterSettingsRowState {
        CenterSettingsRowState.of(loaded: store.myCenterLoaded, center: store.myCenter)
    }

    var body: some View {
        HStack(spacing: 8) {
            SettingsRowLabel(title: SettingsPaneCopy.center)
            SettingsTag(text: SettingsPaneCopy.somaOnly, tint: SettingsLook.tagSoma)
            Spacer(minLength: 8)
            Text(state.value)
                .font(.system(size: 12.5))
                .foregroundStyle(SettingsLook.secondaryText)
                .lineLimit(1)
                .fixedSize()
                .accessibilityLabel("소속 센터 \(state.value)")
        }
        .settingsRow()
        .accessibilityElement(children: .combine)
        .accessibilityHint(state.caption)
    }
}


// MARK: - 착용 캐릭터 (v0.3.15) — 관리자 전용

/// 착용 캐릭터가 **바뀌었다**는 사실 하나만 들고 있는 관찰 대상.
///
/// 선택값의 주인은 여전히 `CharacterSelection`(UserDefaults)이다. 이 타입이 그 위에 얹는 것은 **화면 갱신**
/// 하나뿐이다. 이유가 있다: 메뉴바 아이콘(`CheckMenuView` 의 `MenuBarStatusLabel`)은 그림을 정적 함수
/// (`CheckMascotAssets.menuBarImage(for:)`)에서 얻는다. 저장값이 바뀌어도 SwiftUI 입장에서는 **아무 일도
/// 일어나지 않았다** — 의존성으로 등록된 값이 하나도 안 바뀌었으니 body 를 다시 부를 이유가 없다.
/// 캐시는 캐릭터 id 로 갈라 놨으니 옛 이미지가 끼지는 않지만(2-C), body 가 다시 안 불리면 화면은 그대로다.
///
/// 그래서 선택기는 저장에 성공한 직후 여기에 한 번 알리고, **그림을 그리는 body 가 `revision` 을 읽으면**
/// 그 body 만 다시 평가된다. 읽지 않는 body 는 아무 영향도 받지 않는다(관찰은 읽은 쪽에만 걸린다) —
/// 그래서 이 타입을 더해도 지금 화면들의 재평가 횟수는 1도 늘지 않는다.
///
/// ⚠️ **아직 아무도 읽지 않는다.** 메뉴바 아이콘을 되그리려면 `MenuBarStatusLabel.body` 가
/// `CharacterSelectionBroadcast.shared.revision` 을 한 번 읽어야 하는데 그 파일은 이 갈래의 소유가 아니다
/// (배선 한 줄은 오케스트레이터 몫). 여기까지가 이 갈래가 할 수 있는 전부다.
@MainActor
@Observable
final class CharacterSelectionBroadcast {
    /// 앱이 쓰는 하나. **테스트는 자기 인스턴스를 만들어라** — 전역을 흔들면 같은 순간 아잉 픽셀을 재는
    /// 병렬 스위트가 간헐적으로 빨개진다(`CheckMascotAssets.characterIDOverride` 가 TaskLocal 인 것과 같은 이유).
    static let shared = CharacterSelectionBroadcast()

    /// 마지막으로 **저장에 성공한** 캐릭터 id. 저장이 거절되면(모르는 id) 바뀌지 않는다.
    private(set) var selectedID: String

    /// 바뀐 횟수. 되그릴 쪽은 id 가 아니라 **이 값**을 읽어라 — 같은 캐릭터를 다시 고르거나 에셋만 갈린
    /// 경우에도 화면은 다시 그려야 하는데, id 비교로는 그 두 경우가 "안 바뀜"으로 접힌다.
    private(set) var revision = 0

    init(selectedID: String = CharacterCatalog.builtInAingID) {
        self.selectedID = selectedID
    }

    /// 저장이 끝난 뒤에만 부른다.
    func announce(_ id: String) {
        selectedID = id
        revision += 1
    }
}

/// 캐릭터 고르기의 **행동 한 줄**. 뷰 버튼 안에 인라인으로 쓰지 않고 값으로 떼어 둔 이유는,
/// 이걸 부르지 않는 회귀(= 눌러도 아무것도 저장되지 않는 먹통 선택기)를 테스트가 **직접** 물을 수 있게 하기
/// 위해서다. 뷰 클로저 안에 묻으면 픽셀로만 보이고, 픽셀은 "눌린 뒤"를 못 본다.
@MainActor
enum CheckCharacterPicker {
    /// 고른 캐릭터를 저장하고 화면에 알린다. 카탈로그에 없는 id 면 **아무것도 하지 않고** false
    /// (`CharacterSelection.select` 의 규약을 그대로 따른다 — 옛 저장값을 모르는 값으로 덮지 않는다).
    @discardableResult
    static func choose(
        _ id: String,
        selection: CharacterSelection,
        broadcast: CharacterSelectionBroadcast = .shared
    ) -> Bool {
        guard selection.select(id) else { return false }
        broadcast.announce(id)
        return true
    }
}

/// 착용 캐릭터 고르기 줄. **관리자에게만 보인다** — 호출부(프로필 칸)가 `store.ultraUnlimited` 로 가린다.
///
/// ★ 맥 0.4.5: 칩 줄 → **팝업 하나**('캐릭터 · 관리자만 ……… 아잉 ▾'). 캐릭터가 스무 개를 넘어 칩 한 줄은 글자가 0폭으로 줄고 뒤가
///   잘렸고(옛 창부터), 줄을 바꿔 흘리면 다섯 줄이라 프로필 칸이 432pt 계약을 넘는다(475pt 실측). 위젯에 보일 맥 고르개와 같은 꼴이다.
///   `ImageRenderer` 는 팝업을 노란 상자로 그린다 — 그래서 그림 대신 **고르는 길**(`CheckCharacterPicker.choose`)과 메뉴 줄 글(`title`)을
///   시험이 따로 잰다(V0316).
/// ★ 로컬 저장이 이기면 `onChosen` 으로 **서버에도 민다**(definer RPC `set_character`).
struct CheckCharacterSettingsRow: View {
    let catalog: CharacterCatalog
    let selection: CharacterSelection
    var broadcast: CharacterSelectionBroadcast = .shared
    var onChosen: (String) -> Void = { _ in }

    @State private var selectedID: String

    init(
        catalog: CharacterCatalog,
        selection: CharacterSelection,
        broadcast: CharacterSelectionBroadcast = .shared,
        onChosen: @escaping (String) -> Void = { _ in }
    ) {
        self.catalog = catalog
        self.selection = selection
        self.broadcast = broadcast
        self.onChosen = onChosen
        _selectedID = State(initialValue: selection.selectedID)
    }

    var body: some View {
        HStack(spacing: 8) {
            SettingsRowLabel(title: SettingsPaneCopy.character)
            SettingsTag(text: SettingsPaneCopy.adminOnly, tint: SettingsLook.tagAdmin)
            Spacer(minLength: 8)
            Menu {
                // 순서의 주인은 카탈로그다(`allIDs` — 아잉 먼저). 여기서 다시 정렬하지 않는다.
                ForEach(catalog.allIDs, id: \.self) { id in
                    Button {
                        pick(id)
                    } label: {
                        if id == selectedID {
                            Label(Self.title(id, catalog: catalog), systemImage: "checkmark")
                        } else {
                            Text(Self.title(id, catalog: catalog))
                        }
                    }
                }
            } label: {
                Text(Self.title(selectedID, catalog: catalog))
                    .font(.system(size: 12.5))
                    .lineLimit(1)
            }
            .menuIndicator(.visible)
            .fixedSize()
            .accessibilityLabel(SettingsPaneCopy.character)
            .accessibilityValue(Self.title(selectedID, catalog: catalog))
        }
        .settingsRow()
        .accessibilityElement(children: .contain)
        .accessibilityHint(SettingsPaneCopy.characterDetail)
    }

    /// 메뉴 · 단추 글 — 카탈로그 이름(없으면 id).
    static func title(_ id: String, catalog: CharacterCatalog) -> String {
        catalog.manifest(id: id)?.displayName ?? id
    }

    /// 메뉴에서 하나를 골랐다. 저장 · 알림이 이기면 줄 글을 바꾸고 서버에도 민다.
    private func pick(_ id: String) {
        if CheckCharacterPicker.choose(id, selection: selection, broadcast: broadcast) {
            selectedID = id
            onChosen(id)
        }
    }
}

// MARK: - Settings window body (맥 0.4.5 · 왼쪽 목차 · 흑연 유리)

/// 설정 창 콘텐츠 전부 — 왼쪽 목차(`SettingsSidebar`) + 오른쪽 칸(`CheckSettingsPaneView`). 크기는 **680×480 고정**이다
/// (`SettingsLook.windowSize`). 예전 한 기둥 창의 높이 역사(470 → … → 1035, 관리자 1119)와 `ViewThatFits` 스크롤 대체는
/// 없어졌다: 칸마다 가장 높은 상태가 432pt(`SettingsLook.paneHeightBudget`) 안에 들고, 시험은 칸 하나씩 그려 그 계약을 잰다.
/// 실시간 연결 · 근무 박자 진단 두 줄은 v0.2.48 에 제보(`FeedbackDiagnostics` — 제보에 자동으로 붙는 줄)로 옮겼다. 팀원 전원이
/// 여는 이 창에 다시 두지 않는다.
struct CheckSettingsView: View {
    let store: WorkTimerStore

    /// 렌더 스냅샷 전용 시드. nil 이면 화면에 뜰 때 실제 로그인 항목 상태를 읽는다(앱 경로).
    /// 값을 주면 SMAppService 를 **한 번도** 건드리지 않는다.
    private let launchAtLoginSeed: Bool?

    /// 캐릭터 선택을 읽고 쓰는 도메인. 시험은 자기 suite 를 넣어 표준 도메인을 오염시키지 않는다.
    private let characterDefaults: UserDefaults

    init(
        store: WorkTimerStore,
        launchAtLoginSeed: Bool? = nil,
        characterDefaults: UserDefaults = .standard
    ) {
        self.store = store
        self.launchAtLoginSeed = launchAtLoginSeed
        self.characterDefaults = characterDefaults
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            SettingsSidebar(store: store)
            CheckSettingsPaneView(
                store: store, launchAtLoginSeed: launchAtLoginSeed, characterDefaults: characterDefaults
            )
            .padding(.top, SettingsLook.paneTop)
            .padding(.horizontal, SettingsLook.paneSide)
            .padding(.bottom, SettingsLook.paneBottom)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(
            width: SettingsLook.windowSize.width, height: SettingsLook.windowSize.height, alignment: .topLeading
        )
        .background(SettingsLook.background)
        // 툴팁 말풍선 레이어(v0.3.25) — 설정 창 루트. 창을 채우는 프레임·배경 뒤라 말풍선 자리가 창 전체다.
        .checkTooltipLayer()
        .appUserAvatarCharacters(from: store)
    }
}

/// 오른쪽 칸 하나(제목 + 묶음). `pane` 을 주면 그 칸을, 안 주면 스토어가 고른 칸을 그린다.
/// 칸 안 하위 화면(AI › 다른 기기 · 서버 연결 · 차단 · 계정 › 계정 삭제)도 여기서 갈린다 — 목차는 그대로, 오른쪽 자리만 바뀐다.
/// ★ 시험은 이 뷰를 `SettingsLook.paneContentWidth` 폭으로 칸마다 그려 높이가 `paneHeightBudget`(432) 안인지 잰다.
struct CheckSettingsPaneView: View {
    let store: WorkTimerStore
    private let pane: SettingsPane?
    private let launchAtLoginSeed: Bool?
    private let characterDefaults: UserDefaults

    @State private var launchAtLogin: Bool

    init(
        store: WorkTimerStore,
        pane: SettingsPane? = nil,
        launchAtLoginSeed: Bool? = nil,
        characterDefaults: UserDefaults = .standard
    ) {
        self.store = store
        self.pane = pane
        self.launchAtLoginSeed = launchAtLoginSeed
        self.characterDefaults = characterDefaults
        _launchAtLogin = State(initialValue: launchAtLoginSeed ?? false)
    }

    private var current: SettingsPane { pane ?? store.settingsPane }

    var body: some View {
        Group {
            switch (current, store.settingsSubpage) {
            case (.ai, .remoteScanner?):
                CheckRemoteScannerSettingsPage(store: store)
            case (.account, .accountDeletion?):
                CheckAccountDeletionSettingsPage(store: store, embedded: true)
            case (.account, .signedInDevices?):
                CheckSignedInDevicesSettingsPage(store: store)
            case (.work, .weeklyGoal?):
                CheckWeeklyGoalSettingsPage(store: store)
            default:
                paneBody
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .onAppear {
            // 시드가 있으면 시스템에 묻지 않는다(렌더/테스트 경로).
            if launchAtLoginSeed == nil {
                launchAtLogin = LoginItemRegistrar.isLaunchAtLoginEnabled()
            }
        }
    }

    private var paneBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(current.title)
                .font(SettingsLook.titleFont)
                .foregroundStyle(SettingsLook.primaryText)
                .padding(.bottom, SettingsLook.titleGap)
                .accessibilityAddTraits(.isHeader)
            switch current {
            case .profile: profilePane
            case .work: workPane
            case .rank: rankPane
            case .ai: aiPane
            case .account: accountPane
            case .iphone: iphonePane
            }
        }
    }

    // MARK: 프로필

    @ViewBuilder
    private var profilePane: some View {
        if store.session == nil {
            signedOutCard
        } else {
            VStack(alignment: .leading, spacing: SettingsLook.groupGap) {
                SettingsGroup {
                    AvatarRemovalSettingsRow(store: store)
                    SettingsHairline()
                    DisplayNameSettingsRow(store: store)
                    SettingsHairline()
                    StatusMessageSettingsRow(store: store)
                }
                if store.myCenter != nil {
                    SettingsGroup { CenterSettingsRow(store: store) }
                }
                if store.ultraUnlimited {
                    SettingsGroup {
                        CheckCharacterSettingsRow(
                            catalog: CheckCharacter3DScene.catalog,
                            selection: CharacterSelection(
                                defaults: characterDefaults,
                                catalog: CheckCharacter3DScene.catalog
                            ),
                            onChosen: { _ in store.pushSelectedCharacter(announcesFailure: true) }
                        )
                    }
                }
                Text(SettingsPaneCopy.enterSaves)
                    .font(SettingsLook.smallFont)
                    .foregroundStyle(SettingsLook.secondaryText)
                    .padding(.horizontal, 2)
            }
            // 소속 센터는 줄이 없을 때도 받아야 줄이 생긴다(센터 있는 사람만 줄이 선다).
            .task { await store.loadMyCenterIfNeeded() }
        }
    }

    private var signedOutCard: some View {
        VStack(spacing: 5) {
            Image(systemName: "person")
                .font(.system(size: 18))
                .foregroundStyle(Color(settingsHex: 0x6E6F77))
                .padding(.bottom, 3)
                .accessibilityHidden(true)
            Text(SettingsPaneCopy.signedOutTitle)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SettingsLook.primaryText)
            Text(SettingsPaneCopy.signedOutDetail)
                .font(SettingsLook.smallFont)
                .foregroundStyle(SettingsLook.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 20)
        .padding(.bottom, 18)
        .settingsGlass()
        .accessibilityElement(children: .combine)
    }

    // MARK: 근무

    /// A48(12-08): '주간 목표' 절은 응답을 받았고 서버 스위치가 켜졌을 때(디버그는 미리 보기)만 선다. 아니면 지금 칸 그대로(아래 else).
    @ViewBuilder
    private var workPane: some View {
        if store.weeklyGoalSettingsRowShown {
            VStack(alignment: .leading, spacing: 0) {
                workSwitches
                SettingsGroupHeader(title: WeeklyGoalText.section)
                    .padding(.top, 16)
                SettingsGroup { WeeklyGoalSettingsEntryRow(store: store) }
            }
        } else {
            workSwitches
        }
    }

    private var workSwitches: some View {
        SettingsGroup {
            // 자동 **종료** 스위치는 일부러 없다(사장님 결정 2026-09-15) — WorkTimerStore.autoWorkStartEnabled 주석.
            SettingsSwitchRow(
                title: SettingsPaneCopy.autoStart,
                detail: SettingsPaneCopy.autoStartDetail,
                note: SettingsPaneCopy.autoStartNote,
                isOn: autoWorkStartBinding
            )
            SettingsHairline()
            WorkShortcutRecorderRow(store: store)
            SettingsHairline()
            PopoverShortcutRecorderRow(store: store)
            SettingsHairline()
            SettingsSwitchRow(
                title: SettingsPaneCopy.launchAtLogin,
                detail: SettingsPaneCopy.launchAtLoginDetail,
                isOn: launchAtLoginBinding
            )
            SettingsHairline()
            SettingsSwitchRow(
                title: SettingsPaneCopy.todo,
                detail: SettingsPaneCopy.todoDetail,
                tip: SettingsPaneCopy.todoTip,
                isOn: todoBinding
            )
        }
    }

    // MARK: 순위 공개

    private var rankPane: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsRankMatrix(
                store: store,
                tokenGroup: tokenUsagePublicBinding,
                miniGroup: miniGamePublicBinding,
                tokenGlobal: globalRankBinding(.token),
                miniGlobal: globalRankBinding(.minigame)
            )
            if store.showsRankScopePicker {
                Text(SettingsPaneCopy.rankNote)
                    .font(SettingsLook.smallFont)
                    .foregroundStyle(SettingsLook.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 2)
            }
        }
        .task(id: store.showsRankScopePicker) {
            if store.showsRankScopePicker { await store.loadRankVisibilityIfNeeded() }
        }
    }

    // MARK: AI

    private var aiPane: some View {
        VStack(alignment: .leading, spacing: SettingsLook.groupGap) {
            SettingsGroup {
                if store.macEdition.asksBeforeReadingAITools {
                    SettingsSwitchRow(
                        title: AIToolConsentSettingsText.title,
                        detail: AIToolConsentSettingsText.detail,
                        tip: SettingsPaneCopy.consentTip,
                        isOn: aiToolDataConsentBinding
                    )
                }
                if store.showsTokenCollectionSwitch {
                    if store.macEdition.asksBeforeReadingAITools { SettingsHairline() }
                    SettingsSwitchRow(
                        title: SettingsPaneCopy.tokenCollect,
                        detail: GroupAccountCopy.consentSettingsDetail,
                        tip: SettingsPaneCopy.tokenCollectTip,
                        isOn: tokenCollectionBinding
                    )
                }
                if !store.macEdition.asksBeforeReadingAITools {
                    if store.showsTokenCollectionSwitch { SettingsHairline() }
                    RemoteScannerSettingsEntryRow(store: store)
                }
            }
            SettingsGroup {
                if store.aiLimits.configurableProviders.isEmpty {
                    VStack(spacing: 4) {
                        Text(SettingsPaneCopy.limits)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SettingsLook.primaryText)
                        Text(SettingsPaneCopy.limitsEmpty)
                            .font(SettingsLook.smallFont)
                            .foregroundStyle(SettingsLook.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .accessibilityElement(children: .combine)
                } else {
                    AILimitVisibilitySettingsRows(store: store)
                }
            }
        }
    }

    // MARK: 차단 · 계정

    private var accountPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            CheckBlockedPeopleSettingsPage(store: store)
            SettingsGroupHeader(title: SettingsPaneCopy.accountHeader)
                .padding(.top, 16)
            SettingsGroup {
                // A45(12-08): 목록을 받은 뒤에만 선다(처음 받기 전 · 되돌린 서버면 이 묶음은 지금 그대로).
                if store.signedInDevicesMenuShown {
                    SignedInDevicesSettingsEntryRow(store: store)
                    SettingsHairline()
                }
                HStack(spacing: 12) {
                    SettingsRowLabel(title: AccountDeletionText.entry, tip: SettingsPaneCopy.deleteTip)
                    Spacer(minLength: 8)
                    SettingsDangerOutlineButton(title: SettingsPaneCopy.deleteButton, enabled: store.session != nil) {
                        store.openAccountDeletionSettings()
                    }
                }
                .settingsRow()
            }
        }
    }

    // MARK: 아이폰 · 약관

    private var iphonePane: some View {
        VStack(alignment: .leading, spacing: SettingsLook.groupGap) {
            SettingsGroup { IOSAppInstallSettingsRow() }
            SettingsGroup { SettingsLegalLinks() }
        }
    }

    // MARK: 바인딩

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { launchAtLogin },
            set: { wanted in launchAtLogin = LoginItemRegistrar.applyUserToggle(wanted) }
        )
    }

    private var autoWorkStartBinding: Binding<Bool> {
        Binding(
            get: { store.autoWorkStartEnabled },
            set: { store.setAutoWorkStartEnabled($0) }
        )
    }

    private var todoBinding: Binding<Bool> {
        Binding(
            get: { store.isTodoEnabled },
            set: { store.setTodoEnabled($0) }
        )
    }

    private var tokenUsagePublicBinding: Binding<Bool> {
        Binding(
            get: { store.tokenUsagePublic },
            set: { store.setTokenUsagePublic($0) }
        )
    }

    private var tokenCollectionBinding: Binding<Bool> {
        Binding(
            get: { store.tokenUsageCollect },
            set: { on in Task { @MainActor in await store.setTokenCollection(on) } }
        )
    }

    private func globalRankBinding(_ board: RankBoardKind) -> Binding<Bool> {
        Binding(
            get: { store.rankGlobalSwitch(board) == true },
            set: { on in Task { @MainActor in await store.setGlobalRankVisibility(board, on: on) } }
        )
    }

    private var miniGamePublicBinding: Binding<Bool> {
        Binding(
            get: { store.miniGamePublic },
            set: { store.setMiniGamePublic($0) }
        )
    }

    private var aiToolDataConsentBinding: Binding<Bool> {
        Binding(
            get: { store.aiToolDataConsent },
            set: { store.setAIToolDataConsent($0) }
        )
    }
}

// MARK: - 순위 공개 2×2 표

/// (AI 토큰 · 미니게임) × (내 그룹 · 전체). 전체 열은 서버 값을 받기 전엔 '···'. 그룹 개편 전(legacy)이면 열 하나("공개").
/// 스위치마다 접근성 이름은 '줄 · 열', 힌트는 예전 줄 설명 글 전부(`GroupRankCopy`).
private struct SettingsRankMatrix: View {
    let store: WorkTimerStore
    let tokenGroup: Binding<Bool>
    let miniGroup: Binding<Bool>
    let tokenGlobal: Binding<Bool>
    let miniGlobal: Binding<Bool>

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let columnWidth: CGFloat = 84

    private var scoped: Bool { store.showsRankScopePicker }

    var body: some View {
        SettingsGroup {
            HStack(spacing: 0) {
                Text(SettingsPaneCopy.rankHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, SettingsLook.rowSide)
                Text(scoped ? SettingsPaneCopy.rankGroup : SettingsPaneCopy.rankLegacy)
                    .frame(width: Self.columnWidth)
                if scoped {
                    Text(SettingsPaneCopy.rankGlobal)
                        .frame(width: Self.columnWidth)
                }
            }
            .font(SettingsLook.smallFont)
            .foregroundStyle(SettingsLook.secondaryText)
            .frame(height: 32)
            .accessibilityHidden(true)
            SettingsHairline()
            row(
                symbol: "sparkles", title: SettingsPaneCopy.rankToken,
                group: tokenGroup,
                groupDetail: scoped ? GroupRankCopy.tokenGroupDetail : SettingsPaneCopy.legacyTokenDetail,
                global: tokenGlobal, globalDetail: GroupRankCopy.tokenGlobalDetail
            )
            SettingsHairline()
            row(
                symbol: "list.bullet", title: SettingsPaneCopy.rankMini,
                group: miniGroup,
                groupDetail: scoped ? GroupRankCopy.miniGroupDetail : SettingsPaneCopy.legacyMiniDetail,
                global: miniGlobal, globalDetail: GroupRankCopy.miniGlobalDetail
            )
        }
    }

    private func row(
        symbol: String, title: String,
        group: Binding<Bool>, groupDetail: String,
        global: Binding<Bool>, globalDetail: String
    ) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsLook.secondaryText)
                    .frame(width: 16)
                    .accessibilityHidden(true)
                Text(title)
                    .font(SettingsLook.rowFont)
                    .foregroundStyle(SettingsLook.primaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, SettingsLook.rowSide)
            cellSwitch(group, label: "\(title) · \(scoped ? SettingsPaneCopy.rankGroup : SettingsPaneCopy.rankLegacy)", hint: groupDetail)
                .frame(width: Self.columnWidth)
            if scoped {
                Group {
                    if store.showsGlobalRankSwitches {
                        cellSwitch(global, label: "\(title) · \(SettingsPaneCopy.rankGlobal)", hint: globalDetail)
                    } else {
                        Text(SettingsPaneCopy.rankPending)
                            .font(SettingsLook.rowFont)
                            .foregroundStyle(SettingsLook.secondaryText)
                            .accessibilityLabel("\(title) · \(SettingsPaneCopy.rankGlobal) 불러오는 중")
                    }
                }
                .frame(width: Self.columnWidth)
            }
        }
        .frame(minHeight: SettingsLook.rowHeight)
    }

    private func cellSwitch(_ isOn: Binding<Bool>, label: String, hint: String) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            SettingsSwitchTrack(isOn: isOn.wrappedValue, reduceMotion: reduceMotion)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel(label)
        .accessibilityValue(isOn.wrappedValue ? "켜짐" : "꺼짐")
        .accessibilityAddTraits(.isToggle)
        .accessibilityHint(hint)
    }
}


// MARK: - 문구

/// 맥 앱스토어 판 설정의 AI 기록 읽기 동의 행 문구.
enum AIToolConsentSettingsText {
    static let title = "AI 사용 기록 읽기"
    static let detail = "이 맥의 AI 코딩 도구 기록에서 토큰 숫자만 세어 순위에 올려요. 끄면 읽지도 올리지도 않아요."
}

/// 설정 머리 줄 링크의 문구.
enum SettingsLegalText {
    static let privacy = "개인정보 처리방침"
    static let terms = "이용약관"
}

// MARK: - 처리방침 · 이용약관 줄 (v0.3.51 → 0.4.5 아이폰 · 약관 칸)

/// 처리방침 · 약관 두 줄(누르면 브라우저로). 예전엔 '일반' 머리 줄의 파란 글자 고리였다 — 창을 열면 제일 먼저 걸리던 자리에서
/// 아이폰 · 약관 칸으로 옮겼다(심사 지침 5.1.1(i) "앱 안에서 쉽게 찾을 수 있게"는 목차 한 칸으로 지킨다).
struct SettingsLegalLinks: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        linkRow(SettingsLegalText.privacy) { openURL(CheckAppLinks.privacyPolicy) }
        SettingsHairline()
        linkRow(SettingsLegalText.terms) { openURL(CheckAppLinks.termsOfService) }
    }

    private func linkRow(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                    .font(SettingsLook.rowFont)
                    .foregroundStyle(SettingsLook.primaryText)
                Spacer(minLength: 8)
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
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isLink)
    }
}
