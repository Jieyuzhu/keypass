import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let biometricBridge = BiometricKeychainBridge()
  private let clipboardHelper = SensitiveClipboardHelper()
  private var privacyBlurView: UIVisualEffectView?
  private var screenProtectionEnabled = true

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()
    let channel = FlutterMethodChannel(name: "com.vaultpass/security", binaryMessenger: messenger)

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return }
      switch call.method {
      case "isBiometricAvailable":
        result(self.biometricBridge.isBiometricAvailable())
      case "wrapVaultKey":
        guard let args = call.arguments as? [String: Any],
              let vaultKey = args["vaultKey"] as? String else {
          result(FlutterError(code: "INVALID_ARGS", message: "vaultKey required", details: nil))
          return
        }
        DispatchQueue.global(qos: .userInitiated).async {
          do {
            let wrapped = try self.biometricBridge.storeVaultKeyWithBiometrics(vaultKeyB64: vaultKey)
            DispatchQueue.main.async {
              result(["wrappedKey": wrapped.wrappedKey, "nonce": wrapped.nonce])
            }
          } catch {
            DispatchQueue.main.async {
              result(FlutterError(code: "WRAP_FAILED", message: error.localizedDescription, details: nil))
            }
          }
        }
      case "unlockVaultKey":
        DispatchQueue.global(qos: .userInitiated).async {
          do {
            let vaultKey = try self.biometricBridge.unlockVaultKeyWithBiometrics()
            DispatchQueue.main.async {
              result(vaultKey)
            }
          } catch {
            DispatchQueue.main.async {
              let code = error.localizedDescription.contains("KEY_INVALIDATED") ? "KEY_INVALIDATED" : "UNLOCK_FAILED"
              result(FlutterError(code: code, message: error.localizedDescription, details: nil))
            }
          }
        }
      case "clearBiometricKey":
        self.biometricBridge.clearBiometricKey()
        result(nil)
      case "copySensitive":
        let args = call.arguments as? [String: Any]
        let text = args?["text"] as? String ?? ""
        let ttl = args?["ttlSeconds"] as? Int ?? 30
        self.clipboardHelper.copySensitive(text: text, ttlSeconds: ttl)
        result(nil)
      case "clearClipboard":
        self.clipboardHelper.clearClipboard()
        result(nil)
      case "setScreenProtection":
        let args = call.arguments as? [String: Any]
        self.screenProtectionEnabled = (args?["enabled"] as? Bool) ?? true
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  override func applicationWillResignActive(_ application: UIApplication) {
    super.applicationWillResignActive(application)
    guard screenProtectionEnabled else { return }
    guard let keyWindow = UIApplication.shared.connectedScenes
      .compactMap({ $0 as? UIWindowScene })
      .flatMap({ $0.windows })
      .first(where: { $0.isKeyWindow }) else { return }

    if privacyBlurView == nil {
      let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
      blur.frame = keyWindow.bounds
      blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      keyWindow.addSubview(blur)
      privacyBlurView = blur
    }
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
    super.applicationDidBecomeActive(application)
    privacyBlurView?.removeFromSuperview()
    privacyBlurView = nil
  }
}
