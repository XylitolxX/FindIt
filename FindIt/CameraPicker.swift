import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum PickerMode {
    case cameraPhoto
    case cameraVideo
    case library
}

/// 拍照 / 录像 / 相册选图选视频，统一走 UIImagePickerController
struct CameraPicker: UIViewControllerRepresentable {
    let mode: PickerMode
    var onPhoto: (UIImage) -> Void
    var onVideo: (URL) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        switch mode {
        case .cameraPhoto:
            picker.sourceType = .camera
            picker.mediaTypes = [UTType.image.identifier]
        case .cameraVideo:
            picker.sourceType = .camera
            picker.mediaTypes = [UTType.movie.identifier]
            picker.videoMaximumDuration = 120
            picker.videoQuality = .typeHigh
        case .library:
            picker.sourceType = .photoLibrary
            picker.mediaTypes = [UTType.image.identifier, UTType.movie.identifier]
        }
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker

        init(_ parent: CameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            picker.dismiss(animated: true)
            if let url = info[.mediaURL] as? URL {
                parent.onVideo(url)
            } else if let image = info[.originalImage] as? UIImage {
                parent.onPhoto(image)
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
        }
    }
}
