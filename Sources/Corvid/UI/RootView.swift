import SwiftUI
import AppKit

struct RootView: View {
    @EnvironmentObject private var model: MailModel
    @EnvironmentObject private var preferences: Preferences
    @State private var sidebarVisible = true
    @Environment(\.colorScheme) private var colorScheme
    private let sidebarWidth: CGFloat = 236

    var body: some View {
        HStack(spacing: 0) {
            if sidebarVisible {
                Sidebar(isVisible: $sidebarVisible)
                    .frame(width: sidebarWidth)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }

            VStack(spacing: 0) {
                TopBar(sidebarVisible: $sidebarVisible)

                Group {
                    if model.accounts.isEmpty {
                        OnboardingCard()
                    } else {
                        HStack(spacing: 0) {
                            MessageList()
                                .frame(width: 336)
                            Rectangle()
                                .fill(Theme.hairline)
                                .frame(width: 1)
                            ReaderPane()
                        }
                    }
                }
            }
        }
        .background(backdrop)
        .ignoresSafeArea(.container, edges: .top)
        .frame(minWidth: 1080, minHeight: 680)
        .animation(.smooth(duration: 0.22), value: sidebarVisible)
        .background(WindowConfigurator())
        .toast(
            isPresenting: Binding(
                get: { model.status != nil },
                set: { if !$0 { model.status = nil } }
            ),
            duration: 5,
            tapToDismiss: true,
            offsetY: -24,
            alert: {
                AlertToast(
                    displayMode: .banner(.slide),
                    type: .regular,
                    title: model.status
                )
            }
        )
        .sheet(item: $model.accountEditor) { account in
            AccountEditor(account: account)
                .environmentObject(model)
        }
        .sheet(item: $model.draft) { draft in
            ComposeSheet(draft: draft)
                .environmentObject(model)
        }
        .confirmationDialog(
            model.pendingDeleteIsPermanent ? "Delete this message permanently?" : "Move this message to Trash?",
            isPresented: Binding(
                get: { model.pendingDelete != nil },
                set: { if !$0 { model.pendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(model.pendingDeleteIsPermanent ? "Delete permanently" : "Move to Trash", role: .destructive) {
                model.confirmPendingDelete()
            }
            Button("Cancel", role: .cancel) {
                model.pendingDelete = nil
            }
        } message: {
            if let message = model.pendingDelete {
                if model.pendingDeleteIsPermanent {
                    Text("\"\(message.subject)\" is already in Trash. Deleting it removes it from the server and cannot be undone.")
                } else {
                    Text("\"\(message.subject)\" will move to the Trash folder on \(message.folderPath).")
                }
            }
        }
        .task {
            await model.bootstrap()
            updateDockBadge()
        }
        .onChange(of: model.unreadCount) { _, _ in
            updateDockBadge()
        }

    }

    private func updateDockBadge() {
        let unread = model.unreadCount
        NSApp.dockTile.badgeLabel = unread > 0 ? "\(unread)" : nil
    }

    /// The animated character field is part of the app's identity, but it sits
    /// under a dark scrim and behind quiet panes so it reads as atmosphere
    /// rather than decoration competing with the mail.
    private var backdrop: some View {
        ZStack {
            Theme.base

            if colorScheme == .light {
                // The character field turns into grey speckle on paper, so the
                // light theme gets a quiet warm wash instead.
                LinearGradient(
                    colors: [Color(hex: "FBFAF7"), Theme.base],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [Theme.warmFill.opacity(0.34), .clear],
                    center: .topTrailing,
                    startRadius: 20,
                    endRadius: 820
                )
            } else if preferences.showASCII {
                GradientASCIIView(
                    colors: Preferences.palette(id: preferences.backdropPalette),
                    shape: preferences.backdropShape
                )
                .opacity(0.55 + 0.40 * preferences.asciiIntensity)
            } else {
                LinearGradient(
                    colors: [Theme.sidebar, Theme.base],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            LinearGradient(
                colors: [Theme.shade(0.03), Theme.shade(0.24)],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Top bar

private struct TopBar: View {
    @Binding var sidebarVisible: Bool
    @EnvironmentObject private var model: MailModel
    @EnvironmentObject private var preferences: Preferences
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openSettings) private var openSettings
    @FocusState private var searchFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            if !sidebarVisible {
                IconGlassButton(symbol: "panel-left", help: "Show sidebar") {
                    withAnimation(.smooth(duration: 0.22)) { sidebarVisible = true }
                }
            }

            Spacer(minLength: 16)

            searchField

            Spacer(minLength: 16)

            if model.isRefreshing {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 28, height: 28)
            } else {
                IconGlassButton(symbol: "refresh-cw", help: "Refresh (⇧⌘R)") {
                    Task { await model.refresh() }
                }
            }

            IconGlassButton(symbol: "square-pen", help: "New message (⌘N)") {
                model.composeNew()
            }

            IconGlassButton(
                symbol: colorScheme == .light ? "moon" : "sun",
                help: colorScheme == .light ? "Switch to the dark theme" : "Switch to the light theme"
            ) {
                preferences.appearance = colorScheme == .light ? "dark" : "light"
            }

            IconGlassButton(symbol: "settings", help: "Settings (⌘,)") {
                openSettings()
            }
        }
        .padding(.leading, sidebarVisible ? 16 : 76)
        .padding(.trailing, 14)
        .frame(height: 52)
        .background(WindowDragArea())
        .background(.ultraThinMaterial)
        .background(Theme.base.opacity(0.16))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }

    private var searchField: some View {
        HStack(spacing: 7) {
            LucideIcon(name: "search", size: 12, color: Theme.tertiary)
            TextField("Search mail", text: $model.searchText)
                .textFieldStyle(.plain)
                .font(Theme.ui(12.5))
                .foregroundStyle(Theme.text)
                .focused($searchFocused)
            if !model.searchText.isEmpty {
                Button {
                    model.searchText = ""
                } label: {
                    LucideIcon(name: "circle-x", size: 12, color: Theme.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .frame(width: 264)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Theme.ink(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 0.8)
        )
        .onReceive(NotificationCenter.default.publisher(for: .focusSearch)) { _ in
            searchFocused = true
        }
    }
}

// MARK: - Onboarding

private struct OnboardingCard: View {
    @EnvironmentObject private var model: MailModel

    var body: some View {
        VStack(spacing: 18) {
            BrandMark(size: 62, color: Theme.ink(0.92))

            VStack(spacing: 8) {
                Text("Bring your own mail")
                    .font(Fonts.redaction(26))
                    .foregroundStyle(Theme.text)
                Text("Any IMAP mailbox on any domain — your own, Gmail, iCloud, Fastmail. Passwords stay in the macOS Keychain.")
                    .font(Theme.ui(13))
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .frame(maxWidth: 380)
            }

            Button {
                model.addAccount()
            } label: {
                HStack(spacing: 7) {
                    LucideIcon(name: "plus", size: 11.5, color: Theme.onAccent)
                    Text("Add an account")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.top, 4)

            Text("⌘, for settings")
                .font(Theme.ui(11))
                .foregroundStyle(Theme.tertiary)
        }
        .padding(.vertical, 34)
        .padding(.horizontal, 34)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.list.opacity(0.94))
    }
}
