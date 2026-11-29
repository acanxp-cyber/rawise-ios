import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

#if os(iOS)
import UIKit
#endif

struct DataView: View {
    @Environment(AppState.self) private var store

    @State private var showImporter = false
    @State private var busy = false
    @State private var errorText: String?
    @State private var pending: GreenButtonData?
    @State private var manual = [String](repeating: "", count: 12)
    @State private var photoItem: PhotosPickerItem?
    @State private var photoNote = false
    @State private var billImage: Data?
    @State private var showCamera = false

    var body: some View {
        let model = store.model
        ScrollView {
            VStack(spacing: 14) {
                sourceCard(model)
                importCard
                if let pending { previewCard(pending) }
                photoCard
                manualCard
                evCard
                NoteText(text: L.s("data.import.privacy"))
            }
            .padding(16)
        }
        .background(Palette.group)
        .navigationTitle(L.s("page.data"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                LanguageButton()
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.commaSeparatedText, .xml, .plainText, .data],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { load(url) }
            case .failure:
                errorText = L.s("err.unreadable")
            }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    billImage = data
                    photoNote = true
                }
            }
        }
        .billCamera(isPresented: $showCamera) { data in
            billImage = data
            photoNote = true
        }
    }

    // MARK: - Where the numbers come from

    private func sourceCard(_ model: Model) -> some View {
        let meta = model.data
        return Card(title: L.s("data.source.title"), detail: L.s("data.source.detail")) {
            VStack(alignment: .leading, spacing: 8) {
                KeyValueRow(key: L.s("data.source.label"), value: sourceLabel(meta))
                if meta.kind == .file {
                    KeyValueRow(key: L.s("data.source.range"), value: meta.from.map { from in
                        "\(from) – \(meta.to ?? from)"
                    } ?? L.s("data.source.fullYear"))
                    if let minutes = meta.intervalMinutes {
                        KeyValueRow(key: L.s("data.source.detailLevel"), value: L.f("data.source.minutes", ["v": String(minutes)]))
                    }
                    KeyValueRow(
                        key: L.s("data.source.months"),
                        value: L.f("data.source.ofTwelve", ["v": String(meta.months.count)])
                    )
                } else {
                    KeyValueRow(key: L.s("data.source.range"), value: L.s("data.source.fullYear"))
                }

                if let warnings = warningText(meta) {
                    Text(warnings)
                        .font(.caption)
                        .foregroundStyle(Palette.cost)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if meta.kind != .sample {
                    Button(L.s("data.source.reset")) {
                        store.setDataSource(.sample)
                        pending = nil
                    }
                    .font(.footnote)
                }
            }
        }
    }

    private func sourceLabel(_ meta: DataMeta) -> String {
        switch meta.kind {
        case .file: return L.f("data.source.file", ["name": meta.fileName ?? "—"])
        case .manual: return L.s("data.source.manual")
        case .sample: return L.s("data.source.sample")
        }
    }

    private func warningText(_ meta: DataMeta) -> String? {
        var parts: [String] = []
        if meta.coverage < 0.97 && meta.kind == .file {
            parts.append(L.s("warn.gaps"))
        }
        if meta.kind == .file && meta.months.count < 12 {
            let missing = (1...12).filter { !meta.months.contains($0) }
            if !missing.isEmpty {
                let names = Fmt.monthNames()
                parts.append(L.f("data.source.missing", [
                    "months": missing.map { names[$0 - 1] }.joined(separator: ", "),
                ]))
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    // MARK: - Import

    private var importCard: some View {
        Card(title: L.s("data.import.title"), detail: L.s("data.import.detail")) {
            VStack(spacing: 10) {
                ImportButton(
                    icon: "doc.badge.plus",
                    title: L.s("data.import.file"),
                    hint: L.s("data.import.fileHint")
                ) {
                    errorText = nil
                    showImporter = true
                }

                #if os(iOS)
                ImportButton(
                    icon: "camera",
                    title: L.s("photo.camera"),
                    hint: L.s("data.import.imageHint")
                ) {
                    errorText = nil
                    showCamera = true
                }

                PhotosPicker(selection: $photoItem, matching: .images) {
                    ImportLabel(
                        icon: "photo.on.rectangle",
                        title: L.s("photo.library"),
                        hint: L.s("data.import.imageHint")
                    )
                }
                .buttonStyle(.plain)
                #endif

                if busy {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(L.s("data.import.reading")).font(.caption).foregroundStyle(.secondary)
                    }
                }

                if let errorText {
                    Text(errorText)
                        .font(.footnote)
                        .foregroundStyle(Palette.cost)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if photoNote {
                    // A bill shows a monthly total, never the 15-minute readings a plan comparison needs.
                    // Rather than pretend otherwise, the photo is kept and the grid goes right under it.
                    Text(L.s("data.import.imageNote"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Text(L.s("data.import.formats"))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func previewCard(_ data: GreenButtonData) -> some View {
        Card(title: L.s("data.preview.title"), detail: data.fileName) {
            VStack(alignment: .leading, spacing: 8) {
                KeyValueRow(key: L.s("data.preview.rows"), value: Fmt.wholeNumber(Double(data.rows)))
                KeyValueRow(key: L.s("data.source.range"), value: "\(data.from ?? "—") – \(data.to ?? "—")")
                KeyValueRow(key: L.s("overview.usage"), value: Fmt.kwh(data.totalKwh))

                Button {
                    store.setDataSource(.file(GreenButtonFile(fileName: data.fileName, data: data)))
                    self.pending = nil
                } label: {
                    Text(L.s("data.preview.use")).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button(L.s("data.preview.remove")) { self.pending = nil }
                    .font(.footnote)
            }
        }
    }

    @ViewBuilder
    private var photoCard: some View {
        #if os(iOS)
        if let data = billImage, let image = UIImage(data: data) {
            Card(title: L.s("data.import.imageTitle"), detail: L.s("data.import.imageNote")) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                Button(L.s("data.preview.remove")) { billImage = nil }
                    .font(.footnote)
            }
        }
        #endif
    }

    // MARK: - Manual entry

    private var manualTotal: Double {
        manual.reduce(0) { $0 + (Double($1) ?? 0) }
    }

    private var manualCard: some View {
        let names = Fmt.monthNames(long: true)
        return Card(title: L.s("data.manual.title"), detail: L.s("data.manual.detail")) {
            VStack(spacing: 10) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                    ForEach(0..<12, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(names[index])
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            TextField(L.s("data.manual.empty"), text: $manual[index])
                                .textFieldStyle(.roundedBorder)
                                .numericKeyboard()
                        }
                    }
                }

                HStack {
                    Button {
                        store.setDataSource(.manual(monthlyKwh: manual.map { Double($0) ?? 0 }))
                    } label: {
                        Text(L.s("data.manual.use"))
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(manualTotal <= 0)

                    Button(L.s("data.manual.clear")) {
                        manual = [String](repeating: "", count: 12)
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    Text(L.f("data.manual.total", ["v": Fmt.kwh(manualTotal)]))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
    }

    // MARK: - The car

    private var evCard: some View {
        Card(title: L.s("data.ev.title"), detail: L.s("data.ev.body")) {
            VStack(alignment: .leading, spacing: 10) {
                Toggle(isOn: Binding(
                    get: { store.profile.ev },
                    set: { value in store.setProfile { $0.ev = value } }
                )) {
                    Text(L.s("settings.ev")).font(.subheadline)
                }

                if store.profile.ev {
                    stepper(
                        label: L.s("settings.chargeStart"),
                        value: "\(Fmt.hourLabel(store.profile.chargeStartHour))",
                        onMinus: {
                            store.setProfile { $0.chargeStartHour = ($0.chargeStartHour + 23) % 24 }
                        },
                        onPlus: {
                            store.setProfile { $0.chargeStartHour = ($0.chargeStartHour + 1) % 24 }
                        }
                    )

                    HStack {
                        Text(L.s("settings.evKwhPerNight")).font(.subheadline)
                        Spacer()
                        Text(verbatim: String(format: "%.1f", store.profile.evKwhPerNight))
                            .monospacedDigit()
                        Stepper("") {
                            store.setProfile { $0.evKwhPerNight = min(40, $0.evKwhPerNight + 0.5) }
                        } onDecrement: {
                            store.setProfile { $0.evKwhPerNight = max(1, $0.evKwhPerNight - 0.5) }
                        }
                        .labelsHidden()
                    }

                    Text(L.s("settings.evKwhHint"))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    private func stepper(label: String, value: String, onMinus: @escaping () -> Void, onPlus: @escaping () -> Void) -> some View {
        HStack {
            Text(label).font(.subheadline)
            Spacer()
            Text(value).monospacedDigit().font(.subheadline)
            Stepper("") {
                onPlus()
            } onDecrement: {
                onMinus()
            }
            .labelsHidden()
        }
    }

    // MARK: - Reading the file

    private func load(_ url: URL) {
        busy = true
        errorText = nil
        Task {
            let outcome: Result<GreenButtonData, GreenButtonError> = await Task.detached(priority: .userInitiated) {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    let text = (try? String(contentsOf: url, encoding: .utf8))
                        ?? (try? String(contentsOf: url, encoding: .isoLatin1))
                    guard let text else { throw GreenButtonError(code: .unreadable) }
                    return .success(try parseGreenButton(text, fileName: url.lastPathComponent))
                } catch let error as GreenButtonError {
                    return .failure(error)
                } catch {
                    return .failure(GreenButtonError(code: .unreadable))
                }
            }.value

            busy = false
            switch outcome {
            case .success(let data): pending = data
            case .failure(let error): errorText = error.errorDescription
            }
        }
    }
}

private struct ImportLabel: View {
    let icon: String
    let title: String
    let hint: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .frame(width: 28)
                .foregroundStyle(Palette.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
    }
}

private struct ImportButton: View {
    let icon: String
    let title: String
    let hint: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ImportLabel(icon: icon, title: title, hint: hint)
        }
        .buttonStyle(.plain)
    }
}
