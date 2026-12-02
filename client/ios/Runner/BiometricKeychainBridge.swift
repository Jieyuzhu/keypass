import Foundation
import LocalAuthentication
import Security

final class BiometricKeychainBridge {
  private let service = "com.vaultpass.vault_pass.biometrics"
  private let account = "vault_key_v1"

  func isBiometricAvailable() -> Bool {
    let ctx = LAContext()
    var error: NSError?
    return ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
  }

  func clearBiometricKey() {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
    ]
    SecItemDelete(query as CFDictionary)
  }

  func storeVaultKeyWithBiometrics(vaultKeyB64: String) throws -> (wrappedKey: String, nonce: String) {
    clearBiometricKey()
    guard let keyData = Data(base64Encoded: vaultKeyB64) else {
      throw NSError(domain: "BiometricKeychainBridge", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid vaultKey"])
    }

    var error: Unmanaged<CFError>?
    guard let accessControl = SecAccessControlCreateWithFlags(
      kCFAllocatorDefault,
      kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
      .biometryCurrentSet,
      &error
    ) else {
      throw error?.takeRetainedValue() ?? NSError(domain: "BiometricKeychainBridge", code: -2)
    }

    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
      kSecAttrAccessControl as String: accessControl,
      kSecValueData as String: keyData,
    ]

    let status = SecItemAdd(query as CFDictionary, nil)
    guard status == errSecSuccess else {
      throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
    }

    // Keychain protects the secret directly under Secure Enclave / biometryCurrentSet policy.
    return (wrappedKey: "keychain-protected", nonce: "ios-biometry-v1")
  }

  func unlockVaultKeyWithBiometrics() throws -> String {
    let ctx = LAContext()
    ctx.localizedReason = "验证面容或触控 ID 以解锁密码库"
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
      kSecReturnData as String: true,
      kSecUseAuthenticationContext as String: ctx,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]

    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    guard status == errSecSuccess, let data = item as? Data else {
      if status == errSecItemNotFound {
        throw NSError(domain: "BiometricKeychainBridge", code: Int(status), userInfo: [NSLocalizedDescriptionKey: "KEY_INVALIDATED"])
      }
      throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
    }
    return data.base64EncodedString()
  }
}
