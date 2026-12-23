//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Combine
import Defaults
import Foundation
import JellyfinAPI
import Observation

@MainActor
@Observable
final class EpisodeMediaPlayerQueue: MediaPlayerQueue {

    private weak var mediaSession: MediaSession?
    private(set) var state: MediaPlayerQueueState = .initial
    private(set) var items: [ItemEntry] = []
    var nextItem: PlaybackIntent?
    var previousItem: PlaybackIntent?

    var currentEntryID: ItemEntry.ID? {
        mediaSession?.item.id.map { ItemEntry.ID(itemID: $0, occurrence: nil) }
    }

    @ObservationIgnored
    private var currentAdjacentEpisodesTask: Task<Void, Error>? {
        didSet { oldValue?.cancel() }
    }

    @ObservationIgnored
    private var seasonLibrary: PagingLibraryViewModel<EpisodeLibrary>?
    @ObservationIgnored
    private var seasonObservations: Set<AnyCancellable> = []

    func observe(_ mediaSession: MediaSession) -> AnyCancellable {
        self.mediaSession = mediaSession

        let observation = ObservationToken { [weak mediaSession] in
            mediaSession?.playbackItem
        } onChange: { [weak self] item in
            self?.didReceive(newItem: item)
        }

        return AnyCancellable { [self, observation] in
            MainActor.assumeIsolated {
                observation.cancel()
                didReceive(newItem: nil)
                resetSeason()
                self.mediaSession = nil
            }
        }
    }

    private func didReceive(newItem: MediaPlayerItem?) {
        currentAdjacentEpisodesTask = nil
        nextItem = nil
        previousItem = nil

        guard let newItem else { return }

        updateSeason(for: newItem.baseItem)

        currentAdjacentEpisodesTask = Task { [weak self] in
            try await self?.getAdjacentEpisodes(for: newItem.baseItem)
        }
    }

    func next() async throws -> PlaybackIntent? {
        try await currentAdjacentEpisodesTask?.value
        return nextItem
    }

    isolated deinit {
        currentAdjacentEpisodesTask?.cancel()
    }

    func refresh() {
        seasonLibrary?.refresh()
    }

    func select(_ entry: ItemEntry) {
        guard let mediaSession else { return }

        let configuration = with(MediaPlaybackConfiguration()) {
            $0.requestedBitrate = mediaSession.playbackBitrate
        }
        mediaSession.playNewItem(intent: PlaybackIntent(item: entry.snapshot, configuration: configuration))
    }

    private func updateSeason(for item: BaseItemDto) {
        guard item.type == .episode, let seasonID = item.seasonID?.nilIfBlank, let mediaSession else {
            resetSeason()
            return
        }
        guard seasonLibrary?.library.parent.id != seasonID else { return }

        resetSeason()

        let season = BaseItemDto(id: seasonID, name: item.seasonName, seriesID: item.seriesID, type: .season)
        let library = PagingLibraryViewModel(library: EpisodeLibrary(season: season), userSession: mediaSession.userSession)
        seasonLibrary = library

        library.$elements
            .sink { [weak self] elements in
                self?.items = Array(elements)
            }
            .store(in: &seasonObservations)

        library.core
            .statePublisher
            .sink { [weak self] state in
                self?.state = switch state {
                case .initial:
                    .initial
                case .refreshing:
                    .loading
                case .content:
                    .content
                case .error:
                    .error
                }
            }
            .store(in: &seasonObservations)

        refresh()
    }

    private func resetSeason() {
        seasonObservations.removeAll()
        seasonLibrary?.core.cancelAll()
        seasonLibrary = nil
        items = []
        state = .initial
    }

    private func getAdjacentEpisodes(for item: BaseItemDto) async throws {
        guard item.type == .episode, let seriesID = item.seriesID?.nilIfBlank, let itemID = item.id?.nilIfBlank else { return }
        guard let session = mediaSession?.userSession else {
            throw UserSessionError.missingCurrentSession
        }

        let parameters = Paths.GetEpisodesParameters(
            userID: session.user.id,
            adjacentTo: itemID,
            limit: 3
        )

        let request = Paths.getEpisodes(seriesID: seriesID, parameters: parameters)
        let response = try await session.send(request)

        guard !Task.isCancelled, let items = response.value.items,
              let current = items.firstIndex(where: { $0.id == itemID }) else { return }

        let bitrate = mediaSession?.playbackBitrate ?? Defaults[.VideoPlayer.Playback.appMaximumBitrate]

        let configuration = with(MediaPlaybackConfiguration()) {
            $0.requestedBitrate = bitrate
            $0.startSeconds = .zero
        }

        func intent(at index: Int) -> PlaybackIntent? {
            guard items.indices.contains(index) else { return nil }

            let episode = items[index]
            guard let id = episode.id?.nilIfBlank, id != itemID, episode.type == .episode,
                  episode.isPlayable, episode.isPlaceHolder != true,
                  !session.titleAvailability.isUnavailable(episode) else { return nil }

            return PlaybackIntent(item: episode, configuration: configuration)
        }

        nextItem = intent(at: current + 1)
        previousItem = intent(at: current - 1)
    }
}
