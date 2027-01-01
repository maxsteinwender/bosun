import Combine
import Foundation
import Observation
import Sparkle

/// Updates inside the app, through Sparkle: it reads the feed of the latest GitHub release, checks the signature
/// against the public key in Info.plist, replaces the app and restarts it. Windows and texts come from Sparkle.
///
/// Sparkle asks on the second launch whether it may look for updates on its own. Until then it only does so on click.
@Observable
final class AppUpdater {
    static let shared = AppUpdater()

    /// False while a check is running, and in builds without updates.
    private(set) var canCheck = false
    /// Looks for a new version once a day. Sparkle stores the choice.
    var checksAutomatically = false {
        didSet {
            guard let updater, updater.automaticallyChecksForUpdates != checksAutomatically else { return }
            updater.automaticallyChecksForUpdates = checksAutomatically
        }
    }

    @ObservationIgnored private let controller: SPUStandardUpdaterController?
    @ObservationIgnored private var observers: Set<AnyCancellable> = []
    private var updater: SPUUpdater? { controller?.updater }

    /// Tests, previews and builds without a public key have no updates.
    var isAvailable: Bool { controller != nil }

    init(isEnabled: Bool = AppUpdater.hasPublicKey() && !AppDelegate.isRunningTests) {
        controller = isEnabled
            ? SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
            : nil
    }

    /// On launch. From here on Sparkle follows its own schedule.
    func start() {
        guard let controller else { return }
        controller.startUpdater()
        controller.updater.publisher(for: \.canCheckForUpdates)
            .sink { [weak self] in self?.canCheck = $0 }
            .store(in: &observers)
        controller.updater.publisher(for: \.automaticallyChecksForUpdates)
            .sink { [weak self] in self?.checksAutomatically = $0 }
            .store(in: &observers)
    }

    func check() {
        controller?.checkForUpdates(nil)
    }

    static func hasPublicKey(_ bundle: Bundle = .main) -> Bool {
        isPublicKey(bundle.object(forInfoDictionaryKey: "SUPublicEDKey") as? String)
    }

    /// An EdDSA public key is 32 bytes long.
    static func isPublicKey(_ text: String?) -> Bool {
        text.flatMap { Data(base64Encoded: $0) }?.count == 32
    }
}
