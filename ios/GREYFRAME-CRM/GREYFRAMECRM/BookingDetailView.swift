import SwiftUI
import PhotosUI

struct BookingDetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.openURL) var openURL
    @Environment(\.dismiss) var dismiss
    var bookingID: UUID
    @State private var editing = false
    @State private var newPaymentAmount: Double = 0
    @State private var newPaymentNote: String = ""
    @State private var newExpenseTitle: String = ""
    @State private var newExpenseAmount: Double = 0
    @State private var pdfURL: URL? = nil
    @State private var confirmDelete = false
    @State private var calendarMsg = ""
    @State private var pickerItems: [PhotosPickerItem] = []

    var booking: Booking? { store.booking(id: bookingID) }

    var body: some View {
        ZStack {
            GlassBackground()
            if let b = booking {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        header(b)
                        paymentCard(b)
                        expensesCard(b)
                        driveCard(b)
                        photosCard(b)
                        shareCard(b)
                        teamCard(b)
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label("Delete Booking", systemImage: "trash").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding()
                }
            } else {
                Text("Booking not found.").foregroundStyle(.secondary)
            }
        }
        .navigationTitle(booking?.clientName ?? "Booking")
        .toolbar {
            if booking != nil {
                Button("Edit") { editing = true }
            }
        }
        .sheet(isPresented: $editing) {
            if let b = booking { BookingFormView(booking: b) }
        }
        .confirmationDialog("Delete this booking?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let b = booking { store.delete(b) }
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func header(_ b: Booking) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 7) {
                Text(b.clientName).font(.montserrat(22, weight: .bold))
                if !b.phone.isEmpty { Text(b.phone).foregroundStyle(.secondary) }
                Text("\(b.eventType) • \(Fmt.date(b.eventDate))")
                if !b.venue.isEmpty { Text(b.venue).foregroundStyle(.secondary) }
                Text("Package: \(b.packageName)")
                Text("Booked: \(Fmt.date(b.bookingDate))" + (b.leadSource.isEmpty ? "" : " • via \(b.leadSource)"))
                    .font(.montserrat(15)).foregroundStyle(.secondary)
                Picker("Booking Status", selection: Binding(
                    get: { b.status },
                    set: { var copy = b; copy.status = $0; store.save(copy) })) {
                    ForEach(WorkStatus.allCases) { s in Text(s.rawValue).tag(s) }
                }
                .pickerStyle(.menu)
            }
        }
    }

    private func paymentCard(_ b: Booking) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Payments").font(.montserrat(17, weight: .semibold))
                row("Total", Fmt.money(b.totalAmount))
                row("Advance Amount", Fmt.money(b.paidTotal))
                row("Balance", Fmt.money(b.balance))
                if b.functionDateAmount > 0 { row("Function Day Payment", Fmt.money(b.functionDateAmount)) }
                if b.albumAmount > 0 {
                    row("Balance Amount", Fmt.money(b.albumAmount) +
                        (b.albumDeliveryDate.map { " • \(Fmt.date($0))" } ?? ""))
                }
                Divider()
                ForEach(b.payments.sorted { $0.date < $1.date }) { p in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(Fmt.money(p.amount)).bold()
                            Text(Fmt.date(p.date) + (p.note.isEmpty ? "" : " • \(p.note)"))
                                .font(.montserrat(12)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            var copy = b
                            copy.payments.removeAll { $0.id == p.id }
                            store.save(copy)
                        } label: { Image(systemName: "minus.circle") }
                    }
                }
                HStack {
                    TextField("Amount", value: $newPaymentAmount, format: .number)
                    #if os(iOS)
                        .keyboardType(.decimalPad)
                    #endif
                    TextField("Note (advance...)", text: $newPaymentNote)
                    Button("Add") {
                        guard newPaymentAmount > 0 else { return }
                        var copy = b
                        copy.payments.append(Payment(date: Date(), amount: newPaymentAmount, note: newPaymentNote))
                        store.save(copy)
                        newPaymentAmount = 0; newPaymentNote = ""
                    }
                    .bold()
                }
            }
        }
    }

    /// Per-client private expenses (v2.3): add/delete/total/net profit.
    /// Private — never in share message or PDF.
    private func expensesCard(_ b: Booking) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("Client Expenses").font(.montserrat(17, weight: .semibold))
                    ChipView(text: "Private")
                }
                Text("Idhu unga paarvaikku mattum — client message / PDF-la varadhu.")
                    .font(.montserrat(12)).foregroundStyle(.secondary)
                if b.expenses.isEmpty {
                    Text("Indha client-ku expenses innum illa.")
                        .font(.montserrat(15)).foregroundStyle(.secondary)
                } else {
                    ForEach(b.expenses.sorted { $0.date < $1.date }) { e in
                        HStack {
                            Text("\(Fmt.date(e.date))  \(e.title)")
                                .font(.montserrat(15))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(Fmt.money(e.amount))
                                .font(.montserrat(15))
                            Button(role: .destructive) {
                                var copy = b
                                copy.expenses.removeAll { $0.id == e.id }
                                store.save(copy)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(Color(
                                        red: 1.0, green: 0.54, blue: 0.50))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Delete expense")
                        }
                    }
                }
                Divider()
                row("Total Expenses", Fmt.money(b.expenseTotal))
                row("Net Profit (Total - Expenses)",
                    Fmt.money(b.netProfit))
                HStack {
                    TextField("Expense (album print, travel...)",
                              text: $newExpenseTitle)
                    TextField("Amount", value: $newExpenseAmount,
                              format: .number)
                        .frame(width: 90)
                    #if os(iOS)
                        .keyboardType(.decimalPad)
                    #endif
                    Button("Add") {
                        let title = newExpenseTitle
                            .trimmingCharacters(in: .whitespaces)
                        guard !title.isEmpty, newExpenseAmount > 0
                        else { return }
                        var copy = b
                        copy.expenses.append(Expense(
                            date: Date(), title: title,
                            amount: newExpenseAmount))
                        store.save(copy)
                        newExpenseTitle = ""; newExpenseAmount = 0
                    }
                    .bold()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func driveCard(_ b: Booking) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Google Drive").font(.montserrat(17, weight: .semibold))
                TextField("Paste Drive link (auto-saves)", text: Binding(
                    get: { b.driveLink },
                    set: { var copy = b; copy.driveLink = $0; store.save(copy) }))
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                if let url = URL(string: b.driveLink), b.driveLink.hasPrefix("http") {
                    Button { openURL(url) } label: {
                        Label("Open Drive Link", systemImage: "link")
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    /// PDF photos (max 3) via PhotosPicker; files copied into
    /// Application Support/photos/<bookingID>/, paths stored on booking.
    private func photosCard(_ b: Booking) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("PDF Photos").font(.montserrat(17, weight: .semibold))
                Text("Client PDF-la varum photos (max 3). Illana grey design placeholder varum.")
                    .font(.montserrat(15)).foregroundStyle(.secondary)
                if !b.photos.isEmpty {
                    HStack(spacing: 10) {
                        ForEach(b.photos, id: \.self) { path in
                            ZStack(alignment: .topTrailing) {
                                if let img = platformImage(atPath: path) {
                                    img.resizable().scaledToFill()
                                        .frame(width: 84, height: 84)
                                        .clipped()
                                        .overlay(Rectangle().stroke(
                                            Color.silver.opacity(0.40)))
                                } else {
                                    Rectangle()
                                        .fill(Color.white.opacity(0.08))
                                        .frame(width: 84, height: 84)
                                        .overlay(Image(systemName: "photo")
                                            .foregroundStyle(.secondary))
                                }
                                Button {
                                    try? FileManager.default
                                        .removeItem(atPath: path)
                                    var copy = b
                                    copy.photos.removeAll { $0 == path }
                                    store.save(copy)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.white)
                                        .background(Circle().fill(
                                            Color.black.opacity(0.6)))
                                }
                                .buttonStyle(.plain)
                                .padding(4)
                            }
                        }
                    }
                }
                if b.photos.count < 3 {
                    PhotosPicker(
                        selection: $pickerItems,
                        maxSelectionCount: 3 - b.photos.count,
                        matching: .images) {
                        Label("Add Photos for PDF",
                              systemImage: "photo.badge.plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .onChange(of: pickerItems) { _, items in
                        guard !items.isEmpty else { return }
                        savePickedPhotos(items, for: b)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func savePickedPhotos(_ items: [PhotosPickerItem],
                                  for b: Booking) {
        Task {
            var savedPaths: [String] = []
            let base = FileManager.default.urls(
                for: .applicationSupportDirectory, in: .userDomainMask)[0]
            let dir = base.appendingPathComponent(
                "photos/\(b.id.uuidString)", isDirectory: true)
            try? FileManager.default.createDirectory(
                at: dir, withIntermediateDirectories: true)
            for (i, item) in items.enumerated() {
                guard b.photos.count + savedPaths.count < 3 else { break }
                if let data = try? await item.loadTransferable(
                    type: Data.self), !data.isEmpty {
                    let name = "photo-\(Int(Date().timeIntervalSince1970))-\(i).jpg"
                    let url = dir.appendingPathComponent(name)
                    do {
                        try data.write(to: url, options: .atomic)
                        savedPaths.append(url.path)
                    } catch { /* skip unreadable photo */ }
                }
            }
            let paths = savedPaths
            await MainActor.run {
                pickerItems = []
                guard !paths.isEmpty,
                      let current = store.booking(id: b.id) else { return }
                var copy = current
                copy.photos = Array((copy.photos + paths).prefix(3))
                store.save(copy)
            }
        }
    }

    private func shareCard(_ b: Booking) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Send to Client").font(.montserrat(17, weight: .semibold))
                ShareLink(item: SharePack.text(
                            for: b, instagramLink: store.instagramLink,
                            studioLink: store.studioLink)) {
                    Label("Share Details (text)", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(Color.silver)
                    .foregroundStyle(Color.onSilver)
                HStack {
                    Button {
                        if let url = SharePack.smsURL(
                            for: b, instagramLink: store.instagramLink,
                            studioLink: store.studioLink) { openURL(url) }
                    } label: { Label("SMS", systemImage: "message").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered)
                    Button {
                        if let url = SharePack.whatsAppURL(
                            for: b, instagramLink: store.instagramLink,
                            studioLink: store.studioLink) { openURL(url) }
                    } label: { Label("WhatsApp", systemImage: "phone.bubble").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered)
                }
                Button {
                    pdfURL = SharePack.pdfFile(
                            for: b, instagramLink: store.instagramLink,
                            studioLink: store.studioLink)
                } label: {
                    Label("Create PDF Invoice", systemImage: "doc.richtext").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                if let pdfURL {
                    ShareLink(item: pdfURL) {
                        Label("Share PDF", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                    Button("Quotation PDF") {
                        pdfURL = renderPDF(QuotationView(
                            booking: b, phone: store.businessPhone,
                            instagramLink: store.instagramLink),
                            name: "GREYFRAME-quotation.pdf")
                    }
                    Button("INVOICE PDF") {
                        pdfURL = renderPDF(TrueInvoiceView(
                            booking: b, phone: store.businessPhone,
                            address: store.businessAddress,
                            instagramLink: store.instagramLink),
                            name: "GREYFRAME-invoice.pdf")
                    }
                    .buttonStyle(.bordered)
                }
                Button {
                    store.syncToAppleCalendar(only: b) { calendarMsg = $0 }
                } label: {
                    Label("Add to Apple Calendar", systemImage: "calendar.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                if !calendarMsg.isEmpty {
                    Text(calendarMsg).font(.montserrat(13)).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func teamCard(_ b: Booking) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 6) {
                Text("Team Booked").font(.montserrat(17, weight: .semibold))
                if b.teamByRole.isEmpty {
                    Text("No team members added.")
                } else {
                    ForEach(b.teamByRole, id: \.role) { group in
                        Text("\(group.role): \(group.names.joined(separator: ", "))")
                    }
                }
                Text(b.shareTeamWithClient
                     ? "Team names WILL be sent to the client."
                     : "Team names are private — not sent to the client.")
                    .font(.montserrat(13)).foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack { Text(label).foregroundStyle(.secondary); Spacer(); Text(value).bold() }
    }
}
