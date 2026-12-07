import UIKit
import Flutter
import AVFoundation
import AVKit
import PhotosUI
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    // Kilo: trim and compress clips of sets (lib/features/clips).
    if let registrar = self.registrar(forPlugin: "KiloClips") {
      KiloClips.register(messenger: registrar.messenger())
    }
    // Exclude the documents folder from iCloud backup.
    try! setExcludeFromiCloudBackup(isExcluded: true)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

private func setExcludeFromiCloudBackup(isExcluded: Bool) throws {
    var fileOrDirectoryURL = try! FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = isExcluded
    try fileOrDirectoryURL.setResourceValues(values)
}

/// Kilo: on-device trim, compression and motion analysis of set clips.
/// Channel `kilo/clips`: `export` and `analyze`. No audio is kept.
enum KiloClips {
  private static let queue = DispatchQueue(label: "kilo.clips", qos: .userInitiated)

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "kilo/clips", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any] ?? [:]
      switch call.method {
      case "export": export(args, result)
      case "analyze": analyze(args, result)
      case "thumbnail": thumbnail(args, result)
      case "play": play(args, result)
      case "pickVideo": KiloVideoPicker.present(result)
      case "record": KiloCamera.present(result)
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func fail(_ result: @escaping FlutterResult, _ code: String, _ msg: String) {
    DispatchQueue.main.async { result(FlutterError(code: code, message: msg, details: nil)) }
  }

  private static func export(_ a: [String: Any], _ result: @escaping FlutterResult) {
    guard let input = a["input"] as? String, let output = a["output"] as? String,
          let startMs = (a["startMs"] as? NSNumber)?.intValue,
          let endMs = (a["endMs"] as? NSNumber)?.intValue
    else { return fail(result, "bad_args", "input, output, startMs and endMs are required") }
    let height = (a["height"] as? NSNumber)?.intValue ?? 480
    // Passthrough copies the kept range without re-encoding (near instant);
    // the compressing pass then runs on that small file.
    let passthrough = (a["passthrough"] as? Bool) ?? false
    let deleteInput = (a["deleteInput"] as? Bool) ?? true
    let asset = AVURLAsset(url: URL(fileURLWithPath: input))
    guard let track = asset.tracks(withMediaType: .video).first else {
      return fail(result, "no_video", "The file has no video track")
    }
    let total = CMTimeGetSeconds(asset.duration)
    let start = max(0, Double(startMs) / 1000)
    let end = min(total, Double(endMs) / 1000)
    guard end > start else { return fail(result, "bad_range", "Empty trim range") }
    let range = CMTimeRange(
      start: CMTime(seconds: start, preferredTimescale: 600),
      end: CMTime(seconds: end, preferredTimescale: 600))

    // Video track only (drops audio), keeping the orientation.
    let comp = AVMutableComposition()
    guard let ctrack = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
    else { return fail(result, "composition", "Could not create the composition") }
    do { try ctrack.insertTimeRange(range, of: track, at: .zero) }
    catch { return fail(result, "composition", error.localizedDescription) }
    ctrack.preferredTransform = track.preferredTransform

    let preset = passthrough
      ? AVAssetExportPresetPassthrough
      : (height >= 720 ? AVAssetExportPreset1280x720 : AVAssetExportPreset640x480)
    guard let session = AVAssetExportSession(asset: comp, presetName: preset) else {
      return fail(result, "export", "Could not start the export")
    }
    let outUrl = URL(fileURLWithPath: output)
    try? FileManager.default.createDirectory(
      at: outUrl.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? FileManager.default.removeItem(at: outUrl)
    session.outputURL = outUrl
    session.outputFileType = output.lowercased().hasSuffix(".mov") ? .mov : .mp4
    session.shouldOptimizeForNetworkUse = !passthrough
    // Keep exporting for a while if he leaves the app.
    var bg = UIBackgroundTaskIdentifier.invalid
    bg = UIApplication.shared.beginBackgroundTask(withName: "kilo.clip") {
      UIApplication.shared.endBackgroundTask(bg)
    }
    session.exportAsynchronously {
      DispatchQueue.main.async { UIApplication.shared.endBackgroundTask(bg) }
      switch session.status {
      case .completed:
        let bytes = (try? FileManager.default.attributesOfItem(atPath: output)[.size] as? NSNumber)?.intValue ?? 0
        if deleteInput { try? FileManager.default.removeItem(atPath: input) }
        let out: [String: Any] = ["durationMs": Int((end - start) * 1000), "bytes": bytes]
        DispatchQueue.main.async { result(out) }
      default:
        fail(result, "export", session.error?.localizedDescription ?? "Export failed")
      }
    }
  }

  /// Plays a clip in the standard iOS player (scrubbing, skip, share) with
  /// Done and a trash button. Returns "closed", or "deleted" once the
  /// trash button was confirmed.
  private static func play(_ a: [String: Any], _ result: @escaping FlutterResult) {
    guard let path = a["path"] as? String, FileManager.default.fileExists(atPath: path) else {
      return fail(result, "no_file", "The clip file is missing")
    }
    let title = a["title"] as? String
    DispatchQueue.main.async {
      var top = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
        .first { $0.isKeyWindow }?.rootViewController
      while let next = top?.presentedViewController { top = next }
      guard let host = top else { return fail(result, "no_view", "Nothing to present from") }
      // Clips are silent: never stop his music.
      try? AVAudioSession.sharedInstance().setCategory(.ambient)
      let player = AVPlayer(url: URL(fileURLWithPath: path))
      player.isMuted = true
      let pvc = AVPlayerViewController()
      pvc.player = player
      pvc.title = title
      let nav = KiloClipPlayerNav(rootViewController: pvc)
      nav.player = player
      nav.done = result
      nav.overrideUserInterfaceStyle = .dark
      nav.modalPresentationStyle = .fullScreen
      pvc.navigationItem.leftBarButtonItem = UIBarButtonItem(
        barButtonSystemItem: .done, target: nav, action: #selector(KiloClipPlayerNav.close))
      let trash = UIBarButtonItem(
        barButtonSystemItem: .trash, target: nav, action: #selector(KiloClipPlayerNav.confirmDelete))
      trash.tintColor = .systemRed
      nav.trashItem = trash
      pvc.navigationItem.rightBarButtonItem = trash
      host.present(nav, animated: true) { player.play() }
    }
  }

  /// One frame of the input at atMs as a small JPEG at the output path.
  private static func thumbnail(_ a: [String: Any], _ result: @escaping FlutterResult) {
    guard let input = a["input"] as? String, let output = a["output"] as? String else {
      return fail(result, "bad_args", "input and output are required")
    }
    let atMs = (a["atMs"] as? NSNumber)?.intValue ?? 0
    queue.async {
      let asset = AVURLAsset(url: URL(fileURLWithPath: input))
      let gen = AVAssetImageGenerator(asset: asset)
      gen.appliesPreferredTrackTransform = true
      gen.maximumSize = CGSize(width: 320, height: 320)
      gen.requestedTimeToleranceBefore = .positiveInfinity
      gen.requestedTimeToleranceAfter = .positiveInfinity
      do {
        let img = try gen.copyCGImage(at: CMTime(value: Int64(max(0, atMs)), timescale: 1000), actualTime: nil)
        guard let data = UIImage(cgImage: img).jpegData(compressionQuality: 0.7) else {
          return fail(result, "thumbnail", "Could not encode the frame")
        }
        let url = URL(fileURLWithPath: output)
        try? FileManager.default.createDirectory(
          at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        DispatchQueue.main.async { result(true) }
      } catch {
        fail(result, "thumbnail", error.localizedDescription)
      }
    }
  }

  /// Frame differences at about 4 fps; keeps the window with motion plus 0.5 s.
  private static func analyze(_ a: [String: Any], _ result: @escaping FlutterResult) {
    guard let input = a["input"] as? String else {
      return fail(result, "bad_args", "input is required")
    }
    queue.async {
      let asset = AVURLAsset(url: URL(fileURLWithPath: input))
      let totalMs = Int(CMTimeGetSeconds(asset.duration) * 1000)
      let whole: [String: Any] = ["startMs": 0, "endMs": totalMs]
      guard totalMs > 2000 else { return DispatchQueue.main.async { result(whole) } }
      // About 4 fps for short clips; at most about 150 frames however long
      // the video is, decoded on several cores at once.
      let step = min(600, max(250, totalMs / 150))
      let tol = Double(step) * 0.45 / 1000
      var slots: [Int] = []
      var t = 0
      while t <= totalMs { slots.append(t); t += step }
      var pixels = [[UInt8]?](repeating: nil, count: slots.count)
      let lock = NSLock()
      let workers = max(1, min(6, ProcessInfo.processInfo.activeProcessorCount))
      let per = (slots.count + workers - 1) / workers
      DispatchQueue.concurrentPerform(iterations: workers) { w in
        let lo = w * per
        let hi = min(slots.count, lo + per)
        if lo >= hi { return }
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: input)))
        g.appliesPreferredTrackTransform = true
        g.maximumSize = CGSize(width: 64, height: 64)
        g.requestedTimeToleranceBefore = CMTime(seconds: tol, preferredTimescale: 600)
        g.requestedTimeToleranceAfter = CMTime(seconds: tol, preferredTimescale: 600)
        for i in lo..<hi {
          if let img = try? g.copyCGImage(at: CMTime(value: Int64(slots[i]), timescale: 1000), actualTime: nil),
             let px = gray(img) {
            lock.lock()
            pixels[i] = px
            lock.unlock()
          }
        }
      }
      var frames: [[UInt8]] = []
      var times: [Int] = []
      for i in 0..<slots.count {
        if let px = pixels[i] {
          frames.append(px)
          times.append(slots[i])
        }
      }
      guard frames.count > 4 else { return DispatchQueue.main.async { result(whole) } }
      var diffs: [Double] = []
      for i in 1..<frames.count {
        var sum = 0
        let n = min(frames[i].count, frames[i - 1].count)
        for j in 0..<n { sum += abs(Int(frames[i][j]) - Int(frames[i - 1][j])) }
        diffs.append(Double(sum) / Double(max(n, 1)))
      }
      // Relative to the clip's own quiet level (camera noise, shake), so a
      // small lifter far from the phone still counts as motion.
      let sorted = diffs.sorted()
      let quiet = sorted[sorted.count / 5]
      let peak = sorted.last ?? 0
      guard peak - quiet > 0.1 else { return DispatchQueue.main.async { result(whole) } }
      let threshold = quiet + (peak - quiet) * 0.3
      let active = diffs.enumerated().filter { $0.element >= threshold }.map { $0.offset }
      guard let first = active.first, let last = active.last else {
        return DispatchQueue.main.async { result(whole) }
      }
      let startMs = max(0, times[first] - 500)
      let endMs = min(totalMs, times[last + 1] + 500)
      let out: [String: Any] = endMs - startMs < 1000 ? whole : ["startMs": startMs, "endMs": endMs]
      DispatchQueue.main.async { result(out) }
    }
  }

  private static func gray(_ img: CGImage) -> [UInt8]? {
    let w = 32, h = 32
    var px = [UInt8](repeating: 0, count: w * h)
    // The context must draw while the buffer pointer is valid: `&px` passed
    // to the initialiser is only valid for that call.
    let ok = px.withUnsafeMutableBytes { buf -> Bool in
      guard let ctx = CGContext(
        data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
      else { return false }
      ctx.interpolationQuality = .low
      ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
      return true
    }
    return ok ? px : nil
  }
}

/// The clip player's frame: a navigation bar with Done and Delete around
/// the system player.
final class KiloClipPlayerNav: UINavigationController {
  var player: AVPlayer?
  var done: FlutterResult?
  var trashItem: UIBarButtonItem?

  private func finish(_ value: String) {
    player?.pause()
    let d = done
    done = nil
    dismiss(animated: true) { d?(value) }
  }

  @objc func close() { finish("closed") }

  /// The system player has its own close button; any dismissal still has to
  /// answer the waiting Dart call.
  override func viewDidDisappear(_ animated: Bool) {
    super.viewDidDisappear(animated)
    guard presentedViewController == nil, isBeingDismissed || presentingViewController == nil else { return }
    player?.pause()
    let d = done
    done = nil
    d?("closed")
  }

  @objc func confirmDelete() {
    let sheet = UIAlertController(
      title: "Delete clip?",
      message: "The video is removed from this iPhone. The set stays.",
      preferredStyle: .actionSheet)
    sheet.addAction(UIAlertAction(title: "Delete clip", style: .destructive) { _ in self.finish("deleted") })
    sheet.addAction(UIAlertAction(title: "Keep clip", style: .cancel))
    sheet.popoverPresentationController?.barButtonItem = trashItem
    present(sheet, animated: true)
  }
}

/// Library video picker that hands over the original file: no transcoding
/// (the system picker's "compatible" mode re-encodes a 4K HEVC video for a
/// long while) and the copy is a clone on the same volume.
final class KiloVideoPicker: NSObject, PHPickerViewControllerDelegate {
  private static var current: KiloVideoPicker?
  private let result: FlutterResult
  private var overlay: UIView?

  private init(_ r: @escaping FlutterResult) { result = r }

  static func present(_ result: @escaping FlutterResult) {
    DispatchQueue.main.async {
      guard let host = KiloCamera.topController() else {
        return result(FlutterError(code: "no_view", message: "Nothing to present from", details: nil))
      }
      var config = PHPickerConfiguration(photoLibrary: PHPhotoLibrary.shared())
      config.filter = .videos
      config.selectionLimit = 1
      config.preferredAssetRepresentationMode = .current
      let picker = PHPickerViewController(configuration: config)
      let me = KiloVideoPicker(result)
      current = me
      picker.delegate = me
      host.present(picker, animated: true)
    }
  }

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    let host = picker.presentingViewController
    picker.dismiss(animated: true)
    guard let provider = results.first?.itemProvider else { return finish(nil, nil) }
    showBusy(on: host)
    provider.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { url, error in
      guard let url = url else {
        return self.finish(nil, error?.localizedDescription ?? "Could not read the video")
      }
      let ext = url.pathExtension.isEmpty ? "mov" : url.pathExtension
      let dest = FileManager.default.temporaryDirectory
        .appendingPathComponent("kilo-" + UUID().uuidString + "." + ext)
      do {
        try FileManager.default.copyItem(at: url, to: dest)
        self.finish(dest.path, nil)
      } catch {
        self.finish(nil, error.localizedDescription)
      }
    }
  }

  /// A dimmed "Preparing video" spinner over the screen while the file is
  /// handed over (a long video takes a moment).
  private func showBusy(on host: UIViewController?) {
    guard let view = host?.view else { return }
    let shade = UIView(frame: view.bounds)
    shade.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    shade.backgroundColor = UIColor.black.withAlphaComponent(0.4)
    let spinner = UIActivityIndicatorView(style: .large)
    spinner.color = .white
    spinner.translatesAutoresizingMaskIntoConstraints = false
    spinner.startAnimating()
    let label = UILabel()
    label.text = "Preparing video"
    label.textColor = .white
    label.font = .preferredFont(forTextStyle: .subheadline)
    label.translatesAutoresizingMaskIntoConstraints = false
    shade.addSubview(spinner)
    shade.addSubview(label)
    NSLayoutConstraint.activate([
      spinner.centerXAnchor.constraint(equalTo: shade.centerXAnchor),
      spinner.centerYAnchor.constraint(equalTo: shade.centerYAnchor, constant: -12),
      label.centerXAnchor.constraint(equalTo: shade.centerXAnchor),
      label.topAnchor.constraint(equalTo: spinner.bottomAnchor, constant: 12),
    ])
    view.addSubview(shade)
    overlay = shade
  }

  private func finish(_ path: String?, _ error: String?) {
    DispatchQueue.main.async {
      self.overlay?.removeFromSuperview()
      self.overlay = nil
      KiloVideoPicker.current = nil
      if let e = error {
        self.result(FlutterError(code: "pick", message: e, details: nil))
      } else {
        self.result(path)
      }
    }
  }
}

/// Opens the clip camera. Video only: the session has no microphone input,
/// so the audio session is never touched and his music keeps playing (the
/// system picker's camera always takes the audio session and pauses it).
/// Clips are silent anyway.
enum KiloCamera {
  static func topController() -> UIViewController? {
    var top = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }?.rootViewController
    while let next = top?.presentedViewController { top = next }
    return top
  }

  static func present(_ result: @escaping FlutterResult) {
    DispatchQueue.main.async {
      guard AVCaptureDevice.default(for: .video) != nil else {
        return result(FlutterError(code: "no_camera", message: "This device has no camera", details: nil))
      }
      func go() {
        guard let host = topController() else {
          return result(FlutterError(code: "no_view", message: "Nothing to present from", details: nil))
        }
        let vc = KiloCameraViewController(result: result)
        vc.modalPresentationStyle = .fullScreen
        host.present(vc, animated: true)
      }
      switch AVCaptureDevice.authorizationStatus(for: .video) {
      case .authorized:
        go()
      case .notDetermined:
        AVCaptureDevice.requestAccess(for: .video) { ok in
          DispatchQueue.main.async {
            if ok { go() } else {
              result(FlutterError(code: "denied", message: "Camera access is off", details: nil))
            }
          }
        }
      default:
        result(FlutterError(code: "denied", message: "Camera access is off", details: nil))
      }
    }
  }
}

final class KiloCameraViewController: UIViewController, AVCaptureFileOutputRecordingDelegate {
  private let session = AVCaptureSession()
  private let output = AVCaptureMovieFileOutput()
  private var input: AVCaptureDeviceInput?
  private var preview: AVCaptureVideoPreviewLayer?
  private var done: FlutterResult?
  private let ring = UIView()
  private let dot = UIView()
  private let timeLabel = UILabel()
  private var timer: Timer?
  private var startedAt = Date()
  private var cancelled = false
  private var finished = false

  init(result: @escaping FlutterResult) {
    done = result
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var prefersStatusBarHidden: Bool { true }
  override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .black
    // No audio input is added, so never let the session configure audio.
    session.automaticallyConfiguresApplicationAudioSession = false
    if session.canSetSessionPreset(.hd1920x1080) { session.sessionPreset = .hd1920x1080 }
    guard configure(position: .back) else { return finish(nil, "The camera could not start") }
    let layer = AVCaptureVideoPreviewLayer(session: session)
    layer.videoGravity = .resizeAspectFill
    layer.frame = view.bounds
    view.layer.addSublayer(layer)
    preview = layer
    buildControls()
    view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(focusTap(_:))))
    UIDevice.current.beginGeneratingDeviceOrientationNotifications()
    DispatchQueue.global(qos: .userInitiated).async { self.session.startRunning() }
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    preview?.frame = view.bounds
  }

  private func configure(position: AVCaptureDevice.Position) -> Bool {
    guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
          let next = try? AVCaptureDeviceInput(device: device)
    else { return false }
    session.beginConfiguration()
    if let old = input { session.removeInput(old) }
    if session.canAddInput(next) { session.addInput(next); input = next }
    if !session.outputs.contains(output), session.canAddOutput(output) { session.addOutput(output) }
    session.commitConfiguration()
    return input != nil
  }

  private func buildControls() {
    let close = UIButton(type: .system)
    close.setImage(UIImage(systemName: "xmark"), for: .normal)
    close.tintColor = .white
    close.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
    close.accessibilityLabel = "Close camera"
    let flip = UIButton(type: .system)
    flip.setImage(UIImage(systemName: "arrow.triangle.2.circlepath.camera"), for: .normal)
    flip.tintColor = .white
    flip.addTarget(self, action: #selector(flipTapped), for: .touchUpInside)
    flip.accessibilityLabel = "Switch camera"

    timeLabel.font = .monospacedDigitSystemFont(ofSize: 17, weight: .semibold)
    timeLabel.textColor = .white
    timeLabel.text = "0:00"
    timeLabel.isHidden = true

    let outer = UIButton(type: .custom)
    outer.layer.cornerRadius = 38
    outer.layer.borderWidth = 4
    outer.layer.borderColor = UIColor.white.cgColor
    outer.addTarget(self, action: #selector(toggleRecording), for: .touchUpInside)
    outer.accessibilityLabel = "Record"
    ring.backgroundColor = .systemRed
    ring.layer.cornerRadius = 30
    ring.isUserInteractionEnabled = false
    outer.addSubview(ring)
    dot.isHidden = true

    for v in [close, flip, timeLabel, outer] as [UIView] {
      v.translatesAutoresizingMaskIntoConstraints = false
      view.addSubview(v)
    }
    ring.translatesAutoresizingMaskIntoConstraints = false
    let g = view.safeAreaLayoutGuide
    NSLayoutConstraint.activate([
      close.topAnchor.constraint(equalTo: g.topAnchor, constant: 12),
      close.leadingAnchor.constraint(equalTo: g.leadingAnchor, constant: 16),
      close.widthAnchor.constraint(equalToConstant: 44),
      close.heightAnchor.constraint(equalToConstant: 44),
      flip.topAnchor.constraint(equalTo: g.topAnchor, constant: 12),
      flip.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -16),
      flip.widthAnchor.constraint(equalToConstant: 44),
      flip.heightAnchor.constraint(equalToConstant: 44),
      timeLabel.centerXAnchor.constraint(equalTo: g.centerXAnchor),
      timeLabel.centerYAnchor.constraint(equalTo: close.centerYAnchor),
      outer.centerXAnchor.constraint(equalTo: g.centerXAnchor),
      outer.bottomAnchor.constraint(equalTo: g.bottomAnchor, constant: -24),
      outer.widthAnchor.constraint(equalToConstant: 76),
      outer.heightAnchor.constraint(equalToConstant: 76),
      ring.centerXAnchor.constraint(equalTo: outer.centerXAnchor),
      ring.centerYAnchor.constraint(equalTo: outer.centerYAnchor),
      ring.widthAnchor.constraint(equalToConstant: 60),
      ring.heightAnchor.constraint(equalToConstant: 60),
    ])
  }

  private static func orientation() -> AVCaptureVideoOrientation {
    switch UIDevice.current.orientation {
    case .landscapeLeft: return .landscapeRight
    case .landscapeRight: return .landscapeLeft
    case .portraitUpsideDown: return .portraitUpsideDown
    default: return .portrait
    }
  }

  @objc private func toggleRecording() {
    if output.isRecording {
      output.stopRecording()
      return
    }
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("kilo-" + UUID().uuidString + ".mov")
    output.connection(with: .video)?.videoOrientation = KiloCameraViewController.orientation()
    output.maxRecordedDuration = CMTime(seconds: 300, preferredTimescale: 1)
    output.startRecording(to: url, recordingDelegate: self)
    startedAt = Date()
    timeLabel.isHidden = false
    UIView.animate(withDuration: 0.2) {
      self.ring.layer.cornerRadius = 8
      self.ring.transform = CGAffineTransform(scaleX: 0.55, y: 0.55)
    }
    timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
      let s = Int(Date().timeIntervalSince(self.startedAt))
      self.timeLabel.text = String(format: "%d:%02d", s / 60, s % 60)
    }
  }

  @objc private func closeTapped() {
    if output.isRecording {
      cancelled = true
      output.stopRecording()
    } else {
      finish(nil, nil)
    }
  }

  @objc private func flipTapped() {
    guard !output.isRecording else { return }
    let wasBack = input?.device.position != .front
    _ = configure(position: wasBack ? .front : .back)
  }

  @objc private func focusTap(_ g: UITapGestureRecognizer) {
    guard let layer = preview, let device = input?.device else { return }
    let p = layer.captureDevicePointConverted(fromLayerPoint: g.location(in: view))
    guard (try? device.lockForConfiguration()) != nil else { return }
    if device.isFocusPointOfInterestSupported {
      device.focusPointOfInterest = p
      device.focusMode = .autoFocus
    }
    if device.isExposurePointOfInterestSupported {
      device.exposurePointOfInterest = p
      device.exposureMode = .autoExpose
    }
    device.unlockForConfiguration()
  }

  func fileOutput(
    _ output: AVCaptureFileOutput, didFinishRecordingTo url: URL,
    from connections: [AVCaptureConnection], error: Error?
  ) {
    // Reaching the 5 minute limit reports an error but the file is good.
    let fine = error == nil
      || ((error! as NSError).userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool) == true
    if cancelled || !fine {
      try? FileManager.default.removeItem(at: url)
      finish(nil, cancelled ? nil : error?.localizedDescription)
    } else {
      finish(url.path, nil)
    }
  }

  private func finish(_ path: String?, _ error: String?) {
    guard !finished else { return }
    finished = true
    timer?.invalidate()
    UIDevice.current.endGeneratingDeviceOrientationNotifications()
    let s = session
    DispatchQueue.global(qos: .userInitiated).async { s.stopRunning() }
    let d = done
    done = nil
    let report: () -> Void = {
      if let e = error {
        d?(FlutterError(code: "camera", message: e, details: nil))
      } else {
        d?(path)
      }
    }
    if presentingViewController != nil {
      dismiss(animated: true, completion: report)
    } else {
      report()
    }
  }
}
