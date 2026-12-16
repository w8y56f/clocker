// Copyright © 2015–2026 Adrak Studio LLC

import Cocoa
import Sparkle
import SwiftUI

struct AboutUsConstants {
    static let AboutUsNibIdentifier = "CLAboutWindows"
    static let GitHubURL = "https://github.com/abhishekbanthia/Clocker/?ref=ClockerApp"
    static let PayPalURL = "https://paypal.me/abhishekbanthia1712"
    static let TwitterLink = "https://twitter.com/clocker_support/?ref=ClockerApp"
    static let TwitterFollowIntentLink = "https://twitter.com/intent/follow?screen_name=clocker_support"
    static let AppStoreLink = "macappstore://itunes.apple.com/us/app/clocker/id1056643111?action=write-review"
    static let AppStoreUpdateLink = "macappstore://itunes.apple.com/us/app/clocker/id1056643111"
    static let CrowdInLocalizationLink = "https://crwd.in/clocker"
}

class AboutViewController: ParentViewController {
    @IBOutlet private var versionField: NSTextField!
    @IBOutlet private var revisionField: NSTextField!
    @IBOutlet private var revisionHeight: NSLayoutConstraint!
    @IBOutlet private var poweredByField: NSTextField!
    @IBOutlet private var upstreamButton: PointingHandCursorButton!

    private lazy var checkButton = NSButton(title: "", target: self, action: #selector(checkForUpdates))
    private lazy var automaticCheck = NSButton(checkboxWithTitle: "", target: self, action: #selector(toggleAutomaticChecks))
    private var availability: NSKeyValueObservation?

    override func viewDidLoad() {
        super.viewDidLoad()

        let bundle = Bundle.main
        let appDisplayName = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") ?? "Clocker"
        let shortVersion = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") ?? "N/A"
        let longVersion = bundle.object(forInfoDictionaryKey: "CFBundleVersion") ?? "N/A"
        versionField.stringValue = "\(appDisplayName) \(shortVersion) (\(longVersion))"

        let revision = bundle.url(forResource: "ClockerBuildRevision", withExtension: "txt")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        revisionField.stringValue = revision.isEmpty ? "" : "(\(revision))"
        revisionField.isHidden = revision.isEmpty
        if revision.isEmpty {
            revisionHeight.constant = 0
        }

        setupUpdateControls()
        updateTheme()
        NotificationCenter.default.addObserver(self, selector: #selector(updateTheme),
                                               name: .themeDidChangeNotification, object: nil)
    }

    private func setupUpdateControls() {
        let updates = ClockerUpdates.shared
        guard updates.isSupported else { return }
        let controls = NSStackView(views: [checkButton, automaticCheck])
        controls.orientation = .vertical
        controls.alignment = .centerX
        controls.spacing = 8
        controls.translatesAutoresizingMaskIntoConstraints = false
        checkButton.bezelStyle = .rounded
        checkButton.setAccessibilityIdentifier("CheckForUpdates")
        view.addSubview(controls)
        NSLayoutConstraint.activate([
            controls.topAnchor.constraint(equalTo: upstreamButton.bottomAnchor, constant: 16),
            controls.centerXAnchor.constraint(equalTo: view.centerXAnchor),
        ])
        refreshInterfaceLanguage()
        availability = updates.updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] _, change in
            let enabled = change.newValue ?? false
            DispatchQueue.main.async { self?.checkButton.isEnabled = enabled || updates.startupError != nil }
        }
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        automaticCheck.state = ClockerUpdates.shared.automaticallyChecks ? .on : .off
    }

    override func refreshInterfaceLanguage() {
        super.refreshInterfaceLanguage()
        checkButton.title = "Check Now".localized()
        automaticCheck.title = "Automatically Check for Updates".localized()
    }

    @objc private func checkForUpdates() {
        ClockerUpdates.shared.check()
    }

    @objc private func toggleAutomaticChecks() {
        ClockerUpdates.shared.setAutomaticallyChecks(automaticCheck.state == .on)
    }

    @IBAction private func openUpstream(_: NSButton) {
        guard let url = URL(string: "https://github.com/n0shake/clocker") else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func updateTheme() {
        let foreground = Themer.shared().mainTextColor()
        versionField.textColor = foreground
        revisionField.textColor = foreground.withAlphaComponent(0.65)
        poweredByField.textColor = foreground

        let title = NSMutableAttributedString(string: "Forked from Clocker by Abhishek Banthia",
                                              attributes: [.foregroundColor: foreground,
                                                           .font: NSFont.systemFont(ofSize: 13)])
        let linkRange = (title.string as NSString).range(of: "Clocker by Abhishek Banthia")
        title.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: linkRange)
        upstreamButton.attributedTitle = title
    }
}

@MainActor
final class ClockerUpdates: ObservableObject {
    static let shared = ClockerUpdates()
    @Published private(set) var automaticallyChecks = true

    private let driver: UpdateUserDriver
    let updater: SPUUpdater
    private(set) var startupError: Error?

    private init() {
        let driver = UpdateUserDriver(hostBundle: .main, delegate: nil)
        self.driver = driver
        updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: driver, delegate: nil)
        // Sparkle owns the preference and its scheduling, including the last check date.
        automaticallyChecks = updater.automaticallyChecksForUpdates
    }

    var isSupported: Bool {
        let receipt = Bundle.main.bundleURL.appendingPathComponent("Contents/_MASReceipt/receipt")
        return !FileManager.default.fileExists(atPath: receipt.path)
    }

    func start() {
        guard isSupported else { return }
        do {
            try updater.start()
        } catch {
            startupError = error
        }
    }

    func setAutomaticallyChecks(_ enabled: Bool) {
        updater.automaticallyChecksForUpdates = enabled
        automaticallyChecks = updater.automaticallyChecksForUpdates
    }

    func check() {
        if let startupError {
            let alert = NSAlert()
            alert.messageText = "Could Not Check for Updates".localized()
            alert.informativeText = startupError.localizedDescription
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        } else {
            updater.checkForUpdates()
        }
    }
}

@MainActor
private final class UpdateUserDriver: SPUStandardUserDriver {
    private var offer: NSPanel?

    override func showUpdateFound(with appcastItem: SUAppcastItem, state: SPUUserUpdateState,
                                  reply: @escaping (SPUUserUpdateChoice) -> Void) {
        // Let Sparkle handle informational releases and updates that are already staged.
        guard state.stage == .notDownloaded, !appcastItem.isInformationOnlyUpdate else {
            super.showUpdateFound(with: appcastItem, state: state, reply: reply)
            return
        }
        super.dismissUpdateInstallation()
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 310),
                            styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = String(format: "Version %@ Is Available".localized(), appcastItem.displayVersionString)
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: UpdateOffer(
            notes: appcastItem.itemDescription,
            finish: { [weak self] choice, stopAutomaticChecks in
                if stopAutomaticChecks {
                    ClockerUpdates.shared.setAutomaticallyChecks(false)
                }
                self?.closeOffer()
                reply(choice)
            }
        ))
        offer = panel
        panel.center()
        showUpdateInFocus()
    }

    override func showUpdateInFocus() {
        if let offer {
            NSApp.activate(ignoringOtherApps: true)
            offer.makeKeyAndOrderFront(nil)
        } else {
            super.showUpdateInFocus()
        }
    }

    override func dismissUpdateInstallation() {
        closeOffer()
        super.dismissUpdateInstallation()
    }

    private func closeOffer() {
        offer?.close()
        offer = nil
    }
}

private struct UpdateOffer: View {
    @ObservedObject private var updates = ClockerUpdates.shared
    @State private var stopAutomaticChecks = false
    let notes: String?
    let finish: (SPUUserUpdateChoice, Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView {
                Text(notes ?? "No release notes were provided.".localized())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Toggle("Stop Checking for Updates Automatically".localized(), isOn: Binding(
                get: { stopAutomaticChecks || !updates.automaticallyChecks },
                set: { stopAutomaticChecks = $0 }
            ))
            .disabled(!updates.automaticallyChecks)
            Text("You can turn automatic update checks back on in About.".localized())
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Button("Skip This Version".localized()) { finish(.skip, stopAutomaticChecks) }
                Spacer()
                Button("Later".localized()) { finish(.dismiss, stopAutomaticChecks) }
                    .keyboardShortcut(.cancelAction)
                Button("Download and Install".localized()) { finish(.install, stopAutomaticChecks) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460, height: 310)
    }
}
