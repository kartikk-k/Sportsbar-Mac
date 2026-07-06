import SwiftUI

/// A segmented pill-style tab bar with a white-20% highlight on the selected
/// tab, hairline dividers between unselected tabs, and an icon + label per tab.
/// Used for both the main sport selector and the settings sub-tabs so they look
/// identical.
struct PillTabBar<Tab: Hashable>: View {
    struct Item: Identifiable {
        let tab: Tab
        let title: String
        let symbol: String?
        var id: Int { title.hashValue }
    }

    let items: [Item]
    @Binding var selection: Tab
    var onSelect: ((Tab) -> Void)? = nil

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                if index > 0 { divider(at: index) }
                tab(item)
            }
        }
        .padding(4)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func tab(_ item: Item) -> some View {
        let isSelected = selection == item.tab
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) { selection = item.tab }
            onSelect?(item.tab)
        } label: {
            HStack(spacing: 6) {
                if let symbol = item.symbol {
                    Image(systemName: symbol).font(.system(size: 13, weight: .medium))
                }
                Text(item.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .fixedSize()
            }
            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.20))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Hairline between tabs, hidden when it touches the selected pill.
    @ViewBuilder
    private func divider(at index: Int) -> some View {
        let touchesSelected = selection == items[index].tab || selection == items[index - 1].tab
        Rectangle()
            .fill(Color.primary.opacity(0.12))
            .frame(width: 1, height: 16)
            .opacity(touchesSelected ? 0 : 1)
    }
}
