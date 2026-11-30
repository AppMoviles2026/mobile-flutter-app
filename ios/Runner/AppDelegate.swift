import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let fileExporter = PrivateFileExporter()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "CollabProPrivateFiles") {
      let channel = FlutterMethodChannel(name: "collabpro/private_files", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { [weak self] call, result in
        guard call.method == "save" else { result(FlutterMethodNotImplemented); return }
        self?.fileExporter.save(call.arguments, result: result)
      }
      let sharing = FlutterMethodChannel(name: "collabpro/sharing", binaryMessenger: registrar.messenger())
      sharing.setMethodCallHandler { [weak self] call, result in
        guard call.method == "share" else { result(FlutterMethodNotImplemented); return }
        self?.shareText(call.arguments, result: result)
      }

    }
  }
  private func shareText(_ arguments: Any?, result: @escaping FlutterResult) {
    guard let args = arguments as? [String: Any], let text = args["text"] as? String,
          !text.isEmpty, text.count <= 2048 else {
      result(FlutterError(code: "INVALID_TEXT", message: "El enlace o código no es válido.", details: nil)); return
    }
    let root = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }.first { $0.isKeyWindow }?.rootViewController
    guard var presenter = root else {
      result(FlutterError(code: "SHARE_UNAVAILABLE", message: "No se pudo abrir el menú para compartir.", details: nil)); return
    }
    while let next = presenter.presentedViewController { presenter = next }
    let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
    if let popover = sheet.popoverPresentationController {
      popover.sourceView = presenter.view
      popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
    }
    presenter.present(sheet, animated: true)
    result(nil)
  }

}

private final class PrivateFileExporter: NSObject, UIDocumentPickerDelegate {
  private var completion: FlutterResult?
  private var temporaryDirectory: URL?

  func save(_ arguments: Any?, result: @escaping FlutterResult) {
    guard completion == nil else {
      result(FlutterError(code: "SAVE_IN_PROGRESS", message: "Ya hay un guardado en curso.", details: nil)); return
    }
    guard let args = arguments as? [String: Any], let bytes = args["bytes"] as? FlutterStandardTypedData,
          let name = args["name"] as? String, !name.isEmpty, !bytes.data.isEmpty,
          bytes.data.count <= 10 * 1024 * 1024 else {
      result(FlutterError(code: "INVALID_FILE", message: "El archivo no es válido.", details: nil)); return
    }
    let root = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }.first { $0.isKeyWindow }?.rootViewController
    guard var presenter = root else {
      result(FlutterError(code: "SAVE_UNAVAILABLE", message: "No se pudo abrir el selector de destino.", details: nil)); return
    }
    while let next = presenter.presentedViewController { presenter = next }
    do {
      let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      temporaryDirectory = directory
      let url = directory.appendingPathComponent((name as NSString).lastPathComponent)
      try bytes.data.write(to: url)
      completion = result
      let picker: UIDocumentPickerViewController
      if #available(iOS 14.0, *) {
        picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
      } else {
        picker = UIDocumentPickerViewController(url: url, in: .exportToService)
      }
      picker.delegate = self
      presenter.present(picker, animated: true)
    } catch {
      cleanup()
      result(FlutterError(code: "SAVE_FAILED", message: "No se pudo preparar el archivo.", details: nil))
    }
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let result = completion
    cleanup()
    result?(!urls.isEmpty)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    let result = completion
    cleanup()
    result?(false)
  }

  private func cleanup() {
    if let directory = temporaryDirectory { try? FileManager.default.removeItem(at: directory) }
    temporaryDirectory = nil
    completion = nil
  }
}
