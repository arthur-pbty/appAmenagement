import SwiftUI
import UIKit

/// Surface tactile transparente posée sur le plan.
///
/// SwiftUI ne fournit pas de déplacement à deux doigts combiné au pincement ; on s'appuie donc sur
/// les `UIGestureRecognizer` natifs, qui offrent le point d'ancrage exact du pincement et une
/// distinction fiable entre un et deux doigts :
/// - 1 doigt, glisser : déplacer la sélection / poignées / plan ;
/// - 2 doigts : déplacer le plan + pincer pour zoomer (simultanément) ;
/// - toucher : sélectionner ; appui long : sélection multiple ;
/// - double toucher sur le fond : zoom avant.
struct PlanGestureView: UIViewRepresentable {
    var onTap: (CGPoint) -> Void
    var onDoubleTap: (CGPoint) -> Void
    var onLongPress: (CGPoint) -> Void
    var onDragBegan: (CGPoint) -> Void
    var onDragChanged: (_ translation: CGPoint, _ location: CGPoint, _ delta: CGPoint) -> Void
    var onDragEnded: () -> Void
    var onPan: (CGPoint) -> Void
    var onPinch: (_ factor: CGFloat, _ anchor: CGPoint) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        let c = context.coordinator

        let drag = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.drag(_:)))
        drag.maximumNumberOfTouches = 1
        drag.delegate = c

        let twoFinger = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.twoFingerPan(_:)))
        twoFinger.minimumNumberOfTouches = 2
        twoFinger.delegate = c

        let pinch = UIPinchGestureRecognizer(target: c, action: #selector(Coordinator.pinch(_:)))
        pinch.delegate = c

        let doubleTap = UITapGestureRecognizer(target: c, action: #selector(Coordinator.doubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2

        let tap = UITapGestureRecognizer(target: c, action: #selector(Coordinator.tap(_:)))
        tap.require(toFail: doubleTap)

        let longPress = UILongPressGestureRecognizer(target: c, action: #selector(Coordinator.longPress(_:)))
        longPress.minimumPressDuration = 0.4
        longPress.allowableMovement = 8
        longPress.delegate = c

        [drag, twoFinger, pinch, doubleTap, tap, longPress].forEach(view.addGestureRecognizer)
        c.dragRecognizer = drag
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: PlanGestureView
        weak var dragRecognizer: UIPanGestureRecognizer?
        private var lastTranslation: CGPoint = .zero
        private var lastTwoFingerTranslation: CGPoint = .zero
        private var isDragging = false

        init(parent: PlanGestureView) {
            self.parent = parent
        }

        @objc func tap(_ g: UITapGestureRecognizer) {
            guard g.state == .ended else { return }
            parent.onTap(g.location(in: g.view))
        }

        @objc func doubleTap(_ g: UITapGestureRecognizer) {
            guard g.state == .ended else { return }
            parent.onDoubleTap(g.location(in: g.view))
        }

        @objc func longPress(_ g: UILongPressGestureRecognizer) {
            if g.state == .began { parent.onLongPress(g.location(in: g.view)) }
        }

        @objc func drag(_ g: UIPanGestureRecognizer) {
            let location = g.location(in: g.view)
            switch g.state {
            case .began:
                // Point de départ réel du doigt (avant le seuil de déclenchement).
                let t = g.translation(in: g.view)
                isDragging = true
                lastTranslation = .zero
                parent.onDragBegan(CGPoint(x: location.x - t.x, y: location.y - t.y))
                fallthrough
            case .changed:
                guard isDragging else { return }
                let t = g.translation(in: g.view)
                let delta = CGPoint(x: t.x - lastTranslation.x, y: t.y - lastTranslation.y)
                lastTranslation = t
                parent.onDragChanged(t, location, delta)
            case .ended, .cancelled, .failed:
                if isDragging { parent.onDragEnded() }
                isDragging = false
            default:
                break
            }
        }

        @objc func twoFingerPan(_ g: UIPanGestureRecognizer) {
            switch g.state {
            case .began:
                // Un second doigt interrompt proprement un glisser en cours.
                if isDragging {
                    parent.onDragEnded()
                    isDragging = false
                }
                lastTwoFingerTranslation = g.translation(in: g.view)
            case .changed:
                let t = g.translation(in: g.view)
                parent.onPan(CGPoint(x: t.x - lastTwoFingerTranslation.x, y: t.y - lastTwoFingerTranslation.y))
                lastTwoFingerTranslation = t
            default:
                break
            }
        }

        @objc func pinch(_ g: UIPinchGestureRecognizer) {
            switch g.state {
            case .began, .changed:
                if isDragging {
                    parent.onDragEnded()
                    isDragging = false
                }
                parent.onPinch(g.scale, g.location(in: g.view))
                g.scale = 1
            default:
                break
            }
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            // Pincement et déplacement à deux doigts fonctionnent ensemble.
            let pair: Set<ObjectIdentifier> = [ObjectIdentifier(type(of: g)), ObjectIdentifier(type(of: other))]
            let twoFingerKinds: Set<ObjectIdentifier> = [ObjectIdentifier(UIPinchGestureRecognizer.self), ObjectIdentifier(UIPanGestureRecognizer.self)]
            if pair.isSubset(of: twoFingerKinds), g !== dragRecognizer, other !== dragRecognizer {
                return true
            }
            return false
        }
    }
}
