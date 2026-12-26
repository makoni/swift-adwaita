// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

// Generated from Adw-1.gir, then edited by hand: do not regenerate.
import CAdwaita
import GObjectSupport

/// An animation target that directly updates a GObject property.
///
/// Wraps `AdwPropertyAnimationTarget`. Instead of using a callback, this
/// target animates a named property on a GObject instance directly. The
/// property must be writable and accept a `double` value.
///
/// ```swift
/// let target = PropertyAnimationTarget(object: label, property: .opacity)
/// let fade = TimedAnimation(widget: label, from: 0, to: 1, duration: 300, target: target)
/// fade.play()
/// ```
///
/// - Since: libadwaita 1.2
@MainActor
public final class PropertyAnimationTarget: AnimationTarget {
    /// Animates `property` of `object`.
    ///
    /// The target does not keep `object` alive.
    ///
    /// - Precondition: `object` has the property.
    public init(object: GObjectRef, property: PropertyName) {
        precondition(object.hasProperty(property), "No property \(property.name) to animate")
        super.init(
            raw: UnsafeMutableRawPointer(adw_property_animation_target_new(object.gobjectPointer, property.name)))
    }

    required init(raw pointer: UnsafeMutableRawPointer) {
        super.init(raw: pointer)
    }
}
