import Foundation

enum ButtonGrid: String, Identifiable, CaseIterable, Sendable {
    case streamDeck = "5 × 3"
    case streamDeckXL = "8 × 4"
    var id: String { rawValue }
    var columns: Int { self == .streamDeck ? 5 : 8 }
    var rows: Int { self == .streamDeck ? 3 : 4 }
    var capacity: Int { (columns - 1) * rows }
    func pageCount(for count: Int) -> Int { (count + capacity - 1) / capacity }
}

struct ExportSettings: Sendable {
    let host: String
    let port: UInt16
    let connectionLabel: String
    let pageName: String
    let grid: ButtonGrid
}

enum CompanionExport {
    private static let connectionID = "pixera-cue-buttons"

    static func write(cues: [Cue], settings: ExportSettings, inside parent: URL) throws -> URL {
        let files = try pages(cues: cues, settings: settings)
        guard !files.isEmpty else { throw CueError.message("Für diese Auswahl gibt es keine Cues.") }

        let fm = FileManager.default
        let staging = parent.appendingPathComponent(".pixera-cues-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: staging) }
        for (index, data) in files.enumerated() {
            let filename = String(format: "pixera-cues-%03d.companionconfig", index + 1)
            try data.write(to: staging.appendingPathComponent(filename))
        }

        let timestamp = Date().formatted(.iso8601.year().month().day().time(includingFractionalSeconds: true)
            .timeSeparator(.omitted).dateSeparator(.omitted))
        let folder = parent.appendingPathComponent("PIXERA Cues \(timestamp)", isDirectory: true)
        try fm.moveItem(at: staging, to: folder)
        return folder
    }

    static func pages(cues: [Cue], settings: ExportSettings) throws -> [Data] {
        let grid = settings.grid
        let count = grid.pageCount(for: cues.count)
        let instance: [String: Any] = [
            "moduleId": "avstumpfl-pixera", "label": settings.connectionLabel,
            "config": ["host": settings.host, "port": Int(settings.port), "polling": false, "polling_rate": 500],
            "lastUpgradeIndex": -1, "enabled": true, "isFirstInit": true
        ]
        return try (0..<count).map { page in
            var controls: [String: [String: [String: Any]]] = [
                "0": ["0": ["type": "pagenum"]], "1": ["0": ["type": "pageup"]], "2": ["0": ["type": "pagedown"]]
            ]
            for (index, cue) in cues.dropFirst(page * grid.capacity).prefix(grid.capacity).enumerated() {
                let row = String(index / (grid.columns - 1))
                let column = String(index % (grid.columns - 1) + 1)
                controls[row, default: [:]][column] = try button(cue)
            }

            let name = count == 1 ? settings.pageName : "\(settings.pageName) \(page + 1)/\(count)"
            let config: [String: Any] = [
                "version": 17, "type": "page", "oldPageNumber": page + 1,
                "instances": [connectionID: instance],
                "page": [
                    "name": name, "controls": controls,
                    "gridSize": ["minColumn": 0, "maxColumn": grid.columns - 1, "minRow": 0, "maxRow": grid.rows - 1]
                ]
            ]
            return try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys])
        }
    }

    private static func literal(_ value: Any) -> [String: Any] {
        ["value": value, "isExpression": false]
    }

    private static func graphicLayers(_ cue: Cue) -> [[String: Any]] {
        let bounds: [String: Any] = ["enabled": true, "opacity": 100, "x": 0, "y": 0, "width": 100, "height": 100,
                                     "rotation": 0]
        var background = bounds.merging([
            "color": cue.color.encoded, "cornerRadius": 0, "borderWidth": 0,
            "borderColor": 0, "borderPosition": "inside"
        ], uniquingKeysWith: { _, new in new }).mapValues(literal) as [String: Any]
        background["id"] = "box0"
        background["type"] = "box"
        background["name"] = "Background"
        background["usage"] = "auto"
        background["pinnedProperties"] = ["color"]

        var label = bounds.merging([
            "text": cue.label, "color": cue.color.contrastingText, "halign": "center", "valign": "center",
            "fontsize": 100, "fontsizeAllowShrink": true, "font": "companion-sans", "weight": "normal",
            "styles": [] as [String], "outlineColor": 0xFF000000
        ], uniquingKeysWith: { _, new in new }).mapValues(literal) as [String: Any]
        label["id"] = "text0"
        label["type"] = "text"
        label["name"] = "Text"
        label["usage"] = "auto"
        label["pinnedProperties"] = ["text", "color"]

        return [
            ["id": "canvas", "type": "canvas", "name": "Canvas", "usage": "auto",
             "decoration": literal("default"), "showStatusIcons": literal("default")],
            background, label
        ]
    }

    private static func button(_ cue: Cue) throws -> [String: Any] {
        // The PIXERA Companion module reads this JSON using JavaScript's numeric representation.
        guard cue.id <= 9_007_199_254_740_991 else {
            throw CueError.message("Der Handle von „\(cue.label)“ liegt außerhalb des Zahlenbereichs des Companion-Moduls.")
        }
        let request = "{\"method\":\"Pixera.Timelines.Cue.apply\",\"params\":{\"handle\":\(cue.id)}}"
        let action: [String: Any] = [
            "id": UUID().uuidString.replacingOccurrences(of: "-", with: ""),
            "type": "action", "definitionId": "api", "connectionId": connectionID,
            "options": ["api_methode": literal(request)]
        ]
        return [
            "type": "button-layered", "feedbacks": [], "localVariables": [],
            "options": ["stepProgression": "auto", "rotaryActions": false, "canModifyStyleInApis": false,
                        "notes": "PIXERA · \(cue.timeline) · \(cue.label)"],
            "style": ["layers": graphicLayers(cue)],
            "steps": ["0": ["action_sets": ["down": [action], "up": []], "options": ["runWhileHeld": []]]]
        ]
    }
}
