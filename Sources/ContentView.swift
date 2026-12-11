import SwiftUI
import Speech
import AVFoundation

struct ContentView: View {
    let haURL = "http://3.144.172.66:8123"
    let haToken = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiIzOTcwYmRkZjFkMDM0ZTBlOTdiZGQ1ZDMxMzA3YWRhMiIsImlhdCI6MTc5Njk4OTQzNiwiZXhwIjoyMTEyMzQ5NDM2fQ.pZmmSgDLwVLYfm5iU12dT75zAl2-w_AUl7tF5cu5b1g"
    let eddyAgentId = "conversation.eddy"

    @State private var isListening = false
    @State private var isProcessing = false
    @State private var currentTone = "Idle"
    @State private var statusText = "Tap Eddy to activate voice"
    @State private var isSpeaking = false
    @State private var audioPlayer: AVAudioPlayer?

    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    @State private var audioEngine = AVAudioEngine()
    @State private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    @State private var recognitionTask: SFSpeechRecognitionTask?
    @State private var silenceTimer: Timer?
    @State private var lastTranscript = ""

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()

            VStack(spacing: 12) {
                Spacer(minLength: 10)

                AsyncImage(url: URL(string: "\(haURL)/local/\(imageNameForTone(currentTone))")) { phase in
                    if let image = phase.image {
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(width: UIScreen.main.bounds.width * 0.94, height: UIScreen.main.bounds.height * 0.56)
                            .clipped()
                            .cornerRadius(24)
                            .scaleEffect(isSpeaking ? 1.04 : 1.0)
                            .animation(.easeInOut(duration: 0.18).repeatForever(autoreverses: true), value: isSpeaking)
                    } else {
                        ProgressView().tint(.purple)
                            .frame(width: UIScreen.main.bounds.width * 0.94, height: UIScreen.main.bounds.height * 0.56)
                    }
                }
                .onTapGesture { toggleListening() }

                ScrollView {
                    Text(statusText)
                        .font(.title3)
                        .fontWeight(.semibold)
                        .foregroundColor(Color(red: 0.15, green: 0.10, blue: 0.22))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                }
                .frame(maxHeight: 120)

                Button(action: toggleListening) {
                    HStack {
                        Image(systemName: isListening ? "mic.fill" : "mic.slash.fill")
                        Text(isListening ? "LISTENING (TAP TO STOP)" : "TALK TO EDDY")
                            .fontWeight(.bold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(isListening ? Color.red : Color(red: 0.48, green: 0.17, blue: 0.75))
                    .foregroundColor(.white)
                    .cornerRadius(16)
                    .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
            }
        }
        .preferredColorScheme(.light)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            requestPermissions()
            updateTone("Idle")
        }
    }

    func canonicalToneOption(_ tone: String) -> String {
        switch tone.lowercased() {
        case "normal": return "normal"
        case "frown": return "frown"
        case "sarcastic": return "sarcastic"
        case "panicked": return "Panicked"
        case "frustrated": return "frustrated"
        case "sad": return "sad"
        case "laugh": return "laugh"
        case "goofy": return "goofy"
        case "surprised": return "surprised"
        default: return "Idle"
        }
    }

    func imageNameForTone(_ tone: String) -> String {
        switch tone.lowercased() {
        case "normal": return "Ed-normal.jpeg"
        case "frown": return "Ed-frown.jpeg"
        case "sarcastic": return "eddy_sarcastic.png"
        case "panicked": return "Ed-panicked.jpeg"
        case "frustrated": return "Ed-frustrated.jpeg"
        case "sad": return "Ed-sad.jpeg"
        case "laugh": return "Ed-laugh.jpeg"
        case "goofy": return "Ed-goofy.jpeg"
        case "surprised": return "Ed-surprised.jpeg"
        default: return "Ed-idle.jpeg"
        }
    }

    func updateTone(_ tone: String) {
        let option = canonicalToneOption(tone)
        currentTone = option
        guard let url = URL(string: "\(haURL)/api/services/input_select/select_option") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(haToken)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["entity_id": "input_select.eddy_tone", "option": option]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        URLSession.shared.dataTask(with: req).resume()
    }

    func inferToneFromText(_ text: String) -> String {
        let lower = text.lowercased()
        if lower.contains("what?!") || lower.contains("no way") || lower.contains("whoa") || lower.contains("seriously?!") || lower.contains("excuse me?!") {
            return "surprised"
        }
        if lower.contains("meltdown") || lower.contains("panic") || lower.contains("unplug") || lower.contains("danger") || lower.contains("help") {
            return "Panicked"
        }
        if lower.contains("ugh") || lower.contains("annoying") || lower.contains("idiots") || lower.contains("exhausting") || lower.contains("ridiculous") {
            return "frustrated"
        }
        if lower.contains("haha") || lower.contains("hilarious") || lower.contains("please") || lower.contains("gorgeous") || lower.contains("genius") {
            return "laugh"
        }
        if lower.contains("weird") || lower.contains("goofy") || lower.contains("bizarre") || lower.contains("silly") || lower.contains("crazy") {
            return "goofy"
        }
        if lower.contains("tragic") || lower.contains("heartbroken") || lower.contains("cry") || lower.contains("lonely") {
            return "sad"
        }
        if lower.contains("disappointed") || lower.contains("boring") || lower.contains("pathetic") {
            return "frown"
        }
        let variety = ["sarcastic", "laugh", "goofy", "surprised", "normal"]
        return variety.randomElement() ?? "normal"
    }

    func parseToneAndCleanText(_ raw: String) -> (tone: String, cleanText: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("["), let endIdx = trimmed.firstIndex(of: "]") {
            let tag = String(trimmed[trimmed.index(after: trimmed.startIndex)..<endIdx])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let rest = String(trimmed[trimmed.index(after: endIdx)...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let clean = rest.isEmpty ? trimmed : rest
            if tag.isEmpty || tag.lowercased() == "normal" || tag.lowercased() == "idle" {
                return (inferToneFromText(clean), clean)
            }
            return (canonicalToneOption(tag), clean)
        }
        return (inferToneFromText(trimmed), trimmed)
    }

    func requestPermissions() {
        SFSpeechRecognizer.requestAuthorization { _ in }
        AVAudioSession.sharedInstance().requestRecordPermission { _ in }
    }

    func toggleListening() {
        if isListening {
            stopListening()
            isListening = false
            isProcessing = false
            updateTone("Idle")
            statusText = "Eddy Standby"
        } else {
            isListening = true
            isProcessing = false
            startListening(keepText: false)
        }
    }

    func startListening(keepText: Bool) {
        stopListening()
        isProcessing = false
        if !keepText {
            statusText = "Listening..."
        }
        lastTranscript = ""

        let audioSession = AVAudioSession.sharedInstance()
        try? audioSession.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
        try? audioSession.setActive(true, options: .notifyOthersOnDeactivation)

        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest = recognitionRequest else { return }
        recognitionRequest.shouldReportPartialResults = true

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            recognitionRequest.append(buffer)
        }

        audioEngine.prepare()
        try? audioEngine.start()

        recognitionTask = speechRecognizer?.recognitionTask(with: recognitionRequest) { result, error in
            if let result = result, !isProcessing {
                lastTranscript = result.bestTranscription.formattedString
                statusText = "\"\(lastTranscript)\""
                silenceTimer?.invalidate()
                silenceTimer = Timer.scheduledTimer(withTimeInterval: 1.4, repeats: false) { _ in
                    guard !isProcessing else { return }
                    let spoken = lastTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !spoken.isEmpty {
                        isProcessing = true
                        stopListening()
                        sendToEddy(text: spoken)
                    }
                }
            }
            if error != nil && !isProcessing { stopListening() }
        }
    }

    func stopListening() {
        silenceTimer?.invalidate()
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
    }

    func sendToEddy(text: String) {
        statusText = "Eddy is thinking..."
        guard let url = URL(string: "\(haURL)/api/conversation/process") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(haToken)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["text": text, "agent_id": eddyAgentId]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let response = json["response"] as? [String: Any],
                  let speech = response["speech"] as? [String: Any],
                  let plain = speech["plain"] as? [String: Any],
                  let rawReply = plain["speech"] as? String else {
                DispatchQueue.main.async {
                    isProcessing = false
                    if isListening { startListening(keepText: true) }
                }
                return
            }
            let parsed = parseToneAndCleanText(rawReply)
            DispatchQueue.main.async {
                updateTone(parsed.tone)
                statusText = parsed.cleanText
            }
            speakWithPiper(text: parsed.cleanText)
        }.resume()
    }

    func speakWithPiper(text: String) {
        guard let url = URL(string: "\(haURL)/api/tts_get_url") else {
            DispatchQueue.main.async {
                isProcessing = false
                if isListening { startListening(keepText: true) }
            }
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(haToken)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["platform": "tts.piper", "message": text, "options": ["voice": "en_US-ryan-medium"]]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  var audioUrlStr = json["url"] as? String else {
                DispatchQueue.main.async {
                    isProcessing = false
                    if isListening { startListening(keepText: true) }
                }
                return
            }
            if audioUrlStr.hasPrefix("/") {
                audioUrlStr = "\(haURL)\(audioUrlStr)"
            }
            guard let audioUrl = URL(string: audioUrlStr) else {
                DispatchQueue.main.async {
                    isProcessing = false
                    if isListening { startListening(keepText: true) }
                }
                return
            }
            URLSession.shared.dataTask(with: audioUrl) { audioData, _, _ in
                guard let audioData = audioData else { return }
                DispatchQueue.main.async {
                    let session = AVAudioSession.sharedInstance()
                    try? session.setCategory(.playback, mode: .default)
                    try? session.setActive(true)
                    isSpeaking = true
                    audioPlayer = try? AVAudioPlayer(data: audioData)
                    audioPlayer?.enableRate = true
                    audioPlayer?.rate = 1.12
                    audioPlayer?.volume = 1.0
                    audioPlayer?.play()
                    let duration = (audioPlayer?.duration ?? 2.5) / 1.12
                    DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.35) {
                        isSpeaking = false
                        isProcessing = false
                        if isListening { startListening(keepText: true) }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            if !isSpeaking {
                                updateTone("Idle")
                            }
                        }
                    }
                }
            }.resume()
        }.resume()
    }
}
