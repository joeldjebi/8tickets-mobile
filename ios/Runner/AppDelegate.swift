import CryptoKit
import Flutter
import LocalAuthentication
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var ecran: Ecran?
  private var liens: Liens?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Montre les rappels et reçoit le toucher.
    UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate
    GeneratedPluginRegistrant.register(with: self)
    if let r = registrar(forPlugin: "Ecran") { ecran = Ecran(r.messenger()) }
    if let r = registrar(forPlugin: "Liens") { liens = Liens(r.messenger()) }
    if let r = registrar(forPlugin: "Cle") { Cle.brancher(r.messenger()) }
    if let r = registrar(forPlugin: "Verrou") { Verrou.brancher(r.messenger()) }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// Une page d'événement du site a été touchée : elle s'ouvre ici.
  override func application(
    _ application: UIApplication, continue userActivity: NSUserActivity,
    restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void
  ) -> Bool {
    if userActivity.activityType == NSUserActivityTypeBrowsingWeb,
      let u = userActivity.webpageURL, u.path.hasPrefix("/evenement/")
    {
      liens?.arrive(u.absoluteString)
      return true
    }
    return super.application(
      application, continue: userActivity, restorationHandler: restorationHandler)
  }
}

/// Partage du téléphone, et liens du site qui ouvrent l'app.
private class Liens {
  private let canal: FlutterMethodChannel
  private var pret = false
  private var attente: String?

  init(_ messager: FlutterBinaryMessenger) {
    canal = FlutterMethodChannel(name: "8tickets/liens", binaryMessenger: messager)
    canal.setMethodCallHandler { [weak self] appel, rend in
      guard let self else { return rend(FlutterMethodNotImplemented) }
      switch appel.method {
      case "depart":
        // L'app écoute maintenant : on lui donne le lien qui l'a ouverte, une seule fois.
        self.pret = true
        rend(self.attente)
        self.attente = nil
      case "partager":
        let mots = (appel.arguments as? [String: Any])?["texte"] as? String ?? ""
        rend(self.partager(mots))
      case "version":
        rend(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String)
      default:
        rend(FlutterMethodNotImplemented)
      }
    }
  }

  func arrive(_ adresse: String) {
    if pret { canal.invokeMethod("lien", arguments: adresse) } else { attente = adresse }
  }

  private func partager(_ mots: String) -> Bool {
    let fenetre = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }.first { $0.isKeyWindow }
    guard var page = fenetre?.rootViewController else { return false }
    while let dessus = page.presentedViewController { page = dessus }
    let panneau = UIActivityViewController(activityItems: [mots], applicationActivities: nil)
    // Sur iPad, le panneau doit savoir d'où il part.
    panneau.popoverPresentationController?.sourceView = page.view
    panneau.popoverPresentationController?.sourceRect = CGRect(
      x: page.view.bounds.midX, y: page.view.bounds.maxY - 80, width: 1, height: 1)
    page.present(panneau, animated: true)
    return true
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

/// Visage, empreinte ou code du téléphone. L'iPhone fait la vérification : l'app n'en
/// reçoit que la réponse. « sans » : plus de code sur le téléphone, personne ne reste bloqué.
private enum Verrou {
  static func brancher(_ messager: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "8tickets/verrou", binaryMessenger: messager)
      .setMethodCallHandler { appel, rend in
        let porte = LAContext()
        var erreur: NSError?
        let possible = porte.canEvaluatePolicy(.deviceOwnerAuthentication, error: &erreur)
        switch appel.method {
        case "possible":
          rend(possible)
        case "demander":
          if !possible {
            return rend(erreur?.code == LAError.passcodeNotSet.rawValue ? "sans" : "non")
          }
          porte.evaluatePolicy(
            .deviceOwnerAuthentication, localizedReason: appel.arguments as? String ?? "8Tickets"
          ) { oui, _ in
            DispatchQueue.main.async { rend(oui ? "ok" : "non") }
          }
        default:
          rend(FlutterMethodNotImplemented)
        }
      }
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

  /// Le trousseau garde la clé même si l'app est supprimée puis réinstallée : les billets
  /// restent sur ce téléphone. Elle n'est ni sauvegardée ni recopiée sur un autre iPhone.
  private static let place: [CFString: Any] = [
    kSecClass: kSecClassGenericPassword,
    kSecAttrService: "8tickets",
    kSecAttrAccount: nom,
  ]

  /// Rien si le trousseau n'a pas de clé. Une erreur s'il ne peut pas répondre (téléphone
  /// verrouillé) : il ne faut alors surtout pas en créer une autre.
  private static func duTrousseau() throws -> Data? {
    var demande = place
    demande[kSecReturnData] = true
    var trouve: CFTypeRef?
    switch SecItemCopyMatching(demande as CFDictionary, &trouve) {
    case errSecSuccess: return trouve as? Data
    case errSecItemNotFound, errSecMissingEntitlement: return nil
    case let e: throw NSError(domain: NSOSStatusErrorDomain, code: Int(e))
    }
  }

  /// Au trousseau ; s'il refuse, dans les réglages de l'app, comme avant.
  private static func ranger(_ c: Prive) {
    SecItemDelete(place as CFDictionary)
    var objet = place
    objet[kSecValueData] = rangee(c)
    objet[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    if SecItemAdd(objet as CFDictionary, nil) == errSecSuccess {
      UserDefaults.standard.removeObject(forKey: nom)
    } else {
      UserDefaults.standard.set(rangee(c), forKey: nom)
    }
  }

  private static func cle() throws -> Prive {
    if let c = gardee { return c }
    let auTrousseau = try duTrousseau()
    // Les versions d'avant la rangeaient dans les réglages : la même clé passe au trousseau.
    if let d = auTrousseau ?? UserDefaults.standard.data(forKey: nom) {
      do {
        let c = try lire(d)
        if auTrousseau == nil { ranger(c) }
        gardee = c
        return c
      } catch {
        // Téléphone verrouillé : la clé est bonne, il faut seulement attendre.
        if !UIApplication.shared.isProtectedDataAvailable { throw error }
      }
    }
    let c = try Prive()
    ranger(c)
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
