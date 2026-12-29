import Foundation
import SwiftUI
import CryptoKit

@MainActor
final class Store: ObservableObject {
    @Published var bookings: [Booking] = []
    @Published var exposing: [ExposingEntry] = []
    @Published var albumEditing: [AlbumEntry] = []
    @Published var albumPersons: [String] = []
    @Published var seenExposingPending: Int =
        UserDefaults.standard.object(forKey: "seenExposingPending") as? Int ?? -1
    @Published var seenAlbumPending: Int =
        UserDefaults.standard.object(forKey: "seenAlbumPending") as? Int ?? -1
    @Published var customEventTypes: [String] = []
    @Published var pendingChanges: Int = 0
    @Published var lastExportAt: Date? = nil
    @Published var ownerName: String =
        UserDefaults.standard.string(forKey: "ownerName") ?? ""
    @Published var businessName: String =
        UserDefaults.standard.string(forKey: "businessName") ?? "GREYFRAME.in"
    @Published var defaultShareTeam: Bool =
        UserDefaults.standard.bool(forKey: "defaultShareTeam")
    // v2.3 settings (mirror of Android Store prefs, same keys)
    @Published var instagramLink: String =
        UserDefaults.standard.string(forKey: "instagramLink") ?? ""
    @Published var studioLink: String =
        UserDefaults.standard.string(forKey: "studioLink") ?? ""
    /// "Auto" / "White" / "Dark"
    @Published var themeMode: String =
        UserDefaults.standard.string(forKey: "themeMode") ?? "Auto"
    @Published var pinHash: String =
        UserDefaults.standard.string(forKey: "pinHash") ?? ""
    @Published var biometricEnabled: Bool =
        UserDefaults.standard.bool(forKey: "biometricEnabled")
    var appLockEnabled: Bool { !pinHash.isEmpty }
    // Auto-sync timer state (stored props cannot live in an extension).
    fileprivate static var syncTimer: Timer?
    fileprivate static var pushWork: DispatchWorkItem?

    func saveSettings() {
        instagramLink = instagramLink.trimmingCharacters(in: .whitespaces)
        studioLink = studioLink.trimmingCharacters(in: .whitespaces)
        UserDefaults.standard.set(ownerName, forKey: "ownerName")
        UserDefaults.standard.set(businessName, forKey: "businessName")
        UserDefaults.standard.set(defaultShareTeam, forKey: "defaultShareTeam")
        UserDefaults.standard.set(instagramLink, forKey: "instagramLink")
        UserDefaults.standard.set(studioLink, forKey: "studioLink")
    }

    func saveThemeMode(_ mode: String) {
        themeMode = mode
        UserDefaults.standard.set(mode, forKey: "themeMode")
    }

    /// Set/change PIN; empty string turns App Lock off (and biometric).
    func setPin(_ pin: String) {
        pinHash = pin.isEmpty ? "" : Self.hashPin(pin)
        if pinHash.isEmpty { biometricEnabled = false }
        UserDefaults.standard.set(pinHash, forKey: "pinHash")
        UserDefaults.standard.set(biometricEnabled,
                                  forKey: "biometricEnabled")
    }

    func checkPin(_ pin: String) -> Bool {
        !pinHash.isEmpty && Self.hashPin(pin) == pinHash
    }

    func saveBiometric(_ enabled: Bool) {
        biometricEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "biometricEnabled")
    }

    /// Same salt+SHA-256 as Android Store.hashPin.
    private static func hashPin(_ pin: String) -> String {
        SHA256.hash(data: Data("greyframe-pin:\(pin)".utf8))
            .map { String(format: "%02x", $0) }.joined()
    }

    func removeCustomEventType(_ name: String) {
        customEventTypes.removeAll { $0.lowercased() == name.lowercased() }
        persist()
    }
    func renameCustomEventType(old: String, new: String) {
        let clean = new.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty,
              let i = customEventTypes.firstIndex(where: {
                  $0.lowercased() == old.lowercased() }) else { return }
        customEventTypes[i] = clean
        persist()
    }

    private struct SavedState: Codable {
        var bookings: [Booking] = []
        var exposing: [ExposingEntry] = []
        var albumEditing: [AlbumEntry] = []
        var albumPersons: [String] = []
        var customEventTypes: [String] = []
        var pendingChanges: Int = 0
        var lastExportAt: Date? = nil

        init(bookings: [Booking], exposing: [ExposingEntry],
             albumEditing: [AlbumEntry], albumPersons: [String],
             customEventTypes: [String],
             pendingChanges: Int, lastExportAt: Date?) {
            self.bookings = bookings
            self.exposing = exposing
            self.albumEditing = albumEditing
            self.albumPersons = albumPersons
            self.customEventTypes = customEventTypes
            self.pendingChanges = pendingChanges
            self.lastExportAt = lastExportAt
        }

        enum CodingKeys: String, CodingKey {
            case bookings, exposing, albumEditing, albumPersons,
                 customEventTypes, pendingChanges, lastExportAt
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            bookings = try c.decodeIfPresent([Booking].self, forKey: .bookings) ?? []
            exposing = try c.decodeIfPresent([ExposingEntry].self, forKey: .exposing) ?? []
            albumEditing = try c.decodeIfPresent([AlbumEntry].self, forKey: .albumEditing) ?? []
            albumPersons = try c.decodeIfPresent([String].self, forKey: .albumPersons) ?? []
            customEventTypes = try c.decodeIfPresent([String].self, forKey: .customEventTypes) ?? []
            pendingChanges = try c.decodeIfPresent(Int.self, forKey: .pendingChanges) ?? 0
            lastExportAt = decodeFlexibleDate(c, forKey: .lastExportAt)
        }
    }

    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("greyframe-crm.json")
    }

    init() { load(); cleanupImplausibleAmounts(); healAlbumYears() }

    func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let state = try? JSONDecoder().decode(SavedState.self, from: data) else { return }
        bookings = state.bookings
        exposing = state.exposing
        albumEditing = state.albumEditing
        albumPersons = state.albumPersons
        customEventTypes = state.customEventTypes
        pendingChanges = state.pendingChanges
        lastExportAt = state.lastExportAt
    }

    /// Android v3.1.6 one-time heal: imported Album 2026+ wrong year
    /// (Dec 2026->Dec 2025, Jan 2027->Jan 2026), month-only date (1st).
    /// Manual entries (no importHash) touch pannaadhu.
    func healAlbumYears() {
        let key = "albumYearHeal316"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        let cal = Calendar.current
        var changed = false
        for i in albumEditing.indices where !albumEditing[i].importHash.isEmpty {
            var d = albumEditing[i].date
            if cal.component(.year, from: d) >= 2026,
               let shifted = cal.date(byAdding: .year, value: -1, to: d) {
                d = shifted; changed = true
            }
            let comps = cal.dateComponents([.year, .month], from: d)
            if let first = cal.date(from: comps), first != albumEditing[i].date {
                albumEditing[i].date = first; changed = true
            }
            if changed { albumEditing[i].updatedAt = Date() }
        }
        UserDefaults.standard.set(true, forKey: key)
        if changed { pendingChanges += 1; persist() }
    }

    func persist() {
        let state = SavedState(bookings: bookings, exposing: exposing,
            albumEditing: albumEditing, albumPersons: albumPersons,
            customEventTypes: customEventTypes,
            pendingChanges: pendingChanges, lastExportAt: lastExportAt)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(state) { try? data.write(to: fileURL, options: .atomic) }
    }

    /// All event types for dropdown: presets + user-added customs.
    var eventTypes: [String] {
        Array(Options.eventPresets.dropLast()) +
            customEventTypes.filter { !Options.eventPresets.contains($0) } + ["Other"]
    }

    func addCustomEventType(_ name: String) {
        let clean = name.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty, !Options.eventPresets.contains(clean),
              !customEventTypes.contains(where: { $0.lowercased() == clean.lowercased() })
        else { return }
        customEventTypes.append(clean)
        persist()
    }

    func save(_ booking: Booking) {
        var b = booking
        b.updatedAt = Date()
        if let i = bookings.firstIndex(where: { $0.id == b.id }) { bookings[i] = b }
        else { bookings.append(b) }
        pendingChanges += 1
        persist()
        schedulePush()
    }

    func delete(_ booking: Booking) {
        addTombstone("deletedBookingAt", id: booking.id)
        bookings.removeAll { $0.id == booking.id }
        pendingChanges += 1
        persist()
        schedulePush()
    }

    func booking(id: UUID) -> Booking? { bookings.first { $0.id == id } }

    // MARK: Exposing / Album Editing modules
    var exposingPendingCount: Int {
        exposing.filter { !$0.paid && $0.pending > 0 }.count
    }
    var albumPendingCount: Int {
        albumEditing.filter { !$0.paid && $0.pending > 0 }.count
    }
    var exposingDot: Bool {
        exposingPendingCount > 0 && exposingPendingCount != seenExposingPending
    }
    var albumDot: Bool {
        albumPendingCount > 0 && albumPendingCount != seenAlbumPending
    }
    func markExposingSeen() {
        seenExposingPending = exposingPendingCount
        UserDefaults.standard.set(seenExposingPending, forKey: "seenExposingPending")
    }
    func markAlbumSeen() {
        seenAlbumPending = albumPendingCount
        UserDefaults.standard.set(seenAlbumPending, forKey: "seenAlbumPending")
    }
    var exposingPendingTotal: Double { exposing.reduce(0) { $0 + $1.pending } }
    var albumPendingTotal: Double { albumEditing.reduce(0) { $0 + $1.pending } }

    func saveExposing(_ entry: ExposingEntry) {
        var e = entry
        e.updatedAt = Date()
        if let i = exposing.firstIndex(where: { $0.id == e.id }) { exposing[i] = e }
        else { exposing.insert(e, at: 0) }
        pendingChanges += 1
        persist()
        schedulePush()
    }
    func deleteExposing(_ entry: ExposingEntry) {
        addTombstone("deletedExposingAt", id: entry.id)
        exposing.removeAll { $0.id == entry.id }
        pendingChanges += 1
        persist()
        schedulePush()
    }
    func saveAlbum(_ entry: AlbumEntry) {
        var a = entry
        a.updatedAt = Date()
        if !a.person.trimmingCharacters(in: .whitespaces).isEmpty {
            addAlbumPerson(a.person, persistAfter: false)
        }
        if let i = albumEditing.firstIndex(where: { $0.id == a.id }) {
            albumEditing[i] = a
        } else { albumEditing.insert(a, at: 0) }
        pendingChanges += 1
        persist()
        schedulePush()
    }
    func deleteAlbum(_ entry: AlbumEntry) {
        addTombstone("deletedAlbumAt", id: entry.id)
        albumEditing.removeAll { $0.id == entry.id }
        pendingChanges += 1
        persist()
        schedulePush()
    }
    func addAlbumPerson(_ name: String, persistAfter: Bool = true) {
        let clean = name.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty,
              !albumPersons.contains(where: {
                  $0.lowercased() == clean.lowercased() }) else { return }
        albumPersons.append(clean)
        if persistAfter { persist() }
    }
    func renameAlbumPerson(old: String, new: String) {
        let clean = new.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return }
        if let i = albumPersons.firstIndex(where: {
            $0.lowercased() == old.lowercased() }) {
            albumPersons[i] = clean
        } else { albumPersons.append(clean) }
        for i in albumEditing.indices
        where albumEditing[i].person.lowercased() == old.lowercased() {
            albumEditing[i].person = clean
        }
        pendingChanges += 1
        persist()
    }
    func removeAlbumPerson(_ name: String) {
        albumPersons.removeAll { $0.lowercased() == name.lowercased() }
        persist()
    }
    /// Persist + count as a pending change (sheet/CSV import).
    func persistAll() {
        pendingChanges += 1
        persist()
        schedulePush()
        Reminders.schedule(store: self)
    }

    // MARK: Sync pack (attach this file in Muse chat weekly)
    func makeSyncFile() -> URL? {
        let pack = SyncPack(exportedAt: Date(), customEventTypes: customEventTypes,
            bookings: bookings, exposing: exposing,
            albumEditing: albumEditing, albumPersons: albumPersons)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        guard let data = try? enc.encode(pack) else { return nil }
        let name = "greyframe-sync-\(Date().formatted(.iso8601.year().month().day())).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do { try data.write(to: url, options: .atomic) } catch { return nil }
        pendingChanges = 0
        lastExportAt = Date()
        persist()
        return url
    }

    func importSync(data: Data) -> Int {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        var incoming: [Booking] = []
        var incomingExposing: [ExposingEntry] = []
        var incomingAlbum: [AlbumEntry] = []
        if let pack = try? dec.decode(SyncPack.self, from: data) {
            incoming = pack.bookings
            incomingExposing = pack.exposing
            incomingAlbum = pack.albumEditing
            for t in pack.customEventTypes
            where !customEventTypes.contains(where: {
                $0.lowercased() == t.lowercased() }) && !t.isEmpty {
                customEventTypes.append(t)
            }
            for person in pack.albumPersons { addAlbumPerson(person, persistAfter: false) }
        }
        else if let list = try? dec.decode([Booking].self, from: data) { incoming = list }
        else { return 0 }
        var changed = 0
        for b in incoming {
            if let i = bookings.firstIndex(where: { $0.id == b.id }) {
                if b.updatedAt > bookings[i].updatedAt { bookings[i] = b; changed += 1 }
            } else { bookings.append(b); changed += 1 }
        }
        for e in incomingExposing {
            if let i = exposing.firstIndex(where: { $0.id == e.id }) {
                if e.updatedAt > exposing[i].updatedAt {
                    exposing[i] = e; changed += 1
                }
            } else { exposing.append(e); changed += 1 }
        }
        for a in incomingAlbum {
            if let i = albumEditing.firstIndex(where: { $0.id == a.id }) {
                if a.updatedAt > albumEditing[i].updatedAt {
                    albumEditing[i] = a; changed += 1
                }
            } else { albumEditing.append(a); changed += 1 }
        }
        if changed > 0 { pendingChanges += changed }
        persist()
        return changed
    }

    var pendingBalanceTotal: Double {
        bookings.filter { $0.status != .enquiry && $0.status != .quoted }
            .reduce(0) { $0 + $1.balance }
            + exposingPendingTotal + albumPendingTotal
    }
    var thisMonthIncome: Double {
        let cal = Calendar.current
        let own = bookings.flatMap { $0.payments }
            .filter { cal.isDate($0.date, equalTo: Date(), toGranularity: .month) }
            .reduce(0) { $0 + $1.amount }
        let exp = exposing
            .filter { $0.paid && cal.isDate($0.date, equalTo: Date(), toGranularity: .month) }
            .reduce(0) { $0 + $1.amount }
        let alb = albumEditing
            .filter { $0.paid && cal.isDate($0.date, equalTo: Date(), toGranularity: .month) }
            .reduce(0) { $0 + $1.effectiveTotal }
        return own + exp + alb
    }
    var upcoming: [Booking] {
        bookings.filter { $0.eventDate >= Calendar.current.startOfDay(for: Date()) && $0.status != .delivered }
            .sorted { $0.eventDate < $1.eventDate }
    }
}

// MARK: - Google Sheets / Drive sync (Apps Script web app in user's account)
// MARK: - Apple Calendar (EventKit)
import EventKit

extension Store {
    var googleURL: String {
        get { UserDefaults.standard.string(forKey: "googleURL") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "googleURL") }
    }
    var googleToken: String {
        get { UserDefaults.standard.string(forKey: "googleToken") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "googleToken") }
    }
    var lastGoogleSync: Date? {
        get { UserDefaults.standard.object(forKey: "lastGoogleSync") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "lastGoogleSync") }
    }

    private func millis(_ d: Date) -> Double { d.timeIntervalSince1970 * 1000 }

    // Tombstones so deletes sync (same contract as Android/Code.gs).
    func tombstones(_ key: String) -> [String: Double] {
        UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]
    }
    func addTombstone(_ key: String, id: UUID) {
        var t = tombstones(key)
        t[id.uuidString] = Date().timeIntervalSince1970 * 1000
        UserDefaults.standard.set(t, forKey: key)
    }

    /// 15s pull while app open + immediate push on change (WhatsApp-fast
    /// as Apps Script allows). No-op until URL+token are set.
    func startAutoSync() {
        Self.syncTimer?.invalidate()
        guard !googleURL.isEmpty, !googleToken.isEmpty else { return }
        googleSync(action: "pull") { _ in }
        Self.syncTimer = Timer.scheduledTimer(withTimeInterval: 15,
                                              repeats: true) { [weak self] _ in
            Task { @MainActor in self?.googleSync(action: "pull") { _ in } }
        }
    }
    func schedulePush() {
        guard !googleURL.isEmpty, !googleToken.isEmpty else { return }
        Self.pushWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.googleSync(action: "sheets") { _ in } }
        }
        Self.pushWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    private func googlePayload(action: String) -> [String: Any] {
        let rows: [[String: Any]] = bookings.map { b in
            var o: [String: Any] = [
                "id": b.id.uuidString, "clientName": b.clientName,
                "phone": b.phone, "leadSource": b.leadSource,
                "bookingDate": millis(b.bookingDate),
                "eventType": b.eventType, "eventDate": millis(b.eventDate),
                "venue": b.venue, "packageName": b.packageName,
                "totalAmount": b.totalAmount,
                "payments": b.payments.map {
                    ["id": $0.id.uuidString, "date": millis($0.date),
                     "amount": $0.amount, "note": $0.note] as [String: Any] },
                "functionDayAmount": b.functionDateAmount,
                "balanceAmount": b.albumAmount,
                "status": b.status.rawValue, "driveLink": b.driveLink,
                "team": b.team.map { ["role": $0.role, "name": $0.name] },
                "shareTeamWithClient": b.shareTeamWithClient,
                "checklist": b.checklist.map {
                    ["id": $0.id.uuidString, "title": $0.title,
                     "done": $0.done, "custom": $0.custom] as [String: Any] },
                "followUpNote": b.followUpNote, "notes": b.notes,
                "photos": b.photos, "importHash": b.importHash,
                "updatedAt": millis(b.updatedAt),
                "advanceAmount": b.paidTotal, "balanceDue": b.balance,
                "discount": b.discount, "invoiceNo": b.invoiceNo,
                "sessionType": b.packageSession
            ]
            if let d = b.albumDeliveryDate { o["balanceDate"] = millis(d) }
            if let d = b.followUpDate { o["followUpDate"] = millis(d) }
            return o
        }
        let exposingRows: [[String: Any]] = exposing.map { e in
            var o: [String: Any] = [
                "id": e.id.uuidString, "date": millis(e.date),
                "name": e.name, "location": e.location, "category": e.category,
                "amount": e.amount, "balanceAmount": e.balanceAmount,
                "paid": e.paid, "notes": e.notes,
                "importHash": e.importHash,
                "updatedAt": millis(e.updatedAt)]
            if let end = e.endDate { o["endDate"] = millis(end) }
            return o
        }
        let albumRows: [[String: Any]] = albumEditing.map { a in
            ["id": a.id.uuidString, "date": millis(a.date),
             "person": a.person, "functionName": a.functionName,
             "groupSheets": a.groupSheets, "soloSheets": a.soloSheets,
             "ratePerSheet": a.ratePerSheet, "groupRate": a.groupRate,
             "soloRate": a.soloRate, "total": a.effectiveTotal,
             "totalOverridden": a.totalOverridden, "paid": a.paid,
             "notes": a.notes, "importHash": a.importHash,
             "updatedAt": millis(a.updatedAt)] as [String: Any]
        }
        return ["token": googleToken, "action": action,
                "spreadsheetId": oldSheetLink,
                "deletedIds": Array(tombstones("deletedBookingAt").keys),
                "deletedExposingIds": Array(tombstones("deletedExposingAt").keys),
                "deletedAlbumIds": Array(tombstones("deletedAlbumAt").keys),
                "deletedBookingAt": tombstones("deletedBookingAt"),
                "deletedExposingAt": tombstones("deletedExposingAt"),
                "deletedAlbumAt": tombstones("deletedAlbumAt"),
                "generatedAt": ISO8601DateFormatter().string(from: Date()),
                "bookings": rows, "exposing": exposingRows,
                "albumEditing": albumRows, "albumPersons": albumPersons,
                "customEventTypes": customEventTypes,
                "settings": ["ownerName": ownerName,
                             "businessName": businessName,
                             "defaultShareTeam": defaultShareTeam,
                             "instagramLink": instagramLink,
                             "studioLink": studioLink]]
    }

    /// POST to Apps Script; URLSession follows its 302 redirect automatically.
    func googleSync(action: String,
                    completion: @escaping (String) -> Void) {
        guard let url = URL(string: googleURL.trimmingCharacters(in: .whitespaces)),
              !googleToken.isEmpty else {
            completion("Web App URL + token first podunga (SETUP.md paarunga).")
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type") // Apps Script: json+chunked HTML error varum
        req.httpBody = try? JSONSerialization.data(
            withJSONObject: googlePayload(action: action))
        URLSession.shared.dataTask(with: req) { [weak self] data, _, error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    completion("Sync failed: \(error.localizedDescription)")
                    return
                }
                guard let data,
                      let obj = try? JSONSerialization.jsonObject(with: data)
                        as? [String: Any] else {
                    completion("Sync failed: unexpected reply from Google.")
                    return
                }
                guard obj["ok"] as? Bool == true else {
                    completion("Google error: \(obj["message"] as? String ?? "unknown")")
                    return
                }
                if action != "import_existing" { self.lastGoogleSync = Date() }
                var msg = obj["message"] as? String ?? "Done"
                if action == "import_existing" {
                    if let tabs = obj["tabs"] as? [[String: Any]] {
                        msg = SheetImport.importTabs(store: self, tabs: tabs)
                            .summary(store: self)
                    } else {
                        msg += " Tabs data varala."
                    }
                }
                if action == "pull" {
                    let changed = self.mergePull(obj)
                    msg = "Two-way sync complete. \(changed) record(s) updated from sheet."
                }
                if action == "drive_restore",
                   let backup = obj["data"] as? [String: Any],
                   let restored = self.importGoogleBackup(backup) {
                    msg += " Restored: \(restored) record(s) updated."
                }
                if let link = (obj["spreadsheetUrl"] as? String)
                    ?? (obj["fileUrl"] as? String), !link.isEmpty {
                    msg += "\n\(link)"
                }
                completion(msg)
            }
        }.resume()
    }

    /// Merge pull response (GF tabs) by id + updatedAt; deleted rows removed.
    func mergePull(_ obj: [String: Any]) -> Int {
        var pack: [String: Any] = ["bookings": obj["bookings"] ?? [],
            "exposing": obj["exposing"] ?? [],
            "albumEditing": obj["albumEditing"] ?? []]
        // Strip deleted rows first, remember their ids.
        var deletedIds = Set<String>()
        for key in ["bookings", "exposing", "albumEditing"] {
            if var rows = pack[key] as? [[String: Any]] {
                rows = rows.filter { row in
                    let del = (row["deleted"] as? Bool) ?? false
                    if del, let id = row["id"] as? String {
                        deletedIds.insert(id.lowercased())
                    }
                    return !del
                }
                pack[key] = rows
            }
        }
        var changed = 0
        let before = bookings.count + exposing.count + albumEditing.count
        bookings.removeAll { deletedIds.contains($0.id.uuidString.lowercased()) }
        exposing.removeAll { deletedIds.contains($0.id.uuidString.lowercased()) }
        albumEditing.removeAll { deletedIds.contains($0.id.uuidString.lowercased()) }
        changed += before - (bookings.count + exposing.count + albumEditing.count)
        if let n = importGoogleBackup(pack) { changed += n }
        if changed > 0 { persist(); Reminders.schedule(store: self) }
        return changed
    }

    /// Convert normalized backup (millis dates, Android field names) to iOS JSON.
    private func importGoogleBackup(_ backup: [String: Any]) -> Int? {
        guard var rows = backup["bookings"] as? [[String: Any]] else { return nil }
        let iso = ISO8601DateFormatter()
        func conv(_ v: Any?) -> String? {
            guard let n = v as? NSNumber else { return v as? String }
            return iso.string(from: Date(timeIntervalSince1970: n.doubleValue / 1000))
        }
        for i in rows.indices {
            var r = rows[i]
            for k in ["bookingDate", "eventDate", "updatedAt"] {
                if let s = conv(r[k]) { r[k] = s }
            }
            if let s = conv(r["balanceDate"]) { r["albumDeliveryDate"] = s }
            if let s = conv(r["followUpDate"]) { r["followUpDate"] = s }
            r["functionDateAmount"] = r["functionDayAmount"]
            r["albumAmount"] = r["balanceAmount"]
            if var pays = r["payments"] as? [[String: Any]] {
                for j in pays.indices {
                    if let s = conv(pays[j]["date"]) { pays[j]["date"] = s }
                }
                r["payments"] = pays
            }
            rows[i] = r
        }
        var pack = backup
        pack["bookings"] = rows
        for key in ["exposing", "albumEditing"] {
            if var list = pack[key] as? [[String: Any]] {
                for i in list.indices {
                    for k in ["date", "endDate", "updatedAt"] {
                        if let s = conv(list[i][k]) { list[i][k] = s }
                    }
                }
                pack[key] = list
            }
        }
        guard let data = try? JSONSerialization.data(withJSONObject: pack)
        else { return nil }
        return importSync(data: data)
    }

    // MARK: Apple Calendar
    private func calendarNotes(_ b: Booking) -> String {
        var lines = ["Client: \(b.clientName)"]
        if !b.phone.isEmpty { lines.append("Phone: \(b.phone)") }
        lines.append("Event: \(b.eventType)")
        if !b.packageName.isEmpty { lines.append("Package: \(b.packageName)") }
        lines.append("Total: \(Fmt.money(b.totalAmount))")
        lines.append("Advance: \(Fmt.money(b.paidTotal))")
        lines.append("Balance: \(Fmt.money(b.balance))")
        for g in b.teamByRole {
            lines.append("\(g.role): \(g.names.joined(separator: ", "))")
        }
        if !b.driveLink.isEmpty { lines.append("Drive: \(b.driveLink)") }
        lines.append("GREYFRAME booking ID: \(b.id.uuidString)")
        return lines.joined(separator: "\n")
    }

    /// Create or update Apple Calendar events (matched by booking ID in notes).
    func syncToAppleCalendar(only booking: Booking? = nil,
                             completion: @escaping (String) -> Void) {
        let store = EKEventStore()
        let targets = (booking.map { [$0] } ?? upcoming.filter {
            $0.status != .enquiry && $0.status != .quoted })
        func run() {
            var added = 0, updated = 0
            let cal = Calendar.current
            for b in targets {
                let day = cal.startOfDay(for: b.eventDate)
                let start = cal.date(byAdding: .hour, value: 9, to: day) ?? day
                let end = cal.date(byAdding: .hour, value: 4, to: start) ?? start
                let marker = "GREYFRAME booking ID: \(b.id.uuidString)"
                let pred = store.predicateForEvents(
                    withStart: day, end: cal.date(byAdding: .day, value: 1, to: day) ?? day,
                    calendars: nil)
                let existing = store.events(matching: pred).first {
                    ($0.notes ?? "").contains(marker)
                }
                let event = existing ?? EKEvent(eventStore: store)
                event.title = "GREYFRAME: \(b.clientName) \(b.eventType)"
                event.startDate = start
                event.endDate = end
                event.location = b.venue
                event.notes = calendarNotes(b)
                if existing == nil {
                    event.calendar = store.defaultCalendarForNewEvents
                }
                do {
                    try store.save(event, span: .thisEvent)
                    if existing == nil { added += 1 } else { updated += 1 }
                } catch { /* skip failed event */ }
            }
            completion("Apple Calendar: \(added) added, \(updated) updated.")
        }
        if #available(iOS 17.0, *) {
            store.requestFullAccessToEvents { granted, _ in
                Task { @MainActor in
                    granted ? run()
                        : completion("Calendar permission denied. Settings-la allow pannunga.")
                }
            }
        } else {
            store.requestAccess(to: .event) { granted, _ in
                Task { @MainActor in
                    granted ? run()
                        : completion("Calendar permission denied. Settings-la allow pannunga.")
                }
            }
        }
    }
}

// MARK: - Import existing Google Sheet / CSV (mirror of Android SheetImport)
import CryptoKit

/// Tabs mapped heuristically: name contains "album" -> Album Editing
/// (A Person, B Function, C Group, D Solo, E Total, F Paid);
/// contains "own" -> own bookings (A Date, B Name, C Category, D Amount,
/// E Paid, F Total); other tabs -> Exposing (same columns as own).
/// Month separator / header rows skipped; re-import dedupes by hash.
@MainActor
enum SheetImport {
    struct Result {
        var exposingAdded = 0
        var albumAdded = 0
        var ownAdded = 0
        var skipped = 0
        var duplicates = 0
        var tabNotes: [String] = []

        @MainActor
        func summary(store: Store) -> String {
            let pending = store.exposingPendingTotal + store.albumPendingTotal
                + store.bookings
                    .filter { $0.status != .enquiry && $0.status != .quoted }
                    .reduce(0) { $0 + $1.balance }
            var text = "Import done: \(exposingAdded) exposing, "
                + "\(albumAdded) album, \(ownAdded) own booking(s) added. "
                + "\(duplicates) duplicate(s) skipped, "
                + "\(skipped) row(s) skipped.\n"
                + "Total pending now: \(Fmt.money(pending))"
            if !tabNotes.isEmpty {
                text += "\n" + tabNotes.joined(separator: "\n")
            }
            return text
        }
    }

    private static let monthWords: Set<String> = [
        "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep",
        "sept", "oct", "nov", "dec", "january", "february", "march",
        "april", "june", "july", "august", "september", "october",
        "november", "december"]

    /// Same hash as Android: SHA-1 of lowercased parts joined by "|",
    /// first 16 hex chars — so dedupe works across devices.
    static func hash(_ parts: [String]) -> String {
        let raw = parts.map {
            $0.trimmingCharacters(in: .whitespaces).lowercased()
        }.joined(separator: "|")
        let digest = Insecure.SHA1.hash(data: Data(raw.utf8))
        return digest.map { String(format: "%02x", $0) }
            .joined().prefix(16).description
    }

    private static func millisString(_ d: Date) -> String {
        String(Int64(d.timeIntervalSince1970 * 1000))
    }
    private static func doubleString(_ v: Double) -> String {
        if v == v.rounded() && abs(v) < 1_000_000_000_000_000 {
            return "\(Int64(v)).0"
        }
        return "\(v)"
    }

    /// Parse "26.10.2026", multi-day "21,22.11.2026", "12.11.26", ISO.
    static func parseDate(_ raw: String) -> (start: Date, end: Date?)? {
        let s = raw.trimmingCharacters(in: .whitespaces)
        if s.isEmpty { return nil }
        if let g = match(#"^(\d{1,2})\s*,\s*(\d{1,2})[.\-/](\d{1,2})[.\-/](\d{2,4})$"#, s),
           let start = makeDate(day: g[0], month: g[2], year: normYear(g[3])) {
            return (start, makeDate(day: g[1], month: g[2], year: normYear(g[3])))
        }
        if let g = match(#"^(\d{1,2})[.\-/](\d{1,2})[.\-/](\d{2,4})$"#, s),
           let start = makeDate(day: g[0], month: g[1], year: normYear(g[2])) {
            return (start, nil)
        }
        if let g = match(#"^(\d{4})-(\d{1,2})-(\d{1,2})"#, s),
           let start = makeDate(day: g[2], month: g[1], year: g[0]) {
            return (start, nil)
        }
        return nil
    }

    private static func match(_ pattern: String, _ s: String) -> [Int]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let m = regex.firstMatch(
                in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        var groups: [Int] = []
        for i in 1..<m.numberOfRanges {
            guard let range = Range(m.range(at: i), in: s),
                  let value = Int(s[range]) else { return nil }
            groups.append(value)
        }
        return groups
    }

    private static func normYear(_ y: Int) -> Int { y < 100 ? 2000 + y : y }

    private static func makeDate(day: Int, month: Int, year: Int) -> Date? {
        guard (1...31).contains(day), (1...12).contains(month),
              (2000...2100).contains(year) else { return nil }
        var comps = DateComponents()
        comps.year = year; comps.month = month; comps.day = day; comps.hour = 12
        return Calendar.current.date(from: comps)
    }

    static func parseAmount(_ raw: String) -> Double {
        let cleaned = raw.filter { $0.isNumber || $0 == "." || $0 == "-" }
        let v = Double(cleaned) ?? 0
        // Implausible imported amount (phone/date concat) -> 0, needs review.
        return v > 2_500_000 ? 0 : v
    }

    /// Classify by COLUMNS not tab name (Album tab may be "Sheet2").
    static func classify(tabName: String, rows: [[String]]) -> String {
        let vocab: Set<String> = ["date","name","person","function","group",
            "solo","amount","total","paid","category","balance","client",
            "booking","event"]
        let heads = rows.prefix(15).filter { row in
            row.filter { cell in
                let words = cell.lowercased()
                    .split { !$0.isLetter }.map(String.init)
                return !words.isEmpty && words.allSatisfy { vocab.contains($0) }
            }.count >= 2
        }.map { $0.joined(separator: " ").lowercased() }
        if heads.contains(where: { $0.contains("group") && $0.contains("solo") }) {
            return "album"
        }
        if heads.contains(where: {
            ($0.contains("person") && ($0.contains("function")
                || $0.contains("group") || $0.contains("solo")))
            || ($0.contains("function") && ($0.contains("group")
                || $0.contains("solo"))) }) { return "album" }
        if heads.contains(where: { $0.contains("client")
            || $0.contains("booking") }) { return "own" }
        let lower = tabName.lowercased()
        if lower.contains("album") { return "album" }
        if lower.contains("own") { return "own" }
        var albumLike = 0, dateLike = 0
        for cells in rows {
            if parseDate(cell(cells, 0)) != nil { dateLike += 1; continue }
            if parseAmount(cell(cells, 2)) > 0
                && parseAmount(cell(cells, 3)) > 0 { albumLike += 1 }
        }
        return albumLike > dateLike && albumLike > 0 ? "album" : "exposing"
    }

    static func parsePaid(_ raw: String) -> Bool? {
        let s = raw.trimmingCharacters(in: .whitespaces).lowercased()
        if s.isEmpty { return nil }
        if s.contains("not") || s.contains("unpaid") || s.contains("pending") {
            return false
        }
        if s.contains("paid") || s == "yes" || s == "done" { return true }
        return nil
    }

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

    private static func isSeparatorOrHeader(_ cells: [String]) -> Bool {
        let joined = cells.joined(separator: " ")
            .trimmingCharacters(in: .whitespaces).lowercased()
        if joined.isEmpty { return true }
        let first = cells.first {
            !$0.trimmingCharacters(in: .whitespaces).isEmpty
        }?.trimmingCharacters(in: .whitespaces).lowercased() ?? ""
        if monthWords.contains(first) { return true }
        let hasMonth = cells.contains {
            monthWords.contains(
                $0.trimmingCharacters(in: .whitespaces).lowercased())
        }
        let hasDate = cells.contains { parseDate($0) != nil }
        if hasMonth && !hasDate { return true }
        if joined.contains("date") && (joined.contains("amount")
            || joined.contains("name") || joined.contains("person")
            || joined.contains("function")) { return true }
        return false
    }

    private static func cell(_ cells: [String], _ i: Int) -> String {
        i < cells.count
            ? cells[i].trimmingCharacters(in: .whitespaces) : ""
    }

    /// Import from Apps Script import_existing response tabs.
    static func importTabs(store: Store, tabs: [[String: Any]]) -> Result {
        var result = Result()
        for tab in tabs {
            let name = tab["name"] as? String ?? "Sheet"
            guard let rowsRaw = tab["rows"] as? [Any] else { continue }
            let rows: [[String]] = rowsRaw.compactMap { row in
                guard let cells = row as? [Any] else { return nil }
                return cells.map { stringify($0) }
            }
            let ownRows = (tab["ownRows"] as? [Any])?
                .map { ($0 as? Bool) ?? (($0 as? NSNumber)?.boolValue ?? false) }
                ?? []
            importRows(store: store, tabName: name, rows: rows,
                       result: &result,
                       kindHint: (tab["kind"] as? String)
                           ?? classify(tabName: name, rows: rows),
                       ownRows: ownRows)
        }
        store.persistAll()
        return result
    }

    private static func stringify(_ value: Any) -> String {
        if let s = value as? String { return s }
        if let n = value as? NSNumber,
           String(cString: n.objCType) == "c" {
            return n.boolValue ? "true" : "false"
        }
        if let n = value as? NSNumber {
            let d = n.doubleValue
            return d == d.rounded() ? String(Int64(d)) : "\(d)"
        }
        return "\(value)"
    }

    /// Import one tab/CSV worth of rows. kindHint: album/own/exposing.
    static func importRows(store: Store, tabName: String,
                           rows: [[String]], result: inout Result,
                           kindHint: String?, ownRows: [Bool] = []) {
        let kind = kindHint ?? classify(tabName: tabName, rows: rows)
        var addedHere = 0
        var lastDate: Date? = nil
        for (rowIndex, cells) in rows.enumerated() {
            // Green-filled row = OWN -> Bookings (Album stays Album).
            let rowKind = (kind != "album" && rowIndex < ownRows.count
                           && ownRows[rowIndex]) ? "own" : kind
            if cells.allSatisfy({
                $0.trimmingCharacters(in: .whitespaces).isEmpty }) { continue }
            if isSeparatorOrHeader(cells) { result.skipped += 1; continue }
            switch rowKind {
            case "album":
                let person = cell(cells, 0)
                let function = cell(cells, 1)
                if person.isEmpty && function.isEmpty {
                    result.skipped += 1; continue
                }
                let group = Int(parseAmount(cell(cells, 2)))
                let solo = Int(parseAmount(cell(cells, 3)))
                let total = parseAmount(cell(cells, 4))
                let paid = parsePaid(cell(cells, 5)) ?? false
                if total <= 0 && group == 0 && solo == 0 {
                    result.skipped += 1; continue
                }
                let h = hash(["album", person, function, String(group),
                              String(solo), doubleString(total)])
                if store.albumEditing.contains(where: { $0.importHash == h }) {
                    result.duplicates += 1; continue
                }
                if !person.isEmpty && person.lowercased() != "own" {
                    store.addAlbumPerson(person, persistAfter: false)
                }
                var entry = AlbumEntry()
                entry.date = lastDate ?? Date()
                entry.person = person
                entry.functionName = function
                entry.groupSheets = group
                entry.soloSheets = solo
                entry.ratePerSheet = (group + solo > 0 && total > 0)
                    ? total / Double(group + solo) : 80
                entry.total = total
                entry.totalOverridden = true
                entry.paid = paid
                entry.importHash = h
                store.albumEditing.append(entry)
                result.albumAdded += 1; addedHere += 1
            case "own":
                guard let parsed = parseDate(cell(cells, 0)) else {
                    result.skipped += 1; continue
                }
                let name = cell(cells, 1)
                if name.isEmpty { result.skipped += 1; continue }
                lastDate = parsed.start
                let amount = parseAmount(cell(cells, 3))
                let paid = parsePaid(cell(cells, 4))
                let totalCol = parseAmount(cell(cells, 5))
                let total = amount > 0 ? amount : totalCol
                let h = hash(["own", millisString(parsed.start), name,
                              doubleString(total)])
                if store.bookings.contains(where: { $0.importHash == h }) {
                    result.duplicates += 1; continue
                }
                // Previously imported as Exposing -> move to Bookings.
                let expHash = hash(["exposing", millisString(parsed.start),
                                    name, doubleString(total)])
                store.exposing.removeAll { $0.importHash == expHash }
                let past = parsed.start < Date().addingTimeInterval(-86400)
                var booking = Booking()
                booking.clientName = name
                booking.bookingDate = parsed.start
                let category = normalizeCategory(cell(cells, 2))
                booking.eventType = Options.eventPresets.contains(category)
                    ? category : "Wedding"
                booking.eventDate = parsed.start
                booking.totalAmount = total
                booking.status = past ? .delivered : .confirmed
                booking.notes = "Imported from Google Sheet tab: \(tabName)"
                    + (cell(cells, 2).isEmpty
                        ? "" : "\nCategory: \(cell(cells, 2))")
                booking.importHash = h
                if paid == true && total > 0 {
                    booking.payments.append(Payment(
                        date: parsed.start, amount: total,
                        note: "Paid (imported)"))
                }
                store.bookings.append(booking)
                result.ownAdded += 1; addedHere += 1
            default: // exposing
                guard let parsed = parseDate(cell(cells, 0)) else {
                    result.skipped += 1; continue
                }
                let name = cell(cells, 1)
                if name.isEmpty { result.skipped += 1; continue }
                lastDate = parsed.start
                let category = normalizeCategory(cell(cells, 2))
                let amount = parseAmount(cell(cells, 3))
                let paid = parsePaid(cell(cells, 4))
                let totalCol = parseAmount(cell(cells, 5))
                let effectiveAmount = amount > 0 ? amount : totalCol
                let h = hash(["exposing", millisString(parsed.start), name,
                              doubleString(effectiveAmount)])
                if store.exposing.contains(where: { $0.importHash == h }) {
                    result.duplicates += 1; continue
                }
                var entry = ExposingEntry()
                entry.date = parsed.start
                entry.endDate = parsed.end
                entry.name = name
                entry.category = category
                entry.amount = effectiveAmount
                entry.balanceAmount = (paid == false && totalCol > 0
                    && amount > 0 && totalCol != amount) ? totalCol : 0
                entry.paid = paid ?? false
                entry.importHash = h
                store.exposing.append(entry)
                result.exposingAdded += 1; addedHere += 1
            }
        }
        result.tabNotes.append("Tab \"\(tabName)\" → \(kind): \(addedHere) added")
    }

    /// Parse CSV text (quoted commas handled) and import as one tab.
    static func importCsv(store: Store, fileName: String,
                          text: String) -> Result {
        let rows = parseCsv(text)
        var result = Result()
        var albumLike = 0
        var dateLike = 0
        for cells in rows {
            if cells.count >= 4 && parseAmount(cell(cells, 2)) > 0
                && parseAmount(cell(cells, 3)) > 0
                && parseDate(cell(cells, 0)) == nil {
                albumLike += 1
            }
            if parseDate(cell(cells, 0)) != nil { dateLike += 1 }
        }
        let lower = fileName.lowercased()
        let hint = lower.contains("album") ? "album"
            : (lower.contains("own") ? "own"
                : (albumLike > dateLike ? "album" : "exposing"))
        importRows(store: store, tabName: fileName, rows: rows,
                   result: &result, kindHint: hint)
        store.persistAll()
        return result
    }

    static func parseCsv(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        let chars = Array(text)
        var i = 0
        func endField() { row.append(field); field = "" }
        func endRow() { endField(); rows.append(row); row = [] }
        while i < chars.count {
            let c = chars[i]
            if inQuotes {
                if c == "\"" && i + 1 < chars.count && chars[i + 1] == "\"" {
                    field.append("\""); i += 1
                } else if c == "\"" {
                    inQuotes = false
                } else {
                    field.append(c)
                }
            } else if c == "\"" {
                inQuotes = true
            } else if c == "," {
                endField()
            } else if c == "\n" {
                endRow()
            } else if c == "\r" {
                // skip, \n handles the row break
            } else {
                field.append(c)
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty { endRow() }
        return rows
    }
}
