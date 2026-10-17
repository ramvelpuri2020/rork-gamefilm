import AuthenticationServices
import SwiftUI

struct SignInView: View {
    @Environment(AuthManager.self) private var auth
    @State private var appeared = false

    var body: some View {
        @Bindable var auth = auth
        ZStack {
            Theme.canvas.ignoresSafeArea()
            VStack(spacing: 0) {
                Spacer()
                hero
                Spacer()
                buttons
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                Text("Your film, throws and progress are saved to your account and synced across devices.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                    .padding(.bottom, 24)
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 16)
        }
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.85)) { appeared = true }
        }
        .alert("Sign in failed", isPresented: $auth.showError) {
            Button("OK") {}
        } message: {
            Text(auth.errorMessage)
        }
    }

    private var hero: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 96, height: 96)
                    .shadow(color: Theme.accent.opacity(0.35), radius: 24, y: 10)
                Image(systemName: "football.fill")
                    .font(.system(size: 42, weight: .bold))
                    .foregroundStyle(.white)
                    .rotationEffect(.degrees(-20))
            }
            VStack(spacing: 8) {
                Text("GameFilm")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                Text("Next-gen stats from any clip.\nSpeed, routes, cuts and throws, tracked live.")
                    .font(.body)
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: 8) {
                featurePill("bolt.fill", "Live MPH")
                featurePill("point.topleft.down.to.point.bottomright.curvepath.fill", "Route depth")
                featurePill("football.fill", "QB arcs")
            }
        }
        .padding(.horizontal, 24)
    }

    private func featurePill(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
            Text(text).font(.caption.weight(.semibold)).foregroundStyle(Theme.ink)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Theme.card, in: .capsule)
        .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            Button {
                Task { await auth.signIn(provider: "apple") }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "apple.logo").font(.title3.weight(.semibold))
                    Text("Continue with Apple")
                }
            }
            .buttonStyle(PrimaryButtonStyle(tint: Theme.ink))
            .disabled(auth.isSigningIn)

            Button {
                Task { await auth.signIn(provider: "google") }
            } label: {
                HStack(spacing: 8) {
                    GoogleMark()
                    Text("Continue with Google")
                }
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(auth.isSigningIn)
        }
        .overlay {
            if auth.isSigningIn {
                ProgressView()
                    .padding(14)
                    .background(Theme.card, in: .circle)
                    .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: auth.isSigningIn)
    }
}

/// A compact four-colour "G" drawn with system shapes, so no asset is needed.
private struct GoogleMark: View {
    var body: some View {
        ZStack {
            Circle().trim(from: 0.05, to: 0.30).stroke(Color(red: 0.92, green: 0.26, blue: 0.21), lineWidth: 4)
            Circle().trim(from: 0.30, to: 0.55).stroke(Color(red: 0.98, green: 0.74, blue: 0.02), lineWidth: 4)
            Circle().trim(from: 0.55, to: 0.80).stroke(Color(red: 0.20, green: 0.66, blue: 0.33), lineWidth: 4)
            Circle().trim(from: 0.80, to: 0.95).stroke(Color(red: 0.26, green: 0.52, blue: 0.96), lineWidth: 4)
            Rectangle()
                .fill(Color(red: 0.26, green: 0.52, blue: 0.96))
                .frame(width: 9, height: 4)
                .offset(x: 4.5)
        }
        .frame(width: 18, height: 18)
        .rotationEffect(.degrees(-10))
        .accessibilityHidden(true)
    }
}
