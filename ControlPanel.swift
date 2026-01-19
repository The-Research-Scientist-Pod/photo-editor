//
//  ControlPanel.swift
//  PhotoEffects
//
//  UI controls for all post-processing effects
//

import SwiftUI

// MARK: - Main Control Panel

struct ControlPanel: View {
    @ObservedObject var appState: AppState
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                // Header
                headerSection
                
                Divider().background(Color.gray.opacity(0.3))
                
                // Image controls
                imageSection
                
                Divider().background(Color.gray.opacity(0.3))
                
                // Presets
                presetSection
                
                Divider().background(Color.gray.opacity(0.3))
                
                // Blur
                blurSection
                
                Divider().background(Color.gray.opacity(0.3))
                
                // Bloom & Halation
                bloomSection
                
                Divider().background(Color.gray.opacity(0.3))
                
                // Color grading
                colorSection
                
                Divider().background(Color.gray.opacity(0.3))
                
                // Color wheels
                colorWheelsSection
                
                Divider().background(Color.gray.opacity(0.3))
                
                // Tone mapping
                toneMappingSection
                
                Divider().background(Color.gray.opacity(0.3))
                
                // Film effects
                filmSection
                
                Divider().background(Color.gray.opacity(0.3))
                
                // Light leaks
                lightLeaksSection
                
                Divider().background(Color.gray.opacity(0.3))
                
                // Vignette
                vignetteSection
                
                Divider().background(Color.gray.opacity(0.3))
                
                // Chromatic aberration
                chromaticAberrationSection
                
                Divider().background(Color.gray.opacity(0.3))
                
                // Channel mixer
                channelMixerSection
                
                Divider().background(Color.gray.opacity(0.3))
                
                // Echo/Ghost effect
                echoSection
                
                Divider().background(Color.gray.opacity(0.3))
                
                // User presets
                userPresetsSection
                
                Spacer(minLength: 20)
            }
            .padding()
        }
        .background(Color(NSColor.windowBackgroundColor))
    }
    
    // MARK: - Header
    
    private var headerSection: some View {
        HStack {
            Text("Photo Effects")
                .font(.title2)
                .fontWeight(.semibold)
            
            Spacer()
            
            Button(action: { appState.resetToDefaults() }) {
                Image(systemName: "arrow.counterclockwise")
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .help("Reset all effects")
        }
    }
    
    // MARK: - Image Section
    
    private var imageSection: some View {
        CollapsibleSection(title: "Image", icon: "photo") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Button("Load Image...") {
                        openFilePicker()
                    }
                    
                    Spacer()
                    
                    if appState.originalImage != nil {
                        Button("Export...") {
                            exportImage()
                        }
                    }
                }
                
                if let url = appState.imageURL {
                    Text(url.lastPathComponent)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                
                if appState.originalImage != nil {
                    Toggle("Show Original (Space)", isOn: $appState.showBeforeAfter)
                        .toggleStyle(.checkbox)
                }
            }
        }
    }
    
    // MARK: - Preset Section
    
    private var presetSection: some View {
        CollapsibleSection(title: "Presets", icon: "wand.and.stars") {
            VStack(alignment: .leading, spacing: 10) {
                Picker("Preset", selection: $appState.currentPreset) {
                    ForEach(EffectPreset.allCases) { preset in
                        Text(preset.rawValue).tag(preset)
                    }
                }
                .pickerStyle(.menu)
            }
        }
    }
    
    // MARK: - Blur Section
    
    private var blurSection: some View {
        CollapsibleSection(title: "Blur", icon: "drop.halffull") {
            VStack(alignment: .leading, spacing: 10) {
                Picker("Mode", selection: $appState.blurMode) {
                    ForEach(BlurMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                
                if appState.blurMode != .off {
                    LabeledSlider(label: "Intensity", value: $appState.blurIntensity, range: 0...1)
                    
                    if appState.blurMode == .motion {
                        LabeledSlider(label: "Angle", value: $appState.motionBlurAngle, range: 0...Float.pi * 2, format: "%.1f rad")
                    }
                    
                    if appState.blurMode == .radial {
                        LabeledSlider(label: "Center X", value: $appState.radialBlurCenterX, range: 0...1)
                        LabeledSlider(label: "Center Y", value: $appState.radialBlurCenterY, range: 0...1)
                    }
                }
            }
        }
    }
    
    // MARK: - Bloom Section
    
    private var bloomSection: some View {
        CollapsibleSection(title: "Bloom & Halation", icon: "sparkles") {
            VStack(alignment: .leading, spacing: 10) {
                // Bloom
                Toggle("Bloom", isOn: $appState.bloomEnabled)
                    .toggleStyle(.checkbox)
                
                if appState.bloomEnabled {
                    Group {
                        LabeledSlider(label: "Intensity", value: $appState.bloomIntensity, range: 0...3)
                        LabeledSlider(label: "Threshold", value: $appState.bloomThreshold, range: 0...1)
                        LabeledSlider(label: "Radius", value: $appState.bloomRadius, range: 0.5...2)
                        LabeledSlider(label: "Soft Knee", value: $appState.bloomSoftKnee, range: 0...1)
                    }
                    .padding(.leading, 16)
                }
                
                Divider()
                
                // Halation
                Toggle("Halation", isOn: $appState.halationEnabled)
                    .toggleStyle(.checkbox)
                
                if appState.halationEnabled {
                    Group {
                        LabeledSlider(label: "Intensity", value: $appState.halationIntensity, range: 0...1)
                        LabeledSlider(label: "Radius", value: $appState.halationRadius, range: 0...1)
                        
                        HStack {
                            Text("Tint")
                                .foregroundColor(.secondary)
                            Spacer()
                            ColorPicker("", selection: halationColorBinding)
                                .labelsHidden()
                        }
                    }
                    .padding(.leading, 16)
                }
            }
        }
    }
    
    private var halationColorBinding: Binding<Color> {
        Binding(
            get: {
                Color(red: Double(appState.halationColorR),
                      green: Double(appState.halationColorG),
                      blue: Double(appState.halationColorB))
            },
            set: { newColor in
                if let components = NSColor(newColor).cgColor.components {
                    appState.halationColorR = Float(components[0])
                    appState.halationColorG = Float(components[1])
                    appState.halationColorB = Float(components[2])
                }
            }
        )
    }
    
    // MARK: - Color Section
    
    private var colorSection: some View {
        CollapsibleSection(title: "Color", icon: "paintpalette") {
            VStack(alignment: .leading, spacing: 10) {
                LabeledSlider(label: "Exposure", value: $appState.exposure, range: -3...3, format: "%+.1f")
                LabeledSlider(label: "Contrast", value: $appState.contrast, range: 0.5...2)
                LabeledSlider(label: "Saturation", value: $appState.saturation, range: 0...2)
                LabeledSlider(label: "Temperature", value: $appState.temperature, range: -1...1, format: "%+.2f")
                LabeledSlider(label: "Tint", value: $appState.tint, range: -1...1, format: "%+.2f")
            }
        }
    }
    
    // MARK: - Color Wheels Section
    
    private var colorWheelsSection: some View {
        CollapsibleSection(title: "Color Wheels", icon: "circle.lefthalf.filled") {
            VStack(alignment: .leading, spacing: 12) {
                // Shadows
                Text("Shadows")
                    .font(.caption)
                    .foregroundColor(.secondary)
                HStack(spacing: 8) {
                    ColorChannelSlider(label: "R", value: $appState.shadowsR, color: .red)
                    ColorChannelSlider(label: "G", value: $appState.shadowsG, color: .green)
                    ColorChannelSlider(label: "B", value: $appState.shadowsB, color: .blue)
                }
                
                // Midtones
                Text("Midtones")
                    .font(.caption)
                    .foregroundColor(.secondary)
                HStack(spacing: 8) {
                    ColorChannelSlider(label: "R", value: $appState.midtonesR, color: .red)
                    ColorChannelSlider(label: "G", value: $appState.midtonesG, color: .green)
                    ColorChannelSlider(label: "B", value: $appState.midtonesB, color: .blue)
                }
                
                // Highlights
                Text("Highlights")
                    .font(.caption)
                    .foregroundColor(.secondary)
                HStack(spacing: 8) {
                    ColorChannelSlider(label: "R", value: $appState.highlightsR, color: .red)
                    ColorChannelSlider(label: "G", value: $appState.highlightsG, color: .green)
                    ColorChannelSlider(label: "B", value: $appState.highlightsB, color: .blue)
                }
                
                Button("Reset Wheels") {
                    appState.shadowsR = 1; appState.shadowsG = 1; appState.shadowsB = 1
                    appState.midtonesR = 1; appState.midtonesG = 1; appState.midtonesB = 1
                    appState.highlightsR = 1; appState.highlightsG = 1; appState.highlightsB = 1
                }
                .font(.caption)
            }
        }
    }
    
    // MARK: - Tone Mapping Section
    
    private var toneMappingSection: some View {
        CollapsibleSection(title: "Tone Mapping", icon: "slider.horizontal.below.rectangle") {
            VStack(alignment: .leading, spacing: 10) {
                Picker("Mode", selection: $appState.toneMapMode) {
                    ForEach(ToneMapMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                
                Text(toneMapDescription)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }
    
    private var toneMapDescription: String {
        switch appState.toneMapMode {
        case .none: return "No tone mapping applied"
        case .reinhard: return "Soft compression, good for natural look"
        case .aces: return "Film-industry standard, cinematic look"
        case .filmic: return "Uncharted 2 style, high contrast"
        }
    }
    
    // MARK: - Film Section
    
    private var filmSection: some View {
        CollapsibleSection(title: "Film", icon: "film") {
            VStack(alignment: .leading, spacing: 10) {
                // Grain
                Toggle("Film Grain", isOn: $appState.grainEnabled)
                    .toggleStyle(.checkbox)
                
                if appState.grainEnabled {
                    Group {
                        LabeledSlider(label: "Intensity", value: $appState.grainIntensity, range: 0...0.5)
                        LabeledSlider(label: "Size", value: $appState.grainSize, range: 0.5...3)
                        
                        Picker("Style", selection: $appState.grainStyle) {
                            ForEach(GrainStyle.allCases) { style in
                                Text(style.rawValue).tag(style)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    .padding(.leading, 16)
                }
                
                Divider()
                
                // Dust
                Toggle("Dust", isOn: $appState.dustEnabled)
                    .toggleStyle(.checkbox)
                
                if appState.dustEnabled {
                    LabeledSlider(label: "Intensity", value: $appState.dustIntensity, range: 0...1)
                        .padding(.leading, 16)
                }
                
                // Scratches
                Toggle("Scratches", isOn: $appState.scratchesEnabled)
                    .toggleStyle(.checkbox)
                
                if appState.scratchesEnabled {
                    LabeledSlider(label: "Intensity", value: $appState.scratchIntensity, range: 0...1)
                        .padding(.leading, 16)
                }
            }
        }
    }
    
    // MARK: - Light Leaks Section
    
    private var lightLeaksSection: some View {
        CollapsibleSection(title: "Light Leaks", icon: "sun.max") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Enabled", isOn: $appState.lightLeaksEnabled)
                    .toggleStyle(.checkbox)
                
                if appState.lightLeaksEnabled {
                    LabeledSlider(label: "Intensity", value: $appState.lightLeakIntensity, range: 0...1)
                    LabeledSlider(label: "Size", value: $appState.lightLeakSize, range: 0.1...1)
                    LabeledSlider(label: "Position X", value: $appState.lightLeakPositionX, range: 0...1)
                    LabeledSlider(label: "Position Y", value: $appState.lightLeakPositionY, range: 0...1)
                    
                    Picker("Style", selection: $appState.lightLeakStyle) {
                        ForEach(LightLeakStyle.allCases) { style in
                            Text(style.rawValue).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
        }
    }
    
    // MARK: - Vignette Section
    
    private var vignetteSection: some View {
        CollapsibleSection(title: "Vignette", icon: "circle.dashed") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Enabled", isOn: $appState.vignetteEnabled)
                    .toggleStyle(.checkbox)
                
                if appState.vignetteEnabled {
                    LabeledSlider(label: "Intensity", value: $appState.vignetteIntensity, range: 0...1)
                    LabeledSlider(label: "Softness", value: $appState.vignetteSoftness, range: 0...1)
                    LabeledSlider(label: "Roundness", value: $appState.vignetteRoundness, range: 0...1)
                }
            }
        }
    }
    
    // MARK: - Chromatic Aberration Section
    
    private var chromaticAberrationSection: some View {
        CollapsibleSection(title: "Chromatic Aberration", icon: "rainbow") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Enabled", isOn: $appState.chromaticAberrationEnabled)
                    .toggleStyle(.checkbox)
                
                if appState.chromaticAberrationEnabled {
                    LabeledSlider(label: "Intensity", value: $appState.chromaticAberrationIntensity, range: 0...2)
                }
            }
        }
    }
    
    // MARK: - Channel Mixer Section
    
    private var channelMixerSection: some View {
        CollapsibleSection(title: "Channel Mixer", icon: "tuningfork") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Enabled", isOn: $appState.channelMixerEnabled)
                    .toggleStyle(.checkbox)
                
                if appState.channelMixerEnabled {
                    // Red output
                    Text("Red Output")
                        .font(.caption)
                        .foregroundColor(.red)
                    HStack(spacing: 8) {
                        MiniSlider(label: "R", value: $appState.redInRed)
                        MiniSlider(label: "G", value: $appState.greenInRed)
                        MiniSlider(label: "B", value: $appState.blueInRed)
                    }
                    
                    // Green output
                    Text("Green Output")
                        .font(.caption)
                        .foregroundColor(.green)
                    HStack(spacing: 8) {
                        MiniSlider(label: "R", value: $appState.redInGreen)
                        MiniSlider(label: "G", value: $appState.greenInGreen)
                        MiniSlider(label: "B", value: $appState.blueInGreen)
                    }
                    
                    // Blue output
                    Text("Blue Output")
                        .font(.caption)
                        .foregroundColor(.blue)
                    HStack(spacing: 8) {
                        MiniSlider(label: "R", value: $appState.redInBlue)
                        MiniSlider(label: "G", value: $appState.greenInBlue)
                        MiniSlider(label: "B", value: $appState.blueInBlue)
                    }
                    
                    Button("Reset Mixer") {
                        appState.redInRed = 1; appState.greenInRed = 0; appState.blueInRed = 0
                        appState.redInGreen = 0; appState.greenInGreen = 1; appState.blueInGreen = 0
                        appState.redInBlue = 0; appState.greenInBlue = 0; appState.blueInBlue = 1
                    }
                    .font(.caption)
                }
            }
        }
    }
    
    // MARK: - Echo/Ghost Section
    
    private var echoSection: some View {
        CollapsibleSection(title: "Echo / Ghost", icon: "square.stack.3d.up") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Enabled", isOn: $appState.echoEnabled)
                    .toggleStyle(.checkbox)
                
                if appState.echoEnabled {
                    HStack {
                        Text("Copies")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Spacer()
                        Picker("", selection: $appState.echoCount) {
                            ForEach(2...8, id: \.self) { count in
                                Text("\(count)").tag(count)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(width: 80)
                    }
                    
                    LabeledSlider(label: "Distance", value: $appState.echoDistance, range: 0...0.15)
                    LabeledSlider(label: "Angle", value: $appState.echoAngle, range: 0...Float.pi * 2, format: "%.1f rad")
                    LabeledSlider(label: "Decay", value: $appState.echoDecay, range: 0...1)
                    
                    Divider()
                    
                    Toggle("Color Shift", isOn: $appState.echoColorShift)
                        .toggleStyle(.checkbox)
                    
                    if appState.echoColorShift {
                        LabeledSlider(label: "Shift Amount", value: $appState.echoColorShiftAmount, range: 0...1)
                            .padding(.leading, 16)
                    }
                }
            }
        }
    }
    
    // MARK: - User Presets Section
    
    @State private var newPresetName: String = ""
    @State private var showingDeleteConfirm: Bool = false
    @State private var presetToDelete: String? = nil
    
    private var userPresetsSection: some View {
        CollapsibleSection(title: "User Presets", icon: "star") {
            VStack(alignment: .leading, spacing: 10) {
                // Save new preset
                HStack {
                    TextField("Preset name", text: $newPresetName)
                        .textFieldStyle(.roundedBorder)
                    
                    Button("Save") {
                        guard !newPresetName.isEmpty else { return }
                        appState.saveUserPreset(name: newPresetName)
                        newPresetName = ""
                    }
                    .disabled(newPresetName.isEmpty)
                }
                
                // Load saved presets
                if !appState.userPresets.isEmpty {
                    Divider()
                    
                    Text("Saved Presets")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    ForEach(appState.userPresets, id: \.self) { presetName in
                        HStack {
                            Button(presetName) {
                                appState.loadUserPreset(name: presetName)
                            }
                            .buttonStyle(.plain)
                            .foregroundColor(appState.selectedUserPreset == presetName ? .accentColor : .primary)
                            
                            Spacer()
                            
                            Button(action: {
                                presetToDelete = presetName
                                showingDeleteConfirm = true
                            }) {
                                Image(systemName: "trash")
                                    .foregroundColor(.red.opacity(0.7))
                                    .font(.caption)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 2)
                    }
                }
                
                Divider()
                
                // Import/Export
                HStack {
                    Button("Import...") {
                        importPresetFromFile()
                    }
                    
                    Spacer()
                    
                    Button("Export...") {
                        exportPresetToFile()
                    }
                }
                .font(.caption)
            }
        }
        .alert("Delete Preset?", isPresented: $showingDeleteConfirm) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                if let name = presetToDelete {
                    appState.deleteUserPreset(name: name)
                }
            }
        } message: {
            Text("Are you sure you want to delete '\(presetToDelete ?? "")'?")
        }
    }
    
    private func importPresetFromFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        
        if panel.runModal() == .OK, let url = panel.url {
            if let data = try? Data(contentsOf: url) {
                _ = appState.importSettingsFromFile(data)
            }
        }
    }
    
    private func exportPresetToFile() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "photo_effects_preset.json"
        
        if panel.runModal() == .OK, let url = panel.url {
            if let data = appState.exportSettingsToFile() {
                try? data.write(to: url)
            }
        }
    }
    
    // MARK: - Actions
    
    private func openFilePicker() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .png, .jpeg, .tiff, .heic]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        
        if panel.runModal() == .OK, let url = panel.url {
            appState.loadImage(from: url)
        }
    }
    
    private func exportImage() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "edited_image.png"
        
        if let originalURL = appState.imageURL {
            let originalName = originalURL.deletingPathExtension().lastPathComponent
            panel.nameFieldStringValue = "\(originalName)_edited.png"
        }
        
        if panel.runModal() == .OK, let url = panel.url {
            // Get the renderer from somewhere - this needs proper architecture
            // For now, we'll use NotificationCenter to communicate
            NotificationCenter.default.post(name: .exportImage, object: url)
        }
    }
}

// MARK: - Notification Names

extension Notification.Name {
    static let exportImage = Notification.Name("exportImage")
}

// MARK: - Collapsible Section

struct CollapsibleSection<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: () -> Content
    
    @State private var isExpanded: Bool = true
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: { withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() } }) {
                HStack {
                    Image(systemName: icon)
                        .foregroundColor(.accentColor)
                        .frame(width: 20)
                    
                    Text(title)
                        .fontWeight(.medium)
                    
                    Spacer()
                    
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .foregroundColor(.secondary)
                        .font(.caption)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            
            if isExpanded {
                content()
                    .padding(.leading, 4)
            }
        }
    }
}

// MARK: - Labeled Slider

struct LabeledSlider: View {
    let label: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    var format: String = "%.2f"
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Text(String(format: format, value))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .monospacedDigit()
            }
            
            Slider(value: $value, in: range)
                .controlSize(.small)
        }
    }
}

// MARK: - Color Channel Slider

struct ColorChannelSlider: View {
    let label: String
    @Binding var value: Float
    let color: Color
    
    var body: some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 9))
                .foregroundColor(color)
            
            Slider(value: $value, in: 0.5...1.5)
                .controlSize(.mini)
                .tint(color)
            
            Text(String(format: "%.2f", value))
                .font(.system(size: 8))
                .foregroundColor(.secondary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Mini Slider (for channel mixer)

struct MiniSlider: View {
    let label: String
    @Binding var value: Float
    
    var body: some View {
        VStack(spacing: 1) {
            Text(label)
                .font(.system(size: 8))
                .foregroundColor(.secondary)
            
            Slider(value: $value, in: -1...2)
                .controlSize(.mini)
            
            Text(String(format: "%.1f", value))
                .font(.system(size: 8))
                .foregroundColor(.secondary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }
}
