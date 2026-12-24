//
//  FeedCollectionViewCell.swift
//  BilibiliLive
//
//  Created by yicheng on 2022/10/20.
//

import Kingfisher
import MarqueeLabel
import TVUIKit
import UIKit

class FeedCollectionViewCell: BLMotionCollectionViewCell {
    var onLongPress: (() -> Void)?
    var styleOverride: FeedDisplayStyle? { didSet { if oldValue != styleOverride { updateStyle() } }}

    private let titleLabel = MarqueeLabel()
    private let upLabel = UILabel()
    private let imageView = UIImageView()
    private let infoView = UIView()
    private let avatarView = UIImageView()
    private let overlayView = BLOverlayView()
    private let watchProgressTrack = UIView()
    private let watchProgressFill = CALayer()
    private var watchProgressFraction: CGFloat = 0
    private var currentWatchProgressAid: Int?

    override func setup() {
        super.setup()
        let longpress = UILongPressGestureRecognizer(target: self, action: #selector(actionLongPress(sender:)))
        addGestureRecognizer(longpress)

        contentView.addSubview(imageView)
        imageView.snp.makeConstraints { make in
            make.leading.equalToSuperview()
            make.trailing.equalToSuperview()
            make.top.equalToSuperview()
            make.height.equalTo(imageView.snp.width).multipliedBy(9.0 / 16)
        }
        imageView.layer.cornerRadius = 12
        imageView.clipsToBounds = true
        imageView.contentMode = .scaleAspectFill

        contentView.addSubview(overlayView)
        overlayView.snp.makeConstraints { make in
            make.leading.equalTo(imageView.snp.leading)
            make.trailing.equalTo(imageView.snp.trailing)
            make.bottom.equalTo(imageView.snp.bottom)
            make.top.equalTo(imageView.snp.top)
        }
        overlayView.layer.cornerRadius = imageView.layer.cornerRadius
        overlayView.clipsToBounds = true

        // The progress strip sits in the bottom 4pt of the cover. Existing
        // overlay labels remain above it and keep their original positions.
        overlayView.addSubview(watchProgressTrack)
        watchProgressTrack.backgroundColor = UIColor.white.withAlphaComponent(0.28)
        watchProgressTrack.isHidden = true
        watchProgressTrack.layer.addSublayer(watchProgressFill)
        watchProgressFill.backgroundColor = UIColor(red: 0.92, green: 0.18, blue: 0.23, alpha: 1).cgColor
        watchProgressTrack.snp.makeConstraints { make in
            make.leading.trailing.bottom.equalToSuperview()
            make.height.equalTo(4)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(handleWatchProgressDidUpdate), name: .watchProgressDidUpdate, object: nil)

        contentView.addSubview(infoView)
        infoView.snp.makeConstraints { make in
            make.leading.trailing.bottom.equalToSuperview()
            make.top.equalTo(imageView.snp.bottom).offset(8)
        }

        let hStackView = UIStackView()
        let stackView = UIStackView()
        infoView.addSubview(hStackView)
        hStackView.addArrangedSubview(avatarView)
        hStackView.addArrangedSubview(stackView)
        hStackView.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.bottom.equalToSuperview().priority(.high)
            make.height.equalTo(stackView.snp.height)
        }

        hStackView.alignment = .top
        hStackView.spacing = 10
        avatarView.backgroundColor = .clear
        avatarView.snp.makeConstraints { make in
            make.width.equalTo(avatarView.snp.height)
            make.height.equalTo(stackView.snp.height).multipliedBy(0.7)
        }
        stackView.setContentHuggingPriority(.required, for: .vertical)
        avatarView.setContentHuggingPriority(.defaultLow, for: .vertical)
        avatarView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        avatarView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        avatarView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        stackView.axis = .vertical
        stackView.addArrangedSubview(titleLabel)
        stackView.addArrangedSubview(upLabel)
        stackView.alignment = .leading
        stackView.spacing = 6
        stackView.setContentHuggingPriority(.required, for: .vertical)
        titleLabel.holdScrolling = true
        titleLabel.setContentHuggingPriority(.required, for: .vertical)
        titleLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        titleLabel.fadeLength = 60
        upLabel.setContentHuggingPriority(.required, for: .vertical)
        upLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        upLabel.textColor = UIColor(named: "titleColor")
        upLabel.adjustsFontSizeToFitWidth = true
        upLabel.minimumScaleFactor = 0.1
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        watchProgressFill.frame = CGRect(x: 0, y: 0, width: watchProgressTrack.bounds.width * watchProgressFraction, height: watchProgressTrack.bounds.height)
    }

    func setup(data: any DisplayData) {
        WatchProgressStore.shared.refreshIfNeeded()
        currentWatchProgressAid = data.watchProgressAid
        updateWatchProgress()
        titleLabel.text = data.title
        if let overlay = data.overlay {
            overlayView.isHidden = false
            overlayView.configure(overlay)
        } else {
            overlayView.isHidden = true
        }
        upLabel.text = [data.ownerName, data.date].compactMap({ $0 }).joined(separator: " · ")
        if var pic = data.pic {
            if pic.scheme == nil {
                pic = URL(string: "http:\(pic.absoluteString)")!
            }
            imageView.kf.setImage(with: pic, options: [.processor(DownsamplingImageProcessor(size: CGSize(width: 360, height: 202))), .cacheOriginalImage])
        }
        if let avatar = data.avatar(size: 240) {
            avatarView.isHidden = false
            avatarView.kf.setImage(with: avatar, options: [.processor(DownsamplingImageProcessor(size: CGSize(width: 80, height: 80))), .processor(RoundCornerImageProcessor(radius: .widthFraction(0.5))), .cacheSerializer(FormatIndicatedCacheSerializer.png)])
        } else {
            avatarView.isHidden = true
        }
        updateStyle()
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        if isFocused {
            startScroll()
        } else {
            stopScroll()
        }
    }

    private func startScroll() {
        titleLabel.holdScrolling = false
        titleLabel.restartLabel()
    }

    private func stopScroll() {
        titleLabel.shutdownLabel()
        titleLabel.holdScrolling = true
    }

    private func updateStyle() {
        let style = styleOverride ?? Settings.displayStyle
        titleLabel.font = style.titleFont
        upLabel.font = style.upFont
    }

    @objc private func actionLongPress(sender: UILongPressGestureRecognizer) {
        guard sender.state == .began else { return }
        onLongPress?()
    }

    @objc private func handleWatchProgressDidUpdate() {
        updateWatchProgress()
    }

    private func updateWatchProgress() {
        guard let progress = WatchProgressStore.shared.progress(for: currentWatchProgressAid), progress > 0 else {
            watchProgressFraction = 0
            watchProgressTrack.isHidden = true
            setNeedsLayout()
            return
        }
        watchProgressFraction = min(max(progress, 0), 1)
        watchProgressTrack.isHidden = false
        setNeedsLayout()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onLongPress = nil
        avatarView.image = nil
        currentWatchProgressAid = nil
        watchProgressFraction = 0
        watchProgressTrack.isHidden = true
        stopScroll()
    }

    deinit {
        NotificationCenter.default.removeObserver(self, name: .watchProgressDidUpdate, object: nil)
    }
}

extension FeedDisplayStyle {
    var fractionalWidth: CGFloat {
        switch self {
        case .large, .sideBar:
            return 0.33
        case .normal:
            return 0.25
        }
    }

    var fractionalHeight: CGFloat {
        switch self {
        case .large:
            return fractionalWidth / 1.5
        case .normal:
            return fractionalWidth / 1.5
        case .sideBar:
            return fractionalWidth / 1.15
        }
    }

    var heightEstimated: CGFloat {
        switch self {
        case .large:
            return 516
        case .normal, .sideBar:
            return 380
        }
    }

    var titleFont: UIFont {
        switch self {
        case .large:
            return UIFont.preferredFont(forTextStyle: .headline)
        case .normal:
            return UIFont.systemFont(ofSize: 30, weight: .semibold)
        case .sideBar:
            return UIFont.systemFont(ofSize: 26, weight: .semibold)
        }
    }

    var upFont: UIFont {
        switch self {
        case .large:
            return UIFont.preferredFont(forTextStyle: .footnote)
        case .normal:
            return UIFont.systemFont(ofSize: 24)
        case .sideBar:
            return UIFont.systemFont(ofSize: 20, weight: .semibold)
        }
    }
}
