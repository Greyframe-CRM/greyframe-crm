import SwiftUI
import UserNotifications
import CoreGraphics

// MARK: - v2.7 mirror of Android: package builder, quotation/invoice PDF,
// reminders, App Update info, two-way sync helpers.

enum PackageCatalog {
    static func defaults(session: String) -> [PackageItem] {
        let dept: Double = session == "Double" ? 22000 : 15000
        let drone: Double = session == "Double" ? 15000 : 10000
        var items = ["Candid Photographer", "Cinematographer",
                     "Traditional Photographer", "Traditional Videographer"]
            .map { PackageItem(name: $0, price: dept, session: session) }
        items.append(PackageItem(name: "Drone", price: drone, session: session))
        let addons: [(String, Double)] = [
            ("LED Wall 8x6", 8000), ("QR Scan Face Recognition", 5000),
            ("YouTube Live", 5000), ("Pre/Post Wedding Photo", 12500),
            ("Pre/Post Wedding Video", 12500), ("Selfie Booth", 0),
            ("Instant Photo", 0)]
        items += addons.map { PackageItem(name: $0.0, price: $0.1, session: "Add-on") }
        return items
    }
    static func complimentary(total: Double) -> String? {
        if total > 100000 {
            return "Complimentary outdoor photo + video with album"
        }
        if total > 80000 {
            return "Complimentary outdoor photography with album (two albums)"
        }
        return nil
    }
}

struct PackageBuilderView: View {
    @Binding var booking: Booking
    var body: some View {
        Section("Package Builder") {
            Picker("Session", selection: $booking.packageSession) {
                Text("Single Session").tag("Single")
                Text("Double Session").tag("Double")
            }
            .onChange(of: booking.packageSession) { _, _ in reload() }
            if booking.packageItems.isEmpty {
                Button("Load price list") { reload() }
            }
            ForEach($booking.packageItems) { $item in
                HStack {
                    Toggle(item.name, isOn: $item.selected)
                        .onChange(of: item.selected) { _, _ in retotal() }
                    TextField("Price", value: $item.price, format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                        .onChange(of: item.price) { _, _ in retotal() }
                }
            }
            if let note = PackageCatalog.complimentary(total: booking.totalAmount) {
                Text(note).font(.montserrat(13))
            }
            HStack {
                Text("Total Amount"); Spacer()
                Text(Fmt.money(booking.totalAmount)).bold()
            }
        }
        .onAppear { if booking.packageItems.isEmpty { reload() } }
    }
    private func reload() {
        let chosen = Set(booking.packageItems.filter { $0.selected }.map { $0.name })
        booking.packageItems = PackageCatalog.defaults(session: booking.packageSession)
            .map { var i = $0; i.selected = chosen.contains(i.name); return i }
        retotal()
    }
    private func retotal() {
        let sum = booking.packageItems.filter { $0.selected }
            .reduce(0) { $0 + $1.price }
        if sum > 0 { booking.totalAmount = sum }
        booking.packageName = booking.packageItems.filter { $0.selected }
            .map { $0.name }.joined(separator: ", ")
    }
}

// MARK: Quotation + Invoice PDF pages (grey/silver, Montserrat, no gold)

struct QuotationView: View {
    var booking: Booking
    var phone: String = ""
    var instagramLink: String = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Group {
            Text("GREYFRAME.in").font(.montserrat(26, weight: .bold))
            Text("Quotation").font(.montserrat(30))
            Text("Vanakkam, \(booking.clientName)")
            Text("Event: \(booking.eventType) — \(Fmt.date(booking.eventDate))")
            Divider()
            ForEach(booking.packageItems) { item in
                HStack {
                    Text(item.selected ? "✓ \(item.name)" : item.name)
                        .foregroundStyle(item.selected ? .primary : .secondary)
                    Spacer()
                    // Client-facing: inclusions names only, total mattum.
                }
            }
            Divider()
            HStack { Text("Total Amount").bold(); Spacer()
                Text(Fmt.money(booking.totalAmount)).bold() }
            }
            Group {
            if let note = PackageCatalog.complimentary(total: booking.totalAmount) {
                Text(note)
            }
            Text("Payment: Advance booking 10% · On arrival 80% · Album proof 10%. Cash / Net banking.")
                .font(.montserrat(12))
            Text("Food, travel and stay by client. Advance is non-refundable on cancellation/postponement.")
                .font(.montserrat(12))
            Spacer()
            if !phone.isEmpty { Text("Phone: \(phone)") }
            if !instagramLink.isEmpty { Text("Instagram: \(instagramLink)") }
            }
        }
        .padding(36)
        .frame(width: 595, height: 842, alignment: .topLeading)
        .background(Color.white)
        .foregroundStyle(Color(red: 0.09, green: 0.10, blue: 0.12))
    }
}

struct TrueInvoiceView: View {
    var booking: Booking
    var phone: String = ""
    var address: String = ""
    var instagramLink: String = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Group {
            Text("GREYFRAME.in").font(.montserrat(26, weight: .bold))
            if !address.isEmpty { Text(address).font(.montserrat(12)) }
            if !phone.isEmpty { Text(phone).font(.montserrat(12)) }
            HStack {
                Text("INVOICE").font(.montserrat(30))
                Spacer()
                Text(booking.balance <= 0 ? "PAID IN FULL" : "BALANCE PENDING")
                    .font(.montserrat(13, weight: .bold))
                    .padding(6)
                    .overlay(RoundedRectangle(cornerRadius: 4)
                        .stroke(Color.gray, lineWidth: 1))
            }
            Text("Billed To: \(booking.clientName)")
            if !booking.invoiceNo.isEmpty {
                Text("Invoice No: \(booking.invoiceNo)")
            }
            Text("Date: \(Fmt.date(Date()))")
            Divider()
            }
            Group {
            ForEach(booking.packageItems.filter { $0.selected }) { item in
                HStack { Text(item.name); Spacer(); Text(Fmt.money(item.price)) }
            }
            if booking.packageItems.filter({ $0.selected }).isEmpty {
                HStack { Text(booking.packageName.isEmpty
                              ? booking.eventType : booking.packageName)
                    Spacer(); Text(Fmt.money(booking.totalAmount)) }
            }
            Text("Includes: Google Drive · Pen Drive · Album · Photo Frame 12x18")
                .font(.montserrat(12))
            Divider()
            row("Sub Total", booking.totalAmount + booking.discount)
            if booking.discount > 0 { row("Discount", -booking.discount) }
            row("Advance Paid", booking.paidTotal)
            ForEach(booking.payments) { p in
                HStack { Text("  \(Fmt.date(p.date)) \(p.note)")
                        .font(.montserrat(12))
                    Spacer(); Text(Fmt.money(p.amount)).font(.montserrat(12)) }
            }
            }
            Group {
            row("Grand Total", booking.totalAmount)
            HStack { Text("Balance Due").bold(); Spacer()
                Text(Fmt.money(booking.balance)).bold() }
            Spacer()
            Text("Turning Moments into Timeless Memories")
                .font(.montserrat(14, italic: true))
            if !instagramLink.isEmpty { Text("Follow: \(instagramLink)") }
            }
        }
        .padding(36)
        .frame(width: 595, height: 842, alignment: .topLeading)
        .background(Color.white)
        .foregroundStyle(Color(red: 0.09, green: 0.10, blue: 0.12))
    }
    private func row(_ label: String, _ value: Double) -> some View {
        HStack { Text(label); Spacer(); Text(Fmt.money(value)) }
    }
}

@MainActor
func renderPDF<V: View>(_ view: V, name: String) -> URL? {
    let page = CGSize(width: 595, height: 842)
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    guard let image = renderer.cgImage else { return nil }
    var box = CGRect(origin: .zero, size: page)
    let data = NSMutableData()
    guard let consumer = CGDataConsumer(data: data as CFMutableData),
          let ctx = CGContext(consumer: consumer, mediaBox: &box, nil)
    else { return nil }
    ctx.beginPDFPage(nil)
    ctx.draw(image, in: box)
    ctx.endPDFPage()
    ctx.closePDF()
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent(name)
    do { try data.write(to: url, options: .atomic) } catch { return nil }
    return url
}

// MARK: Reminders (local notifications)

enum Reminders {
    @MainActor
    static func schedule(store: Store) {
        let bookings = store.bookings
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
            guard ok else { return }
            center.removeAllPendingNotificationRequests()
            let cal = Calendar.current
            for b in bookings
            where b.status == .confirmed && b.eventDate > Date() {
                add(center, id: "event-\(b.id.uuidString)",
                    title: "GREYFRAME shoot tomorrow",
                    body: "\(b.clientName) \(b.eventType) — \(b.venue)",
                    date: cal.date(byAdding: .day, value: -1,
                                   to: cal.startOfDay(for: b.eventDate))
                        .flatMap { cal.date(byAdding: .hour, value: 18, to: $0) })
                if b.balance > 0 {
                    add(center, id: "pay-\(b.id.uuidString)",
                        title: "Payment pending",
                        body: "\(b.clientName): \(Fmt.money(b.balance)) balance",
                        date: cal.date(byAdding: .day, value: 1,
                                       to: cal.startOfDay(for: b.eventDate))
                            .flatMap { cal.date(byAdding: .hour, value: 10, to: $0) })
                }
            }
        }
    }
    private static func add(_ center: UNUserNotificationCenter, id: String,
                            title: String, body: String, date: Date?) {
        guard let date, date > Date() else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let comps = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: comps, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content,
                                         trigger: trigger))
    }
}

// MARK: App Update info screen (iOS updates come via Xcode re-run / TestFlight)

struct AppUpdateView: View {
    @State private var status = ""
    @AppStorage("updateManifestURL") private var manifestURL = ""
    var body: some View {
        Form {
            Section("App Update") {
                Text("GREYFRAME CRM iOS v3.1.6")
                Text("Free Apple ID-na 7 days-ku oru thadava Mac Xcode-la ▶ Run pannanum. Data appadiye irukkum.")
                    .font(.montserrat(13))
                TextField("Update manifest URL (optional)", text: $manifestURL)
                    .textInputAutocapitalization(.never)
                Button("Check for Update") { check() }
                if !status.isEmpty { Text(status).font(.montserrat(13)) }
            }
        }
        .navigationTitle("App Update")
    }
    private func check() {
        guard let url = URL(string: manifestURL.trimmingCharacters(
            in: .whitespaces)), !manifestURL.isEmpty else {
            status = "Manifest URL set pannala. Update Xcode vazhiya dhaan varum."
            return
        }
        status = "Checking..."
        URLSession.shared.dataTask(with: url) { data, _, error in
            DispatchQueue.main.async {
                if let error {
                    status = "Check failed: \(error.localizedDescription)"
                    return
                }
                guard let data,
                      let obj = try? JSONSerialization.jsonObject(with: data)
                        as? [String: Any] else {
                    status = "Manifest read panna mudiyala."
                    return
                }
                let latest = obj["version"] as? String ?? "?"
                status = "Latest version: \(latest). Xcode-la pudhu project open panni ▶ Run pannunga."
            }
        }.resume()
    }
}

// MARK: Store v2.7 helpers

extension Store {
    var oldSheetLink: String {
        get { UserDefaults.standard.string(forKey: "oldSheetLink") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "oldSheetLink") }
    }
    var businessPhone: String {
        get { UserDefaults.standard.string(forKey: "businessPhone") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "businessPhone") }
    }
    var businessAddress: String {
        get { UserDefaults.standard.string(forKey: "businessAddress") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "businessAddress") }
    }

    /// Implausible imported amounts (e.g. ₹100 crore) reset to 0.
    func cleanupImplausibleAmounts() {
        let cap = 2_500_000.0
        var changed = false
        for i in bookings.indices where !bookings[i].importHash.isEmpty {
            if bookings[i].totalAmount > cap {
                bookings[i].totalAmount = 0; changed = true
                bookings[i].notes += "\nAmount needs review (imported value too large)"
            }
            for j in bookings[i].payments.indices
            where bookings[i].payments[j].amount > cap {
                bookings[i].payments[j].amount = 0; changed = true
            }
        }
        for i in exposing.indices
        where !exposing[i].importHash.isEmpty && exposing[i].amount > cap {
            exposing[i].amount = 0; changed = true
        }
        for i in albumEditing.indices
        where !albumEditing[i].importHash.isEmpty
            && albumEditing[i].effectiveTotal > cap {
            albumEditing[i].total = 0
            albumEditing[i].totalOverridden = true
            changed = true
        }
        if changed { persist() }
    }
}
