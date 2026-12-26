// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit
import AVFoundation

extension MainViewController {

    @objc func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .video, .mpeg4Movie, .quickTimeMovie, .mp3, .wav, .audio]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false

        panel.begin { [weak self] response in
            guard response == .OK else { return }
            let urls = panel.urls
            guard !urls.isEmpty else { return }
            self?.loadVideos(urls: urls)
            if let firstURL = urls.first {
                Settings.shared.addRecentFile(firstURL)
            }
        }
    }

    func openFileAt(_ url: URL) {
        loadVideos(urls: [url])
        Settings.shared.addRecentFile(url)
    }

    func loadVideos(urls: [URL], preserveEdits: Bool = false) {
        Task {
            // Store original URLs before any processing
            await MainActor.run {
                self.originalSourceURLs = urls
                // Clean up previous temporary files
                self.cleanupTemporaryFiles()
            }

            var processedURLs: [URL] = []
            var newTempFiles: [URL] = []
            var remuxFailedCount = 0
            var transcodeFailedCount = 0

            for url in urls {
                var workingURL = url

                // Step 1: Check if file needs remuxing (container change)
                if await Remuxer.needsRemux(url: url) {
                    do {
                        Log("Remuxing \(url.path) to MP4...")
                        let result = try await Remuxer.remuxToMP4(inputURL: url) { progress in
                            Log("Remux progress: \(Int(progress * 100))%")
                        }
                        workingURL = result.outputURL
                        newTempFiles.append(result.outputURL)
                        Log("Remux complete: \(result.outputURL.path)")
                    } catch {
                        Log("Remux failed for \(url.path): \(error)")
                        remuxFailedCount += 1
                    }
                }

                // Step 2: Check if file needs transcoding (codec conversion)
                if await Remuxer.needsTranscode(url: workingURL) {
                    do {
                        Log("Transcoding \(workingURL.path) for compatibility...")
                        let result = try await Remuxer.transcodeToCompatible(inputURL: workingURL) { progress in
                            Log("Transcode progress: \(Int(progress * 100))%")
                        }
                        // Only add to temp files if it's a new file (not already a temp from remux)
                        if workingURL == result.outputURL {
                            // This shouldn't happen, but handle it
                        } else {
                            // Remove previous temp file if it was from remux
                            if let idx = newTempFiles.firstIndex(of: workingURL) {
                                newTempFiles.remove(at: idx)
                            }
                            newTempFiles.append(result.outputURL)
                        }
                        workingURL = result.outputURL
                        Log("Transcode complete: \(result.outputURL.path)")
                    } catch {
                        Log("Transcode failed for \(workingURL.path): \(error)")
                        transcodeFailedCount += 1
                    }
                }

                processedURLs.append(workingURL)
            }

            await MainActor.run {
                self.temporaryFiles = newTempFiles

                if !processedURLs.isEmpty {
                    self.playerController.load(urls: processedURLs)
                    self.playerView.attach(player: self.playerController.player)

                    if !preserveEdits {
                        self.cutPoints = []
                    }

                    // Reset UI to beginning
                    self.slider.value = 0
                    self.currentTimeLabel.stringValue = "00:00"
                    self.timeInputView.setTime(.zero)

                    self.rebuildSegments()

                    guard let firstURL = processedURLs.first else { return }

                    // Set default audio export format based on source file extension
                    let ext = firstURL.pathExtension.lowercased()
                    switch ext {
                    case "mp3":
                        Settings.shared.audioExportFormat = "mp3"
                    case "m4a", "aac":
                        Settings.shared.audioExportFormat = "aac"
                    case "wav":
                        Settings.shared.audioExportFormat = "wav"
                    default:
                        break  // Keep current setting
                    }

                    // Load waveform for audio files
                    Task {
                        do {
                            let data = try await WaveformLoader.load(from: firstURL)
                            await MainActor.run {
                                Log("Waveform loaded: \(data.sampleCount) samples")
                                self.waveformView.setWaveformData(data)
                                self.updateWaveformVisibility()
                                Log("WaveformView hidden: \(self.waveformView.isHidden), isAudioOnly: \(self.playerController.isAudioOnly)")
                            }
                        } catch {
                            await MainActor.run {
                                Log("Waveform load failed: \(error)")
                                self.waveformView.setWaveformData(nil)
                                self.updateWaveformVisibility()
                            }
                        }
                    }

                    Task {
                        let asset = AVURLAsset(url: firstURL)
                        if let track = try? await asset.loadTracks(withMediaType: .video).first {
                            let size = try? await track.load(.naturalSize)
                            let transform = try? await track.load(.preferredTransform)
                            Log("Video track: naturalSize=\(size ?? .zero), preferredTransform=\(transform ?? .identity)")
                            await MainActor.run {
                                self.videoNaturalSize = size ?? .zero
                                self.updateOverlayContentRect()
                                self.updateWaveformVisibility()
                            }
                        } else {
                            // No video track - this is audio-only
                            await MainActor.run {
                                self.videoNaturalSize = .zero
                                self.updateWaveformVisibility()
                            }
                        }
                    }

                    if Settings.shared.autoPlayOnOpen {
                        self.playerController.play()
                    } else {
                        self.playerController.seek(to: .zero)
                    }
                    self.updatePlayButtonIcon()
                }

                if remuxFailedCount > 0 {
                    self.showAlert(
                        title: L("alert.remuxFailed.title"),
                        message: L("alert.remuxFailed.message", remuxFailedCount),
                        recovery: nil
                    )
                }

                if transcodeFailedCount > 0 {
                    self.showAlert(
                        title: L("alert.transcodeFailed.title"),
                        message: L("alert.transcodeFailed.message", transcodeFailedCount),
                        recovery: nil
                    )
                }
            }
        }
    }

    func updateWaveformVisibility() {
        let isAudioOnly = playerController.isAudioOnly
        playerView.isHidden = isAudioOnly
        // WaveformView controls its own visibility based on having data
        // For video files, we should hide the waveform
        if !isAudioOnly {
            waveformView.isHidden = true
        }
    }

    @objc func appendVideo() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .video, .mpeg4Movie, .quickTimeMovie]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false

        panel.begin { [weak self] response in
            guard response == .OK, let self else { return }
            let urls = panel.urls
            guard !urls.isEmpty else { return }
            self.appendVideos(urls: urls)
        }
    }

    func appendVideos(urls: [URL]) {
        guard !playerController.urls.isEmpty else {
            loadVideos(urls: urls)
            return
        }
        // Use original source URLs for proper export directory resolution
        let combinedOriginals = originalSourceURLs + urls
        // Preserve already processed URLs and add new ones
        Task {
            var newProcessedURLs: [URL] = []
            var newTempFiles: [URL] = []
            for url in urls {
                var workingURL = url
                if await Remuxer.needsRemux(url: url) {
                    if let result = try? await Remuxer.remuxToMP4(inputURL: url, progress: { _ in }) {
                        workingURL = result.outputURL
                        newTempFiles.append(result.outputURL)
                    }
                }
                if await Remuxer.needsTranscode(url: workingURL) {
                    if let result = try? await Remuxer.transcodeToCompatible(inputURL: workingURL, progress: { _ in }) {
                        // Remove previous temp file if it was from remux
                        if let idx = newTempFiles.firstIndex(of: workingURL) {
                            newTempFiles.remove(at: idx)
                        }
                        workingURL = result.outputURL
                        newTempFiles.append(result.outputURL)
                    }
                }
                newProcessedURLs.append(workingURL)
            }

            await MainActor.run {
                self.originalSourceURLs = combinedOriginals
                self.temporaryFiles.append(contentsOf: newTempFiles)
                let allProcessed = self.playerController.urls + newProcessedURLs
                self.playerController.load(urls: allProcessed)
                self.rebuildSegments()
            }
        }
    }

    @objc func togglePlay() {
        guard requireVideoLoaded() else { return }
        playerController.togglePlay()
    }

    func updatePlayButtonIcon() {
        let isPlaying = playerController.player.timeControlStatus == .playing
        let name = isPlaying ? "pause.fill" : "play.fill"
        playButton.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }

    func sliderValueChanged(_ value: Double) {
        let duration = CMTimeGetSeconds(playerController.totalDuration)
        guard duration > 0 else { return }

        let target = CMTime(seconds: value * duration, preferredTimescale: 600)
        playerController.seek(to: target)
        currentTimeLabel.stringValue = TimeFormatter.displayString(from: target)
        timeInputView.setTime(target)
        updateWaveformProgress(target)
    }

    @objc func dontHideChanged() {
        Settings.shared.dontHideWindow = (dontHideCheckbox.state == .on)
    }

    @objc func volumeChanged() {
        let v = Float(volumeSlider.doubleValue)
        Settings.shared.volume = v
        if v <= 0 {
            Settings.shared.isMuted = true
        } else if Settings.shared.isMuted {
            Settings.shared.isMuted = false
        }
        applyVolume()
        updateMuteButtonIcon()
    }

    @objc func toggleMute() {
        Settings.shared.isMuted.toggle()
        applyVolume()
        updateMuteButtonIcon()
        updateVolumeSlider()
    }

    func applyVolume() {
        let effective = Settings.shared.isMuted ? 0 : Settings.shared.volume
        playerController.player.volume = effective
    }

    func updateMuteButtonIcon() {
        let name = Settings.shared.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill"
        muteButton.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }

    func adjustVolume(by delta: Float) {
        let base = Settings.shared.isMuted ? 0 : Settings.shared.volume
        let v = max(0, min(1, base + delta))
        Settings.shared.volume = v
        if v <= 0 {
            Settings.shared.isMuted = true
        } else if Settings.shared.isMuted {
            Settings.shared.isMuted = false
        }
        applyVolume()
        updateMuteButtonIcon()
        updateVolumeSlider()
    }

    func updateVolumeSlider() {
        let effective = Settings.shared.isMuted ? 0 : Settings.shared.volume
        volumeSlider.doubleValue = Double(effective)
    }

    /// Add cut points at file boundaries when multiple files are loaded.
    /// Each file becomes a separate segment with cut points between them.
    /// Returns true if any cut points were added.
    @discardableResult
    func addFileBoundaryCutPoints() -> Bool {
        let clips = playerController.clips
        guard clips.count > 1 else { return false }

        // Add cut points at the start of each file (except the first one)
        var boundaryPoints: [CMTime] = []
        for i in 1..<clips.count {
            let clip = clips[i]
            boundaryPoints.append(clip.startOnTimeline)
        }

        // Merge with existing cut points, avoiding duplicates
        var existing = Set(cutPoints.map { CMTimeGetSeconds($0) })
        var added = false
        for point in boundaryPoints {
            let seconds = CMTimeGetSeconds(point)
            if !existing.contains(seconds) {
                cutPoints.append(point)
                existing.insert(seconds)
                added = true
            }
        }

        if added {
            // Sort cut points by time
            cutPoints.sort { CMTimeCompare($0, $1) < 0 }
            // Rebuild segments to reflect the new cut points
            rebuildSegments()
        }

        return added
    }

    /// Clean up temporary files created during remux/transcode
    func cleanupTemporaryFiles() {
        for url in temporaryFiles {
            try? FileManager.default.removeItem(at: url)
        }
        temporaryFiles = []
    }
}
