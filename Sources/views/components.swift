import SwiftUI

func _00300_label(_ text: String) -> some View {
    Text(text)
        .font(_00012_mono_bold(11))
        .tracking(2)
        .foregroundStyle(palette.muted)
        .frame(maxWidth: .infinity, alignment: .leading)
}

func _00301_chip(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Text(label)
            .font(_00012_mono_bold(12))
            .tracking(2)
            .foregroundStyle(selected ? palette.bg : palette.gold)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(selected ? palette.gold : palette.card)
            .overlay(Rectangle().stroke(selected ? palette.gold : palette.line, lineWidth: 2))
    }
    .buttonStyle(.plain)
}

func _00302_outline(_ icon: String, _ label: String) -> some View {
    HStack(spacing: 8) {
        Text(icon).font(_00013_icon(14))
        Text(label).font(_00012_mono_bold(12)).tracking(1)
    }
    .foregroundStyle(palette.gold)
    .frame(maxWidth: .infinity)
    .frame(height: 48)
    .background(palette.card)
    .overlay(Rectangle().stroke(palette.gold, lineWidth: 2))
}

func _00303_primary(_ icon: String, _ label: String, busy: Bool) -> some View {
    HStack(spacing: 12) {
        if busy {
            spinner_view()
        } else {
            Text(icon).font(_00013_icon(16))
        }
        Text(label)
            .font(_00012_mono_bold(16))
            .tracking(2)
    }
    .foregroundStyle(palette.bg)
    .frame(maxWidth: .infinity)
    .frame(height: 56)
    .background(busy ? palette.gold_dim : palette.gold)
}

func _00304_hint(_ text: String) -> some View {
    Text(text)
        .font(_00011_mono(12))
        .foregroundStyle(palette.muted)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(palette.card)
        .overlay(Rectangle().stroke(palette.line, lineWidth: 2))
}

struct field_view: View {
    let label: String
    @Binding var text: String
    var secret = false
    var placeholder = ""

    var body: some View {
        VStack(spacing: 8) {
            _00300_label(label)
            Group {
                if secret {
                    SecureField("", text: $text, prompt: Text(placeholder).foregroundColor(palette.line))
                } else {
                    TextField("", text: $text, prompt: Text(placeholder).foregroundColor(palette.line))
                }
            }
            .font(_00011_mono(14))
            .foregroundStyle(palette.text)
            .tint(palette.gold)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(.horizontal, 12)
            .frame(height: 48)
            .background(palette.card)
            .overlay(Rectangle().stroke(palette.line, lineWidth: 2))
        }
    }
}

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

struct banner_view: View {
    let note: banner

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(note.ok ? glyph.check : glyph.warn)
                .font(_00013_icon(14))
                .foregroundStyle(note.ok ? palette.gold : palette.red)
                .frame(width: 16)
            Text(note.text)
                .font(_00011_mono(12))
                .foregroundStyle(palette.text)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(palette.card)
        .overlay(Rectangle().stroke(note.ok ? palette.line : palette.red, lineWidth: 2))
    }
}
