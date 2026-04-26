import SwiftUI
import UIKit
import Speech
import SafariServices

struct ContentView: View {
    @State private var showScanner = false
    @State private var alertMessage: String?
    @State private var showBadgeScanner = false
    @State private var pendingNameForLinkedIn: String = ""
    @State private var isListening = false
    @State private var hasStartedVoiceSession = false
    @State private var showScanOptions = false
    @State private var showShareSheet = false
    @State private var shareItems: [Any] = []
    @State private var showClearConfirm = false
    @State private var showLinkedInSheet = false
    @State private var linkedInURL: URL?
    let connectionsKey = "SavedConnections"

    // Subtitle under the QR code, configurable via Info.plist (UserSubtitle key)
    private var qrSubtitle: String {
        Bundle.main.object(forInfoDictionaryKey: "UserSubtitle") as? String
        ?? "Distinguished AI Architect"
    }
    
    private var companyNameLabel: String {
        "Walmart Global Tech"
    }
    
    // LinkedIn-style professional blue
    private var brandBlue: Color {
        Color(red: 10/255, green: 102/255, blue: 194/255)
    }
    
    var body: some View {
        return NavigationView {
            ZStack {
                Image("Background")
                               .resizable()
                               .scaledToFill()
                               .ignoresSafeArea()
                
                VStack(spacing: 24) {
                    // Greeting / header with a bit of top space
                    VStack(alignment: .center, spacing: 8) {
                        Text("👋 Let’s connect!")
                            .font(.title2)
                            .fontWeight(.semibold)
                            .foregroundColor(brandBlue)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 48)
                    .padding(.horizontal, 24)

                    // Personal QR code section
                    VStack(spacing: 4) {
                        Image("ConnectMeQR")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 180, height: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        
                        HStack(spacing: 8) {
                            Image("ProfilePhoto")
                                .resizable()
                                .scaledToFill()
                                .frame(width: 28, height: 28)
                                .clipShape(Circle())
                            
                            Text("Aswini Atibudhi")
                                .font(.headline)
                                .foregroundColor(brandBlue)
                        }
                        .padding(.top, 8)
                        .frame(maxWidth: .infinity, alignment: .center)
                        
                        Text(qrSubtitle)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundColor(brandBlue)
                            .multilineTextAlignment(.center)

                        Text(companyNameLabel)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundColor(brandBlue)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 12)
                    
                    // Name entry with Scan / Speak / Connect / Connections buttons just below
                    VStack(alignment: .leading, spacing: 16) {
                        TextField("", text: $pendingNameForLinkedIn)
                            .textFieldStyle(.plain)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 16)
                            .foregroundColor(brandBlue)
                            .background(Color.black.opacity(0.35))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(brandBlue.opacity(0.8), lineWidth: 1)
                            )
                            .cornerRadius(12)
                            .padding(.horizontal, 24)

                        // Scan / Speak / Connect / Download / Trash buttons just below the text box
                        HStack(alignment: .center, spacing: 12) {
                            // Scan → QR scan icon
                            Button(action: {
                                showScanOptions = true
                            }) {
                                Image(systemName: "qrcode.viewfinder")
                                    .font(.title3)
                                    .foregroundColor(brandBlue)
                                    .padding(.horizontal, 8)
                            }
                            .buttonStyle(.borderedProminent)

                            // Speak → mic icon with red indicator when active
                            Button(action: {
                                 if isListening {
                                     // Stop listening and use whatever text was recognized
                                     isListening = false
                                     SpeechNameRecognizer.shared.stopRecognizingName { result in
                                         DispatchQueue.main.async {
                                             switch result {
                                             case .success(let name):
                                                // Finalize name; Connect becomes available immediately
                                                 let parts = name
                                                     .components(separatedBy: .whitespacesAndNewlines)
                                                     .filter { !$0.isEmpty && $0.lowercased() != "space" }
                                                 let cleaned = parts.joined(separator: " ")
                                                 self.pendingNameForLinkedIn = cleaned
                                                // nothing else needed; Connect button watches the text directly
                                             case .failure(let error):
                                                 self.alertMessage = error.localizedDescription
                                             }
                                         }
                                     }
                                 } else {
                                     // Start listening: on the *first* voice use in this session,
                                     // clear the text box. After that, keep whatever text the
                                     // user has (including any keyboard edits) and append speech.
                                     isListening = true
                                     if !hasStartedVoiceSession {
                                         pendingNameForLinkedIn = ""
                                     }
                                     let baseText = pendingNameForLinkedIn
                                     hasStartedVoiceSession = true
                                     
                                     SpeechNameRecognizer.shared.startRecognizingName(
                                         onUpdate: { text in
                                             DispatchQueue.main.async {
                                                 let parts = text
                                                     .components(separatedBy: .whitespacesAndNewlines)
                                                     .filter { !$0.isEmpty && $0.lowercased() != "space" }
                                                 let cleaned = parts.joined(separator: " ")
                                                 if baseText.isEmpty {
                                                     self.pendingNameForLinkedIn = cleaned
                                                 } else if cleaned.isEmpty {
                                                     self.pendingNameForLinkedIn = baseText
                                                 } else {
                                                     self.pendingNameForLinkedIn = baseText + " " + cleaned
                                                 }
                                             }
                                         },
                                         completion: { result in
                                             DispatchQueue.main.async {
                                                 self.isListening = false
                                                 switch result {
                                                 case .success(let name):
                                                     let parts = name
                                                         .components(separatedBy: .whitespacesAndNewlines)
                                                         .filter { !$0.isEmpty && $0.lowercased() != "space" }
                                                     let cleaned = parts.joined(separator: " ")
                                                     if baseText.isEmpty {
                                                         self.pendingNameForLinkedIn = cleaned
                                                     } else if cleaned.isEmpty {
                                                         self.pendingNameForLinkedIn = baseText
                                                     } else {
                                                         self.pendingNameForLinkedIn = baseText + " " + cleaned
                                                     }
                                                 case .failure(let error):
                                                     self.alertMessage = error.localizedDescription
                                                 }
                                             }
                                         }
                                     )
                                 }
                            }) {
                                Image(systemName: isListening ? "mic.circle.fill" : "mic.circle")
                                    .foregroundColor(isListening ? .red : brandBlue)
                                    .font(.title3)
                                    .padding(.horizontal, 8)
                            }
                            .buttonStyle(.borderedProminent)

                            // Connect → person+ icon
                            Button(action: {
                                let trimmed = pendingNameForLinkedIn.trimmingCharacters(in: .whitespacesAndNewlines)
                                if trimmed.isEmpty {
                                    alertMessage = "Please enter or capture a name first."
                                } else {
                                    saveConnection(name: trimmed)
                                    openLinkedInSearch(for: trimmed)
                                }
                            }) {
                                Image(systemName: "person.crop.circle.badge.plus")
                                    .font(.title3)
                                    .foregroundColor(brandBlue)
                                    .padding(.horizontal, 8)
                            }
                            .buttonStyle(.borderedProminent)

                            // Download → exports saved connections via share sheet
                            Button(action: {
                                exportConnectionsToCSV()
                            }) {
                                Image(systemName: "square.and.arrow.down")
                                    .font(.title3)
                                    .foregroundColor(brandBlue)
                                    .padding(.horizontal, 8)
                            }
                            .buttonStyle(.borderedProminent)

                            // Trash → clear all saved connections (with confirmation)
                            Button(action: {
                                showClearConfirm = true
                            }) {
                                Image(systemName: "trash")
                                    .font(.title3)
                                    .foregroundColor(brandBlue)
                                    .padding(.horizontal, 8)
                            }
                            .buttonStyle(.borderedProminent)
                         }
                         .frame(maxWidth: .infinity, alignment: .center)
                     }
                    
                    Spacer()
                }
                .padding(.horizontal)
                .confirmationDialog(
                    "What do you want to scan?",
                    isPresented: $showScanOptions,
                    titleVisibility: .visible
                ) {
                    Button("QR Code") {
                        showScanner = true
                    }
                    Button("Name Badge") {
                        // Clear any previous text before starting a new badge scan
                        pendingNameForLinkedIn = ""
                        hasStartedVoiceSession = false
                        showBadgeScanner = true
                    }
                    Button("Cancel", role: .cancel) { }
                }
                .confirmationDialog(
                    "Clear all saved connections?",
                    isPresented: $showClearConfirm,
                    titleVisibility: .visible
                ) {
                    Button("Delete All", role: .destructive) {
                        clearAllConnections()
                    }
                    Button("Cancel", role: .cancel) { }
                }
                .sheet(isPresented: $showScanner) {
                    QRCodeScannerView { result in
                        showScanner = false
                        switch result {
                        case .success(let text):
                            // Directly open the scanned QR content as a URL
                            openIfURL(text)
                        case .failure(let error):
                            alertMessage = error.localizedDescription
                        }
                    }
                }
                .sheet(isPresented: $showBadgeScanner) {
                    BadgeScannerView { result in
                        showBadgeScanner = false
                        switch result {
                        case .success(let fullText):
                            // 1) Put all OCR text into the LinkedIn search box
                            pendingNameForLinkedIn = fullText
                            // 3) Save to local "notes" store so Download can export later
                            saveConnection(name: fullText)
                        case .failure(let error):
                            // Show the error and let the user decide when to rescan
                            alertMessage = error.localizedDescription
                        }
                    }
                }
                .alert(item: Binding(
                    get: { alertMessage.map { AlertItem(message: $0) } },
                    set: { _ in alertMessage = nil }
                )) { item in
                    Alert(title: Text("Info"), message: Text(item.message), dismissButton: .default(Text("OK")))
                }
    }
    .navigationViewStyle(.stack)
        }
        .sheet(isPresented: $showShareSheet) {
            ShareSheet(activityItems: shareItems)
        }
        .sheet(isPresented: $showLinkedInSheet) {
            if let url = linkedInURL {
                SafariView(url: url)
            }
        }
    
     func openIfURL(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed) else {
            alertMessage = "Not a valid URL"
            return
        }
        
        if let host = url.host, host.contains("linkedin.com") {
            // Open LinkedIn profiles/search inside the app using SafariView
            linkedInURL = url
            showLinkedInSheet = true
        } else {
            UIApplication.shared.open(url)
        }
    }
    
     func openLinkedInSearch(for name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        
        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        
        // Try LinkedIn app deep link first (previous working behavior)
        if let appURL = URL(string: "linkedin://search/results/people/?keywords=\(encoded)"),
           UIApplication.shared.canOpenURL(appURL) {
            UIApplication.shared.open(appURL)
            return
        }
        
        // Fallback to LinkedIn web search in browser
        if let webURL = URL(string: "https://www.linkedin.com/search/results/people/?keywords=\(encoded)") {
            UIApplication.shared.open(webURL)
        }
    }
    
    // MARK: - Local "database" helpers using UserDefaults
    
     func saveConnection(name: String) {
        var connections = loadConnections()
        connections.append(SavedConnection(name: name, company: companyNameLabel, createdAt: Date()))
        
        if let data = try? JSONEncoder().encode(connections) {
            UserDefaults.standard.set(data, forKey: connectionsKey)
        }
    }
    
     func loadConnections() -> [SavedConnection] {
        guard let data = UserDefaults.standard.data(forKey: connectionsKey),
              let decoded = try? JSONDecoder().decode([SavedConnection].self, from: data) else {
            return []
        }
        return decoded
    }
    
     func clearAllConnections() {
        UserDefaults.standard.removeObject(forKey: connectionsKey)
    }
    
     func exportConnectionsToCSV() {
        let connections = loadConnections()
        if connections.isEmpty {
            alertMessage = "No connections saved yet."
            return
        }
        
        var lines: [String] = []
        lines.append("LinkSnap Connections")
        lines.append("")
        
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .short
        
        for conn in connections {
            lines.append("👤 Name: \(conn.name)")
            if let company = conn.company, !company.isEmpty {
                lines.append("🏢 Company: \(company)")
            }
            let dateString = dateFormatter.string(from: conn.createdAt)
            lines.append("📅 Saved: \(dateString)")
            lines.append("---")
            lines.append("")
        }
        
        let noteText = lines.joined(separator: "\n")
        
        // Share as plain text so it can be added directly into Apple Notes or any text‑based app
        shareItems = [noteText]
        showShareSheet = true
    }
}

struct AlertItem: Identifiable {
    let id = UUID()
    let message: String
}

// Simple local "database" for saved connections using UserDefaults
private struct SavedConnection: Codable {
    let name: String
    let company: String?
    let createdAt: Date
}

// Basic share sheet wrapper
struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// In-app Safari wrapper for viewing LinkedIn profiles/search inside the app
struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let vc = SFSafariViewController(url: url)
        vc.dismissButtonStyle = .close
        return vc
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

// MARK: - Simple speech helper to capture a spoken name into text

final class SpeechNameRecognizer {
        static let shared = SpeechNameRecognizer()
        
        private let audioEngine = AVAudioEngine()
        // Use Indian English locale for better recognition of Indian accents
        private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-IN"))
        private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
        private var recognitionTask: SFSpeechRecognitionTask?
        private var lastRecognizedText: String = ""
        private var pendingCompletion: ((Result<String, Error>) -> Void)?
        private var onUpdate: ((String) -> Void)?
        private(set) var isRunning: Bool = false
        
        enum NameRecognitionError: LocalizedError {
            case speechUnavailable
            case permissionDenied
            case noTextRecognized
            
            var errorDescription: String? {
                switch self {
                case .speechUnavailable: return "Speech recognition is not available on this device."
                case .permissionDenied: return "Speech or microphone permission denied. Enable it in Settings."
                case .noTextRecognized: return "Could not recognize a name. Try speaking more clearly."
                }
            }
        }
        
        func startRecognizingName(onUpdate: @escaping (String) -> Void,
                                  completion: @escaping (Result<String, Error>) -> Void) {
            // Cancel any existing task and reset state
            stop()
            pendingCompletion = completion
            lastRecognizedText = ""
            self.onUpdate = onUpdate
            
            // Cancel any existing task
            recognitionTask?.cancel()
            recognitionTask = nil
            
            // Check availability
            guard let recognizer = speechRecognizer, recognizer.isAvailable else {
                completion(.failure(NameRecognitionError.speechUnavailable))
                return
            }
            
            SFSpeechRecognizer.requestAuthorization { [weak self] authStatus in
                guard let self = self else { return }
                
                switch authStatus {
                case .authorized:
                    self.startSession(recognizer: recognizer)
                case .denied, .restricted, .notDetermined:
                    completion(.failure(NameRecognitionError.permissionDenied))
                @unknown default:
                    completion(.failure(NameRecognitionError.permissionDenied))
                }
            }
        }
        
        func stopRecognizingName(completion: ((Result<String, Error>) -> Void)? = nil) {
            if let completion = completion {
                pendingCompletion = completion
            }
            stop()
            
            let trimmed = lastRecognizedText.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                pendingCompletion?(.failure(NameRecognitionError.noTextRecognized))
            } else {
                pendingCompletion?(.success(trimmed))
            }
            pendingCompletion = nil
            onUpdate = nil
        }
        
        private func startSession(recognizer: SFSpeechRecognizer) {
            recognitionTask?.cancel()
            recognitionTask = nil
            
            recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
            guard let recognitionRequest = recognitionRequest else {
                pendingCompletion?(.failure(NameRecognitionError.speechUnavailable))
                pendingCompletion = nil
                return
            }
            recognitionRequest.shouldReportPartialResults = true
            
            let audioSession = AVAudioSession.sharedInstance()
            do {
                try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
                try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
            } catch {
                pendingCompletion?(.failure(error))
                pendingCompletion = nil
                return
            }
            
            let inputNode = audioEngine.inputNode
            
            isRunning = true
            
            recognitionTask = recognizer.recognitionTask(with: recognitionRequest) { [weak self] result, error in
                guard let self = self else { return }
                
                if let result = result {
                    let text = result.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
                    
                    if !text.isEmpty {
                        self.lastRecognizedText = text
                        self.onUpdate?(text)
                    }
                }
                
                if let error = error {
                    self.stop()
                    self.pendingCompletion?(.failure(error))
                    self.pendingCompletion = nil
                }
            }
            
            let recordingFormat = inputNode.outputFormat(forBus: 0)
            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
                self?.recognitionRequest?.append(buffer)
            }
            
            audioEngine.prepare()
            do {
                try audioEngine.start()
            } catch {
                pendingCompletion?(.failure(error))
                pendingCompletion = nil
            }
        }
        
        private func handleRecognizedText(_ text: String,
                                          completion: @escaping (Result<String, Error>) -> Void) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                stop()
                completion(.failure(NameRecognitionError.noTextRecognized))
                return
            }
            
            // Very lightweight validation: just avoid obviously non-name strings
            if trimmed.contains("@") || trimmed.lowercased().contains("linkedin") {
                stop()
                completion(.failure(NameRecognitionError.noTextRecognized))
                return
            }
            
            // Store the last recognized text; completion will be called when stopRecognizingName is triggered
            lastRecognizedText = trimmed
        }
        
        private func stop() {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
            recognitionRequest?.endAudio()
            recognitionTask?.cancel()
            recognitionTask = nil
            isRunning = false
        }
    }
}
