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

// MARK: - AI 리밋 표시 설정 (v0.3.47)

/// 설정 → AI 리밋. 마스터 하나 + **연동된** 제공자마다 한 줄.
///
/// ## 마스터를 끄면 하위 줄은 **흐려진다 — 사라지지 않는다**
/// 근거 셋:
///  ① 사라지면 스위치 하나를 누르는 순간 절의 높이가 **네 줄씩** 줄어든다. 이 절이 붙은 설정 본문은 이미
///     창보다 높아 스크롤하는 상태라(`body` 의 ViewThatFits 주석 — 실측 1014~1086pt 대 창 884pt),
///     하위 줄이 통째로 없어지면 스크롤 길이와 그 아래 내용의 자리가 같이 튄다. 스위치를 누른 사람의
///     화면이 그 자리에서 움직이는 셈이다.
///  ② 사라지면 "Claude 만 꺼 두고 Codex 는 켜 뒀다"는 내 선택이 화면에서 지워진다. 마스터를 다시 켤 때
///     무엇이 켜질지 **미리** 보여 주는 쪽이 정직하다(그래서 하위 줄은 `isProviderOn` 을 그린다 —
///     마스터를 끈 순간 셋이 전부 꺼진 것처럼 보이는 `isEnabled` 가 아니다).
///  ③ 흐려짐은 "지금은 못 바꾼다"를 말하고 사라짐은 "그런 설정이 없다"를 말한다. 하위 줄은 없어진 것이
///     아니라 마스터에 가려진 것이다.
///
/// ## 제공자 이름은 `displayName` 이다("Claude Code" 가 아니다)
/// 승인된 스케치는 `Claude Code` 로 적혀 있었지만, 팝오버 카드·툴팁·폰·위젯이 그 제공자를 부르는 이름은
/// `AILimitProvider.displayName`(= `Claude`)이다. 설정과 카드가 같은 것을 다른 이름으로 부르면 사용자는
/// 둘을 **다른 물건**으로 읽는다(`AILimits.swift` 의 displayName 주석과 같은 근거) — 그래서 어휘를 하나로 둔다.
private struct AILimitVisibilitySettingsRows: View {
    let store: WorkTimerStore

    var body: some View {
        CheckSettingsToggleRow(
            title: "AI 사용량 리밋 보기",
            detail: "끄면 사용량을 읽지도 올리지도 않아요. 아이폰·위젯에서도 사라져요.",
            isOn: masterBinding
        )
        VStack(alignment: .leading, spacing: 10) {
            ForEach(store.aiLimits.configurableProviders, id: \.self) { provider in
                AILimitProviderToggleRow(
                    title: provider.displayName,
                    isOn: providerBinding(provider)
                )
            }
            Text("연동 안 된 도구는 여기 안 보여요.")
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        // 들여쓰기가 "이 줄들은 위 스위치에 딸렸다"를 말하는 유일한 단서다(구분선을 두면 형제로 읽힌다).
        .padding(.leading, 16)
        .disabled(!store.aiLimits.visibility.masterEnabled)
        .opacity(store.aiLimits.visibility.masterEnabled ? 1 : 0.4)
        // 기기 목록을 **여기서** 받아 온다(이 묶음은 절이 보이는 동안 늘 그려진다). 고르개 줄에 붙이면
        // 맥이 한 대로 보이는 동안 영영 안 불려, 둘째 맥이 생겨도 고르개가 나타나지 않는다.
        .task { await store.loadAILimitDevicesIfNeeded() }
        // 맥이 두 대 이상일 때만 선다. 그 줄은 **형제**다(위 스위치들에 딸린 것이 아니라 다른 질문이다) —
        // 그래서 들여쓰기 밖이고 구분선으로 가른다.
        if store.aiLimits.showsMainDevicePicker {
            PanelDivider()
            AILimitMainDeviceSettingsRow(store: store)
        }
    }

    /// 두 바인딩 모두 **스토어 세터 한 쌍**으로만 간다(`WorkTimerStoreAILimits`). 여기서 `aiLimits` 를
    /// 직접 만지면 "끈 순간 서버 행을 비운다"가 설정 화면을 거친 변경에만 빠지고, 그 누락은 조용하다.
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

/// 하위 줄 — **설명 없이 이름만**. 스위치 모양은 `CheckSettingsToggleRow` 와 같은 스타일을 쓴다(한 절 안에서
/// 두 종류의 스위치가 되면 그 둘이 다른 종류의 설정처럼 읽힌다).
///
/// 설명을 안 붙이는 까닭: 제공자 이름이 곧 설명이고(무엇이 켜지는지는 마스터 줄의 설명이 이미 말했다),
/// 셋에 두 줄씩 붙으면 그만큼 본문이 더 길어져 설정 창을 더 많이 스크롤하게 된다.
private struct AILimitProviderToggleRow: View {
    let title: String
    @Binding var isOn: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(CheckTheme.primaryText)
        }
        .toggleStyle(CheckSettingsToggleStyle(reduceMotion: reduceMotion))
    }
}

/// '폰·위젯에 보여줄 맥' 고르개 (v0.3.47).
///
/// ## 왜 이 줄이 필요한가
/// 서버는 이미 `(user_id, device_id, provider)` 로 기기별로 저장하는데 폰·위젯이 "제공자당 최신 하나"로
/// 접고 있었다. 그 접기가 "맥 A 에서 껐는데 맥 B 값이 이겨 되살아난다"를 만들었다. 폰 카드는 기기별로
/// 전부 드러내고, **위젯 미디움은 자리가 좁아 한 대만** 그린다 — 그 한 대를 고르는 자리가 여기다.
///
/// ## ★ 맥이 **한 대뿐이면 이 줄을 숨긴다**(근거 넷)
///  ① 고를 것이 없는 고르개는 권한에 대한 거짓말이다. 칩이 하나면 누를 수 있는 유일한 선택이 이미 눌린
///     상태이고, 그 줄이 하는 말은 "당신은 아무것도 정할 수 없다"뿐이다.
///  ② 기본값이 이미 그 한 대다(`AILimitMainDeviceRule` — 안 골랐으면 가장 최근에 일한 맥). 그래서 숨겨도
///     동작이 한 글자도 다르지 않다. 보이든 안 보이든 폰은 같은 맥을 그린다.
///  ③ 이 창은 높이 계약으로 서 있고(절이 붙은 본문은 이미 창 884pt 보다 높아 스크롤한다 — `body` 주석의
///     실측표) 리밋을 쓰는 사람 대부분은 맥 한 대다. 그 다수에게 60pt 를 더 스크롤하게 할 값이 ①·② 때문에 0 이다.
///  ④ 목록을 아직 못 받은 동안(설정 창을 연 직후 · 조회 실패)도 같은 분기로 덮인다 — 빈 고르개가
///     "내 맥이 하나도 없다"로 읽히는 순간이 아예 없다.
/// 두 대가 되는 순간 저절로 나타난다(둘째 맥이 행을 올린 뒤 이 창을 다시 열면).
///
/// ## ★ `Picker`/`Menu` 가 아니라 도형+Text 버튼이다
/// 승인된 스케치는 `[ Mac mini ▾ ]` 드롭다운이었지만, 이 저장소의 렌더 검증(`ImageRenderer`)은 `Menu`·
/// `Picker`·`TextField` 를 **노란 상자**로 그린다 — 그 자리는 픽셀 커버리지가 0 이라 잘림·겹침·색 결함을
/// 스냅샷이 영영 못 본다(실측: 그래서 한 색 결함이 8일간 안 잡혔다). 도형+Text 는 그대로 찍힌다.
/// 색 문법은 `CheckCharacterSettingsRow` 와 **같다**(고른 것 = gaugeGradient, 나머지 = trackFill + border).
///
/// ## ★★ 칩 한 줄이 아니라 **목록**이다 (v0.3.47 P2 — 실증으로 잡은 결함)
/// 초안은 칩을 `HStack` 한 줄에 넣고 `frame(maxWidth: 160)` + 말줄임으로 뒀다(줄바꿈도 가로 스크롤도 없다).
/// 칩이 남는 폭을 나눠 가지므로 글자 자리가 2대 136pt → **3대 81.3** → 4대 53.5 → 5대 36.8 로 줄고,
/// 꼬리까지 붙은 머리글(`Mac mini (A1B2)` = 95.3pt)은 **3대에서 이미 꼬리부터 잘렸다** — 같은 이름 두 맥이
/// 글자 그대로 같아져 **고를 수가 없다**(신고된 4대보다 한 대 이르다. 4대에서는 `사무실 iMac` 같은 평범한
/// 이름조차 못 쓴다). 고르개는 **그 둘을 가르는 것이 존재 이유인 화면**이고, 이름 없는 옛 맥 둘
/// (`이름 모를 맥 9F8E`/`2B1C`)도 같은 꼴이었다.
/// 지금은 한 줄에 한 대씩이고, 이름 자리가 **기기 수와 무관하다**(예산·근거는 `AILimitDevicePickerBudget`).
/// 세로가 자라는 것은 괜찮다 — 이 창의 본문은 v0.3.47 부터 넘치면 스크롤한다(`CheckSettingsView.body`).
///
/// ## 이름이 겹치면 식별자 꼬리를 붙인다 — 그 꼬리는 **잘리지 않는 자리**에 있다
/// 맥 미니 두 대는 시스템 설정 이름이 글자 그대로 같다. 맥들은 서로를 모르므로 가르는 일은 **읽는 쪽**이
/// 한다(`AILimitDeviceRoster.displayNameParts`) — 겹치지 않는 이름에는 아무것도 붙지 않는다.
/// ★ 이름(최대 64 스칼라)은 한 줄에 못 드는 날이 있고, 그때 말줄임이 먹는 자리가 **뒤**다. 꼬리를 합쳐 적으면
///   거기가 바로 꼬리 자리라 두 줄이 글자까지 똑같아진다. 그래서 꼬리는 따로 세우고 `fixedSize` 로 못 박는다
///   (폰 카드 머리글과 **같은 수리** — `MeAILimitsTable.deviceNameRow`).
struct AILimitMainDeviceSettingsRow: View {
    let store: WorkTimerStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text("폰·위젯에 보여줄 맥")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                Text("아이폰 위젯은 맥 한 대만 보여줘요. 맥 팝오버는 늘 그 맥 자신의 값이에요.")
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    // 좁혀도 말줄임 대신 줄바꿈(이 창의 설명 줄 규약).
                    .fixedSize(horizontal: false, vertical: true)
            }
            devicePicker
        }
    }

    /// 맥 목록. 순서의 주인은 `AILimitDeviceRoster.fold` 다(최근에 일한 순) — 여기서 다시 정렬하면 그 사실이
    /// 두 곳에 적히고, 갈리는 날 기본 선택과 첫 줄이 조용히 어긋난다.
    @ViewBuilder
    var devicePicker: some View {
        let names = AILimitDeviceRoster.displayNameParts(store.aiLimits.devices)
        let selected = store.aiLimits.effectiveMainDevice?.deviceID
        VStack(alignment: .leading, spacing: AILimitDevicePickerBudget.rowGap) {
            ForEach(store.aiLimits.devices) { device in
                deviceRow(
                    device,
                    parts: names[device.deviceID] ?? AILimitDeviceNameParts(base: device.baseName, tail: nil),
                    isOn: device.deviceID == selected
                )
            }
        }
    }

    /// 줄 하나. **스토어 함수 하나로만** 간다(`WorkTimerStoreAILimits.setAILimitMainDevice`) — 여기서
    /// `aiLimits` 를 직접 만지면 서버에 쓰는 일이 빠지고, 그 누락은 조용하다(설정 창만 바뀌고 폰은 그대로다).
    @ViewBuilder
    func deviceRow(_ device: AILimitDevice, parts: AILimitDeviceNameParts, isOn: Bool) -> some View {
        Button {
            Task { await store.setAILimitMainDevice(device.deviceID) }
        } label: {
            HStack(spacing: AILimitDevicePickerBudget.itemGap) {
                // 이름은 **이쪽이** 잘린다(겹쳐도 같은 글자다).
                Text(parts.base)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let tail = parts.tail {
                    // ★ 꼬리는 자르지 않는다: `fixedSize` 는 "줄이지 마라", `layoutPriority` 는 "먼저 가져가라".
                    //   하나만 두면 긴 이름 앞에서 꼬리가 눌리거나 `…` 로 바뀐다 — 그 순간 두 줄이 똑같아진다.
                    Text(AILimitDeviceNameParts.tailText(tail))
                        .lineLimit(1)
                        .fixedSize()
                        .layoutPriority(1)
                }
                Spacer(minLength: AILimitDevicePickerBudget.itemGap)
                // 고른 줄의 표시. **자리는 늘 비워 둔다** — 줄마다 이름 자리가 달라지면 같은 이름 두 대가
                // 서로 다른 지점에서 잘려, 선택이 바뀔 때마다 그 차이가 사라진다(가르는 단서가 못 된다).
                Image(systemName: "checkmark")
                    .font(.caption.weight(.bold))
                    .frame(width: AILimitDevicePickerBudget.checkWidth)
                    .opacity(isOn ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(isOn ? Color.white : CheckTheme.primaryText)
            .padding(.horizontal, AILimitDevicePickerBudget.rowHorizontalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: AILimitDevicePickerBudget.rowHeight)
            .background {
                if isOn {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(CheckTheme.gaugeGradient)
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(CheckTheme.trackFill)
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(CheckTheme.border, lineWidth: 1))
                }
            }
        }
        .buttonStyle(.plain)
        // 이름과 꼬리는 그리기 사정으로 나뉘었다 — 듣는 사람에게는 한 이름이다.
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}

/// 별명 행. **토글이 아니다** — 주 1회 쿨타임과 중복 금지가 걸린 서버 검증 값이라 스위치로 만들 수 없다.
///
/// 예전 팝오버 인라인 편집기(v0.2.32 에 삭제)와 달리 **스토어 편집 상태를 공유하지 않는다**:
/// `store.isEditingDisplayName` / `store.displayNameDraft` 는 팀 목록 행이 폴링 재구성에도 살아남게
/// 하려고 스토어에 둔 값이라, 설정 창이 그걸 같이 쓰면 설정 창을 여는 것만으로 팝오버의 내 행이
/// 편집 모드로 바뀐다. 여기서는 로컬 초안을 쓰고, 스토어에는 **규칙(잠금·저장)만** 물어본다.
/// 별명 설명 한 줄(순수 — 문 두 갈래).
enum DisplayNameSettingsCopy {
    static func caption(groupWording: Bool) -> String {
        groupWording
            ? "그룹 현황과 순위판에 보이는 이름이에요. 한 번 바꾸면 일주일 동안 다시 못 바꿔요."
            : "팀 목록과 순위판에 보이는 이름이에요. 한 번 바꾸면 일주일 동안 다시 못 바꿔요."
    }
}

private struct DisplayNameSettingsRow: View {
    let store: WorkTimerStore

    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text("별명")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                // 그룹 개편(DV-09): 그룹 화면 문이 열렸으면 '그룹'으로(legacy 는 지금 글자 그대로).
                Text(DisplayNameSettingsCopy.caption(groupWording: store.showsGroupScreens))
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                TextField("별명", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                    .foregroundStyle(CheckTheme.primaryText)
                    .tint(CheckTheme.accent)
                    .lineLimit(1)
                    .disabled(isFieldDisabled)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(CheckTheme.fieldFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(CheckTheme.border, lineWidth: 1)
                    )
                    // 여기엔 focusEffectDisabled 를 걸지 않는다 — 입력칸은 커서가 어디 있는지 보여야 쓴다.
                    // 이 칸이 선 창을 조합 확정 문에 알려 준다(`save()` 첫 줄이 이 창의 조합을 확정한다).
                    .background(FeedbackReplyWindowAnchor(slot: .settingsDisplayName).frame(width: 0, height: 0))
                    .onSubmit(save)
                    .accessibilityLabel("별명")
                saveButton
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(notice)
                    .font(.caption2)
                    // 쿨타임/도움말까지 빨갛게 칠하지 않는다 — 스토어가 "실패 사유인가"를 따로 들고 있다.
                    .foregroundStyle(isNoticeError ? CheckTheme.danger : CheckTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                // 서버는 코드포인트로 센다(char_length). 그래핌으로 세면 클라가 통과시킨 이름을 서버가 거절한다.
                Text("\(normalizedDraft.unicodeScalars.count)/\(WorkTimerStore.displayNameMaxLength)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(isOverLength ? CheckTheme.danger : CheckTheme.secondaryText)
                    .fixedSize()
            }
        }
        .onAppear {
            draft = store.displayName
            // 잠금은 '주 단위' 경계라 티커에 붙이지 않는다 — 창을 여는 이 순간에만 재평가한다(스토어 규약).
            store.refreshDisplayNameLock()
        }
        .onChange(of: store.displayName) { old, new in
            // 서버가 정규화해 돌려준 값(또는 다른 맥에서 바꾼 값)으로 되맞춘다. 사용자가 이미 고쳐 쓰고
            // 있는 중이면 건드리지 않는다 — 타이핑 중인 글자를 빼앗지 않기 위한 가드다.
            if normalizedDraft == WorkTimerStore.normalizedDisplayName(old) { draft = new }
        }
    }

    @ViewBuilder
    private var saveButton: some View {
        Button(action: save) {
            Text("저장")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 28)
                .background {
                    // 저장 가능할 때만 스위치와 같은 그라디언트로 물든다 — 창 안에서 색이 곧 '가능'의 신호다.
                    if canSave {
                        Capsule().fill(CheckTheme.gaugeGradient)
                    } else {
                        Capsule().fill(CheckTheme.trackFill)
                            .overlay(Capsule().strokeBorder(CheckTheme.border, lineWidth: 1))
                    }
                }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(!canSave)
        .opacity(canSave ? 1 : 0.55)
        .checkTooltip(store.isDisplayNameLocked ? "일주일에 한 번만 바꿀 수 있어요" : "별명 저장")
    }

    private var normalizedDraft: String {
        WorkTimerStore.normalizedDisplayName(draft)
    }

    private var isOverLength: Bool {
        normalizedDraft.unicodeScalars.count > WorkTimerStore.displayNameMaxLength
    }

    private var isFieldDisabled: Bool {
        store.isDisplayNameLocked || store.isUpdatingDisplayName
    }

    /// 저장 왕복 중에도 잠근다 — 연타로 두 번째 요청이 나가면 쿨타임을 태운 채 실패한다(스토어 주석의 사고).
    private var canSave: Bool {
        guard !isFieldDisabled, !normalizedDraft.isEmpty, !isOverLength else { return false }
        return normalizedDraft != WorkTimerStore.normalizedDisplayName(store.displayName)
    }

    /// 다시 바꿀 수 있는 시각. 서버가 준 값을 우선하고, 없으면 마지막 변경 + 쿨타임으로 계산한다.
    private var unlockDate: Date? {
        store.displayNameAvailableAt
            ?? store.displayNameChangedAt.map { WorkTimerStore.displayNameUnlockDate(changedAt: $0) }
    }

    /// 안내 한 줄 우선순위: 스토어가 세운 사유(중복/길이/쿨타임) > 잠금 안내 > 기본 도움말.
    private var notice: String {
        if let stored = store.displayNameNotice { return stored }
        if store.isDisplayNameLocked, let unlockDate {
            return WorkTimerStore.displayNameCooldownMessage(availableAt: unlockDate)
        }
        return "\(WorkTimerStore.displayNameMaxLength)자까지 · 다른 사람과 겹칠 수 없어요"
    }

    private var isNoticeError: Bool {
        if store.displayNameNotice != nil { return store.isDisplayNameNoticeError }
        return isOverLength
    }

    private func save() {
        // ★ **조합을 먼저 확정한다**(`FeedbackReplySend` — 제보 답장 칸과 같은 문). 별명은 한글이라 마지막 음절이
        //   조합 중인 채로 [저장]·Enter 가 오면 그 음절이 `draft` 에 아직 없다(사용자 신고 2026-09-14: "닉네임
        //   변경할때 … 마지막 글자 입력 반영 안되는 버그"). 확정은 동기라 바로 아래 `canSave`·`draft` 가 화면에
        //   보이던 이름 전체를 읽는다. 두 줄의 순서를 바꾸지 마라.
        FeedbackReplySend.commitActiveComposition(slot: .settingsDisplayName)
        guard canSave else { return }
        Task { @MainActor in
            // 최종 판정자는 서버다. 성공하면 서버가 실제로 저장한 값으로 입력칸을 되맞춘다
            // (클라 정규화와 한 글자라도 다르면 다음 폴링에서 이름이 눈앞에서 바뀌는 깜빡임이 된다).
            if await store.updateDisplayName(draft) {
                draft = store.displayName
            }
        }
    }
}

// MARK: - 상태메시지 행 (v0.3.51)

/// 상태메시지 행 — 40자 한 줄 · 비우고 저장하면 지운다 · 쿨타임 없음. 별명 행과 같은 관용구다:
/// **로컬 초안**을 쓰고(스토어 편집 상태를 공유하지 않는다), 스토어에는 규칙(저장)만 묻고, 저장 전에 **한글 조합을 먼저 확정**한다.
///
/// 높이는 **한 가지**다: 제목 한 줄 · 입력 줄(28) · 안내/카운터 한 줄. 안내 문구는 전부 한 줄에 들도록 짧게 썼다
/// (`StatusMessageText` — 카드 안쪽 폭 328 에서 caption2 한 줄). 결과 문구가 바뀌어도 행이 안 자라므로 설정 창 높이 계약이
/// 상태에 흔들리지 않는다 — V0351 이 가장 긴 문구를 띄운 행과 평소 행의 높이가 같은지를 그려서 되묻는다.
struct StatusMessageSettingsRow: View {
    let store: WorkTimerStore

    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(StatusMessageText.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(CheckTheme.primaryText)
            HStack(spacing: 8) {
                TextField(StatusMessageText.placeholder, text: $draft)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                    .foregroundStyle(CheckTheme.primaryText)
                    .tint(CheckTheme.accent)
                    .lineLimit(1)
                    .disabled(store.isUpdatingStatusMessage)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(CheckTheme.fieldFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(CheckTheme.border, lineWidth: 1)
                    )
                    // 이 칸이 선 창을 조합 확정 문에 알려 준다(`save()` 첫 줄이 이 창의 조합을 확정한다).
                    .background(FeedbackReplyWindowAnchor(slot: .settingsStatusMessage).frame(width: 0, height: 0))
                    .onSubmit(save)
                    .accessibilityLabel(StatusMessageText.title)
                if hasStoredStatus {
                    clearButton
                }
                saveButton
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(notice)
                    .font(.caption2)
                    .foregroundStyle(isNoticeError ? CheckTheme.danger : CheckTheme.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 6)
                // 서버는 코드포인트로 센다(char_length) — 카운터도 서버와 같은 정규화를 거친 길이다.
                Text(StatusMessage.counterText(draft))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(isOverLength ? CheckTheme.danger : CheckTheme.secondaryText)
                    .fixedSize()
            }
        }
        .onAppear {
            // 서버에서 다시 받는 것은 여기가 아니라 창을 열 때마다 도는 `CheckSettingsWindowController.show()` 다
            // (`refreshMyStatusMessageForSettings`) — 이 onAppear 는 창 수명에 한 번뿐이라, 여기서 받으면 폰에서 바꾼 값을 영영 못 본다.
            draft = store.myStatusMessage ?? ""
        }
        .onChange(of: store.myStatusMessage) { old, new in
            // 서버가 정규화해 돌려준 값 · 늦게 도착한 내 값 · 창을 열 때 다시 받은 값(폰에서 바꾼 것)으로 되맞춘다.
            // 사용자가 이미 고쳐 쓰고 있으면 건드리지 않는다.
            if StatusMessage.sanitized(draft) == (old ?? "") { draft = new ?? "" }
        }
    }

    private var hasStoredStatus: Bool { store.myStatusMessage != nil }

    private var isOverLength: Bool { StatusMessage.length(draft) > StatusMessage.maxLength }

    /// 저장할 것이 있는가 — 왕복 중이 아니고 · 길이 안이고 · 지금 값과 다르다(비운 입력은 '지우기'로 다르다).
    private var canSave: Bool {
        guard !store.isUpdatingStatusMessage, !isOverLength else { return false }
        let next: String? = {
            if case .ok(let normalized) = StatusMessage.validate(draft) { return normalized }
            return nil
        }()
        return next != store.myStatusMessage
    }

    /// 안내 한 줄: 스토어가 세운 결과 > 길이 초과 > 기본 도움말.
    private var notice: String {
        if let stored = store.statusMessageNotice { return stored }
        if isOverLength { return StatusMessageText.tooLong(StatusMessage.maxLength) }
        return StatusMessageText.hint
    }

    private var isNoticeError: Bool {
        if store.statusMessageNotice != nil { return store.isStatusMessageNoticeError }
        return isOverLength
    }

    @ViewBuilder
    private var saveButton: some View {
        Button(action: save) {
            Text(StatusMessageText.save)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 28)
                .background {
                    if canSave {
                        Capsule().fill(CheckTheme.gaugeGradient)
                    } else {
                        Capsule().fill(CheckTheme.trackFill)
                            .overlay(Capsule().strokeBorder(CheckTheme.border, lineWidth: 1))
                    }
                }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(!canSave)
        .opacity(canSave ? 1 : 0.55)
        .checkTooltip("상태메시지 저장")
    }

    /// [지우기] — 저장된 상태가 있을 때만 선다. 누르면 입력칸을 비우고 곧바로 지운다(되묻지 않는다: 다시 쓰면 그만이다).
    @ViewBuilder
    private var clearButton: some View {
        Button(action: clear) {
            Text(StatusMessageText.clear)
                .font(.caption.weight(.semibold))
                .foregroundStyle(CheckTheme.secondaryText)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(
                    Capsule().fill(CheckTheme.trackFill)
                        .overlay(Capsule().strokeBorder(CheckTheme.border, lineWidth: 1))
                )
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(store.isUpdatingStatusMessage)
        .checkTooltip("상태메시지 지우기")
    }

    private func save() {
        // ★ **조합을 먼저 확정한다**(별명 행과 같은 문). 마지막 한글 음절이 조합 중인 채로 [저장]·Enter 가 오면 그 음절이
        //   `draft` 에 아직 없다. 확정은 동기라 바로 아래 `canSave`·`draft` 가 화면에 보이던 글 전체를 읽는다. 순서를 바꾸지 마라.
        FeedbackReplySend.commitActiveComposition(slot: .settingsStatusMessage)
        guard canSave else { return }
        let text = draft
        Task { @MainActor in
            if await store.updateStatusMessage(text) {
                // 서버가 실제로 저장한 값(정규화 결과)으로 입력칸을 되맞춘다.
                draft = store.myStatusMessage ?? ""
            }
        }
    }

    private func clear() {
        // 조합 중인 글자가 남아 지운 뒤에 다시 튀어나오지 않게 먼저 확정하고 비운다.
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

/// 프로필 사진을 지워 기본(착용 캐릭터)으로 되돌리는 행.
///
/// **왜 여기인가**(팝오버의 내 아바타 hover 가 아니라): 사진을 올리는 자리는 팀 목록의 내 행이지만, 그 행은
/// **팀에 속한 사람에게만** 있다. 무소속 사용자도 사진을 올릴 수 있고(설정·가입 경로) 그러면 지울 자리가 없어진다.
/// 설정 창은 누구에게나 같은 자리에 있다.
///
/// **왜 alert/sheet/Menu 가 아닌가**: 이 앱의 맥 화면에는 그 관례가 없다(오목 기권·차단 해제 전부 같은 줄에서
/// 확인한다). 그래서 `BlockedPersonRow` 의 2단 확인을 그대로 따른다 — 평소 [기본 캐릭터로 되돌리기] →
/// 누르면 같은 줄이 [취소]+[되돌리기] 로 바뀐다.
///
/// **설명 줄이 곧 결과 줄이다**(별명 행 `DisplayNameSettingsRow.notice` 와 같은 규약): 우선순위는
/// 결과 > 확인 안내 > 기본 설명. 줄을 따로 더 달지 않는 이유는 이 창이 높이 계약을 가진 창이기 때문이다 —
/// 누르는 순간 줄이 하나 생기면 맨 아래 행이 그만큼 잘린다. 대신 세 문구가 같은 폭에서 **몇 줄이 되는지**를
/// `V0336AvatarRemovalTests` 가 실제 카드 안쪽 폭으로 그려서 재고, 가장 높은 상태가 창 예산 안인지 단언한다.
///
/// **사진 유무를 묻지 않는다**: 행은 늘 보이고(로그인 상태면) 늘 눌린다. 사진이 없으면 스토리지가 404 를 내고
/// 코어가 그걸 "없다"로 읽은 뒤 표를 null 로 덮는다(`SupabaseWorkService.removeAvatar`) — "없는 걸 지웠다"도
/// 성공이다. 유무로 잠그면 서버 사진과 화면 사진이 어긋난 사람(캐시·폴링 지연)이 **탈출구를 잃는다**.
///
/// **확인 단계는 스토어가 쥔다**(뷰 `@State` 가 아니다): 설정 창은 닫아도 파괴되지 않아서(`orderOut`)
/// 뷰 로컬이면 확인이 창을 넘어 살아남는다 — 다음에 열면 빨간 [되돌리기]가 이미 무장돼 있다.
/// 창 컨트롤러가 열 때·닫을 때 `store.resetAvatarRemovalRow()` 로 접는다.
struct AvatarRemovalSettingsRow: View {
    /// 이 행이 **평상 상태보다 더 자랄 수 있는 최대치**(pt, 카드 안쪽 폭 328 실측 2026-09-21).
    ///
    /// 설명 줄은 한 줄(46pt)이지만 두 문구에서 **두 줄(59pt)** 이 된다: 확인 안내(`confirmDetail`)와
    /// "파일이 남았어요"(`fileLeftMessage`). 둘 다 사용자가 버튼을 누른 **뒤에야** 나타나므로 설정 화면
    /// 전체 렌더로는 절대 안 잡힌다 — 전체 렌더는 언제나 평상 상태다. 그래서 창 높이 계약
    /// (`CheckSettingsWindowController.defaultContentSize` · `CheckSettingsView.adminContentHeight`)은
    /// **전체 렌더 + 이 값**으로 잡는다. `V0336AvatarRemovalTests` 가 네 상태를 실제 폭으로 그려
    /// 이 숫자를 되묻고, 열린 상태·닫힌 상태가 둘 다 창 예산 안인지 단언한다.
    static let maxExtraHeight: CGFloat = 13

    let store: WorkTimerStore

    var body: some View {
        let isRemoving = store.isRemovingAvatar
        let confirming = store.isConfirmingAvatarRemoval
        // 로그인 전에는 지울 사진도, 지울 권한도 없다. 눌러도 아무 일이 없는 버튼을 두지 않는다(검토 지적 ⑤).
        let signedOut = store.session == nil
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(AvatarRemovalText.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                Text(notice)
                    .font(.caption2)
                    .foregroundStyle(noticeColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if confirming {
                FeedbackSegmentChip(label: AvatarRemovalText.cancel, tint: CheckTheme.accent, isSelected: false) {
                    store.isConfirmingAvatarRemoval = false
                }
                FeedbackPrimaryButton(
                    label: AvatarRemovalText.confirm,
                    enabled: !isRemoving,
                    // 되돌릴 수 없는 동작이라 danger 로 칠한다(차단 확인과 같은 규약).
                    tint: CheckTheme.danger
                ) {
                    store.isConfirmingAvatarRemoval = false
                    store.removeAvatar()
                }
            } else {
                FeedbackPrimaryButton(
                    label: isRemoving ? AvatarRemovalText.inFlight : AvatarRemovalText.action,
                    enabled: !isRemoving && !signedOut
                ) {
                    // 누르는 순간 앞선 결과 한 줄을 치운다 — 안 치우면 새 확인 위에 옛 "되돌렸어요"가 남는다.
                    store.avatarRemovalNotice = nil
                    store.isConfirmingAvatarRemoval = true
                }
                .checkTooltip(signedOut ? AvatarRemovalText.signedOutMessage : AvatarRemovalText.detail)
            }
        }
    }

    /// 한 줄 우선순위: 스토어가 세운 결과 > 로그인 전 안내 > 확인 안내 > 기본 설명(별명 행과 같은 규약).
    private var notice: String {
        if let result = store.avatarRemovalNotice { return result }
        if store.session == nil { return AvatarRemovalText.signedOutMessage }
        if store.isConfirmingAvatarRemoval { return AvatarRemovalText.confirmDetail }
        return AvatarRemovalText.detail
    }

    private var noticeColor: Color {
        if store.avatarRemovalNotice != nil { return store.avatarRemovalNoticeTone.color }
        if store.session == nil { return CheckTheme.secondaryText }
        return store.isConfirmingAvatarRemoval ? CheckTheme.pending : CheckTheme.secondaryText
    }
}

// MARK: - 아이폰 앱 설치 QR 행 (v0.3.40)

/// `[아이폰 앱 / QR 을 찍거나 앱스토어에서 아잉체크 를 검색하세요 · iOS 18 이상]  [QR]`. 소속 센터 행과 같은 골격(제목 +
/// 설명 왼쪽, 값 오른쪽)에서 값 자리에 QR 판이 선다. 스토어를 받지 않는다 — 읽는 것이 상수 둘(주소·문구)뿐이라 어떤 상태에도
/// 같은 그림이고, 그래서 창 높이 계약에 **고정 88pt** 로 들어간다(QR 판 = 72 + 여백 8×2, `AvatarRemovalSettingsRow` 처럼
/// 누르면 자라는 상태가 없다).
///
/// 문구는 `CheckIOSAppText` 한 벌에서만 온다 — 검색어(`storeSearchName`)를 바꿀 일이 생기면 그 한 줄이 이 행과 팝오버
/// 카드 캡션을 함께 바꾼다. 최소 iOS(`CheckAppLinks.iosMinimumVersionText`)를 같이 적는 이유는 구형 아이폰이 QR 을 찍고
/// **나서** "호환되지 않음"을 만나지 않게 하기 위해서다.
struct IOSAppInstallSettingsRow: View {
    /// QR 한 변(pt). 팝오버 카드와 같은 값 — 근거는 `AppNoticeCard.qrSide` 주석(가장 촘촘한 맥 화면에서 14.4mm).
    static let qrSide: CGFloat = AppNoticeCard.qrSide
    /// 주소가 고정이라 그림도 고정이다 — 창을 여닫을 때마다 다시 굽지 않는다.
    private static let qrImage: CGImage? = CheckQRCode.image(for: CheckAppLinks.iosAppStore.absoluteString)

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(CheckIOSAppText.settingsTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                Text(CheckIOSAppText.settingsDetail)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    // 창을 좁혀도 말줄임 대신 줄바꿈한다(이 창의 설명 줄 규약).
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            // 생성이 실패하면(고정 주소라 사실상 없다) 빈 상자 대신 자리를 비운다 — 설명의 검색어가 남은 길이다.
            if let image = Self.qrImage {
                CheckQRCodeView(image: image, side: Self.qrSide)
                    .accessibilityLabel("아이폰 앱 설치 QR 코드")
            }
        }
        .accessibilityElement(children: .contain)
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
        case .conflict: return "macOS 단축키와 겹쳐요. 다른 키로 바꿔 주세요."
        case .failed: return "단축키를 등록하지 못했어요."
        }
    }

    var tone: Tone {
        switch self {
        case .recording: return .hint
        case .rejected, .rejectedSystem: return .retry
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
                    colors: [Color.white.opacity(isPressed ? 0.07 : 0.13), Color.white.opacity(0.05)],
                    startPoint: .top, endPoint: .bottom
                )
            )
            // 기록 중 테두리·후광은 켜짐 스위치의 도착점 색(accent)과 같은 문법 — "지금 이 칸이 듣고 있다".
            .overlay(shape.strokeBorder(isRecording ? CheckTheme.accent : CheckTheme.border, lineWidth: isRecording ? 1.5 : 1))
            // 키캡의 아랫면. 눌리면 사라져 손끝에 '들어갔다'가 붙는다.
            .shadow(color: .black.opacity(isPressed ? 0 : 0.40), radius: 0, x: 0, y: 1.5)
            .shadow(color: CheckTheme.accent.opacity(isRecording ? 0.34 : 0), radius: 6)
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

/// 단축키 기록 행: `[키캡: 지금 조합] [기본값으로]` + 상태 한 줄. 설정 창의 '근무 시작·종료 단축키' 스위치 바로 아래에 붙는다.
///
/// ★ **TextField·Picker·Menu 를 쓰지 않는다.** 이 저장소의 렌더 검증(ImageRenderer)은 그 셋을 노란 상자(255,204,0)로
///   그려, 그 자리는 픽셀 커버리지가 0이 된다 — 키캡이 잘리거나 겹쳐도 스냅샷이 영영 못 본다. 버튼 + 도형 + Text 만 쓴다.
///   입력도 TextField 로 받지 않는다: 조합 키는 글자가 아니고, 한글 입력 상태에서는 TextField 가 조합 중 글자를 삼킨다.
///   받는 쪽은 로컬 키 모니터다(`WorkShortcutRecordingSession`).
///
/// ★ 기록을 끝내는 문이 **전부** 있어야 한다. 기록 중에는 전역 등록이 내려가 있어서 하나라도 빠지면 전역 단축키가
///   앱을 다시 켤 때까지 멈춘다: 수락·esc(세션) · 키캡 다시 누름(여기) · 15초 시간 초과 · 앱 비활성(세션) ·
///   스위치 끄기·사라짐(여기) · 설정 창 닫기(`CheckSettingsWindowController.close()`·`windowWillClose`).
struct WorkShortcutRecorderRow: View {
    let store: WorkTimerStore
    let session: WorkShortcutRecordingSession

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
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                keycap
                if store.workShortcut != .default {
                    resetButton
                }
                Spacer(minLength: 0)
            }
            if let notice {
                Text(notice.text)
                    .font(.caption2)
                    .foregroundStyle(color(for: notice.tone))
                    // 좁혀도 말줄임 대신 줄바꿈(이 창의 설명 줄 규약).
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        // 기록이 뷰 밖의 문(창 닫기·시간 초과)으로 끝났으면 모니터도 걷는다(세션의 end 는 멱등).
        .onChange(of: store.isRecordingWorkShortcut) { _, recording in
            if !recording { session.end() }
        }
        // 기록 중에 스위치를 끄면 키캡이 비활성이 되어 '다시 눌러 끝내기'가 막힌다 — 그 순간 여기서 끝낸다.
        .onChange(of: store.workShortcutEnabled) { _, enabled in
            if !enabled { session.end() }
        }
        .onDisappear { session.end() }
        // 행이 처음 나타날 때 전역 등록을 다시 판정한다. 겹침(.conflict)은 등록 결과가 아니라 그 순간의 시스템 목록으로만 알 수
        // 있어서, 시스템 설정에서 겹치는 단축키를 끄고 온 사람에게는 누가 다시 물어야 풀린다. 창을 닫았다 다시 열 때는 이 뷰가
        // 창에 붙은 채라 onAppear 가 다시 오지 않으므로 그 문은 `CheckSettingsWindowController.show()` 가 맡는다(두 곳에서 부르는 이유).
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
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isRecording ? CheckTheme.accent : CheckTheme.primaryText)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 12)
                .frame(minWidth: 92)
                .frame(height: 28)
        }
        .buttonStyle(WorkShortcutKeycapButtonStyle(isRecording: isRecording))
        // 창이 열릴 때 첫 포커스 링이 키캡 위에 사각으로 겹치는 것을 막는다(이 창의 기존 규약 — 스위치 주석).
        .focusEffectDisabled()
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        // 기호(⌃⌥⌘)는 VoiceOver 가 제대로 못 읽는다 — 낭독용 문장을 준다.
        .accessibilityLabel(isRecording ? "새 조합을 누르세요" : store.workShortcut.spokenDescription)
        .accessibilityHint(isRecording ? "esc 로 취소해요" : "눌러서 새 조합을 기록해요")
    }

    private var resetButton: some View {
        Button {
            // 기록 중에 누르면 기록부터 끝낸다 — 안 그러면 기본값이 저장된 뒤에도 전역 등록이 내려가 있다.
            session.end()
            store.resetWorkShortcut()
        } label: {
            Text("기본값으로")
                .font(.caption.weight(.semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 12)
                .frame(height: 26)
                .background {
                    // 캐릭터 칩의 '안 고른' 모양과 같은 문법(trackFill + border).
                    Capsule().fill(CheckTheme.trackFill)
                        .overlay(Capsule().strokeBorder(CheckTheme.border, lineWidth: 1))
                }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .checkTooltip("\(WorkShortcut.default.displayString) 로 되돌려요")
        .accessibilityLabel("기본값으로 되돌리기")
        .accessibilityValue(WorkShortcut.default.spokenDescription)
    }

    private func color(for tone: WorkShortcutRecorderNotice.Tone) -> Color {
        switch tone {
        case .hint: return CheckTheme.secondaryText
        case .retry: return CheckTheme.pending
        case .danger: return CheckTheme.danger
        }
    }
}

// MARK: - 소속 센터 행 (v0.3.13) — 읽기 전용

// 행이 그릴 세 가지 상태(`CenterSettingsRowState`)는 코어 `CenterLabel.swift` 에 있다(폰 나 → 설정도 같은 판정을 쓴다 — 폰 1.0.16).

/// 소속 센터 행. **읽기 전용이다** — 피커도 버튼도 PATCH 도 없다(위 열거형 주석에 근거).
/// 토글 행과 같은 좌우 구조(제목·설명 열 + 우측 값)라 '내 정보' 카드 안에서 층이 맞는다.
private struct CenterSettingsRow: View {
    let store: WorkTimerStore

    private var state: CenterSettingsRowState {
        CenterSettingsRowState.of(loaded: store.myCenterLoaded, center: store.myCenter)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("소속 센터")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                Text(state.caption)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    // 창을 좁혀도 말줄임 대신 줄바꿈한다(토글 행과 같은 규약).
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            // 값은 절대 줄이지 않는다 — 좁힐 때 접혀야 하는 것은 설명이고 이 두 글자가 아니다.
            Text(state.value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
                .fixedSize()
                .accessibilityLabel("소속 센터 \(state.value)")
        }
        // 창을 열 때 아직 모르면 여기서 묻는다. 로그인 직후 설정 로드가 blip 으로 실패하면 그 함수는
        // 래치에 걸려 다시 안 돌아 이 행이 그 세션 내내 '불러오는 중'에 멈춘다 — 여기가 그 복구 경로다.
        // 이미 알고 있으면 스토어가 즉시 반환하므로 여닫아도 왕복은 늘지 않는다.
        .task { await store.loadMyCenterIfNeeded() }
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

/// 착용 캐릭터 선택 행. **관리자에게만 보인다** — 호출부(`CheckSettingsView`)가 `store.ultraUnlimited` 로 가린다.
///
/// ★ 왜 `Picker`/`Menu` 가 아니라 버튼 줄인가. 이 저장소의 렌더 검증은 `ImageRenderer` 로 잘림·겹침을
///   픽셀로 보는데, `Menu`·`TextField` 는 그 렌더러에서 **노란 상자**로 그려진다(실측 — 그 자리는 픽셀
///   커버리지가 0이라 색 결함이 8일간 안 잡혔다). 피커로 만들면 이 행은 스냅샷에서 보이지 않는 것과 같다.
///   칩(캡슐) 버튼 줄은 순수 도형+Text 라 그대로 찍힌다. 모양은 별명 행의 [저장] 버튼과 같은 문법이다
///   (고른 것 = gaugeGradient, 나머지 = trackFill + border).
///
/// ★ 로컬 저장이 이기면 `onChosen` 으로 **서버에도 민다**(definer RPC `set_character`).
///   `ultraUnlimited` 는 표시 깃발이지 권한이 아니다 — 무엇이 보이는지는 정해도 무엇이 바뀌는지는 서버가 정한다.
struct CheckCharacterSettingsRow: View {
    let catalog: CharacterCatalog
    let selection: CharacterSelection
    /// 되그릴 쪽에 알리는 통로. 테스트가 자기 인스턴스를 넣어 전역을 안 건드린다.
    var broadcast: CharacterSelectionBroadcast = .shared
    /// 저장이 이긴 뒤 한 번. 서버에 밀어 넣는 자리다(`CheckCharacterPanel.onChosen` 과 같은 규약).
    var onChosen: (String) -> Void = { _ in }

    /// 눌린 칩을 즉시 옮기기 위한 로컬 거울. 진짜 값은 `selection` 에 있다 —
    /// 저장이 **거절되면 여기도 안 움직인다**(화면만 바뀌었다가 조용히 되돌아가는 거짓말을 만들지 않는다).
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
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text("캐릭터")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                Text("오버레이와 메뉴바에 나오는 내 캐릭터예요.")
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    // 좁혀도 말줄임 대신 줄바꿈(이 창의 설명 줄 규약).
                    .fixedSize(horizontal: false, vertical: true)
            }
            // 목록 순서의 주인은 카탈로그다(`allIDs` 가 **아잉 먼저**, 나머지는 id 정렬).
            // 여기서 다시 정렬하면 폴백 대상이 첫 칸이라는 사실이 두 곳에 적히고, 갈리는 날 조용히 어긋난다.
            // 칩이 줄어들 만큼 줄어도 행 폭을 넘치면(v0.3.77 빼빼로로 내장이 일곱 — 칩 13개) **앞을 붙잡고 뒤를 자른다**: 넘친 HStack 은
            // 가운데 정렬로 양쪽이 잘려 첫 칸(아잉 — 폴백 대상, 대개 고른 칩)이 통째로 화면 밖으로 밀렸다(V0316 '진짜 칩' 시험이 잡았다).
            // 넘치지 않을 때의 모양(칩이 '…' 로 줄어 한 줄에 다 선다)은 그대로다. 관리자 전용 행이다(`store.ultraUnlimited`).
            // minWidth 0 이 핵심이다 — 빼면 틀이 넘친 자식의 폭을 하한으로 삼아 행 전체가 넓어지고 도로 가운데로 밀린다(실측).
            HStack(spacing: 6) {
                ForEach(catalog.allIDs, id: \.self) { id in
                    chip(id)
                }
                Spacer(minLength: 0)
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .clipped()
        }
    }

    @ViewBuilder
    private func chip(_ id: String) -> some View {
        let isOn = id == selectedID
        Button {
            // 저장이 이긴 경우에만 칩을 옮긴다.
            if CheckCharacterPicker.choose(id, selection: selection, broadcast: broadcast) {
                selectedID = id
                onChosen(id)
            }
        } label: {
            Text(catalog.manifest(id: id)?.displayName ?? id)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isOn ? Color.white : CheckTheme.primaryText)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(height: 26)
                .background {
                    if isOn {
                        Capsule().fill(CheckTheme.gaugeGradient)
                    } else {
                        Capsule().fill(CheckTheme.trackFill)
                            .overlay(Capsule().strokeBorder(CheckTheme.border, lineWidth: 1))
                    }
                }
        }
        .buttonStyle(.plain)
        // 창이 열릴 때 첫 포커스 링이 캡슐 위에 사각으로 겹치는 것을 막는다(이 창의 기존 규약).
        .focusEffectDisabled()
        .accessibilityLabel(catalog.manifest(id: id)?.displayName ?? id)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Settings window body

/// 설정 창 본문. **"한 번 정하고 잊는" 것만** 담는다.
///
/// 배경: 설정이 팝오버 본문·토큰 순위판·할 일 보드 창·전원 버튼 롱프레스 메뉴 네 군데로 흩어져,
/// 만든 사람조차 못 찾는 항목이 생겼다(실사용 신고). 여기 모으는 기준은 **빈도**다 —
/// 집중 모드처럼 하루에도 몇 번 켜고 끄는 것, 보드 배경 진하기처럼 대상을 보면서 조절해야 하는 것은
/// 일부러 뺐다. 그건 쓰던 자리에 있어야 쓸 수 있다.
struct CheckSettingsView: View {
    let store: WorkTimerStore

    /// 렌더 스냅샷 전용 시드. nil 이면 화면에 뜰 때 실제 로그인 항목 상태를 읽는다(앱 경로).
    /// 값을 주면 SMAppService 를 **한 번도** 건드리지 않는다 — ImageRenderer 검증이 시스템 상태에
    /// 의존하지 않게 하는 유일한 방법이다(onAppear 는 렌더러에서 도는 보장이 없다).
    private let launchAtLoginSeed: Bool?

    /// 캐릭터 선택을 읽고 쓰는 도메인. 기본값 `.standard` 라 앱 전체(오버레이·메뉴바·미니게임)가 같은
    /// 선택을 보고, 테스트는 자기 suite 를 넣어 **표준 도메인을 오염시키지 않는다** — 병렬로 도는 다른
    /// 스위트가 아잉 픽셀을 재고 있어서, 여기서 표준에 쓰면 그쪽이 간헐적으로 빨개진다.
    private let characterDefaults: UserDefaults

    @State private var launchAtLogin: Bool

    init(
        store: WorkTimerStore,
        launchAtLoginSeed: Bool? = nil,
        characterDefaults: UserDefaults = .standard
    ) {
        self.store = store
        self.launchAtLoginSeed = launchAtLoginSeed
        self.characterDefaults = characterDefaults
        _launchAtLogin = State(initialValue: launchAtLoginSeed ?? false)
    }

    /// 창을 붙일 쪽(창 배선 담당)이 참고할 기본 폭. 설명 한 줄이 두 줄로 접히지 않는 최소치 근처다.
    static let preferredWidth: CGFloat = 380

    /// **관리자 화면**(캐릭터 선택기가 붙은 상태)의 실측 콘텐츠 높이(pt, preferredWidth 에서) — **가장 높은 상태**로 잰다.
    ///
    /// 일반 사용자 화면은 단축키 등록이 정상일 때 624pt, 단축키 안내 한 줄(macOS 단축키 겹침 · 등록 실패 · 기록 중 · 기록 거절)이 보이면 643pt 다
    /// (v0.3.23 '근무 시작·종료 단축키' 묶음 포함) — 선택기는 `store.ultraUnlimited` 뒤에 있어 한 픽셀도 안 쓴다.
    /// 관리자에게만 캐릭터 행(칩 한 줄 + 설명 한 줄 + 구분선)이 붙어 **89pt** 가 더 붙는다: 713 / 732(실측 2026-09-15).
    ///
    /// 왜 713 이 아니라 732 인가: 설정 창은 관리자에게 열 때 창을 **이 값까지** 키운다(`growForAdminContentIfNeeded`).
    /// 안내 한 줄이 없는 쪽으로 잡으면 겹침·실패 안내가 뜨는 순간 맨 아래 캐릭터 칩 줄이 19pt 잘린다.
    ///
    /// ⚠️ **창 높이 계약(`CheckSettingsWindowController.defaultContentSize.height`)보다 크다.** 그래서 창 쪽이
    ///    관리자일 때만 열면서 이 값까지 키운다. `V0316CharacterPickerTests` 가 가장 높은 상태를 그려 이 숫자를 되묻는다.
    ///
    /// v0.3.34: '내 정보'에 [차단한 사람] 행이 붙어 일반 698 / 관리자 787(둘 다 +55, 실측 2026-09-20). 창 계약은 703 이었다.
    ///
    /// v0.3.36: '내 정보'에 [프로필 사진] 행(기본 캐릭터로 되돌리기)이 붙어 전체 렌더가 일반 753 / 관리자 842
    /// (둘 다 +55, 실측 2026-09-21 폭 380)가 됐다. **여기서 끝이 아니다**: 그 행은 [기본 캐릭터로 되돌리기]를
    /// 누르면 확인 안내가 두 줄로 접혀 **+13pt** 자란다(`AvatarRemovalSettingsRow.maxExtraHeight`, 실측 카드 안쪽 폭 328 —
    /// 46 → 59). 확인 단계와 결과 문구는 전체 렌더로는 절대 안 그려지므로(누른 뒤에만 존재한다) 그 13pt 를
    /// 더한 값이 진짜 최악값이다: 842 + 13 = **855**. 창 계약은 771 이었다.
    ///
    /// 더하지 않으면 정확히 이 사고가 난다 — 관리자가 [되돌리기]를 누르는 **그 순간** 맨 아래 캐릭터 칩 줄이 13pt 잘린다.
    ///
    /// v0.3.40: '일반'에 [아이폰 앱] 설치 QR 행(`IOSAppInstallSettingsRow`)이 붙어 전체 렌더가 일반 866 / 관리자 955
    /// (둘 다 **+113** = 구분선 1 + 간격 12×2 + QR 판 88, 실측 2026-09-28 폭 380). 이 행은 누르면 자라는 상태가 없다 —
    /// 최악값은 여전히 되돌리기 확인의 +13 이라 955 + 13 = **968**. 창 계약은 884 다. V0340 이 같은 등식을 되묻는다.
    ///
    /// v0.3.51: '내 정보'의 별명 아래 [상태메시지] 행(`StatusMessageSettingsRow`)이 붙어 전체 렌더가 일반 962 / 관리자 1051
    /// (둘 다 **+96** = 구분선 1 + 간격 12×2 + 행 71, 실측 2026-10-14 폭 380). 행은 누르거나 결과가 떠도 자라지 않는다(안내 한 줄 고정) —
    /// 최악값은 되돌리기 확인의 +13 그대로라 1051 + 13 = **1064**. 창 계약은 980 이고, 화면이 그보다 작으면 창이 화면에서 멈추고 본문이 스크롤된다.
    // 2026-11(aing-scan): [원격 기계 연결] 행 +55 → 1106 + 13 = 1119(실측 2026-11-07 폭 380).
    static let adminContentHeight: CGFloat = 1119

    var body: some View {
        Group {
            if store.showsBlockedPeopleInSettings {
                // 설정 → 차단한 사람(v0.3.34). 설정 본문과 **자리를 바꾼다** — 사람 수만큼 자라는 목록을 본문에 펼치면
                // 이 창의 높이 계약(맨 아래 항목이 안 잘린다)이 사람 수에 묶인다.
                CheckBlockedPeopleSettingsPage(store: store)
            } else if store.showsRemoteScannerInSettings {
                // 설정 → 원격 기계 연결(aing-scan, 2026-11). [차단한 사람]과 같은 자리 바꿈 — 기계 목록·명령이 본문 높이를 먹지 않게.
                CheckRemoteScannerSettingsPage(store: store)
            } else if store.showsAccountDeletionInSettings {
                // 설정 → 계정 삭제(v0.3.51 — 심사 지침 5.1.1(v)). [차단한 사람]과 같은 자리 바꿈이다: 지워지는 것의 목록 ·
                // 비밀번호 · 2단 확인을 본문에 펼치면 본문 높이 계약(창 여유 5pt)이 그만큼 흔들린다. 들어가는 문은 '내 정보'
                // 머리 줄의 [계정 삭제] 하나이고 그 문은 높이를 한 점도 먹지 않는다(`section(_:content:trailing:)`).
                CheckAccountDeletionSettingsPage(store: store)
            } else {
                // ★ 본문은 **들어가면 그대로, 넘치면 스크롤**한다(v0.3.47).
                //
                // ## 왜 필요해졌나 — 창이 꽉 찼다
                // 이 창은 스크롤이 없었고, 그래서 창보다 높아진 콘텐츠는 **잘렸다**. 이 창의 역사가 그 사고의
                // 기록이다(`CheckSettingsWindowController.defaultContentSize` 머리말: 470 → 538 → 648 → 703 →
                // 771 → 884, 그리고 "**다음 행부터는 13" 맥북에어에 안 든다**").
                // v0.3.47 의 'AI 리밋' 절이 그 '다음 행'이었다. 실측(폭 380, 2026-10-07):
                //   연동 없는 맥 **866pt**(지금과 같다) · 제공자 하나 **1014** · 셋 **1086**. 창은 884 다.
                // 창 상수를 올려서는 못 푼다 — 13" 맥북에어의 콘텐츠 상한이 ~903pt 라 1086 은 **화면에 안 든다**.
                // 자리를 아껴 절을 줄이는 길도 없다: 절 뼈대 + 마스터 스위치만으로도 이미 936pt 다.
                //
                // ## 왜 `ScrollView` 를 **그냥 감싸지 않았나** (2026-10-07 실증)
                // 감싸 봤더니 `ImageRenderer` 가 **ScrollView 안을 그리지 않는다**: 높이는 맞게 나오는데
                // 픽셀이 비어, 설정 창을 그려서 재는 기존 검증 셋이 통째로 무음으로 깨졌다
                // (`CheckMenuRenderTests` 의 토글 비트맵 차분 · `DisplayNameUITests` 의 PNG 다이제스트 ·
                //  `V0340` 의 QR 흰 픽셀 수 — 실측 3건 빨강). 그 셋은 이 창의 유일한 그림 그물이라 포기할 수 없다.
                //
                // ## 그래서 `ViewThatFits` 다 — **콘텐츠가** 가르고, 테스트 여부가 가르지 않는다
                // 들어가면 첫 번째(맨몸 본문)가 뽑혀 지금과 **똑같이** 그려지고(그래서 위 그물들이 살아 있다),
                // 안 들어가면 두 번째(ScrollView)로 떨어져 **잘리는 대신 스크롤된다**.
                // 잘림은 조용한 손실이다 — 사용자는 그 행이 있는 줄도 모른다. 스크롤은 보이는 어포던스다.
                // ★ `isRunningTests` 류의 분기로 가르지 **않았다**: 그러면 테스트가 프로덕션과 다른 뷰를 재게 되고,
                //   그건 이 저장소가 반복해 당한 '모양만 재는 테스트'의 가장 비싼 꼴이다.
                // ★ [차단한 사람] 쪽은 감싸지 않는다 — 그 화면은 자기 목록을 스스로 스크롤한다(중첩 금지).
                ViewThatFits(in: .vertical) {
                    settingsSections
                    ScrollView(.vertical) { settingsSections }
                        .scrollBounceBehavior(.basedOnSize)
                }
            }
        }
        .padding(14)
        // 창이 늘어나면 같이 늘고, 좁혀도 설명이 뭉개지지 않는 하한을 준다(창 크기는 배선 쪽 소관).
        // maxHeight 를 열어 두는 것이 핵심이다: 창(648pt)이 콘텐츠보다 높은데 프레임을 콘텐츠 높이로
        // 두면 배경이 그만큼만 칠해지고 창 아래에 시스템 흰 띠가 남는다. 진단 두 줄이 제보로 옮겨 간
        // 뒤(2026-09-10) 그 여백은 더 커졌다 — 그래서 이 한 줄은 더 중요해졌다.
        // 위 정렬(topLeading)은 이 앱의 상단 앵커 규약이기도 하다 — 늘어난 만큼 아래로만 빈다.
        // ★ 폭 하한이 곧 **높이 계약**이다(v0.3.13 에 배운 것). 예전 하한은 320 이었는데, 그 폭에서는
        //   설명 줄 여러 개가 두 줄로 접혀 콘텐츠가 폭에 따라 들쭉날쭉했다 —
        //   실측(2026-09-12, 세 상태 × 별명 안내 세 종류 전부 같은 값):
        //     320 → 517pt · 360 → 504 · 370 → 491 · 375 → 478 · **380 이상 → 465(고정)**.
        //   창 높이 계약은 470 하나인데 콘텐츠가 517 까지 자라면 맨 아래 '소속 센터' 행이 통째로 잘린다.
        //   그래서 하한을 preferredWidth 로 올렸다: 이 폭 위에서는 **어떤 폭에서도 465pt** 라, 높이가
        //   사용자의 드래그에 따라 달라지지 않는다. 하한을 다시 낮추려면 창 높이부터 다시 재라.
        //   v0.3.22: '자동 근무 시작' 행이 붙어 폭 380 에서 **533pt**, 창은 538 이었다. 이 행의 설명은 넓은 폭에서
        //   한 줄로 펴질 수 있어 폭이 커지면 콘텐츠가 같거나 작아진다 — 계약은 여전히 폭 하한에서 잰 값이다.
        //   v0.3.23: '근무 시작·종료 단축키' 묶음이 붙어 폭 380 에서 624pt, 안내 한 줄이 보이면 **643pt**, 창은 648 이다.
        .frame(
            minWidth: Self.preferredWidth, idealWidth: Self.preferredWidth, maxWidth: 520,
            maxHeight: .infinity, alignment: .topLeading
        )
        .background(CheckTheme.background)
        // 툴팁 말풍선 레이어(v0.3.25) — 설정 창 루트. 창을 채우는 프레임·배경 뒤라 말풍선 자리가 창 전체다.
        .checkTooltipLayer()
        // 사람 아바타의 캐릭터 한 표(2026-09-20) — 설정 창 루트(차단한 사람 목록의 아바타가 이 아래다).
        .appUserAvatarCharacters(from: store)
        .onAppear {
            // 시드가 있으면 시스템에 묻지 않는다(렌더/테스트 경로).
            if launchAtLoginSeed == nil {
                launchAtLogin = LoginItemRegistrar.isLaunchAtLoginEnabled()
            }
        }
    }

    /// 설정 본문 두 묶음(일반 · 내 정보). `body` 가 [차단한 사람] 쪽과 자리를 바꾼다(v0.3.34).
    private var settingsSections: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 머리 줄 오른쪽(절 끝의 `trailing:`): 개인정보 처리방침 · 이용약관(v0.3.51 — 심사 지침 5.1.1(i) "앱 안에서 쉽게
            // 찾을 수 있게"). 창을 열면 **맨 위**에 보이는 자리이고, 절 제목과 같은 글자 크기의 한 줄이라 본문 높이가 한 점도 늘지 않는다.
            section("일반") {
                CheckSettingsToggleRow(
                    title: "로그인 시 자동 실행",
                    detail: "맥에 로그인하면 메뉴바에 자동으로 올라와요.",
                    isOn: launchAtLoginBinding
                )
                PanelDivider()
                // 자동 **종료** 스위치는 일부러 없다(사장님 결정 2026-09-15) — WorkTimerStore.autoWorkStartEnabled 주석.
                CheckSettingsToggleRow(
                    title: "자동 근무 시작",
                    detail: "컴퓨터를 5분쯤 쓰면 알아서 근무를 시작해요. 끄면 직접 눌러야 해요.",
                    isOn: autoWorkStartBinding
                )
                PanelDivider()
                // 근무 시작·종료 전역 단축키(v0.3.23). 스위치와 기록 행을 한 묶음(간격 8)으로 둔다 — 카드의 행 간격(12)으로
                // 떨어뜨리면 키캡이 무엇의 키인지 안 읽힌다.
                VStack(alignment: .leading, spacing: 8) {
                    CheckSettingsToggleRow(
                        title: "근무 시작·종료 단축키",
                        detail: "메뉴바를 열지 않아도 이 키로 근무를 시작하거나 끝내요.",
                        isOn: workShortcutEnabledBinding
                    )
                    WorkShortcutRecorderRow(store: store)
                }
                PanelDivider()
                CheckSettingsToggleRow(
                    title: "캐릭터를 눌러 할 일 열기",
                    detail: "켜면 캐릭터 클릭이 할 일 보드를 열고, 끄면 캐릭터가 콕 반응만 해요.",
                    isOn: todoBinding
                )
                PanelDivider()
                // 아이폰 앱 설치 QR(v0.3.40). **상시 노출**이다 — 팝오버 공지를 닫았어도, 공지가 없어도 여기엔 늘 있다
                // (사용자 결정: "이후엔 설정에서 계속 설치 링크 QR코드로 찍을 수 있게"). 주소는 공지의 linkURL 이 아니라
                // `CheckAppLinks.iosAppStore` 다 — 공지는 사라질 수 있고 이 행은 남아야 한다.
                IOSAppInstallSettingsRow()
            } trailing: {
                SettingsLegalLinks()
            }
            // 머리 줄 오른쪽(절 끝의 `trailing:`): [계정 삭제](v0.3.51 — 심사 지침 5.1.1(v)). 로그인했을 때만 선다.
            // ★ 머리 줄 링크는 **절 끝의 꼬리 클로저**로 단다(`section("…") { 본문 } trailing: { 링크 }`). 여는 줄은 다른 절과 같은
            //   `section("내 정보") {` 그대로라 이 줄을 붙잡는 다른 계약(V0351 상태메시지의 '별명 바로 아래')과 부딪히지 않는다 —
            //   이 링크를 떼어 내는 것으로 그 계약을 맞추지 마라(V0351 맥 앱스토어 판이 링크 자리를 되묻는다).
            section("내 정보") {
                DisplayNameSettingsRow(store: store)
                PanelDivider()
                // 상태메시지(v0.3.51 — 사장님: "설정의 별명 옆에서"). 별명 바로 아래다: 둘 다 남에게 보이는 '나'라서.
                StatusMessageSettingsRow(store: store)
                PanelDivider()
                // 사진을 **지우는** 자리(v0.3.36). 올리는 자리는 팝오버 팀 목록의 내 행이지만 그 행은 팀에 속한
                // 사람에게만 있다 — 지우기는 무소속 사용자에게도 있어야 해서 설정에 둔다(행 주석 참고).
                AvatarRemovalSettingsRow(store: store)
                PanelDivider()
                // 맥 앱스토어 판만(v0.3.51): AI 도구 기록 읽기 동의 — 첫 실행 안내에서 고른 값을 여기서 바꾼다. 끄면 **읽지도
                // 올리지도** 않는다(`aiToolDataAllowed`). Developer ID 판에는 이 행이 없다(그 판의 집계는 늘 켜짐이고, 본문 높이도 그대로다).
                if store.macEdition.asksBeforeReadingAITools {
                    CheckSettingsToggleRow(
                        title: AIToolConsentSettingsText.title,
                        detail: AIToolConsentSettingsText.detail,
                        isOn: aiToolDataConsentBinding
                    )
                    PanelDivider()
                }
                // 그룹 개편(AI-01): AI 토큰 숫자 모으기 — 첫 실행 '모을까요'의 답을 여기서 바꾼다(group 모드만, legacy 엔 행이 없다).
                if store.showsTokenCollectionSwitch {
                    CheckSettingsToggleRow(
                        title: GroupAccountCopy.consentSettingsTitle,
                        detail: GroupAccountCopy.consentSettingsDetail,
                        isOn: tokenCollectionBinding
                    )
                    PanelDivider()
                }
                // 그룹 개편(RK-02): group 모드에선 지금 '공개'가 '내 그룹 순위에 보이기'로 이어지고, 아래에 '전체 순위' 스위치가 선다.
                CheckSettingsToggleRow(
                    title: store.showsRankScopePicker ? GroupRankCopy.tokenGroupTitle : "AI 토큰 사용량 공개",
                    detail: store.showsRankScopePicker ? GroupRankCopy.tokenGroupDetail
                        : "끄면 AI 토큰 순위판에서 내 사용량이 다른 사람에게 보이지 않아요.",
                    isOn: tokenUsagePublicBinding
                )
                .task(id: store.showsRankScopePicker) {
                    if store.showsRankScopePicker { await store.loadRankVisibilityIfNeeded() }
                }
                PanelDivider()
                if store.showsGlobalRankSwitches {
                    CheckSettingsToggleRow(
                        title: GroupRankCopy.tokenGlobalTitle,
                        detail: GroupRankCopy.tokenGlobalDetail,
                        isOn: globalRankBinding(.token)
                    )
                    PanelDivider()
                }
                // 원격 기계 연결(aing-scan, 2026-11 — 대표 결정: "스캐너만 설치해서 계정과 연결"). 토큰 공개 바로 아래 —
                // 둘 다 'AI 토큰'에 관한 행이다. 누르면 이 창 본문 자리에 명령·목록이 선다(차단한 사람과 같은 쪽 전환).
                // 앱스토어 판(AI 도구 읽기 동의를 묻는 판)에는 두지 않는다 — 원격 집계는 Developer ID 판의 기능이다.
                if !store.macEdition.asksBeforeReadingAITools {
                    RemoteScannerSettingsEntryRow(store: store)
                    PanelDivider()
                }
                CheckSettingsToggleRow(
                    title: store.showsRankScopePicker ? GroupRankCopy.miniGroupTitle : "미니게임 순위 공개",
                    detail: store.showsRankScopePicker ? GroupRankCopy.miniGroupDetail
                        : "끄면 내 최고기록이 순위표에 안 보이고 올라가지도 않아요.",
                    isOn: miniGamePublicBinding
                )
                PanelDivider()
                if store.showsGlobalRankSwitches {
                    CheckSettingsToggleRow(
                        title: GroupRankCopy.miniGlobalTitle,
                        detail: GroupRankCopy.miniGlobalDetail,
                        isOn: globalRankBinding(.minigame)
                    )
                    PanelDivider()
                }
                CenterSettingsRow(store: store)
                PanelDivider()
                // 설정 → 차단한 사람(v0.3.34). 누르면 이 창의 본문 자리에 목록이 선다(`CheckBlockedPeopleSettingsPage`).
                // 차단을 **거는** 자리는 대화 화면·오목 채팅의 ··· 이고, 여기는 푸는 자리다(폰: 나 → 설정 → 차단한 사람).
                BlockedPeopleSettingsEntryRow(store: store)
                // ★ 관리자에게만 연다(SPEC 2-D). 캐릭터를 파는 **상점이 아직 없다** — 일반 사용자에게
                //   열면 "가진 적 없는 것을 고를 수 있는" 화면이 되고, 그 순간 이 창이 재화 설계보다
                //   앞서 나간다. `ultraUnlimited` 는 서버(`profiles.role = 'admin'`)가 말해 준 사실의
                //   **표시용 사본**이라 판정에는 못 쓰지만, '무엇이 보이는가'를 정하는 데는 이것이 맞다
                //   (무엇이 바뀌는가는 나중에 서버 definer RPC 가 정한다 — 지금은 로컬 선택뿐이다).
                if store.ultraUnlimited {
                    PanelDivider()
                    CheckCharacterSettingsRow(
                        catalog: CheckCharacter3DScene.catalog,
                        selection: CharacterSelection(
                            defaults: characterDefaults,
                            catalog: CheckCharacter3DScene.catalog
                        ),
                        onChosen: { _ in store.pushSelectedCharacter(announcesFailure: true) }
                    )
                }
            } trailing: {
                // 지울 계정이 없으면(로그인 전) 문도 없다.
                if store.session != nil {
                    SettingsHeaderLinkButton(
                        title: AccountDeletionText.entry, tint: CheckTheme.danger,
                        action: { store.openAccountDeletionSettings() }
                    )
                }
            }
            // AI 리밋 표시 설정(v0.3.47 — 사용자 요청: "원하는것만 표시하고, 아예 표시 안할 수도 있게").
            //
            // ★ **연동된 도구가 하나도 없으면 절(節) 자체가 없다** — 자동 감지 규약 그대로다(`AILimitStore` 머리말).
            //   쓰지 않는 사람에게 끌 것도 없는 스위치를 보여 주지 않고, 덕분에 그 사람의 설정 창은 예전과
            //   **한 픽셀도** 다르지 않다(위 ScrollView 주석의 실측표 — 866pt 그대로).
            // ★ **맨 아래**다. 이 절은 연동 상태에 따라 생기고 사라지는 유일한 절이라, 가운데 두면 그 사람이
            //   `Claude Code` 를 지우는 날 아래 두 절이 통째로 위로 올라온다 — 이미 자리를 익힌 행들이 움직인다.
            if !store.aiLimits.configurableProviders.isEmpty {
                section("AI 리밋") {
                    AILimitVisibilitySettingsRows(store: store)
                }
            }
            // ★ 진단 두 줄(초인종·근무 틱)이 **여기 있었다.** 없어진 게 아니라 제보로 **옮겼다**
            //   (2026-09-10, 사용자 지적: "이건 뭐야? 왜 넣은 거야? 빼는 게 맞지 않아?").
            //   다시 만들지 마라 — 진단이 틀렸던 게 아니라 자리가 틀렸다.
            //
            //   설정은 팀원 전원이 여는 화면이고, 그들에게 `idle(disabled) · 재연결 0회` 는 읽을 수 없는
            //   암호문이다. 정작 볼 사람은 운영자인데 신고가 올 때마다 "설정 열어서 하단 두 줄 찍어
            //   보내주세요"를 부탁해야 했다. 지금은 제보를 보내면 그 두 줄이 본문 뒤에 자동으로 붙어
            //   운영자 받은함에 **이미 붙어서** 도착한다(FeedbackDiagnostics — WorkTimerStoreFeedback.swift).
            //   팀원은 "찌르기가 안 와요" 한 줄만 쓰면 되고, 화면은 깨끗해지고 진단은 오히려 잘 된다.
            //
            //   되돌리려는 사람이 알아야 할 사실: 이 창은 648pt 이고 콘텐츠는 가장 높은 상태에서 643pt 다(v0.3.23) — 이제는 자리도
            //   없으니 창 높이부터 다시 재야 한다. 그보다 먼저 없는 것은 이유다.
        }
    }

    @ViewBuilder
    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        section(title, content: content, trailing: { EmptyView() })
    }

    /// 절 하나. 머리 줄 오른쪽(`trailing`)에 **절 제목과 같은 글자 크기**의 링크를 둘 수 있다(v0.3.51) — 같은 크기라 머리 줄
    /// 높이가 그대로이고, 그래서 본문 높이 계약이 흔들리지 않는다(`V0351MacAppStoreEditionTests` 가 높이를 재 되묻는다).
    /// 부르는 모양은 `section("제목") { 본문 } trailing: { 링크 }` 다(본문이 먼저 · 링크는 꼬리) — 여는 줄이 링크 없는 절과 같다.
    @ViewBuilder
    private func section(
        _ title: String, @ViewBuilder content: () -> some View, @ViewBuilder trailing: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(CheckTheme.secondaryText)
                    .padding(.leading, 2)
                Spacer(minLength: 8)
                trailing()
            }
            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panelStyle()
        }
    }

    /// applyUserToggle 이 **사용자 의도까지** 남긴다. setLaunchAtLoginEnabled 만 부르면 끈 사실이
    /// 어디에도 안 남아 다음 실행의 자동 등록이 그대로 되켠다(기본값이 켜짐이 된 뒤로 이 경로가 탈출구다).
    /// 반환값(실상태)을 그대로 대입하는 것도 규약이다 — 권한 등으로 쓰기가 실패하면 스위치가 거짓말한다.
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

    /// 끄는 순간의 기록 종료는 기록 행이 스스로 한다(`WorkShortcutRecorderRow` 의 onChange) — 여기서 세션을 또 만지면
    /// 기록을 끝내는 집이 둘이 된다.
    private var workShortcutEnabledBinding: Binding<Bool> {
        Binding(
            get: { store.workShortcutEnabled },
            set: { store.setWorkShortcutEnabled($0) }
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

    /// 그룹 개편(AI-01) — 토큰 모으기 스위치. 서버 값의 미러(`tokenUsageCollect`)를 그리고, 바꾸면 `set_token_collection`.
    private var tokenCollectionBinding: Binding<Bool> {
        Binding(
            get: { store.tokenUsageCollect },
            set: { on in Task { @MainActor in await store.setTokenCollection(on) } }
        )
    }

    /// 그룹 개편(RK-02) — '전체 순위 공개' 스위치(모르면 꺼짐으로 그린다 — 행은 값을 알 때만 선다).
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

    /// 맥 앱스토어 판의 AI 기록 읽기 동의(v0.3.51). 쓰는 길은 `setAIToolDataConsent` 하나다(첫 실행 안내와 같은 문).
    private var aiToolDataConsentBinding: Binding<Bool> {
        Binding(
            get: { store.aiToolDataConsent },
            set: { store.setAIToolDataConsent($0) }
        )
    }
}

// MARK: - 설정 머리 줄 링크 (v0.3.51)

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

/// 절 머리 줄 오른쪽에 서는 작은 링크 하나. **절 제목과 같은 글자**(caption2)라 머리 줄이 자라지 않는다.
struct SettingsHeaderLinkButton: View {
    let title: String
    var tint: Color = CheckTheme.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(tint)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel(title)
    }
}

/// '일반' 머리 줄의 [개인정보 처리방침 · 이용약관]. 누르면 기본 브라우저가 GitHub Pages 문서를 연다(폰과 같은 주소).
struct SettingsLegalLinks: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(spacing: 6) {
            SettingsHeaderLinkButton(title: SettingsLegalText.privacy) {
                openURL(CheckAppLinks.privacyPolicy)
            }
            Text("·")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(CheckTheme.secondaryText)
                .accessibilityHidden(true)
            SettingsHeaderLinkButton(title: SettingsLegalText.terms) {
                openURL(CheckAppLinks.termsOfService)
            }
        }
    }
}
