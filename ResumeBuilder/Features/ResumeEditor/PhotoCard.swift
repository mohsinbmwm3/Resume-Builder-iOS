import SwiftUI
import PhotosUI

/// Profile photo controls. Shown only when the current template has a photo spot.
struct PhotoCard: View {
    @Bindable var resume: Resume
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false

    private var cameraAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    var body: some View {
        CardSection(title: "Photo", symbol: "person.crop.circle") {
            HStack(spacing: 16) {
                avatar

                VStack(alignment: .leading, spacing: 10) {
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label(resume.photoData == nil ? "Choose photo" : "Change photo", systemImage: "photo.on.rectangle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.soft)

                    if cameraAvailable {
                        Button { showCamera = true } label: {
                            Label("Take photo", systemImage: "camera")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.soft)
                    }

                    if resume.photoData != nil {
                        Button(role: .destructive) {
                            resume.photoData = nil
                        } label: {
                            Label("Remove photo", systemImage: "trash")
                                .font(.subheadline)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }

            Text("\(resume.theme.template.displayName) has a spot for your photo. Square, well-lit headshots work best.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { await load(item) }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                showCamera = false
                if let image { store(image) }
            }
            .ignoresSafeArea()
        }
    }

    private var avatar: some View {
        Group {
            if let data = resume.photoData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "person.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.appField)
            }
        }
        .frame(width: 84, height: 84)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.primary.opacity(0.1), lineWidth: 1))
        .accessibilityLabel(resume.photoData == nil ? "No photo" : "Profile photo")
    }

    private func load(_ item: PhotosPickerItem) async {
        defer { pickerItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else { return }
        store(image)
    }

    private func store(_ image: UIImage) {
        if let prepared = PhotoImport.prepare(image) {
            resume.photoData = prepared
        }
    }
}

/// System camera. Calls `onFinish` with the photo, or nil if cancelled.
struct CameraPicker: UIViewControllerRepresentable {
    let onFinish: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (UIImage?) -> Void

        init(onFinish: @escaping (UIImage?) -> Void) {
            self.onFinish = onFinish
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onFinish(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onFinish(nil)
        }
    }
}
