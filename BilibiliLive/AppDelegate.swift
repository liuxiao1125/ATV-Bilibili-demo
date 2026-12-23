//
//  AppDelegate.swift
//  BilibiliLive
//
//  Created by Etan on 2021/3/27.
//

import AVFoundation
import CocoaLumberjackSwift
import Kingfisher
import TVServices
import UIKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow? {
        sceneDelegate?.window
    }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        Logger.setup()
        // Bound the shared on-disk image cache; Kingfisher evicts older entries when the limit is exceeded.
        ImageCache.default.diskStorage.config.sizeLimit = 100 * 1024 * 1024
        ImageCache.default.cleanExpiredDiskCache()
        AVInfoPanelCollectionViewThumbnailCellHook.start()
        AccountManager.shared.bootstrap()
        BiliBiliUpnpDMR.shared.start()
        URLSession.shared.configuration.headers.add(.userAgent("BiLiBiLi AppleTV Client/1.0.0 (github/yichengchen/ATV-Bilibili-live-demo)"))
        WebRequest.requestIndex()
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        TopShelfRefreshController.reloadIfNeeded()
    }

    func showLogin() {
        sceneDelegate?.showLogin()
    }

    func showTabBar() {
        sceneDelegate?.showTabBar()
    }

    func resetTabBar() {
        sceneDelegate?.resetTabBar()
    }

    static var shared: AppDelegate {
        return UIApplication.shared.delegate as! AppDelegate
    }

    private var sceneDelegate: SceneDelegate? {
        UIApplication.shared.connectedScenes.compactMap { $0.delegate as? SceneDelegate }.first
    }
}

private enum TopShelfRefreshController {
    private static let minimumInterval: TimeInterval = 15 * 60
    private static let lastReloadKey = "TopShelf.lastSystemReload"

    static func reloadIfNeeded() {
        let defaults = UserDefaults.standard
        let now = Date().timeIntervalSince1970
        let lastReload = defaults.double(forKey: lastReloadKey)
        guard now - lastReload >= minimumInterval else { return }

        // This asks tvOS to reload the extension; the extension owns network access
        // and its persistent last-known-good cache.
        TVTopShelfContentProvider.topShelfContentDidChange()
        defaults.set(now, forKey: lastReloadKey)
    }
}
