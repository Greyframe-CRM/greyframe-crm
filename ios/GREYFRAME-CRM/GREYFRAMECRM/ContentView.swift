import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var store: Store
    @State private var tab = 0
    @State private var bubble: String? = nil
    private let tabs: [(String, String)] = [
        ("Today", "house"), ("Bookings", "list.bullet.rectangle"),
        ("Calendar", "calendar"), ("Enquiries", "bubble.left"),
        ("Production", "film"), ("More", "ellipsis")]
    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                case 1: BookingsView()
                case 2: CalendarView()
                case 3: EnquiriesView()
                case 4: ProductionView()
                case 5: MoreView()
                default: TodayView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(spacing: 6) {
                if let bubble {
                    Text(bubble).font(.montserrat(11, weight: .semibold))
                        .foregroundStyle(Color.onSilver)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Color.silverSoft).clipShape(Capsule())
                        .transition(.opacity)
                }
                HStack(spacing: 2) {
                    ForEach(Array(tabs.enumerated()), id: \.offset) { i, item in
                        Button {
                            tab = i
                            withAnimation(.easeOut(duration: 0.2)) { bubble = item.0 }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                                withAnimation { if bubble == item.0 { bubble = nil } }
                            }
                        } label: {
                            VStack(spacing: 2) {
                                ZStack(alignment: .topTrailing) {
                                    Image(systemName: item.1)
                                        .font(.system(size: 17, weight: .regular))
                                    if badge(i) {
                                        Circle().fill(Color.silverSoft)
                                            .frame(width: 7, height: 7)
                                            .offset(x: 6, y: -3)
                                    }
                                }
                                Text(item.0).font(.montserrat(8))
                                    .lineLimit(1).minimumScaleFactor(0.8)
                            }
                            .foregroundStyle(tab == i ? Color.onSilver : Color.silver)
                            .frame(maxWidth: .infinity).padding(.vertical, 7)
                            .background(tab == i ? Color.silverSoft : Color.clear)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(6)
                .background(Color.black.opacity(0.72))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.16)))
                .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
            }
            .padding(.horizontal, 16).padding(.bottom, 8)
        }
        .tint(Color.silver)
    }
    private func badge(_ i: Int) -> Bool {
        if i == 3 { return store.bookings.contains { $0.status == .enquiry || $0.status == .quoted } }
        if i == 5 { return store.pendingChanges > 0 || store.exposingDot || store.albumDot }
        return false
    }
}

func dayDiff(_ from: Date, _ to: Date) -> Int {
    let cal = Calendar.current
    return cal.dateComponents([.day], from: cal.startOfDay(for: from),
                              to: cal.startOfDay(for: to)).day ?? 0
}

struct TodoItem: Identifiable {
    var id = UUID()
    var booking: Booking?
    var task: String
    var priority: Int
    var kind: String = "booking" // booking / exposing / album
    var title: String = ""
    var subtitle: String = ""
    var date: Date = Date()
    var amountText: String = ""
    var sortDate: Date { booking?.eventDate ?? date }
}

enum TodayRoute: Hashable {
    case booking(UUID)
    case exposing
    case album
}

func buildTodos(_ store: Store) -> [TodoItem] {
    let now = Date()
    var todos: [TodoItem] = []
    for b in store.bookings {
        let d = dayDiff(now, b.eventDate)
        switch b.status {
        case .enquiry, .quoted:
            let followDue = b.followUpDate.map { dayDiff(now, $0) <= 0 } ?? (0...14).contains(d)
            if followDue {
                todos.append(TodoItem(booking: b, task: b.status == .quoted
                    ? "Follow up the quotation" : "Follow up this enquiry", priority: 3))
            }
            if d == 0 {
                todos.append(TodoItem(booking: b,
                    task: "Event is today — confirm the booking", priority: 0))
            }
        case .confirmed:
            if d == 0 {
                todos.append(TodoItem(booking: b,
                    task: "Shoot today — prep gear and reach the venue", priority: 0))
            } else if d == 1 {
                todos.append(TodoItem(booking: b,
                    task: "Shoot tomorrow — confirm team and venue", priority: 1))
            } else if (2...3).contains(d) {
                todos.append(TodoItem(booking: b,
                    task: "Shoot in \(d) days — confirm team", priority: 2))
            } else if d < 0 {
                todos.append(TodoItem(booking: b,
                    task: "Shoot date passed — mark Shoot Done", priority: 1))
            }
            if b.paidTotal <= 0 && b.totalAmount > 0 && d >= 0 {
                todos.append(TodoItem(booking: b,
                    task: "Collect the advance amount", priority: 2))
            }
            if d <= 0 && b.functionDateAmount > 0 && b.balance > 0 {
                todos.append(TodoItem(booking: b, task:
                    "Collect function day payment \(Fmt.money(b.functionDateAmount))",
                    priority: 1))
            }
        case .shootDone, .editing, .album:
            if let next = b.effectiveChecklist.first(where: { !$0.done }) {
                let task: String
                switch next.title {
                case "Collect team files":
                    task = "Collect everyone's files for the \(b.eventType.lowercased())"
                case "Share photos for album selection":
                    task = "Share the photos for album selection"
                default:
                    task = next.title
                }
                todos.append(TodoItem(booking: b, task: task, priority: 2))
            }
            if b.driveLink.isEmpty && b.status != .shootDone {
                todos.append(TodoItem(booking: b,
                    task: "Add the Drive link for photo sharing", priority: 3))
            }
        case .delivered:
            break
        }
        if b.status != .delivered && b.status != .enquiry && b.status != .quoted,
           b.balance > 0, let bd = b.albumDeliveryDate, dayDiff(now, bd) <= 0 {
            todos.append(TodoItem(booking: b, task:
                "Collect balance amount \(Fmt.money(b.balance))", priority: 1))
        }
    }
    // Exposing: upcoming shoots + unpaid past work
    for e in store.exposing {
        let d = dayDiff(now, e.date)
        if d == 0 {
            todos.append(TodoItem(
                booking: nil,
                task: "Exposing shoot today — \(e.category)", priority: 0,
                kind: "exposing", title: e.name, subtitle: e.category,
                date: e.date,
                amountText: e.pending > 0
                    ? "Pending \(Fmt.money(e.pending))" : ""))
        } else if d == 1 {
            todos.append(TodoItem(
                booking: nil,
                task: "Exposing shoot tomorrow — \(e.category)", priority: 1,
                kind: "exposing", title: e.name, subtitle: e.category,
                date: e.date,
                amountText: e.pending > 0
                    ? "Pending \(Fmt.money(e.pending))" : ""))
        } else if !e.paid && e.pending > 0 && d < 0 {
            todos.append(TodoItem(
                booking: nil,
                task: "Collect exposing payment \(Fmt.money(e.pending))",
                priority: 2, kind: "exposing", title: e.name,
                subtitle: e.category, date: e.date, amountText: "Not Paid"))
        }
    }
    // Album editing: unpaid work (oldest first, max 5)
    for a in store.albumEditing
        .filter({ !$0.paid && $0.pending > 0 })
        .sorted(by: { $0.date < $1.date }).prefix(5) {
        todos.append(TodoItem(
            booking: nil,
            task: "Collect album editing payment \(Fmt.money(a.pending))",
            priority: 3, kind: "album",
            title: a.person.isEmpty ? a.functionName : a.person,
            subtitle: a.functionName, date: a.date, amountText: "Not Paid"))
    }
    return todos.sorted {
        ($0.priority, $0.sortDate) < ($1.priority, $1.sortDate)
    }
}

struct TopBar: View {
    @Binding var adding: Bool
    var body: some View {
        HStack {
            LogoHeader()
            Spacer()
            Button { adding = true } label: {
                Image(systemName: "plus")
                    .font(.montserrat(17, weight: .semibold)).foregroundStyle(Color.onSilver)
                    .frame(width: 44, height: 44)
                    .background(LinearGradient(
                        colors: [Color.silverSoft, Color.silver],
                        startPoint: .top, endPoint: .bottom))
            }
        }
    }
}

struct BookingRow: View {
    var booking: Booking
    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(booking.clientName.isEmpty ? "Unnamed Client" : booking.clientName)
                        .font(.montserrat(20, weight: .semibold))
                    Spacer()
                    ChipView(text: booking.status.rawValue, accent: true)
                }
                Text("\(booking.eventType) • \(Fmt.date(booking.eventDate))" +
                     (booking.venue.isEmpty ? "" : " • \(booking.venue)"))
                    .font(.montserrat(15)).foregroundStyle(.secondary)
                HStack {
                    Text("Total \(Fmt.money(booking.totalAmount))")
                    Spacer()
                    Text("Balance \(Fmt.money(booking.balance))").bold()
                }
                .font(.montserrat(15))
                if [.shootDone, .editing, .album].contains(booking.status) {
                    Text("Checklist \(booking.checklistDone)/\(booking.effectiveChecklist.count)")
                        .font(.montserrat(12)).foregroundStyle(Color.silverSoft)
                }
            }
        }
    }
}

struct TodayView: View {
    @EnvironmentObject var store: Store
    @State private var adding = false
    @State private var pill = "All"
    var body: some View {
        let now = Date()
        let hour = Calendar.current.component(.hour, from: now)
        let greeting = hour < 12 ? "Good morning"
            : (hour < 17 ? "Good afternoon" : "Good evening")
        let allTodos = buildTodos(store)
        // Android v3.1.6: All = Own+Exposing, Album separate pill.
        // Current date first, upcoming next, previous below.
        let todos = allTodos.filter {
            pill == "All" ? $0.kind != "album"
            : pill == "Own" ? $0.kind == "booking"
            : pill == "Exposing" ? $0.kind == "exposing"
            : $0.kind == "album"
        }.sorted {
            let da = dayDiff(now, $0.sortDate), db = dayDiff(now, $1.sortDate)
            let ga = da == 0 ? 0 : (da > 0 ? 1 : 2)
            let gb = db == 0 ? 0 : (db > 0 ? 1 : 2)
            if ga != gb { return ga < gb }
            if ga == 2 { return $0.sortDate > $1.sortDate }
            return ($0.priority, $0.sortDate) < ($1.priority, $1.sortDate)
        }
        let shootsToday = store.bookings.filter {
            dayDiff(now, $0.eventDate) == 0 &&
            ![.delivered, .enquiry, .quoted].contains($0.status) }
        let toCollect = store.bookings
            .filter { $0.status != .enquiry && $0.status != .quoted }
            .reduce(0) { $0 + $1.balance }
            + store.exposingPendingTotal + store.albumPendingTotal
        return NavigationStack {
            ZStack {
                GlassBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        TopBar(adding: $adding)
                        Eyebrow(text: now.formatted(
                            .dateTime.weekday(.wide).day().month(.wide).year()))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(greeting + (store.ownerName.isEmpty ? "." : ","))
                                .font(.montserrat(42))
                            if !store.ownerName.isEmpty {
                                Text(store.ownerName + ".")
                                    .font(.montserrat(42, italic: true))
                                    .foregroundStyle(Color.silverSoft)
                            }
                        }
                        Text("\(shootsToday.isEmpty ? "No shoot today" : "\(shootsToday.count) shoot(s) today"), \(todos.count) thing(s) need you, and \(Fmt.money(toCollect)) is still to collect.")
                            .font(.montserrat(20, weight: .semibold))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 12) {
                            NavigationLink {
                                ExposingView()
                            } label: {
                                GlassCard {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 8) {
                                            Text("Exposing")
                                                .font(.montserrat(20, weight: .semibold))
                                            DotBadgeView(show: store.exposingDot)
                                        }
                                        Text("Pending \(Fmt.money(store.exposingPendingTotal))")
                                            .font(.montserrat(15))
                                            .foregroundStyle(Color.silverSoft)
                                        Text("\(store.exposing.filter { !$0.paid }.count) not paid")
                                            .font(.montserrat(12))
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .buttonStyle(.plain)
                            NavigationLink {
                                AlbumView()
                            } label: {
                                GlassCard {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 8) {
                                            Text("Album Editing")
                                                .font(.montserrat(20, weight: .semibold))
                                            DotBadgeView(show: store.albumDot)
                                        }
                                        Text("Pending \(Fmt.money(store.albumPendingTotal))")
                                            .font(.montserrat(15))
                                            .foregroundStyle(Color.silverSoft)
                                        Text("\(store.albumEditing.filter { !$0.paid }.count) not paid")
                                            .font(.montserrat(12))
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(["All", "Own", "Exposing", "Album"], id: \.self) { name in
                                    Button(name) { pill = name }
                                        .font(.montserrat(13, weight: .semibold))
                                        .foregroundStyle(pill == name ? Color.onSilver : Color.silver)
                                        .padding(.horizontal, 18).padding(.vertical, 9)
                                        .background(pill == name ? Color.silverSoft : Color.black.opacity(0.45))
                                        .clipShape(Capsule())
                                        .overlay(Capsule().stroke(Color.silver.opacity(0.35)))
                                }
                            }
                        }
                        GlassCard {
                            HStack {
                                Text("To do").font(.montserrat(28, weight: .semibold))
                                Spacer()
                                Text("\(todos.count) waiting")
                                    .font(.montserrat(15)).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if todos.isEmpty {
                            Text("All clear. Nothing waiting on you.")
                                .font(.montserrat(17, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        ForEach(todos) { todo in
                            todoCard(todo)
                        }
                    }
                    .padding()
                }
            }
            .navigationBarHidden(true)
            .navigationDestination(for: TodayRoute.self) { route in
                switch route {
                case .booking(let id):
                    BookingDetailView(bookingID: id)
                case .exposing:
                    ExposingView()
                case .album:
                    AlbumView()
                }
            }
            .sheet(isPresented: $adding) {
                BookingFormView(booking: Booking(
                    shareTeamWithClient: store.defaultShareTeam))
            }
        }
    }

    /// Whole card taps through to the booking / module; inner buttons
    /// (Checklist / Open) keep their own actions via the background link.
    @ViewBuilder
    private func todoCard(_ todo: TodoItem) -> some View {
        let route: TodayRoute = todo.kind == "exposing" ? .exposing
            : (todo.kind == "album" ? .album
                : .booking(todo.booking?.id ?? UUID()))
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Text((todo.booking?.clientName ?? todo.title)
                    .isEmpty ? "(No name)"
                    : (todo.booking?.clientName ?? todo.title).uppercased())
                    .font(.montserrat(17, weight: .semibold))
                    .tracking(1)
                Text(todo.task).foregroundStyle(Color.silverSoft)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if let b = todo.booking {
                            ChipView(text: b.eventType)
                            ChipView(text: b.eventDate.formatted(
                                .dateTime.weekday(.abbreviated).day()
                                    .month(.abbreviated)))
                            if !b.venue.isEmpty { ChipView(text: b.venue) }
                            ChipView(text: b.status.rawValue, accent: true)
                            if b.balance > 0 {
                                ChipView(text: "Balance \(Fmt.money(b.balance))")
                            }
                        } else {
                            ChipView(text: todo.kind == "exposing"
                                ? "Exposing" : "Album Editing")
                            if !todo.subtitle.isEmpty {
                                ChipView(text: todo.subtitle)
                            }
                            ChipView(text: todo.date.formatted(
                                .dateTime.weekday(.abbreviated).day()
                                    .month(.abbreviated)))
                            if !todo.amountText.isEmpty {
                                ChipView(text: todo.amountText)
                            }
                        }
                    }
                }
                HStack(spacing: 10) {
                    if let b = todo.booking {
                        NavigationLink {
                            ChecklistView(bookingID: b.id)
                        } label: {
                            Text("CHECKLIST").tracking(2)
                                .font(.montserrat(12, weight: .bold))
                                .foregroundStyle(Color.onSilver)
                                .padding(.horizontal, 18).padding(.vertical, 12)
                                .background(Color.silver)
                        }
                        NavigationLink(value: TodayRoute.booking(b.id)) {
                            Text("OPEN").tracking(2).font(.montserrat(12))
                                .padding(.horizontal, 18).padding(.vertical, 12)
                                .overlay(Rectangle().stroke(
                                    Color.silver.opacity(0.40)))
                        }
                        .buttonStyle(.plain)
                    } else {
                        NavigationLink(value: route) {
                            Text("OPEN").tracking(2)
                                .font(.montserrat(12, weight: .bold))
                                .foregroundStyle(Color.onSilver)
                                .padding(.horizontal, 18).padding(.vertical, 12)
                                .background(Color.silver)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            NavigationLink(value: route) { Color.clear }
                .buttonStyle(.plain)
                .opacity(0)
        )
    }
}

struct ChecklistView: View {
    @EnvironmentObject var store: Store
    var bookingID: UUID
    @State private var newItem = ""
    var body: some View {
        ZStack {
            GlassBackground()
            if let b = store.booking(id: bookingID) {
                let items = b.effectiveChecklist
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Eyebrow(text: "\(b.eventType) · \(Fmt.date(b.eventDate))")
                        Text("Checklist").font(.montserrat(34))
                        Text(b.clientName)
                            .font(.montserrat(20, italic: true))
                            .foregroundStyle(Color.silverSoft)
                        Text("\(b.checklistDone) of \(items.count) done")
                            .font(.montserrat(12)).foregroundStyle(.secondary)
                        ProgressView(value: items.isEmpty ? 0
                            : Double(b.checklistDone) / Double(items.count))
                            .tint(Color.silver)
                        GlassCard {
                            VStack(spacing: 0) {
                                ForEach(Array(items.enumerated()),
                                        id: \.element.id) { idx, item in
                                    HStack {
                                        Button {
                                            var updated = items
                                            updated[idx].done.toggle()
                                            var copy = b
                                            copy.checklist = updated
                                            store.save(copy)
                                        } label: {
                                            Image(systemName: item.done
                                                ? "checkmark.square.fill" : "square")
                                                .foregroundStyle(item.done
                                                    ? Color.silver : .secondary)
                                        }
                                        Text(item.title)
                                            .strikethrough(item.done)
                                            .foregroundStyle(item.done
                                                ? .secondary : .primary)
                                        Spacer()
                                        Button {
                                            var copy = b
                                            copy.checklist = items.enumerated()
                                                .filter { $0.offset != idx }
                                                .map { $0.element }
                                            store.save(copy)
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.montserrat(12))
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .padding(.vertical, 8)
                                    if idx < items.count - 1 { Divider() }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        HStack {
                            TextField("Add checklist item", text: $newItem)
                                .textFieldStyle(.roundedBorder)
                            Button("ADD") {
                                let clean = newItem
                                    .trimmingCharacters(in: .whitespaces)
                                guard !clean.isEmpty else { return }
                                var copy = b
                                copy.checklist = items + [ChecklistItem(
                                    title: clean, custom: true)]
                                store.save(copy)
                                newItem = ""
                            }
                            .font(.montserrat(12, weight: .bold)).foregroundStyle(Color.onSilver)
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .background(Color.silver)
                        }
                        NavigationLink(value: b.id) {
                            Text("OPEN BOOKING").tracking(2).font(.montserrat(12))
                                .frame(maxWidth: .infinity).padding(.vertical, 12)
                                .overlay(Rectangle().stroke(
                                    Color.silver.opacity(0.40)))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding()
                }
            } else {
                Text("Booking not found.").foregroundStyle(.secondary)
            }
        }
        .navigationDestination(for: UUID.self) { id in
            BookingDetailView(bookingID: id)
        }
    }
}

struct BookingsView: View {
    @EnvironmentObject var store: Store
    @State private var search = ""
    @State private var adding = false
    var filtered: [Booking] {
        let sorted = store.bookings.sorted { $0.eventDate < $1.eventDate }
        guard !search.isEmpty else { return sorted }
        return sorted.filter {
            $0.clientName.localizedCaseInsensitiveContains(search) ||
            $0.eventType.localizedCaseInsensitiveContains(search) ||
            $0.phone.contains(search) ||
            $0.venue.localizedCaseInsensitiveContains(search)
        }
    }
    var body: some View {
        NavigationStack {
            ZStack {
                GlassBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        TopBar(adding: $adding)
                        Eyebrow(text: "\(filtered.count) bookings")
                        Text("Bookings").font(.montserrat(34))
                        ForEach(filtered) { b in
                            NavigationLink(value: b.id) { BookingRow(booking: b) }
                                .buttonStyle(.plain)
                        }
                        if filtered.isEmpty {
                            GlassCard {
                                Text("No bookings yet. Tap + to add.")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding()
                }
            }
            .navigationBarHidden(true)
            .searchable(text: $search, prompt: "Client, event, phone")
            .navigationDestination(for: UUID.self) { id in
                BookingDetailView(bookingID: id)
            }
            .sheet(isPresented: $adding) {
                BookingFormView(booking: Booking(
                    shareTeamWithClient: store.defaultShareTeam))
            }
        }
    }
}

struct CalendarView: View {
    @EnvironmentObject var store: Store
    @State private var adding = false
    @State private var monthOffset = 0
    @State private var selectedDay = Calendar.current.startOfDay(for: Date())
    var body: some View {
        let cal = Calendar.current
        let monthStart = cal.date(byAdding: .month, value: monthOffset,
            to: cal.date(from: cal.dateComponents([.year, .month], from: Date()))!)!
        let daysInMonth = cal.range(of: .day, in: .month, for: monthStart)!.count
        let firstDow = cal.component(.weekday, from: monthStart) - 1
        let eventsByDay = Dictionary(grouping: store.bookings) {
            cal.startOfDay(for: $0.eventDate) }
        // Exposing entries mark every day from date through endDate.
        var exposingByDay: [Date: [ExposingEntry]] = [:]
        for e in store.exposing {
            var day = cal.startOfDay(for: e.date)
            let last = cal.startOfDay(for: e.endDate ?? e.date)
            var guardCount = 0
            while day <= last && guardCount < 31 {
                exposingByDay[day, default: []].append(e)
                guard let next = cal.date(byAdding: .day, value: 1, to: day)
                else { break }
                day = next
                guardCount += 1
            }
        }
        let dayEvents = (eventsByDay[selectedDay] ?? [])
            .sorted { $0.eventDate < $1.eventDate }
        let dayExposing = (exposingByDay[selectedDay] ?? [])
            .sorted { $0.date < $1.date }
        let upcomingExposing = store.exposing
            .filter { dayDiff(Date(), $0.date) >= 0 }
            .sorted { $0.date < $1.date }
        return NavigationStack {
            ZStack {
                GlassBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Group {
                        TopBar(adding: $adding)
                        Eyebrow(text: "Shoot diary")
                        Text("Calendar").font(.montserrat(34))
                        GlassCard {
                            VStack(spacing: 8) {
                                HStack {
                                    Button { monthOffset -= 1 } label: {
                                        Image(systemName: "chevron.left")
                                            .foregroundStyle(Color.silver)
                                    }
                                    Spacer()
                                    Text(monthStart.formatted(
                                        .dateTime.month(.wide).year()))
                                        .font(.montserrat(20, weight: .semibold))
                                    Spacer()
                                    Button { monthOffset += 1 } label: {
                                        Image(systemName: "chevron.right")
                                            .foregroundStyle(Color.silver)
                                    }
                                }
                                LazyVGrid(columns: Array(
                                    repeating: GridItem(.flexible()), count: 7),
                                    spacing: 6) {
                                    ForEach(["S", "M", "T", "W", "T", "F", "S"],
                                            id: \.self) { d in
                                        Text(d).font(.montserrat(11))
                                            .foregroundStyle(.secondary)
                                    }
                                    ForEach(0..<(firstDow + daysInMonth),
                                            id: \.self) { cell in
                                        let dayNum = cell - firstDow + 1
                                        if dayNum >= 1 && dayNum <= daysInMonth {
                                            let day = cal.date(byAdding: .day,
                                                value: dayNum - 1, to: monthStart)!
                                            let hasEvent = eventsByDay[day] != nil || exposingByDay[day] != nil
                                            let isToday = cal.isDateInToday(day)
                                            let isSelected = day == selectedDay
                                            VStack(spacing: 2) {
                                                Text("\(dayNum)")
                                                    .font(.montserrat(16))
                                                    .fontWeight(isToday || isSelected
                                                        ? .bold : .regular)
                                                    .foregroundStyle(isSelected
                                                        ? Color.onSilver : .primary)
                                                Circle().frame(width: 5, height: 5)
                                                    .foregroundStyle(hasEvent
                                                        ? (isSelected
                                                            ? Color.onSilver : Color.silver)
                                                        : Color.clear)
                                            }
                                            .frame(width: 38, height: 42)
                                            .background(Circle().fill(isSelected
                                                ? Color.silver
                                                : (isToday
                                                    ? Color.silver.opacity(0.18)
                                                    : Color.clear)))
                                            .onTapGesture { selectedDay = day }
                                        } else {
                                            Color.clear.frame(height: 42)
                                        }
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Eyebrow(text: selectedDay.formatted(
                            .dateTime.weekday(.wide).day().month(.wide)))
                        if dayEvents.isEmpty && dayExposing.isEmpty {
                            Text("No events this day.")
                                .font(.montserrat(17, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        ForEach(dayEvents) { b in
                            NavigationLink(value: b.id) { BookingRow(booking: b) }
                                .buttonStyle(.plain)
                        }
                        ForEach(dayExposing) { e in
                            NavigationLink { ExposingView() } label: {
                                exposingRow(e, showDate: false)
                            }
                            .buttonStyle(.plain)
                        }
                        }
                        Group {
                        Text("Upcoming").font(.montserrat(22, weight: .semibold))
                        ForEach(store.upcoming.prefix(8)) { b in
                            NavigationLink(value: b.id) { BookingRow(booking: b) }
                                .buttonStyle(.plain)
                        }
                        ForEach(Array(upcomingExposing.prefix(8))) { e in
                            NavigationLink { ExposingView() } label: {
                                exposingRow(e, showDate: true)
                            }
                            .buttonStyle(.plain)
                        }
                        if store.upcoming.isEmpty && upcomingExposing.isEmpty {
                            Text("No upcoming events.").foregroundStyle(.secondary)
                        }
                        }
                    }
                    .padding()
                }
            }
            .navigationBarHidden(true)
            .navigationDestination(for: UUID.self) { id in
                BookingDetailView(bookingID: id)
            }
            .sheet(isPresented: $adding) {
                BookingFormView(booking: Booking(
                    shareTeamWithClient: store.defaultShareTeam))
            }
        }
    }

    private func exposingRow(_ e: ExposingEntry,
                             showDate: Bool) -> some View {
        GlassCard {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(e.name.isEmpty ? "(No name)" : e.name)
                        .font(.montserrat(20, weight: .semibold))
                    Text(showDate
                        ? "Exposing · \(e.category) — \(Fmt.date(e.date))"
                        : "Exposing · \(e.category) · \(Fmt.money(e.amount))")
                        .font(.montserrat(15)).foregroundStyle(.secondary)
                }
                Spacer()
                PaidChipView(paid: e.paid)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct EnquiriesView: View {
    @EnvironmentObject var store: Store
    @Environment(\.openURL) var openURL
    @State private var adding = false
    @State private var followUpFor: Booking? = nil
    var list: [Booking] {
        store.bookings.filter { $0.status == .enquiry || $0.status == .quoted }
            .sorted { $0.eventDate < $1.eventDate }
    }
    var body: some View {
        NavigationStack {
            ZStack {
                GlassBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        TopBar(adding: $adding)
                        Eyebrow(text: "\(list.count) waiting")
                        Text("Enquiries").font(.montserrat(34))
                        if list.isEmpty {
                            Text("No enquiries waiting. Tap + to add one.")
                                .font(.montserrat(17, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        ForEach(list) { b in
                            GlassCard {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(b.clientName.isEmpty
                                            ? "Unnamed Client" : b.clientName)
                                            .font(.montserrat(20, weight: .semibold))
                                        Spacer()
                                        ChipView(text: b.status.rawValue, accent: true)
                                    }
                                    Text("\(b.eventType) • \(Fmt.date(b.eventDate))" +
                                         (b.venue.isEmpty ? "" : " • \(b.venue)"))
                                        .font(.montserrat(15))
                                        .foregroundStyle(.secondary)
                                    Text("Source: \(b.leadSource)  •  Quote: \(Fmt.money(b.totalAmount))")
                                        .font(.montserrat(15))
                                    if b.followUpDate != nil || !b.followUpNote.isEmpty {
                                        Text("Follow-up: " +
                                            (b.followUpDate.map { Fmt.date($0) } ?? "") +
                                            (b.followUpNote.isEmpty
                                                ? "" : " — \(b.followUpNote)"))
                                            .font(.montserrat(12))
                                            .foregroundStyle(Color.silverSoft)
                                    }
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 8) {
                                            Button("CONFIRM") {
                                                var copy = b
                                                copy.status = .confirmed
                                                store.save(copy)
                                            }
                                            .font(.montserrat(12, weight: .bold))
                                            .foregroundStyle(Color.onSilver)
                                            .padding(.horizontal, 16)
                                            .padding(.vertical, 10)
                                            .background(Color.silver)
                                            Button("WHATSAPP") {
                                                if let url = SharePack.whatsAppURL(for: b, instagramLink: store.instagramLink, studioLink: store.studioLink) {
                                                    openURL(url)
                                                }
                                            }
                                            .font(.montserrat(12))
                                            .foregroundStyle(Color.silverSoft)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                            .overlay(Rectangle().stroke(
                                                Color.silver.opacity(0.35)))
                                            Button("SMS") {
                                                if let url = SharePack.smsURL(for: b, instagramLink: store.instagramLink, studioLink: store.studioLink) {
                                                    openURL(url)
                                                }
                                            }
                                            .font(.montserrat(12))
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                            .overlay(Rectangle().stroke(
                                                Color.silver.opacity(0.40)))
                                            Button("FOLLOW-UP") { followUpFor = b }
                                                .font(.montserrat(12))
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, 10)
                                                .overlay(Rectangle().stroke(
                                                    Color.silver.opacity(0.40)))
                                            NavigationLink(value: b.id) {
                                                Text("OPEN").font(.montserrat(12))
                                                    .padding(.horizontal, 14)
                                                    .padding(.vertical, 10)
                                                    .overlay(Rectangle().stroke(
                                                        Color.silver.opacity(0.40)))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .padding()
                }
            }
            .navigationBarHidden(true)
            .navigationDestination(for: UUID.self) { id in
                BookingDetailView(bookingID: id)
            }
            .sheet(isPresented: $adding) {
                BookingFormView(booking: Booking(
                    shareTeamWithClient: store.defaultShareTeam))
            }
            .sheet(item: $followUpFor) { b in
                FollowUpSheet(booking: b)
            }
        }
    }
}

struct FollowUpSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    var booking: Booking
    @State private var date = Date()
    @State private var note = ""
    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Follow-up Date", selection: $date,
                           displayedComponents: .date)
                TextField("Note", text: $note)
            }
            .navigationTitle("Follow-up — \(booking.clientName)")
            .toolbar {
                Button("Cancel") { dismiss() }
                Button("Save") {
                    var copy = booking
                    copy.followUpDate = date
                    copy.followUpNote = note
                    store.save(copy)
                    dismiss()
                }
            }
            .onAppear {
                date = booking.followUpDate ?? Date()
                note = booking.followUpNote
            }
        }
    }
}

struct ProductionView: View {
    @EnvironmentObject var store: Store
    @State private var adding = false
    let stages: [(WorkStatus, String)] = [
        (.confirmed, "Confirmed — Shoot Upcoming"),
        (.shootDone, "Shoot Done"),
        (.editing, "Editing"),
        (.album, "Album Selection & Design"),
        (.delivered, "Delivered")
    ]
    var body: some View {
        NavigationStack {
            ZStack {
                GlassBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        TopBar(adding: $adding)
                        Eyebrow(text: "Post-production pipeline")
                        Text("Production").font(.montserrat(34))
                        ForEach(Array(stages.enumerated()), id: \.offset) { _, stage in
                            let status = stage.0
                            let title = stage.1
                            let inStage = store.bookings
                                .filter { $0.status == status }
                                .sorted { $0.eventDate < $1.eventDate }
                            HStack(spacing: 10) {
                                Eyebrow(text: title)
                                ChipView(text: "\(inStage.count)")
                            }
                            if inStage.isEmpty {
                                Text("Nothing here.").font(.montserrat(12))
                                    .foregroundStyle(.secondary)
                            }
                            ForEach(inStage) { b in
                                GlassCard {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text(b.clientName.isEmpty
                                            ? "Unnamed Client" : b.clientName)
                                            .font(.montserrat(20, weight: .semibold))
                                        Text("\(b.eventType) • \(Fmt.date(b.eventDate))")
                                            .font(.montserrat(12))
                                            .foregroundStyle(.secondary)
                                        Text(b.effectiveChecklist
                                            .first(where: { !$0.done })
                                            .map { "Next: \($0.title)" }
                                            ?? "Checklist complete")
                                            .font(.montserrat(15))
                                            .foregroundStyle(Color.silverSoft)
                                        Text("Checklist \(b.checklistDone)/\(b.effectiveChecklist.count)  •  Balance \(Fmt.money(b.balance))")
                                            .font(.montserrat(12))
                                            .foregroundStyle(.secondary)
                                        ProgressView(value: b.effectiveChecklist.isEmpty
                                            ? 0 : Double(b.checklistDone)
                                                / Double(b.effectiveChecklist.count))
                                            .tint(Color.silver)
                                        HStack(spacing: 8) {
                                            NavigationLink {
                                                ChecklistView(bookingID: b.id)
                                            } label: {
                                                Text("CHECKLIST").tracking(2)
                                                    .font(.montserrat(12, weight: .bold))
                                                    .foregroundStyle(Color.onSilver)
                                                    .padding(.horizontal, 16)
                                                    .padding(.vertical, 10)
                                                    .background(Color.silver)
                                            }
                                            if status != .delivered,
                                               let idx = WorkStatus.allCases
                                                .firstIndex(of: status) {
                                                let next = WorkStatus.allCases[idx + 1]
                                                Button("→ \(next.rawValue.uppercased())") {
                                                    var copy = b
                                                    copy.status = next
                                                    store.save(copy)
                                                }
                                                .font(.montserrat(12))
                                                .foregroundStyle(Color.silverSoft)
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 10)
                                                .overlay(Rectangle().stroke(
                                                    Color.silver.opacity(0.35)))
                                            }
                                            NavigationLink(value: b.id) {
                                                Text("OPEN").font(.montserrat(12))
                                                    .padding(.horizontal, 14)
                                                    .padding(.vertical, 10)
                                                    .overlay(Rectangle().stroke(
                                                        Color.silver.opacity(0.40)))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                    }
                    .padding()
                }
            }
            .navigationBarHidden(true)
            .navigationDestination(for: UUID.self) { id in
                BookingDetailView(bookingID: id)
            }
            .sheet(isPresented: $adding) {
                BookingFormView(booking: Booking(
                    shareTeamWithClient: store.defaultShareTeam))
            }
        }
    }
}

struct MoreView: View {
    @EnvironmentObject var store: Store
    @State private var adding = false
    @State private var syncURL: URL? = nil
    @State private var importing = false
    @State private var message = ""
    @State private var newEventType = ""
    @State private var googleURL = ""
    @State private var googleToken = ""
    @State private var googleStatus = ""
    @State private var googleBusy = false
    @State private var oldSheet = ""
    @State private var calendarStatus = ""
    @State private var importingCSV = false
    @State private var newAlbumPerson = ""
    @State private var renamingPerson: String? = nil
    @State private var renamePersonText = ""
    @State private var newPin = ""
    @State private var confirmPin = ""
    @State private var settingsMsg = ""
    var body: some View {
        let active = store.bookings.filter {
            $0.status != .enquiry && $0.status != .quoted }
        let collected = store.bookings.reduce(0) { $0 + $1.paidTotal }
            + store.exposing.filter { $0.paid }.reduce(0) { $0 + $1.amount }
            + store.albumEditing.filter { $0.paid }
                .reduce(0) { $0 + $1.effectiveTotal }
        let pendingOwn = active.reduce(0) { $0 + $1.balance }
        let pending = pendingOwn + store.exposingPendingTotal
            + store.albumPendingTotal
        let recentPayments = store.bookings
            .flatMap { b in b.payments.map { (b.clientName, $0) } }
            .sorted { $0.1.date > $1.1.date }.prefix(8)
        let teamJobs = store.bookings.flatMap { b in
            b.team.filter { !$0.name.isEmpty }.map { ($0, b) } }
        let teamGroups = Dictionary(grouping: teamJobs) {
            "\($0.0.role.isEmpty ? "Team" : $0.0.role)|\($0.0.name)" }
        return NavigationStack {
            ZStack {
                GlassBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Group {
                        TopBar(adding: $adding)
                        Eyebrow(text: store.businessName)
                        Text("More").font(.montserrat(34))

                        HStack(spacing: 12) {
                            NavigationLink {
                                ExposingView()
                            } label: {
                                GlassCard {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 8) {
                                            Text("Exposing")
                                                .font(.montserrat(20, weight: .semibold))
                                            DotBadgeView(show: store.exposingDot)
                                        }
                                        Text("Pending \(Fmt.money(store.exposingPendingTotal))")
                                            .font(.montserrat(15))
                                            .foregroundStyle(Color.silverSoft)
                                        Text("\(store.exposing.count) entries · \(store.exposing.filter { !$0.paid }.count) not paid")
                                            .font(.montserrat(12))
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .buttonStyle(.plain)
                            NavigationLink {
                                AlbumView()
                            } label: {
                                GlassCard {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 8) {
                                            Text("Album Editing")
                                                .font(.montserrat(20, weight: .semibold))
                                            DotBadgeView(show: store.albumDot)
                                        }
                                        Text("Pending \(Fmt.money(store.albumPendingTotal))")
                                            .font(.montserrat(15))
                                            .foregroundStyle(Color.silverSoft)
                                        Text("\(store.albumEditing.count) entries · \(store.albumEditing.filter { !$0.paid }.count) not paid")
                                            .font(.montserrat(12))
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .buttonStyle(.plain)
                        }

                        Eyebrow(text: "Payments")
                        HStack(spacing: 12) {
                            statCard("Collected", Fmt.money(collected))
                            statCard("Still to collect", Fmt.money(pending))
                        }
                        GlassCard {
                            VStack(alignment: .leading, spacing: 6) {
                                row("This month income",
                                    Fmt.money(store.thisMonthIncome))
                                row("Pending · Own bookings",
                                    Fmt.money(pendingOwn))
                                row("Pending · Exposing",
                                    Fmt.money(store.exposingPendingTotal))
                                row("Pending · Album Editing",
                                    Fmt.money(store.albumPendingTotal))
                                row("Total bookings value",
                                    Fmt.money(active.reduce(0) {
                                        $0 + $1.totalAmount }))
                                if !recentPayments.isEmpty {
                                    Eyebrow(text: "Recent payments")
                                    ForEach(Array(recentPayments.enumerated()),
                                            id: \.offset) { _, pair in
                                        let client = pair.0
                                        let p = pair.1
                                        row("\(Fmt.date(p.date)) · \(client)" +
                                            (p.note.isEmpty ? "" : " · \(p.note)"),
                                            Fmt.money(p.amount))
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Eyebrow(text: "Reports")
                        }
                        Group {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 6) {
                                row("Total bookings", "\(store.bookings.count)")
                                ForEach(WorkStatus.allCases) { s in
                                    let count = store.bookings
                                        .filter { $0.status == s }.count
                                    if count > 0 { row(s.rawValue, "\(count)") }
                                }
                                ForEach(Options.leadSources, id: \.self) { src in
                                    let count = store.bookings
                                        .filter { $0.leadSource == src }.count
                                    if count > 0 {
                                        row("Lead · \(src)", "\(count)")
                                    }
                                }
                                row("Shoots in next 30 days",
                                    "\(store.bookings.filter { (0...30).contains(dayDiff(Date(), $0.eventDate)) && $0.status == .confirmed }.count)")
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Eyebrow(text: "Team")
                        GlassCard {
                            VStack(alignment: .leading, spacing: 6) {
                                if teamGroups.isEmpty {
                                    Text("No team members yet. Add them inside a booking.")
                                        .foregroundStyle(.secondary)
                                } else {
                                    ForEach(teamGroups.keys.sorted(), id: \.self) { key in
                                        let parts = key.split(separator: "|")
                                        row("\(parts.count > 1 ? String(parts[1]) : key) · \(parts.first.map(String.init) ?? "")",
                                            "\(teamGroups[key]?.count ?? 0) event(s)")
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Eyebrow(text: "Custom event types")
                        GlassCard {
                            VStack(alignment: .leading, spacing: 8) {
                                if store.customEventTypes.isEmpty {
                                    Text("No custom event types yet.")
                                        .foregroundStyle(.secondary)
                                }
                                ForEach(store.customEventTypes, id: \.self) { t in
                                    HStack {
                                        Text(t)
                                        Spacer()
                                        Button {
                                            store.removeCustomEventType(t)
                                        } label: {
                                            Image(systemName: "trash")
                                                .foregroundStyle(.red)
                                        }
                                    }
                                }
                                HStack {
                                    TextField("New event type", text: $newEventType)
                                        .textFieldStyle(.roundedBorder)
                                    Button("ADD") {
                                        if !newEventType.isEmpty {
                                            store.addCustomEventType(newEventType)
                                            newEventType = ""
                                        }
                                    }
                                    .font(.montserrat(12, weight: .bold)).foregroundStyle(Color.onSilver)
                                    .padding(.horizontal, 16).padding(.vertical, 10)
                                    .background(Color.silver)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }


                        Eyebrow(text: "Album persons")
                        GlassCard {
                            VStack(alignment: .leading, spacing: 8) {
                                if store.albumPersons.isEmpty {
                                    Text("No album persons yet. Album Editing-la add pannunga.")
                                        .foregroundStyle(.secondary)
                                }
                                ForEach(store.albumPersons, id: \.self) { person in
                                    if renamingPerson == person {
                                        HStack {
                                            TextField("Person name",
                                                      text: $renamePersonText)
                                                .textFieldStyle(.roundedBorder)
                                            Button("SAVE") {
                                                store.renameAlbumPerson(
                                                    old: person,
                                                    new: renamePersonText)
                                                renamingPerson = nil
                                            }
                                            .font(.montserrat(12, weight: .bold))
                                            .foregroundStyle(Color.onSilver)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                            .background(Color.silver)
                                        }
                                    } else {
                                        HStack {
                                            Text(person)
                                            Text("\(store.albumEditing.filter { $0.person.lowercased() == person.lowercased() }.count) work")
                                                .font(.montserrat(12))
                                                .foregroundStyle(.secondary)
                                            Spacer()
                                            Button {
                                                renamingPerson = person
                                                renamePersonText = person
                                            } label: {
                                                Image(systemName: "pencil")
                                                    .foregroundStyle(Color.silver)
                                            }
                                            Button {
                                                store.removeAlbumPerson(person)
                                            } label: {
                                                Image(systemName: "trash")
                                                    .foregroundStyle(.red)
                                            }
                                        }
                                    }
                                }
                                HStack {
                                    TextField("New person / studio",
                                              text: $newAlbumPerson)
                                        .textFieldStyle(.roundedBorder)
                                    Button("ADD") {
                                        if !newAlbumPerson.isEmpty {
                                            store.addAlbumPerson(newAlbumPerson)
                                            newAlbumPerson = ""
                                        }
                                    }
                                    .font(.montserrat(12, weight: .bold)).foregroundStyle(Color.onSilver)
                                    .padding(.horizontal, 16).padding(.vertical, 10)
                                    .background(Color.silver)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Eyebrow(text: "Google Sync (Sheets + Drive)")
                        }
                        Group {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Group {
                                Text("Unga data unga Google account-laye safe. Muse illanalum Google Sheet + Drive backup irukkum. First time setup: google-sync/SETUP.md paarunga.")
                                    .font(.montserrat(15)).foregroundStyle(.secondary)
                                TextField("Apps Script Web App URL", text: $googleURL)
                                    .textFieldStyle(.roundedBorder)
                                    .autocorrectionDisabled()
                                TextField("Secret token", text: $googleToken)
                                    .textFieldStyle(.roundedBorder)
                                    .autocorrectionDisabled()
                                TextField("Pazhaya sheet link / ID (old data import)",
                                          text: $oldSheet)
                                    .textFieldStyle(.roundedBorder)
                                    .autocorrectionDisabled()
                                Text("Green colour row = Own → Bookings. Matha names → Exposing. Album tab peru Sheet2-naalum columns vechu kandupidikkum.")
                                    .font(.montserrat(12)).foregroundStyle(.secondary)
                                if let d = store.lastGoogleSync {
                                    Text("Last Google sync: \(Fmt.date(d))")
                                        .font(.montserrat(12)).foregroundStyle(.secondary)
                                }
                                if !googleStatus.isEmpty {
                                    Text(googleStatus).font(.montserrat(15))
                                }
                                Button(googleBusy ? "Syncing..." : "Sync Now (two-way)") {
                                    runGoogle("sheets")
                                    runGoogle("pull")
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(Color.silver).foregroundStyle(Color.onSilver)
                                .disabled(googleBusy)
                                }
                                Group {
                                Button("Backup to Google Drive") {
                                    runGoogle("drive_backup")
                                }
                                .buttonStyle(.bordered).disabled(googleBusy)
                                Button("Restore from Drive") {
                                    runGoogle("drive_restore")
                                }
                                .buttonStyle(.bordered).disabled(googleBusy)
                                Divider()
                                Text("2023-la irundhu maintain pandra unga Google Sheet-la script vechirundha, inga irundhu import pannalam. Own / Album work / Exposing tabs read mattum dhaan pannum — unga tabs overwrite aagadhu. App sync GF- nu start aagura pudhu tabs-laye dhaan ezhudhum.")
                                    .font(.montserrat(15)).foregroundStyle(.secondary)
                                Button(googleBusy ? "Importing..." : "Import from my Google Sheet") {
                                    runGoogle("import_existing")
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(Color.silver).foregroundStyle(Color.onSilver)
                                .disabled(googleBusy)
                                Button {
                                    importingCSV = true
                                    importing = true
                                } label: {
                                    Label("Import CSV File (Sheet Tab Export)",
                                          systemImage: "tablecells")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered).disabled(googleBusy)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Eyebrow(text: "App Update")
                        GlassCard {
                            NavigationLink("App Update — v3.1.6") {
                                AppUpdateView()
                            }
                        }
                        Eyebrow(text: "Apple Calendar")
                        GlassCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Upcoming bookings ellame Apple Calendar-ku sync aagum. Thirumba sync panna duplicate varadhu — update dhaan aagum.")
                                    .font(.montserrat(15)).foregroundStyle(.secondary)
                                Button("Sync All to Apple Calendar") {
                                    store.syncToAppleCalendar { calendarStatus = $0 }
                                }
                                .buttonStyle(.bordered)
                                if !calendarStatus.isEmpty {
                                    Text(calendarStatus).font(.montserrat(15))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Eyebrow(text: "Sync with Muse")
                        GlassCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Pending changes: \(store.pendingChanges)")
                                if let d = store.lastExportAt {
                                    Text("Last sync pack: \(Fmt.date(d))")
                                        .foregroundStyle(.secondary)
                                }
                                Text("Weekly once sync pack create panni, Muse chat-la attach panni \"sync pannu\" sollunga. Online CRM update aagidum. Indha pack dhaan Android ↔ iOS bridge-um.")
                                    .font(.montserrat(15)).foregroundStyle(.secondary)
                                Button {
                                    syncURL = store.makeSyncFile()
                                } label: {
                                    Label("Create Sync Pack",
                                          systemImage: "arrow.triangle.2.circlepath")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(Color.silver).foregroundStyle(Color.onSilver)
                                if let syncURL {
                                    ShareLink(item: syncURL) {
                                        Label("Share / Save Sync Pack",
                                              systemImage: "square.and.arrow.up")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.bordered)
                                }
                                Button {
                                    importingCSV = false
                                    importing = true
                                } label: {
                                    Label("Import Backup / Sync Pack (JSON)",
                                          systemImage: "square.and.arrow.down")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                if !message.isEmpty {
                                    Text(message).font(.montserrat(15))
                                }
                                Text("\(store.bookings.count) booking(s), \(store.exposing.count) exposing, \(store.albumEditing.count) album work stored offline on this device.")
                                    .font(.montserrat(12)).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Eyebrow(text: "Settings")
                        }
                        Group {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Group {
                                TextField("Your name (greeting-la varum)",
                                          text: $store.ownerName)
                                    .textFieldStyle(.roundedBorder)
                                TextField("Business name",
                                          text: $store.businessName)
                                    .textFieldStyle(.roundedBorder)
                                Toggle("New bookings: share team names by default",
                                       isOn: $store.defaultShareTeam)
                                    .font(.montserrat(15))

                                Eyebrow(text: "Client share links")
                                TextField("Instagram profile link (https://instagram.com/...)",
                                          text: $store.instagramLink)
                                    .textFieldStyle(.roundedBorder)
                                    .autocorrectionDisabled()
                                TextField("Studio page profile link",
                                          text: $store.studioLink)
                                    .textFieldStyle(.roundedBorder)
                                    .autocorrectionDisabled()
                                Text("Set panna, WhatsApp / SMS / PDF keezha indha links varum.")
                                    .font(.montserrat(12))
                                    .foregroundStyle(.secondary)

                                Eyebrow(text: "Theme")
                                }
                                Group {
                                Picker("Theme", selection: Binding(
                                    get: { store.themeMode },
                                    set: { store.saveThemeMode($0) })) {
                                    Text("Auto").tag("Auto")
                                    Text("White").tag("White")
                                    Text("Dark").tag("Dark")
                                }
                                .pickerStyle(.segmented)
                                Text("Auto-na phone system theme follow pannum.")
                                    .font(.montserrat(12))
                                    .foregroundStyle(.secondary)

                                Eyebrow(text: "App Lock")
                                Text(store.appLockEnabled
                                     ? "App Lock ON — app open pannumbodhum, 1 minute background-la irundhu thirumba vandhalum PIN kekkum."
                                     : "App Lock OFF — PIN set panna lock aagum.")
                                    .font(.montserrat(15))
                                    .foregroundStyle(.secondary)
                                SecureField(store.appLockEnabled
                                            ? "New PIN (4-8 digits)"
                                            : "Set PIN (4-8 digits)",
                                            text: $newPin)
                                    .textFieldStyle(.roundedBorder)
                                #if os(iOS)
                                    .keyboardType(.numberPad)
                                #endif
                                    .onChange(of: newPin) { _, v in
                                        newPin = String(v.filter {
                                            $0.isNumber }.prefix(8))
                                    }
                                SecureField("Confirm PIN",
                                            text: $confirmPin)
                                    .textFieldStyle(.roundedBorder)
                                }
                                Group {
                                #if os(iOS)
                                    .keyboardType(.numberPad)
                                #endif
                                    .onChange(of: confirmPin) { _, v in
                                        confirmPin = String(v.filter {
                                            $0.isNumber }.prefix(8))
                                    }
                                HStack(spacing: 10) {
                                    Button(store.appLockEnabled
                                           ? "CHANGE PIN" : "SET PIN") {
                                        if newPin.count < 4 {
                                            settingsMsg =
                                                "PIN minimum 4 digits venum"
                                        } else if newPin != confirmPin {
                                            settingsMsg =
                                                "PIN rendu-me same-a illa"
                                        } else {
                                            store.setPin(newPin)
                                            newPin = ""; confirmPin = ""
                                            settingsMsg =
                                                "App Lock PIN set aachu"
                                        }
                                    }
                                    .font(.montserrat(12, weight: .bold))
                                    .foregroundStyle(Color.onSilver)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color.silver)
                                    if store.appLockEnabled {
                                        Button("TURN OFF LOCK") {
                                            store.setPin("")
                                            newPin = ""; confirmPin = ""
                                            settingsMsg =
                                                "App Lock off panniten"
                                        }
                                        .font(.montserrat(12))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 12)
                                        .overlay(Rectangle().stroke(
                                            Color.silver.opacity(0.4)))
                                    }
                                }
                                Toggle("Biometric unlock (Face ID / Touch ID)",
                                       isOn: Binding(
                                        get: { store.biometricEnabled },
                                        set: { on in
                                            if on && !store.appLockEnabled {
                                                settingsMsg =
                                                    "First PIN set pannunga"
                                            } else {
                                                store.saveBiometric(on)
                                            }
                                        }))
                                    .font(.montserrat(15))
                                if !settingsMsg.isEmpty {
                                    Text(settingsMsg).font(.montserrat(12))
                                        .foregroundStyle(Color.silverSoft)
                                }

                                Button("SAVE SETTINGS") {
                                    store.saveSettings()
                                    settingsMsg = "Settings saved"
                                }
                                    .font(.montserrat(12, weight: .bold)).foregroundStyle(Color.onSilver)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color.silver)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        }
                    }
                    .padding()
                }
            }
            .navigationBarHidden(true)
            .onAppear {
                googleURL = store.googleURL
                googleToken = store.googleToken
                oldSheet = store.oldSheetLink
            }
            .sheet(isPresented: $adding) {
                BookingFormView(booking: Booking(
                    shareTeamWithClient: store.defaultShareTeam))
            }
            .fileImporter(isPresented: $importing,
                          allowedContentTypes: [.json, .commaSeparatedText,
                                                .plainText]) { result in
                if case .success(let url) = result {
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    if importingCSV
                        || url.pathExtension.lowercased() == "csv" {
                        if let text = try? String(
                            contentsOf: url, encoding: .utf8) {
                            googleStatus = SheetImport.importCsv(
                                store: store,
                                fileName: url.lastPathComponent,
                                text: text).summary(store: store)
                        } else {
                            googleStatus = "CSV import failed: file read panna mudiyala."
                        }
                    } else if let data = try? Data(contentsOf: url) {
                        let n = store.importSync(data: data)
                        message = n > 0
                            ? "Imported \(n) updated record(s)."
                            : "No new changes found in that file."
                    } else { message = "Could not read that file." }
                }
            }
        }
    }

    private func runGoogle(_ action: String) {
        store.googleURL = googleURL.trimmingCharacters(in: .whitespaces)
        store.googleToken = googleToken.trimmingCharacters(in: .whitespaces)
        store.oldSheetLink = oldSheet.trimmingCharacters(in: .whitespaces)
        googleBusy = true
        googleStatus = "Google-ku connect pandren..."
        store.googleSync(action: action) { msg in
            googleBusy = false
            googleStatus = msg
        }
    }

    private func statCard(_ label: String, _ value: String) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 6) {
                Text(label).font(.montserrat(12)).foregroundStyle(.secondary)
                Text(value).font(.montserrat(20, weight: .semibold))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary).font(.montserrat(15))
            Spacer()
            Text(value).font(.montserrat(15, weight: .semibold))
        }
    }
}

// MARK: - Exposing module (mirror of Android Modules.kt)

func moduleMonthKey(_ date: Date) -> String {
    let cal = Calendar.current
    return "\(cal.component(.year, from: date))-\(cal.component(.month, from: date))"
}

func moduleMonthTitle(_ date: Date) -> String {
    date.formatted(.dateTime.month(.wide).year()).uppercased()
}

/// dd.MM.yyyy like Android module rows.
func moduleDate(_ date: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_GB")
    f.dateFormat = "dd.MM.yyyy"
    return f.string(from: date)
}

struct ExposingView: View {
    @EnvironmentObject var store: Store
    @State private var creating = false
    @State private var editing: ExposingEntry? = nil
    @State private var filter = 0 // 0 All, 1 Not Paid, 2 Paid

    var body: some View {
        let all = store.exposing.sorted { $0.date > $1.date }
        let list = all.filter {
            filter == 0 || (filter == 1 ? !$0.paid : $0.paid)
        }
        let grouped = Dictionary(grouping: list) { moduleMonthKey($0.date) }
        let monthKeys = grouped.keys.sorted {
            (grouped[$0]?.first?.date ?? Date())
                > (grouped[$1]?.first?.date ?? Date())
        }
        let thisMonth = all.filter {
            Calendar.current.isDate($0.date, equalTo: Date(),
                                    toGranularity: .month)
        }
        return ZStack {
            GlassBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow(text: "Other studios-ku shoot")
                    Text("Exposing").font(.montserrat(34))
                    HStack(spacing: 12) {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Pending (Not Paid)")
                                    .font(.montserrat(12)).foregroundStyle(.secondary)
                                Text(Fmt.money(store.exposingPendingTotal))
                                    .font(.montserrat(20, weight: .semibold))
                                    .foregroundStyle(Color.silverSoft)
                                Text("\(all.filter { !$0.paid }.count) entries")
                                    .font(.montserrat(12)).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        GlassCard {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("This month total")
                                    .font(.montserrat(12)).foregroundStyle(.secondary)
                                Text(Fmt.money(thisMonth.reduce(0) {
                                    $0 + $1.amount }))
                                    .font(.montserrat(20, weight: .semibold))
                                Text("\(thisMonth.count) entries")
                                    .font(.montserrat(12)).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    HStack(spacing: 10) {
                        Button("+ Add Exposing") { creating = true }
                            .font(.montserrat(12, weight: .bold)).foregroundStyle(Color.onSilver)
                            .padding(.horizontal, 16).padding(.vertical, 12)
                            .background(Color.silver)
                        Picker("Filter", selection: $filter) {
                            Text("All").tag(0)
                            Text("Not Paid").tag(1)
                            Text("Paid").tag(2)
                        }
                        .pickerStyle(.segmented)
                    }
                    if list.isEmpty {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("No exposing entries yet")
                                    .font(.montserrat(20, weight: .semibold))
                                Text("Vera studio-ku shoot pona details inga add pannunga, illa Google Sheet import pannunga (More → Google Sync).")
                                    .font(.montserrat(15))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    if !list.isEmpty {
                        ModuleTableHeader(cells: [
                            ("Date", 1.15), ("Name", 2.2),
                            ("Category", 1.15), ("Amount", 1.05),
                            ("Paid", 1.25)])
                    }
                    ForEach(monthKeys, id: \.self) { key in
                        let monthEntries = grouped[key] ?? []
                        MonthBandView(
                            title: moduleMonthTitle(
                                monthEntries.first?.date ?? Date()),
                            right: "Total \(Fmt.money(monthEntries.reduce(0) { $0 + $1.amount }))  ·  Pending \(Fmt.money(monthEntries.reduce(0) { $0 + $1.pending }))")
                        ForEach(Array(monthEntries.enumerated()),
                                id: \.element.id) { idx, e in
                            entryRow(e, striped: idx % 2 == 1)
                        }
                    }
                }
                .padding()
            }
        }
        .navigationTitle("Exposing")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.markExposingSeen() }
        .sheet(isPresented: $creating) {
            ExposingFormView(entry: ExposingEntry(), isNew: true)
        }
        .sheet(item: $editing) { e in
            ExposingFormView(entry: e, isNew: false)
        }
    }

    /// Table row: row tap = edit, Paid/Not paid pill tap = toggle.
    private func entryRow(_ e: ExposingEntry,
                          striped: Bool) -> some View {
        HStack(alignment: .center, spacing: 6) {
            Text(moduleDate(e.date)
                 + (e.endDate.map { "\n– \(moduleDate($0))" } ?? ""))
                .font(.montserrat(11)).foregroundStyle(.secondary)
                .lineLimit(2).minimumScaleFactor(0.7)
                .gfColumn(1.15)
            VStack(alignment: .leading, spacing: 2) {
                Text(e.name.isEmpty ? "(No name)" : e.name)
                    .font(.montserrat(13, weight: .medium))
                    .lineLimit(2)
                if !e.notes.isEmpty {
                    Text(e.notes).font(.montserrat(11))
                        .foregroundStyle(.secondary).lineLimit(2)
                }
                if !e.paid && e.balanceAmount > 0
                    && e.balanceAmount != e.amount {
                    Text("Bal \(Fmt.money(e.balanceAmount))")
                        .font(.montserrat(11))
                        .foregroundStyle(Color.silverSoft)
                }
            }
            .gfColumn(2.2)
            Text(e.category)
                .font(.montserrat(12))
                .foregroundStyle(Color.silverSoft)
                .lineLimit(2).minimumScaleFactor(0.7)
                .gfColumn(1.15)
            Text(Fmt.money(e.amount))
                .font(.montserrat(13, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
                .gfColumn(1.05)
            Button {
                var copy = e
                copy.paid.toggle()
                store.saveExposing(copy)
            } label: {
                PaidChipView(paid: e.paid)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(e.paid ? "Paid, tap to mark not paid"
                                       : "Not paid, tap to mark paid")
            .gfColumn(1.25)
        }
        .padding(.horizontal, 8).padding(.vertical, 10)
        .moduleRow(striped: striped)
        .contentShape(Rectangle())
        .onTapGesture { editing = e }
    }
}

struct ExposingFormView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var entry: ExposingEntry
    @State private var hasEndDate: Bool
    @State private var confirmDelete = false
    var isNew: Bool

    init(entry: ExposingEntry, isNew: Bool) {
        _entry = State(initialValue: entry)
        _hasEndDate = State(initialValue: entry.endDate != nil)
        self.isNew = isNew
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Exposing") {
                    DatePicker("Date", selection: $entry.date,
                               displayedComponents: .date)
                    Toggle("Multi-day (end date)", isOn: $hasEndDate)
                    if hasEndDate {
                        DatePicker("End Date", selection: Binding(
                            get: { entry.endDate ?? entry.date },
                            set: { entry.endDate = $0 }),
                            displayedComponents: .date)
                    }
                    TextField("Name (studio / person / event)",
                              text: $entry.name)
                    Picker("Category", selection: $entry.category) {
                        ForEach(Options.exposingCategories, id: \.self) {
                            Text($0).tag($0)
                        }
                        if !Options.exposingCategories.contains(entry.category) {
                            Text(entry.category).tag(entry.category)
                        }
                    }
                    .pickerStyle(.menu)
                    moneyField("Amount (₹)", $entry.amount)
                    moneyField("Balance Amount (₹)", $entry.balanceAmount)
                    Picker("Payment", selection: $entry.paid) {
                        Text("Paid").tag(true)
                        Text("Not Paid").tag(false)
                    }
                    .pickerStyle(.menu)
                    TextField("Notes", text: $entry.notes, axis: .vertical)
                }
                if !isNew {
                    Section {
                        Button(role: .destructive) {
                            confirmDelete = true
                        } label: {
                            Label("Delete Entry", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "Add Exposing" : "Edit Exposing")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if !hasEndDate { entry.endDate = nil }
                        store.saveExposing(entry)
                        dismiss()
                    }
                    .bold()
                    .disabled(entry.name
                        .trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog("Delete entry?",
                                isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    store.deleteExposing(entry)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("\(entry.name) exposing entry delete aagidum.")
            }
        }
    }

    private func moneyField(_ label: String,
                            _ value: Binding<Double>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", value: value, format: .number)
                .multilineTextAlignment(.trailing)
                .frame(width: 130)
            #if os(iOS)
                .keyboardType(.decimalPad)
            #endif
        }
    }
}

// MARK: - Album Editing module

struct AlbumView: View {
    @EnvironmentObject var store: Store
    @State private var creating = false
    @State private var editing: AlbumEntry? = nil
    @State private var filter = 0 // 0 All, 1 Not Paid, 2 Paid

    var body: some View {
        let all = store.albumEditing.sorted { $0.date > $1.date }
        let list = all.filter {
            filter == 0 || (filter == 1 ? !$0.paid : $0.paid)
        }
        let grouped = Dictionary(grouping: list) { moduleMonthKey($0.date) }
        let monthKeys = grouped.keys.sorted {
            (grouped[$0]?.first?.date ?? Date())
                > (grouped[$1]?.first?.date ?? Date())
        }
        let thisMonth = all.filter {
            Calendar.current.isDate($0.date, equalTo: Date(),
                                    toGranularity: .month)
        }
        return ZStack {
            GlassBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow(text: "Album design work")
                    Text("Album Editing")
                        .font(.montserrat(34))
                    HStack(spacing: 12) {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Pending (Not Paid)")
                                    .font(.montserrat(12)).foregroundStyle(.secondary)
                                Text(Fmt.money(store.albumPendingTotal))
                                    .font(.montserrat(20, weight: .semibold))
                                    .foregroundStyle(Color.silverSoft)
                                Text("\(all.filter { !$0.paid }.count) entries")
                                    .font(.montserrat(12)).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        GlassCard {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("This month total")
                                    .font(.montserrat(12)).foregroundStyle(.secondary)
                                Text(Fmt.money(thisMonth.reduce(0) {
                                    $0 + $1.effectiveTotal }))
                                    .font(.montserrat(20, weight: .semibold))
                                Text("\(thisMonth.count) entries")
                                    .font(.montserrat(12)).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    HStack(spacing: 10) {
                        Button("+ Add Album Work") { creating = true }
                            .font(.montserrat(12, weight: .bold)).foregroundStyle(Color.onSilver)
                            .padding(.horizontal, 16).padding(.vertical, 12)
                            .background(Color.silver)
                        Picker("Filter", selection: $filter) {
                            Text("All").tag(0)
                            Text("Not Paid").tag(1)
                            Text("Paid").tag(2)
                        }
                        .pickerStyle(.segmented)
                    }
                    if list.isEmpty {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("No album work yet")
                                    .font(.montserrat(20, weight: .semibold))
                                Text("Album editing details inga add pannunga, illa Google Sheet import pannunga (More → Google Sync).")
                                    .font(.montserrat(15))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    if !list.isEmpty {
                        ModuleTableHeader(cells: [
                            ("Person", 1.5), ("Function", 2.1),
                            ("Group", 0.75), ("Solo", 0.7),
                            ("Total", 1.05), ("Paid", 1.25)])
                    }
                    ForEach(monthKeys, id: \.self) { key in
                        let monthEntries = grouped[key] ?? []
                        MonthBandView(
                            title: moduleMonthTitle(
                                monthEntries.first?.date ?? Date()),
                            right: "Total \(Fmt.money(monthEntries.reduce(0) { $0 + $1.effectiveTotal }))  ·  Pending \(Fmt.money(monthEntries.reduce(0) { $0 + $1.pending }))")
                        ForEach(Array(monthEntries.enumerated()),
                                id: \.element.id) { idx, a in
                            entryRow(a, striped: idx % 2 == 1)
                        }
                    }
                }
                .padding()
            }
        }
        .navigationTitle("Album Editing")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.markAlbumSeen() }
        .sheet(isPresented: $creating) {
            AlbumFormView(entry: AlbumEntry(), isNew: true)
        }
        .sheet(item: $editing) { a in
            AlbumFormView(entry: a, isNew: false)
        }
    }

    /// Table row: row tap = edit, Paid/Not paid pill tap = toggle.
    private func entryRow(_ a: AlbumEntry,
                          striped: Bool) -> some View {
        HStack(alignment: .center, spacing: 6) {
            Text(a.person.isEmpty ? "(No person)" : a.person)
                .font(.montserrat(13, weight: .medium))
                .lineLimit(2).minimumScaleFactor(0.7)
                .gfColumn(1.5)
            VStack(alignment: .leading, spacing: 2) {
                if !a.functionName.isEmpty {
                    Text(a.functionName)
                        .font(.montserrat(13))
                        .foregroundStyle(Color.silverSoft)
                        .lineLimit(2)
                }
                Text("\(Fmt.date(a.date))  ·  \(Fmt.money(a.ratePerSheet))/sheet")
                    .font(.montserrat(11)).foregroundStyle(.secondary)
                    .lineLimit(2).minimumScaleFactor(0.7)
                if !a.notes.isEmpty {
                    Text(a.notes).font(.montserrat(11))
                        .foregroundStyle(.secondary).lineLimit(2)
                }
            }
            .gfColumn(2.1)
            Text("\(a.groupSheets)")
                .font(.montserrat(13)).gfColumn(0.75)
            Text("\(a.soloSheets)")
                .font(.montserrat(13)).gfColumn(0.7)
            Text(Fmt.money(a.effectiveTotal))
                .font(.montserrat(13, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
                .gfColumn(1.05)
            Button {
                var copy = a
                copy.paid.toggle()
                store.saveAlbum(copy)
            } label: {
                PaidChipView(paid: a.paid)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(a.paid ? "Paid, tap to mark not paid"
                                       : "Not paid, tap to mark paid")
            .gfColumn(1.25)
        }
        .padding(.horizontal, 8).padding(.vertical, 10)
        .moduleRow(striped: striped)
        .contentShape(Rectangle())
        .onTapGesture { editing = a }
    }
}

struct AlbumFormView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var entry: AlbumEntry
    @State private var overrideText: String
    @State private var showCustomPerson = false
    @State private var customPerson = ""
    @State private var confirmDelete = false
    var isNew: Bool

    private let customSentinel = "+ Add Custom Person"

    init(entry: AlbumEntry, isNew: Bool) {
        _entry = State(initialValue: entry)
        _overrideText = State(initialValue:
            entry.totalOverridden && entry.total > 0
                ? String(Int(entry.total)) : "")
        self.isNew = isNew
    }

    private var calculatedTotal: Double {
        Double(entry.groupSheets + entry.soloSheets) * entry.ratePerSheet
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Album Work") {
                    Group {
                    DatePicker("Date", selection: $entry.date,
                               displayedComponents: .date)
                    Picker("Person", selection: Binding(
                        get: {
                            entry.person.isEmpty
                                ? "Select Person" : entry.person
                        },
                        set: { picked in
                            if picked == customSentinel {
                                showCustomPerson = true
                            } else if picked != "Select Person" {
                                entry.person = picked
                            }
                        })) {
                        if entry.person.isEmpty {
                            Text("Select Person").tag("Select Person")
                        }
                        ForEach(store.albumPersons, id: \.self) { person in
                            Text(person).tag(person)
                        }
                        if !entry.person.isEmpty
                            && !store.albumPersons.contains(entry.person) {
                            Text(entry.person).tag(entry.person)
                        }
                        Text(customSentinel).tag(customSentinel)
                    }
                    .pickerStyle(.menu)
                    if showCustomPerson {
                        HStack {
                            TextField("Person / Studio Name",
                                      text: $customPerson)
                            Button("Add") {
                                let clean = customPerson
                                    .trimmingCharacters(in: .whitespaces)
                                if !clean.isEmpty {
                                    store.addAlbumPerson(clean)
                                    entry.person = clean
                                    customPerson = ""
                                    showCustomPerson = false
                                }
                            }
                            .bold()
                        }
                        Text("Person save aagidum — adutha vaati dropdown-la varum. More-la persons edit/delete pannalam.")
                            .font(.montserrat(13)).foregroundStyle(.secondary)
                    }
                    TextField("Function (Wedding - Name)",
                              text: $entry.functionName)
                    intField("Group Sheets", $entry.groupSheets)
                    intField("Solo Sheets", $entry.soloSheets)
                    moneyField("Rate per Sheet (₹)", $entry.ratePerSheet)
                    HStack {
                        Text("Calculated Total (Group+Solo × Rate)")
                        Spacer()
                        Text(Fmt.money(calculatedTotal)).bold()
                    }
                    }
                    Group {
                    HStack {
                        Text("Total Override (₹)")
                        Spacer()
                        TextField("Empty-na calculated", text: $overrideText)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 150)
                        #if os(iOS)
                            .keyboardType(.decimalPad)
                        #endif
                    }
                    Picker("Payment", selection: $entry.paid) {
                        Text("Paid").tag(true)
                        Text("Not Paid").tag(false)
                    }
                    .pickerStyle(.menu)
                    TextField("Notes", text: $entry.notes, axis: .vertical)
                    }
                }
                if !isNew {
                    Section {
                        Button(role: .destructive) {
                            confirmDelete = true
                        } label: {
                            Label("Delete Entry", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "Add Album Work" : "Edit Album Work")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let override = Double(overrideText
                            .trimmingCharacters(in: .whitespaces))
                        entry.total = override ?? calculatedTotal
                        entry.totalOverridden = override != nil
                        store.saveAlbum(entry)
                        dismiss()
                    }
                    .bold()
                    .disabled(entry.person
                        .trimmingCharacters(in: .whitespaces).isEmpty
                        && entry.functionName
                            .trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog("Delete entry?",
                                isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    store.deleteAlbum(entry)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("\(entry.functionName) album entry delete aagidum.")
            }
        }
    }

    private func intField(_ label: String,
                          _ value: Binding<Int>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", value: value, format: .number)
                .multilineTextAlignment(.trailing)
                .frame(width: 100)
            #if os(iOS)
                .keyboardType(.numberPad)
            #endif
        }
    }

    private func moneyField(_ label: String,
                            _ value: Binding<Double>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", value: value, format: .number)
                .multilineTextAlignment(.trailing)
                .frame(width: 130)
            #if os(iOS)
                .keyboardType(.decimalPad)
            #endif
        }
    }
}
