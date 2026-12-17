import AVFoundation
import SwiftUI
import UIKit

/// Camera preview that reports the first QR code it reads.
struct QRScannerView: UIViewControllerRepresentable {
    /// Return `true` to accept the code and stop scanning, `false` to keep scanning.
    var onCode: (String) -> Bool
    var onError: (String) -> Void

    func makeUIViewController(context: Context) -> QRScannerController {
        let controller = QRScannerController()
        controller.onCode = onCode
        controller.onError = onError
        return controller
    }

    func updateUIViewController(_ uiViewController: QRScannerController, context: Context) {}
}

final class QRScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: ((String) -> Bool)?
    var onError: ((String) -> Void)?

    private let session = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var handled = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if granted {
                        self.configure()
                    } else {
                        self.onError?("Camera access denied. Allow it in Settings > WorkSlop.")
                    }
                }
            }
        default:
            onError?("Camera access denied. Allow it in Settings > WorkSlop.")
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stop()
    }

    private func configure() {
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            onError?("Camera unavailable on this device.")
            return
        }
        session.addInput(input)

        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else {
            onError?("QR code scanning unavailable.")
            return
        }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        previewLayer = layer

        // `startRunning()` blocks: never call it on the main thread.
        DispatchQueue.global(qos: .userInitiated).async { [session] in
            session.startRunning()
        }
    }

    private func stop() {
        guard session.isRunning else { return }
        DispatchQueue.global(qos: .userInitiated).async { [session] in
            session.stopRunning()
        }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard !handled,
              let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = object.stringValue,
              !value.isEmpty else { return }
        handled = true
        if onCode?(value) == true {
            stop()
        } else {
            // Not a Kixou pairing code: keep scanning after a short cooldown.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.handled = false
            }
        }
    }
}

// MARK: - Pairing sheet

struct QRScannerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var api: KixouAPI
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                QRScannerView(
                    onCode: { code in
                        if api.applyPairingURL(code) {
                            dismiss()
                            return true
                        }
                        error = "QR not recognized: use the pairing URL shown by the PC."
                        return false
                    },
                    onError: { message in
                        error = message
                    }
                )
                .ignoresSafeArea()

                Text(error ?? "Point at the QR code shown by the PC (TUI or terminal).")
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(error == nil ? Color.white : KixouTheme.orange)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
            }
            .navigationTitle("Scan QR")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Pairing URL

extension KixouAPI {
    /// Applies a `http(s)://host:port/?token=…` pairing URL (QR code or link).
    /// Returns `false` when the payload is not a Kixou pairing URL.
    @discardableResult
    func applyPairingURL(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed),
              let token = components.queryItems?.first(where: { $0.name == "token" })?.value,
              !token.isEmpty else { return false }

        if let host = components.host, !host.isEmpty {
            serverHost = host
        }
        if let port = components.port {
            serverPort = String(port)
        }
        if let scheme = components.scheme?.lowercased() {
            useHTTPS = scheme == "https"
        }
        apiToken = token
        applyServerSettings()
        showToast("Device paired", tone: .success)
        return true
    }
}
