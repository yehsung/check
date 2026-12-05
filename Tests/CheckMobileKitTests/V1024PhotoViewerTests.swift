import CheckCore
import CoreGraphics
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.24 · B03 · 추천 11〕 받은 사진 크게 보기 — 두 손가락 확대 · 끌기 · 두 번 누르기 · [저장]. 안드로이드 판 13 과 같은 수.
@MainActor
@Suite("1.0.24 — 사진 크게 보기 확대 · 저장(B03)", .serialized)
struct V1024PhotoViewerTests {
    typealias R = MessagePhotoZoomRules
    let container = CGSize(width: 400, height: 800)
    var fitted: CGSize { R.fittedSize(image: CGSize(width: 1200, height: 900), in: container) }

    @Test("수: 1~5배 · 맞춘 크기 · 가둠(틀보다 작은 변은 가운데) · 손가락 아래 점은 그 자리 · 두 번 누름 2.5배 ↔ 원래 · [확대] ×1.5 까지 5배")
    func zoomMath() {
        #expect(R.clampScale(0.3) == 1 && R.clampScale(9) == 5 && R.clampScale(.nan) == 1)
        #expect(fitted == CGSize(width: 400, height: 300))
        // 2배: 가로 800 → ±200 까지 · 세로 600 < 800 → 0(가운데).
        #expect(R.clampOffset(CGSize(width: 999, height: 50), scale: 2, fitted: fitted, container: container) == CGSize(width: 200, height: 0))

        // 손가락 아래 점(가운데에서 오른쪽 100)이 2배 뒤에도 그 자리: 그림 점 u = (100 - 0) / 1 → 2배 뒤 화면 = offset + u*2 = 100.
        let pinched = R.zoom(.identity, to: 2, anchor: CGPoint(x: 100, y: 0), fitted: fitted, container: container)
        #expect(pinched.scale == 2 && pinched.offset == CGSize(width: -100, height: 0))
        #expect(pinched.offset.width + 100 * pinched.scale == 100, "손가락 아래 점이 움직였다")
        // 가장자리에서 키우면 가둠이 이긴다(그림 밖 검은 틈이 안 생긴다).
        let edge = R.zoom(.identity, to: 2, anchor: CGPoint(x: -390, y: 0), fitted: fitted, container: container)
        #expect(edge.offset.width == 200)
        // 1배로 돌아오면 가운데.
        #expect(R.zoom(pinched, to: 0.5, anchor: CGPoint(x: 50, y: 50), fitted: fitted, container: container) == .identity)

        let tapped = R.doubleTap(.identity, at: CGPoint(x: 40, y: 0), fitted: fitted, container: container)
        #expect(tapped.scale == 2.5 && tapped.offset.width == -60)
        #expect(R.doubleTap(tapped, at: .zero, fitted: fitted, container: container) == .identity)

        var stepped = MessagePhotoZoom.identity
        var scales: [CGFloat] = []
        for _ in 0..<5 {
            stepped = R.stepIn(stepped, fitted: fitted, container: container)
            scales.append(stepped.scale)
        }
        #expect(scales.map { ($0 * 100).rounded() / 100 } == [1.5, 2.25, 3.38, 5, 5])

        // 끌기: 가둠 안에서만.
        #expect(R.pan(from: CGSize(width: 150, height: 0), by: CGSize(width: 100, height: 300), scale: 2, fitted: fitted, container: container)
                == CGSize(width: 200, height: 0))
    }

    @Test("보이스오버 글: '원래 크기' · '2.5배 확대' · '2배 확대'(정수면 정수) · '5배 확대'")
    func accessibilityText() {
        #expect(R.accessibilityValue(.identity) == "원래 크기")
        #expect(R.accessibilityValue(MessagePhotoZoom(scale: 2.5)) == "2.5배 확대")
        #expect(R.accessibilityValue(MessagePhotoZoom(scale: 2)) == "2배 확대")
        #expect(R.accessibilityValue(MessagePhotoZoom(scale: 3.375)) == "3.4배 확대")
        #expect(R.accessibilityValue(MessagePhotoZoom(scale: 7)) == "5배 확대")
        #expect(MessagePhotoViewerText.saved == "사진을 저장했어요" && MessagePhotoViewerText.saveFailed == MessagePhotoText.viewerSaveFailed,
                "맥 · 안드로이드와 같은 글이 아니다")
    }

    @Test("[저장]: 거절이면 받지 않고 설정 안내 · 못 받으면 실패 · 넣으면 '저장했어요' · 넣기 실패 · 저장하는 동안 다시 누르면 무시 · 한 줄은 2.5초 뒤 걷힘")
    func saveFlow() async {
        var permission = MessagePhotoSaveFlow.Permission.denied
        var added: [Data] = []
        var addResult = true
        let addGate = BaseGate()
        var gateAdds = false
        let noticeGate = BaseGate()
        let flow = MessagePhotoSaveFlow(authorize: { permission }, add: { data in
            added.append(data)
            if gateAdds { await addGate.wait() }
            return addResult
        })
        flow.sleep = { _ in await noticeGate.wait() }
        var fetched = 0

        await flow.save { fetched += 1; return Data([1, 2, 3]) }
        #expect(fetched == 0 && added.isEmpty, "허락 없이 받거나 넣었다")
        #expect(flow.notice?.isError == true && flow.notice?.text.contains("설정 앱 › 아잉체크 › 사진") == true)

        permission = .allowed
        await flow.save { fetched += 1; return nil }
        #expect(flow.notice?.text == "사진을 저장하지 못했어요" && added.isEmpty)

        await flow.save { Data([9, 9]) }
        #expect(added == [Data([9, 9])] && flow.notice?.text == "사진을 저장했어요" && flow.notice?.isError == false, "받은 바이트 그대로가 아니다")

        addResult = false
        await flow.save { Data([7]) }
        #expect(flow.notice?.text == "사진을 저장하지 못했어요" && flow.notice?.isError == true)

        addResult = true
        gateAdds = true
        let first = Task { await flow.save { Data([5]) } }
        _ = await baseWaitUntil { flow.isSaving && addGate.arrivals == 1 }
        var secondReturned = false
        let second = Task { await flow.save { Data([6]) }; secondReturned = true }
        _ = await baseWaitUntil(turns: 40) { secondReturned }
        #expect(secondReturned && added.last == Data([5]) && added.count == 3, "저장하는 동안 다시 눌러 두 장이 들어갔다")
        addGate.open()
        await first.value
        await second.value
        #expect(!flow.isSaving && flow.notice?.text == "사진을 저장했어요")
        noticeGate.open()
        _ = await baseWaitUntil { flow.notice == nil }
        #expect(flow.notice == nil, "한 줄이 걷히지 않았다")
    }

    @Test("원본 받기: 1:1 은 시험 받기(photoDataLoader)를 · 서버 모양이 아니면 받지 않음 / 그룹은 photoFetch · 서버 모양만")
    func originalFetch() async throws {
        let h = await MessagesHarness.make()
        defer { h.tearDown() }
        let path = "\(V1019MessagePhotoTests.peer)/0f8fad5b-d9cb-469f-a165-70867728950e.jpg"
        h.store.photoDataLoader = { asked in Data(asked.utf8) }
        let fetch = try #require(h.store.photoContext.fetchData)
        #expect(try await fetch(path) == Data(path.utf8))
        await #expect(throws: (any Error).self) { try await fetch("../etc/passwd") }

        let groups = GroupsStore()
        var asked: [String] = []
        groups.photoFetch = { p in asked.append(p); return Data([1]) }
        let groupFetch = try #require(groups.photoContext?.fetchData)
        await #expect(throws: (any Error).self) { try await groupFetch("nope") }
        #expect(asked.isEmpty, "서버 모양이 아닌 경로를 받으러 갔다")
    }

    @Test("배선: 크게 보기가 키우는 그림 · [저장](저장 중 잠김) · 단추 바탕 검정 55% · 추가 전용 허락 · Info.plist · project.yml 문구 둘 다")
    func wiring() throws {
        let view = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesConversationView.swift").filter { !$0.isWhitespace }
        #expect(view.contains("ifletimage=context.image(for:photo.path){MessagesZoomablePhoto(image:image)}"))
        #expect(view.contains(".gesture(pinch(fitted:fitted,container:container).simultaneously(with:drag(fitted:fitted,container:container)))"))
        #expect(view.contains(".onTapGesture(count:2,coordinateSpace:.local)"))
        #expect(view.contains(".accessibilityAction(named:Text(MessagePhotoViewerText.zoomIn))"))
        #expect(view.contains(".accessibilityAction(named:Text(MessagePhotoViewerText.zoomReset)){zoom=.identity}"))
        #expect(view.contains(".disabled(saver.isSaving)"))
        #expect(view.contains("Circle().fill(.black.opacity(0.55))") && view.contains("Capsule().fill(.black.opacity(0.55))"),
                "키운 흰 사진 위에서 단추가 묻힌다")
        #expect(view.contains("MessagePhotoSaveFlow(authorize:PhotoLibraryAdder.authorize,add:PhotoLibraryAdder.add)"))

        let adder = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/PhotoLibraryAdder.swift").filter { !$0.isWhitespace }
        #expect(adder.contains("PHPhotoLibrary.requestAuthorization(for:.addOnly)"))
        #expect(!adder.contains(".readWrite"), "보관함 읽기 권한을 묻는다")
        #expect(adder.contains("PHAssetCreationRequest.forAsset().addResource(with:.photo,data:data,options:nil)"))

        let plist = try IntegrationContractTests.code("ios/App/Info.plist").filter { !$0.isWhitespace }
        #expect(plist.contains("<key>NSPhotoLibraryAddUsageDescription</key><string>대화에서받은사진을[저장]으로사진앱에넣을때씁니다.</string>"),
                "문구 없이 사진 앱에 넣으면 앱이 꺼진다")
        #expect(!plist.contains("NSPhotoLibraryUsageDescription"))
        let project = try String(contentsOf: IntegrationContractTests.root.appendingPathComponent("ios/project.yml"), encoding: .utf8)
        #expect(project.contains("NSPhotoLibraryAddUsageDescription: 대화에서 받은 사진을 [저장]으로 사진 앱에 넣을 때 씁니다."),
                "XcodeGen 명세에 없으면 다시 만들 때 문구가 빠진다")
    }
}
