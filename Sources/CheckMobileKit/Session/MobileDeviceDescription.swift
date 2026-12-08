import CheckCore
import Foundation
#if canImport(UIKit)
import UIKit
#endif

// 〔A45 · 1.0.25〕 '로그인한 기기' 목록에 보일 이 폰의 이름 · 모델 · 판(계약 앱 몫 2 · 대표 #d_z4QSuTzlzLFN "기기 이름은 기기에 설정된 이름 그대로").
// 이름 `UIDevice.current.name`(iOS 16+ 는 권한 없이 'iPhone' 같은 일반 이름이 온다 — 그대로) · 모델 `utsname().machine`(`iPhone15,2`) ·
// 판 `UIDevice.current.systemVersion`. 못 얻은 값은 nil(지어내지 않는다 — 기억 device-identity-must-not-be-invented).
// 앱 시작이 세션 스토어에 한 번 건다. 시험 · 데모 · 위젯은 걸지 않는다(망 0).
package enum MobileDeviceDescription {
    @MainActor
    package static func current() -> SignedInDeviceDescription {
        #if canImport(UIKit)
        SignedInDeviceDescription(rawName: UIDevice.current.name, rawModel: machine(), rawOSVersion: UIDevice.current.systemVersion)
        #else
        SignedInDeviceDescription(rawName: nil, rawModel: nil, rawOSVersion: nil)
        #endif
    }

    /// 하드웨어 모델 식별자(`iPhone15,2`). 시뮬레이터면 `SIMULATOR_MODEL_IDENTIFIER`(없으면 nil — `arm64` 같은 값을 모델로 보내지 않는다).
    package static func machine() -> String? {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"], !simulated.isEmpty { return simulated }
        var info = utsname()
        uname(&info)
        let raw = withUnsafeBytes(of: &info.machine) { buffer in
            String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
        }
        guard raw.hasPrefix("iPhone") || raw.hasPrefix("iPad") || raw.hasPrefix("iPod") else { return nil }
        return raw
    }
}

public extension MobileAppModel {
    /// 앱 델리게이트가 didFinishLaunching 에서 한 번 — 등록 `ok` 뒤 이 폰의 이름 · 모델 · 판을 적게 한다. 데모는 걸지 않는다.
    func installDeviceDescriber() {
        guard !context.isDemo else { return }
        context.session.deviceDescriber = { MobileDeviceDescription.current() }
    }
}
