import Foundation

enum WorkStatus: String, Codable, CaseIterable, Identifiable {
    case enquiry = "Enquiry"
    case quoted = "Quoted"
    case confirmed = "Confirmed"
    case shootDone = "Shoot Done"
    case editing = "Editing"
    case album = "Album"
    case delivered = "Delivered"
    var id: String { rawValue }
}

enum Options {
    static let leadSources = ["Individual", "Online", "Walk-In"]
    static let eventPresets = ["Wedding", "Reception", "Engagement", "Birthday",
        "Baby Shower", "Maternity", "Portrait", "Corporate", "Other"]
    static let teamRoles = ["Photographer", "Videographer",
        "Candid Photographer", "Cinematographer"]
    static let exposingCategories = ["Photo", "Video", "Candid Photo", "Candid Video", "Help"]
    static let defaultChecklist = [
        "Collect team files", "Backup photos",
        "Share photos for album selection", "Client selection received",
        "Editing", "Album design", "Album print", "Delivery",
        "Balance collected"]

    static func normalizeCategory(_ raw: String) -> String {
        let s = raw.trimmingCharacters(in: .whitespaces).lowercased()
        if s.isEmpty { return "Photo" }
        if s.contains("candid") && s.contains("video") { return "Candid Video" }
        if s.contains("candid") && s.contains("photo") { return "Candid Photo" }
        if s == "c.video" || s == "cvideo" { return "Candid Video" }
        if s == "c.photo" || s == "cphoto" { return "Candid Photo" }
        if s.contains("video") { return "Video" }
        if s.contains("help") { return "Help" }
        if s.contains("photo") { return "Photo" }
        return raw.trimmingCharacters(in: .whitespaces)
    }

    /// Map old free-text lead source onto the 3 categories; nil if unknown.
    static func normalizeLeadSource(_ raw: String) -> String? {
        let r = raw.trimmingCharacters(in: .whitespaces).lowercased()
        if r.isEmpty { return "Individual" }
        if r.contains("walk") { return "Walk-In" }
        let onlineKeys = ["online", "instagram", "insta", "facebook", "whatsapp",
                          "google", "website", "social"]
        if onlineKeys.contains(where: { r.contains($0) }) { return "Online" }
        let individualKeys = ["individual", "referral", "friend", "person"]
        if individualKeys.contains(where: { r.contains($0) }) { return "Individual" }
        return nil
    }
}

/// Decode a Date stored as ISO-8601 string (iOS sync pack), epoch millis
/// (Android / Google backup), epoch seconds, or reference-date seconds
/// (local file). Returns nil when the key is missing/null/unreadable.
func decodeFlexibleDate<K: CodingKey>(
    _ c: KeyedDecodingContainer<K>, forKey key: K) -> Date? {
    if let d = try? c.decodeIfPresent(Date.self, forKey: key) { return d }
    if let n = try? c.decodeIfPresent(Double.self, forKey: key) {
        if n > 100_000_000_000 { return Date(timeIntervalSince1970: n / 1000) }
        if n > 1_200_000_000 { return Date(timeIntervalSince1970: n) }
        return Date(timeIntervalSinceReferenceDate: n)
    }
    if let str = try? c.decodeIfPresent(String.self, forKey: key) {
        let iso = ISO8601DateFormatter()
        if let d = iso.date(from: str) { return d }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return iso.date(from: str)
    }
    return nil
}

struct TeamMember: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var role: String = "Photographer"
    var name: String = ""
    enum CodingKeys: String, CodingKey { case id, role, name }
    init(id: UUID = UUID(), role: String = "Photographer", name: String = "") {
        self.id = id; self.role = role; self.name = name
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        role = try c.decodeIfPresent(String.self, forKey: .role) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
    }
}

struct ChecklistItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String = ""
    var done: Bool = false
    var custom: Bool = false
    enum CodingKeys: String, CodingKey { case id, title, done, custom }
    init(id: UUID = UUID(), title: String = "", done: Bool = false,
         custom: Bool = false) {
        self.id = id; self.title = title; self.done = done; self.custom = custom
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        custom = try c.decodeIfPresent(Bool.self, forKey: .custom) ?? false
    }
}

struct Payment: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var date: Date = Date()
    var amount: Double = 0
    var note: String = ""
    enum CodingKeys: String, CodingKey { case id, date, amount, note }
    init(id: UUID = UUID(), date: Date = Date(), amount: Double = 0,
         note: String = "") {
        self.id = id; self.date = date; self.amount = amount; self.note = note
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        date = decodeFlexibleDate(c, forKey: .date) ?? Date()
        amount = try c.decodeIfPresent(Double.self, forKey: .amount) ?? 0
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
    }
}

/// Per-client private expense (v2.3, mirror of Android Expense).
/// Photographer-only: never in share message / PDF / Google payload.
struct Expense: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var date: Date = Date()
    var title: String = ""
    var amount: Double = 0
    enum CodingKeys: String, CodingKey { case id, date, title, amount }
    init(id: UUID = UUID(), date: Date = Date(), title: String = "",
         amount: Double = 0) {
        self.id = id; self.date = date; self.title = title
        self.amount = amount
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        date = decodeFlexibleDate(c, forKey: .date) ?? Date()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        amount = try c.decodeIfPresent(Double.self, forKey: .amount) ?? 0
    }
}

struct PackageItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID(); var name: String = ""; var price: Double = 0
    var selected: Bool = false; var session: String = "Single"
    enum CodingKeys: String, CodingKey { case id, name, price, selected, session }
    init() {}
    init(name: String, price: Double, session: String) {
        self.name = name; self.price = price; self.session = session }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        price = try c.decodeIfPresent(Double.self, forKey: .price) ?? 0
        selected = try c.decodeIfPresent(Bool.self, forKey: .selected) ?? false
        session = try c.decodeIfPresent(String.self, forKey: .session) ?? "Single" }
}

struct Booking: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var clientName: String = ""
    var phone: String = ""
    var leadSource: String = "Individual"
    var bookingDate: Date = Date()
    var eventType: String = "Wedding"
    var eventDate: Date = Date()
    var venue: String = ""
    var packageName: String = ""
    var totalAmount: Double = 0
    var payments: [Payment] = []
    var functionDateAmount: Double = 0
    var albumDeliveryDate: Date? = nil
    var albumAmount: Double = 0
    var status: WorkStatus = .enquiry
    var driveLink: String = ""
    var team: [TeamMember] = []
    var shareTeamWithClient: Bool = false
    var checklist: [ChecklistItem] = []
    var followUpDate: Date? = nil
    var followUpNote: String = ""
    var notes: String = ""
    var photos: [String] = []
    var expenses: [Expense] = []
    var packageSession: String = "Single"
    var packageItems: [PackageItem] = []
    var discount: Double = 0
    var invoiceNo: String = ""
    var importHash: String = ""
    var updatedAt: Date = Date()

    var effectiveChecklist: [ChecklistItem] {
        checklist.isEmpty
            ? Options.defaultChecklist.map { ChecklistItem(title: $0) }
            : checklist
    }
    var checklistDone: Int { effectiveChecklist.filter { $0.done }.count }
    var paidTotal: Double { payments.reduce(0) { $0 + $1.amount } }
    var expenseTotal: Double { expenses.reduce(0) { $0 + $1.amount } }
    var netProfit: Double { totalAmount - expenseTotal }
    var balance: Double { max(totalAmount - paidTotal, 0) }
    var suggestedAlbumAmount: Double { max(balance - functionDateAmount, 0) }
    var teamList: [String] {
        team.map { $0.name.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    /// Team grouped by role, fixed role order; legacy no-role names last.
    var teamByRole: [(role: String, names: [String])] {
        let named = team.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        var groups: [(String, [String])] = []
        for role in Options.teamRoles {
            let names = named.filter { $0.role == role }.map { $0.name }
            if !names.isEmpty { groups.append((role, names)) }
        }
        let other = named.filter { !Options.teamRoles.contains($0.role) }
        for role in Set(other.map { $0.role }).sorted() {
            groups.append((role.isEmpty ? "Team" : role,
                           other.filter { $0.role == role }.map { $0.name }))
        }
        return groups
    }

    // Custom Codable: old data had free-text leadSource + teamMembers string.
    enum CodingKeys: String, CodingKey {
        case id, clientName, phone, leadSource, bookingDate, eventType, eventDate,
             venue, packageName, totalAmount, payments, functionDateAmount,
             functionDayAmount, albumDeliveryDate, balanceDate, albumAmount,
             balanceAmount, status, driveLink, team, teamMembers,
             shareTeamWithClient, checklist, followUpDate, followUpNote, notes,
             photos, expenses, packageSession, sessionType, packageItems,
             discount, invoiceNo, importHash, updatedAt
    }

    init() {}

    init(shareTeamWithClient: Bool) {
        self.shareTeamWithClient = shareTeamWithClient
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        clientName = try c.decodeIfPresent(String.self, forKey: .clientName) ?? ""
        phone = try c.decodeIfPresent(String.self, forKey: .phone) ?? ""
        let rawLead = try c.decodeIfPresent(String.self, forKey: .leadSource) ?? ""
        leadSource = Options.normalizeLeadSource(rawLead) ?? "Individual"
        bookingDate = decodeFlexibleDate(c, forKey: .bookingDate) ?? Date()
        let rawEvent = try c.decodeIfPresent(String.self, forKey: .eventType) ?? ""
        eventType = rawEvent.isEmpty ? "Wedding" : rawEvent
        eventDate = decodeFlexibleDate(c, forKey: .eventDate) ?? Date()
        venue = try c.decodeIfPresent(String.self, forKey: .venue) ?? ""
        packageName = try c.decodeIfPresent(String.self, forKey: .packageName) ?? ""
        totalAmount = try c.decodeIfPresent(Double.self, forKey: .totalAmount) ?? 0
        payments = try c.decodeIfPresent([Payment].self, forKey: .payments) ?? []
        functionDateAmount = try c.decodeIfPresent(Double.self, forKey: .functionDateAmount)
            ?? c.decodeIfPresent(Double.self, forKey: .functionDayAmount) ?? 0
        albumDeliveryDate = decodeFlexibleDate(c, forKey: .albumDeliveryDate)
            ?? decodeFlexibleDate(c, forKey: .balanceDate)
        albumAmount = try c.decodeIfPresent(Double.self, forKey: .albumAmount)
            ?? c.decodeIfPresent(Double.self, forKey: .balanceAmount) ?? 0
        status = try c.decodeIfPresent(WorkStatus.self, forKey: .status) ?? .enquiry
        driveLink = try c.decodeIfPresent(String.self, forKey: .driveLink) ?? ""
        if let decodedTeam = try c.decodeIfPresent([TeamMember].self, forKey: .team) {
            team = decodedTeam
        } else {
            let legacy = try c.decodeIfPresent(String.self, forKey: .teamMembers) ?? ""
            team = legacy.split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .map { TeamMember(role: "", name: $0) }
        }
        shareTeamWithClient = try c.decodeIfPresent(Bool.self, forKey: .shareTeamWithClient) ?? false
        checklist = try c.decodeIfPresent([ChecklistItem].self, forKey: .checklist) ?? []
        followUpDate = decodeFlexibleDate(c, forKey: .followUpDate)
        followUpNote = try c.decodeIfPresent(String.self, forKey: .followUpNote) ?? ""
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        if Options.normalizeLeadSource(rawLead) == nil && !rawLead.isEmpty {
            notes = "Lead source: \(rawLead)" + (notes.isEmpty ? "" : "\n\(notes)")
        }
        photos = (try c.decodeIfPresent([String].self, forKey: .photos) ?? [])
            .filter { !$0.isEmpty }
        expenses = try c.decodeIfPresent([Expense].self, forKey: .expenses) ?? []
        packageSession = try c.decodeIfPresent(String.self, forKey: .packageSession)
            ?? c.decodeIfPresent(String.self, forKey: .sessionType) ?? "Single"
        packageItems = try c.decodeIfPresent([PackageItem].self, forKey: .packageItems) ?? []
        discount = try c.decodeIfPresent(Double.self, forKey: .discount) ?? 0
        invoiceNo = try c.decodeIfPresent(String.self, forKey: .invoiceNo) ?? ""
        importHash = try c.decodeIfPresent(String.self, forKey: .importHash) ?? ""
        updatedAt = decodeFlexibleDate(c, forKey: .updatedAt) ?? Date()
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(clientName, forKey: .clientName)
        try c.encode(phone, forKey: .phone)
        try c.encode(leadSource, forKey: .leadSource)
        try c.encode(bookingDate, forKey: .bookingDate)
        try c.encode(eventType, forKey: .eventType)
        try c.encode(eventDate, forKey: .eventDate)
        try c.encode(venue, forKey: .venue)
        try c.encode(packageName, forKey: .packageName)
        try c.encode(totalAmount, forKey: .totalAmount)
        try c.encode(payments, forKey: .payments)
        try c.encode(functionDateAmount, forKey: .functionDateAmount)
        try c.encode(functionDateAmount, forKey: .functionDayAmount)
        try c.encodeIfPresent(albumDeliveryDate, forKey: .albumDeliveryDate)
        try c.encodeIfPresent(albumDeliveryDate, forKey: .balanceDate)
        try c.encode(albumAmount, forKey: .albumAmount)
        try c.encode(albumAmount, forKey: .balanceAmount)
        try c.encode(status, forKey: .status)
        try c.encode(driveLink, forKey: .driveLink)
        try c.encode(team, forKey: .team)
        try c.encode(teamList.joined(separator: ", "), forKey: .teamMembers)
        try c.encode(shareTeamWithClient, forKey: .shareTeamWithClient)
        try c.encode(checklist, forKey: .checklist)
        try c.encodeIfPresent(followUpDate, forKey: .followUpDate)
        try c.encode(followUpNote, forKey: .followUpNote)
        try c.encode(notes, forKey: .notes)
        try c.encode(photos, forKey: .photos)
        try c.encode(expenses, forKey: .expenses)
        try c.encode(packageSession, forKey: .packageSession)
        try c.encode(packageSession, forKey: .sessionType)
        try c.encode(packageItems, forKey: .packageItems)
        try c.encode(discount, forKey: .discount)
        try c.encode(invoiceNo, forKey: .invoiceNo)
        try c.encode(importHash, forKey: .importHash)
        try c.encode(updatedAt, forKey: .updatedAt)
    }
}

struct ExposingEntry: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var date: Date = Date()
    var endDate: Date? = nil
    var name: String = ""
    var location: String = ""
    var category: String = "Photo"
    var amount: Double = 0
    var balanceAmount: Double = 0
    var paid: Bool = false
    var notes: String = ""
    var importHash: String = ""
    var updatedAt: Date = Date()

    var pending: Double {
        paid ? 0 : (balanceAmount > 0 ? balanceAmount : amount)
    }

    enum CodingKeys: String, CodingKey {
        case id, date, endDate, name, location, category, amount, balanceAmount,
             paid, notes, importHash, updatedAt
    }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        date = decodeFlexibleDate(c, forKey: .date) ?? Date()
        endDate = decodeFlexibleDate(c, forKey: .endDate)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        location = try c.decodeIfPresent(String.self, forKey: .location) ?? ""
        let rawCategory = try c.decodeIfPresent(String.self, forKey: .category) ?? ""
        category = Options.normalizeCategory(rawCategory)
        amount = try c.decodeIfPresent(Double.self, forKey: .amount) ?? 0
        balanceAmount = try c.decodeIfPresent(Double.self, forKey: .balanceAmount) ?? 0
        paid = try c.decodeIfPresent(Bool.self, forKey: .paid) ?? false
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        importHash = try c.decodeIfPresent(String.self, forKey: .importHash) ?? ""
        updatedAt = decodeFlexibleDate(c, forKey: .updatedAt) ?? Date()
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(date, forKey: .date)
        try c.encodeIfPresent(endDate, forKey: .endDate)
        try c.encode(name, forKey: .name)
        try c.encode(location, forKey: .location)
        try c.encode(category, forKey: .category)
        try c.encode(amount, forKey: .amount)
        try c.encode(balanceAmount, forKey: .balanceAmount)
        try c.encode(paid, forKey: .paid)
        try c.encode(notes, forKey: .notes)
        try c.encode(importHash, forKey: .importHash)
        try c.encode(updatedAt, forKey: .updatedAt)
    }
}

struct AlbumEntry: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var date: Date = Date()
    var person: String = ""
    var functionName: String = ""
    var groupSheets: Int = 0
    var soloSheets: Int = 0
    var ratePerSheet: Double = 80
    var groupRate: Double = 80
    var soloRate: Double = 80
    var total: Double = 0
    var totalOverridden: Bool = false
    var paid: Bool = false
    var notes: String = ""
    var importHash: String = ""
    var updatedAt: Date = Date()

    var calculatedTotal: Double { Double(groupSheets) * groupRate + Double(soloSheets) * soloRate }
    var effectiveTotal: Double {
        (totalOverridden || total > 0) ? total : calculatedTotal
    }
    var pending: Double { paid ? 0 : effectiveTotal }

    enum CodingKeys: String, CodingKey {
        case id, date, person, functionName, groupSheets, soloSheets,
             ratePerSheet, groupRate, soloRate, total, totalOverridden, paid, notes, importHash, updatedAt
    }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        date = decodeFlexibleDate(c, forKey: .date) ?? Date()
        person = try c.decodeIfPresent(String.self, forKey: .person) ?? ""
        functionName = try c.decodeIfPresent(String.self, forKey: .functionName) ?? ""
        groupSheets = try c.decodeIfPresent(Int.self, forKey: .groupSheets) ?? 0
        soloSheets = try c.decodeIfPresent(Int.self, forKey: .soloSheets) ?? 0
        ratePerSheet = try c.decodeIfPresent(Double.self, forKey: .ratePerSheet) ?? 80
        groupRate = try c.decodeIfPresent(Double.self, forKey: .groupRate) ?? ratePerSheet
        soloRate = try c.decodeIfPresent(Double.self, forKey: .soloRate) ?? ratePerSheet
        total = try c.decodeIfPresent(Double.self, forKey: .total) ?? 0
        totalOverridden = try c.decodeIfPresent(Bool.self, forKey: .totalOverridden) ?? false
        paid = try c.decodeIfPresent(Bool.self, forKey: .paid) ?? false
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        importHash = try c.decodeIfPresent(String.self, forKey: .importHash) ?? ""
        updatedAt = decodeFlexibleDate(c, forKey: .updatedAt) ?? Date()
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(date, forKey: .date)
        try c.encode(person, forKey: .person)
        try c.encode(functionName, forKey: .functionName)
        try c.encode(groupSheets, forKey: .groupSheets)
        try c.encode(soloSheets, forKey: .soloSheets)
        try c.encode(ratePerSheet, forKey: .ratePerSheet)
        try c.encode(groupRate, forKey: .groupRate)
        try c.encode(soloRate, forKey: .soloRate)
        try c.encode(effectiveTotal, forKey: .total)
        try c.encode(totalOverridden, forKey: .totalOverridden)
        try c.encode(paid, forKey: .paid)
        try c.encode(notes, forKey: .notes)
        try c.encode(importHash, forKey: .importHash)
        try c.encode(updatedAt, forKey: .updatedAt)
    }
}

struct SyncPack: Codable {
    var app: String = "GREYFRAME.in CRM"
    var version: Int = 4
    var exportedAt: Date = Date()
    var customEventTypes: [String] = []
    var bookings: [Booking] = []
    var exposing: [ExposingEntry] = []
    var albumEditing: [AlbumEntry] = []
    var albumPersons: [String] = []

    enum CodingKeys: String, CodingKey {
        case app, version, exportedAt, customEventTypes, bookings,
             exposing, albumEditing, albumPersons
    }
    init(exportedAt: Date = Date(), customEventTypes: [String] = [],
         bookings: [Booking] = [], exposing: [ExposingEntry] = [],
         albumEditing: [AlbumEntry] = [], albumPersons: [String] = []) {
        self.exportedAt = exportedAt
        self.customEventTypes = customEventTypes
        self.bookings = bookings
        self.exposing = exposing
        self.albumEditing = albumEditing
        self.albumPersons = albumPersons
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        app = try c.decodeIfPresent(String.self, forKey: .app) ?? "GREYFRAME.in CRM"
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 4
        exportedAt = decodeFlexibleDate(c, forKey: .exportedAt) ?? Date()
        customEventTypes = try c.decodeIfPresent([String].self, forKey: .customEventTypes) ?? []
        bookings = try c.decodeIfPresent([Booking].self, forKey: .bookings) ?? []
        exposing = try c.decodeIfPresent([ExposingEntry].self, forKey: .exposing) ?? []
        albumEditing = try c.decodeIfPresent([AlbumEntry].self, forKey: .albumEditing) ?? []
        albumPersons = try c.decodeIfPresent([String].self, forKey: .albumPersons) ?? []
    }
}

enum Fmt {
    static func money(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "INR"
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: v)) ?? "Rs.\(Int(v))"
    }
    static func date(_ d: Date) -> String {
        d.formatted(date: .abbreviated, time: .omitted)
    }
}
