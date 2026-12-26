// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit
import AVFoundation
import ScreenCaptureKit
import UniformTypeIdentifiers

class MainViewController: NSViewController {
    let playerController = PlayerController()
    let playerView = PlayerView()
    let waveformView = WaveformView()

    let openButton: NSButton = {
        let b = NSButton(image: NSImage(systemSymbolName: "folder", accessibilityDescription: L("menu.file.open"))!,
                         target: nil, action: nil)
        b.bezelStyle = .rounded
        return b
    }()
    let playButton: NSButton = {
        let b = NSButton(image: NSImage(systemSymbolName: "play.fill", accessibilityDescription: L("menu.playback.playPause"))!,
                         target: nil, action: nil)
        b.bezelStyle = .rounded
        return b
    }()
    let slider = CustomSlider()
    let currentTimeLabel = NSTextField(labelWithString: "00:00.000")
    let durationLabel = NSTextField(labelWithString: "00:00.000")

    var isScrubbing = false

    let timeInputView = TimeInputView()

    let segmentBar = SegmentBarView()
    let setButton: NSButton = {
        let b = NSButton(image: NSImage(systemSymbolName: "scissors", accessibilityDescription: L("main.tooltip.setCutPoint"))!,
                         target: nil, action: nil)
        b.bezelStyle = .rounded
        return b
    }()
    var cutPoints: [CMTime] = []
    var segments: [Segment] = []
    var originalSourceURLs: [URL] = []  // Original URLs before any remux/transcode
    var temporaryFiles: [URL] = []  // Temporary files created during remux/transcode
    var isSkipping = false

    let exportButton: NSButton = {
        let b = NSButton(image: NSImage(systemSymbolName: "arrow.down.doc",
                                        accessibilityDescription: L("menu.file.export"))!,
                         target: nil, action: nil)
        b.bezelStyle = .rounded
        return b
    }()

    let cropOverlay = CropOverlayView()
    var videoNaturalSize: CGSize = .zero
    /// 4 points defining the crop region in ORIGINAL video coordinates.
    /// Order: topLeft, topRight, bottomRight, bottomLeft (clockwise from top-left).
    /// These points transform along with the video.
    var cropPoints: [CGPoint]?
    private var timeControlStatusObservation: NSKeyValueObservation?

    let recorder = RecorderController()
    let recordButton: NSButton = {
        let b = NSButton(image: NSImage(systemSymbolName: "record.circle",
                                        accessibilityDescription: L("recording.recordButton"))!,
                         target: nil, action: nil)
        b.title = ""
        b.bezelStyle = .rounded
        b.imagePosition = .imageLeading
        return b
    }()

    let recordModeMenu = NSMenu()
    let separator: NSBox = {
        let box = NSBox()
        box.boxType = .separator
        box.translatesAutoresizingMaskIntoConstraints = false
        return box
    }()

    let statusBar = StatusBarController()
    let dontHideCheckbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)

    let windowPicker = WindowPickerOverlay()
    let regionPicker = RegionPickerOverlay()

    let volumeSlider = NSSlider(value: 0.5, minValue: 0, maxValue: 1, target: nil, action: nil)
    let muteButton: NSButton = {
        let b = NSButton(image: NSImage(systemSymbolName: "speaker.wave.2.fill",
                                        accessibilityDescription: L("menu.playback.mute"))!,
                         target: nil, action: nil)
        b.bezelStyle = .rounded
        return b
    }()

    let menuButton: NSButton = {
        let b = NSButton(image: NSImage(systemSymbolName: "chevron.down",
                                        accessibilityDescription: L("main.tooltip.recordMode"))!,
                         target: nil, action: nil)
        b.isBordered = false
        return b
    }()

    let segmentListButton: NSButton = {
        let b = NSButton(image: NSImage(systemSymbolName: "list.bullet",
                                        accessibilityDescription: L("main.tooltip.segmentList"))!,
                         target: nil, action: nil)
        b.bezelStyle = .rounded
        return b
    }()

    let rotateLeftButton: NSButton = {
        let b = NSButton(image: NSImage(systemSymbolName: "rotate.left",
                                        accessibilityDescription: L("main.tooltip.rotateLeft"))!,
                         target: nil, action: nil)
        b.bezelStyle = .rounded
        return b
    }()

    let rotateRightButton: NSButton = {
        let b = NSButton(image: NSImage(systemSymbolName: "rotate.right",
                                        accessibilityDescription: L("main.tooltip.rotateRight"))!,
                         target: nil, action: nil)
        b.bezelStyle = .rounded
        return b
    }()

    let flipHorizontalButton: NSButton = {
        let b = NSButton(image: NSImage(systemSymbolName: "arrow.left.arrow.right",
                                        accessibilityDescription: L("main.tooltip.flipHorizontal"))!,
                         target: nil, action: nil)
        b.bezelStyle = .rounded
        return b
    }()

    let flipVerticalButton: NSButton = {
        let b = NSButton(image: NSImage(systemSymbolName: "arrow.up.arrow.down",
                                        accessibilityDescription: L("main.tooltip.flipVertical"))!,
                         target: nil, action: nil)
        b.bezelStyle = .rounded
        return b
    }()

    var segmentListWindowController: SegmentListWindowController?

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        view.wantsLayer = true
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        updateRecordButtonIcon()
        applyVolume()
        updateMuteButtonIcon()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(languageChanged),
            name: .languageChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(recordingModeChanged),
            name: .recordingModeChanged,
            object: nil
        )

        statusBar.show()
        statusBar.onCancel = { [weak self] in
            self?.cancelRecordingCountdown()
        }
        statusBar.onStop = { [weak self] in
            self?.stopRecording()
        }
        statusBar.onTogglePause = { [weak self] in
            self?.togglePauseRecording()
        }
        statusBar.onActivateWindow = { [weak self] in
            self?.activateWindow()
        }

        playerController.onClipsLoaded = { [weak self] in
            guard let self else { return }
            self.refreshTimelineUI()
            self.durationLabel.stringValue = TimeFormatter.displayString(
                from: self.playerController.totalDuration
            )
            // Update window title with filename
            if let firstURL = self.playerController.urls.first {
                let filename = firstURL.deletingPathExtension().lastPathComponent
                self.view.window?.title = "ClipForge - \(filename)"
            }
            // Auto-add cut points at file boundaries when multiple files are loaded
            self.addFileBoundaryCutPoints()
        }

        playerController.onLoadFailed = { [weak self] count in
            self?.showAlert(
                title: L("alert.someVideosNotLoaded.title"),
                message: L("alert.someVideosNotLoaded.message", count),
                recovery: L("alert.someVideosNotLoaded.recovery")
            )
        }

        recorder.onUnexpectedStop = { [weak self] error in
            guard let self else { return }
            self.showError(ClipForgeError.from(error))
            self.statusBar.setState(.idle)
            self.recordButton.isEnabled = true
            // Try to save whatever was recorded.
            self.recorder.stopRecording { url in
                if let url = url {
                    self.showAlert(title: L("alert.recordingSaved.title"),
                                   message: url.path)
                }
            }
        }

        setupCallbacks()
        setupTimeControlStatusObserver()
    }

    private func setupTimeControlStatusObserver() {
        timeControlStatusObservation = playerController.player.observe(\.timeControlStatus, options: [.new, .initial]) { [weak self] _, _ in
            self?.updatePlayButtonIcon()
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        timeControlStatusObservation?.invalidate()
    }

    @objc private func languageChanged() {
        updateLocalizedStrings()
    }

    @objc private func recordingModeChanged() {
        updateRecordButtonIcon()
    }

    private func updateLocalizedStrings() {
        dontHideCheckbox.title = L("main.dontHide")
        openButton.toolTip = L("main.tooltip.open")
        playButton.toolTip = L("main.tooltip.play")
        slider.toolTip = L("main.tooltip.scrub")
        setButton.toolTip = L("main.tooltip.setCutPoint")
        exportButton.toolTip = L("main.tooltip.export")
        recordButton.toolTip = L("main.tooltip.record")
        volumeSlider.toolTip = L("main.tooltip.volume")
        muteButton.toolTip = L("main.tooltip.mute")
        dontHideCheckbox.toolTip = L("main.tooltip.dontHide")
        cropOverlay.toolTip = L("main.tooltip.crop")
        segmentBar.toolTip = L("main.tooltip.timeline")
        menuButton.toolTip = L("main.tooltip.recordMode")
        segmentListButton.toolTip = L("main.tooltip.segmentList")
        rotateLeftButton.toolTip = L("main.tooltip.rotateLeft")
        rotateRightButton.toolTip = L("main.tooltip.rotateRight")
        flipHorizontalButton.toolTip = L("main.tooltip.flipHorizontal")
        flipVerticalButton.toolTip = L("main.tooltip.flipVertical")
        updatePlayButtonIcon()
        updateMuteButtonIcon()
        updateRecordButtonIcon()
    }

    func setupUI() {
        playerView.translatesAutoresizingMaskIntoConstraints = false
        waveformView.translatesAutoresizingMaskIntoConstraints = false
        openButton.translatesAutoresizingMaskIntoConstraints = false
        playButton.translatesAutoresizingMaskIntoConstraints = false
        slider.translatesAutoresizingMaskIntoConstraints = false
        currentTimeLabel.translatesAutoresizingMaskIntoConstraints = false
        durationLabel.translatesAutoresizingMaskIntoConstraints = false
        timeInputView.translatesAutoresizingMaskIntoConstraints = false
        segmentBar.translatesAutoresizingMaskIntoConstraints = false
        setButton.translatesAutoresizingMaskIntoConstraints = false
        exportButton.translatesAutoresizingMaskIntoConstraints = false
        cropOverlay.translatesAutoresizingMaskIntoConstraints = false
        recordButton.translatesAutoresizingMaskIntoConstraints = false
        dontHideCheckbox.translatesAutoresizingMaskIntoConstraints = false
        volumeSlider.translatesAutoresizingMaskIntoConstraints = false
        muteButton.translatesAutoresizingMaskIntoConstraints = false
        segmentListButton.translatesAutoresizingMaskIntoConstraints = false
        rotateLeftButton.translatesAutoresizingMaskIntoConstraints = false
        rotateRightButton.translatesAutoresizingMaskIntoConstraints = false
        flipHorizontalButton.translatesAutoresizingMaskIntoConstraints = false
        flipVerticalButton.translatesAutoresizingMaskIntoConstraints = false

        setButton.target = self
        setButton.action = #selector(addCutPoint)

        openButton.target = self
        openButton.action = #selector(openFile)

        playButton.target = self
        playButton.action = #selector(togglePlay)

        slider.onValueChanged = { [weak self] value in
            self?.sliderValueChanged(value)
        }
        slider.onDragBegin = { [weak self] in
            self?.isScrubbing = true
        }
        slider.onDragEnd = { [weak self] in
            self?.isScrubbing = false
        }

        currentTimeLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        durationLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        durationLabel.textColor = .secondaryLabelColor
        durationLabel.alignment = .right

        exportButton.target = self
        exportButton.action = #selector(exportVideo)

        dontHideCheckbox.title = L("main.dontHide")
        dontHideCheckbox.target = self
        dontHideCheckbox.action = #selector(dontHideChanged)
        dontHideCheckbox.state = Settings.shared.dontHideWindow ? .on : .off

        recordButton.target = self
        recordButton.action = #selector(recordButtonPressed)
        recordButton.sendAction(on: [.leftMouseUp, .rightMouseUp])

        menuButton.target = self
        menuButton.action = #selector(showRecordModeMenu)
        menuButton.translatesAutoresizingMaskIntoConstraints = false

        volumeSlider.target = self
        volumeSlider.action = #selector(volumeChanged)
        volumeSlider.isContinuous = true
        volumeSlider.doubleValue = Double(Settings.shared.volume)

        muteButton.target = self
        muteButton.action = #selector(toggleMute)

        segmentListButton.target = self
        segmentListButton.action = #selector(showSegmentList)
        segmentListButton.toolTip = L("main.tooltip.segmentList")

        rotateLeftButton.target = self
        rotateLeftButton.action = #selector(rotateVideoLeft)
        rotateLeftButton.toolTip = L("main.tooltip.rotateLeft")

        rotateRightButton.target = self
        rotateRightButton.action = #selector(rotateVideoRight)
        rotateRightButton.toolTip = L("main.tooltip.rotateRight")

        flipHorizontalButton.target = self
        flipHorizontalButton.action = #selector(flipVideoHorizontal)
        flipHorizontalButton.toolTip = L("main.tooltip.flipHorizontal")

        flipVerticalButton.target = self
        flipVerticalButton.action = #selector(flipVideoVertical)
        flipVerticalButton.toolTip = L("main.tooltip.flipVertical")

        segmentBar.onCutPointAdded = { [weak self] time in
            self?.addCutPointAt(time)
        }

        waveformView.onCutPointAdded = { [weak self] time in
            self?.addCutPointAt(time)
        }

        openButton.toolTip = L("main.tooltip.open")
        playButton.toolTip = L("main.tooltip.play")
        slider.toolTip = L("main.tooltip.scrub")
        setButton.toolTip = L("main.tooltip.setCutPoint")
        exportButton.toolTip = L("main.tooltip.export")
        recordButton.toolTip = L("main.tooltip.record")
        menuButton.toolTip = L("main.tooltip.recordMode")
        volumeSlider.toolTip = L("main.tooltip.volume")
        muteButton.toolTip = L("main.tooltip.mute")
        dontHideCheckbox.toolTip = L("main.tooltip.dontHide")
        cropOverlay.toolTip = L("main.tooltip.crop")
        segmentBar.toolTip = L("main.tooltip.timeline")


        view.addSubview(playerView)
        view.addSubview(waveformView)
        view.addSubview(openButton)
        view.addSubview(playButton)
        view.addSubview(slider)
        view.addSubview(currentTimeLabel)
        view.addSubview(durationLabel)
        view.addSubview(timeInputView)
        view.addSubview(segmentBar)
        view.addSubview(setButton)
        view.addSubview(exportButton)
        view.addSubview(cropOverlay)
        view.addSubview(recordButton)
        view.addSubview(menuButton)
        view.addSubview(separator)
        view.addSubview(dontHideCheckbox)
        view.addSubview(volumeSlider)
        view.addSubview(muteButton)
        view.addSubview(segmentListButton)
        view.addSubview(rotateLeftButton)
        view.addSubview(rotateRightButton)
        view.addSubview(flipHorizontalButton)
        view.addSubview(flipVerticalButton)

        timeInputView.onSeek = { [weak self] time in
            self?.playerController.seek(to: time)
            self?.currentTimeLabel.stringValue = TimeFormatter.displayString(from: time)
        }

        segmentBar.onSegmentClicked = { [weak self] index in
            self?.toggleSegment(at: index)
        }

        segmentBar.onCutPointDragged = { [weak self] index, time in
            guard let self, index < self.cutPoints.count else { return }
            self.cutPoints[index] = time
            self.rebuildSegments()
            let duration = CMTimeGetSeconds(self.playerController.totalDuration)
            if duration > 0 {
                self.slider.value = CMTimeGetSeconds(time) / duration
            }
            self.timeInputView.setTime(time)
            self.currentTimeLabel.stringValue = TimeFormatter.displayString(from: time)
        }

        segmentBar.onCutPointDragEnded = { [weak self] index, time in
            guard let self, index < self.cutPoints.count else { return }
            self.cutPoints[index] = time
            self.cutPoints.sort { CMTimeGetSeconds($0) < CMTimeGetSeconds($1) }
            self.rebuildSegments()
            self.playerController.seek(to: time)
        }

        segmentBar.onCutPointDeleted = { [weak self] index in
            guard let self, index < self.cutPoints.count else { return }
            self.registerUndo()
            self.cutPoints.remove(at: index)
            self.rebuildSegments()
        }

        segmentBar.onCutPointDragBegan = { [weak self] in
            self?.registerUndo()
        }

        NSLayoutConstraint.activate([
            cropOverlay.topAnchor.constraint(equalTo: playerView.topAnchor),
            cropOverlay.leadingAnchor.constraint(equalTo: playerView.leadingAnchor),
            cropOverlay.trailingAnchor.constraint(equalTo: playerView.trailingAnchor),
            cropOverlay.bottomAnchor.constraint(equalTo: playerView.bottomAnchor)
        ])

        cropOverlay.onSelectionChanged = { [weak self] rect in
            self?.updateCropRect(from: rect)
        }

        playerView.onFilesDropped = { [weak self] urls, replace in
            guard let self else { return }
            if replace || self.playerController.urls.isEmpty {
                self.loadVideos(urls: urls)
            } else {
                self.appendVideos(urls: urls)
            }
        }

        playerView.onLayoutChanged = { [weak self] in
            self?.updateOverlayContentRect()
        }

        NSLayoutConstraint.activate([
            playerView.topAnchor.constraint(equalTo: view.topAnchor),
            playerView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            playerView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            playerView.bottomAnchor.constraint(equalTo: segmentBar.topAnchor, constant: -12),

            waveformView.topAnchor.constraint(equalTo: playerView.topAnchor),
            waveformView.leadingAnchor.constraint(equalTo: playerView.leadingAnchor),
            waveformView.trailingAnchor.constraint(equalTo: playerView.trailingAnchor),
            waveformView.bottomAnchor.constraint(equalTo: playerView.bottomAnchor),

            segmentBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            segmentBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            segmentBar.bottomAnchor.constraint(equalTo: slider.topAnchor, constant: -6),
            segmentBar.heightAnchor.constraint(equalToConstant: 14),

            slider.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            slider.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            slider.bottomAnchor.constraint(equalTo: openButton.topAnchor, constant: -12),

            openButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            openButton.bottomAnchor.constraint(equalTo: setButton.topAnchor, constant: -8),

            playButton.leadingAnchor.constraint(equalTo: openButton.trailingAnchor, constant: 8),
            playButton.centerYAnchor.constraint(equalTo: openButton.centerYAnchor),

            currentTimeLabel.leadingAnchor.constraint(equalTo: playButton.trailingAnchor, constant: 12),
            currentTimeLabel.centerYAnchor.constraint(equalTo: openButton.centerYAnchor),

            durationLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            durationLabel.centerYAnchor.constraint(equalTo: openButton.centerYAnchor),
            durationLabel.widthAnchor.constraint(equalToConstant: 80),

            setButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            setButton.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -16),

            timeInputView.leadingAnchor.constraint(equalTo: setButton.trailingAnchor, constant: 12),
            timeInputView.centerYAnchor.constraint(equalTo: setButton.centerYAnchor),

            exportButton.leadingAnchor.constraint(equalTo: timeInputView.trailingAnchor, constant: 12),
            exportButton.centerYAnchor.constraint(equalTo: setButton.centerYAnchor),

            segmentListButton.leadingAnchor.constraint(equalTo: exportButton.trailingAnchor, constant: 8),
            segmentListButton.centerYAnchor.constraint(equalTo: setButton.centerYAnchor),

            rotateLeftButton.leadingAnchor.constraint(equalTo: segmentListButton.trailingAnchor, constant: 8),
            rotateLeftButton.centerYAnchor.constraint(equalTo: setButton.centerYAnchor),

            rotateRightButton.leadingAnchor.constraint(equalTo: rotateLeftButton.trailingAnchor, constant: 8),
            rotateRightButton.centerYAnchor.constraint(equalTo: setButton.centerYAnchor),

            flipHorizontalButton.leadingAnchor.constraint(equalTo: rotateRightButton.trailingAnchor, constant: 8),
            flipHorizontalButton.centerYAnchor.constraint(equalTo: setButton.centerYAnchor),

            flipVerticalButton.leadingAnchor.constraint(equalTo: flipHorizontalButton.trailingAnchor, constant: 8),
            flipVerticalButton.centerYAnchor.constraint(equalTo: setButton.centerYAnchor),

            separator.leadingAnchor.constraint(greaterThanOrEqualTo: flipVerticalButton.trailingAnchor, constant: 12),
            separator.trailingAnchor.constraint(equalTo: recordButton.leadingAnchor, constant: -12),
            separator.centerYAnchor.constraint(equalTo: setButton.centerYAnchor),
            separator.heightAnchor.constraint(equalToConstant: 20),
            separator.widthAnchor.constraint(equalToConstant: 1),

            recordButton.trailingAnchor.constraint(equalTo: menuButton.leadingAnchor, constant: -4),
            recordButton.centerYAnchor.constraint(equalTo: setButton.centerYAnchor),

            menuButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            menuButton.centerYAnchor.constraint(equalTo: setButton.centerYAnchor),

            dontHideCheckbox.trailingAnchor.constraint(equalTo: recordButton.leadingAnchor, constant: -8),
            dontHideCheckbox.centerYAnchor.constraint(equalTo: setButton.centerYAnchor),

            volumeSlider.trailingAnchor.constraint(equalTo: muteButton.leadingAnchor, constant: -8),
            volumeSlider.centerYAnchor.constraint(equalTo: openButton.centerYAnchor),
            volumeSlider.widthAnchor.constraint(equalToConstant: 50),

            muteButton.trailingAnchor.constraint(equalTo: durationLabel.leadingAnchor, constant: -12),
            muteButton.centerYAnchor.constraint(equalTo: openButton.centerYAnchor),
        ])
    }

    func setupCallbacks() {
        playerController.onTimeUpdate = { [weak self] time in
            guard let self, !self.isScrubbing else { return }

            if !self.isSkipping, !self.segments.isEmpty {
                if let current = self.segments.first(where: { $0.contains(time) }), !current.isKept {
                    self.isSkipping = true
                    if let nextKept = self.segments.first(where: {
                        CMTimeCompare($0.start, current.end) >= 0 && $0.isKept
                    }) {
                        self.playerController.seek(to: nextKept.start)
                    } else {
                        self.playerController.seek(to: self.playerController.totalDuration)
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        self.isSkipping = false
                    }
                    return
                }
            }

            self.currentTimeLabel.stringValue = TimeFormatter.displayString(from: time)
            self.updateSliderPosition(for: time)
            self.timeInputView.setTime(time)
            self.updateWaveformProgress(time)
        }

        playerController.onPlaybackEnded = { [weak self] in
            self?.playerController.seek(to: .zero)
            self?.updatePlayButtonIcon()
        }
    }

    func updateSliderPosition(for time: CMTime) {
        let duration = CMTimeGetSeconds(playerController.totalDuration)
        guard duration > 0 else { return }
        let current = CMTimeGetSeconds(time)
        slider.value = current / duration
    }

    func updateWaveformProgress(_ time: CMTime) {
        let duration = CMTimeGetSeconds(playerController.totalDuration)
        guard duration > 0 else { return }
        let current = CMTimeGetSeconds(time)
        waveformView.setProgress(current / duration)
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        updateOverlayContentRect()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(playerView)
    }

    func showAlert(title: String, message: String, recovery: String? = nil) {
        let alert = NSAlert()
        alert.messageText = title
        var info = message
        if let recovery = recovery, !recovery.isEmpty {
            if !info.isEmpty {
                info += "\n\n"
            }
            info += recovery
        }
        alert.informativeText = info
        alert.alertStyle = .informational
        alert.addButton(withTitle: L("alert.ok"))
        if let window = view.window {
            alert.beginSheetModal(for: window, completionHandler: nil)
        } else {
            alert.runModal()
        }
    }

    func showError(_ error: Error) {
        let cf = ClipForgeError.from(error)
        let alert = NSAlert()
        alert.messageText = cf.errorDescription ?? L("error.unknown")
        alert.informativeText = cf.recoverySuggestion ?? ""
        alert.alertStyle = .warning
        alert.addButton(withTitle: L("alert.ok"))

        // Special case: permission errors offer a shortcut to System Settings.
        switch cf {
        case .screenRecordingPermissionDenied, .microphonePermissionDenied:
            alert.addButton(withTitle: L("alert.openSystemSettings"))
        default:
            break
        }

        let handler: (NSApplication.ModalResponse) -> Void = { response in
            if response == .alertSecondButtonReturn {
                let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!
                NSWorkspace.shared.open(url)
            }
        }

        if let window = view.window {
            alert.beginSheetModal(for: window, completionHandler: handler)
        } else {
            handler(alert.runModal())
        }
    }

    // MARK: - Actions exposed to AppActions

    func openFileAction() { openFile() }
    func appendVideoAction() { appendVideo() }
    func exportVideoAction() { exportVideo() }
    func togglePlayAction() { togglePlay() }
    func recordButtonPressedAction() { recordButtonPressed() }
    func toggleMuteAction() { toggleMute() }

    func setRecordingMode(_ mode: RecordingMode) {
        Settings.shared.recordingMode = mode
        updateRecordButtonIcon()
        rebuildRecordModeMenu()
    }

    @objc func rotateVideoLeft() {
        playerView.rotateClockwise()
        updateOverlayForRotation()
    }

    @objc func rotateVideoRight() {
        playerView.rotateCounterClockwise()
        updateOverlayForRotation()
    }

    @objc func flipVideoHorizontal() {
        playerView.flipHorizontal()
        updateOverlayForRotation()
    }

    @objc func flipVideoVertical() {
        playerView.flipVertical()
        updateOverlayForRotation()
    }

    private func updateOverlayForRotation() {
        // Update the content rect to match the rotated video display
        // videoDisplayRect now uses effective (swapped) dimensions for 90°/270° rotations
        // updateOverlayContentRect will preserve the selection from effectiveCropRect
        updateOverlayContentRect()
    }

    func stepFrames(_ count: Int) {
        guard playerController.totalDuration.isValid else { return }
        let globalCurrent = playerController.globalCurrentTime()
        let current = CMTimeGetSeconds(globalCurrent)
        let frameDuration = 1.0 / 30.0
        let target = max(0, min(
            current + Double(count) * frameDuration,
            CMTimeGetSeconds(playerController.totalDuration)
        ))
        playerController.seek(to: CMTime(seconds: target, preferredTimescale: 600))
    }

    func seek(bySeconds seconds: Double) {
        playerController.seek(bySeconds: seconds)
    }

    func resetCropSelection() {
        cropOverlay.resetSelection()
    }

    @discardableResult
    func requireVideoLoaded() -> Bool {
        if playerController.urls.isEmpty {
            showError(ClipForgeError.noVideoLoaded)
            return false
        }
        return true
    }
}
