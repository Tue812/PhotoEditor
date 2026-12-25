import CryptoKit
import onnxruntime_objc
import Flutter
import UIKit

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
    let channel = FlutterMethodChannel(
      name: "lumie/inpainting",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    let model = InpaintingModel()
    channel.setMethodCallHandler { call, result in
      guard call.method == "predict" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let args = call.arguments as? [String: Any],
        let tensor = args["input"] as? FlutterStandardTypedData,
        tensor.data.count == 4 * 512 * 512 * MemoryLayout<Float>.size,
        let address = args["url"] as? String,
        let url = URL(string: address), url.scheme == "https", url.host == "huggingface.co",
        let digest = args["sha256"] as? String, digest.count == 64,
        digest.allSatisfy({ $0.isHexDigit })
      else {
        result(FlutterError(code: "invalid_input", message: "Invalid model request", details: nil))
        return
      }
      Task { @MainActor in
        do {
          let output = try await model.predict(tensor.data, url: url, digest: digest)
          result(FlutterStandardTypedData(float32: output))
        } catch {
          result(FlutterError(code: "inpainting", message: error.localizedDescription, details: nil))
        }
      }
    }
  }
}

// Keep inference off the UI thread and reuse the session across edits.
private actor InpaintingModel {
  private var environment: ORTEnv?
  private var session: ORTSession?
  private var loadedDigest: String?

  func predict(_ input: Data, url: URL, digest: String) async throws -> Data {
    if session == nil || loadedDigest != digest {
      let file = try await modelFile(url, digest: digest)
      let env = try ORTEnv(loggingLevel: .warning)
      let options = try ORTSessionOptions()
      try options.setIntraOpNumThreads(2)
      session = try ORTSession(env: env, modelPath: file.path, sessionOptions: options)
      environment = env
      loadedDigest = digest
    }
    guard let session = session else { throw CocoaError(.fileReadUnknown) }
    let tensor = try ORTValue(
      tensorData: NSMutableData(data: input), elementType: .float, shape: [1, 4, 512, 512])
    let outputs = try session.run(
      withInputs: ["input": tensor], outputNames: ["output"], runOptions: nil)
    guard let output = outputs["output"] else { throw CocoaError(.fileReadCorruptFile) }
    let bytes = try output.tensorData()
    guard bytes.length == 3 * 512 * 512 * MemoryLayout<Float>.size else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return Data(bytes: bytes.bytes, count: bytes.length)
  }

  private func modelFile(_ url: URL, digest: String) async throws -> URL {
    let files = FileManager.default
    let cache = try files.url(for: .cachesDirectory, in: .userDomainMask,
                              appropriateFor: nil, create: true)
    let destination = cache.appendingPathComponent("lama-\(digest).onnx")
    func verified(_ file: URL) -> Bool {
      guard let data = try? Data(contentsOf: file, options: .mappedIfSafe),
        data.count == 62_074_990 else { return false }
      return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == digest
    }
    if verified(destination) { return destination }
    let (temporary, response) = try await URLSession.shared.download(from: url)
    defer { try? files.removeItem(at: temporary) }
    guard (response as? HTTPURLResponse)?.statusCode == 200, verified(temporary) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    if files.fileExists(atPath: destination.path) {
      _ = try files.replaceItemAt(destination, withItemAt: temporary)
    } else {
      try files.moveItem(at: temporary, to: destination)
    }
    return destination
  }
}
