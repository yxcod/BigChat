import Network
import QuickLook
import CoreGraphics
import Flutter
import AVFoundation
import MapKit
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, UIDocumentPickerDelegate {
  private var vaultChannel: FlutterMethodChannel?
  private var privacyScreens = [UIView]()
  private var vaultActive = false
  @objc private func protectVaultPreview() {
    guard vaultActive && privacyScreens.isEmpty else { return }
    for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
      for window in scene.windows where window.isKeyWindow {
        let shield = UIView(frame: window.bounds)
        shield.backgroundColor = .systemBackground
        shield.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(shield)
        privacyScreens.append(shield)
      }
    }
  }
  @objc private func updateVaultPreview() {
    if vaultActive && (UIScreen.main.isCaptured || UIApplication.shared.applicationState != .active) {
      protectVaultPreview()
    } else {
      privacyScreens.forEach { $0.removeFromSuperview() }
      privacyScreens.removeAll()
    }
  }
  private var nearbyPlacesChannel: FlutterMethodChannel?
  private var baiduSetupChannel: FlutterMethodChannel?
  private var fileExportChannel: FlutterMethodChannel?
  private var videoCoverChannel: FlutterMethodChannel?
  private var nearbyPlacesSearch: MKLocalSearch?
  private var pendingFileExportResult: FlutterResult?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    engineBridge.applicationRegistrar.register(DocumentFactory(), withId: "com.yxcod.bigchat/document")
    vaultChannel = FlutterMethodChannel(name: "drive/privacy", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    vaultChannel?.setMethodCallHandler { [weak self] call, result in
      self?.vaultActive = call.method == "protect"
      self?.updateVaultPreview()
      result(nil)
    }
    NotificationCenter.default.addObserver(self, selector: #selector(protectVaultPreview), name: UIApplication.willResignActiveNotification, object: nil)
    for name in [UIApplication.didBecomeActiveNotification, UIScreen.capturedDidChangeNotification] {
      NotificationCenter.default.addObserver(self, selector: #selector(updateVaultPreview), name: name, object: nil)
    }
    let network = FlutterMethodChannel(name: "com.yxcod.bigchat/network",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    network.setMethodCallHandler { call, result in
      guard call.method == "wifi" else { result(FlutterMethodNotImplemented); return }
      let monitor = NWPathMonitor()
      var replied = false
      monitor.pathUpdateHandler = { path in
        guard !replied else { return }
        replied = true
        monitor.cancel()
        monitor.pathUpdateHandler = nil
        let connected = path.status == .satisfied && path.usesInterfaceType(.wifi)
        DispatchQueue.main.async { result(connected) }
      }
      monitor.start(queue: DispatchQueue(label: "quanxin.network"))
    }
    let preview = FlutterMethodChannel(name: "com.yxcod.bigchat/preview",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    preview.setMethodCallHandler { call, result in
      guard let path = call.arguments as? String else { result(false); return }
      let url = URL(fileURLWithPath: path)
      result(QLPreviewController.canPreview(url as NSURL))
    }
    let pdfReader = FlutterMethodChannel(name: "com.yxcod.bigchat/pdf",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    pdfReader.setMethodCallHandler { call, result in
      guard let args = call.arguments as? [String: Any], let path = args["path"] as? String
      else { result(nil); return }
      DispatchQueue.global(qos: .userInitiated).async {
        let output = DocumentSurface.pdfPage(path, args["index"] as? Int)
        DispatchQueue.main.async { result(output) }
      }
    }
    let channel = FlutterMethodChannel(
      name: "com.yxcod.bigchat/nearby_places",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "nearbyPlaces" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.loadNearbyPlaces(call: call, result: result)
    }
    nearbyPlacesChannel = channel

    let setupChannel = FlutterMethodChannel(
      name: "com.yxcod.bigchat/baidu_lbs_setup",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    setupChannel.setMethodCallHandler { call, result in
      guard call.method == "getApiKey" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let apiKey = Bundle.main.object(forInfoDictionaryKey: "BaiduMapAK") as? String ?? ""
      result(apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    baiduSetupChannel = setupChannel

    let exportChannel = FlutterMethodChannel(
      name: "com.yxcod.bigchat/file_export",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    exportChannel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "saveFile" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.presentFileExporter(call: call, result: result)
    }
    fileExportChannel = exportChannel

    let coverChannel = FlutterMethodChannel(
      name: "com.yxcod.bigchat/video_cover",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    coverChannel.setMethodCallHandler { call, result in
      guard call.method == "generate" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard
        let arguments = call.arguments as? [String: Any],
        let sourcePath = arguments["sourcePath"] as? String,
        let outputPath = arguments["outputPath"] as? String
      else {
        result(FlutterError(code: "invalid_arguments", message: "视频封面参数无效", details: nil))
        return
      }

      // Reply before decoding. On physical iOS devices the binary messenger
      // may wait for this callback before Dart can begin observing outputPath.
      // The generator therefore writes asynchronously while Dart treats the
      // non-empty file at the agreed path as the completion signal.
      result(outputPath)
      let headers = arguments["headers"] as? [String: String]
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let sourceURL: URL
          if sourcePath.hasPrefix("http://") || sourcePath.hasPrefix("https://"),
             let remoteURL = URL(string: sourcePath) {
            sourceURL = remoteURL
          } else {
            sourceURL = URL(fileURLWithPath: sourcePath)
          }
          let asset: AVURLAsset
          if let headers = headers, !headers.isEmpty {
            asset = AVURLAsset(
              url: sourceURL,
              options: ["AVURLAssetHTTPHeaderFieldsKey": headers]
            )
          } else {
            asset = AVURLAsset(url: sourceURL)
          }
          let generator = AVAssetImageGenerator(asset: asset)
          generator.appliesPreferredTrackTransform = true
          generator.maximumSize = CGSize(width: 720, height: 720)
          generator.requestedTimeToleranceBefore = .positiveInfinity
          generator.requestedTimeToleranceAfter = .positiveInfinity
          let image = try generator.copyCGImage(at: .zero, actualTime: nil)
          guard let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.82) else {
            throw NSError(domain: "BigChatVideoCover", code: 2)
          }
          let outputURL = URL(fileURLWithPath: outputPath)
          try FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
          )
          try jpeg.write(to: outputURL, options: .atomic)
        } catch {
          // Dart falls back to the cross-platform generator when the agreed
          // output file does not become available within its bounded wait.
        }
      }
    }
    videoCoverChannel = coverChannel
  }

  private func presentFileExporter(call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard pendingFileExportResult == nil else {
      result(FlutterError(code: "export_in_progress", message: "另一个文件正在保存", details: nil))
      return
    }
    guard
      let arguments = call.arguments as? [String: Any],
      let sourcePath = arguments["sourcePath"] as? String,
      FileManager.default.fileExists(atPath: sourcePath)
    else {
      result(FlutterError(code: "invalid_source", message: "待保存文件不存在", details: nil))
      return
    }

    let sourceURL = URL(fileURLWithPath: sourcePath)
    let picker: UIDocumentPickerViewController
    if #available(iOS 14.0, *) {
      picker = UIDocumentPickerViewController(forExporting: [sourceURL], asCopy: true)
    } else {
      picker = UIDocumentPickerViewController(url: sourceURL, in: .exportToService)
    }
    picker.delegate = self
    picker.modalPresentationStyle = .formSheet
    guard let presenter = topViewController() else {
      result(FlutterError(code: "picker_unavailable", message: "无法打开系统文件选择器", details: nil))
      return
    }
    pendingFileExportResult = result
    presenter.present(picker, animated: true)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let callback = pendingFileExportResult
    pendingFileExportResult = nil
    callback?(true)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    let callback = pendingFileExportResult
    pendingFileExportResult = nil
    callback?(false)
  }

  private func topViewController() -> UIViewController? {
    let sceneRoot = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
      .first(where: \.isKeyWindow)?
      .rootViewController
    let root = window?.rootViewController ?? sceneRoot
    var current = root
    while let presented = current?.presentedViewController {
      current = presented
    }
    return current
  }

  private func loadNearbyPlaces(call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard #available(iOS 14.0, *) else {
      result([])
      return
    }
    guard
      let arguments = call.arguments as? [String: Any],
      let latitude = arguments["latitude"] as? Double,
      let longitude = arguments["longitude"] as? Double
    else {
      result(FlutterError(code: "invalid_coordinates", message: "Invalid coordinates", details: nil))
      return
    }
    let requestedRadius = arguments["radiusMeters"] as? Double ?? 3000
    let radius = min(max(requestedRadius, 100), MKLocalPointsOfInterestRequest.maxRadius)
    let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    let request = MKLocalPointsOfInterestRequest(center: coordinate, radius: radius)
    let search = MKLocalSearch(request: request)
    nearbyPlacesSearch?.cancel()
    nearbyPlacesSearch = search
    let origin = CLLocation(latitude: latitude, longitude: longitude)

    search.start { [weak self] response, error in
      guard self?.nearbyPlacesSearch === search else { return }
      self?.nearbyPlacesSearch = nil
      if let error {
        result(FlutterError(code: "nearby_search_failed", message: error.localizedDescription, details: nil))
        return
      }
      var seen = Set<String>()
      let places: [[String: Any]] = (response?.mapItems ?? []).compactMap { item in
        let rawName = item.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let name = self?.compactPlaceName(rawName, placemark: item.placemark) ?? rawName
        guard !name.isEmpty, seen.insert(name).inserted else { return nil }
        let location = item.placemark.location
        let distance = location.map { Int(origin.distance(from: $0).rounded()) } ?? 0
        return [
          "name": name,
          "address": self?.formattedAddress(item.placemark) ?? "",
          "distanceMeters": distance,
        ]
      }
      .sorted {
        ($0["distanceMeters"] as? Int ?? 0) < ($1["distanceMeters"] as? Int ?? 0)
      }
      result(Array(places.prefix(30)))
    }
  }

  private func compactPlaceName(_ rawName: String, placemark: MKPlacemark) -> String {
    var value = rawName
    for prefix in [
      placemark.country,
      placemark.administrativeArea,
      placemark.locality,
      placemark.subLocality,
    ].compactMap({ $0?.trimmingCharacters(in: .whitespacesAndNewlines) }) where !prefix.isEmpty {
      if value.hasPrefix(prefix) {
        value = String(value.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
      }
    }
    return value.trimmingCharacters(in: CharacterSet(charactersIn: " ·,，"))
  }

  private func formattedAddress(_ placemark: MKPlacemark) -> String {
    var parts: [String] = []
    for value in [
      placemark.administrativeArea,
      placemark.locality,
      placemark.subLocality,
      placemark.thoroughfare,
      placemark.subThoroughfare,
    ].compactMap({ $0?.trimmingCharacters(in: .whitespacesAndNewlines) }) where !value.isEmpty {
      if parts.last != value { parts.append(value) }
    }
    return parts.joined()
  }
}

private final class DocumentFactory: NSObject, FlutterPlatformViewFactory {
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64,
              arguments args: Any?) -> FlutterPlatformView {
    DocumentSurface(frame: frame, path: args as? String ?? "")
  }
}

// Embed the reader under Flutter's privacy gate, without a presentation or edit toolbar.
private final class DocumentSurface: NSObject, FlutterPlatformView, QLPreviewControllerDataSource {
  private let url: NSURL
  private let reader = QLPreviewController()
  private let surface = ReaderContainer()

  init(frame: CGRect, path: String) {
    url = URL(fileURLWithPath: path) as NSURL
    super.init()
    reader.dataSource = self
    surface.frame = frame
    surface.controller = reader
  }

  func view() -> UIView { surface }
  func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
  func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { url }

  static func pdfPage(_ path: String, _ index: Int?) -> Any? {
    guard let pdf = CGPDFDocument(URL(fileURLWithPath: path) as CFURL),
          pdf.isUnlocked else { return nil }
    guard let index = index else { return pdf.numberOfPages }
    guard let page = pdf.page(at: index + 1) else { return nil }
    var size = page.getBoxRect(.cropBox).size
    if page.rotationAngle % 180 != 0 { size = CGSize(width: size.height, height: size.width) }
    guard size.width > 0, size.height > 0 else { return nil }
    let scale = min(1600 / size.width, 2300 / size.height)
    let bounds = CGRect(x: 0, y: 0, width: max(1, size.width * scale), height: max(1, size.height * scale))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let data = UIGraphicsImageRenderer(bounds: bounds, format: format).pngData { renderer in
      let ctx = renderer.cgContext
      ctx.setFillColor(UIColor.white.cgColor)
      ctx.fill(bounds)
      ctx.translateBy(x: 0, y: bounds.height)
      ctx.scaleBy(x: 1, y: -1)
      ctx.concatenate(page.getDrawingTransform(.cropBox, rect: bounds, rotate: 0, preserveAspectRatio: true))
      ctx.drawPDFPage(page)
    }
    return FlutterStandardTypedData(bytes: data)
  }
}

private final class ReaderContainer: UIView {
  weak var controller: UIViewController?
  override func didMoveToWindow() {
    super.didMoveToWindow()
    guard let child = controller else { return }
    if window == nil {
      child.willMove(toParent: nil)
      child.view.removeFromSuperview()
      child.removeFromParent()
    } else if child.parent == nil, let parent = window?.rootViewController {
      parent.addChild(child)
      child.view.frame = bounds
      child.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      addSubview(child.view)
      child.didMove(toParent: parent)
    }
  }
}
