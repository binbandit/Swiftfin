//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SVGKit
import SwiftUI

// Note: SVGKit does not support the simulator and will appear blank.

// This seemed necessary because using SwiftUI `Image(uiImage:)` would cause severe lag.
struct FastSVGView: PlatformViewRepresentable {

    let data: Data
    let onFailure: @MainActor () -> Void

    func makeUIView(context: Context) -> UIView {
        // SVGKit reads the intrinsic size during view creation, which requires a size or viewBox.
        guard let image = SVGKImage(data: data), image.hasSize(),
              let imageView = SVGKFastImageView(svgkImage: image)
        else {
            Task { @MainActor in onFailure() }
            return UIView()
        }

        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true

        imageView.setContentHuggingPriority(.defaultLow, for: .vertical)
        imageView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        return imageView
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
