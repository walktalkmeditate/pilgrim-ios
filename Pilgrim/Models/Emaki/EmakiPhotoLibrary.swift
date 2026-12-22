import Photos
import UIKit

/// Reads flower colors from photos kept with a walk. Call it off the main thread.
enum EmakiPhotoLibrary {
    enum Presence {
        case here, deleted
        /// The walker does not let the app see it. It may still be there.
        case hidden
    }

    private static var status: PHAuthorizationStatus { PHPhotoLibrary.authorizationStatus(for: .readWrite) }

    /// Never asks for permission.
    static func presence(of identifier: String) -> Presence {
        if asset(identifier) != nil { return .here }
        return status == .authorized ? .deleted : .hidden
    }

    private static func asset(_ identifier: String) -> PHAsset? {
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
