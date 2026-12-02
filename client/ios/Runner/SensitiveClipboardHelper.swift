import Foundation
import UIKit

final class SensitiveClipboardHelper {
  func copySensitive(text: String, ttlSeconds: Int) {
    let ttl = TimeInterval(max(1, ttlSeconds))
    let options: [UIPasteboard.OptionsKey: Any] = [
      .localOnly: true,
      .expirationDate: Date().addingTimeInterval(ttl),
    ]
    UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: text]], options: options)
  }

  func clearClipboard() {
    UIPasteboard.general.items = []
  }
}
