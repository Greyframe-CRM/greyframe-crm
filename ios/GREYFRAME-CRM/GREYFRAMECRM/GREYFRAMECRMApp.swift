import SwiftUI
import LocalAuthentication

@main
struct GREYFRAMECRMApp: App {
    @StateObject private var store: Store
    @State private var locked: Bool
    @State private var backgroundAt: Date? = nil
    @State private var showSplash = true
    @Environment(\.scenePhase) private var scenePhase

    init() {
        MontserratFonts.register()
        let s = Store()
        _store = StateObject(wrappedValue: s)
        // App Lock: locked on launch when a PIN is set.
        _locked = State(initialValue: s.appLockEnabled)
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
              Group {
                if locked && store.appLockEnabled {
                    LockView { locked = false }
                } else {
                    ContentView()
                }
              }
              if showSplash {
                  SplashView { withAnimation(.easeOut(duration: 0.35)) { showSplash = false } }
                      .transition(.opacity).zIndex(10)
              }
            }
            .environmentObject(store)
            .font(.montserrat(17))
            .tint(Color.silver)
            // Theme Auto / White / Dark (Settings, persisted in Store)
            .preferredColorScheme(.dark) // Always Dark (user decision)
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background:
                    backgroundAt = Date()
                case .active:
                    store.startAutoSync()
                    Reminders.schedule(store: store)
                    // Re-lock after 60s in background (Android parity).
                    if store.appLockEnabled, let at = backgroundAt,
                       Date().timeIntervalSince(at) > 60 {
                        locked = true
                    }
                    backgroundAt = nil
                default:
                    break
                }
            }
        }
    }
}

/// PIN + optional Face ID / Touch ID unlock (LocalAuthentication).
struct LockView: View {
    @EnvironmentObject var store: Store
    var onUnlock: () -> Void
    @State private var pin = ""
    @State private var error = ""

    var body: some View {
        ZStack {
            GlassBackground()
            VStack(spacing: 16) {
                LogoHeader()
                Text("App Locked")
                    .font(.montserrat(30, weight: .semibold))
                Text("PIN podunga")
                    .font(.montserrat(15)).foregroundStyle(.secondary)
                SecureField("PIN", text: $pin)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 320)
                #if os(iOS)
                    .keyboardType(.numberPad)
                #endif
                    .onChange(of: pin) { _, v in
                        pin = String(v.filter { $0.isNumber }.prefix(8))
                    }
                    .onSubmit { tryPin() }
                if !error.isEmpty {
                    Text(error).font(.montserrat(13))
                        .foregroundStyle(Color(red: 0.85, green: 0.30,
                                               blue: 0.28))
                        .multilineTextAlignment(.center)
                }
                Button("Unlock") { tryPin() }
                    .font(.montserrat(13, weight: .bold)).tracking(1)
                    .foregroundStyle(Color.onSilver)
                    .frame(maxWidth: 320).padding(.vertical, 13)
                    .background(Color.silver)
                if store.biometricEnabled {
                    Button { tryBiometric() } label: {
                        Label(biometricLabel, systemImage: "faceid")
                            .font(.montserrat(12, weight: .semibold))
                            .tracking(1)
                            .frame(maxWidth: 320).padding(.vertical, 12)
                    }
                    .buttonStyle(.plain)
                    .overlay(Rectangle().stroke(Color.silver.opacity(0.4)))
                }
            }
            .padding(28)
        }
    }

    private var biometricLabel: String {
        let ctx = LAContext()
        var err: NSError?
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                  error: &err)
        switch ctx.biometryType {
        case .faceID: return "FACE ID UNLOCK"
        case .touchID: return "TOUCH ID UNLOCK"
        default: return "BIOMETRIC UNLOCK"
        }
    }

    private func tryPin() {
        if store.checkPin(pin) {
            pin = ""; error = ""; onUnlock()
        } else {
            error = "Wrong PIN. Thirumba try pannunga."
        }
    }

    private func tryBiometric() {
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics, error: &err) else {
            error = "Biometric indha phone-la available illa. PIN podunga."
            return
        }
        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                           localizedReason:
                            "GREYFRAME CRM unlock panna") { ok, _ in
            DispatchQueue.main.async {
                if ok {
                    pin = ""; error = ""; onUnlock()
                } else {
                    error = "Biometric unlock aagala. PIN podunga."
                }
            }
        }
    }
}


/// Android v3.1.6 splash: 1st style gentle fade/scale, dark glow,
/// thin tapered line centre->sides, tagline typing. Tap skip, no lag
/// (content loads behind it).
struct SplashView: View {
    var onDone: () -> Void
    @State private var scale: CGFloat = 0.94
    @State private var opacity: Double = 0
    @State private var lineWidth: CGFloat = 0
    @State private var typed = ""
    private let tagline = "TURNING MOMENTS INTO TIMELESS MEMORIES"
    var body: some View {
        ZStack {
            Color(red: 0.02, green: 0.02, blue: 0.03).ignoresSafeArea()
            RadialGradient(colors: [Color.white.opacity(0.14), .clear],
                           center: .center, startRadius: 10, endRadius: 420)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                Text("GREYFRAME.in")
                    .font(.montserrat(34, weight: .bold)).tracking(2)
                    .foregroundStyle(Color.silverSoft)
                    .scaleEffect(scale).opacity(opacity)
                Capsule()
                    .fill(LinearGradient(colors: [.clear, Color.silverSoft, .clear],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: lineWidth, height: 2)
                    .shadow(color: Color.silver.opacity(0.8), radius: 6)
                Text(typed.isEmpty ? " " : typed)
                    .font(.montserrat(10, weight: .medium)).tracking(3)
                    .foregroundStyle(Color.silver)
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 28)
            }
            .padding(.horizontal, 32)
        }
        .contentShape(Rectangle())
        .onTapGesture { onDone() }
        .task {
            withAnimation(.easeOut(duration: 0.7)) {
                scale = 1; opacity = 1; lineWidth = 220
            }
            try? await Task.sleep(nanoseconds: 450_000_000)
            for ch in tagline {
                if Task.isCancelled { return }
                typed.append(ch)
                try? await Task.sleep(nanoseconds: 28_000_000)
            }
            try? await Task.sleep(nanoseconds: 450_000_000)
            onDone()
        }
    }
}
