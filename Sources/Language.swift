import Foundation

// Keep Chinese as the default. The setting affects the app's labels, not a user's library.
enum Language {
  static let key = "zheye.englishUI"
  static var english: Bool { UserDefaults.standard.bool(forKey: key) }
}

func tr(_ chinese: String, _ english: String) -> String {
  Language.english ? english : chinese
}
