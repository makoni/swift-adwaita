// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

import CAdwaita
import Foundation
import GObjectSupport

/// Plays back an animated raster image (GIF, animated WebP, etc.) by driving a
/// ``Picture`` with frames sourced from a `GdkPixbufAnimation` iterator.
///
/// The player owns the animation and its iterator for its lifetime and
/// releases them on deinit (isolated to the main actor).
///
/// > Note: The underlying `GdkPixbufAnimation` API was soft-deprecated in
/// > gdk-pixbuf 2.44 (February 2026, Ubuntu 26.04). There's no drop-in
/// > replacement yet — the upstream story is `libglycin` 2.x shipping
/// > with GNOME 51 on 2026-09-16 (or whenever distros refresh past the
/// > current `glycin 2.1~beta` package). This wrapper goes through
/// > deprecation-suppressed shims in `CAdwaita/shim.h` to keep the Swift
/// > compiler quiet; no behavioural change. Migrate to glycin's frame
/// > iterator when the stable C API is broadly available.
///
/// ```swift
/// let picture = Picture()
/// if let player = try AnimatedImagePlayer(contentsOf: gifURL, displayedBy: picture) {
///     player.start()
/// }
/// ```
@MainActor
public final class AnimatedImagePlayer {

    /// Intrinsic pixel dimensions reported by the animation.
    public struct Metadata: Sendable, Equatable {
        public let width: Int
        public let height: Int

        public init(width: Int, height: Int) {
            self.width = width
            self.height = height
        }
    }

    /// Intrinsic pixel dimensions of the animation.
    public let metadata: Metadata

    /// Whether ``start()`` has been called and ``stop()`` has not yet run.
    public private(set) var isPlaying: Bool = false

    private let picture: Picture
    private var animation: OpaquePointer?
    private var iterator: OpaquePointer?
    private var timerSourceID: UInt32?
    /// The iterator's position on its own clock, which moves by each frame's
    /// delay. On the wall clock, a frame advanced early would be the same one.
    private var frameTime: GTimeVal

    /// Creates a player for the animated image at `fileURL`, rendering frames
    /// into `picture`.
    ///
    /// The first frame is pushed into the picture eagerly so the UI has
    /// something to display before ``start()`` is called.
    ///
    /// - Parameters:
    ///   - fileURL: A file URL pointing to an animated raster image.
    ///   - picture: The ``Picture`` whose paintable will be updated on each frame.
    /// - Throws: ``ImageDecodingError/decodeFailed(_:)`` if the file cannot be
    ///   opened, or ``ImageDecodingError/invalidData`` if an iterator cannot
    ///   be created from the animation.
    /// - Returns: `nil` if the file decodes but contains only a single static
    ///   frame (e.g. a non-animated GIF). The caller should fall back to a
    ///   static loader in that case.
    public init?(contentsOf fileURL: URL, displayedBy picture: Picture) throws {
        var error: UnsafeMutablePointer<GError>?
        guard let animation = swiftadw_pixbuf_animation_new_from_file(fileURL.path, &error) else {
            let message =
                error.map { String(cString: $0.pointee.message) }
                ?? "gdk_pixbuf_animation_new_from_file returned NULL"
            if let error { g_error_free(error) }
            throw ImageDecodingError.decodeFailed(message)
        }
        guard swiftadw_pixbuf_animation_is_static_image(animation) == 0 else {
            g_object_unref(UnsafeMutableRawPointer(animation))
            return nil
        }
        var startTime = GTimeVal(tv_sec: 0, tv_usec: 0)
        guard let iterator = swiftadw_pixbuf_animation_get_iter(animation, &startTime) else {
            g_object_unref(UnsafeMutableRawPointer(animation))
            throw ImageDecodingError.invalidData
        }

        self.picture = picture
        self.animation = animation
        self.iterator = iterator
        frameTime = startTime
        metadata = Metadata(
            width: Int(swiftadw_pixbuf_animation_get_width(animation)),
            height: Int(swiftadw_pixbuf_animation_get_height(animation))
        )

        renderCurrentFrame()
    }

    /// Begins auto-advancing frames on the main-loop timer.
    public func start() {
        guard !isPlaying, iterator != nil else { return }
        isPlaying = true
        scheduleNext()
    }

    /// Stops auto-advancing frames. The currently displayed frame remains on screen.
    public func stop() {
        isPlaying = false
        if let timerSourceID {
            MainContext.cancel(sourceId: timerSourceID)
            self.timerSourceID = nil
        }
    }

    /// Advances the animation by one frame and updates the displayed paintable.
    ///
    /// Useful for manual frame control (e.g. headless rendering or tests). Has no
    /// effect if the player has already been stopped and its iterator released.
    public func advanceFrame() {
        advanceFrame(reschedule: false)
    }

    isolated deinit {
        stop()
        if let iterator {
            g_object_unref(UnsafeMutableRawPointer(iterator))
        }
        if let animation {
            g_object_unref(UnsafeMutableRawPointer(animation))
        }
    }
}

private extension AnimatedImagePlayer {
    func renderCurrentFrame() {
        guard let iterator,
            let pixbuf = swiftadw_pixbuf_animation_iter_get_pixbuf(iterator),
            let pixels = try? PixbufPixelDecoder.rgbaPixels(from: pixbuf)
        else {
            return
        }
        let texture = Texture(rgbaData: pixels.rgba, width: pixels.width, height: pixels.height)
        picture.setPaintable(texture)
    }

    func scheduleNext() {
        guard let iterator, isPlaying else { return }
        timerSourceID = MainContext.timeout(intervalMs: UInt32(frameDelay(of: iterator))) { [weak self] in
            guard let self, isPlaying else { return false }
            advanceFrame(reschedule: true)
            return false
        }
    }

    /// How long the current frame stays on screen, in milliseconds.
    func frameDelay(of iterator: OpaquePointer) -> Int {
        let delay = swiftadw_pixbuf_animation_iter_get_delay_time(iterator)
        return delay > 0 ? Int(delay) : 100
    }

    func advanceFrame(reschedule: Bool) {
        guard let iterator else { return }
        let microseconds = Int(frameTime.tv_usec) + frameDelay(of: iterator) * 1_000
        frameTime.tv_sec += numericCast(microseconds / 1_000_000)
        frameTime.tv_usec = numericCast(microseconds % 1_000_000)
        _ = swiftadw_pixbuf_animation_iter_advance(iterator, &frameTime)
        renderCurrentFrame()
        if reschedule {
            scheduleNext()
        }
    }
}
