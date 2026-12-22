import Photos
import UIKit

/// Reads flower colors from photos kept with a walk. Call it off the main thread.
enum EmakiPhotoLibrary {
    /// Nil when the photo is gone, lives only in iCloud, or has no color. Never asks for permission and never downloads.
    static func colors(of identifier: String) -> [[Double]]? {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited,
              let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else { return nil }
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = false
        options.isSynchronous = true
        options.resizeMode = .fast
        var found: [[Double]]?
        PHImageManager.default().requestImage(
            for: asset, targetSize: CGSize(width: 112, height: 112), contentMode: .aspectFill, options: options
        ) { image, _ in found = image?.cgImage.flatMap(EmakiPhotoColors.colors) }
        return found
    }
}
