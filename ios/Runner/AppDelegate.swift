import CryptoKit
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
    if let r = registrar(forPlugin: "Cle") { Cle.brancher(r.messenger()) }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

/// Luminosité au maximum et écran allumé tant qu'un billet est montré.
/// La luminosité vaut pour tout le téléphone : on la rend dès que l'app n'est plus devant.
private class Ecran {
  private var demande = false
  private var avant: CGFloat?

  private var protege = false
  private let canal: FlutterMethodChannel

  init(_ messager: FlutterBinaryMessenger) {
    canal = FlutterMethodChannel(name: "8tickets/ecran", binaryMessenger: messager)
    canal.setMethodCallHandler { [weak self] appel, rend in
      guard let self, let oui = appel.arguments as? Bool else {
        return rend(FlutterMethodNotImplemented)
      }
      switch appel.method {
      case "pleinFeu":
        self.demande = oui
        oui ? self.monter() : self.rendre()
        rend(true)
      case "proteger":
        // Apple ne laisse pas interdire les captures : on sait seulement si l'écran est filmé.
        self.protege = oui
        rend(oui && UIScreen.main.isCaptured)
      case "reglages":
        var page = UIApplication.openSettingsURLString
        if #available(iOS 16.0, *) { page = UIApplication.openNotificationSettingsURLString }
        guard let u = URL(string: page) else { return rend(false) }
        UIApplication.shared.open(u) { rend($0) }
      default:
        rend(FlutterMethodNotImplemented)
      }
    }
    let n = NotificationCenter.default
    n.addObserver(
      self, selector: #selector(rendre), name: UIApplication.willResignActiveNotification,
      object: nil)
    n.addObserver(
      self, selector: #selector(monter), name: UIApplication.didBecomeActiveNotification,
      object: nil)
    n.addObserver(
      self, selector: #selector(capture), name: UIScreen.capturedDidChangeNotification,
      object: nil)
  }

  @objc private func capture() {
    if protege { canal.invokeMethod("filme", arguments: UIScreen.main.isCaptured) }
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

/// La clé de ce téléphone. Elle naît dans la puce sécurisée et n'en sort jamais : ce que
/// l'on range est illisible ailleurs, même remis par une sauvegarde sur un autre iPhone.
private enum Cle {
  private static let nom = "cle-billets"
  #if targetEnvironment(simulator)
    // Le simulateur n'a pas de puce.
    private typealias Prive = P256.Signing.PrivateKey
    private static func lire(_ d: Data) throws -> Prive { try Prive(rawRepresentation: d) }
    private static func rangee(_ c: Prive) -> Data { c.rawRepresentation }
  #else
    private typealias Prive = SecureEnclave.P256.Signing.PrivateKey
    private static func lire(_ d: Data) throws -> Prive { try Prive(dataRepresentation: d) }
    private static func rangee(_ c: Prive) -> Data { c.dataRepresentation }
  #endif
  private static var gardee: Prive?

  private static func cle() throws -> Prive {
    if let c = gardee { return c }
    let garde = UserDefaults.standard
    if let d = garde.data(forKey: nom) {
      do {
        let c = try lire(d)
        gardee = c
        return c
      } catch {
        // Téléphone verrouillé : la clé est bonne, il faut seulement attendre.
        if !UIApplication.shared.isProtectedDataAvailable { throw error }
      }
    }
    let c = try Prive()
    garde.set(rangee(c), forKey: nom)
    gardee = c
    return c
  }

  static func brancher(_ messager: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "8tickets/cle", binaryMessenger: messager)
      .setMethodCallHandler { appel, rend in
        do {
          switch appel.method {
          case "publique":
            rend(
              try cle().publicKey.x963Representation.base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: ""))
          case "signer":
            guard let m = appel.arguments as? String else { return rend(nil) }
            let s = try cle().signature(for: Data(m.utf8))
            rend(FlutterStandardTypedData(bytes: s.rawRepresentation))
          default:
            rend(FlutterMethodNotImplemented)
          }
        } catch {
          rend(FlutterError(code: "cle", message: error.localizedDescription, details: nil))
        }
      }
  }
}
