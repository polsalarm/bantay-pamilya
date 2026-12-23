import SwiftUI
import PhotosUI
import UIKit

/// Photo -> AI reads it -> a person checks every line -> saved to the member's schedule.
/// AI output is never saved without review, and allergy conflicts block a medicine until "doctor confirmed".
struct RxScanView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var member: Member
    var viewerName: String
    var autoSample = false

    enum Step: Int { case pick, reading, review, saving, done }
    struct ReviewMed: Identifiable, Equatable {
        let id = UUID()
        var name: String, dose: String, times: [String], days: Int?, quantity: Int?, purpose: String, instructions: String
        var uncertain: String, allergy: String?, include: Bool, override = false
        var counts: Bool { include && (allergy == nil || override) && !name.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    @State private var step = Step.pick
    @State private var image: UIImage?
    @State private var error: String?
    @State private var read: RxRead?
    @State private var meds: [ReviewMed] = []
    @State private var checked = false
    @State private var saved: [Med] = []
    @State private var showCamera = false
    @State private var photoItem: PhotosPickerItem?
    @State private var zoom = false

    var included: [ReviewMed] { meds.filter(\.counts) }
    var deviceName: String { member.hasWatch ? "watch" : "phone" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    stepper
                    if let error { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Color.dangerRed).card(.dangerRed) }
                    switch step {
                    case .pick: pick
                    case .reading: reading
                    case .review, .saving: review
                    case .done: done
                    }
                    Footer()
                }
                .padding(16)
            }
            .background(IceBackground())
            .navigationTitle("Reseta ni \(member.short)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { img in showCamera = false; if let img { readPhoto(img) } }.ignoresSafeArea()
            }
            .sheet(isPresented: $zoom) {
                if let image { ScrollView([.horizontal, .vertical]) { Image(uiImage: image).resizable().scaledToFit().frame(width: 900) } }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) { readPhoto(img) }
                    else { error = "Couldn't open that photo." }
                    photoItem = nil
                }
            }
            .task { if autoSample { useSample() } }
        }
    }

    var stepper: some View {
        let index = [0, 1, 2, 2, 3][step.rawValue]
        let labels = ["Kunan ng litrato", "Binabasa ang reseta", "Suriin ang bawat gamot", "Na-save na ang reseta"]
        return VStack(alignment: .leading, spacing: 10) {
            Text("Hakbang \(index + 1) ng 4").font(.subheadline.bold()).foregroundStyle(Color.blueGrey)
            Text(labels[index]).font(.title2.bold()).foregroundStyle(Color.ink)
            HStack(spacing: 6) {
                ForEach(0..<4) { i in
                    Capsule().fill(i < index ? Color.okGreen : i == index ? Color.ink : Color.secondary.opacity(0.25)).frame(height: 7)
                }
            }
        }
    }

    // MARK: steps

    var pick: some View {
        VStack(spacing: 14) {
            Image(systemName: "doc.viewfinder").font(.system(size: 60)).foregroundStyle(Color.blueGrey)
            Text("Add a prescription for \(member.short)").font(.title2.bold()).multilineTextAlignment(.center)
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                BigButton(title: "Take a photo", systemImage: "camera.fill") { showCamera = true }
            }
            PhotosPicker(selection: $photoItem, matching: .images) {
                PillLabel(title: "Choose from Photos", systemImage: "photo.on.rectangle", prominent: !UIImagePickerController.isSourceTypeAvailable(.camera))
            }
            .buttonStyle(PressStyle())
            BigButton(title: "Use the sample prescription", systemImage: "doc.text.image", prominent: false) { useSample() }
            Text("Use a fictional or sample prescription only; don't upload real patient documents to this prototype.")
                .font(.footnote).foregroundStyle(Color.mutedInk).multilineTextAlignment(.center)
        }
        .card()
    }

    var reading: some View {
        VStack(spacing: 16) {
            if let image { Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 280).clipShape(RoundedRectangle(cornerRadius: 14)) }
            ProgressView().controlSize(.large)
            Text("Binabasa ang reseta…").font(.title3)
        }
        .card()
    }

    @ViewBuilder
    var review: some View {
        if let read {
            VStack(alignment: .leading, spacing: 10) {
                if let image {
                    Button { zoom = true } label: {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 300)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .frame(maxWidth: .infinity).padding(10)
                            .background(Color.inset, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    Label("Ikumpara ang bawat gamot sa litrato. I-tap para lumaki.", systemImage: "plus.magnifyingglass").font(.footnote).foregroundStyle(Color.mutedInk)
                }
                if read.mode == "demo" {
                    Text("Demo reading: \(read.reason ?? "") Showing what the AI returns for the sample prescription.")
                        .font(.subheadline).padding(10).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.warnAmber.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
                } else {
                    Text("Read by Claude AI. Check every field before saving.").font(.subheadline).padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading).background(Color.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                }
                if let doc = read.result.doctor { Text(doc + (read.result.date.map { " · \($0)" } ?? "")).font(.subheadline).foregroundStyle(Color.mutedInk) }
            }
            .card()

            ForEach($meds) { $x in
                MedEditor(x: $x)
                    .onChange(of: x.name) { _, name in
                        x.allergy = Allergy.warning(med: name, allergies: member.allergies, who: member.short)
                        x.override = false
                        if x.allergy != nil { x.include = false }
                    }
            }
            .onChange(of: meds) { checked = false }

            if !read.result.notes.isEmpty { Label(read.result.notes, systemImage: "note.text").card() }

            VStack(spacing: 14) {
                Button { checked.toggle() } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: checked ? "checkmark.square.fill" : "square").font(.system(size: 30)).foregroundStyle(checked ? Color.okGreen : .secondary)
                        Text("Na-check ko ang lahat laban sa reseta").font(.headline).foregroundStyle(.primary)
                            + Text("\n(I checked everything against the prescription)").font(.subheadline).foregroundStyle(Color.mutedInk)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(checked ? .isSelected : [])
                BigButton(title: step == .saving ? "Saving…" : "Save \(included.count) medicine\(included.count == 1 ? "" : "s") and update \(member.short)'s \(deviceName)", color: .okGreen) { save() }
                    .disabled(!checked || included.isEmpty || step == .saving)
            }
            .card()
        }
    }

    var done: some View {
        VStack(spacing: 14) {
            GlassObject(kind: .capsules)
            Text("Naidagdag na! \(member.short)'s \(deviceName) updates in a few seconds.").font(.title3.bold()).multilineTextAlignment(.center)
            ForEach(saved) { x in
                (Text("\(x.name) \(x.dose)").bold() + Text(": " + (x.times.isEmpty ? "as needed (no reminders)" : x.times.map(fmtHM).joined(separator: ", ")) + (x.days.map { " · \($0) days" } ?? "")))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            BigButton(title: "Done") { dismiss() }
        }
        .card(.okGreen)
    }

    // MARK: actions

    func useSample() {
        guard let url = Bundle.main.url(forResource: "sample-rx", withExtension: "png"), let img = UIImage(contentsOfFile: url.path) else {
            error = "Sample prescription is missing from the app."; return
        }
        readPhoto(img)
    }

    func readPhoto(_ img: UIImage) {
        error = nil
        image = img
        step = .reading
        Task {
            do {
                guard let jpeg = img.shrunk(maxSide: 1600).jpegData(compressionQuality: 0.85) else { throw APIError(message: "Couldn't prepare the photo.") }
                let r = try await API.readPrescription(jpeg: jpeg)
                guard r.result.readable else { throw APIError(message: "This doesn't look like a readable prescription. Try a clearer photo.") }
                read = r
                meds = r.result.medicines.map { m in
                    let allergy = Allergy.warning(med: m.name, allergies: member.allergies, who: member.short)
                    return ReviewMed(name: m.name, dose: m.strength, times: m.suggested_times, days: m.duration_days, quantity: m.quantity,
                                     purpose: m.purpose_tagalog, instructions: m.instructions_original,
                                     uncertain: m.uncertain ? (m.uncertain_reason.isEmpty ? "Please double-check this one." : m.uncertain_reason) : "",
                                     allergy: allergy, include: allergy == nil)
                }
                step = .review
            } catch {
                self.error = error.localizedDescription
                step = .pick
            }
        }
    }

    func save() {
        guard checked, !included.isEmpty, step == .review else { return }
        step = .saving
        let body: [[String: Any]] = included.map { x in
            var o: [String: Any] = ["name": x.name, "dose": x.dose, "times": x.times, "purpose": x.purpose, "instructions": x.instructions]
            if let d = x.days { o["days"] = d }
            if let q = x.quantity { o["quantity"] = q }
            return o
        }
        Task {
            do {
                let data = try await API.addMeds(member: member.id, meds: body)
                struct Added: Decodable { var added: [Med] }
                saved = try JSONDecoder.api.decode(Added.self, from: data).added
                step = .done
                await model.load()
            } catch {
                self.error = error.localizedDescription
                step = .review
            }
        }
    }
}

struct MedEditor: View {
    @Binding var x: RxScanView.ReviewMed
    @State private var newTime = Calendar.current.date(from: DateComponents(hour: 12, minute: 0)) ?? .now

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: $x.include) {
                Text(x.include ? "Isasama" : "Hindi isasama").font(.headline).foregroundStyle(x.include ? Color.okGreen : Color.mutedInk)
            }
            .tint(.okGreen)
            .accessibilityLabel("Isama ang \(x.name)")
            .disabled(x.allergy != nil && !x.override)
            field("Gamot") { TextField("Medicine name", text: $x.name).font(.title3.weight(.semibold)).insetField() }
            if let allergy = x.allergy {
                VStack(alignment: .leading, spacing: 8) {
                    Label(allergy, systemImage: "exclamationmark.octagon.fill").font(.headline).foregroundStyle(Color.dangerRed)
                    Toggle("The doctor confirmed it's safe, include it", isOn: Binding(get: { x.override }, set: { x.override = $0; x.include = $0 }))
                        .tint(.dangerRed).font(.subheadline.weight(.semibold))
                }
                .padding(10)
                .background(Color.dangerRed.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
            }
            AdaptiveRow {
                field("Lakas (dose)") { TextField("500mg", text: $x.dose).insetField() }
                field("Ilang araw") { TextField("Tuloy-tuloy", value: $x.days, format: .number).keyboardType(.numberPad).insetField() }
            }
            field("Para saan") { TextField("Para sa…", text: $x.purpose).insetField() }
            field("Oras ng pag-inom") {
                if x.times.isEmpty { Chip(text: "Kapag kailangan · walang reminder") }
                FlowLayout(spacing: 8) {
                    ForEach(x.times, id: \.self) { t in
                        Button { x.times.removeAll { $0 == t } } label: {
                            HStack(spacing: 7) { Image(systemName: "clock"); Text(fmtHM(t)); Image(systemName: "xmark.circle.fill").foregroundStyle(Color.mutedInk) }
                                .font(.headline).padding(.horizontal, 14).frame(minHeight: 44)
                                .background(Color(rgb: 0xdbe7f5), in: Capsule())
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel("Remove \(fmtHM(t))")
                    }
                }
                AdaptiveRow {
                    DatePicker("Dagdag na oras", selection: $newTime, displayedComponents: .hourAndMinute).font(.subheadline)
                    Button {
                        let t = nowHM(newTime)
                        if !x.times.contains(t) { x.times = (x.times + [t]).sorted() }
                    } label: {
                        Label("Idagdag", systemImage: "plus").font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14).frame(minHeight: 44).background(Color.inset, in: Capsule())
                    }
                    .buttonStyle(PressStyle())
                }
            }
            Label("Nakasulat: “\(x.instructions)”", systemImage: "text.quote").font(.subheadline).foregroundStyle(Color.mutedInk)
            if !x.uncertain.isEmpty {
                Text("⚠ \(x.uncertain)").padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.warnAmber.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .card(x.allergy != nil && !x.override ? .dangerRed : nil)
    }

    private func field<V: View>(_ label: String, @ViewBuilder _ content: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.subheadline.weight(.medium)).foregroundStyle(Color.mutedInk)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Wraps chips onto new lines.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 { x = 0; y += row + spacing; row = 0 }
            x += size.width + spacing; row = max(row, size.height)
        }
        return CGSize(width: width, height: y + row)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += row + spacing; row = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += size.width + spacing; row = max(row, size.height)
        }
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    var done: (UIImage?) -> Void
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(done: done) }
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (UIImage?) -> Void
        init(done: @escaping (UIImage?) -> Void) { self.done = done }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            done(info[.originalImage] as? UIImage)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
    }
}

extension UIImage {
    func shrunk(maxSide: CGFloat) -> UIImage {
        let scale = min(1, maxSide / max(size.width, size.height))
        guard scale < 1 else { return self }
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        return UIGraphicsImageRenderer(size: target, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
