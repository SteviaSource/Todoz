import Flutter
import UIKit
import UserNotifications

class SceneDelegate: FlutterSceneDelegate, UNUserNotificationCenterDelegate, UIDocumentPickerDelegate {

  // Result channel to push picker outcome back to Dart
  private var resultChannel: FlutterMethodChannel?
  
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    
    // Set up notification delegate for foreground display and tap handling.
    UNUserNotificationCenter.current().delegate = self
  }
  
  // Present the directory picker
  func presentDirectoryPicker() {
    guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
          let window = windowScene.windows.first,
          let controller = window.rootViewController else { return }
    
    // Set up result channel with the Flutter binary messenger
    if let flutterController = controller as? FlutterViewController {
      resultChannel = FlutterMethodChannel(name: "listodo/vault_result", binaryMessenger: flutterController.binaryMessenger)
    }
    
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
    picker.delegate = self
    picker.allowsMultipleSelection = false
    picker.modalPresentationStyle = .fullScreen
    controller.present(picker, animated: true)
  }
  
  // Handle picked directory
  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let url = urls.first else {
        controller.dismiss(animated: true)
        resultChannel?.invokeMethod("openVaultResult", arguments: ["uri": nil])
        return
    }
    
    // Start accessing to create bookmark
    if url.startAccessingSecurityScopedResource() {
        defer { url.stopAccessingSecurityScopedResource() }
        
        // Create bookmark for persistent access
        if let bookmark = try? url.bookmarkData(includingResourceValuesForKeys: nil, relativeTo: nil) {
            let bookmarkBase64 = bookmark.base64EncodedString()
            // Use a custom scheme to identify iOS bookmarks
            let uri = "ios-vault://\(bookmarkBase64)"
            resultChannel?.invokeMethod("openVaultResult", arguments: ["uri": uri])
        } else {
            resultChannel?.invokeMethod("openVaultResult", arguments: ["uri": nil])
        }
    } else {
        resultChannel?.invokeMethod("openVaultResult", arguments: ["uri": nil])
    }
    
    controller.dismiss(animated: true)
  }
  
  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    resultChannel?.invokeMethod("openVaultResult", arguments: ["uri": nil])
    controller.dismiss(animated: true)
  }
  
  // Show notifications even when the app is in the foreground.
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .sound, .badge])
  }
  
  // Handle notification taps while the app is running.
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    completionHandler()
  }
}
