import SwiftUI
import UIKit
import AVFoundation
import Vision
import Speech
import AudioToolbox

@main
struct LinkedInScannerApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

// MARK: - QR Code Scanner (existing)

struct QRCodeScannerView: UIViewControllerRepresentable {
    enum ScanError: LocalizedError {
        case cameraUnavailable
        case permissionDenied
        case failedToRead

        var errorDescription: String? {
            switch self {
            case .cameraUnavailable: return "Camera is unavailable on this device."
            case .permissionDenied: return "Camera permission denied. Enable it in Settings."
            case .failedToRead: return "Could not read a QR code. Try again."
            }
        }
    }

    typealias Completion = (Result<String, Error>) -> Void
    let completion: Completion

    func makeUIViewController(context: Context) -> ScannerViewController {
        let vc = ScannerViewController()
        vc.completion = completion
        return vc
    }

    func updateUIViewController(_ uiViewController: ScannerViewController, context: Context) {}
}

final class ScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var completion: ((Result<String, Error>) -> Void)?

    private let session = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var overlayView: UIView?
    private var scanLineView: UIView?
    private var scanTimeoutTimer: Timer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        checkPermissionsAndSetup()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    private func checkPermissionsAndSetup() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            setupCamera()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    granted ? self.setupCamera() : self.finish(.failure(QRCodeScannerView.ScanError.permissionDenied))
                }
            }
        default:
            finish(.failure(QRCodeScannerView.ScanError.permissionDenied))
        }
    }

    private func setupCamera() {
        guard let device = AVCaptureDevice.default(for: .video) else {
            finish(.failure(QRCodeScannerView.ScanError.cameraUnavailable))
            return
        }

        do {
            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) { session.addInput(input) }

            let output = AVCaptureMetadataOutput()
            if session.canAddOutput(output) { session.addOutput(output) }

            output.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
            output.metadataObjectTypes = [.qr]

            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.videoGravity = .resizeAspectFill
            view.layer.addSublayer(layer)
            previewLayer = layer

            // Add a grey, blurred-style square overlay to guide where to hold the QR code.
            addRectOverlay()

            // Restrict QR detection to the central square area that matches the overlay
            if let previewLayer = previewLayer {
                let rect = centralScanRect(in: previewLayer.bounds)
                let metadataRect = previewLayer.metadataOutputRectConverted(fromLayerRect: rect)
                output.rectOfInterest = metadataRect
            }

            session.startRunning()

            // If no QR is detected within a reasonable time, fail with "not able to read" error
            scanTimeoutTimer?.invalidate()
            scanTimeoutTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: false) { [weak self] _ in
                guard let self = self else { return }
                if self.session.isRunning {
                    self.session.stopRunning()
                    self.finish(.failure(QRCodeScannerView.ScanError.failedToRead))
                }
            }
        } catch {
            finish(.failure(error))
        }
    }

    private func addRectOverlay() {
        // Remove existing overlay if any
        overlayView?.removeFromSuperview()
        scanLineView?.removeFromSuperview()

        let overlay = UIView(frame: view.bounds)
        overlay.backgroundColor = UIColor.systemGray.withAlphaComponent(0.6)

        // Create a rectangular "hole" in the middle using a mask
        let maskLayer = CAShapeLayer()
        let path = UIBezierPath(rect: overlay.bounds)

        let rect = centralScanRect(in: overlay.bounds)
        let rectPath = UIBezierPath(roundedRect: rect, cornerRadius: 12)

        path.append(rectPath)
        maskLayer.path = path.cgPath
        maskLayer.fillRule = .evenOdd
        overlay.layer.mask = maskLayer

        // Optional: subtle border around the rectangle
        let borderLayer = CAShapeLayer()
        borderLayer.path = rectPath.cgPath
        borderLayer.strokeColor = UIColor.white.withAlphaComponent(0.8).cgColor
        borderLayer.lineWidth = 2
        borderLayer.fillColor = UIColor.clear.cgColor
        overlay.layer.addSublayer(borderLayer)

        // Optional: helper label
        let label = UILabel()
        label.text = "Align the LinkedIn QR inside the circle"
        label.textColor = .white
        label.font = .preferredFont(forTextStyle: .headline)
        label.textAlignment = .center
        label.numberOfLines = 2
        label.translatesAutoresizingMaskIntoConstraints = false
        overlay.addSubview(label)

        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            label.bottomAnchor.constraint(equalTo: overlay.bottomAnchor, constant: -80)
        ])

        overlay.isUserInteractionEnabled = false
        view.addSubview(overlay)
        overlayView = overlay

        // Add a subtle scanning line animation across the QR window
        addScanLine(in: rect)
    }

    private func addScanLine(in rect: CGRect) {
        // Create a thin line that moves up and down inside the scanning rect
        let lineHeight: CGFloat = 2
        let lineFrame = CGRect(x: rect.minX,
                               y: rect.minY,
                               width: rect.width,
                               height: lineHeight)

        let lineView = UIView(frame: lineFrame)
        lineView.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.9)
        lineView.layer.cornerRadius = lineHeight / 2
        lineView.layer.masksToBounds = true

        view.addSubview(lineView)
        scanLineView = lineView

        let animationDistance = rect.height - lineHeight

        UIView.animate(withDuration: 1.5,
                       delay: 0,
                       options: [.repeat, .autoreverse, .curveEaseInOut]) {
            lineView.frame.origin.y = rect.minY + animationDistance
        }
    }

    /// Returns a central square area used for both the overlay hole and QR rectOfInterest
    private func centralScanRect(in bounds: CGRect) -> CGRect {
        let side = min(bounds.width, bounds.height) * 0.6
        let originX = (bounds.width - side) / 2
        let originY = (bounds.height - side) / 2
        return CGRect(x: originX, y: originY, width: side, height: side)
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              obj.type == .qr,
              let value = obj.stringValue,
              !value.isEmpty else { return }

        // Extra safety: ensure the detected QR's visual bounds are fully inside our square overlay.
        if let previewLayer = previewLayer,
           let transformed = previewLayer.transformedMetadataObject(for: obj) as? AVMetadataMachineReadableCodeObject {
            let scanRect = centralScanRect(in: previewLayer.bounds)
            if !scanRect.contains(transformed.bounds) {
                // Ignore codes that are outside (or mostly outside) the visual square
                return
            }
        }

        // Haptic + sound feedback on successful scan
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        AudioServicesPlaySystemSound(SystemSoundID(1108)) // simple "scan" style beep

        scanTimeoutTimer?.invalidate()
        session.stopRunning()
        finish(.success(value))
    }

    private func finish(_ result: Result<String, Error>) {
        scanTimeoutTimer?.invalidate()
        completion?(result)
        completion = nil
        scanLineView?.removeFromSuperview()
        scanLineView = nil
        dismiss(animated: true)
    }
}

// MARK: - Badge Scanner (text on name badges)

struct BadgeScannerView: UIViewControllerRepresentable {
    enum BadgeError: LocalizedError {
        case cameraUnavailable
        case permissionDenied
        case captureFailed
        case textNotFound

        var errorDescription: String? {
            switch self {
            case .cameraUnavailable: return "Camera is unavailable on this device."
            case .permissionDenied: return "Camera permission denied. Enable it in Settings."
            case .captureFailed: return "Could not capture a photo. Try again."
            case .textNotFound: return "Could not read a name from the badge. Try taking a clearer picture."
            }
        }
    }

    typealias Completion = (Result<String, Error>) -> Void
    let completion: Completion

    func makeUIViewController(context: Context) -> BadgeScannerViewController {
        let vc = BadgeScannerViewController()
        vc.completion = completion
        return vc
    }

    func updateUIViewController(_ uiViewController: BadgeScannerViewController, context: Context) {}
}

final class BadgeScannerViewController: UIViewController, AVCapturePhotoCaptureDelegate {
    var completion: ((Result<String, Error>) -> Void)?

    private let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var overlayView: UIView?
    private var hasCaptured = false
    private var captureButton: UIButton?
    private var previewOverlayView: UIView?
    private var previewImageView: UIImageView?
    private var capturedImageForPreview: UIImage?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        checkPermissionsAndSetup()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
        overlayView?.frame = view.bounds
    }

    private func checkPermissionsAndSetup() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            setupCamera()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    granted ? self.setupCamera() : self.finish(.failure(BadgeScannerView.BadgeError.permissionDenied))
                }
            }
        default:
            finish(.failure(BadgeScannerView.BadgeError.permissionDenied))
        }
    }

    private func setupCamera() {
        guard let device = AVCaptureDevice.default(for: .video) else {
            finish(.failure(BadgeScannerView.BadgeError.cameraUnavailable))
            return
        }

        session.beginConfiguration()
        session.sessionPreset = .photo

        do {
            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) { session.addInput(input) }

            if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }

            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.videoGravity = .resizeAspectFill
            view.layer.addSublayer(layer)
            previewLayer = layer

            addRectOverlayForBadge()

            // Circular capture button below the rectangle
            addCaptureButton()

            session.commitConfiguration()
            session.startRunning()
        } catch {
            session.commitConfiguration()
            finish(.failure(error))
        }
    }

    private func addRectOverlayForBadge() {
        overlayView?.removeFromSuperview()

        let overlay = UIView(frame: view.bounds)
        overlay.backgroundColor = UIColor.systemGray.withAlphaComponent(0.6)

        let maskLayer = CAShapeLayer()
        let path = UIBezierPath(rect: overlay.bounds)

        let rect = centralTextRect(in: overlay.bounds)
        let rectPath = UIBezierPath(roundedRect: rect, cornerRadius: 8)

        path.append(rectPath)
        maskLayer.path = path.cgPath
        maskLayer.fillRule = .evenOdd
        overlay.layer.mask = maskLayer

        let borderLayer = CAShapeLayer()
        borderLayer.path = rectPath.cgPath
        borderLayer.strokeColor = UIColor.white.withAlphaComponent(0.8).cgColor
        borderLayer.lineWidth = 2
        borderLayer.fillColor = UIColor.clear.cgColor
        overlay.layer.addSublayer(borderLayer)

        let label = UILabel()
        label.text = "Align the name badge text inside the rectangle,\nthen tap the capture button."
        label.textColor = .white
        label.font = .preferredFont(forTextStyle: .headline)
        label.textAlignment = .center
        label.numberOfLines = 2
        label.translatesAutoresizingMaskIntoConstraints = false
        overlay.addSubview(label)

        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            label.bottomAnchor.constraint(equalTo: overlay.bottomAnchor, constant: -80)
        ])

        overlay.isUserInteractionEnabled = false
        view.addSubview(overlay)
        overlayView = overlay
    }

    /// Central rectangular area for badge text (slightly wider and flatter)
    private func centralTextRect(in bounds: CGRect) -> CGRect {
        let width = bounds.width * 0.8
        let height = bounds.height * 0.25
        let originX = (bounds.width - width) / 2
        let originY = (bounds.height - height) / 2
        return CGRect(x: originX, y: originY, width: width, height: height)
    }

    // MARK: - Manual capture for badge text (button to take picture)

    private func addCaptureButton() {
        captureButton?.removeFromSuperview()

        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.backgroundColor = UIColor.white.withAlphaComponent(0.9)
        button.layer.cornerRadius = 30
        button.layer.borderWidth = 2
        button.layer.borderColor = UIColor.lightGray.withAlphaComponent(0.9).cgColor
        button.setImage(UIImage(systemName: "camera.fill"), for: .normal)
        button.tintColor = .black
        button.addTarget(self, action: #selector(handleCaptureButtonTapped), for: .touchUpInside)

        view.addSubview(button)
        captureButton = button

        NSLayoutConstraint.activate([
            button.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            button.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -32),
            button.widthAnchor.constraint(equalToConstant: 60),
            button.heightAnchor.constraint(equalToConstant: 60)
        ])
    }

    @objc private func handleCaptureButtonTapped() {
        guard session.isRunning, !hasCaptured else { return }
        hasCaptured = true
        capturePhoto()
    }

    @objc private func capturePhoto() {
        let settings = AVCapturePhotoSettings(
            format: [AVVideoCodecKey: AVVideoCodecType.jpeg]
        )
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        if let error = error {
            finish(.failure(error))
            return
        }

        guard let data = photo.fileDataRepresentation(),
              let image = UIImage(data: data) else {
            finish(.failure(BadgeScannerView.BadgeError.captureFailed))
            return
        }

        // Normalize orientation so our crop matches what the user sees in the preview
        let normalized = normalizeImageOrientation(image)

        // Crop to the central region that corresponds to the rectangular overlay
        guard let cgImage = normalized.cgImage else {
            finish(.failure(BadgeScannerView.BadgeError.captureFailed))
            return
        }

        let imageWidth = CGFloat(cgImage.width)
        let imageHeight = CGFloat(cgImage.height)
        let cropWidth = imageWidth * 0.8
        let cropHeight = imageHeight * 0.25
        let cropRect = CGRect(
            x: (imageWidth - cropWidth) / 2,
            y: (imageHeight - cropHeight) / 2,
            width: cropWidth,
            height: cropHeight
        )

        guard let croppedCGImage = cgImage.cropping(to: cropRect) else {
            finish(.failure(BadgeScannerView.BadgeError.captureFailed))
            return
        }

        let croppedImage = UIImage(cgImage: croppedCGImage, scale: normalized.scale, orientation: .up)

        // Show only the cropped region (inside the rectangle) and let the user confirm before extracting text
        presentCapturePreview(with: croppedImage)
    }

    private func recognizeNameText(in image: UIImage) {
        guard let cgImage = image.cgImage else {
            finish(.failure(BadgeScannerView.BadgeError.captureFailed))
            return
        }

        let request = VNRecognizeTextRequest { [weak self] request, error in
            guard let self = self else { return }

            if let error = error {
                self.finish(.failure(error))
                return
            }

            guard let results = request.results as? [VNRecognizedTextObservation],
                  !results.isEmpty else {
                self.finish(.failure(BadgeScannerView.BadgeError.textNotFound))
                return
            }

            // Collect all recognized lines into one string (for full-text export/search)
            var parts: [String] = []

            for observation in results {
                guard let top = observation.topCandidates(1).first else { continue }
                let raw = top.string.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !raw.isEmpty else { continue }
                parts.append(raw)
            }

            let fullText = parts.joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            guard !fullText.isEmpty else {
                self.finish(.failure(BadgeScannerView.BadgeError.textNotFound))
                return
            }

            self.finish(.success(fullText))
        }

        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try handler.perform([request])
            } catch {
                DispatchQueue.main.async {
                    self.finish(.failure(error))
                }
            }
        }
    }

    /// Normalize image orientation so that width/height and content match what was shown on screen.
    private func normalizeImageOrientation(_ image: UIImage) -> UIImage {
        if image.imageOrientation == .up {
            return image
        }

        UIGraphicsBeginImageContextWithOptions(image.size, false, image.scale)
        image.draw(in: CGRect(origin: .zero, size: image.size))
        let normalized = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return normalized ?? image
    }

    // Show the captured photo and let the user confirm before we run OCR
    private func presentCapturePreview(with image: UIImage) {
        // Clean up any existing overlay
        previewOverlayView?.removeFromSuperview()
        previewOverlayView = nil
        capturedImageForPreview = image

        let overlay = UIView(frame: view.bounds)
        overlay.backgroundColor = UIColor.black.withAlphaComponent(0.9)

        let imageView = UIImageView(image: image)
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.contentMode = .scaleAspectFit
        overlay.addSubview(imageView)
        previewImageView = imageView

        // Buttons: Retake and Use
        let retakeButton = UIButton(type: .system)
        retakeButton.translatesAutoresizingMaskIntoConstraints = false
        retakeButton.setTitle("Retake", for: .normal)
        retakeButton.setTitleColor(.systemRed, for: .normal)
        retakeButton.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        retakeButton.addTarget(self, action: #selector(handleRetakePreview), for: .touchUpInside)

        let useButton = UIButton(type: .system)
        useButton.translatesAutoresizingMaskIntoConstraints = false
        useButton.setTitle("Use", for: .normal)
        useButton.setTitleColor(.systemBlue, for: .normal)
        useButton.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        useButton.addTarget(self, action: #selector(handleUsePreview), for: .touchUpInside)

        overlay.addSubview(retakeButton)
        overlay.addSubview(useButton)

        view.addSubview(overlay)
        previewOverlayView = overlay

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: overlay.safeAreaLayoutGuide.topAnchor, constant: 16),
            imageView.leadingAnchor.constraint(equalTo: overlay.leadingAnchor, constant: 16),
            imageView.trailingAnchor.constraint(equalTo: overlay.trailingAnchor, constant: -16),
            imageView.bottomAnchor.constraint(equalTo: retakeButton.topAnchor, constant: -24),

            retakeButton.leadingAnchor.constraint(equalTo: overlay.leadingAnchor, constant: 32),
            retakeButton.bottomAnchor.constraint(equalTo: overlay.safeAreaLayoutGuide.bottomAnchor, constant: -24),

            useButton.trailingAnchor.constraint(equalTo: overlay.trailingAnchor, constant: -32),
            useButton.bottomAnchor.constraint(equalTo: overlay.safeAreaLayoutGuide.bottomAnchor, constant: -24)
        ])
    }

    @objc private func handleRetakePreview() {
        // Dismiss preview and allow another capture
        previewOverlayView?.removeFromSuperview()
        previewOverlayView = nil
        capturedImageForPreview = nil
        hasCaptured = false
    }

    @objc private func handleUsePreview() {
        guard let image = capturedImageForPreview else { return }
        // Dismiss preview and run OCR
        previewOverlayView?.removeFromSuperview()
        previewOverlayView = nil
        recognizeNameText(in: image)
    }

    private func finish(_ result: Result<String, Error>) {
        DispatchQueue.main.async {
            self.session.stopRunning()
            self.completion?(result)
            self.completion = nil
            self.dismiss(animated: true)
        }
    }
}

// MARK: - Voice Name Recorder (speech to text)

struct VoiceNameRecorderView: UIViewControllerRepresentable {
    enum VoiceError: LocalizedError {
        case speechUnavailable
        case permissionDenied
        case noTextRecognized

        var errorDescription: String? {
            switch self {
            case .speechUnavailable: return "Speech recognition is not available on this device."
            case .permissionDenied: return "Speech recognition or microphone permission denied. Enable it in Settings."
            case .noTextRecognized: return "Could not recognize a name. Try speaking more clearly."
            }
        }
    }

    typealias Completion = (Result<String, Error>) -> Void
    let completion: Completion

    func makeUIViewController(context: Context) -> VoiceNameRecorderViewController {
        let vc = VoiceNameRecorderViewController()
        vc.completion = completion
        return vc
    }

    func updateUIViewController(_ uiViewController: VoiceNameRecorderViewController, context: Context) {}
}

final class VoiceNameRecorderViewController: UIViewController {
    var completion: ((Result<String, Error>) -> Void)?

    private let audioEngine = AVAudioEngine()
    // Use Indian English locale for better recognition of Indian accents
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-IN"))
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?

    private let statusLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        setupUI()
        requestPermissionsAndStart()
    }

    private func setupUI() {
        statusLabel.text = "Listening for name..."
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.font = .preferredFont(forTextStyle: .headline)
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            statusLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            statusLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])
    }

    private func requestPermissionsAndStart() {
        guard SFSpeechRecognizer.authorizationStatus() != .denied else {
            finish(.failure(VoiceNameRecorderView.VoiceError.permissionDenied))
            return
        }

        SFSpeechRecognizer.requestAuthorization { [weak self] authStatus in
            guard let self = self else { return }

            DispatchQueue.main.async {
                switch authStatus {
                case .authorized:
                    self.startRecording()
                case .denied, .restricted, .notDetermined:
                    self.finish(.failure(VoiceNameRecorderView.VoiceError.permissionDenied))
                @unknown default:
                    self.finish(.failure(VoiceNameRecorderView.VoiceError.permissionDenied))
                }
            }
        }
    }

    private func startRecording() {
        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            finish(.failure(VoiceNameRecorderView.VoiceError.speechUnavailable))
            return
        }

        recognitionTask?.cancel()
        recognitionTask = nil

        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest = recognitionRequest else {
            finish(.failure(VoiceNameRecorderView.VoiceError.speechUnavailable))
            return
        }
        recognitionRequest.shouldReportPartialResults = true

        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            finish(.failure(error))
            return
        }

        let inputNode = audioEngine.inputNode

        recognitionTask = recognizer.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            guard let self = self else { return }

            if let result = result {
                let text = result.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
                self.statusLabel.text = text.isEmpty ? "Listening for name..." : text

                if result.isFinal {
                    self.handleRecognizedText(text)
                    return
                }
            }

            if error != nil {
                self.finish(.failure(error!))
            }
        }

        let recordingFormat = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { (buffer, _) in
            self.recognitionRequest?.append(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            finish(.failure(error))
        }
    }

    private func handleRecognizedText(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            finish(.failure(VoiceNameRecorderView.VoiceError.noTextRecognized))
            return
        }

        // Basic "first last" style validation similar to badge name
        if trimmed.rangeOfCharacter(from: .decimalDigits) != nil ||
            trimmed.contains("@") ||
            trimmed.lowercased().contains("linkedin") {
            finish(.failure(VoiceNameRecorderView.VoiceError.noTextRecognized))
            return
        }

        let words = trimmed
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)

        guard words.count >= 2 else {
            finish(.failure(VoiceNameRecorderView.VoiceError.noTextRecognized))
            return
        }

        finish(.success(trimmed))
    }

    private func stopRecording() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
    }

    private func finish(_ result: Result<String, Error>) {
        stopRecording()
        DispatchQueue.main.async {
            self.completion?(result)
            self.completion = nil
            self.dismiss(animated: true)
        }
    }
}
//
//  Untitled.swift
//  LinkedIn Scanner
//
//  Created by Aswini on 12/17/25.
//

