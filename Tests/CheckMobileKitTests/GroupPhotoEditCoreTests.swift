@testable import CheckCore
import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

/// 〔그룹 사진 · CheckCore 커밋 B〕 자르기 셈 · 만들기 · 서비스 · 문(아이폰 인계 B5-1 · 계약 group-photo-1206 §2-2 · §2-3 · §4 · §8-1-8 · §8-2-1).
/// 맥 0.4.4 가 먼저 만들고 아이폰 1.0.24 가 같은 커밋을 cherry-pick 한다 — 아이폰 쪽 시험은 따로 만들지 않는다.

private func near(_ a: CGFloat, _ b: CGFloat, _ eps: CGFloat = 1e-6) -> Bool { abs(a - b) <= eps }
private func near(_ a: CGSize, _ b: CGSize, _ eps: CGFloat = 1e-6) -> Bool { near(a.width, b.width, eps) && near(a.height, b.height, eps) }
private func near(_ a: CGRect, _ b: CGRect, _ eps: CGFloat = 1e-4) -> Bool {
    near(a.minX, b.minX, eps) && near(a.minY, b.minY, eps) && near(a.width, b.width, eps) && near(a.height, b.height, eps)
}

// MARK: - 자르기 셈

@Suite("그룹 사진 B — 자르기 셈(GroupPhotoCrop)")
struct GroupPhotoCropTests {
    static let landscape = CGSize(width: 4000, height: 3000)

    @Test("처음 = 꽉 채우기 · 가운데 · 한계 값")
    func initialIsFill() {
        let crop = GroupPhotoCrop(imageSize: Self.landscape, window: 300)
        #expect(near(crop.fillScale, 0.1) && near(crop.fitScale, 0.075) && near(crop.maxScale, 0.5))
        #expect(near(crop.scale, 0.1) && crop.offset == .zero)
        #expect(near(crop.cropRect, CGRect(x: 500, y: 0, width: 3000, height: 3000)))
    }

    @Test("가장 작게 = 전체 보이기(위아래 흰 띠) · 가장 크게 = 꽉 채우기의 5배")
    func scaleBounds() {
        var crop = GroupPhotoCrop(imageSize: Self.landscape, window: 300)
        crop.set(scale: 0.01)
        #expect(near(crop.scale, 0.075) && crop.offset == .zero)
        #expect(near(crop.cropRect, CGRect(x: 0, y: -500, width: 4000, height: 4000)))
        crop.set(scale: 9)
        #expect(near(crop.scale, 0.5))
        crop.set(scale: .nan)
        #expect(near(crop.scale, 0.1), "NaN 은 꽉 채우기로")
    }

    @Test("끌기 묶기 — 창 안에 빈 곳이 안 생긴다 · 창보다 작은 축은 가운데")
    func dragIsBounded() {
        var crop = GroupPhotoCrop(imageSize: Self.landscape, window: 300)
        crop.drag(by: CGSize(width: 1000, height: 1000))
        #expect(near(crop.offset, CGSize(width: 50, height: 0)))
        #expect(near(crop.cropRect.minX, 0))
        crop.set(scale: 0.2, offset: CGSize(width: -5000, height: 5000))
        #expect(near(crop.offset, CGSize(width: -250, height: 150)))
        crop.set(scale: 0.085, offset: CGSize(width: 500, height: 500))
        #expect(crop.offset.height == 0, "꽉 채우기보다 작으면 세로는 늘 가운데")
        #expect(near(crop.offset.width, 20, 1e-4))
        crop.set(scale: 0.085, offset: CGSize(width: -500, height: -500))
        #expect(near(crop.offset.width, -20, 1e-4) && crop.offset.height == 0)
    }

    @Test("창 가운데 기준 확대 — offset 이 비례하고 다시 묶인다")
    func zoomScalesOffset() {
        var crop = GroupPhotoCrop(imageSize: Self.landscape, window: 300)
        crop.set(scale: 0.2, offset: CGSize(width: 100, height: -60))
        crop.zoom(to: 0.4)
        #expect(near(crop.scale, 0.4) && near(crop.offset, CGSize(width: 200, height: -120)))
        crop.zoom(to: 0.1)
        #expect(near(crop.scale, 0.1) && near(crop.offset, CGSize(width: 50, height: 0)), "줄이면 묶음 안으로 다시 들어온다")
        crop.zoom(to: 99)
        #expect(near(crop.scale, 0.5))
    }

    @Test("두 번 누르기 — 꽉 채우기 ↔ 전체 보이기 · 그 사이 → 꽉 채우기 · 1% 경계")
    func toggleFillFit() {
        var crop = GroupPhotoCrop(imageSize: Self.landscape, window: 300)
        crop.drag(by: CGSize(width: 30, height: 0))
        crop.toggleFillFit()
        #expect(near(crop.scale, 0.075) && crop.offset == .zero)
        crop.toggleFillFit()
        #expect(near(crop.scale, 0.1) && crop.offset == .zero)
        crop.set(scale: 0.3)
        crop.toggleFillFit()
        #expect(near(crop.scale, 0.1))
        crop.set(scale: 0.1 * 1.009)
        crop.toggleFillFit()
        #expect(near(crop.scale, 0.075), "1% 안은 꽉 채우기로 본다")
        crop.set(scale: 0.1 * 1.02)
        crop.toggleFillFit()
        #expect(near(crop.scale, 0.1), "1% 밖은 꽉 채우기로 간다")
    }

    @Test("창 크기가 바뀌어도 자른 자리는 그대로 — 끈 뒤에도")
    func resizeKeepsCropRect() {
        var crop = GroupPhotoCrop(imageSize: Self.landscape, window: 300)
        let before = crop.cropRect
        let bigger = crop.resized(window: 600)
        #expect(near(bigger.scale, 0.2) && near(bigger.cropRect, before))
        crop.set(scale: 0.25, offset: CGSize(width: -120, height: 70))
        let dragged = crop.cropRect
        #expect(near(crop.resized(window: 600).cropRect, dragged))
        #expect(near(crop.resized(window: 150).cropRect, dragged))
        #expect(crop.resized(window: 600).window == 600)
    }

    @Test("정사각 그림 — fill = fit · 두 번 누르기는 변화 없음 · 세로 그림은 대칭")
    func squareAndPortrait() {
        var square = GroupPhotoCrop(imageSize: CGSize(width: 1000, height: 1000), window: 300)
        #expect(near(square.fillScale, square.fitScale))
        let before = square
        square.toggleFillFit()
        #expect(near(square.scale, before.scale) && square.offset == before.offset)

        var portrait = GroupPhotoCrop(imageSize: CGSize(width: 3000, height: 4000), window: 300)
        #expect(near(portrait.cropRect, CGRect(x: 0, y: 500, width: 3000, height: 3000)))
        portrait.drag(by: CGSize(width: 1000, height: 1000))
        #expect(near(portrait.offset, CGSize(width: 0, height: 50)))
        portrait.set(scale: 0.01)
        #expect(near(portrait.cropRect, CGRect(x: -500, y: 0, width: 4000, height: 4000)))
    }

    @Test("이상한 입력 — 0 · 음수 · 무한 크기도 죽지 않는다")
    func degenerateInput() {
        var crop = GroupPhotoCrop(imageSize: CGSize(width: 0, height: -5), window: 0)
        #expect(crop.imageSize == CGSize(width: 1, height: 1) && crop.window == 1)
        crop.drag(by: CGSize(width: CGFloat.infinity, height: 3))
        #expect(crop.offset == .zero)
        let odd = GroupPhotoCrop(imageSize: CGSize(width: CGFloat.infinity, height: 100), window: .nan)
        #expect(odd.scale.isFinite && odd.cropRect.width.isFinite)
    }
}

// MARK: - 만들기

@Suite("그룹 사진 B — 만들기(GroupPhotoRenderer)")
struct GroupPhotoRendererTests {
    static func sRGB() -> CGColorSpace { CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB() }

    /// 위 절반 빨강 · 아래 절반 파랑(위 · 왼쪽 원점 기준). 알파를 주면 투명 그림.
    static func halves(width: Int = 400, height: Int = 400, alpha: Bool = false) -> CGImage {
        let info = alpha ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: sRGB(), bitmapInfo: info)!
        if alpha {
            context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        } else {
            let half = CGFloat(height) / 2
            context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: CGFloat(width), height: half))          // CG 아래 = 그림 아래
            context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
            context.fill(CGRect(x: 0, y: half, width: CGFloat(width), height: half))       // CG 위 = 그림 위
        }
        return context.makeImage()!
    }

    /// 위 · 왼쪽 원점 픽셀(r, g, b 0…255).
    static func pixel(_ image: CGImage, x: Int, y: Int) -> (Int, Int, Int) {
        let width = image.width, height = image.height
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        buffer.withUnsafeMutableBytes { raw in
            let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                    bytesPerRow: width * 4, space: sRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        let i = (y * width + x) * 4
        return (Int(buffer[i]), Int(buffer[i + 1]), Int(buffer[i + 2]))
    }

    static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    static func isRed(_ p: (Int, Int, Int)) -> Bool { p.0 > 200 && p.1 < 60 && p.2 < 60 }
    static func isBlue(_ p: (Int, Int, Int)) -> Bool { p.0 < 60 && p.1 < 60 && p.2 > 200 }
    static func isWhite(_ p: (Int, Int, Int)) -> Bool { p.0 > 240 && p.1 > 240 && p.2 > 240 }

    @Test("결과는 384×384 JPEG · 480KB 이하 · 위아래가 뒤집히지 않는다")
    func outputShapeAndOrientation() throws {
        let data = try #require(GroupPhotoRenderer.render(Self.halves(), crop: CGRect(x: 0, y: 0, width: 400, height: 400)))
        #expect(data.count <= GroupPhotoRenderer.maxBytes)
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        #expect(CGImageSourceGetType(source) as String? == UTType.jpeg.identifier)
        let image = try #require(Self.decode(data))
        #expect(image.width == 384 && image.height == 384)
        #expect(Self.isRed(Self.pixel(image, x: 192, y: 20)), "위가 빨강이 아니다 — y 뒤집기가 틀렸다")
        #expect(Self.isBlue(Self.pixel(image, x: 192, y: 360)))
    }

    @Test("자른 자리를 그린다 — 아래 절반만 자르면 파랑뿐 · 투명은 흰색 · 전체 보이기는 위아래 흰 띠")
    func cropAndWhiteBackground() throws {
        let bottom = try #require(GroupPhotoRenderer.canvas(Self.halves(), crop: CGRect(x: 100, y: 200, width: 200, height: 200)))
        #expect(Self.isBlue(Self.pixel(bottom, x: 192, y: 10)) && Self.isBlue(Self.pixel(bottom, x: 192, y: 370)))

        let clear = try #require(GroupPhotoRenderer.canvas(Self.halves(alpha: true), crop: CGRect(x: 0, y: 0, width: 400, height: 400)))
        #expect(Self.isWhite(Self.pixel(clear, x: 192, y: 192)), "투명이 흰 바탕이 아니다")

        // 4000×3000 의 전체 보이기 자리(0, −500, 4000, 4000)를 400×300 그림 비로 — 위아래 1/8 이 흰 띠.
        let wide = Self.halves(width: 400, height: 300)
        let fit = GroupPhotoCrop(imageSize: CGSize(width: 400, height: 300), window: 300)
        var fitted = fit
        fitted.set(scale: 0)
        #expect(near(fitted.cropRect, CGRect(x: 0, y: -50, width: 400, height: 400)))
        let banded = try #require(GroupPhotoRenderer.canvas(wide, crop: fitted.cropRect))
        #expect(Self.isWhite(Self.pixel(banded, x: 192, y: 10)) && Self.isWhite(Self.pixel(banded, x: 192, y: 375)))
        #expect(Self.isRed(Self.pixel(banded, x: 192, y: 100)) && Self.isBlue(Self.pixel(banded, x: 192, y: 290)))
    }

    @Test("EXIF 방향 6 → 작업 그림의 가로 · 세로가 바뀐다 · 최장변 2048 을 넘지 않는다")
    func exifOrientationAndWorkingSize() throws {
        let output = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, Self.halves(width: 200, height: 100),
                                   [kCGImagePropertyOrientation: 6] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        let working = try #require(GroupPhotoRenderer.workingImage(from: output as Data))
        #expect(working.width == 100 && working.height == 200)

        let big = NSMutableData()
        let bigDestination = try #require(CGImageDestinationCreateWithData(big, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(bigDestination, Self.halves(width: 3000, height: 1000), nil)
        #expect(CGImageDestinationFinalize(bigDestination))
        let shrunk = try #require(GroupPhotoRenderer.workingImage(from: big as Data))
        #expect(shrunk.width == 2048 && max(shrunk.width, shrunk.height) <= GroupPhotoRenderer.workingMaxPixel)
        #expect(GroupPhotoRenderer.workingImage(from: Data("not an image".utf8)) == nil)
    }

    @Test("상한을 아주 작게 주면 품질 넷을 다 해 보고 nil · 결과에 GPS 같은 메타데이터가 없다")
    func maxBytesAndMetadata() throws {
        #expect(GroupPhotoRenderer.render(Self.halves(), crop: CGRect(x: 0, y: 0, width: 400, height: 400), maxBytes: 10) == nil)
        #expect(GroupPhotoRenderer.render(Self.halves(), crop: .zero) == nil)

        // GPS 가 박힌 원본 → 결과 JPEG 에 GPS 사전이 없다.
        let tagged = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(tagged, UTType.jpeg.identifier as CFString, 1, nil))
        let gps: [CFString: Any] = [kCGImagePropertyGPSLatitude: 37.5, kCGImagePropertyGPSLatitudeRef: "N",
                                    kCGImagePropertyGPSLongitude: 127.0, kCGImagePropertyGPSLongitudeRef: "E"]
        CGImageDestinationAddImage(destination, Self.halves(), [kCGImagePropertyGPSDictionary: gps] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        let taggedSource = try #require(CGImageSourceCreateWithData(tagged as CFData, nil))
        let taggedProps = CGImageSourceCopyPropertiesAtIndex(taggedSource, 0, nil) as? [CFString: Any]
        #expect(taggedProps?[kCGImagePropertyGPSDictionary] != nil, "시험 원본에 GPS 가 안 박혔다(비교 기준이 없다)")

        let working = try #require(GroupPhotoRenderer.workingImage(from: tagged as Data))
        let data = try #require(GroupPhotoRenderer.render(working, crop: CGRect(x: 0, y: 0, width: 400, height: 400)))
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        #expect(props?[kCGImagePropertyGPSDictionary] == nil, "결과에 GPS 가 남았다")
    }
}

// MARK: - 서비스 · 문

/// 호스트별 응답 스크립트(이 파일 전용).
final class GroupPhotoEditStubProtocol: URLProtocol, @unchecked Sendable {
    struct Reply: Sendable {
        var status: Int = 200
        var body: String = "{}"
    }

    struct Call: Sendable {
        let url: URL
        let method: String
        let headers: [String: String]
        let body: Data

        var json: [String: Any] { (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:] }
        var rpc: String? {
            let prefix = "/rest/v1/rpc/"
            return url.path.hasPrefix(prefix) ? String(url.path.dropFirst(prefix.count)) : nil
        }
    }

    typealias Handler = @Sendable (Call) -> Reply

    private static let lock = NSLock()
    private nonisolated(unsafe) static var handlers: [String: Handler] = [:]
    private nonisolated(unsafe) static var callsByHost: [String: [Call]] = [:]

    static func register(host: String, handler: @escaping Handler) {
        lock.lock(); defer { lock.unlock() }
        handlers[host] = handler
        callsByHost[host] = []
    }

    static func calls(host: String) -> [Call] {
        lock.lock(); defer { lock.unlock() }
        return callsByHost[host] ?? []
    }

    static func service(host: String, handler: @escaping Handler) -> SupabaseWorkService {
        register(host: host, handler: handler)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [GroupPhotoEditStubProtocol.self]
        return SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                   session: URLSession(configuration: configuration))
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let host = request.url?.host ?? ""
        var headers: [String: String] = [:]
        for (key, value) in request.allHTTPHeaderFields ?? [:] { headers[key.lowercased()] = value }
        let call = Call(url: request.url!, method: request.httpMethod ?? "GET", headers: headers, body: Self.bodyData(request))
        Self.lock.lock()
        Self.callsByHost[host, default: []].append(call)
        let handler = Self.handlers[host]
        Self.lock.unlock()
        let reply = handler?(call) ?? Reply(status: 500)
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func bodyData(_ request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 16_384)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }
}

@Suite("그룹 사진 B — 서비스 · 문", .serialized)
struct GroupPhotoEditServiceTests {
    static let path = "0f1e2d3c-4b5a-4c6d-8e9f-a0b1c2d3e4f5.jpg"
    static let team = "11111111-2222-4333-8444-555555555555"

    static func host(_ label: String) -> String { "gp-edit-\(label)-\(UUID().uuidString.prefix(8))".lowercased() }

    @Test("begin · set · remove — 함수 이름과 본문 키(p_team_id · p_path) · 응답 칸")
    func rpcBodiesAndResponses() async throws {
        let host = Self.host("rpc")
        let service = GroupPhotoEditStubProtocol.service(host: host) { call in
            switch call.rpc {
            case "team_photo_begin":
                return .init(body: #"{"status":"ok","path":"\#(Self.path)","expires_at":"2026-12-06T06:00:00.000+00:00"}"#)
            case "team_set_photo":
                return .init(body: #"{"status":"ok","team":{"team_id":"\#(Self.team)","name":"가","photo_path":"\#(Self.path)","photo_mine":true}}"#)
            case "team_remove_photo":
                return .init(body: #"{"status":"ok","team":{"team_id":"\#(Self.team)","name":"가","photo_path":null,"photo_mine":false}}"#)
            default:
                return .init(status: 404, body: #"{"code":"PGRST202","message":"Could not find the function in the schema cache"}"#)
            }
        }
        let begin = try #require(try await service.beginTeamPhoto(accessToken: "t", teamID: Self.team))
        #expect(begin.status == .ok && begin.path == Self.path && begin.expiresAt?.date != nil)
        let set = try #require(try await service.setTeamPhoto(accessToken: "t", teamID: Self.team, path: Self.path))
        #expect(set.status == .ok && set.team?.photoPath == Self.path && set.team?.photoMine == true)
        let removed = try #require(try await service.removeTeamPhoto(accessToken: "t", teamID: Self.team))
        #expect(removed.status == .ok && removed.team?.photoPath == nil && removed.team?.photoMine == false)

        let calls = GroupPhotoEditStubProtocol.calls(host: host)
        #expect(calls.map(\.rpc) == ["team_photo_begin", "team_set_photo", "team_remove_photo"])
        #expect(Set(calls[0].json.keys) == ["p_team_id"] && calls[0].json["p_team_id"] as? String == Self.team)
        #expect(Set(calls[1].json.keys) == ["p_team_id", "p_path"] && calls[1].json["p_path"] as? String == Self.path)
        #expect(Set(calls[2].json.keys) == ["p_team_id"])
    }

    @Test("실패 낱말 — rate_limited · invalid_photo{bad_file} · forbidden{photo_locked} · 함수 없는 서버는 nil")
    func statusWords() async throws {
        let host = Self.host("status")
        let service = GroupPhotoEditStubProtocol.service(host: host) { call in
            switch call.rpc {
            case "team_photo_begin": return .init(body: #"{"status":"rate_limited","retry_after_seconds":3600}"#)
            case "team_set_photo": return .init(body: #"{"status":"invalid_photo","reason":"bad_file"}"#)
            case "team_remove_photo": return .init(body: #"{"status":"forbidden","reason":"photo_locked"}"#)
            default: return .init(status: 404, body: "{}")
            }
        }
        let begin = try #require(try await service.beginTeamPhoto(accessToken: "t", teamID: Self.team))
        #expect(begin.status == .rateLimited && begin.retryAfterSeconds == 3600 && begin.path == nil)
        #expect(RPCStatus.rateLimited.rawValue == "rate_limited")
        let set = try #require(try await service.setTeamPhoto(accessToken: "t", teamID: Self.team, path: Self.path))
        #expect(set.status == .invalidPhoto && set.reason == "bad_file" && set.team == nil)
        let removed = try #require(try await service.removeTeamPhoto(accessToken: "t", teamID: Self.team))
        #expect(removed.status == .forbidden && removed.reason == "photo_locked")

        let missingHost = Self.host("missing")
        let old = GroupPhotoEditStubProtocol.service(host: missingHost) { _ in
            .init(status: 404, body: #"{"code":"PGRST202","message":"Could not find the function public.team_photo_begin(p_team_id) in the schema cache"}"#)
        }
        #expect(try await old.beginTeamPhoto(accessToken: "t", teamID: Self.team) == nil)
        #expect(try await old.setTeamPhoto(accessToken: "t", teamID: Self.team, path: Self.path) == nil)
        #expect(try await old.removeTeamPhoto(accessToken: "t", teamID: Self.team) == nil)
    }

    @Test("올리기 — POST team-photos/<path> · image/jpeg · x-upsert · cache-control 없음 · 바이트 그대로")
    func uploadRequestShape() async throws {
        let host = Self.host("upload")
        let service = GroupPhotoEditStubProtocol.service(host: host) { _ in .init(body: #"{"Key":"team-photos/x"}"#) }
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0x01, 0x02, 0xFF, 0xD9])
        try await service.uploadTeamPhoto(accessToken: "access-1", path: Self.path, jpeg: jpeg)
        let call = try #require(GroupPhotoEditStubProtocol.calls(host: host).first)
        #expect(call.method == "POST")
        #expect(call.url.path == "/storage/v1/object/team-photos/\(Self.path)")
        #expect(call.headers["content-type"] == "image/jpeg")
        #expect(call.headers["x-upsert"] == nil && call.headers["cache-control"] == nil)
        #expect(call.headers["authorization"] == "Bearer access-1" && call.headers["apikey"] == "anon-test-key")
        #expect(call.body == jpeg)
    }

    @Test("올리기 — 틀린 경로 · 512KB 넘음은 요청 없이 던진다")
    func uploadRefusesBeforeSending() async {
        let host = Self.host("refuse")
        let service = GroupPhotoEditStubProtocol.service(host: host) { _ in .init() }
        for bad in ["../x.jpg", "abc.jpg", "0F1E2D3C-4B5A-4C6D-8E9F-A0B1C2D3E4F5.jpg", "folder/\(Self.path)", ""] {
            await #expect(throws: PrivateStorageError.invalidPath) {
                try await service.uploadTeamPhoto(accessToken: "t", path: bad, jpeg: Data([1]))
            }
        }
        await #expect(throws: PrivateStorageError.tooLarge) {
            try await service.uploadTeamPhoto(accessToken: "t", path: Self.path,
                                               jpeg: Data(count: SupabaseWorkService.teamPhotoUploadMaxBytes + 1))
        }
        #expect(GroupPhotoEditStubProtocol.calls(host: host).isEmpty)
        #expect(SupabaseWorkService.teamPhotoUploadMaxBytes == 524_288 && GroupPhotoRenderer.maxBytes == 491_520)
    }

    @Test("올리기 실패 — 409 이미 있음 · 413 너무 큼 · 403 · 400 본문 403 · 만료")
    func uploadFailures() async throws {
        let cases: [(Int, String, String)] = [
            (409, #"{"statusCode":"409","error":"Duplicate"}"#, "alreadyExists"),
            (413, #"{"statusCode":"413","error":"Payload too large"}"#, "tooLarge"),
            (403, #"{"statusCode":"403","error":"Unauthorized","message":"new row violates row-level security policy"}"#, "forbidden"),
            (400, #"{"statusCode":"403","error":"Unauthorized","message":"new row violates row-level security policy"}"#, "forbidden"),
            (400, #"{"statusCode":"400","error":"InvalidJWT","message":"\"exp\" claim timestamp check failed"}"#, "expired"),
        ]
        for (index, item) in cases.enumerated() {
            let host = Self.host("fail-\(index)")
            let service = GroupPhotoEditStubProtocol.service(host: host) { _ in .init(status: item.0, body: item.1) }
            do {
                try await service.uploadTeamPhoto(accessToken: "t", path: Self.path, jpeg: Data([1, 2, 3]))
                Issue.record("\(item.2): 던지지 않았다")
            } catch {
                switch item.2 {
                case "alreadyExists": #expect(error as? PrivateStorageError == .alreadyExists)
                case "tooLarge": #expect(error as? PrivateStorageError == .tooLarge)
                case "forbidden": #expect(error as? PrivateStorageError == .forbidden, "\(item.0) → \(error)")
                default: #expect(error as? SupabaseWorkServiceError == .sessionExpired, "\(error)")
                }
            }
        }
    }

    @Test("문 — features.team_photo 가 참일 때만 · 역할 · 신고 종류")
    func gatesRoleAndReportKind() throws {
        func gates(_ features: String) throws -> GroupGates {
            let json = #"{"status":"ok","contract":1,"mode":"group","gate":"off","features":\#(features)}"#
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            return GroupGates(bootstrap: try decoder.decode(AppBootstrap.self, from: Data(json.utf8)))
        }
        #expect(try gates(#"{"groups_ui":true,"team_photo":true}"#).teamPhoto)
        #expect(try !gates(#"{"groups_ui":true,"team_photo":false}"#).teamPhoto)
        #expect(try !gates(#"{"groups_ui":true}"#).teamPhoto, "칸이 없으면 거짓")
        #expect(!GroupGates.legacy.teamPhoto)
        #expect(AppBootstrap.Features(teamPhoto: true).teamPhoto == true)
        // 아이폰 1.0.24 공용(73779ff5)의 손으로 쓴 디코드 위: 두 스위치가 서로를 지우지 않고, 이상한 값은 그 칸만 꺼짐(부트는 산다).
        let both = try gates(#"{"groups_ui":true,"team_photo":true,"chat_group_format":true}"#)
        #expect(both.teamPhoto && both.chatGroupFormat)
        let odd = try gates(#"{"groups_ui":true,"team_photo":"yes","chat_group_format":true}"#)
        #expect(!odd.teamPhoto && odd.chatGroupFormat, "boolean 아닌 team_photo 가 부트를 버리거나 켜졌다")

        #expect(GroupRole.owner.canEditGroupPhoto && GroupRole.deputy.canEditGroupPhoto)
        #expect(!GroupRole.member.canEditGroupPhoto && !GroupRole(rawValue: "admin").canEditGroupPhoto)
        #expect(ReportTargetKind.teamPhoto.rawValue == "team_photo")
    }
}
