import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var ecran: Ecran?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Montre les rappels et reçoit le toucher.
    UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate
    GeneratedPluginRegistrant.register(with: self)
    if let r = registrar(forPlugin: "Ecran") { ecran = Ecran(r.messenger()) }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

/// Luminosité au maximum et écran allumé tant qu'un billet est montré.
/// La luminosité vaut pour tout le téléphone : on la rend dès que l'app n'est plus devant.
private class Ecran {
  private var demande = false
  private var avant: CGFloat?

  init(_ messager: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "8tickets/ecran", binaryMessenger: messager)
      .setMethodCallHandler { [weak self] appel, rend in
        guard let self, appel.method == "pleinFeu", let oui = appel.arguments as? Bool else {
          return rend(FlutterMethodNotImplemented)
        }
        self.demande = oui
        oui ? self.monter() : self.rendre()
        rend(true)
      }
    let n = NotificationCenter.default
    n.addObserver(
      self, selector: #selector(rendre), name: UIApplication.willResignActiveNotification,
      object: nil)
    n.addObserver(
      self, selector: #selector(monter), name: UIApplication.didBecomeActiveNotification,
      object: nil)
  }

  @objc private func monter() {
    guard demande, avant == nil else { return }
    avant = UIScreen.main.brightness
    UIScreen.main.brightness = 1
    UIApplication.shared.isIdleTimerDisabled = true
  }

  @objc private func rendre() {
    guard let a = avant else { return }
    UIScreen.main.brightness = a
    UIApplication.shared.isIdleTimerDisabled = false
    avant = nil
  }
}
