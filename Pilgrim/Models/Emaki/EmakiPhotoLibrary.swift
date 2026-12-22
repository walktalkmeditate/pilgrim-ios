import Photos
import UIKit

/// Reads flower colors from photos kept with a walk. Call it off the main thread.
enum EmakiPhotoLibrary {
    /// False when the photo was deleted, or the walker no longer lets the app see it. Never asks for permission.
    static func has(_ identifier: String) -> Bool { asset(identifier) != nil }

    private static func asset(_ identifier: String) -> PHAsset? {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited else { return nil }
        return PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject
    }

    /// Nil when the photo is gone, lives only in iCloud, or has no color. Never asks for permission and never downloads.
    static func colors(of identifier: String) -> [[Double]]? {
        guard let asset = asset(identifier) else { return nil }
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
