import SwiftUI
import CoreGraphics

enum SharePack {
    /// Client message. Instagram / Studio links (Settings) go at the
    /// very bottom, only when set. Private expenses never appear here.
    static func text(for b: Booking, whatsAppBold: Bool = false,
                     instagramLink: String = "",
                     studioLink: String = "") -> String {
        var lines: [String] = []
        lines.append("Vanakkam")
        lines.append("GREYFRAME.in")
        lines.append("")
        lines.append(whatsAppBold ? "*Booking Details*" : "Booking Details")
        lines.append("Client: \(b.clientName)")
        lines.append("Booking Date: \(Fmt.date(b.bookingDate))")
        lines.append("Event: \(b.eventType) — \(Fmt.date(b.eventDate))")
        if !b.venue.isEmpty { lines.append("Venue: \(b.venue)") }
        lines.append("Package: \(b.packageName)")
        lines.append("Total Amount: \(Fmt.money(b.totalAmount))")
        lines.append("Advance Amount: \(Fmt.money(b.paidTotal))")
        lines.append("Balance: \(Fmt.money(b.balance))")
        if b.functionDateAmount > 0 {
            lines.append("Function Day Payment: \(Fmt.money(b.functionDateAmount))")
        }
        if b.albumAmount > 0 {
            lines.append("Balance Amount: \(Fmt.money(b.albumAmount))")
        }
        lines.append("Booking Status: \(b.status.rawValue)")
        if b.shareTeamWithClient && !b.teamByRole.isEmpty {
            lines.append("Team:")
            for group in b.teamByRole {
                lines.append("\(group.role): \(group.names.joined(separator: ", "))")
            }
        }
        if b.driveLink.isEmpty {
            lines.append("Drive link will be shared once photos are ready.")
        } else {
            lines.append("Drive Link: \(b.driveLink)")
        }
        lines.append("Thank you! — GREYFRAME.in")
        let insta = instagramLink.trimmingCharacters(in: .whitespaces)
        let studio = studioLink.trimmingCharacters(in: .whitespaces)
        if !insta.isEmpty { lines.append("Instagram: \(insta)") }
        if !studio.isEmpty { lines.append("Studio: \(studio)") }
        return lines.joined(separator: "\n")
    }

    static func smsURL(for b: Booking, instagramLink: String = "",
                       studioLink: String = "") -> URL? {
        let body = text(for: b, instagramLink: instagramLink,
                        studioLink: studioLink).addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "sms:\(b.phone.filter { !$0.isWhitespace })?&body=\(body)")
    }

    static func whatsAppURL(for b: Booking, instagramLink: String = "",
                            studioLink: String = "") -> URL? {
        var digits = b.phone.filter { $0.isNumber }
        if digits.count == 10 { digits = "91" + digits }
        let body = text(for: b, whatsAppBold: true,
                        instagramLink: instagramLink,
                        studioLink: studioLink).addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "https://wa.me/\(digits)?text=\(body)")
    }

    @MainActor
    static func pdfFile(for b: Booking, instagramLink: String = "",
                        studioLink: String = "") -> URL? {
        let page = CGSize(width: 595, height: 842) // A4 points
        let renderer = ImageRenderer(content: InvoiceView(
            booking: b, instagramLink: instagramLink,
            studioLink: studioLink).frame(width: page.width, height: page.height))
        renderer.scale = 2
        guard let image = renderer.cgImage else { return nil }
        var mediaBox = CGRect(origin: .zero, size: page)
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return nil }
        ctx.beginPDFPage(nil)
        ctx.draw(image, in: mediaBox)
        ctx.endPDFPage()
        ctx.closePDF()
        let name = "GREYFRAME-\(b.clientName.replacingOccurrences(of: " ", with: "-"))-invoice.pdf"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do { try data.write(to: url, options: .atomic) } catch { return nil }
        return url
    }
}

/// Premium A4 client PDF page (mirror of Android SharePack.makePdf):
/// dark header + white logo, serif Booking Details, photo strip
/// (picked photos, else grey gradient placeholder), payment summary,
/// team only when sharing is ON, drive link, dark footer.
struct InvoiceView: View {
    var booking: Booking
    var instagramLink: String = ""
    var studioLink: String = ""

    private let ink = Color(red: 0.09, green: 0.10, blue: 0.12)
    private let greyText = Color(red: 0.36, green: 0.38, blue: 0.42)
    private let silver = Color(red: 0.59, green: 0.62, blue: 0.67)
    private let hairline = Color(red: 0.80, green: 0.82, blue: 0.85)

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(spacing: 0) {
                Group {
                Text(booking.clientName.isEmpty
                    ? "Vanakkam" : "Vanakkam, \(booking.clientName)")
                    .font(.montserrat(15, italic: true))
                    .foregroundStyle(greyText)
                    .padding(.top, 26)
                Text("Booking Details")
                    .font(.montserrat(38))
                    .foregroundStyle(ink)
                    .padding(.top, 10)
                Rectangle().fill(silver)
                    .frame(width: 104, height: 1.5)
                    .padding(.top, 14)
                photoStrip
                    .padding(.top, 22)
                sectionTitle("Event Details").padding(.top, 26)
                row("Client", booking.clientName, bold: true)
                if !booking.phone.isEmpty { row("Phone", booking.phone) }
                row("Booking Date", Fmt.date(booking.bookingDate))
                }
                Group {
                row("Event",
                    "\(booking.eventType) — \(Fmt.date(booking.eventDate))")
                if !booking.venue.isEmpty { row("Venue", booking.venue) }
                if !booking.packageName.isEmpty {
                    row("Package", booking.packageName)
                }
                sectionTitle("Payment Summary").padding(.top, 20)
                row("Total Amount", Fmt.money(booking.totalAmount), bold: true)
                row("Advance Amount", Fmt.money(booking.paidTotal))
                row("Balance", Fmt.money(booking.balance), bold: true)
                if booking.functionDateAmount > 0 {
                    row("Function Day Payment",
                        Fmt.money(booking.functionDateAmount))
                }
                }
                Group {
                if booking.albumAmount > 0 {
                    row("Balance Amount",
                        Fmt.money(booking.albumAmount)
                        + (booking.albumDeliveryDate.map {
                            "  (\(Fmt.date($0)))" } ?? ""))
                }
                row("Booking Status", booking.status.rawValue)
                if booking.shareTeamWithClient && !booking.teamByRole.isEmpty {
                    sectionTitle("Team").padding(.top, 20)
                    ForEach(booking.teamByRole, id: \.role) { group in
                        row(group.role, group.names.joined(separator: ", "))
                    }
                }
                sectionTitle("Photos").padding(.top, 20)
                if booking.driveLink.isEmpty {
                    Text("Drive link will be shared once photos are ready.")
                        .font(.montserrat(13, italic: true))
                        .foregroundStyle(ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                } else {
                    row("Drive Link", booking.driveLink)
                }
                Spacer(minLength: 12)
                linkLines
                }
            }
            .padding(.horizontal, 42)
            footer
        }
        .frame(width: 595, height: 842)
        .background(Color.white)
        .foregroundStyle(ink)
    }

    /// Instagram / Studio links above the footer, only when set in
    /// Settings (mirror of Android SharePack PDF). No expenses here.
    private var linkLines: some View {
        let insta = instagramLink.trimmingCharacters(in: .whitespaces)
        let studio = studioLink.trimmingCharacters(in: .whitespaces)
        return Group {
        if !insta.isEmpty || !studio.isEmpty {
            VStack(spacing: 4) {
                if !studio.isEmpty {
                    Text("Studio: \(studio)")
                        .font(.montserrat(11)).foregroundStyle(greyText)
                }
                if !insta.isEmpty {
                    Text("Instagram: \(insta)")
                        .font(.montserrat(11)).foregroundStyle(greyText)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 14)
        }
        }
    }

    private var header: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.04, green: 0.04, blue: 0.05),
                         Color(red: 0.14, green: 0.15, blue: 0.17),
                         Color(red: 0.07, green: 0.07, blue: 0.09),
                         Color(red: 0.20, green: 0.22, blue: 0.25)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            LinearGradient(
                colors: [.clear, Color.white.opacity(0.18), .clear],
                startPoint: .bottomLeading, endPoint: .topTrailing)
            Rectangle()
                .stroke(silver.opacity(0.5), lineWidth: 1)
                .padding(.horizontal, 20).padding(.vertical, 14)
            VStack(spacing: 8) {
                Image("Logo")
                    .resizable().scaledToFit()
                    .frame(width: 270, height: 44)
                Text("PHOTOGRAPHY  ·  TUTICORIN")
                    .font(.montserrat(10)).tracking(4)
                    .foregroundStyle(silver)
            }
        }
        .frame(height: 118)
        .overlay(alignment: .bottom) {
            Rectangle().fill(silver).frame(height: 2)
        }
    }

    private var footer: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.04, green: 0.04, blue: 0.05),
                         Color(red: 0.15, green: 0.16, blue: 0.18),
                         Color(red: 0.05, green: 0.06, blue: 0.07)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            Rectangle()
                .stroke(silver.opacity(0.45), lineWidth: 1)
                .padding(.horizontal, 16).padding(.vertical, 10)
            VStack(spacing: 6) {
                Text("Thank you for choosing GREYFRAME.in")
                    .font(.montserrat(16))
                    .foregroundStyle(.white)
                Text("WE CAN'T WAIT TO CELEBRATE WITH YOU")
                    .font(.montserrat(8)).tracking(3)
                    .foregroundStyle(silver)
            }
        }
        .frame(height: 72)
    }

    private var photoStrip: some View {
        let images = booking.photos.prefix(3).compactMap {
            platformImage(atPath: $0)
        }
        return Group {
            if images.isEmpty {
                ZStack {
                    LinearGradient(
                        colors: [Color(red: 0.14, green: 0.15, blue: 0.17),
                                 Color(red: 0.35, green: 0.37, blue: 0.42),
                                 Color(red: 0.11, green: 0.12, blue: 0.14),
                                 Color(red: 0.25, green: 0.27, blue: 0.31)],
                        startPoint: .topLeading, endPoint: .bottomTrailing)
                    cornerMarks
                    VStack(spacing: 6) {
                        Text("GREYFRAME.in")
                            .font(.montserrat(20))
                            .foregroundStyle(.white)
                        Text("Your photos will appear here")
                            .font(.montserrat(12, italic: true))
                            .foregroundStyle(hairline)
                    }
                }
                .frame(height: 128)
            } else {
                HStack(spacing: 8) {
                    ForEach(Array(images.enumerated()), id: \.offset) { _, img in
                        img.resizable().scaledToFill()
                            .frame(maxWidth: .infinity)
                            .frame(height: 128)
                            .clipped()
                            .overlay(Rectangle().stroke(hairline))
                    }
                }
                .frame(height: 128)
            }
        }
    }

    /// Camera-frame corner marks over the placeholder strip.
    private var cornerMarks: some View {
        VStack {
            HStack {
                cornerMark(flipX: false, flipY: false)
                Spacer()
                cornerMark(flipX: true, flipY: false)
            }
            Spacer()
            HStack {
                cornerMark(flipX: false, flipY: true)
                Spacer()
                cornerMark(flipX: true, flipY: true)
            }
        }
        .padding(16)
    }

    private func cornerMark(flipX: Bool, flipY: Bool) -> some View {
        Path { path in
            let cx: CGFloat = flipX ? 26 : 0
            let cy: CGFloat = flipY ? 26 : 0
            path.move(to: CGPoint(x: flipX ? 0 : 26, y: cy))
            path.addLine(to: CGPoint(x: cx, y: cy))
            path.addLine(to: CGPoint(x: cx, y: flipY ? 0 : 26))
        }
        .stroke(Color.white.opacity(0.8), lineWidth: 2)
        .frame(width: 26, height: 26)
    }

    private func sectionTitle(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.montserrat(11, weight: .bold)).tracking(3)
                .foregroundStyle(greyText)
            Rectangle().fill(hairline).frame(height: 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 10)
    }

    private func row(_ label: String, _ value: String,
                     bold: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text(label)
                .font(.montserrat(13)).foregroundStyle(greyText)
            Spacer()
            Text(value)
                .font(.montserrat(14, weight: bold ? .bold : .regular))
                .foregroundStyle(ink)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 3.5)
    }
}
