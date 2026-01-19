//
//  PhotoEffectsApp.swift
//  PhotoEffects
//
//  A macOS photo effects editor with Metal-accelerated post-processing
//

import SwiftUI
import UniformTypeIdentifiers
import MetalKit

// MARK: - App Entry Point

@main
struct PhotoEffectsApp: App {
    @StateObject private var appState = AppState()
    
    var body: some Scene {
        WindowGroup("Photo Effects") {
            ImagePreviewView(appState: appState)
                .frame(minWidth: 600, idealWidth: 1200, maxWidth: .infinity,
                       minHeight: 400, idealHeight: 900, maxHeight: .infinity)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1200, height: 900)
        .commands {
            CommandGroup(replacing: .newItem) { }
        }
        
        Window("Controls", id: "controls") {
            ControlPanel(appState: appState)
        }
        .defaultSize(width: 380, height: 800)
        .defaultPosition(.topTrailing)
    }
}

// MARK: - Enums

enum BlurMode: String, CaseIterable, Identifiable {
    case off = "Off"
    case gaussian = "Gaussian"
    case motion = "Motion"
    case radial = "Radial"
    
    var id: String { rawValue }
}

enum ToneMapMode: String, CaseIterable, Identifiable {
    case none = "None"
    case reinhard = "Reinhard"
    case aces = "ACES"
    case filmic = "Filmic"
    
    var id: String { rawValue }
    
    var shaderValue: Int32 {
        switch self {
        case .none: return 0
        case .reinhard: return 1
        case .aces: return 2
        case .filmic: return 3
        }
    }
}

enum GrainStyle: String, CaseIterable, Identifiable {
    case fine = "Fine"
    case coarse = "Coarse"
    case ektachrome = "Ektachrome"
    case tmax = "T-Max"
    
    var id: String { rawValue }
    
    var shaderValue: Int32 {
        switch self {
        case .fine: return 0
        case .coarse: return 1
        case .ektachrome: return 2
        case .tmax: return 3
        }
    }
}

enum LightLeakStyle: String, CaseIterable, Identifiable {
    case warm = "Warm"
    case cool = "Cool"
    case rainbow = "Rainbow"
    case flare = "Flare"
    
    var id: String { rawValue }
    
    var shaderValue: Int32 {
        switch self {
        case .warm: return 0
        case .cool: return 1
        case .rainbow: return 2
        case .flare: return 3
        }
    }
}

enum EffectPreset: String, CaseIterable, Identifiable {
    case none = "Original"
    case cinematic = "Cinematic"
    case vintage = "Vintage"
    case dreamy = "Dreamy"
    case neon = "Neon"
    case hdr = "HDR"
    case bleachBypass = "Bleach Bypass"
    case crossProcess = "Cross Process"
    case psychedelic = "Psychedelic"
    case lofi = "Lo-Fi"
    
    var id: String { rawValue }
}

// MARK: - App State

class AppState: ObservableObject {
    // MARK: Image State
    @Published var originalImage: NSImage? = nil
    @Published var imageURL: URL? = nil
    @Published var showBeforeAfter: Bool = false
    @Published var zoomLevel: Float = 1.0
    @Published var panOffset: CGPoint = .zero
    
    // MARK: Preset
    @Published var currentPreset: EffectPreset = .none {
        didSet {
            if currentPreset != .none {
                applyPreset(currentPreset)
            }
        }
    }
    
    // MARK: Blur
    @Published var blurMode: BlurMode = .off
    @Published var blurIntensity: Float = 0.0         // 0-1, maps to radius
    @Published var motionBlurAngle: Float = 0.0       // Radians
    @Published var radialBlurCenterX: Float = 0.5     // Normalized 0-1
    @Published var radialBlurCenterY: Float = 0.5
    
    // MARK: Bloom
    @Published var bloomEnabled: Bool = false
    @Published var bloomIntensity: Float = 0.5        // 0-3
    @Published var bloomThreshold: Float = 0.8        // 0-1
    @Published var bloomRadius: Float = 1.0           // 0.5-2
    @Published var bloomSoftKnee: Float = 0.5         // 0-1
    
    // MARK: Halation
    @Published var halationEnabled: Bool = false
    @Published var halationIntensity: Float = 0.3     // 0-1
    @Published var halationRadius: Float = 0.5        // 0-1
    @Published var halationColorR: Float = 1.0        // Halation tint
    @Published var halationColorG: Float = 0.3
    @Published var halationColorB: Float = 0.2
    
    // MARK: Color Grading
    @Published var exposure: Float = 0.0              // -3 to +3 stops
    @Published var contrast: Float = 1.0              // 0.5-2
    @Published var saturation: Float = 1.0            // 0-2
    @Published var temperature: Float = 0.0           // -1 cool to +1 warm
    @Published var tint: Float = 0.0                  // -1 green to +1 magenta
    
    // MARK: Color Wheels (RGB multipliers)
    @Published var shadowsR: Float = 1.0
    @Published var shadowsG: Float = 1.0
    @Published var shadowsB: Float = 1.0
    @Published var midtonesR: Float = 1.0
    @Published var midtonesG: Float = 1.0
    @Published var midtonesB: Float = 1.0
    @Published var highlightsR: Float = 1.0
    @Published var highlightsG: Float = 1.0
    @Published var highlightsB: Float = 1.0
    
    // MARK: Tone Mapping
    @Published var toneMapMode: ToneMapMode = .none
    
    // MARK: Film Grain
    @Published var grainEnabled: Bool = false
    @Published var grainIntensity: Float = 0.15       // 0-0.5
    @Published var grainSize: Float = 1.0             // 0.5-3
    @Published var grainStyle: GrainStyle = .fine
    
    // MARK: Dust & Scratches
    @Published var dustEnabled: Bool = false
    @Published var dustIntensity: Float = 0.3         // 0-1
    @Published var scratchesEnabled: Bool = false
    @Published var scratchIntensity: Float = 0.2      // 0-1
    
    // MARK: Light Leaks
    @Published var lightLeaksEnabled: Bool = false
    @Published var lightLeakIntensity: Float = 0.3    // 0-1
    @Published var lightLeakStyle: LightLeakStyle = .warm
    @Published var lightLeakPositionX: Float = 0.2    // 0-1
    @Published var lightLeakPositionY: Float = 0.3    // 0-1
    @Published var lightLeakSize: Float = 0.5         // 0-1
    
    // MARK: Vignette
    @Published var vignetteEnabled: Bool = false
    @Published var vignetteIntensity: Float = 0.3     // 0-1
    @Published var vignetteSoftness: Float = 0.5      // 0-1
    @Published var vignetteRoundness: Float = 1.0     // 0 rect to 1 circle
    
    // MARK: Chromatic Aberration
    @Published var chromaticAberrationEnabled: Bool = false
    @Published var chromaticAberrationIntensity: Float = 0.5  // 0-2
    
    // MARK: Channel Mixer
    @Published var channelMixerEnabled: Bool = false
    @Published var redInRed: Float = 1.0
    @Published var greenInRed: Float = 0.0
    @Published var blueInRed: Float = 0.0
    @Published var redInGreen: Float = 0.0
    @Published var greenInGreen: Float = 1.0
    @Published var blueInGreen: Float = 0.0
    @Published var redInBlue: Float = 0.0
    @Published var greenInBlue: Float = 0.0
    @Published var blueInBlue: Float = 1.0
    
    // MARK: Echo/Ghost (Double Vision)
    @Published var echoEnabled: Bool = false
    @Published var echoCount: Int = 3                 // 2-8 copies
    @Published var echoDistance: Float = 0.03         // 0-0.15 normalized offset
    @Published var echoAngle: Float = 0.0             // Direction in radians
    @Published var echoDecay: Float = 0.5             // 0-1, opacity falloff per echo
    @Published var echoColorShift: Bool = false       // RGB separation between echoes
    @Published var echoColorShiftAmount: Float = 0.3  // 0-1
    
    // MARK: Time (for animated effects)
    var time: Float = 0.0
    
    // MARK: User Presets
    @Published var userPresets: [String] = []
    @Published var selectedUserPreset: String? = nil
    
    private let userPresetsKey = "PhotoEffects_UserPresets"
    private let presetDataPrefix = "PhotoEffects_Preset_"
    
    // MARK: Methods
    
    init() {
        loadUserPresetsList()
    }
    
    func loadImage(from url: URL) {
        guard let image = NSImage(contentsOf: url) else { return }
        self.originalImage = image
        self.imageURL = url
        self.zoomLevel = 1.0
        self.panOffset = .zero
    }
    
    func resetToDefaults() {
        blurMode = .off
        blurIntensity = 0.0
        motionBlurAngle = 0.0
        radialBlurCenterX = 0.5
        radialBlurCenterY = 0.5
        
        bloomEnabled = false
        bloomIntensity = 0.5
        bloomThreshold = 0.8
        bloomRadius = 1.0
        bloomSoftKnee = 0.5
        
        halationEnabled = false
        halationIntensity = 0.3
        halationRadius = 0.5
        halationColorR = 1.0
        halationColorG = 0.3
        halationColorB = 0.2
        
        exposure = 0.0
        contrast = 1.0
        saturation = 1.0
        temperature = 0.0
        tint = 0.0
        
        shadowsR = 1.0; shadowsG = 1.0; shadowsB = 1.0
        midtonesR = 1.0; midtonesG = 1.0; midtonesB = 1.0
        highlightsR = 1.0; highlightsG = 1.0; highlightsB = 1.0
        
        toneMapMode = .none
        
        grainEnabled = false
        grainIntensity = 0.15
        grainSize = 1.0
        grainStyle = .fine
        
        dustEnabled = false
        dustIntensity = 0.3
        scratchesEnabled = false
        scratchIntensity = 0.2
        
        lightLeaksEnabled = false
        lightLeakIntensity = 0.3
        lightLeakStyle = .warm
        lightLeakPositionX = 0.2
        lightLeakPositionY = 0.3
        lightLeakSize = 0.5
        
        vignetteEnabled = false
        vignetteIntensity = 0.3
        vignetteSoftness = 0.5
        vignetteRoundness = 1.0
        
        chromaticAberrationEnabled = false
        chromaticAberrationIntensity = 0.5
        
        channelMixerEnabled = false
        redInRed = 1.0; greenInRed = 0.0; blueInRed = 0.0
        redInGreen = 0.0; greenInGreen = 1.0; blueInGreen = 0.0
        redInBlue = 0.0; greenInBlue = 0.0; blueInBlue = 1.0
        
        echoEnabled = false
        echoCount = 3
        echoDistance = 0.03
        echoAngle = 0.0
        echoDecay = 0.5
        echoColorShift = false
        echoColorShiftAmount = 0.3
        
        currentPreset = .none
    }
    
    // MARK: - User Presets
    
    private func loadUserPresetsList() {
        userPresets = UserDefaults.standard.stringArray(forKey: userPresetsKey) ?? []
    }
    
    func saveUserPreset(name: String) {
        let settings = encodeCurrentSettings()
        UserDefaults.standard.set(settings, forKey: presetDataPrefix + name)
        
        if !userPresets.contains(name) {
            userPresets.append(name)
            userPresets.sort()
            UserDefaults.standard.set(userPresets, forKey: userPresetsKey)
        }
    }
    
    func loadUserPreset(name: String) {
        guard let data = UserDefaults.standard.dictionary(forKey: presetDataPrefix + name) else { return }
        decodeSettings(from: data)
        selectedUserPreset = name
        currentPreset = .none
    }
    
    func deleteUserPreset(name: String) {
        UserDefaults.standard.removeObject(forKey: presetDataPrefix + name)
        userPresets.removeAll { $0 == name }
        UserDefaults.standard.set(userPresets, forKey: userPresetsKey)
        if selectedUserPreset == name {
            selectedUserPreset = nil
        }
    }
    
    func exportSettingsToFile() -> Data? {
        let settings = encodeCurrentSettings()
        return try? JSONSerialization.data(withJSONObject: settings, options: .prettyPrinted)
    }
    
    func importSettingsFromFile(_ data: Data) -> Bool {
        guard let settings = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return false
        }
        decodeSettings(from: settings)
        return true
    }
    
    private func encodeCurrentSettings() -> [String: Any] {
        return [
            "blurMode": blurMode.rawValue,
            "blurIntensity": blurIntensity,
            "motionBlurAngle": motionBlurAngle,
            "radialBlurCenterX": radialBlurCenterX,
            "radialBlurCenterY": radialBlurCenterY,
            
            "bloomEnabled": bloomEnabled,
            "bloomIntensity": bloomIntensity,
            "bloomThreshold": bloomThreshold,
            "bloomRadius": bloomRadius,
            "bloomSoftKnee": bloomSoftKnee,
            
            "halationEnabled": halationEnabled,
            "halationIntensity": halationIntensity,
            "halationRadius": halationRadius,
            "halationColorR": halationColorR,
            "halationColorG": halationColorG,
            "halationColorB": halationColorB,
            
            "exposure": exposure,
            "contrast": contrast,
            "saturation": saturation,
            "temperature": temperature,
            "tint": tint,
            
            "shadowsR": shadowsR, "shadowsG": shadowsG, "shadowsB": shadowsB,
            "midtonesR": midtonesR, "midtonesG": midtonesG, "midtonesB": midtonesB,
            "highlightsR": highlightsR, "highlightsG": highlightsG, "highlightsB": highlightsB,
            
            "toneMapMode": toneMapMode.rawValue,
            
            "grainEnabled": grainEnabled,
            "grainIntensity": grainIntensity,
            "grainSize": grainSize,
            "grainStyle": grainStyle.rawValue,
            
            "dustEnabled": dustEnabled,
            "dustIntensity": dustIntensity,
            "scratchesEnabled": scratchesEnabled,
            "scratchIntensity": scratchIntensity,
            
            "lightLeaksEnabled": lightLeaksEnabled,
            "lightLeakIntensity": lightLeakIntensity,
            "lightLeakStyle": lightLeakStyle.rawValue,
            "lightLeakPositionX": lightLeakPositionX,
            "lightLeakPositionY": lightLeakPositionY,
            "lightLeakSize": lightLeakSize,
            
            "vignetteEnabled": vignetteEnabled,
            "vignetteIntensity": vignetteIntensity,
            "vignetteSoftness": vignetteSoftness,
            "vignetteRoundness": vignetteRoundness,
            
            "chromaticAberrationEnabled": chromaticAberrationEnabled,
            "chromaticAberrationIntensity": chromaticAberrationIntensity,
            
            "channelMixerEnabled": channelMixerEnabled,
            "redInRed": redInRed, "greenInRed": greenInRed, "blueInRed": blueInRed,
            "redInGreen": redInGreen, "greenInGreen": greenInGreen, "blueInGreen": blueInGreen,
            "redInBlue": redInBlue, "greenInBlue": greenInBlue, "blueInBlue": blueInBlue,
            
            "echoEnabled": echoEnabled,
            "echoCount": echoCount,
            "echoDistance": echoDistance,
            "echoAngle": echoAngle,
            "echoDecay": echoDecay,
            "echoColorShift": echoColorShift,
            "echoColorShiftAmount": echoColorShiftAmount
        ]
    }
    
    private func decodeSettings(from data: [String: Any]) {
        if let v = data["blurMode"] as? String { blurMode = BlurMode(rawValue: v) ?? .off }
        if let v = data["blurIntensity"] as? Float { blurIntensity = v }
        if let v = data["motionBlurAngle"] as? Float { motionBlurAngle = v }
        if let v = data["radialBlurCenterX"] as? Float { radialBlurCenterX = v }
        if let v = data["radialBlurCenterY"] as? Float { radialBlurCenterY = v }
        
        if let v = data["bloomEnabled"] as? Bool { bloomEnabled = v }
        if let v = data["bloomIntensity"] as? Float { bloomIntensity = v }
        if let v = data["bloomThreshold"] as? Float { bloomThreshold = v }
        if let v = data["bloomRadius"] as? Float { bloomRadius = v }
        if let v = data["bloomSoftKnee"] as? Float { bloomSoftKnee = v }
        
        if let v = data["halationEnabled"] as? Bool { halationEnabled = v }
        if let v = data["halationIntensity"] as? Float { halationIntensity = v }
        if let v = data["halationRadius"] as? Float { halationRadius = v }
        if let v = data["halationColorR"] as? Float { halationColorR = v }
        if let v = data["halationColorG"] as? Float { halationColorG = v }
        if let v = data["halationColorB"] as? Float { halationColorB = v }
        
        if let v = data["exposure"] as? Float { exposure = v }
        if let v = data["contrast"] as? Float { contrast = v }
        if let v = data["saturation"] as? Float { saturation = v }
        if let v = data["temperature"] as? Float { temperature = v }
        if let v = data["tint"] as? Float { tint = v }
        
        if let v = data["shadowsR"] as? Float { shadowsR = v }
        if let v = data["shadowsG"] as? Float { shadowsG = v }
        if let v = data["shadowsB"] as? Float { shadowsB = v }
        if let v = data["midtonesR"] as? Float { midtonesR = v }
        if let v = data["midtonesG"] as? Float { midtonesG = v }
        if let v = data["midtonesB"] as? Float { midtonesB = v }
        if let v = data["highlightsR"] as? Float { highlightsR = v }
        if let v = data["highlightsG"] as? Float { highlightsG = v }
        if let v = data["highlightsB"] as? Float { highlightsB = v }
        
        if let v = data["toneMapMode"] as? String { toneMapMode = ToneMapMode(rawValue: v) ?? .none }
        
        if let v = data["grainEnabled"] as? Bool { grainEnabled = v }
        if let v = data["grainIntensity"] as? Float { grainIntensity = v }
        if let v = data["grainSize"] as? Float { grainSize = v }
        if let v = data["grainStyle"] as? String { grainStyle = GrainStyle(rawValue: v) ?? .fine }
        
        if let v = data["dustEnabled"] as? Bool { dustEnabled = v }
        if let v = data["dustIntensity"] as? Float { dustIntensity = v }
        if let v = data["scratchesEnabled"] as? Bool { scratchesEnabled = v }
        if let v = data["scratchIntensity"] as? Float { scratchIntensity = v }
        
        if let v = data["lightLeaksEnabled"] as? Bool { lightLeaksEnabled = v }
        if let v = data["lightLeakIntensity"] as? Float { lightLeakIntensity = v }
        if let v = data["lightLeakStyle"] as? String { lightLeakStyle = LightLeakStyle(rawValue: v) ?? .warm }
        if let v = data["lightLeakPositionX"] as? Float { lightLeakPositionX = v }
        if let v = data["lightLeakPositionY"] as? Float { lightLeakPositionY = v }
        if let v = data["lightLeakSize"] as? Float { lightLeakSize = v }
        
        if let v = data["vignetteEnabled"] as? Bool { vignetteEnabled = v }
        if let v = data["vignetteIntensity"] as? Float { vignetteIntensity = v }
        if let v = data["vignetteSoftness"] as? Float { vignetteSoftness = v }
        if let v = data["vignetteRoundness"] as? Float { vignetteRoundness = v }
        
        if let v = data["chromaticAberrationEnabled"] as? Bool { chromaticAberrationEnabled = v }
        if let v = data["chromaticAberrationIntensity"] as? Float { chromaticAberrationIntensity = v }
        
        if let v = data["channelMixerEnabled"] as? Bool { channelMixerEnabled = v }
        if let v = data["redInRed"] as? Float { redInRed = v }
        if let v = data["greenInRed"] as? Float { greenInRed = v }
        if let v = data["blueInRed"] as? Float { blueInRed = v }
        if let v = data["redInGreen"] as? Float { redInGreen = v }
        if let v = data["greenInGreen"] as? Float { greenInGreen = v }
        if let v = data["blueInGreen"] as? Float { blueInGreen = v }
        if let v = data["redInBlue"] as? Float { redInBlue = v }
        if let v = data["greenInBlue"] as? Float { greenInBlue = v }
        if let v = data["blueInBlue"] as? Float { blueInBlue = v }
        
        if let v = data["echoEnabled"] as? Bool { echoEnabled = v }
        if let v = data["echoCount"] as? Int { echoCount = v }
        if let v = data["echoDistance"] as? Float { echoDistance = v }
        if let v = data["echoAngle"] as? Float { echoAngle = v }
        if let v = data["echoDecay"] as? Float { echoDecay = v }
        if let v = data["echoColorShift"] as? Bool { echoColorShift = v }
        if let v = data["echoColorShiftAmount"] as? Float { echoColorShiftAmount = v }
    }
    
    func applyPreset(_ preset: EffectPreset) {
        // First reset everything
        resetToDefaults()
        
        switch preset {
        case .none:
            break
            
        case .cinematic:
            bloomEnabled = true
            bloomIntensity = 0.3
            bloomThreshold = 0.85
            exposure = -0.1
            contrast = 1.1
            saturation = 0.95
            temperature = 0.05
            shadowsR = 0.95; shadowsG = 1.0; shadowsB = 1.05
            highlightsR = 1.02; highlightsG = 1.0; highlightsB = 0.98
            toneMapMode = .aces
            vignetteEnabled = true
            vignetteIntensity = 0.25
            grainEnabled = true
            grainIntensity = 0.05
            
        case .vintage:
            exposure = -0.15
            contrast = 1.15
            saturation = 0.8
            temperature = 0.1
            shadowsR = 1.05; shadowsG = 1.0; shadowsB = 0.95
            midtonesR = 1.02; midtonesG = 0.98; midtonesB = 0.95
            highlightsR = 1.0; highlightsG = 0.95; highlightsB = 0.85
            toneMapMode = .filmic
            vignetteEnabled = true
            vignetteIntensity = 0.4
            vignetteSoftness = 0.4
            grainEnabled = true
            grainIntensity = 0.12
            grainSize = 1.5
            grainStyle = .coarse
            
        case .dreamy:
            bloomEnabled = true
            bloomIntensity = 0.6
            bloomThreshold = 0.6
            bloomRadius = 1.5
            bloomSoftKnee = 0.7
            halationEnabled = true
            halationIntensity = 0.2
            exposure = 0.1
            contrast = 0.9
            saturation = 0.9
            temperature = 0.05
            toneMapMode = .reinhard
            vignetteEnabled = true
            vignetteIntensity = 0.15
            vignetteSoftness = 0.7
            
        case .neon:
            bloomEnabled = true
            bloomIntensity = 0.8
            bloomThreshold = 0.7
            bloomRadius = 1.2
            exposure = 0.0
            contrast = 1.2
            saturation = 1.3
            toneMapMode = .aces
            chromaticAberrationEnabled = true
            chromaticAberrationIntensity = 0.3
            vignetteEnabled = true
            vignetteIntensity = 0.3
            
        case .hdr:
            bloomEnabled = true
            bloomIntensity = 0.4
            bloomThreshold = 0.9
            exposure = 0.0
            contrast = 1.25
            saturation = 1.15
            shadowsR = 1.1; shadowsG = 1.1; shadowsB = 1.1
            toneMapMode = .aces
            vignetteEnabled = true
            vignetteIntensity = 0.1
            
        case .bleachBypass:
            exposure = -0.1
            contrast = 1.4
            saturation = 0.5
            shadowsR = 0.9; shadowsG = 0.95; shadowsB = 1.0
            highlightsR = 1.1; highlightsG = 1.05; highlightsB = 1.0
            toneMapMode = .filmic
            grainEnabled = true
            grainIntensity = 0.08
            
        case .crossProcess:
            contrast = 1.2
            saturation = 1.1
            shadowsR = 0.9; shadowsG = 1.0; shadowsB = 1.2
            midtonesR = 1.0; midtonesG = 1.05; midtonesB = 0.95
            highlightsR = 1.1; highlightsG = 1.0; highlightsB = 0.85
            toneMapMode = .aces
            vignetteEnabled = true
            vignetteIntensity = 0.2
            
        case .psychedelic:
            bloomEnabled = true
            bloomIntensity = 0.5
            bloomThreshold = 0.5
            bloomRadius = 1.8
            blurMode = .radial
            blurIntensity = 0.15
            halationEnabled = true
            halationIntensity = 0.4
            halationColorR = 1.0
            halationColorG = 0.5
            halationColorB = 0.8
            saturation = 1.5
            contrast = 1.1
            chromaticAberrationEnabled = true
            chromaticAberrationIntensity = 0.8
            lightLeaksEnabled = true
            lightLeakIntensity = 0.3
            lightLeakStyle = .rainbow
            
        case .lofi:
            exposure = -0.2
            contrast = 1.3
            saturation = 0.7
            temperature = 0.15
            shadowsR = 1.1; shadowsG = 1.0; shadowsB = 0.9
            toneMapMode = .filmic
            vignetteEnabled = true
            vignetteIntensity = 0.5
            vignetteSoftness = 0.3
            grainEnabled = true
            grainIntensity = 0.2
            grainSize = 2.0
            grainStyle = .coarse
            dustEnabled = true
            dustIntensity = 0.2
            scratchesEnabled = true
            scratchIntensity = 0.15
            lightLeaksEnabled = true
            lightLeakIntensity = 0.2
            lightLeakStyle = .warm
        }
    }
}

// MARK: - GPU Uniform Structure

struct PostProcessUniforms {
    // Blur
    var blurMode: Int32
    var blurIntensity: Float
    var motionBlurAngle: Float
    var radialBlurCenterX: Float
    var radialBlurCenterY: Float
    var _pad0: Float = 0
    var _pad1: Float = 0
    var _pad2: Float = 0
    
    // Bloom
    var bloomIntensity: Float
    var bloomThreshold: Float
    var bloomSoftKnee: Float
    var bloomRadius: Float
    
    // Halation
    var halationEnabled: Int32
    var halationIntensity: Float
    var halationRadius: Float
    var _pad3: Float = 0
    var halationColor: SIMD3<Float>
    var _pad4: Float = 0
    
    // Color grading
    var exposure: Float
    var contrast: Float
    var saturation: Float
    var temperature: Float
    var tint: Float
    var toneMapMode: Int32
    var _pad5: Float = 0
    var _pad6: Float = 0
    
    // Color wheels
    var shadows: SIMD3<Float>
    var _pad7: Float = 0
    var midtones: SIMD3<Float>
    var _pad8: Float = 0
    var highlights: SIMD3<Float>
    var _pad9: Float = 0
    
    // Vignette
    var vignetteEnabled: Int32
    var vignetteIntensity: Float
    var vignetteSoftness: Float
    var vignetteRoundness: Float
    
    // Chromatic aberration
    var chromaticAberrationEnabled: Int32
    var chromaticAberrationIntensity: Float
    var _pad10: Float = 0
    var _pad11: Float = 0
    
    // Grain
    var grainEnabled: Int32
    var grainIntensity: Float
    var grainSize: Float
    var grainStyle: Int32
    
    // Dust & Scratches
    var dustEnabled: Int32
    var dustIntensity: Float
    var scratchesEnabled: Int32
    var scratchIntensity: Float
    
    // Light Leaks
    var lightLeaksEnabled: Int32
    var lightLeakIntensity: Float
    var lightLeakStyle: Int32
    var lightLeakSize: Float
    var lightLeakPositionX: Float
    var lightLeakPositionY: Float
    var _pad12: Float = 0
    var _pad13: Float = 0
    
    // Channel mixer
    var channelMixerEnabled: Int32
    var _pad14: Float = 0
    var _pad15: Float = 0
    var _pad16: Float = 0
    var channelMixerR: SIMD3<Float>  // How much R,G,B contribute to Red output
    var _pad17: Float = 0
    var channelMixerG: SIMD3<Float>  // How much R,G,B contribute to Green output
    var _pad18: Float = 0
    var channelMixerB: SIMD3<Float>  // How much R,G,B contribute to Blue output
    var _pad19: Float = 0
    
    // Echo/Ghost effect
    var echoEnabled: Int32
    var echoCount: Int32
    var echoDistance: Float
    var echoAngle: Float
    var echoDecay: Float
    var echoColorShift: Int32
    var echoColorShiftAmount: Float
    var _pad21: Float = 0
    
    // Time and screen info
    var time: Float
    var screenWidth: Float
    var screenHeight: Float
    var _pad20: Float = 0
}

// MARK: - Image Preview View (Main Window Content)

struct ImagePreviewView: View {
    @ObservedObject var appState: AppState
    @Environment(\.openWindow) private var openWindow
    @State private var isDragging = false
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Background
                Color(white: 0.1)
                    .ignoresSafeArea()
                
                // Checkerboard pattern for transparency
                CheckerboardBackground()
                    .ignoresSafeArea()
                
                if let _ = appState.originalImage {
                    // Metal rendered view
                    MetalImageView(appState: appState)
                        .aspectRatio(contentMode: .fit)
                } else {
                    // Drop zone
                    VStack(spacing: 20) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 64))
                            .foregroundColor(.gray)
                        
                        Text("Drop an image here")
                            .font(.title2)
                            .foregroundColor(.gray)
                        
                        Text("or")
                            .foregroundColor(.gray.opacity(0.6))
                        
                        Button("Choose File...") {
                            openFilePicker()
                        }
                        .buttonStyle(.bordered)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 20)
                            .strokeBorder(style: StrokeStyle(lineWidth: 3, dash: [10]))
                            .foregroundColor(isDragging ? .blue : .gray.opacity(0.5))
                            .padding(40)
                    )
                }
                
                // UI Overlay
                VStack {
                    HStack {
                        if appState.originalImage != nil {
                            // Before/After toggle
                            Button(action: { appState.showBeforeAfter.toggle() }) {
                                Image(systemName: appState.showBeforeAfter ? "eye.slash" : "eye")
                                    .font(.title2)
                                    .foregroundColor(.white)
                                    .padding(10)
                                    .background(Color.black.opacity(0.6))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .help(appState.showBeforeAfter ? "Show edited" : "Show original")
                        }
                        
                        Spacer()
                        
                        Button(action: { openWindow(id: "controls") }) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.title2)
                                .foregroundColor(.white)
                                .padding(10)
                                .background(Color.black.opacity(0.6))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding()
                    
                    Spacer()
                    
                    if appState.originalImage != nil {
                        HStack {
                            Text(appState.showBeforeAfter ? "Original" : "Edited")
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.6))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.black.opacity(0.4))
                                .cornerRadius(4)
                            
                            Spacer()
                            
                            Text("Space: toggle before/after")
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.4))
                        }
                        .padding()
                    }
                }
            }
            .onDrop(of: [.fileURL, .image], isTargeted: $isDragging) { providers in
                handleDrop(providers: providers)
            }
        }
        .onKeyPress(.space) {
            if appState.originalImage != nil {
                appState.showBeforeAfter.toggle()
            }
            return .handled
        }
    }
    
    private func openFilePicker() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .png, .jpeg, .tiff, .heic]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        
        if panel.runModal() == .OK, let url = panel.url {
            appState.loadImage(from: url)
        }
    }
    
    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, error in
                if let data = item as? Data,
                   let url = URL(dataRepresentation: data, relativeTo: nil) {
                    DispatchQueue.main.async {
                        appState.loadImage(from: url)
                    }
                }
            }
            return true
        }
        
        return false
    }
}

// MARK: - Checkerboard Background

struct CheckerboardBackground: View {
    let squareSize: CGFloat = 10
    
    var body: some View {
        Canvas { context, size in
            let rows = Int(ceil(size.height / squareSize))
            let cols = Int(ceil(size.width / squareSize))
            
            for row in 0..<rows {
                for col in 0..<cols {
                    let isLight = (row + col) % 2 == 0
                    let rect = CGRect(
                        x: CGFloat(col) * squareSize,
                        y: CGFloat(row) * squareSize,
                        width: squareSize,
                        height: squareSize
                    )
                    context.fill(
                        Path(rect),
                        with: .color(isLight ? Color(white: 0.15) : Color(white: 0.12))
                    )
                }
            }
        }
    }
}

// MARK: - Placeholder Metal View (will be implemented in ImageRenderer.swift)

struct MetalImageView: NSViewRepresentable {
    typealias NSViewType = MTKView
    
    @ObservedObject var appState: AppState
    
    func makeNSView(context: Context) -> MTKView {
        let mtkView = MTKView()
        mtkView.device = MTLCreateSystemDefaultDevice()
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.clearColor = MTLClearColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1.0)
        mtkView.delegate = context.coordinator
        mtkView.enableSetNeedsDisplay = false
        mtkView.isPaused = false
        mtkView.preferredFramesPerSecond = 60
        
        context.coordinator.setup(mtkView: mtkView, appState: appState)
        
        return mtkView
    }
    
    func updateNSView(_ nsView: MTKView, context: Context) {
        context.coordinator.appState = appState
    }
    
    func makeCoordinator() -> ImageRenderer {
        ImageRenderer()
    }
}
