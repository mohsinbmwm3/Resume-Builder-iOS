import SwiftUI

/// A cloud button for the toolbar of every tab. It only appears when signed in, and shows the state at a glance:
/// a dot when changes are waiting, a spinner while syncing, a red mark if the last sync failed, a check when up to date.
struct SyncToolbar: ToolbarContent {
    var placement: ToolbarItemPlacement = .topBarTrailing
    @ObservedObject private var account = AccountStore.shared

    var body: some ToolbarContent {
        if account.isSignedIn {
            ToolbarItem(placement: placement) { SyncButton() }
        }
    }
}

struct SyncButton: View {
    @ObservedObject private var sync = SyncEngine.shared
    @ObservedObject private var account = AccountStore.shared

    var body: some View {
        Button {
            Task { await sync.syncNow() }
        } label: {
            icon
        }
        .disabled(sync.status == .syncing)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("sync-button")
        .task { sync.refreshStatus() }
        .onChange(of: account.user?.id) { _, _ in sync.refreshStatus() }
    }

    @ViewBuilder
    private var icon: some View {
        switch sync.status {
        case .syncing:
            ProgressView()
        case .failed:
            Image(systemName: "exclamationmark.icloud").foregroundStyle(.red)
        case .idle:
            if sync.pendingChanges > 0 {
                Image(systemName: "icloud.and.arrow.up")
                    .overlay(alignment: .topTrailing) {
                        Circle().fill(Color.orange).frame(width: 9, height: 9).offset(x: 4, y: -3)
                    }
            } else {
                Image(systemName: "checkmark.icloud")
            }
        }
    }

    private var accessibilityText: String {
        switch sync.status {
        case .syncing: return "Syncing"
        case .failed(let message): return "Sync failed. \(message) Tap to try again."
        case .idle:
            if sync.pendingChanges > 0 {
                return "Sync now. \(sync.pendingChanges) \(sync.pendingChanges == 1 ? "change" : "changes") waiting."
            }
            return "Up to date. Tap to sync now."
        }
    }
}
