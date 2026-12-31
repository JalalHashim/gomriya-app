import Flutter
import UIKit
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Apple Vision OCR for Bankak notices (Arabic + English). Native and
    // safe; ML Kit crashed in sideloaded iOS builds.
    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "GomriyaVisionOcr")
    let channel = FlutterMethodChannel(
      name: "gomriya/vision_ocr", binaryMessenger: registrar!.messenger())
    channel.setMethodCallHandler { call, result in
      guard call.method == "recognize",
            let args = call.arguments as? [String: Any],
            let path = args["path"] as? String,
            let image = UIImage(contentsOfFile: path),
            let cgImage = image.cgImage else {
        result("")
        return
      }
      let request = VNRecognizeTextRequest { req, _ in
        let lines = (req.results as? [VNRecognizedTextObservation] ?? [])
          .compactMap { $0.topCandidates(1).first?.string }
        DispatchQueue.main.async { result(lines.joined(separator: "\n")) }
      }
      request.recognitionLevel = .accurate
      request.recognitionLanguages = ["ar-SA", "en-US"]
      request.usesLanguageCorrection = false
      DispatchQueue.global(qos: .userInitiated).async {
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do { try handler.perform([request]) }
        catch { DispatchQueue.main.async { result("") } }
      }
    }
  }
}
