import SwiftUI
import UIKit

/// Auch über präsentierten Blättern, synchron beim Verlassen der einzelnen Szene.
struct Szenenschutz: UIViewRepresentable {
    func makeUIView(context: Context) -> Waechter { Waechter() }
    func updateUIView(_ uiView: Waechter, context: Context) {}

    final class Waechter: UIView {
        private let decke = UIView()
        override func didMoveToWindow() {
            super.didMoveToWindow()
            let nc = NotificationCenter.default
            nc.removeObserver(self)
            decke.removeFromSuperview()
            guard let szene = window?.windowScene else { return }
            nc.addObserver(self, selector: #selector(zu), name: UIScene.willDeactivateNotification, object: szene)
            nc.addObserver(self, selector: #selector(auf), name: UIScene.didActivateNotification, object: szene)
            if szene.activationState != .foregroundActive { zu() }
        }
        @objc private func zu() {
            guard let window else { return }
            decke.backgroundColor = UIColor(KP.tief)
            decke.frame = window.bounds
            decke.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            decke.accessibilityViewIsModal = true
            window.addSubview(decke)
        }
        @objc private func auf() { decke.removeFromSuperview() }
    }
}
