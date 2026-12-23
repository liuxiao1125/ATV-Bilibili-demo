//
//  UpSpaceDynamicViewController.swift
//  BilibiliLive
//

import Kingfisher
import SnapKit
import SwiftyJSON
import UIKit

private struct UpSpaceDynamicItem {
    let type: String
    let timeText: String
    let text: String
    let title: String?
    let images: [URL]
    let aid: Int?
    let bvid: String?

    init(json: JSON) {
        type = json["type"].stringValue
        let module = json["modules"]["module_dynamic"]
        let author = json["modules"]["module_author"]
        timeText = author["pub_time"].stringValue
        text = module["desc"]["text"].stringValue.isEmpty
            ? module["major"]["opus"]["summary"]["text"].stringValue
            : module["desc"]["text"].stringValue

        let major = module["major"]
        let archive = major["archive"]
        let opus = major["opus"]
        let article = major["article"]
        let live = major["live_rcmd"]
        let pgc = major["pgc"]
        let common = major["common"]
        let archiveTitle = archive["title"].string
        let articleTitle = article["title"].string
        let opusTitle = opus["title"].string
        let liveTitle = live["content"].string
        let pgcTitle = pgc["title"].string
        let commonTitle = common["title"].string
        title = archiveTitle ?? articleTitle ?? opusTitle ?? pgcTitle ?? commonTitle ?? liveTitle

        var urls = [URL]()
        for item in major["draw"]["items"].arrayValue {
            if let value = item["src"].string, let url = URL(string: value) {
                urls.append(url)
            }
        }
        if urls.isEmpty, let cover = archive["cover"].string, let url = URL(string: cover) {
            urls.append(url)
        }
        if urls.isEmpty {
            for item in opus["pics"].arrayValue {
                if let value = item["url"].string, let url = URL(string: value) { urls.append(url) }
            }
        }
        if urls.isEmpty, let cover = article["covers"].arrayValue.first?.string, let url = URL(string: cover) {
            urls.append(url)
        }
        if urls.isEmpty, let cover = pgc["cover"].string, let url = URL(string: cover) {
            urls.append(url)
        }
        if urls.isEmpty, let cover = common["cover"].string, let url = URL(string: cover) {
            urls.append(url)
        }
        images = urls
        aid = archive["aid"].int ?? Int(archive["aid"].stringValue)
        bvid = archive["bvid"].string
    }

    var typeName: String {
        switch type {
        case "DYNAMIC_TYPE_AV": return "视频投稿"
        case "DYNAMIC_TYPE_DRAW": return "图文动态"
        case "DYNAMIC_TYPE_ARTICLE": return "专栏文章"
        case "DYNAMIC_TYPE_WORD": return "文字动态"
        case "DYNAMIC_TYPE_FORWARD": return "转发动态"
        case "DYNAMIC_TYPE_LIVE_RCMD": return "直播动态"
        case "DYNAMIC_TYPE_PGC": return "番剧动态"
        case "DYNAMIC_TYPE_UGC_SEASON": return "合集视频"
        case "DYNAMIC_TYPE_NONE": return "动态"
        default: return "动态"
        }
    }
}

final class UpSpaceDynamicViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let mid: Int
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let statusLabel = UILabel()
    private var items = [UpSpaceDynamicItem]()
    private var offset = ""
    private var isLoading = false
    private var hasMore = true

    init(mid: Int) {
        self.mid = mid
        super.init(nibName: nil, bundle: nil)
        title = "作者动态"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(named: "backgroundColor") ?? .black
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(close))
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 230
        tableView.register(UpSpaceDynamicCell.self, forCellReuseIdentifier: "dynamic")
        tableView.dataSource = self
        tableView.delegate = self
        view.addSubview(tableView)
        view.addSubview(statusLabel)
        tableView.snp.makeConstraints { $0.edges.equalToSuperview() }
        statusLabel.snp.makeConstraints { $0.center.equalToSuperview() }
        statusLabel.font = .systemFont(ofSize: 26, weight: .medium)
        statusLabel.textColor = .secondaryLabel
        statusLabel.text = "正在加载作者动态…"
        loadPage()
    }

    @objc private func close() {
        dismiss(animated: true)
    }

    private func loadPage() {
        guard !isLoading, hasMore else { return }
        isLoading = true
        Task {
            do {
                let response = try await WebRequest.requestJSON(
                    url: "https://api.bilibili.com/x/polymer/web-dynamic/v1/feed/space",
                    parameters: ["host_mid": mid, "offset": offset]
                )
                let list = response["items"].arrayValue.map { UpSpaceDynamicItem(json: $0) }
                await MainActor.run {
                    self.items.append(contentsOf: list)
                    let nextOffset = response["offset"].stringValue
                    self.hasMore = !list.isEmpty && response["has_more"].boolValue && nextOffset != self.offset
                    self.offset = nextOffset
                    self.isLoading = false
                    self.statusLabel.isHidden = !self.items.isEmpty
                    self.statusLabel.text = self.items.isEmpty ? "暂无动态或接口暂不可用" : ""
                    self.tableView.reloadData()
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.statusLabel.text = self.items.isEmpty ? "动态加载失败，请稍后重试" : ""
                }
            }
        }
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { items.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "dynamic", for: indexPath) as! UpSpaceDynamicCell
        cell.configure(items[indexPath.row])
        return cell
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        if indexPath.row >= items.count - 3 { loadPage() }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard let aid = items[indexPath.row].aid, aid > 0 else { return }
        let detail = VideoDetailViewController.create(aid: aid, cid: 0)
        detail.present(from: self)
    }
}

private final class UpSpaceDynamicCell: UITableViewCell {
    private let typeLabel = UILabel()
    private let timeLabel = UILabel()
    private let bodyLabel = UILabel()
    private let titleLabel = UILabel()
    private let imagesStack = UIStackView()
    private var imageViews = [UIImageView]()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        contentView.backgroundColor = UIColor.secondarySystemBackground.withAlphaComponent(0.55)
        contentView.layer.cornerRadius = 16
        contentView.clipsToBounds = true
        selectionStyle = .none

        let header = UIStackView(arrangedSubviews: [typeLabel, timeLabel])
        header.axis = .horizontal
        header.spacing = 18
        contentView.addSubview(header)
        contentView.addSubview(bodyLabel)
        contentView.addSubview(titleLabel)
        contentView.addSubview(imagesStack)

        typeLabel.font = .systemFont(ofSize: 20, weight: .semibold)
        typeLabel.textColor = .systemBlue
        timeLabel.font = .systemFont(ofSize: 18)
        timeLabel.textColor = .secondaryLabel
        bodyLabel.font = .systemFont(ofSize: 22)
        bodyLabel.textColor = .label
        bodyLabel.numberOfLines = 0
        titleLabel.font = .systemFont(ofSize: 21, weight: .medium)
        titleLabel.textColor = .label
        titleLabel.numberOfLines = 2
        imagesStack.axis = .horizontal
        imagesStack.spacing = 10
        imagesStack.distribution = .fillEqually

        header.snp.makeConstraints { $0.top.leading.trailing.equalToSuperview().inset(22) }
        bodyLabel.snp.makeConstraints {
            $0.top.equalTo(header.snp.bottom).offset(14)
            $0.leading.trailing.equalToSuperview().inset(22)
        }
        titleLabel.snp.makeConstraints {
            $0.top.equalTo(bodyLabel.snp.bottom).offset(10)
            $0.leading.trailing.equalToSuperview().inset(22)
        }
        imagesStack.snp.makeConstraints {
            $0.top.equalTo(titleLabel.snp.bottom).offset(12)
            $0.leading.trailing.equalToSuperview().inset(22)
            $0.height.equalTo(180)
            $0.bottom.equalToSuperview().inset(22)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(_ item: UpSpaceDynamicItem) {
        typeLabel.text = item.typeName
        timeLabel.text = item.timeText
        bodyLabel.text = item.text
        bodyLabel.isHidden = item.text.isEmpty
        titleLabel.text = item.title
        titleLabel.isHidden = (item.title ?? "").isEmpty
        imagesStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        imageViews.removeAll()
        for url in item.images.prefix(3) {
            let image = UIImageView()
            image.contentMode = .scaleAspectFill
            image.clipsToBounds = true
            image.layer.cornerRadius = 10
            image.kf.setImage(with: url)
            imagesStack.addArrangedSubview(image)
            imageViews.append(image)
        }
        imagesStack.isHidden = imageViews.isEmpty
    }
}
