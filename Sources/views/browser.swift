import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct browser_view: View {
    @ObservedObject var model: vault_model
    @State private var picking = false
    @State private var photo_items: [PhotosPickerItem] = []
    @State private var naming = false
    @State private var new_name = ""
    @State private var renaming: vault_entry?
    @State private var deleting: vault_entry?
    @State private var preview: URL?
    @State private var sharing: URL?

    var body: some View {
        VStack(spacing: 16) {
            _00320_top()
            if let note = model.note {
                banner_view(note: note)
                    .onTapGesture { model.note = nil }
            }
            ScrollView {
                VStack(spacing: 8) {
                    if model.entries.isEmpty {
                        Text(model.busy ? "" : "empty folder")
                            .font(_00011_mono(12))
                            .foregroundStyle(palette.muted)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 32)
                    }
                    ForEach(model.entries) { entry in
                        _00321_row(entry)
                    }
                }
                .padding(2)
            }
            .refreshable { await model._00230_refresh() }
            if let stage = model.stage {
                HStack(spacing: 8) {
                    spinner_view().foregroundStyle(palette.gold)
                    Text(stage).font(_00011_mono(12)).foregroundStyle(palette.muted)
                }
                .frame(height: 24)
            }
            _00322_actions()
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): Task { await model._00240_import(urls) }
            case .failure(let error): model._00203_fail(error)
            }
        }
        .onChange(of: photo_items) { items in
            guard !items.isEmpty else { return }
            photo_items = []
            Task { await model._00242_import_photos(items) }
        }
        .alert("new folder", isPresented: $naming) {
            TextField("name", text: $new_name)
            Button("Create") {
                let wanted = new_name
                if !wanted.trimmingCharacters(in: .whitespaces).isEmpty { Task { await model._00243_new_folder(wanted) } }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }), presenting: renaming) { entry in
            TextField("name", text: $new_name)
            Button("Rename") {
                let wanted = new_name
                if !wanted.trimmingCharacters(in: .whitespaces).isEmpty { Task { await model._00244_rename(entry, wanted) } }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("delete", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { entry in
            Button(entry.is_dir ? "Delete folder and everything in it" : "Delete \(entry.name)", role: .destructive) {
                Task { await model._00245_delete(entry) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: Binding(get: { preview != nil }, set: { if !$0 { _00325_drop(preview); preview = nil } })) {
            if let preview { preview_view(url: preview).ignoresSafeArea() }
        }
        .sheet(isPresented: Binding(get: { sharing != nil }, set: { if !$0 { sharing = nil } })) {
            if let sharing { share_view(url: sharing) }
        }
    }

    func _00320_top() -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Button {
                    if model.path.isEmpty { model._00221_lock() } else { model._00232_back() }
                } label: {
                    Text(model.path.isEmpty ? glyph.lock : glyph.back)
                        .font(_00013_icon(16))
                        .foregroundStyle(palette.gold)
                        .frame(width: 40, height: 40)
                        .background(palette.card)
                        .overlay(Rectangle().stroke(palette.line, lineWidth: 2))
                }
                .buttonStyle(.plain)
                VStack(alignment: .leading, spacing: 2) {
                    Text((model.open_record?.name ?? "VAULT").uppercased())
                        .font(_00012_mono_bold(16))
                        .tracking(2)
                        .foregroundStyle(palette.gold)
                        .lineLimit(1)
                    Text("/" + model.path.map(\.name).joined(separator: "/"))
                        .font(_00011_mono(11))
                        .foregroundStyle(palette.muted)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                Spacer(minLength: 0)
                Button { model._00221_lock() } label: {
                    HStack(spacing: 6) {
                        Text(glyph.lock).font(_00013_icon(12))
                        Text("LOCK").font(_00012_mono_bold(11)).tracking(2)
                    }
                    .foregroundStyle(palette.bg)
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(palette.gold)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 8)
    }

    func _00321_row(_ entry: vault_entry) -> some View {
        Button {
            if entry.is_dir {
                model._00231_enter(entry)
            } else {
                Task { if let url = await model._00246_decrypt(entry) { preview = url } }
            }
        } label: {
            HStack(spacing: 12) {
                Text(entry.is_dir ? glyph.folder : glyph.file)
                    .font(_00013_icon(16))
                    .foregroundStyle(entry.is_dir ? palette.gold : palette.gold_dim)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.name)
                        .font(_00012_mono_bold(13))
                        .foregroundStyle(palette.text)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if !entry.is_dir {
                        Text(_00305_size(entry.size))
                            .font(_00011_mono(11))
                            .foregroundStyle(palette.muted)
                    }
                }
                Spacer(minLength: 0)
                if entry.is_dir {
                    Text(glyph.right).font(_00013_icon(12)).foregroundStyle(palette.gold_dim)
                }
            }
            .padding(12)
            .background(palette.card)
            .overlay(Rectangle().stroke(palette.line, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .disabled(model.busy)
        .contextMenu {
            if !entry.is_dir {
                Button {
                    Task { if let url = await model._00246_decrypt(entry) { preview = url } }
                } label: { Label("Open", systemImage: "eye") }
                Button {
                    Task { if let url = await model._00246_decrypt(entry) { sharing = url } }
                } label: { Label("Share / Save", systemImage: "square.and.arrow.up") }
            }
            Button {
                new_name = entry.name
                renaming = entry
            } label: { Label("Rename", systemImage: "pencil") }
            Button(role: .destructive) { deleting = entry } label: { Label("Delete", systemImage: "trash") }
        }
    }

    func _00322_actions() -> some View {
        HStack(spacing: 8) {
            Button { picking = true } label: { _00302_outline(glyph.file_import, "FILES") }
                .buttonStyle(.plain)
            PhotosPicker(selection: $photo_items, maxSelectionCount: 50, matching: .any(of: [.images, .videos])) {
                _00302_outline(glyph.photos, "PHOTOS")
            }
            .buttonStyle(.plain)
            Button {
                new_name = ""
                naming = true
            } label: { _00302_outline(glyph.folder_plus, "FOLDER") }
                .buttonStyle(.plain)
        }
        .disabled(model.busy)
        .opacity(model.busy ? 0.5 : 1)
    }

    func _00325_drop(_ url: URL?) {
        guard let url else { return }
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}
