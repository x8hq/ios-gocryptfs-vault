import SwiftUI

func _00305_size(_ bytes: Int64) -> String {
    let units = ["B", "KB", "MB", "GB", "TB"]
    var value = Double(bytes)
    var unit = 0
    while value >= 1024 && unit < units.count - 1 {
        value /= 1024
        unit += 1
    }
    return unit == 0 ? "\(bytes) B" : String(format: "%.1f %@", value, units[unit])
}

func _00323_more<Items: View>(_ name: String, @ViewBuilder items: () -> Items) -> some View {
    Menu(content: items) {
        _00309_icon(glyph.more, 16)
            .foregroundStyle(palette.gold)
            .frame(width: 44)
            .frame(minHeight: 44, maxHeight: .infinity)
            .contentShape(Rectangle())
    }
    .accessibilityLabel("More for \(name)")
}
