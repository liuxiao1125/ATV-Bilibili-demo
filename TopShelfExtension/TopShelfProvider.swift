import Foundation
import TVServices

private struct RankingResponse: Decodable {
    let code: Int
    let data: RankingData?
}

private struct RankingData: Decodable {
    let list: [RankingVideo]
}

private struct RankingVideo: Decodable {
    struct Owner: Decodable {
        let name: String
    }

    let aid: Int
    let title: String
    let pic: String
    let owner: Owner
}

final class TopShelfProvider: TVTopShelfContentProvider {
    private let rankingURL = URL(string: "https://api.bilibili.com/x/web-interface/ranking/v2?rid=0&type=all")!

    override func loadTopShelfContent() async -> (any TVTopShelfContent)? {
        do {
            var request = URLRequest(url: rankingURL)
            request.timeoutInterval = 8
            request.setValue("https://www.bilibili.com", forHTTPHeaderField: "Referer")
            request.setValue("Mozilla/5.0 (AppleTV; CPU OS 16_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
            let (data, _) = try await URLSession.shared.data(for: request)
            let response = try JSONDecoder().decode(RankingResponse.self, from: data)
            guard response.code == 0, let videos = response.data?.list else { return nil }

            let items = videos.prefix(8).compactMap { video -> TVTopShelfSectionedItem? in
                guard let imageURL = Self.normalizedImageURL(video.pic),
                      let actionURL = URL(string: "bilibili://video/\(video.aid)")
                else { return nil }

                let item = TVTopShelfSectionedItem(identifier: "av-\(video.aid)")
                item.title = video.title
                item.summary = video.owner.name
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
        } catch {
            NSLog("Top Shelf recommendation load failed: %@", error.localizedDescription)
            return nil
        }
    }

    private static func normalizedImageURL(_ value: String) -> URL? {
        let normalized = value.hasPrefix("//") ? "https:\(value)" : value
        return URL(string: normalized)
    }
}
