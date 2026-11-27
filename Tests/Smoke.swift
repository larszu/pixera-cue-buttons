import Foundation

private let firstCue: Int64 = 6_015_490_707_415_749
private let prefix = "Pixera.Timelines."

private final class Fixture {
    let wireProtocol: PixeraProtocol
    var parts: [Data] = []
    var methods: [String] = []

    init(_ wireProtocol: PixeraProtocol) { self.wireProtocol = wireProtocol }

    func receive() throws -> Data {
        guard !parts.isEmpty else { throw CueError.message("Testserver hat keine offene Antwort.") }
        return parts.removeFirst()
    }

    func send(_ frame: Data) throws {
        let data: Data
        switch wireProtocol {
        case .tcp:
            precondition(frame.prefix(4) == Data("pxr1".utf8))
            let length = frame.dropFirst(4).prefix(4).enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
            precondition(length == frame.count - 8)
            data = Data(frame.dropFirst(8))
        case .delimited:
            precondition(frame.suffix(4) == Data("0xPX".utf8))
            data = Data(frame.dropLast(4))
        }
        let request = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let id = request["id"] as! Int
        let method = request["method"] as! String
        let handle = (request["params"] as? [String: Int64])?["handle"]
        methods.append(method)

        let result: Any
        switch method {
        case prefix + "getTimelines":
            result = [10, 20]
        case prefix + "Timeline.getName":
            result = handle == 10 ? "Hauptshow" : "Zugabe"
        case prefix + "Timeline.getCues":
            result = handle == 10 ? Array(firstCue..<(firstCue + 10)) : Array((firstCue + 10)..<(firstCue + 15))
        case prefix + "Cue.getAttributes":
            result = ["name": "Bühne frei", "numberFormatted": String(handle! - firstCue + 1)]
        case prefix + "Cue.getColor":
            switch handle! - firstCue {
            case 0..<12: result = [36, 176, 48]
            case 12: result = [3, 220, 79]
            case 13: result = [220, 42, 25]
            default: result = [0, 0, 0]
            }
        default:
            throw CueError.message("Unerwartete Anfrage \(method).")
        }

        let response = try encode(["jsonrpc": "2.0", "id": id, "result": result])
        if id == 1 {
            let notification = try encode(["jsonrpc": "2.0", "method": "event"])
            parts = [notification + response.prefix(2), Data(response.dropFirst(2).prefix(8)),
                     Data(response.dropFirst(10))]
        } else {
            parts = [response]
        }
    }

    private func encode(_ message: [String: Any]) throws -> Data {
        let body = try JSONSerialization.data(withJSONObject: message)
        if wireProtocol == .delimited { return body + Data("0xPX".utf8) }
        var frame = Data("pxr1".utf8)
        var length = UInt32(body.count).littleEndian
        withUnsafeBytes(of: &length) { frame.append(contentsOf: $0) }
        return frame + body
    }
}

@main
enum Smoke {
    static func main() throws {
        if CommandLine.arguments.count == 4 && CommandLine.arguments[1] == "--companion-fixture" {
            let fixture = Fixture(.tcp)
            var client = PixeraClient(wireProtocol: .tcp, send: { data, _ in try fixture.send(data) },
                                      receive: { _ in try fixture.receive() })
            let cues = try client.scan().cues.filter { $0.color.isGreen }
            let parent = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
            let settings = ExportSettings(host: "127.0.0.1", port: UInt16(CommandLine.arguments[3])!,
                                          connectionLabel: "PIXERA", pageName: "PIXERA Cues", grid: .streamDeck)
            print(try CompanionExport.write(cues: cues, settings: settings, inside: parent).path)
            return
        }

        if CommandLine.arguments.count == 4 && CommandLine.arguments[1] == "--live" {
            let mode = PixeraProtocol(rawValue: CommandLine.arguments[3])!
            let endpoint = try PixeraEndpoint(host: "127.0.0.1", port: CommandLine.arguments[2], wireProtocol: mode)
            try check(PixeraClient.scan(endpoint))
            print("Netzwerkverbindung und Export mit \(mode.rawValue) geprüft.")
            return
        }

        for mode in PixeraProtocol.allCases {
            let fixture = Fixture(mode)
            var client = PixeraClient(wireProtocol: mode, send: { data, _ in try fixture.send(data) },
                                      receive: { _ in try fixture.receive() })
            try check(client.scan())
            precondition(!fixture.methods.contains(prefix + "Cue.apply"))
        }
        print("Scan, Farbfilter, Seitenlayout, Cue-Handles und Export erfolgreich geprüft.")
    }

    private static func check(_ scan: CueScan) throws {
        precondition(scan.timelines.map(\.name) == ["Hauptshow", "Zugabe"])
        precondition(scan.cues.count == 15)
        precondition(scan.cues.first?.label == "1 Bühne frei")
        let selected = scan.cues.filter { $0.color.isGreen }
        precondition(selected.count == 13)
        precondition(selected.last?.color.hex == "#03DC4F")
        let settings = ExportSettings(host: "192.0.2.10", port: 1400, connectionLabel: "PIXERA",
                                      pageName: "PIXERA Cues", grid: .streamDeck)
        let parent = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: parent) }
        let folder = try CompanionExport.write(cues: selected, settings: settings, inside: parent)
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        precondition(files.count == 2)
        var requested: [Int64] = []
        for (index, file) in files.enumerated() {
            precondition(file.pathExtension == "companionconfig")
            let export = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
            precondition(export["type"] as? String == "page" && export["version"] as? Int == 17)
            let page = export["page"] as! [String: Any]
            precondition(page["name"] as? String == "PIXERA Cues \(index + 1)/2")
            let controls = page["controls"] as! [String: [String: [String: Any]]]
            precondition(controls["0"]?["0"]?["type"] as? String == "pagenum")
            for row in controls.keys.sorted() {
                for column in controls[row]!.keys.sorted() where column != "0" {
                    let button = controls[row]![column]!
                    let steps = button["steps"] as! [String: [String: Any]]
                    let sets = steps["0"]!["action_sets"] as! [String: [[String: Any]]]
                    let action = sets["down"]!.first!
                    precondition(action["definitionId"] as? String == "api")
                    let options = action["options"] as! [String: [String: Any]]
                    let payload = options["api_methode"]!["value"] as! String
                    let json = try JSONSerialization.jsonObject(with: Data(payload.utf8)) as! [String: Any]
                    precondition(json["method"] as? String == prefix + "Cue.apply")
                    requested.append((json["params"] as! [String: Int64])["handle"]!)
                }
            }
        }
        precondition(requested == Array(firstCue..<(firstCue + 13)))
    }
}
