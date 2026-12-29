import SwiftUI

struct BookingFormView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State var booking: Booking
    @State private var hasAlbumDate: Bool
    @State private var customEvent: String = ""
    @State private var showCustomEvent: Bool = false

    init(booking: Booking) {
        _booking = State(initialValue: booking)
        _hasAlbumDate = State(initialValue: booking.albumDeliveryDate != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Client") {
                    TextField("Client name", text: $booking.clientName)
                    TextField("Phone", text: $booking.phone)
                    Picker("Lead Source", selection: $booking.leadSource) {
                        ForEach(Options.leadSources, id: \.self) { Text($0).tag($0) }
                    }
                    DatePicker("Booking date", selection: $booking.bookingDate, displayedComponents: .date)
                }
                Section("Event") {
                    Picker("Event Type", selection: $booking.eventType) {
                        ForEach(store.eventTypes, id: \.self) { Text($0).tag($0) }
                        if !store.eventTypes.contains(booking.eventType) {
                            Text(booking.eventType).tag(booking.eventType)
                        }
                    }
                    if showCustomEvent {
                        HStack {
                            TextField("Custom event type", text: $customEvent)
                            Button("Add") {
                                let clean = customEvent.trimmingCharacters(in: .whitespaces)
                                if !clean.isEmpty {
                                    store.addCustomEventType(clean)
                                    booking.eventType = clean
                                    customEvent = ""
                                    showCustomEvent = false
                                }
                            }
                        }
                    } else {
                        Button("+ Add Custom Event Type") { showCustomEvent = true }
                            .font(.montserrat(15))
                    }
                    DatePicker("Function date", selection: $booking.eventDate, displayedComponents: .date)
                    TextField("Venue", text: $booking.venue)
                    TextField("Package name", text: $booking.packageName)
                    Picker("Booking Status", selection: $booking.status) {
                        ForEach(WorkStatus.allCases) { s in Text(s.rawValue).tag(s) }
                    }
                }
                PackageBuilderView(booking: $booking)
                Section("Payment Plan") {
                    moneyField("Total amount", $booking.totalAmount)
                    moneyField("Function Day Payment", $booking.functionDateAmount)
                    Toggle("Balance date set", isOn: $hasAlbumDate)
                    if hasAlbumDate {
                        DatePicker("Balance date",
                                   selection: Binding(get: { booking.albumDeliveryDate ?? Date() },
                                                      set: { booking.albumDeliveryDate = $0 }),
                                   displayedComponents: .date)
                    }
                    moneyField("Balance Amount", $booking.albumAmount)
                    Button("Auto-fill balance amount (balance - function payment)") {
                        booking.albumAmount = booking.suggestedAlbumAmount
                    }
                    .font(.montserrat(15))
                    HStack { Text("Advance Amount"); Spacer(); Text(Fmt.money(booking.paidTotal)).bold() }
                    HStack { Text("Balance"); Spacer(); Text(Fmt.money(booking.balance)).bold() }
                }
                Section("Drive & Team") {
                    TextField("Google Drive link", text: $booking.driveLink)
                    ForEach($booking.team) { $member in
                        HStack {
                            Picker("Role", selection: $member.role) {
                                if member.role.isEmpty { Text("Select Role").tag("") }
                                ForEach(Options.teamRoles, id: \.self) { Text($0).tag($0) }
                            }
                            .labelsHidden()
                            TextField("Name", text: $member.name)
                        }
                    }
                    .onDelete { booking.team.remove(atOffsets: $0) }
                    Button("+ Add Team Member") { booking.team.append(TeamMember()) }
                        .font(.montserrat(15))
                    Toggle("Share team names with client", isOn: $booking.shareTeamWithClient)
                    Text("Default OFF. Team names go to the client only when this is ON.")
                        .font(.montserrat(13)).foregroundStyle(.secondary)
                }
                Section("Notes") {
                    TextField("Notes", text: $booking.notes, axis: .vertical)
                }
            }
            .navigationTitle(booking.clientName.isEmpty ? "New Booking" : "Edit Booking")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if !hasAlbumDate { booking.albumDeliveryDate = nil }
                        booking.team = booking.team.filter {
                            !$0.name.trimmingCharacters(in: .whitespaces).isEmpty
                        }
                        store.save(booking)
                        dismiss()
                    }
                    .bold()
                    .disabled(booking.clientName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func moneyField(_ label: String, _ value: Binding<Double>) -> some View {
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
