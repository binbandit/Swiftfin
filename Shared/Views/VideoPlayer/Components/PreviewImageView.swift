//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

extension VideoPlayer.PlaybackControls {

    struct PreviewImageView: View {

        @Environment(VideoPlayer.ViewState.self)
        private var viewState

        @State
        private var image: UIImage?

        let previewImageProvider: PreviewImageProvider

        var body: some View {
            let index = previewImageProvider.previewIndex(at: viewState.scrubbedSeconds)

            ZStack {
                Color.black

                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                }
            }
            .task(id: index, priority: .userInitiated) {
                guard let index else {
                    image = nil
                    return
                }

                let newImage = await previewImageProvider.image(at: index)
                guard !Task.isCancelled else { return }

                image = newImage
            }
            .id(ObjectIdentifier(previewImageProvider))
        }
    }
}
