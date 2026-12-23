// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit

extension MainViewController {

    func updateOverlayContentRect() {
        guard videoNaturalSize.width > 0 else { return }
        let displayRect = playerView.videoDisplayRect(for: videoNaturalSize)
        cropOverlay.contentRect = displayRect

        // If there's an existing crop, display it
        if let crop = cropPoints {
            let effectiveSize = playerView.effectiveVideoSize(for: videoNaturalSize)
            let screenRect = centerBasedToScreen(crop, displayRect: displayRect, effectiveSize: effectiveSize)
            cropOverlay.setSelectionRect(screenRect, silent: true)
        } else {
            cropOverlay.resetSelection()
        }
    }

    func updateCropRect(from selectionRect: NSRect) {
        guard videoNaturalSize.width > 0 else { return }
        let displayRect = cropOverlay.contentRect
        guard displayRect.width > 0, displayRect.height > 0 else { return }

        let effectiveSize = playerView.effectiveVideoSize(for: videoNaturalSize)
        cropPoints = screenToCenterBased(selectionRect, displayRect: displayRect, effectiveSize: effectiveSize)
    }

    /// Convert screen rect to center-based coordinates (relative to original video center).
    private func screenToCenterBased(_ screenRect: NSRect, displayRect: NSRect, effectiveSize: CGSize) -> [CGPoint] {
        let rotation = normalizedRotation(playerView.rotationDegrees)
        let hFlip = playerView.isHorizontallyFlipped
        let vFlip = playerView.isVerticallyFlipped
        let origW = videoNaturalSize.width
        let origH = videoNaturalSize.height

        let effW = (rotation == 90 || rotation == 270) ? origH : origW
        let effH = (rotation == 90 || rotation == 270) ? origW : origH

        let scaleX = effW / displayRect.width
        let scaleY = effH / displayRect.height

        let effX = (screenRect.minX - displayRect.minX) * scaleX
        let effY = (screenRect.minY - displayRect.minY) * scaleY
        let effWRect = screenRect.width * scaleX
        let effHRect = screenRect.height * scaleY

        let corners = [
            CGPoint(x: effX, y: effY),
            CGPoint(x: effX + effWRect, y: effY),
            CGPoint(x: effX + effWRect, y: effY + effHRect),
            CGPoint(x: effX, y: effY + effHRect)
        ]

        let effCenterX = effW / 2
        let effCenterY = effH / 2

        return corners.map { corner in
            var x = corner.x - effCenterX
            var y = effCenterY - corner.y

            if hFlip { x = -x }
            if vFlip { y = -y }

            let rad = Double(rotation) * .pi / 180
            let cosR = cos(rad)
            let sinR = sin(rad)
            let rotX = x * cosR - y * sinR
            let rotY = x * sinR + y * cosR

            return CGPoint(x: rotX, y: rotY)
        }
    }

    /// Convert center-based coordinates to screen rect.
    private func centerBasedToScreen(_ points: [CGPoint], displayRect: NSRect, effectiveSize: CGSize) -> NSRect {
        let rotation = normalizedRotation(playerView.rotationDegrees)
        let hFlip = playerView.isHorizontallyFlipped
        let vFlip = playerView.isVerticallyFlipped
        let origW = videoNaturalSize.width
        let origH = videoNaturalSize.height

        let effW = (rotation == 90 || rotation == 270) ? origH : origW
        let effH = (rotation == 90 || rotation == 270) ? origW : origH

        let effCenterX = effW / 2
        let effCenterY = effH / 2

        let screenPoints = points.map { point in
            let x = point.x
            let y = point.y

            let rad = -Double(rotation) * .pi / 180
            let cosR = cos(rad)
            let sinR = sin(rad)
            var rotX = x * cosR - y * sinR
            var rotY = x * sinR + y * cosR

            if hFlip { rotX = -rotX }
            if vFlip { rotY = -rotY }

            let effX = effCenterX + rotX
            let effY = effCenterY - rotY

            let scaleX = displayRect.width / CGFloat(effW)
            let scaleY = displayRect.height / CGFloat(effH)
            let screenX = displayRect.minX + effX * scaleX
            let screenY = displayRect.minY + effY * scaleY

            return CGPoint(x: screenX, y: screenY)
        }

        return boundingRect(from: screenPoints)
    }

    private func normalizedRotation(_ rotation: CGFloat) -> Int {
        var r = Int(rotation) % 360
        if r < 0 { r += 360 }
        return r
    }

    private func boundingRect(from points: [CGPoint]) -> NSRect {
        guard points.count == 4 else { return .zero }
        let minX = points.map { $0.x }.min() ?? 0
        let maxX = points.map { $0.x }.max() ?? 0
        let minY = points.map { $0.y }.min() ?? 0
        let maxY = points.map { $0.y }.max() ?? 0
        return NSRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// Get the crop rect in original video coordinates for export.
    func cropRectForExport() -> NSRect? {
        guard let points = cropPoints else { return nil }

        let origW = videoNaturalSize.width
        let origH = videoNaturalSize.height
        let centerX = origW / 2
        let centerY = origH / 2

        // Convert center-based to top-left origin
        let topLeftPoints = points.map { point in
            CGPoint(x: centerX + point.x, y: centerY - point.y)
        }

        let rect = boundingRect(from: topLeftPoints)

        // Ensure even dimensions
        let evenW = floor(rect.width / 2) * 2
        let evenH = floor(rect.height / 2) * 2

        return NSRect(x: rect.minX, y: rect.minY, width: evenW, height: evenH)
    }

    /// Diagnostic info for export - prints key coordinate information
    func printCropDiagnostic() {
        guard videoNaturalSize.width > 0 else { return }

        Log("=== CROP ===")
        Log("视频尺寸: \(Int(videoNaturalSize.width)) x \(Int(videoNaturalSize.height))")

        let selectionRect = cropOverlay.selectionRect
        Log("选择区域(屏幕): \(selectionRect)")

        if let points = cropPoints {
            let centerX = videoNaturalSize.width / 2
            let centerY = videoNaturalSize.height / 2
            let topLeftPoints = points.map { CGPoint(x: centerX + $0.x, y: centerY - $0.y) }
            let rect = boundingRect(from: topLeftPoints)
            Log("crop区域(视频): \(rect)")
        }
        Log("=== END ===")
    }
}
