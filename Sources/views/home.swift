import SwiftUI
import UniformTypeIdentifiers

enum home_mode {
    case list
    case create
    case add
    case unlock
}

enum picker_mode {
    case create_parent
    case add_folder
}

struct home_view: View {
    @ObservedObject var model: vault_model
    @State private var mode = home_mode.list
    @State private var kind = vault_kind.app
    @State private var name = ""
    @State private var password = ""
    @State private var repeat_password = ""
    @State private var server_url = ""
    @State private var server_user = ""
    @State private var server_password = ""
    @State private var chosen: vault_record?
    @State private var picking = false
    @State private var picker = picker_mode.add_folder
    @State private var forgetting: vault_record?

    var body: some View {
        VStack(spacing: 16) {
            _00310_header()
            if let note = model.note {
                banner_view(note: note) { model.note = nil }
            }
            ScrollView {
                VStack(spacing: 16) {
                    switch mode {
                    case .list: _00311_list()
                    case .create: _00312_create()
                    case .add: _00313_add()
                    case .unlock: _00314_unlock()
                    }
                }
                .padding(2)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
            if case .failure(let error) = result { model._00203_fail(error) }
            guard case .success(let urls) = result, let url = urls.first else { return }
            if picker == .create_parent {
                let wanted = name.trimmingCharacters(in: .whitespaces)
                let pass = password
                Task {
                    await model._00211_create_in_folder(url, name: wanted, password: pass)
                    if model.session != nil { _00316_reset() }
                }
            } else {
                model._00212_add_folder(url)
                if model.note?.ok == true { _00316_reset() }
            }
        }
        .confirmationDialog("remove vault", isPresented: Binding(get: { forgetting != nil }, set: { if !$0 { forgetting = nil } }), presenting: forgetting) { record in
            if record.kind == .app {
                Button("Delete vault and all its files", role: .destructive) { model._00214_forget(record, erase: true) }
            } else {
                Button("Remove from list (files stay)", role: .destructive) { model._00214_forget(record, erase: false) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { record in
            Text(record.kind == .app ? "\(record.name) lives only inside this app. Deleting it erases it for good."
                                     : "\(record.name) stays where it is. You can add it again later.")
        }
    }

    func _00310_header() -> some View {
        _00306_header(glyph.vault, "VAULT", "gocryptfs vaults, your keys")
    }

    func _00311_list() -> some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                Button { _00319_leave(); mode = .create } label: { _00302_outline(glyph.plus, "NEW VAULT") }
                    .buttonStyle(flat_button_style())
                Button { _00319_leave(); mode = .add } label: { _00302_outline(glyph.folder_open, "ADD EXISTING") }
                    .buttonStyle(flat_button_style())
            }
            if model.records.isEmpty {
                _00304_hint("no vaults yet. make a new one, or add a folder made with gocryptfs -init.")
            }
            ForEach(model.records) { record in
                HStack(spacing: 0) {
                    Button {
                        chosen = record
                        password = ""
                        model.note = nil
                        mode = .unlock
                    } label: {
                        row_view(icon: record.icon, title: record.name, detail: record.place)
                    }
                    .buttonStyle(flat_button_style())
                    .accessibilityHint("Opens the password screen")
                    _00323_more(record.name) { _00324_record_menu(record) }
                }
                ._00308_card()
                .contextMenu { _00324_record_menu(record) }
            }
        }
    }

    func _00324_record_menu(_ record: vault_record) -> some View {
        Button(role: .destructive) { forgetting = record } label: {
            Label(record.kind == .app ? "Delete vault" : "Remove from list", systemImage: "trash")
        }
    }

    func _00312_create() -> some View {
        let clean = name.trimmingCharacters(in: .whitespaces)
        let ready = !clean.isEmpty && !clean.contains("/") && password.count >= 8 && password == repeat_password
            && (kind != .server || URL(string: server_url)?.scheme?.hasPrefix("http") == true)
        return VStack(spacing: 16) {
            _00300_label("WHERE")
            HStack(spacing: 8) {
                _00301_chip("IN APP", selected: kind == .app) { kind = .app }
                _00301_chip("FILES", selected: kind == .files) { kind = .files }
                _00301_chip("SERVER", selected: kind == .server) { kind = .server }
            }
            _00304_hint(_00315_where_hint())
            field_view(label: "NAME", text: $name, placeholder: "photos")
            if kind == .server { _00317_server_fields() }
            field_view(label: "VAULT PASSWORD", text: $password, secret: true, placeholder: "8 characters or more")
            field_view(label: "REPEAT", text: $repeat_password, secret: true)
            if !repeat_password.isEmpty && password != repeat_password {
                Text("passwords do not match")
                    .font(_00011_mono(12))
                    .foregroundStyle(palette.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            _00304_hint("there is no reset. if you forget this password the files are gone.")
            Button {
                if kind == .files {
                    picker = .create_parent
                    picking = true
                } else {
                    var record = vault_record(name: clean, kind: kind)
                    if kind == .server {
                        record.url = server_url.trimmingCharacters(in: .whitespaces)
                        record.user = server_user
                    }
                    let pass = password
                    let dav_pass = server_password
                    Task {
                        await model._00210_create(record, password: pass, server_password: dav_pass)
                        if model.session != nil { _00316_reset() }
                    }
                }
            } label: {
                _00303_primary(glyph.key, model.busy ? "MAKING KEYS" : (kind == .files ? "PICK FOLDER" : "CREATE"), busy: model.busy)
            }
            .buttonStyle(flat_button_style(busy: model.busy))
            .disabled(!ready || model.busy)
            Button { _00319_leave() } label: { _00302_outline(glyph.back, "CANCEL") }
                .buttonStyle(flat_button_style())
                .disabled(model.busy)
        }
    }

    func _00313_add() -> some View {
        VStack(spacing: 16) {
            _00300_label("WHERE")
            HStack(spacing: 8) {
                _00301_chip("FILES", selected: kind != .server) { kind = .files }
                _00301_chip("SERVER", selected: kind == .server) { kind = .server }
            }
            if kind == .server {
                field_view(label: "NAME", text: $name, placeholder: "photos")
                _00317_server_fields()
                _00304_hint("address of the vault folder itself, the one holding gocryptfs.conf.")
                Button {
                    let record_name = name.trimmingCharacters(in: .whitespaces)
                    let url = server_url.trimmingCharacters(in: .whitespaces)
                    let user = server_user
                    let pass = server_password
                    Task {
                        await model._00213_add_server(name: record_name.isEmpty ? (URL(string: url)?.lastPathComponent ?? "vault") : record_name,
                                                      url: url, user: user, password: pass)
                        if model.note?.ok == true { _00316_reset() }
                    }
                } label: {
                    _00303_primary(glyph.server, model.busy ? "CHECKING" : "ADD", busy: model.busy)
                }
                .buttonStyle(flat_button_style(busy: model.busy))
                .disabled(URL(string: server_url)?.scheme?.hasPrefix("http") != true || model.busy)
            } else {
                _00304_hint("pick the vault folder itself, the one holding gocryptfs.conf. icloud drive, on my iphone or any files provider works.")
                Button {
                    picker = .add_folder
                    picking = true
                } label: {
                    _00303_primary(glyph.folder_open, "PICK FOLDER", busy: false)
                }
                .buttonStyle(flat_button_style())
            }
            Button { _00319_leave() } label: { _00302_outline(glyph.back, "CANCEL") }
                .buttonStyle(flat_button_style())
                .disabled(model.busy)
        }
    }

    func _00314_unlock() -> some View {
        VStack(spacing: 16) {
            if let record = chosen {
                row_view(icon: record.icon, title: record.name, detail: record.place)
                    ._00308_card(palette.gold)
                field_view(label: "PASSWORD", text: $password, secret: true)
                    .onSubmit { _00318_unlock(record) }
                Button { _00318_unlock(record) } label: {
                    _00303_primary(glyph.unlock, model.busy ? "UNLOCKING" : "UNLOCK", busy: model.busy)
                }
                .buttonStyle(flat_button_style(busy: model.busy))
                .disabled(password.isEmpty || model.busy)
            }
            Button { _00319_leave() } label: { _00302_outline(glyph.back, "BACK") }
                .buttonStyle(flat_button_style())
                .disabled(model.busy)
        }
    }

    func _00315_where_hint() -> String {
        switch kind {
        case .app: return "kept inside this app. also shows in files > on my iphone > Vault."
        case .files: return "you pick a folder in files (icloud drive, on my iphone...). the vault goes in a new folder with this name."
        case .server: return "webdav address of the new vault folder, e.g. http://server:8080/vaults/photos"
        }
    }

    func _00316_reset() {
        mode = .list
        name = ""
        password = ""
        repeat_password = ""
        server_url = ""
        server_user = ""
        server_password = ""
        chosen = nil
        kind = .app
    }

    func _00319_leave() {
        model.note = nil
        _00316_reset()
    }

    func _00317_server_fields() -> some View {
        VStack(spacing: 16) {
            field_view(label: "WEBDAV ADDRESS", text: $server_url, placeholder: "http://server:8080/vaults/photos")
                .keyboardType(.URL)
            field_view(label: "SERVER USER", text: $server_user)
            field_view(label: "SERVER PASSWORD", text: $server_password, secret: true)
        }
    }

    func _00318_unlock(_ record: vault_record) {
        let pass = password
        Task {
            if await model._00215_unlock(record, password: pass) {
                password = ""
                mode = .list
                chosen = nil
            }
        }
    }
}
