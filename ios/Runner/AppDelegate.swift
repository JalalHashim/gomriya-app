import Flutter
import UIKit
import Vision
import MapKit
import GoogleMaps

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Google Maps key: replace placeholder with the real iOS key.
    let googleMapsKey = "REPLACE_WITH_GOOGLE_MAPS_API_KEY"
    if !googleMapsKey.hasPrefix("REPLACE_") {
      GMSServices.provideAPIKey(googleMapsKey)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Apple Vision OCR for Bankak notices (Arabic + English). Native and
    // safe; ML Kit crashed in sideloaded iOS builds.
    if let mapRegistrar = engineBridge.pluginRegistry.registrar(forPlugin: "GomriyaAppleMap") {
      mapRegistrar.register(
        GomriyaAppleMapFactory(messenger: mapRegistrar.messenger()),
        withId: "gomriya/apple_map")
    }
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


// Native Apple MapKit platform view: real Apple map with cities/streets,
// blue current-location dot, drag + pinch zoom. Reports centre coordinate.
class GomriyaAppleMapFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger
  init(messenger: FlutterBinaryMessenger) { self.messenger = messenger }
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    return FlutterStandardMessageCodec.sharedInstance()
  }
  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64,
              arguments args: Any?) -> FlutterPlatformView {
    return GomriyaAppleMapView(frame: frame, viewId: viewId,
                              args: args, messenger: messenger)
  }
}

class GomriyaAppleMapView: NSObject, FlutterPlatformView, MKMapViewDelegate {
  private let mapView: MKMapView
  private let channel: FlutterMethodChannel

  init(frame: CGRect, viewId: Int64, args: Any?,
       messenger: FlutterBinaryMessenger) {
    mapView = MKMapView(frame: frame)
    channel = FlutterMethodChannel(
      name: "gomriya/apple_map_\(viewId)", binaryMessenger: messenger)
    super.init()
    mapView.delegate = self
    mapView.mapType = .standard
    mapView.showsUserLocation = true
    mapView.showsCompass = true
    mapView.isZoomEnabled = true
    mapView.isScrollEnabled = true
    mapView.isRotateEnabled = false
    mapView.isPitchEnabled = false
    if #available(iOS 13.0, *) {
      mapView.pointOfInterestFilter = .includingAll
    }
    let dict = args as? [String: Any] ?? [:]
    let lat = (dict["lat"] as? NSNumber)?.doubleValue ?? 15.6445
    let lng = (dict["lng"] as? NSNumber)?.doubleValue ?? 32.4777
    let span = (dict["spanMeters"] as? NSNumber)?.doubleValue ?? 1200
    setRegion(lat: lat, lng: lng, spanMeters: span, animated: false)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { result(nil); return }
      let a = call.arguments as? [String: Any] ?? [:]
      switch call.method {
      case "move":
        let la = (a["lat"] as? NSNumber)?.doubleValue ?? self.mapView.centerCoordinate.latitude
        let ln = (a["lng"] as? NSNumber)?.doubleValue ?? self.mapView.centerCoordinate.longitude
        let sp = (a["spanMeters"] as? NSNumber)?.doubleValue ?? 600
        self.setRegion(lat: la, lng: ln, spanMeters: sp, animated: true)
        result(nil)
      case "zoomBy":
        let factor = (a["factor"] as? NSNumber)?.doubleValue ?? 1
        var region = self.mapView.region
        region.span.latitudeDelta = min(max(region.span.latitudeDelta * factor, 0.0008), 60)
        region.span.longitudeDelta = min(max(region.span.longitudeDelta * factor, 0.0008), 60)
        self.mapView.setRegion(region, animated: true)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func setRegion(lat: Double, lng: Double, spanMeters: Double,
                         animated: Bool) {
    let region = MKCoordinateRegion(
      center: CLLocationCoordinate2D(latitude: lat, longitude: lng),
      latitudinalMeters: spanMeters, longitudinalMeters: spanMeters)
    mapView.setRegion(region, animated: animated)
  }

  func view() -> UIView { return mapView }

  func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
    let c = mapView.centerCoordinate
    channel.invokeMethod("centerChanged",
                         arguments: ["lat": c.latitude, "lng": c.longitude])
  }
}
