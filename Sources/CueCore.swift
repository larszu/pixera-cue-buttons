import Darwin
import Foundation

enum CueError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self { case .message(let text): text }
    }
}

enum PixeraProtocol: String, CaseIterable, Identifiable, Sendable {
    case tcp = "JSON/TCP"
    case delimited = "JSON/TCP (dl)"
    var id: String { rawValue }
}

struct PixeraEndpoint: Equatable, Sendable {
    let host: String
    let port: UInt16
    let wireProtocol: PixeraProtocol

    init(host: String, port: String, wireProtocol: PixeraProtocol) throws {
        var address = in_addr()
        guard inet_pton(AF_INET, host, &address) == 1 else {
            throw CueError.message("Gib die IPv4-Adresse deines PIXERA-Servers ein.")
        }
        guard let port = UInt16(port), port > 0 else {
            throw CueError.message("Der Scan-Port muss zwischen 1 und 65535 liegen.")
        }
        self.host = host
        self.port = port
        self.wireProtocol = wireProtocol
    }
}

struct RGB: Equatable, Hashable, Sendable {
    let red: Int
    let green: Int
    let blue: Int

    var hex: String { String(format: "#%02X%02X%02X", red, green, blue) }
    var encoded: Int { red << 16 | green << 8 | blue }

    var isGreen: Bool {
        let highest = max(red, green, blue)
        let lowest = min(red, green, blue)
        let chroma = Double(highest - lowest)
        guard highest >= 46, chroma / Double(highest) >= 0.25 else { return false }
        let hue: Double
        if highest == green {
            hue = 60 * (2 + Double(blue - red) / chroma)
        } else if highest == red {
            hue = (60 * Double(green - blue) / chroma + 360).truncatingRemainder(dividingBy: 360)
        } else {
            hue = 60 * (4 + Double(red - green) / chroma)
        }
        return (75...165).contains(hue)
    }

    var contrastingText: Int {
        let luminance = zip([red, green, blue], [0.2126, 0.7152, 0.0722]).reduce(0.0) { sum, pair in
            let value = Double(pair.0) / 255
            let linear = value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            return sum + linear * pair.1
        }
        return luminance > 0.179 ? 0 : 0xFFFFFF
    }
}

struct Cue: Identifiable, Equatable, Sendable {
    let id: Int64
    let timelineID: Int64
    let timeline: String
    let name: String
    let number: String
    let color: RGB

    var label: String {
        let parts = [number, name].filter { !$0.isEmpty }
        return parts.isEmpty ? "Cue \(id)" : parts.joined(separator: " ")
    }
}

struct CueScan: Sendable {
    struct Timeline: Identifiable, Sendable {
        let id: Int64
        let name: String
    }

    let timelines: [Timeline]
    let cues: [Cue]
}

private struct SocketTransport {
    let fd: Int32

    init(endpoint: PixeraEndpoint) throws {
        fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw Self.socketError("TCP-Verbindung") }

        do {
            if fcntl(fd, F_SETFL, O_NONBLOCK) == -1 { throw Self.socketError("TCP-Verbindung") }
            var noSigpipe: Int32 = 1
            if setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigpipe, socklen_t(MemoryLayout<Int32>.size)) == -1 {
                throw Self.socketError("TCP-Verbindung")
            }

            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family = sa_family_t(AF_INET)
            address.sin_port = endpoint.port.bigEndian
            _ = inet_pton(AF_INET, endpoint.host, &address.sin_addr)
            let result = withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            if result < 0 {
                guard errno == EINPROGRESS else { throw Self.socketError("TCP-Verbindung") }
                try wait(for: Int16(POLLOUT), until: DispatchTime.now() + 5)
                var error: Int32 = 0
                var length = socklen_t(MemoryLayout<Int32>.size)
                guard getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &length) == 0 else {
                    throw Self.socketError("TCP-Verbindung")
                }
                if error != 0 { throw Self.socketError("TCP-Verbindung", code: error) }
            }
        } catch {
            Darwin.close(fd)
            throw error
        }
    }

    func close() { Darwin.close(fd) }

    private static func socketError(_ operation: String, code: Int32 = errno) -> CueError {
        .message("\(operation): \(String(cString: strerror(code))).")
    }

    private func wait(for event: Int16, until deadline: DispatchTime) throws {
        var descriptor = pollfd(fd: fd, events: event, revents: 0)
        while true {
            let now = DispatchTime.now().uptimeNanoseconds
            guard deadline.uptimeNanoseconds > now else {
                throw CueError.message("PIXERA antwortet nicht rechtzeitig. Prüfe IP, Port, Protokoll und Allowlist.")
            }
            let milliseconds = (deadline.uptimeNanoseconds - now + 999_999) / 1_000_000
            let result = poll(&descriptor, 1, Int32(clamping: milliseconds))
            if result > 0 { return }
            if result < 0 && errno != EINTR { throw Self.socketError("TCP-Verbindung") }
        }
    }

    func send(_ data: Data, deadline: DispatchTime) throws {
        try data.withUnsafeBytes { buffer in
            guard let address = buffer.baseAddress else { return }
            var written = 0
            while written < buffer.count {
                try wait(for: Int16(POLLOUT), until: deadline)
                let count = Darwin.send(fd, address.advanced(by: written), buffer.count - written, 0)
                if count > 0 {
                    written += count
                } else if count == 0 || (errno != EINTR && errno != EAGAIN && errno != EWOULDBLOCK) {
                    throw Self.socketError("PIXERA-Anfrage")
                }
            }
        }
    }

    func receive(deadline: DispatchTime) throws -> Data {
        var buffer = [UInt8](repeating: 0, count: 32_768)
        while true {
            try wait(for: Int16(POLLIN), until: deadline)
            let count = buffer.withUnsafeMutableBytes { Darwin.recv(fd, $0.baseAddress, $0.count, 0) }
            if count > 0 { return Data(buffer.prefix(count)) }
            if count == 0 { throw CueError.message("PIXERA hat die TCP-Verbindung geschlossen.") }
            if errno != EINTR && errno != EAGAIN && errno != EWOULDBLOCK {
                throw Self.socketError("PIXERA-Antwort")
            }
        }
    }
}

struct PixeraClient {
    let wireProtocol: PixeraProtocol
    let send: (Data, DispatchTime) throws -> Void
    let receive: (DispatchTime) throws -> Data
    private var buffer = Data()
    private var requestID = 0

    private static let prefix = "Pixera.Timelines."
    private static let magic = Data("pxr1".utf8)
    private static let delimiter = Data("0xPX".utf8)
    private static let maximumFrame = 16 * 1024 * 1024

    init(wireProtocol: PixeraProtocol, send: @escaping (Data, DispatchTime) throws -> Void,
         receive: @escaping (DispatchTime) throws -> Data) {
        self.wireProtocol = wireProtocol
        self.send = send
        self.receive = receive
    }

    static func scan(_ endpoint: PixeraEndpoint) throws -> CueScan {
        let transport = try SocketTransport(endpoint: endpoint)
        defer { transport.close() }
        var client = PixeraClient(wireProtocol: endpoint.wireProtocol,
                                  send: { try transport.send($0, deadline: $1) },
                                  receive: { try transport.receive(deadline: $0) })
        return try client.scan()
    }

    mutating func scan() throws -> CueScan {
        var timelines: [CueScan.Timeline] = []
        var cues: [Cue] = []
        for timelineID in try handles(call("getTimelines")) {
            guard let timeline = try call("Timeline.getName", handle: timelineID) as? String else {
                throw CueError.message("PIXERA hat für Timeline \(timelineID) keinen Namen geliefert.")
            }
            timelines.append(.init(id: timelineID, name: timeline))
            for handle in try handles(call("Timeline.getCues", handle: timelineID)) {
                guard let attributes = try call("Cue.getAttributes", handle: handle) as? [String: Any],
                      let name = attributes["name"] as? String else {
                    throw CueError.message("PIXERA hat keine gültigen Attribute für Cue \(handle) geliefert.")
                }
                guard let channels = try call("Cue.getColor", handle: handle) as? [Int], channels.count >= 3,
                      channels.prefix(3).allSatisfy({ (0...255).contains($0) }) else {
                    throw CueError.message("PIXERA hat keine gültige RGB-Farbe für Cue \(handle) geliefert.")
                }
                cues.append(Cue(id: handle, timelineID: timelineID, timeline: timeline,
                                name: name, number: attributes["numberFormatted"] as? String ?? "",
                                color: RGB(red: channels[0], green: channels[1], blue: channels[2])))
            }
        }
        return CueScan(timelines: timelines, cues: cues)
    }

    private func handles(_ result: Any) throws -> [Int64] {
        guard let handles = result as? [Int64], handles.allSatisfy({ $0 > 0 }) else {
            throw CueError.message("PIXERA hat eine ungültige Handle-Liste geliefert.")
        }
        var seen: Set<Int64> = []
        return handles.filter { seen.insert($0).inserted }
    }

    private mutating func call(_ method: String, handle: Int64? = nil) throws -> Any {
        requestID += 1
        var query: [String: Any] = ["jsonrpc": "2.0", "id": requestID, "method": Self.prefix + method]
        if let handle { query["params"] = ["handle": handle] }
        let body = try JSONSerialization.data(withJSONObject: query)
        var frame: Data
        switch wireProtocol {
        case .tcp:
            var length = UInt32(body.count).littleEndian
            frame = Self.magic
            withUnsafeBytes(of: &length) { frame.append(contentsOf: $0) }
            frame.append(body)
        case .delimited:
            frame = body + Self.delimiter
        }
        let deadline = DispatchTime.now() + 5
        try send(frame, deadline)

        while true {
            let data = try readFrame(deadline)
            guard let reply = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw CueError.message("\(method): PIXERA hat eine ungültige JSON-Antwort geliefert.")
            }
            guard reply["id"] as? Int == requestID else { continue }
            if let error = reply["error"] as? [String: Any] {
                let detail = error["message"] as? String ?? "JSON-RPC-Fehler"
                throw CueError.message("\(method): \(detail)")
            }
            guard let result = reply["result"] else {
                throw CueError.message("\(method): PIXERA hat kein Ergebnis zurückgegeben.")
            }
            return result
        }
    }

    private mutating func readFrame(_ deadline: DispatchTime) throws -> Data {
        switch wireProtocol {
        case .tcp:
            try fillBuffer(to: 8, deadline: deadline)
            guard buffer.prefix(4) == Self.magic else {
                throw CueError.message("Kein PIXERA-Header. Prüfe API-Port und Scan-Protokoll.")
            }
            let length = buffer.dropFirst(4).prefix(4).enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
            guard length <= Self.maximumFrame else { throw CueError.message("PIXERA-Antwort zu groß.") }
            try fillBuffer(to: 8 + length, deadline: deadline)
            let body = Data(buffer.dropFirst(8).prefix(length))
            buffer.removeFirst(8 + length)
            return body
        case .delimited:
            while buffer.count <= Self.maximumFrame {
                if let separator = buffer.range(of: Self.delimiter) {
                    let body = Data(buffer[..<separator.lowerBound])
                    buffer.removeSubrange(..<separator.upperBound)
                    return body
                }
                buffer.append(try receive(deadline))
            }
            throw CueError.message("PIXERA-Antwort zu groß oder falsches Scan-Protokoll.")
        }
    }

    private mutating func fillBuffer(to count: Int, deadline: DispatchTime) throws {
        while buffer.count < count { buffer.append(try receive(deadline)) }
    }
}
