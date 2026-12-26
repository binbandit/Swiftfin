//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import JellyfinAPI
import SwiftUI

struct CinematicItemSelector<Item: Poster, TopContent: View>: View {

    @Environment(\.frameForParentView)
    private var frameForParentView

    @FocusState
    private var isSectionFocused

    @FocusedValue(\.focusedPoster)
    private var focusedPoster

    @State
    private var selectedID: Item.ID?

    private let items: [Item]
    private let row: PosterHStack<[Item]>
    private let topContent: (Item) -> TopContent

    init(
        items: [Item],
        action: @escaping (Item) -> Void,
        @ViewBuilder topContent: @escaping (Item) -> TopContent
    ) {
        self.items = items
        self.topContent = topContent

        // Keep the collection and its action stable while focus changes the logo and backdrop.
        self.row = PosterHStack(elements: items, displayType: .landscape, size: .medium) { item, _ in
            action(item)
        }
    }

    private var parentFrame: CGRect {
        frameForParentView[.scrollView, default: .zero].frame
    }

    private var selectedItem: Item? {
        if let selectedID, let item = items.first(where: { $0.id == selectedID }) {
            return item
        }

        return items.first
    }

    private func updateSelectedPoster() {
        guard isSectionFocused, let item = focusedPoster?._poster as? Item else { return }

        selectedID = item.id
    }

    var body: some View {
        let selection = selectedItem

        CinematicContentGroupContainer {
            VStack(alignment: .leading, spacing: 10) {

                if let selection {
                    topContent(selection)
                        .id(selection.id)
                        .transition(.opacity)
                }

                // TODO: fix intrinsic content sizing without frame
                row
                    .frame(height: 400)
            }
        }
        .background(alignment: .top) {
            FadeContentTransitionView(
                item: selection.map { AnyPoster($0) },
                debounce: 0.5
            ) { item in
                ImageView(item?.imageSources(for: .landscape, environment: .init(viewContext: .isBackdrop)) ?? [])
                    .failure {
                        EmptyView()
                    }
                    .aspectRatio(contentMode: .fill)
            }
            .overlay {
                Color.black
                    .mask(gradient: .linear) {
                        (location: 0.5, opacity: 0)
                        (location: 0.6, opacity: 0.4)
                        (location: 1, opacity: 1)
                    }
            }
            .frame(height: parentFrame.height)
            .mask(gradient: .linear) {
                (location: 0.82, opacity: 1)
                (location: 0.94, opacity: 0.55)
                (location: 1, opacity: 0)
            }
        }
        .onChange(of: focusedPoster) {
            updateSelectedPoster()
        }
        .onChange(of: isSectionFocused) {
            updateSelectedPoster()
        }
        .focusSection()
        .focused($isSectionFocused)
    }
}

extension CinematicItemSelector where TopContent == EmptyView {

    init(
        items: [Item],
        action: @escaping (Item) -> Void = { _ in }
    ) {
        self.init(
            items: items,
            action: action
        ) { _ in
            EmptyView()
        }
    }
}
