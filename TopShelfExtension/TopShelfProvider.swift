import Foundation
import TVServices

private struct RankingResponse: Decodable {
    let code: Int
    let message: String?
    let data: RankingData?
}

private struct RankingData: Decodable {
    let list: [RankingVideo]?
}

private struct RankingVideo: Codable {
    let aid: Int
    let title: String
    let pic: String
}

private struct CachedRanking: Codable {
    let savedAt: Date
    let videos: [RankingVideo]
}

final class TopShelfProvider: TVTopShelfContentProvider {
    private let rankingURL = URL(string: "https://api.bilibili.com/x/web-interface/ranking/v2?rid=0&type=all")!
    private let refreshInterval: TimeInterval = 15 * 60

    override func loadTopShelfContent() async -> (any TVTopShelfContent)? {
        let cachedRanking = loadCachedRanking()

        if let cachedRanking,
           let content = makeContent(from: cachedRanking.videos)
        {
            let cacheAge = Date().timeIntervalSince(cachedRanking.savedAt)
            if cacheAge < refreshInterval {
                NSLog("Top Shelf using fresh saved ranking (%ld videos)", cachedRanking.videos.count)
                return content
            }

            // Never make the Home Screen wait for a network refresh when usable
            // content is already available. Refresh in the background and notify
            // tvOS when a newer snapshot has been saved.
            NSLog("Top Shelf using stale saved ranking while refreshing (%ld videos)", cachedRanking.videos.count)
            Task { [weak self] in
                guard let self else { return }
                await self.refreshRankingAndNotify()
            }
            return content
        }

        // First launch (no usable cache): keep the initial fetch shorter than
        // HeadBoard's content-fetch deadline so the provider can return cleanly.
        guard let videos = await fetchRanking(),
              let content = makeContent(from: videos)
        else {
            NSLog("Top Shelf has no cached content and ranking fetch failed")
            return nil
        }

        saveCachedRanking(videos)
        NSLog("Top Shelf loaded %ld hot videos", videos.count)
        return content
    }

    private func refreshRankingAndNotify() async {
        guard let videos = await fetchRanking() else { return }

        saveCachedRanking(videos)
        NSLog("Top Shelf refreshed ranking (%ld videos); notifying tvOS", videos.count)
        TopShelfProvider.topShelfContentDidChange()
    }

    private func fetchRanking() async -> [RankingVideo]? {
        do {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 4
            configuration.timeoutIntervalForResource = 5
            configuration.waitsForConnectivity = false
            let session = URLSession(configuration: configuration)
            defer { session.finishTasksAndInvalidate() }

            var request = URLRequest(url: rankingURL)
            request.timeoutInterval = 4
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.setValue("https://www.bilibili.com", forHTTPHeaderField: "Referer")
            request.setValue("Mozilla/5.0 (AppleTV; CPU OS 16_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")

            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                NSLog("Top Shelf ranking failed: response is not HTTP")
                return nil
            }
            guard (200 ... 299).contains(httpResponse.statusCode) else {
                NSLog("Top Shelf ranking failed: HTTP %ld", httpResponse.statusCode)
                return nil
            }

            let ranking = try JSONDecoder().decode(RankingResponse.self, from: data)
            guard ranking.code == 0 else {
                NSLog("Top Shelf ranking API failed: code=%ld message=%@", ranking.code, ranking.message ?? "unknown")
                return nil
            }

            let videos = Array((ranking.data?.list ?? [])
                .filter {
                    $0.aid > 0 &&
                        !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                        Self.normalizedImageURL($0.pic) != nil
                }
                .prefix(8))

            guard !videos.isEmpty else {
                NSLog("Top Shelf ranking returned no usable videos")
                return nil
            }
            return videos
        } catch {
            NSLog("Top Shelf ranking request/decode failed: %@", error.localizedDescription)
            return nil
        }
    }

    private func makeContent(from videos: [RankingVideo]) -> (any TVTopShelfContent)? {
        let items = videos.compactMap { video -> TVTopShelfSectionedItem? in
            guard let imageURL = Self.normalizedImageURL(video.pic),
                  let actionURL = URL(string: "bilibili://video/\(video.aid)")
            else {
                return nil
            }

            let item = TVTopShelfSectionedItem(identifier: "av-\(video.aid)")
            item.title = video.title
            item.imageShape = .hdtv
            item.displayAction = TVTopShelfAction(url: actionURL)
            item.playAction = TVTopShelfAction(url: actionURL)
            item.setImageURL(imageURL, for: .screenScale1x)
            item.setImageURL(imageURL, for: .screenScale2x)
            return item
        }

        guard !items.isEmpty else { return nil }
        let collection = TVTopShelfItemCollection(items: items)
        collection.title = "热门推荐"
        return TVTopShelfSectionedContent(sections: [collection])
    }

    private func loadCachedRanking() -> CachedRanking? {
        guard let url = cacheFileURL(),
              let data = try? Data(contentsOf: url),
              let cached = try? JSONDecoder().decode(CachedRanking.self, from: data),
              !cached.videos.isEmpty
        else {
            return nil
        }
        NSLog("Top Shelf found saved ranking (%ld videos, saved %@)", cached.videos.count, cached.savedAt.description)
        return cached
    }

    private func saveCachedRanking(_ videos: [RankingVideo]) {
        guard let url = cacheFileURL() else { return }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let cached = CachedRanking(savedAt: Date(), videos: videos)
            let data = try JSONEncoder().encode(cached)
            try data.write(to: url, options: .atomic)
        } catch {
            NSLog("Top Shelf cache write failed: %@", error.localizedDescription)
        }
    }

    private func cacheFileURL() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("TopShelf", isDirectory: true)
            .appendingPathComponent("ranking.json")
    }

    private static func normalizedImageURL(_ value: String) -> URL? {
        let normalized: String
        if value.hasPrefix("//") {
            normalized = "https:\(value)"
        } else if value.lowercased().hasPrefix("http://") {
            normalized = "https://" + value.dropFirst("http://".count)
        } else {
            normalized = value
        }
        guard let url = URL(string: normalized), url.scheme == "https" else {
            return nil
        }
        return url
    }
}
