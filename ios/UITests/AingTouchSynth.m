#import "AingTouchSynth.h"
#import <XCTest/XCTest.h>
#import <objc/message.h>

@implementation AingTouchPath {
    id _path;
}

- (nullable instancetype)initAt:(CGPoint)point offset:(double)offset {
    self = [super init];
    Class cls = NSClassFromString(@"XCPointerEventPath");
    SEL sel = NSSelectorFromString(@"initForTouchAtPoint:offset:");
    if (!cls || ![cls instancesRespondToSelector:sel]) { return nil; }
    _path = ((id (*)(id, SEL, CGPoint, double))objc_msgSend)([cls alloc], sel, point, offset);
    return _path ? self : nil;
}

- (void)moveTo:(CGPoint)point at:(double)offset {
    ((void (*)(id, SEL, CGPoint, double))objc_msgSend)(_path, NSSelectorFromString(@"moveToPoint:atOffset:"), point, offset);
}

- (void)liftAt:(double)offset {
    ((void (*)(id, SEL, double))objc_msgSend)(_path, NSSelectorFromString(@"liftUpAtOffset:"), offset);
}

- (id)raw {
    return _path;
}

@end

BOOL AingSynthesizeTouches(NSArray<AingTouchPath *> *paths, long long interfaceOrientation, NSString **why) {
    Class recordClass = NSClassFromString(@"XCSynthesizedEventRecord");
    SEL initSel = NSSelectorFromString(@"initWithName:interfaceOrientation:");
    SEL synthSel = NSSelectorFromString(@"eventSynthesizer");
    if (!recordClass || ![recordClass instancesRespondToSelector:initSel] || ![XCUIDevice.sharedDevice respondsToSelector:synthSel]) {
        if (why) { *why = @"합성기 없음(XCSynthesizedEventRecord · eventSynthesizer)"; }
        return NO;
    }
    id record = ((id (*)(id, SEL, NSString *, long long))objc_msgSend)([recordClass alloc], initSel, @"aing-multi-touch", interfaceOrientation);
    for (AingTouchPath *path in paths) {
        ((void (*)(id, SEL, id))objc_msgSend)(record, NSSelectorFromString(@"addPointerEventPath:"), [path raw]);
    }
    id synthesizer = ((id (*)(id, SEL))objc_msgSend)(XCUIDevice.sharedDevice, synthSel);
    __block BOOL done = NO, ok = NO;
    __block NSError *failure = nil;
    void (^completion)(BOOL, NSError *) = ^(BOOL result, NSError *error) { ok = result; failure = error; done = YES; };
    ((void (*)(id, SEL, id, id))objc_msgSend)(synthesizer, NSSelectorFromString(@"synthesizeEvent:completion:"), record, completion);
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:30];
    while (!done && deadline.timeIntervalSinceNow > 0) {
        [NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    if (why && !(done && ok)) { *why = failure.localizedDescription ?: (done ? @"합성 실패" : @"30초 안에 끝나지 않음"); }
    return done && ok;
}
