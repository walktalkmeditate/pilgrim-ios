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

    /// Those of them that the app can see now. One look for all of them, because each look takes a moment.
    static func here(_ identifiers: Set<String>) -> Set<String> {
        guard !identifiers.isEmpty, status == .authorized || status == .limited else { return [] }
        var here: Set<String> = []
        PHAsset.fetchAssets(withLocalIdentifiers: Array(identifiers), options: nil).enumerateObjects { asset, _, _ in here.insert(asset.localIdentifier) }
        return here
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
