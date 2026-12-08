import Foundation
@testable import CheckCore

// 12-08 서버를 기다리던 새 기능 셋(B15 제보 이력 · A45 로그인한 기기 · A48 내 주간 목표) 시험이 같이 쓰는 망 막이.
// CheckCore 만 본다 — 아이폰이 공용 커밋을 가져가도 이 파일만으로 공용 시험이 선다.
// 시험마다 고유 호스트를 쓰고, 호스트 × 경로별 (상태, 본문)을 심어 나간 요청을 **순서대로** 적는다. 기본 답은 200 `{}`.

final class ServerThreeStub: URLProtocol, @unchecked Sendable {
    struct Sent: Sendable {
        let path: String
        let body: Data

        var json: [String: Any]? {
            (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        }

        /// 본문의 키 집합(정렬).
        var keys: [String] { (json?.keys).map { Array($0).sorted() } ?? [] }
    }

    private static let lock = NSLock()
    private nonisolated(unsafe) static var replies: [String: [String: [(Int, Data, TimeInterval)]]] = [:]
    private nonisolated(unsafe) static var sent: [String: [Sent]] = [:]

    static func reset(_ host: String) {
        lock.lock(); defer { lock.unlock() }
        replies[host] = nil
        sent[host] = nil
    }

    /// 답을 심는다. 같은 경로에 여럿을 심으면 차례로 하나씩 꺼내고, 마지막 답은 남겨 되풀이한다.
    /// `delay` 초 뒤에 답한다(늦게 온 옛 응답 시험 — 맥 스토어 시험이 쓴다).
    static func reply(_ host: String, _ path: String, status: Int = 200, delay: TimeInterval = 0, _ body: String) {
        lock.lock(); defer { lock.unlock() }
        replies[host, default: [:]][path, default: []].append((status, Data(body.utf8), delay))
    }

    static func log(_ host: String) -> [Sent] {
        lock.lock(); defer { lock.unlock() }
        return sent[host] ?? []
    }

    /// `identity` 는 맥 기기 등록 시험만 준다(정체가 없으면 등록 · 로그아웃 때 줄 지우기가 없다).
    static func service(_ host: String, identity: AingClientIdentity? = nil) -> SupabaseWorkService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ServerThreeStub.self]
        return SupabaseWorkService(
            projectURL: URL(string: "http://\(host)")!,
            anonKey: "anon-test-key",
            session: URLSession(configuration: configuration),
            clientIdentity: identity
        )
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    private static func bodyData(_ request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 4096)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let read = stream.read(buffer, maxLength: 4096)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }

    override func startLoading() {
        let host = request.url?.host ?? ""
        let path = request.url?.path ?? ""
        Self.lock.lock()
        Self.sent[host, default: []].append(Sent(path: path, body: Self.bodyData(request)))
        var reply: (Int, Data, TimeInterval) = (200, Data("{}".utf8), 0)
        if var line = Self.replies[host]?[path], !line.isEmpty {
            reply = line.count > 1 ? line.removeFirst() : line[0]
            Self.replies[host]?[path] = line
        }
        Self.lock.unlock()
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.0, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        let deliver = { [self] in
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: reply.1)
            client?.urlProtocolDidFinishLoading(self)
        }
        if reply.2 > 0 {
            DispatchQueue.global().asyncAfter(deadline: .now() + reply.2) { deliver() }
        } else {
            deliver()
        }
    }

    override func stopLoading() {}

    /// 되돌린 서버(함수 없음) 답.
    static let missingFunction = #"{"code":"PGRST202","details":null,"hint":null,"message":"Could not find the function public.x in the schema cache"}"#
}
