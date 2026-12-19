import BobukUI
import SwiftUI
import CalendarCore

/// Day · Week · Month · Year in the header; the letters switch views from the keyboard.
struct ScheduleTabs: View {
    let mode: ScheduleViewMode
    let onSelect: (ScheduleViewMode) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ScheduleViewMode.allCases, id: \.self) { item in
                let active = item == mode
                Button { onSelect(item) } label: {
                    HStack(spacing: 5) {
                        Text(item.keyLabel).scaledFont(size: 9, weight: .semibold, design: .monospaced)
                        Text(item.title).scaledFont(size: 11, weight: active ? .semibold : .regular)
                    }
                    .foregroundStyle(active ? Color.tingAmber : Color.tingMuted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 5).fill(active ? Color.tingAmber.opacity(0.18) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .help("\(item.title) · \(item.keyLabel)")
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color.tingInk.opacity(0.05)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Schedule view")
    }
}
