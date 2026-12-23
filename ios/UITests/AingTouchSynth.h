// 두 손가락 터치 합성(UI 시험 번들 전용 — 앱에는 안 들어간다).
// XCUITest 공개 API 는 한 손가락 누르기 · 끌기만 있다. XCTest 안의 사건 합성기(XCPointerEventPath · XCSynthesizedEventRecord ·
// XCUIDevice.eventSynthesizer)를 이름으로 불러 손가락 여럿을 한 기록에 싣는다(WebDriverAgent 가 여러 손가락 몸짓에 쓰는 길).
// 입력 연결 검토 12-22 IOS-2: B 판 폰의 주 조작([던지기] 누른 채 다른 손가락 끌기)을 아이폰 웹뷰에서 실제로 잰다.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// 손가락 하나의 길: 닿음(시각 offset 초) → 옮김들 → 뗌.
@interface AingTouchPath : NSObject
- (nullable instancetype)initAt:(CGPoint)point offset:(double)offset;
- (void)moveTo:(CGPoint)point at:(double)offset;
- (void)liftAt:(double)offset;
@end

/// 손가락 길 여럿을 한 번에 합성한다. 합성기가 없거나(새 Xcode 에서 이름이 바뀜) 실패하면 NO 와 까닭.
BOOL AingSynthesizeTouches(NSArray<AingTouchPath *> *paths, long long interfaceOrientation, NSString *_Nullable *_Nullable why);

NS_ASSUME_NONNULL_END
