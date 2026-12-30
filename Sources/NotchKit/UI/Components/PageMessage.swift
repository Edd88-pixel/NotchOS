import SwiftUI

/// Centered state for a page: one symbol, one line, an optional action.
struct PageMessage<Action: View>: View {
    let symbol: String
    let title: String
    @ViewBuilder let action: Action

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            action
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
