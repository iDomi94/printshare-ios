import Foundation

// Types of the PrintShare server API (see printshare/api.py). Field names are mapped explicitly with CodingKeys:
// a global snake_case strategy would also rewrite the keys of dictionaries such as `overrides`.

extension KeyedDecodingContainer {
    /// Value or nil when missing, null or of an unexpected type - one odd field must never break a whole screen.
    func lenient<T: Decodable>(_ type: T.Type, _ key: Key) -> T? {
        (try? decodeIfPresent(type, forKey: key)) ?? nil
    }
}

/// `remoteUrl`: optional second address for use away from home (e.g. Tailscale).
/// `cloud`: the hosted PocketPrint3D service (server 0.15.0) - `token` is the session of `email`, and the app reaches
/// the printers itself on the home Wi-Fi.
struct Server: Codable, Sendable, Equatable {
    var url: String
    var token: String
    var remoteUrl: String?
    var cloud: Bool?
    var email: String?

    init(url: String, token: String, remoteUrl: String? = nil, cloud: Bool? = nil, email: String? = nil) {
        self.url = url; self.token = token; self.remoteUrl = remoteUrl; self.cloud = cloud; self.email = email
    }

    var isCloud: Bool { cloud == true }
}

/// The hosted service (docs/CLOUD.md).
enum Cloud {
    static let url = "https://api.pocketprint3d.com"
}

/// Cloud account (`GET /api/auth/me`).
struct Me: Codable, Sendable, Equatable {
    struct Limits: Codable, Sendable, Equatable {
        var slicesPerDay: Int
        var slicesToday: Int
        var uploadMb: Int

        enum CodingKeys: String, CodingKey {
            case slicesPerDay = "slices_per_day"
            case slicesToday = "slices_today"
            case uploadMb = "upload_mb"
        }

        init(slicesPerDay: Int, slicesToday: Int, uploadMb: Int) {
            self.slicesPerDay = slicesPerDay; self.slicesToday = slicesToday; self.uploadMb = uploadMb
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            slicesPerDay = c.lenient(Int.self, .slicesPerDay) ?? 0
            slicesToday = c.lenient(Int.self, .slicesToday) ?? 0
            uploadMb = c.lenient(Int.self, .uploadMb) ?? 0
        }
    }

    var id: String
    var email: String
    var printers: Int
    var limits: Limits

    enum CodingKeys: String, CodingKey { case id, email, printers, limits }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.lenient(String.self, .id) ?? ""
        email = c.lenient(String.self, .email) ?? ""
        printers = c.lenient(Int.self, .printers) ?? 0
        limits = c.lenient(Limits.self, .limits) ?? Limits(slicesPerDay: 0, slicesToday: 0, uploadMb: 0)
    }
}

/// A printer of the cloud account (`POST /api/printers`, `PATCH /api/printers/{id}`). The address is never sent.
struct PrinterSettings: Encodable, Sendable, Equatable {
    var name: String
    var type: String
    var cosmos: Bool
    /// OrcaSlicer printer profile; required for `prusalink` / `octoprint` (server 0.15.3), left out when nil.
    var machine: String?

    init(name: String, type: String, cosmos: Bool, machine: String? = nil) {
        self.name = name; self.type = type; self.cosmos = cosmos; self.machine = machine
    }
}

/// An OrcaSlicer printer model for the cloud printer's model choice (`GET /api/machines`, server 0.15.3).
struct Machine: Codable, Sendable, Equatable {
    var name: String
    var vendor: String

    enum CodingKeys: String, CodingKey { case name, vendor }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        vendor = c.lenient(String.self, .vendor) ?? ""
    }
}

enum Route: String, Sendable { case home, remote }

struct ServerInfo: Codable, Sendable, Equatable {
    var name: String
    var version: String
    var printers: Int

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.lenient(String.self, .name) ?? "PrintShare"
        version = c.lenient(String.self, .version) ?? ""
        printers = c.lenient(Int.self, .printers) ?? 0
    }

    init(name: String, version: String, printers: Int) {
        self.name = name; self.version = version; self.printers = printers
    }

    enum CodingKeys: String, CodingKey { case name, version, printers }
}

struct Printer: Codable, Sendable, Identifiable, Hashable {
    var id: String
    var name: String
    var type: String
    var machine: String
    /// Non-nil when the printer can do bed leveling before a print; the value is the suggested default.
    var leveling: Bool?
    /// A smart plug is set up on the server's web page (server 0.12.0, issue #9): offer "switch on" while offline.
    var power: Bool
    /// Cloud printers (server 0.15.0): a Klipper printer with the OpenCentauri COSMOS firmware.
    var cosmos: Bool
    /// Cloud (server 0.26.0): reached through this bridge at home - the server forwards status, control and send;
    /// nil = reached by the phone on the Wi-Fi.
    var bridge: String?
    /// Server 0.50.0: the plug may switch the printer on for a print ("switch on when needed" on the web page).
    var autoOn: Bool = false

    enum CodingKeys: String, CodingKey {
        case id, name, type, machine, leveling, power, cosmos, bridge
        case autoOn = "auto_on"
    }

    init(id: String, name: String, type: String = "", machine: String = "", leveling: Bool? = nil, power: Bool = false,
         cosmos: Bool = false, bridge: String? = nil) {
        self.id = id; self.name = name; self.type = type; self.machine = machine; self.leveling = leveling
        self.power = power; self.cosmos = cosmos; self.bridge = bridge
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = c.lenient(String.self, .name) ?? id
        type = c.lenient(String.self, .type) ?? ""
        machine = c.lenient(String.self, .machine) ?? ""
        if c.contains(.leveling), !((try? c.decodeNil(forKey: .leveling)) ?? true) {
            leveling = c.lenient(Bool.self, .leveling) ?? true
        } else {
            leveling = nil
        }
        power = c.lenient(Bool.self, .power) ?? false
        cosmos = c.lenient(Bool.self, .cosmos) ?? false
        bridge = c.lenient(String.self, .bridge).flatMap { $0.isEmpty ? nil : $0 }
        autoOn = c.lenient(Bool.self, .autoOn) ?? false
    }
}

/// A bridge of the cloud account (server 0.24.0, docs/BRIDGE.md): a PocketPrint3D server at home with an outgoing
/// connection to the cloud. Never carries printer addresses or secrets.
struct Bridge: Codable, Sendable, Equatable, Identifiable {
    struct BridgePrinter: Codable, Sendable, Equatable, Identifiable {
        var id: String
        var name: String
        var type: String?
        var machine: String?
    }

    var id: String
    var name: String
    var version: String?
    /// X25519 key (base64) the printer secrets are sealed for (`Seal`).
    var publicKey: String?
    var created: Double
    var lastSeen: Double?
    var online: Bool
    var printers: [BridgePrinter]

    enum CodingKeys: String, CodingKey {
        case id, name, version, created, online, printers
        case publicKey = "public_key"
        case lastSeen = "last_seen"
    }

    init(id: String, name: String, version: String? = nil, publicKey: String? = nil, created: Double = 0,
         lastSeen: Double? = nil, online: Bool = false, printers: [BridgePrinter] = []) {
        self.id = id; self.name = name; self.version = version; self.publicKey = publicKey; self.created = created
        self.lastSeen = lastSeen; self.online = online; self.printers = printers
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = c.lenient(String.self, .name) ?? id
        version = c.lenient(String.self, .version)
        publicKey = c.lenient(String.self, .publicKey)
        created = c.lenient(Double.self, .created) ?? 0
        lastSeen = c.lenient(Double.self, .lastSeen)
        online = c.lenient(Bool.self, .online) ?? false
        printers = c.lenient([BridgePrinter].self, .printers) ?? []
    }
}

/// A printer found on the home network, by the phone (`Discovery`) or by a bridge (`POST /api/bridges/<id>/discover`).
struct FoundPrinter: Codable, Sendable, Equatable, Hashable {
    var type: String
    var address: String
    var name: String
    var cosmos: Bool = false
    var detail: String?
    /// bridge search: already a printer of that bridge
    var added: Bool = false
    /// OrcaSlicer printer preset when the printer tells its model (Bambu: from the serial number, server 0.35.0).
    var machine: String?

    enum CodingKeys: String, CodingKey { case type, address, name, cosmos, detail, added, machine }

    init(type: String, address: String, name: String, cosmos: Bool = false, detail: String? = nil, added: Bool = false,
         machine: String? = nil) {
        self.type = type; self.address = address; self.name = name; self.cosmos = cosmos; self.detail = detail
        self.added = added; self.machine = machine
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = c.lenient(String.self, .type) ?? ""
        address = c.lenient(String.self, .address) ?? ""
        name = c.lenient(String.self, .name) ?? address
        cosmos = c.lenient(Bool.self, .cosmos) ?? false
        detail = c.lenient(String.self, .detail)
        added = c.lenient(Bool.self, .added) ?? false
        machine = c.lenient(String.self, .machine)
    }
}

/// `/api/import-key` (server 0.48.0): key for "Open in PocketPrint3D" from a CAD program (SolidCraft). Own server: its access
/// token (`serverToken`), cloud: a `pp3dk_` key per account, shown once in the answer to POST.
struct ImportKey: Codable, Sendable, Equatable {
    var enabled: Bool
    var url: String
    var serverToken: Bool
    var tokenRequired: Bool?
    var created: Double?
    var lastUsed: Double?
    /// only in the answer to POST: shown once (own server: its token, "" when the server has none)
    var key: String?

    enum CodingKeys: String, CodingKey {
        case enabled, url, created, key
        case serverToken = "server_token"
        case tokenRequired = "token_required"
        case lastUsed = "last_used"
    }

    init(enabled: Bool, url: String, serverToken: Bool = false, tokenRequired: Bool? = nil, created: Double? = nil,
         lastUsed: Double? = nil, key: String? = nil) {
        self.enabled = enabled
        self.url = url
        self.serverToken = serverToken
        self.tokenRequired = tokenRequired
        self.created = created
        self.lastUsed = lastUsed
        self.key = key
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = c.lenient(Bool.self, .enabled) ?? false
        url = c.lenient(String.self, .url) ?? ""
        serverToken = c.lenient(Bool.self, .serverToken) ?? false
        tokenRequired = c.lenient(Bool.self, .tokenRequired)
        created = c.lenient(Double.self, .created)
        lastUsed = c.lenient(Double.self, .lastUsed)
        key = c.lenient(String.self, .key)
    }
}

/// `GET /api/inbox` (server 0.49.0, own servers): model files a CAD program exported into the server's inbox folder.
struct Inbox: Decodable, Sendable, Equatable {
    var enabled: Bool
    var items: [InboxItem]

    enum CodingKeys: String, CodingKey { case enabled, items }

    init(enabled: Bool, items: [InboxItem]) {
        self.enabled = enabled
        self.items = items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = c.lenient(Bool.self, .enabled) ?? false
        items = (try? c.decode([InboxItem].self, forKey: .items)) ?? []
    }
}

struct InboxItem: Decodable, Sendable, Equatable, Identifiable {
    var id: String
    var name: String
    /// relative to the inbox folder
    var path: String
    var size: Double
    var modified: Double
    var found: Double
    /// `upload:<id>`, works like any upload link (prepare, `/api/files`, `/api/jobs`)
    var link: String
}

/// `/api/printers/<id>/orca-upload` (server 0.31.0): send from OrcaSlicer with an OctoPrint-compatible key per printer.
struct OrcaUpload: Codable, Sendable, Equatable {
    var enabled: Bool
    var url: String
    var created: Double?
    var lastUsed: Double?
    /// only in the answer to POST: shown once
    var key: String?

    enum CodingKeys: String, CodingKey {
        case enabled, url, created, key
        case lastUsed = "last_used"
    }

    init(enabled: Bool, url: String, created: Double? = nil, lastUsed: Double? = nil, key: String? = nil) {
        self.enabled = enabled; self.url = url; self.created = created; self.lastUsed = lastUsed; self.key = key
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = c.lenient(Bool.self, .enabled) ?? false
        url = c.lenient(String.self, .url) ?? ""
        created = c.lenient(Double.self, .created)
        lastUsed = c.lenient(Double.self, .lastUsed)
        key = c.lenient(String.self, .key)
    }
}

/// A spool booking kept in the cloud account (server 0.29.0): the cloud books it when the print is finished.
struct ServerBooking: Codable, Sendable, Equatable {
    struct Use: Codable, Sendable, Equatable {
        var spool: Int
        var grams: Double
        var label: String?
    }

    var id: String
    var printer: String
    var printerName: String?
    var file: String
    var job: String?
    var uses: [Use]
    var bookedUses: [Use]
    var created: Double
    var seen: Bool
    var progress: Double?
    /// wait | ready | ask | booked | dropped
    var state: String
    var askPart: Double?

    enum CodingKeys: String, CodingKey {
        case id, printer, file, job, uses, created, seen, progress, state
        case printerName = "printer_name"
        case bookedUses = "booked_uses"
        case askPart = "ask_part"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        printer = c.lenient(String.self, .printer) ?? ""
        printerName = c.lenient(String.self, .printerName)
        file = c.lenient(String.self, .file) ?? ""
        job = c.lenient(String.self, .job)
        uses = c.lenient([Use].self, .uses) ?? []
        bookedUses = c.lenient([Use].self, .bookedUses) ?? []
        created = c.lenient(Double.self, .created) ?? 0
        seen = c.lenient(Bool.self, .seen) ?? false
        progress = c.lenient(Double.self, .progress)
        state = c.lenient(String.self, .state) ?? "wait"
        askPart = c.lenient(Double.self, .askPart)
    }
}

/// `GET /api/bookings` / `POST /api/bookings/observe` (server 0.29.0).
struct ServerBookings: Decodable, Sendable, Equatable {
    var waiting: [ServerBooking]
    var open: [ServerBooking]
    var booked: [ServerBooking]
    /// only from `observe`: booked by this call
    var bookedNow: [ServerBooking]

    enum CodingKeys: String, CodingKey {
        case waiting, open, booked
        case bookedNow = "booked_now"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        waiting = c.lenient([ServerBooking].self, .waiting) ?? []
        open = c.lenient([ServerBooking].self, .open) ?? []
        booked = c.lenient([ServerBooking].self, .booked) ?? []
        bookedNow = c.lenient([ServerBooking].self, .bookedNow) ?? []
    }
}

/// Smart plug of a printer through Home Assistant (`GET /api/printers/<id>/power`, server 0.12.0).
struct PowerInfo: Codable, Sendable, Equatable {
    var available: Bool
    /// "on", "off", "unavailable", "unknown"; nil without a plug.
    var state: String?
    var error: String?

    enum CodingKeys: String, CodingKey { case available, state, error }

    init(available: Bool, state: String? = nil, error: String? = nil) {
        self.available = available; self.state = state; self.error = error
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        available = c.lenient(Bool.self, .available) ?? false
        state = c.lenient(String.self, .state)
        error = c.lenient(String.self, .error)
    }
}

/// `offline` is never sent by the server; the app uses it when a printer cannot be reached.
enum PrinterKind: String, Codable, Sendable {
    case idle, active, paused, done, stopped, error, unknown, offline

    init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        self = PrinterKind(rawValue: raw) ?? .unknown
    }

    var isBusy: Bool { self == .active || self == .paused }
}

/// Why a print is paused (server 0.55.0, Klipper/COSMOS). `lane` = id of the slot concerned.
struct PauseReason: Codable, Sendable, Equatable {
    /// tangle | cover | runout | error; nil or unknown values are possible.
    var code: String?
    /// The printer's own message (English).
    var text: String?
    var lane: String?
    var material: String?

    enum CodingKeys: String, CodingKey { case code, text, lane, material }

    init(code: String?, text: String? = nil, lane: String? = nil, material: String? = nil) {
        self.code = code; self.text = text; self.lane = lane; self.material = material
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = c.lenient(String.self, .code)
        text = c.lenient(String.self, .text).flatMap { $0.isEmpty ? nil : $0 }
        lane = c.lenient(String.self, .lane)
        material = c.lenient(String.self, .material)
    }

    func title(_ t: L10n) -> String {
        switch code {
        case "tangle": return t(.pauseTangle)
        case "cover": return t(.pauseCover)
        case "runout": return t(.pauseRunout)
        case "error": return t(.pauseError)
        default: return t(.pauseUnknown)
        }
    }

    /// What to do; for other reasons the printer's own message.
    func hint(_ t: L10n) -> String? {
        switch code {
        case "tangle": return t(.pauseTangleHint)
        case "cover": return t(.pauseCoverHint)
        case "runout": return t(.pauseRunoutHint)
        default: return text
        }
    }

    /// "Slot 2 · PLA", nil without a slot.
    var slot: String? {
        guard let lane, !lane.isEmpty else { return nil }
        let number = String(lane.reversed().prefix { $0.isASCII && $0.isNumber }.reversed())
        return [number.isEmpty ? lane : "Slot \(number)", material].compactMap { $0 }.joined(separator: " · ")
    }
}

/// One pause of a print (`pauses` of a job, server 0.55.0).
struct JobPause: Codable, Sendable, Equatable {
    /// Unix seconds; `until` nil = still paused.
    var at: Double
    var until: Double?
    var layer: Int?
    var reason: PauseReason

    enum CodingKeys: String, CodingKey { case at, until, layer }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        at = try c.decode(Double.self, forKey: .at)
        until = c.lenient(Double.self, .until)
        layer = c.lenient(Int.self, .layer)
        reason = try PauseReason(from: decoder)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(at, forKey: .at)
        try c.encodeIfPresent(until, forKey: .until)
        try c.encodeIfPresent(layer, forKey: .layer)
        try reason.encode(to: encoder)
    }
}

struct PrinterStatus: Codable, Sendable, Equatable {
    var state: String?
    var kind: PrinterKind
    var file: String?
    var progress: Double?
    var layer: Int?
    var layers: Int?
    var printDurationS: Double?
    var timeRemainingS: Double?
    var nozzle: Double?
    var nozzleTarget: Double?
    var bed: Double?
    var bedTarget: Double?
    var camera: String?
    /// Filament lanes of a multi-filament unit (AFC / CANVAS, server 0.8.0); empty without one.
    var lanes: [Lane] = []
    /// Printer control (server 0.10.0): temperatures per heater, fan speeds in %, lights, print speed in %.
    var heaters: [String: HeaterState] = [:]
    var fans: [String: Double] = [:]
    var lights: [String: Bool] = [:]
    var speed: Int?
    /// Klipper (server 0.16.0): Moonraker's own Spoolman link - it books the filament itself; nil = none.
    var spoolman: SpoolmanLink?
    /// Own servers with AI failure detection set up (server 0.23.0); nil = not set up.
    var watch: WatchState?
    /// Klipper/COSMOS (server 0.55.0): why the print is paused; nil = not paused or unknown.
    var pauseReason: PauseReason?

    enum CodingKeys: String, CodingKey {
        case state, kind, file, progress, layer, layers, nozzle, bed, camera, lanes, heaters, fans, lights, speed, spoolman
        case watch
        case pauseReason = "pause_reason"
        case printDurationS = "print_duration_s"
        case timeRemainingS = "time_remaining_s"
        case nozzleTarget = "nozzle_target"
        case bedTarget = "bed_target"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        state = c.lenient(String.self, .state)
        kind = c.lenient(PrinterKind.self, .kind) ?? .unknown
        file = c.lenient(String.self, .file)
        progress = c.lenient(Double.self, .progress)
        layer = c.lenient(Int.self, .layer) ?? c.lenient(Double.self, .layer).map { Int($0) }
        layers = c.lenient(Int.self, .layers) ?? c.lenient(Double.self, .layers).map { Int($0) }
        printDurationS = c.lenient(Double.self, .printDurationS)
        timeRemainingS = c.lenient(Double.self, .timeRemainingS)
        nozzle = c.lenient(Double.self, .nozzle)
        nozzleTarget = c.lenient(Double.self, .nozzleTarget)
        bed = c.lenient(Double.self, .bed)
        bedTarget = c.lenient(Double.self, .bedTarget)
        camera = c.lenient(String.self, .camera)
        lanes = c.lenient([Lane].self, .lanes) ?? []
        heaters = c.lenient([String: HeaterState].self, .heaters) ?? [:]
        fans = (c.lenient([String: Double?].self, .fans) ?? [:]).compactMapValues { $0 }
        lights = (c.lenient([String: Bool?].self, .lights) ?? [:]).compactMapValues { $0 }
        speed = c.lenient(Int.self, .speed) ?? c.lenient(Double.self, .speed).map { Int($0.rounded()) }
        spoolman = c.lenient(SpoolmanLink.self, .spoolman)
        watch = c.lenient(WatchState.self, .watch)
        pauseReason = c.lenient(PauseReason.self, .pauseReason)
    }

    init(kind: PrinterKind, state: String? = nil, lanes: [Lane] = []) {
        self.kind = kind; self.state = state; self.lanes = lanes
    }
}

/// Moonraker's `[spoolman]` link: `{"connected": true, "spool_id": 3}` (status `spoolman`, server 0.16.0).
struct SpoolmanLink: Codable, Sendable, Equatable {
    var connected: Bool
    var spoolId: Int?

    enum CodingKeys: String, CodingKey {
        case connected
        case spoolId = "spool_id"
    }

    init(connected: Bool, spoolId: Int? = nil) { self.connected = connected; self.spoolId = spoolId }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        connected = c.lenient(Bool.self, .connected) ?? false
        spoolId = c.lenient(Int.self, .spoolId)
    }
}

/// AI failure detection of one printer (server 0.23.0: Obico's ML API on the user's server checks camera frames).
struct WatchState: Codable, Sendable, Equatable {
    enum Phase: String, Codable, Sendable {
        case idle, warming, watching, alert, muted

        init(from decoder: Decoder) throws {
            let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
            self = Phase(rawValue: raw) ?? .idle
        }
    }

    var state: Phase
    var score: Double
    var threshold: Double
    var frames: Int
    var lastCheck: Double?
    var alertedAt: Double?
    var paused: Bool
    var action: String
    var error: String?
    /// a checked frame can be fetched (`/watch/frame`)
    var frame: Bool

    enum CodingKeys: String, CodingKey {
        case state, score, threshold, frames, paused, action, error, frame
        case lastCheck = "last_check"
        case alertedAt = "alerted_at"
    }

    init(state: Phase, paused: Bool = false, error: String? = nil, frame: Bool = false, lastCheck: Double? = nil) {
        self.state = state; score = 0; threshold = 0; frames = 0; self.lastCheck = lastCheck; alertedAt = nil
        self.paused = paused; action = "notify"; self.error = error; self.frame = frame
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        state = c.lenient(Phase.self, .state) ?? .idle
        score = c.lenient(Double.self, .score) ?? 0
        threshold = c.lenient(Double.self, .threshold) ?? 0
        frames = c.lenient(Int.self, .frames) ?? 0
        lastCheck = c.lenient(Double.self, .lastCheck)
        alertedAt = c.lenient(Double.self, .alertedAt)
        paused = c.lenient(Bool.self, .paused) ?? false
        action = c.lenient(String.self, .action) ?? "notify"
        error = c.lenient(String.self, .error)
        frame = c.lenient(Bool.self, .frame) ?? false
    }
}

/// `GET/PUT /api/failure-detection/config` (server 0.23.0).
struct FailureConfig: Codable, Sendable, Equatable {
    var configured: Bool
    var mlUrl: String?
    var tokenSet: Bool
    var serverUrl: String?
    var interval: Int?
    var sensitivity: String
    var action: String
    /// only in the answer to a save: what the ML API found on the test frame
    var testDetections: Int?

    enum CodingKeys: String, CodingKey {
        case configured, interval, sensitivity, action, test
        case mlUrl = "ml_url"
        case tokenSet = "token_set"
        case serverUrl = "server_url"
    }

    private struct Test: Codable { var detections: Int? }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        configured = c.lenient(Bool.self, .configured) ?? false
        mlUrl = c.lenient(String.self, .mlUrl)
        tokenSet = c.lenient(Bool.self, .tokenSet) ?? false
        serverUrl = c.lenient(String.self, .serverUrl)
        interval = c.lenient(Int.self, .interval)
        sensitivity = c.lenient(String.self, .sensitivity) ?? "medium"
        action = c.lenient(String.self, .action) ?? "notify"
        testDetections = c.lenient(Test.self, .test)?.detections
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(configured, forKey: .configured)
        try c.encodeIfPresent(mlUrl, forKey: .mlUrl)
        try c.encode(tokenSet, forKey: .tokenSet)
        try c.encodeIfPresent(serverUrl, forKey: .serverUrl)
        try c.encodeIfPresent(interval, forKey: .interval)
        try c.encode(sensitivity, forKey: .sensitivity)
        try c.encode(action, forKey: .action)
    }
}

/// `GET|PUT|DELETE /api/printers/<id>/power/config` (server 0.12.0, `auto_on` 0.46.0): the smart plug through Home
/// Assistant. Never contains the token.
struct PowerConfig: Codable, Sendable, Equatable {
    var configured: Bool
    /// running as Home Assistant add-on: address and token may stay empty
    var addon: Bool
    var url: String
    var entity: String
    var tokenSet: Bool
    var autoOn: Bool

    enum CodingKeys: String, CodingKey {
        case configured, addon, url, entity
        case tokenSet = "token_set"
        case autoOn = "auto_on"
    }

    init(configured: Bool = false, addon: Bool = false, url: String = "", entity: String = "", tokenSet: Bool = false,
         autoOn: Bool = false) {
        self.configured = configured; self.addon = addon; self.url = url; self.entity = entity
        self.tokenSet = tokenSet; self.autoOn = autoOn
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        configured = c.lenient(Bool.self, .configured) ?? false
        addon = c.lenient(Bool.self, .addon) ?? false
        url = c.lenient(String.self, .url) ?? ""
        entity = c.lenient(String.self, .entity) ?? ""
        tokenSet = c.lenient(Bool.self, .tokenSet) ?? false
        autoOn = c.lenient(Bool.self, .autoOn) ?? false
    }
}

/// `POST /api/printers/<id>/power/entities`: switchable entities of Home Assistant (switch, light, input_boolean).
struct PowerEntity: Codable, Sendable, Equatable, Identifiable {
    var entity: String
    var name: String
    var state: String?
    var id: String { entity }
}

/// `POST /api/printers/<id>/power/test`: `ok` with the plug's name and state, else the error.
struct PowerTest: Codable, Sendable, Equatable {
    var ok: Bool
    var state: String?
    var name: String?
    var error: String?
}

/// `GET/PUT /api/manyfold/config` (server 0.21.0): never contains the key.
struct ManyfoldConfig: Codable, Sendable, Equatable {
    var configured: Bool
    var url: String?
    var tokenSet: Bool
    /// only in the answer to a save
    var models: Int?

    enum CodingKeys: String, CodingKey {
        case configured, url, models
        case tokenSet = "token_set"
    }

    init(configured: Bool, url: String? = nil, tokenSet: Bool = false, models: Int? = nil) {
        self.configured = configured; self.url = url; self.tokenSet = tokenSet; self.models = models
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        configured = c.lenient(Bool.self, .configured) ?? false
        url = c.lenient(String.self, .url)
        // the save answer has no token_set: a configured library has a key
        tokenSet = c.lenient(Bool.self, .tokenSet) ?? configured
        models = c.lenient(Int.self, .models)
    }
}

/// A SpoolmanDB brand (server 0.19.0).
struct FilamentBrand: Codable, Sendable, Equatable, Identifiable {
    var name: String
    var count: Int
    var id: String { name }
}

/// A SpoolmanDB filament: one per name + material + colour; `weights` = the sizes it is sold in (server 0.19.0).
struct FilamentPreset: Codable, Sendable, Equatable {
    struct Size: Codable, Sendable, Equatable {
        var weight: Double
        var spoolWeight: Double?
        enum CodingKeys: String, CodingKey {
            case weight
            case spoolWeight = "spool_weight"
        }
    }

    var name: String
    var material: String
    var colorHex: String?
    var density: Double?
    var extruderTemp: Double?
    var finish: String?
    var weights: [Size]

    enum CodingKeys: String, CodingKey {
        case name, material, density, finish, weights
        case colorHex = "color_hex"
        case extruderTemp = "extruder_temp"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.lenient(String.self, .name) ?? ""
        material = c.lenient(String.self, .material) ?? ""
        colorHex = c.lenient(String.self, .colorHex)
        density = c.lenient(Double.self, .density)
        extruderTemp = c.lenient(Double.self, .extruderTemp)
        finish = c.lenient(String.self, .finish)
        weights = c.lenient([Size].self, .weights) ?? []
    }
}

/// Answer of `POST /api/profiles/orca-cloud` (server 0.18.0).
struct OrcaCloudImport: Decodable, Sendable, Equatable {
    struct Bundle: Decodable, Sendable, Equatable { var name: String? }
    struct Skipped: Decodable, Sendable, Equatable { var name: String?; var error: String? }
    var bundle: Bundle
    var imported: [UserProfile]
    var skipped: [Skipped]
}

struct HeaterState: Codable, Sendable, Equatable {
    var actual: Double?
    var target: Double?

    init(actual: Double? = nil, target: Double? = nil) { self.actual = actual; self.target = target }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        actual = c.lenient(Double.self, .actual)
        target = c.lenient(Double.self, .target)
    }

    enum CodingKeys: String, CodingKey { case actual, target }
}

/// A filament lane of a multi-filament unit (AFC / CANVAS); `tool` is the T number it prints as.
struct Lane: Codable, Sendable, Equatable, Identifiable {
    var id: String
    var tool: Int?
    var unit: String?
    var material: String?
    var color: String?
    var filament: String?
    var weightG: Double?
    var loaded: Bool
    var inToolhead: Bool
    var status: String?
    /// Spoolman spool AFC assigned to the lane (server 0.16.0); nil = none.
    var spoolId: Int?

    enum CodingKeys: String, CodingKey {
        case id, tool, unit, material, color, filament, loaded, status
        case weightG = "weight_g"
        case inToolhead = "in_toolhead"
        case spoolId = "spool_id"
    }

    init(id: String, tool: Int?, material: String? = nil, color: String? = nil, filament: String? = nil,
         loaded: Bool = true, inToolhead: Bool = false) {
        self.id = id; self.tool = tool; self.material = material; self.color = color; self.filament = filament
        self.loaded = loaded; self.inToolhead = inToolhead
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.lenient(String.self, .id) ?? "?"
        tool = c.lenient(Int.self, .tool)
        unit = c.lenient(String.self, .unit)
        material = c.lenient(String.self, .material).flatMap { $0.isEmpty ? nil : $0 }
        color = c.lenient(String.self, .color).flatMap { $0.isEmpty ? nil : $0 }
        filament = c.lenient(String.self, .filament).flatMap { $0.isEmpty ? nil : $0 }
        weightG = c.lenient(Double.self, .weightG)
        loaded = c.lenient(Bool.self, .loaded) ?? false
        inToolhead = c.lenient(Bool.self, .inToolhead) ?? false
        status = c.lenient(String.self, .status)
        spoolId = c.lenient(Int.self, .spoolId)
    }
}

/// What a printer can be controlled with (`GET /api/printers/{id}/controls`, server 0.10.0).
struct Controls: Codable, Sendable, Equatable {
    struct Heater: Codable, Sendable, Equatable, Identifiable {
        var id: String
        var max: Double
    }
    struct Item: Codable, Sendable, Equatable, Identifiable {
        var id: String
    }
    /// Either fixed modes (Centauri Carbon: 50/100/130/160) or a free range in %.
    struct Speed: Codable, Sendable, Equatable {
        var modes: [Int]?
        var min: Int?
        var max: Int?
    }

    var heaters: [Heater]
    var fans: [Item]
    var lights: [Item]
    var speed: Speed?
    var history: Bool

    enum CodingKeys: String, CodingKey { case heaters, fans, lights, speed, history }

    init(heaters: [Heater] = [], fans: [Item] = [], lights: [Item] = [], speed: Speed? = nil, history: Bool = false) {
        self.heaters = heaters; self.fans = fans; self.lights = lights; self.speed = speed; self.history = history
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        heaters = c.lenient([Heater].self, .heaters) ?? []
        fans = c.lenient([Item].self, .fans) ?? []
        lights = c.lenient([Item].self, .lights) ?? []
        speed = c.lenient(Speed.self, .speed)
        history = c.lenient(Bool.self, .history) ?? false
    }

    /// Speed values offered in the app: the modes, else steps inside the printer's range.
    var speedValues: [Int] {
        guard let speed else { return [] }
        if let modes = speed.modes, !modes.isEmpty { return modes }
        return [50, 75, 100, 125, 150].filter { $0 >= (speed.min ?? 10) && $0 <= (speed.max ?? 300) }
    }
}

/// Temperature history per heater: points `(seconds before now, actual, target)`.
struct TempHistory: Codable, Sendable, Equatable {
    struct Point: Sendable, Equatable {
        var t: Double
        var actual: Double?
        var target: Double?
    }

    var series: [String: [Point]]
    var source: String

    enum CodingKeys: String, CodingKey { case series, source }

    init(series: [String: [Point]], source: String = "") { self.series = series; self.source = source }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        source = c.lenient(String.self, .source) ?? ""
        let raw = c.lenient([String: [[Double?]]].self, .series) ?? [:]
        series = raw.mapValues { rows in
            rows.compactMap { r in
                guard let t = r.first ?? nil else { return nil }
                return Point(t: t, actual: r.count > 1 ? r[1] : nil, target: r.count > 2 ? r[2] : nil)
            }
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(series.mapValues { $0.map { [$0.t, $0.actual, $0.target] } }, forKey: .series)
        try c.encode(source, forKey: .source)
    }
}

/// `GET /api/printers/{id}/camera` (server 0.9.0).
struct CameraInfo: Codable, Sendable, Equatable {
    var available: Bool
    var stream: Bool
    var snapshot: Bool
    var name: String?

    init(available: Bool, stream: Bool = false, snapshot: Bool = false, name: String? = nil) {
        self.available = available; self.stream = stream; self.snapshot = snapshot; self.name = name
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        available = c.lenient(Bool.self, .available) ?? false
        stream = c.lenient(Bool.self, .stream) ?? false
        snapshot = c.lenient(Bool.self, .snapshot) ?? false
        name = c.lenient(String.self, .name)
    }

    enum CodingKeys: String, CodingKey { case available, stream, snapshot, name }
}

/// An OrcaSlicer preset uploaded to the server (issue #2, server 0.7.0).
struct UserProfile: Codable, Sendable, Equatable, Identifiable {
    var file: String
    var kind: String
    var name: String?
    var inherits: String?
    var printStart: Bool
    var error: String?
    var id: String { file }

    enum CodingKeys: String, CodingKey {
        case file, kind, name, inherits, error
        case printStart = "print_start"
    }

    init(file: String, kind: String = "machine", name: String? = nil, inherits: String? = nil, printStart: Bool = false) {
        self.file = file; self.kind = kind; self.name = name; self.inherits = inherits; self.printStart = printStart
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        file = try c.decode(String.self, forKey: .file)
        kind = c.lenient(String.self, .kind) ?? "unknown"
        name = c.lenient(String.self, .name)
        inherits = c.lenient(String.self, .inherits)
        printStart = c.lenient(Bool.self, .printStart) ?? false
        error = c.lenient(String.self, .error)
    }
}

/// Printer preset in use: uploaded (`machineFile`), set by hand in config.yaml (`configFile`) or the system preset.
struct PrinterProfile: Codable, Sendable, Equatable {
    var machine: String
    var machineFile: String?
    var configFile: String?
    var machinePreset: String?

    enum CodingKeys: String, CodingKey {
        case machine
        case machineFile = "machine_file"
        case configFile = "config_file"
        case machinePreset = "machine_preset"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        machine = c.lenient(String.self, .machine) ?? ""
        machineFile = c.lenient(String.self, .machineFile)
        configFile = c.lenient(String.self, .configFile)
        machinePreset = c.lenient(String.self, .machinePreset)
    }
}

struct Defaults: Codable, Sendable, Equatable {
    var filament: String
    var process: String
    var bedType: String
    var supports: String
    var brim: String
    var infill: Int?
    var walls: Int?
    var layerHeight: String?
    /// Server 0.15.2: the quality's infill pattern and infill line width in mm (nil = given in % or older server).
    var infillPattern: String?
    var infillLineWidth: Double?

    enum CodingKeys: String, CodingKey {
        case filament, process, supports, brim, infill, walls
        case bedType = "bed_type"
        case layerHeight = "layer_height"
        case infillPattern = "infill_pattern"
        case infillLineWidth = "infill_line_width"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        filament = try c.decode(String.self, forKey: .filament)
        process = try c.decode(String.self, forKey: .process)
        bedType = c.lenient(String.self, .bedType) ?? ""
        supports = c.lenient(String.self, .supports) ?? "off"
        brim = c.lenient(String.self, .brim) ?? "auto"
        infill = c.lenient(Int.self, .infill)
        walls = c.lenient(Int.self, .walls)
        layerHeight = c.lenient(String.self, .layerHeight)
        infillPattern = c.lenient(String.self, .infillPattern)
        infillLineWidth = c.lenient(Double.self, .infillLineWidth)
    }

    init(filament: String, process: String, bedType: String, supports: String = "off", brim: String = "auto",
         infill: Int? = nil, walls: Int? = nil, layerHeight: String? = nil, infillPattern: String? = nil,
         infillLineWidth: Double? = nil) {
        self.filament = filament; self.process = process; self.bedType = bedType; self.supports = supports
        self.brim = brim; self.infill = infill; self.walls = walls; self.layerHeight = layerHeight
        self.infillPattern = infillPattern; self.infillLineWidth = infillLineWidth
    }
}

struct Options: Codable, Sendable, Equatable {
    var printer: String
    var materials: [String]
    var processes: [String]
    var plates: [String]
    var supports: [String]
    var brims: [String]
    var defaults: Defaults
    /// OrcaSlicer infill patterns the server accepts (0.15.2); nil on older servers = no choice.
    var infillPatterns: [String]?
    /// Uploaded quality/material presets among `materials` / `processes` (server 0.13.0); shown first as own profiles.
    var own: OwnPresets?

    enum CodingKeys: String, CodingKey {
        case printer, materials, processes, plates, supports, brims, defaults, own
        case infillPatterns = "infill_patterns"
    }
}

struct OwnPresets: Codable, Sendable, Equatable {
    var materials: [String]
    var processes: [String]

    enum CodingKeys: String, CodingKey { case materials, processes }

    init(materials: [String] = [], processes: [String] = []) {
        self.materials = materials; self.processes = processes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        materials = c.lenient([String].self, .materials) ?? []
        processes = c.lenient([String].self, .processes) ?? []
    }
}

/// Per-job overrides sent to `POST /api/jobs` (nil = keep the profile value) and echoed back in `Job.request`.
/// `filaments`: multicolour, one preset per filament of the model (index 0 = filament 1, nil = `filament`).
struct JobOptions: Codable, Sendable, Equatable, Hashable {
    var filament: String?
    var process: String?
    var bedType: String?
    var supports: String?
    var brim: String?
    var infill: Int?
    /// Server 0.15.2: OrcaSlicer sparse_infill_pattern; older servers ignore it.
    var infillPattern: String?
    var walls: Int?
    var filaments: [String?]?
    /// Plate (server 0.14.0): copies 1-50 (OrcaSlicer fits as many as it can), tilt in degrees before slicing,
    /// size in percent, lay flat automatically (nil = printer setting). Older servers ignore them.
    var copies: Int?
    var rotateX: Double?
    var rotateY: Double?
    var scale: Int?
    var orient: Bool?

    enum CodingKeys: String, CodingKey {
        case filament, process, supports, brim, infill, walls, filaments, copies, scale, orient
        case bedType = "bed_type"
        case rotateX = "rotate_x"
        case rotateY = "rotate_y"
        case infillPattern = "infill_pattern"
    }

    init(filament: String? = nil, process: String? = nil, bedType: String? = nil, supports: String? = nil,
         brim: String? = nil, infill: Int? = nil, infillPattern: String? = nil, walls: Int? = nil,
         filaments: [String?]? = nil, copies: Int? = nil, rotateX: Double? = nil, rotateY: Double? = nil,
         scale: Int? = nil, orient: Bool? = nil) {
        self.filament = filament; self.process = process; self.bedType = bedType; self.supports = supports
        self.brim = brim; self.infill = infill; self.infillPattern = infillPattern; self.walls = walls
        self.filaments = filaments
        self.copies = copies; self.rotateX = rotateX; self.rotateY = rotateY; self.scale = scale; self.orient = orient
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        filament = c.lenient(String.self, .filament)
        process = c.lenient(String.self, .process)
        bedType = c.lenient(String.self, .bedType)
        supports = c.lenient(String.self, .supports)
        brim = c.lenient(String.self, .brim)
        infill = c.lenient(Int.self, .infill)
        infillPattern = c.lenient(String.self, .infillPattern)
        walls = c.lenient(Int.self, .walls)
        filaments = c.lenient([String?].self, .filaments)
        copies = c.lenient(Int.self, .copies)
        rotateX = c.lenient(Double.self, .rotateX)
        rotateY = c.lenient(Double.self, .rotateY)
        scale = c.lenient(Int.self, .scale)
        orient = c.lenient(Bool.self, .orient)
    }
}

/// Filaments (colours) of a model from its 3MF project (`GET /api/inspect`); `used` = indices printed with,
/// `painted` = painted areas, so every filament of the project counts as used.
struct ModelColors: Codable, Sendable, Equatable {
    struct Filament: Codable, Sendable, Equatable, Identifiable {
        var index: Int
        var color: String
        var type: String?
        var name: String?
        var id: Int { index }

        enum CodingKeys: String, CodingKey { case index, color, type, name }

        init(index: Int, color: String, type: String? = nil, name: String? = nil) {
            self.index = index; self.color = color; self.type = type; self.name = name
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            index = try c.decode(Int.self, forKey: .index)
            color = c.lenient(String.self, .color) ?? "#808080"
            type = c.lenient(String.self, .type)
            name = c.lenient(String.self, .name)
        }
    }

    var file: String?
    var filaments: [Filament]
    var used: [Int]
    var painted: Bool

    enum CodingKeys: String, CodingKey { case file, filaments, used, painted }

    init(file: String? = nil, filaments: [Filament], used: [Int], painted: Bool = false) {
        self.file = file; self.filaments = filaments; self.used = used; self.painted = painted
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        file = c.lenient(String.self, .file)
        filaments = c.lenient([Filament].self, .filaments) ?? []
        used = c.lenient([Int].self, .used) ?? []
        painted = c.lenient(Bool.self, .painted) ?? false
    }

    /// More than one colour is actually printed: the app offers a material per colour.
    var isMulticolor: Bool { filaments.count > 1 && used.count > 1 }
    /// The filaments that are printed with, in project order.
    var usedFilaments: [Filament] { filaments.filter { used.contains($0.index) } }
}

struct ModelFile: Codable, Sendable, Hashable, Identifiable {
    var index: Int
    var name: String
    var size: Int?
    var id: Int { index }
}

enum JobState: String, Codable, Sendable {
    case slicing, sliced, sending, uploading, uploaded, started, finished, cancelled, error, running, done, unknown
    /// Server 0.51.0: switched on, but a slot holds another material (or is empty) - waits for "print anyway / don't".
    case needsDecision = "needs_decision"

    init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        self = JobState(rawValue: raw) ?? .unknown
    }

    /// The server is working on the job.
    var isWorking: Bool { self == .slicing || self == .running || self == .sending || self == .needsDecision }
    /// The print is over (server 0.33.0 follows started jobs): it can be sent again.
    var isOver: Bool { self == .finished || self == .cancelled }
}

/// Time-lapse of a print (server 0.32.0).
struct Timelapse: Codable, Sendable, Equatable {
    enum Phase: String, Codable, Sendable {
        case recording, rendering, ready, failed

        init(from decoder: Decoder) throws {
            let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
            self = Phase(rawValue: raw) ?? .failed
        }
    }

    var state: Phase
    var frames: Int
    var error: String?

    init(state: Phase, frames: Int = 0, error: String? = nil) {
        self.state = state; self.frames = frames; self.error = error
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        state = c.lenient(Phase.self, .state) ?? .failed
        frames = c.lenient(Int.self, .frames) ?? 0
        error = c.lenient(String.self, .error)
    }
}

struct JobResult: Codable, Sendable, Equatable {
    var printer: String
    var sourceFile: String?
    var printTime: String?
    var filamentG: Double?
    var filamentM: Double?
    var layers: Int?
    var profiles: [String: String]
    var overrides: [String: String]
    /// Multicolour: preset, colour and grams per filament.
    var filaments: [FilamentUse]
    /// Server 0.14.0: copies asked for and copies on the plate (both nil for one copy); `knowsPlate` is false
    /// for older servers, which ignore the plate options.
    var copiesRequested: Int?
    var copies: Int?
    var knowsPlate = false
    /// Path of the G-code on the server; its file name is the name on the printer.
    var gcode: String?

    struct FilamentUse: Codable, Sendable, Equatable, Identifiable {
        var index: Int
        var color: String?
        var preset: String
        var grams: Double?
        var id: Int { index }

        enum CodingKeys: String, CodingKey { case index, color, preset, grams }

        init(index: Int, color: String? = nil, preset: String = "", grams: Double? = nil) {
            self.index = index; self.color = color; self.preset = preset; self.grams = grams
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            index = try c.decode(Int.self, forKey: .index)
            color = c.lenient(String.self, .color)
            preset = c.lenient(String.self, .preset) ?? ""
            grams = c.lenient(Double.self, .grams)
        }
    }

    enum CodingKeys: String, CodingKey {
        case printer, layers, profiles, overrides, filaments, copies, gcode
        case sourceFile = "source_file"
        case copiesRequested = "copies_requested"
        case printTime = "print_time"
        case filamentG = "filament_g"
        case filamentM = "filament_m"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        printer = c.lenient(String.self, .printer) ?? ""
        sourceFile = c.lenient(String.self, .sourceFile)
        printTime = c.lenient(String.self, .printTime)
        filamentG = c.lenient(Double.self, .filamentG)
        filamentM = c.lenient(Double.self, .filamentM)
        layers = c.lenient(Int.self, .layers)
        profiles = c.lenient([String: String].self, .profiles) ?? [:]
        overrides = c.lenient([String: String].self, .overrides) ?? [:]
        filaments = c.lenient([FilamentUse].self, .filaments) ?? []
        copiesRequested = c.lenient(Int.self, .copiesRequested)
        copies = c.lenient(Int.self, .copies)
        knowsPlate = c.contains(.copiesRequested)
        gcode = c.lenient(String.self, .gcode)
    }

    init(printer: String, sourceFile: String? = nil, printTime: String? = nil, filamentG: Double? = nil,
         filamentM: Double? = nil, layers: Int? = nil, profiles: [String: String] = [:],
         overrides: [String: String] = [:], filaments: [FilamentUse] = []) {
        self.printer = printer; self.sourceFile = sourceFile; self.printTime = printTime
        self.filamentG = filamentG; self.filamentM = filamentM; self.layers = layers
        self.profiles = profiles; self.overrides = overrides; self.filaments = filaments
    }
}

struct JobRequest: Codable, Sendable, Equatable {
    var link: String
    var printer: String?
    var file: String?
    var options: JobOptions?
    var name: String?
}

struct Job: Codable, Sendable, Equatable, Identifiable {
    var id: String
    var kind: String
    var state: JobState
    var log: [String]
    var result: JobResult?
    var error: String?
    var created: Double
    var printer: String?
    var request: JobRequest
    /// Sent through a bridge (server 0.29.0): the file's name on the printer.
    var printerFile: String?
    /// Time-lapse of this print (server 0.32.0).
    var timelapse: Timelapse?
    /// % of a started print, as last seen by the server (0.33.0).
    var progress: Double?
    /// Server 0.50.0: the chosen slots didn't fit any more right before the start (after switching the printer on).
    var slotProblems: [SlotProblem]?
    /// Server 0.51.0: while `needsDecision` - until when the job waits.
    var decision: JobDecision?
    /// Server 0.55.0: every pause of the print, oldest first.
    var pauses: [JobPause] = []

    enum CodingKeys: String, CodingKey {
        case id, kind, state, log, result, error, created, printer, request, timelapse, progress, decision, pauses
        case printerFile = "printer_file"
        case slotProblems = "slot_problems"
    }

    /// Started on the printer itself, not through PocketPrint3D (server 0.40.0): no G-code, nothing to send again.
    var isExternal: Bool { kind == Job.external }
    static let external = "external"

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        kind = c.lenient(String.self, .kind) ?? ""
        state = c.lenient(JobState.self, .state) ?? .unknown
        log = c.lenient([String].self, .log) ?? []
        result = c.lenient(JobResult.self, .result)
        error = c.lenient(String.self, .error)
        created = c.lenient(Double.self, .created) ?? 0
        printer = c.lenient(String.self, .printer)
        request = c.lenient(JobRequest.self, .request) ?? JobRequest(link: "")
        printerFile = c.lenient(String.self, .printerFile).flatMap { $0.isEmpty ? nil : $0 }
        timelapse = c.lenient(Timelapse.self, .timelapse)
        progress = c.lenient(Double.self, .progress)
        slotProblems = c.lenient([SlotProblem].self, .slotProblems).flatMap { $0.isEmpty ? nil : $0 }
        decision = c.lenient(JobDecision.self, .decision)
        pauses = c.lenient([JobPause].self, .pauses) ?? []
    }

    init(id: String, kind: String = "prepare", state: JobState, log: [String] = [], result: JobResult? = nil,
         error: String? = nil, created: Double = 0, printer: String? = nil, request: JobRequest,
         printerFile: String? = nil, timelapse: Timelapse? = nil) {
        self.id = id; self.kind = kind; self.state = state; self.log = log; self.result = result
        self.error = error; self.created = created; self.printer = printer; self.request = request
        self.printerFile = printerFile; self.timelapse = timelapse
    }
}

/// Server 0.51.0: a job waiting for the user (`state: needs_decision`).
struct JobDecision: Codable, Sendable, Equatable {
    var until: Double
    var problems: [SlotProblem]
}

/// Server 0.51.0 push notifications (`GET /api/push`).
struct PushInfo: Codable, Sendable, Equatable {
    /// Where the phone registers its tokens; nil = this server is the relay (the cloud).
    var relay: String?
    var relayHere: Bool
    var available: Bool
    var devices: [PushDevice]

    enum CodingKeys: String, CodingKey {
        case relay, available, devices
        case relayHere = "relay_here"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        relay = c.lenient(String.self, .relay)
        relayHere = c.lenient(Bool.self, .relayHere) ?? false
        available = c.lenient(Bool.self, .available) ?? true
        devices = c.lenient([PushDevice].self, .devices) ?? []
    }
}

/// Which notifications a phone wants (server defaults: everything but `info`).
struct PushPrefs: Codable, Sendable, Equatable {
    var done = true
    var problems = true
    var decisions = true
    var info = false
    /// Server 0.54.0: first layer / halfway notifications and the "finished" one with a camera picture.
    var snapshots = false
    var activities = true
    var muted: [String] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        done = c.lenient(Bool.self, .done) ?? true
        problems = c.lenient(Bool.self, .problems) ?? true
        decisions = c.lenient(Bool.self, .decisions) ?? true
        info = c.lenient(Bool.self, .info) ?? false
        snapshots = c.lenient(Bool.self, .snapshots) ?? false
        activities = c.lenient(Bool.self, .activities) ?? true
        muted = c.lenient([String].self, .muted) ?? []
    }
}

struct PushDevice: Codable, Sendable, Equatable, Identifiable {
    var id: String
    var name: String
    var prefs: PushPrefs
    var liveActivities: Bool
    var lastError: String?

    enum CodingKeys: String, CodingKey {
        case id, name, prefs
        case liveActivities = "live_activities"
        case lastError = "last_error"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = c.lenient(String.self, .name) ?? ""
        prefs = c.lenient(PushPrefs.self, .prefs) ?? PushPrefs()
        liveActivities = c.lenient(Bool.self, .liveActivities) ?? false
        lastError = c.lenient(String.self, .lastError)
    }
}

/// The push relay's answer to a token registration.
struct PushHandle: Codable, Sendable, Equatable {
    var handle: String
    var secret: String
}

/// Server 0.50.0: why a start was refused right before it (`/send` `expect`): problem = missing | empty | material | color.
struct SlotProblem: Codable, Sendable, Equatable {
    var tool: Int
    var lane: String?
    var problem: String
    var expected: String?
    var found: String?
}

/// Server 0.50.0 `GET /api/printers/{id}/lanes`: live slots, or the last ones seen while the printer is off.
struct KnownLanes: Codable, Sendable, Equatable {
    var lanes: [Lane]
    var live: Bool
    var seenAt: Double?

    enum CodingKeys: String, CodingKey {
        case lanes, live
        case seenAt = "seen_at"
    }

    init(lanes: [Lane], live: Bool, seenAt: Double?) { self.lanes = lanes; self.live = live; self.seenAt = seenAt }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lanes = c.lenient([Lane].self, .lanes) ?? []
        live = c.lenient(Bool.self, .live) ?? false
        seenAt = c.lenient(Double.self, .seenAt)
    }
}

struct JobSummary: Codable, Sendable, Equatable, Identifiable {
    var id: String
    var kind: String
    var state: JobState
    var error: String?
    var created: Double
    var printer: String?
    var link: String?
    var file: String?
    var printTime: String?
    var filamentG: Double?
    /// Server 0.40.0: % of a started print.
    var progress: Double?

    enum CodingKeys: String, CodingKey {
        case id, kind, state, error, created, printer, link, file, progress
        case printTime = "print_time"
        case filamentG = "filament_g"
    }

    var isExternal: Bool { kind == Job.external }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        kind = c.lenient(String.self, .kind) ?? ""
        state = c.lenient(JobState.self, .state) ?? .unknown
        error = c.lenient(String.self, .error)
        created = c.lenient(Double.self, .created) ?? 0
        printer = c.lenient(String.self, .printer)
        link = c.lenient(String.self, .link)
        file = c.lenient(String.self, .file)
        printTime = c.lenient(String.self, .printTime)
        filamentG = c.lenient(Double.self, .filamentG)
        progress = c.lenient(Double.self, .progress)
    }
}

/// "Always make a time-lapse" on an own server (0.40.0).
struct TimelapseConfig: Codable, Sendable, Equatable {
    var always: Bool
}

struct Upload: Codable, Sendable, Equatable {
    var id: String
    var link: String
    var name: String
    var size: Int
}

struct Source: Codable, Sendable, Equatable, Identifiable {
    var id: String
    var name: String
    var available: Bool
}

enum SortKey: String, Sendable, CaseIterable {
    case relevant, popular, makes
}

struct ModelHit: Codable, Sendable, Equatable, Identifiable {
    var source: String
    var id: String
    var name: String
    var url: String
    var author: String?
    var thumbnail: String?
    var likes: Int?
    var downloads: Int?
    var makes: Int?
    var license: String?
    /// What to slice when it isn't `url` (server 0.21.0, Manyfold: "manyfold:<id>"; `url` is then its web page).
    var link: String?

    /// Unique across sources (list identity).
    var key: String { "\(source)-\(id)" }
    /// The link for `/api/files` and new jobs.
    var sliceLink: String { link?.isEmpty == false ? link! : url }

    enum CodingKeys: String, CodingKey { case source, id, name, url, author, thumbnail, likes, downloads, makes, license, link }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        source = try c.decode(String.self, forKey: .source)
        id = c.lenient(String.self, .id) ?? c.lenient(Int.self, .id).map(String.init) ?? ""
        name = c.lenient(String.self, .name) ?? "?"
        url = c.lenient(String.self, .url) ?? ""
        author = c.lenient(String.self, .author)
        thumbnail = c.lenient(String.self, .thumbnail)
        likes = c.lenient(Int.self, .likes)
        downloads = c.lenient(Int.self, .downloads)
        makes = c.lenient(Int.self, .makes)
        license = c.lenient(String.self, .license)
        link = c.lenient(String.self, .link)
    }
}

struct Recommended: Codable, Sendable, Equatable {
    var nozzle: String?
    var layerHeight: String?
    var material: String?
    var weightG: Double?
    var printHours: Double?

    enum CodingKeys: String, CodingKey {
        case nozzle, material
        case layerHeight = "layer_height"
        case weightG = "weight_g"
        case printHours = "print_hours"
    }

    var isEmpty: Bool { nozzle == nil && layerHeight == nil && material == nil && weightG == nil && printHours == nil }
}

struct ModelDetailFile: Codable, Sendable, Equatable {
    var name: String
    var size: Int?
    var sliceable: Bool
}

struct ModelDetail: Codable, Sendable, Equatable {
    var hit: ModelHit
    var images: [String]
    var summary: String
    var description: String
    var category: String?
    var recommended: Recommended
    var files: [ModelDetailFile]
    /// Server 0.17.1: "external" = only downloadable on the source's own site (MakerWorld); else "server".
    var download: String
    /// MakerWorld's print profiles of the model.
    var variants: [ModelVariant]

    var external: Bool { download == "external" }

    enum CodingKeys: String, CodingKey { case images, summary, description, category, recommended, files, download, variants }

    init(from decoder: Decoder) throws {
        hit = try ModelHit(from: decoder)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        images = c.lenient([String].self, .images) ?? []
        summary = c.lenient(String.self, .summary) ?? ""
        description = c.lenient(String.self, .description) ?? ""
        category = c.lenient(String.self, .category)
        recommended = c.lenient(Recommended.self, .recommended) ?? Recommended()
        files = c.lenient([ModelDetailFile].self, .files) ?? []
        download = c.lenient(String.self, .download) ?? "server"
        variants = c.lenient([ModelVariant].self, .variants) ?? []
    }

    func encode(to encoder: Encoder) throws {
        try hit.encode(to: encoder)
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(images, forKey: .images)
        try c.encode(summary, forKey: .summary)
        try c.encode(description, forKey: .description)
        try c.encodeIfPresent(category, forKey: .category)
        try c.encode(recommended, forKey: .recommended)
        try c.encode(files, forKey: .files)
        try c.encode(download, forKey: .download)
        try c.encode(variants, forKey: .variants)
    }
}

/// One of MakerWorld's print profiles of a model (server 0.17.1).
struct ModelVariant: Codable, Sendable, Equatable, Identifiable {
    var id: Int
    var title: String
    var isDefault: Bool
    var weightG: Double?
    var printHours: Double?
    var materials: [String]
    var colors: [String]
    var needsAms: Bool

    enum CodingKeys: String, CodingKey {
        case id, title, materials, colors
        case isDefault = "default"
        case weightG = "weight_g"
        case printHours = "print_hours"
        case needsAms = "needs_ams"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.lenient(Int.self, .id) ?? 0
        title = c.lenient(String.self, .title) ?? ""
        isDefault = c.lenient(Bool.self, .isDefault) ?? false
        weightG = c.lenient(Double.self, .weightG)
        printHours = c.lenient(Double.self, .printHours)
        materials = c.lenient([String].self, .materials) ?? []
        colors = c.lenient([String].self, .colors) ?? []
        needsAms = c.lenient(Bool.self, .needsAms) ?? false
    }
}

struct SearchPage: Codable, Sendable, Equatable {
    var results: [ModelHit]
    var total: Int?
    var page: Int
    var hasMore: Bool

    enum CodingKeys: String, CodingKey {
        case results, total, page
        case hasMore = "has_more"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        results = c.lenient([ModelHit].self, .results) ?? []
        total = c.lenient(Int.self, .total)
        page = c.lenient(Int.self, .page) ?? 1
        hasMore = c.lenient(Bool.self, .hasMore) ?? false
    }
}

/// 2D G-code preview of a sliced job (`GET /api/jobs/{id}/preview?format=2`). Each layer holds paths as
/// `[typeIndex, tool, x0, y0, x1, y1, …]` (format 2) or `[typeIndex, x0, y0, …]` (format 1, servers before 0.6.0),
/// coordinates in 1/`unit` mm.
struct Preview: Codable, Sendable, Equatable {
    struct Layer: Codable, Sendable, Equatable {
        var z: Double
        var paths: [[Double]]

        init(z: Double, paths: [[Double]]) { self.z = z; self.paths = paths }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            z = c.lenient(Double.self, .z) ?? 0
            paths = c.lenient([[Double]].self, .paths) ?? []
        }

        enum CodingKeys: String, CodingKey { case z, paths }
    }

    var version: Int
    var unit: Double
    var types: [String]
    /// Model extent in mm `[minX, minY, maxX, maxY]` without start/end code (e.g. the purge line), when reported.
    var bounds: [Double]?
    /// Bed size in mm (x, y) when the server reports it.
    var bed: [Double]?
    var layers: [Layer]
    /// Colour per filament (tool) as `#RRGGBB`, format 2 only.
    var filamentColors: [String]

    enum CodingKeys: String, CodingKey {
        case version, unit, types, bounds, bed, layers
        case filamentColors = "filament_colors"
    }

    init(version: Int = 1, unit: Double = 10, types: [String] = [], bounds: [Double]? = nil, bed: [Double]? = nil,
         layers: [Layer], filamentColors: [String] = []) {
        self.version = version; self.unit = unit; self.types = types; self.bounds = bounds; self.bed = bed
        self.layers = layers; self.filamentColors = filamentColors
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = c.lenient(Int.self, .version) ?? 1
        let u = c.lenient(Double.self, .unit) ?? 10
        unit = u > 0 ? u : 10
        types = c.lenient([String].self, .types) ?? []
        bounds = c.lenient([Double].self, .bounds).flatMap { $0.count == 4 ? $0 : nil }
        bed = c.lenient([Double].self, .bed)
        layers = c.lenient([Layer].self, .layers) ?? []
        filamentColors = c.lenient([String].self, .filamentColors) ?? []
    }

    /// Paths carry the filament (tool) as second entry.
    var hasTools: Bool { version >= 2 }
}

// MARK: moving by hand (server 0.43.0 / 0.44.0)

/// What a printer can do by hand (`GET /api/printers/{id}/motion`): home, jog, extrude, load / unload, motors off, macros.
struct Motion: Codable, Sendable, Equatable {
    struct Jog: Codable, Sendable, Equatable {
        var axes: [String]
        var steps: [Double]
    }
    struct Material: Codable, Sendable, Equatable, Identifiable {
        var name: String
        var loadTemp: Int
        var id: String { name }
        enum CodingKeys: String, CodingKey { case name; case loadTemp = "load_temp" }
    }
    /// Bambu: a slot to load into (AMS tray; tool 254 = the external spool).
    struct Slot: Codable, Sendable, Equatable, Identifiable {
        var tool: Int
        var slotId: String?
        var name: String?
        var material: String?
        var id: Int { tool }
        enum CodingKeys: String, CodingKey { case tool, name, material; case slotId = "id" }
    }

    var supported: Bool
    var home: [String]
    var jog: Jog?
    var extrude: Bool
    var load: Bool
    var unload: Bool
    var motorsOff: Bool
    var macros: [String]
    /// 0.44.0: load / unload heat to the chosen material's temperature first.
    var filamentTemp: Bool
    var materials: [Material]
    var loadSlots: [Slot]?
    /// Centauri: load / unload run as a short job on the printer.
    var filamentAsJob: Bool

    enum CodingKeys: String, CodingKey {
        case supported, home, jog, extrude, load, unload, macros, materials
        case motorsOff = "motors_off"
        case filamentTemp = "filament_temp"
        case loadSlots = "load_slots"
        case filamentAsJob = "filament_as_job"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        supported = c.lenient(Bool.self, .supported) ?? false
        home = c.lenient([String].self, .home) ?? []
        jog = c.lenient(Jog.self, .jog)
        extrude = c.lenient(Bool.self, .extrude) ?? false
        load = c.lenient(Bool.self, .load) ?? false
        unload = c.lenient(Bool.self, .unload) ?? false
        motorsOff = c.lenient(Bool.self, .motorsOff) ?? false
        macros = c.lenient([String].self, .macros) ?? []
        filamentTemp = c.lenient(Bool.self, .filamentTemp) ?? false
        materials = c.lenient([Material].self, .materials) ?? []
        loadSlots = c.lenient([Slot].self, .loadSlots)
        filamentAsJob = c.lenient(Bool.self, .filamentAsJob) ?? false
    }

    var isEmpty: Bool { home.isEmpty && jog == nil && !extrude && !load && !unload && !motorsOff && macros.isEmpty }
}

/// One `POST /api/printers/{id}/motion`.
struct MotionAction: Encodable, Sendable, Equatable {
    var action: String
    var axis: String?
    var distance: Double?
    var macro: String?
    var material: String?
    var slot: Int?
    /// The server wants it for load / unload / macros (409 otherwise).
    var confirm = false

    static func home(_ axis: String) -> MotionAction { MotionAction(action: "home", axis: axis) }
    static func jog(_ axis: String, _ distance: Double) -> MotionAction {
        MotionAction(action: "jog", axis: axis, distance: distance)
    }
    static func extrude(_ mm: Double) -> MotionAction { MotionAction(action: "extrude", distance: mm) }
    static let motorsOff = MotionAction(action: "motors_off")

    enum CodingKeys: String, CodingKey { case action, axis, distance, macro, material, slot, confirm }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(action, forKey: .action)
        try c.encodeIfPresent(axis, forKey: .axis)
        try c.encodeIfPresent(distance, forKey: .distance)
        try c.encodeIfPresent(macro, forKey: .macro)
        try c.encodeIfPresent(material, forKey: .material)
        try c.encodeIfPresent(slot, forKey: .slot)
        if confirm { try c.encode(true, forKey: .confirm) }
    }
}

// MARK: own presets from an Orca Cloud account (server 0.42.0)

struct OrcaAccount: Codable, Sendable, Equatable {
    struct Pending: Codable, Sendable, Equatable {
        var userCode: String
        var verificationUri: String?
        var verificationUriComplete: String?
        var expiresIn: Double?
        /// nil while waiting, else "denied", "expired" or a text.
        var error: String?
        enum CodingKeys: String, CodingKey {
            case userCode = "user_code", verificationUri = "verification_uri"
            case verificationUriComplete = "verification_uri_complete", expiresIn = "expires_in", error
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            userCode = c.lenient(String.self, .userCode) ?? ""
            verificationUri = c.lenient(String.self, .verificationUri)
            verificationUriComplete = c.lenient(String.self, .verificationUriComplete)
            expiresIn = c.lenient(Double.self, .expiresIn)
            error = c.lenient(String.self, .error)
        }
    }
    struct Skipped: Codable, Sendable, Equatable {
        var name: String
        var error: String
    }

    var clientId: String?
    /// "server" (ORCA_CLOUD_CLIENT_ID, masked) or "user".
    var clientIdFrom: String?
    var connected: Bool
    var lastSync: Double?
    var count: Int
    var skipped: [Skipped]
    var lastError: String?
    var pending: Pending?
    /// Server 0.45.0: automatic sync every N hours (0 = only by hand) and before a print is prepared. nil = older server.
    var intervalH: Int?
    var onPrepare: Bool?
    var intervals: [Int]?

    enum CodingKeys: String, CodingKey {
        case connected, count, skipped, pending, intervals
        case clientId = "client_id", clientIdFrom = "client_id_from", lastSync = "last_sync", lastError = "last_error"
        case intervalH = "interval_h", onPrepare = "on_prepare"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clientId = c.lenient(String.self, .clientId)
        clientIdFrom = c.lenient(String.self, .clientIdFrom)
        connected = c.lenient(Bool.self, .connected) ?? false
        lastSync = c.lenient(Double.self, .lastSync)
        count = c.lenient(Int.self, .count) ?? 0
        skipped = c.lenient([Skipped].self, .skipped) ?? []
        lastError = c.lenient(String.self, .lastError)
        pending = c.lenient(Pending.self, .pending)
        intervalH = c.lenient(Int.self, .intervalH)
        onPrepare = c.lenient(Bool.self, .onPrepare)
        intervals = c.lenient([Int].self, .intervals)
    }
}

// MARK: filament per slot (server 0.37.0)

/// What the filament menu can do for a printer (`GET /api/printers/{id}/filament`): its slots (Bambu: AMS trays, plus
/// the external spool as tool 254) and the materials a slot can be set to.
struct FilamentInfo: Codable, Sendable, Equatable {
    struct Material: Codable, Sendable, Equatable, Identifiable {
        var name: String
        var type: String
        var tempMin: Int
        var tempMax: Int
        var loadTemp: Int
        var id: String { name }
        enum CodingKeys: String, CodingKey {
            case name, type
            case tempMin = "temp_min", tempMax = "temp_max", loadTemp = "load_temp"
        }
        init(name: String, type: String, tempMin: Int = 190, tempMax: Int = 230, loadTemp: Int = 220) {
            self.name = name; self.type = type; self.tempMin = tempMin; self.tempMax = tempMax; self.loadTemp = loadTemp
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = c.lenient(String.self, .name) ?? ""
            type = c.lenient(String.self, .type) ?? ""
            tempMin = c.lenient(Int.self, .tempMin) ?? 0
            tempMax = c.lenient(Int.self, .tempMax) ?? 0
            loadTemp = c.lenient(Int.self, .loadTemp) ?? 220
        }
    }

    /// Bambu's external spool holder.
    static let externalTool = 254

    var supported: Bool
    var load: Bool
    var unload: Bool
    var set: Bool
    var external: Bool
    var busy: Bool
    var slots: [Lane]
    var materials: [Material]

    enum CodingKeys: String, CodingKey { case supported, load, unload, set, external, busy, slots, materials }

    init(supported: Bool, load: Bool = false, unload: Bool = false, set: Bool = false, busy: Bool = false,
         slots: [Lane] = [], materials: [Material] = []) {
        self.supported = supported; self.load = load; self.unload = unload; self.set = set; external = false
        self.busy = busy; self.slots = slots; self.materials = materials
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        supported = c.lenient(Bool.self, .supported) ?? false
        load = c.lenient(Bool.self, .load) ?? false
        unload = c.lenient(Bool.self, .unload) ?? false
        set = c.lenient(Bool.self, .set) ?? false
        external = c.lenient(Bool.self, .external) ?? false
        busy = c.lenient(Bool.self, .busy) ?? false
        slots = c.lenient([Lane].self, .slots) ?? []
        materials = c.lenient([Material].self, .materials) ?? []
    }

    /// The material entry of a slot (by type "PLA" or name "PLA Basic").
    func material(of lane: Lane?) -> Material? {
        guard let m = lane?.material else { return nil }
        return materials.first { $0.type == m || $0.name == m }
    }

    /// Nozzle temperature for loading / unloading a slot: its material's, else the first material's, else 220 °C.
    func loadTemp(_ lane: Lane?) -> Int { material(of: lane)?.loadTemp ?? materials.first?.loadTemp ?? 220 }

    /// The material a spool's material ("PLA", "petg", "PLA Basic") corresponds to.
    func material(forSpool material: String?) -> Material? {
        let m = (material ?? "").uppercased()
        guard !m.isEmpty else { return nil }
        return materials.first { $0.name.uppercased() == m || $0.type == m }
    }
}

/// One `POST /api/printers/{id}/filament`: load (slot) / unload heat the nozzle and need `confirm`; set = material +
/// `#RRGGBB` of a slot.
struct FilamentAction: Encodable, Sendable, Equatable {
    var action: String
    var slot: Int?
    var material: String?
    var color: String?
    var temp: Int?
    var confirm = false

    static func load(_ slot: Int?) -> FilamentAction { FilamentAction(action: "load", slot: slot, confirm: true) }
    static let unload = FilamentAction(action: "unload", confirm: true)
    static func set(_ slot: Int?, material: String, color: String) -> FilamentAction {
        FilamentAction(action: "set", slot: slot, material: material, color: color)
    }

    enum CodingKeys: String, CodingKey { case action, slot, material, color, temp, confirm }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(action, forKey: .action)
        try c.encodeIfPresent(slot, forKey: .slot)
        try c.encodeIfPresent(material, forKey: .material)
        try c.encodeIfPresent(color, forKey: .color)
        try c.encodeIfPresent(temp, forKey: .temp)
        if confirm { try c.encode(true, forKey: .confirm) }
    }
}

// MARK: spools by NFC chip and per slot, NFC readers (server 0.38.0), spool source (0.39.0)

/// Which spool sits in which slot of a printer (tool → spool) and what NFC readers at the printer saw last.
struct SlotSpools: Codable, Sendable, Equatable {
    struct Slot: Codable, Sendable, Equatable {
        var spool: Int
        /// "app" or "reader"
        var source: String?
        var updated: Double?
    }
    struct Scan: Codable, Sendable, Equatable {
        var uid: String
        /// nil: a chip nobody linked yet
        var spool: Int?
        var at: Double?
        init(uid: String, spool: Int? = nil, at: Double? = nil) { self.uid = uid; self.spool = spool; self.at = at }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            uid = c.lenient(String.self, .uid) ?? ""
            spool = c.lenient(Int.self, .spool)
            at = c.lenient(Double.self, .at)
        }
    }

    var slots: [String: Slot]
    var scans: [String: Scan]

    init(slots: [String: Slot] = [:], scans: [String: Scan] = [:]) { self.slots = slots; self.scans = scans }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        slots = c.lenient([String: Slot].self, .slots) ?? [:]
        scans = c.lenient([String: Scan].self, .scans) ?? [:]
    }

    /// tool → spool id
    var spools: [Int: Int] {
        Dictionary(uniqueKeysWithValues: slots.compactMap { k, v in Int(k).map { ($0, v.spool) } })
    }
}

/// Answer of `PUT /slot-spools/{tool}`: `printerSet` = the server (or the bridge) already told the printer the spool's
/// material and colour.
struct SlotSpoolResult: Codable, Sendable, Equatable {
    var slots: [String: SlotSpools.Slot]
    var printerSet: Bool
    enum CodingKeys: String, CodingKey { case slots; case printerSet = "printer_set" }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        slots = c.lenient([String: SlotSpools.Slot].self, .slots) ?? [:]
        printerSet = c.lenient(Bool.self, .printerSet) ?? false
    }
}

struct SpoolTag: Codable, Sendable, Equatable {
    var uid: String
    var spool: Int?
}

/// NFC reader at the printer: `key` only right after creating it.
struct ReaderKey: Codable, Sendable, Equatable {
    var enabled: Bool
    var url: String
    var key: String?
    init(enabled: Bool, url: String, key: String? = nil) { self.enabled = enabled; self.url = url; self.key = key }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = c.lenient(Bool.self, .enabled) ?? false
        url = c.lenient(String.self, .url) ?? ""
        key = c.lenient(String.self, .key)
    }
}

/// Where the server takes spool numbers from (0.39.0): "cloud" or "spoolman".
struct SpoolSource: Codable, Sendable, Equatable {
    var source: String
    var spoolmanUrl: String?
    var bridgesSet: Int?
    enum CodingKeys: String, CodingKey {
        case source
        case spoolmanUrl = "spoolman_url", bridgesSet = "bridges_set"
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        source = c.lenient(String.self, .source) ?? ""
        spoolmanUrl = c.lenient(String.self, .spoolmanUrl)
        bridgesSet = c.lenient(Int.self, .bridgesSet)
    }
}
