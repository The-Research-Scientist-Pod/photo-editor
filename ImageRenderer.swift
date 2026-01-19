//
//  ImageRenderer.swift
//  PhotoEffects
//
//  Metal rendering and post-processing pipeline
//

import MetalKit
import SwiftUI
import CoreGraphics
import AppKit
import ImageIO
import UniformTypeIdentifiers

// MARK: - Image Renderer (MTKViewDelegate)

class ImageRenderer: NSObject, MTKViewDelegate {
    var device: MTLDevice!
    var commandQueue: MTLCommandQueue!
    var appState: AppState!
    
    // Source image texture
    private var sourceTexture: MTLTexture?
    private var currentImageSize: CGSize = .zero
    
    // Intermediate textures for processing
    private var workingTexture: MTLTexture?      // After blur
    private var bloomTexture: MTLTexture?        // Bloom result
    private var halationTexture: MTLTexture?     // Halation result
    private var tempTexture: MTLTexture?         // Ping-pong for blur
    private var bloomMipChain: [MTLTexture] = []
    
    // Pipeline states
    private var compositeState: MTLRenderPipelineState?
    private var passthroughState: MTLRenderPipelineState?
    
    // Compute states
    private var gaussianBlurHState: MTLComputePipelineState?
    private var gaussianBlurVState: MTLComputePipelineState?
    private var motionBlurState: MTLComputePipelineState?
    private var radialBlurState: MTLComputePipelineState?
    private var bloomThresholdState: MTLComputePipelineState?
    private var bloomDownsampleState: MTLComputePipelineState?
    private var bloomUpsampleState: MTLComputePipelineState?
    private var halationBlurState: MTLComputePipelineState?
    
    // Bloom settings
    private let bloomMipLevels = 5
    
    // Time tracking
    private var startTime: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()
    
    // MARK: - Setup
    
    func setup(mtkView: MTKView, appState: AppState) {
        self.appState = appState
        
        guard let device = mtkView.device else {
            fatalError("Metal device not available")
        }
        self.device = device
        self.commandQueue = device.makeCommandQueue()
        
        guard let library = device.makeDefaultLibrary() else {
            fatalError("Cannot create Metal library")
        }
        
        setupComputePipelines(library: library)
        setupRenderPipelines(library: library, pixelFormat: mtkView.colorPixelFormat)
        
        // Listen for export requests
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleExportRequest(_:)),
            name: .exportImage,
            object: nil
        )
    }
    
    @objc private func handleExportRequest(_ notification: Notification) {
        guard let url = notification.object as? URL else { return }
        exportImage(to: url) { success in
            if success {
                print("Image exported successfully to \(url.path)")
                // Open in Finder
                NSWorkspace.shared.selectFile(url.path, inFileViewerRootedAtPath: url.deletingLastPathComponent().path)
            } else {
                print("Failed to export image")
            }
        }
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    private func setupComputePipelines(library: MTLLibrary) {
        // Gaussian blur
        if let func_h = library.makeFunction(name: "gaussianBlurH") {
            gaussianBlurHState = try? device.makeComputePipelineState(function: func_h)
        }
        if let func_v = library.makeFunction(name: "gaussianBlurV") {
            gaussianBlurVState = try? device.makeComputePipelineState(function: func_v)
        }
        
        // Motion blur
        if let func_motion = library.makeFunction(name: "motionBlur") {
            motionBlurState = try? device.makeComputePipelineState(function: func_motion)
        }
        
        // Radial blur
        if let func_radial = library.makeFunction(name: "radialBlur") {
            radialBlurState = try? device.makeComputePipelineState(function: func_radial)
        }
        
        // Bloom
        if let func_threshold = library.makeFunction(name: "bloomThreshold") {
            bloomThresholdState = try? device.makeComputePipelineState(function: func_threshold)
        }
        if let func_downsample = library.makeFunction(name: "bloomDownsample") {
            bloomDownsampleState = try? device.makeComputePipelineState(function: func_downsample)
        }
        if let func_upsample = library.makeFunction(name: "bloomUpsample") {
            bloomUpsampleState = try? device.makeComputePipelineState(function: func_upsample)
        }
        
        // Halation
        if let func_halation = library.makeFunction(name: "halationBlur") {
            halationBlurState = try? device.makeComputePipelineState(function: func_halation)
        }
    }
    
    private func setupRenderPipelines(library: MTLLibrary, pixelFormat: MTLPixelFormat) {
        // Composite pipeline (full effects)
        let compositeDesc = MTLRenderPipelineDescriptor()
        compositeDesc.vertexFunction = library.makeFunction(name: "compositeVertex")
        compositeDesc.fragmentFunction = library.makeFunction(name: "compositeFragment")
        compositeDesc.colorAttachments[0].pixelFormat = pixelFormat
        compositeState = try? device.makeRenderPipelineState(descriptor: compositeDesc)
        
        // Passthrough pipeline (original image)
        let passthroughDesc = MTLRenderPipelineDescriptor()
        passthroughDesc.vertexFunction = library.makeFunction(name: "compositeVertex")
        passthroughDesc.fragmentFunction = library.makeFunction(name: "passthroughFragment")
        passthroughDesc.colorAttachments[0].pixelFormat = pixelFormat
        passthroughState = try? device.makeRenderPipelineState(descriptor: passthroughDesc)
    }
    
    // MARK: - Texture Management
    
    private func loadImageTexture(from image: NSImage) -> MTLTexture? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        
        let width = cgImage.width
        let height = cgImage.height
        
        let textureDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        textureDescriptor.usage = [.shaderRead]
        
        guard let texture = device.makeTexture(descriptor: textureDescriptor) else {
            return nil
        }
        
        let bytesPerPixel = 4
        let bytesPerRow = bytesPerPixel * width
        
        var pixelData = [UInt8](repeating: 0, count: width * height * bytesPerPixel)
        
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(
            data: &pixelData,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        
        context?.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        
        texture.replace(
            region: MTLRegion(origin: MTLOrigin(x: 0, y: 0, z: 0),
                             size: MTLSize(width: width, height: height, depth: 1)),
            mipmapLevel: 0,
            withBytes: pixelData,
            bytesPerRow: bytesPerRow
        )
        
        return texture
    }
    
    private func ensureWorkingTextures(width: Int, height: Int) {
        // Check if we need to recreate textures
        if workingTexture?.width == width && workingTexture?.height == height {
            return
        }
        
        // Working texture (after blur, for further processing)
        let workingDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: width,
            height: height,
            mipmapped: false
        )
        workingDesc.usage = [.shaderRead, .shaderWrite]
        workingDesc.storageMode = .private
        workingTexture = device.makeTexture(descriptor: workingDesc)
        workingTexture?.label = "Working Texture"
        
        // Temp texture for ping-pong operations
        tempTexture = device.makeTexture(descriptor: workingDesc)
        tempTexture?.label = "Temp Texture"
        
        // Bloom texture
        let bloomDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: width,
            height: height,
            mipmapped: false
        )
        bloomDesc.usage = [.shaderRead, .shaderWrite]
        bloomDesc.storageMode = .private
        bloomTexture = device.makeTexture(descriptor: bloomDesc)
        bloomTexture?.label = "Bloom Texture"
        
        // Halation texture
        halationTexture = device.makeTexture(descriptor: bloomDesc)
        halationTexture?.label = "Halation Texture"
        
        // Bloom mip chain
        bloomMipChain.removeAll()
        var mipWidth = width / 2
        var mipHeight = height / 2
        
        for i in 0..<bloomMipLevels {
            let mipDesc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba16Float,
                width: max(mipWidth, 1),
                height: max(mipHeight, 1),
                mipmapped: false
            )
            mipDesc.usage = [.shaderRead, .shaderWrite]
            mipDesc.storageMode = .private
            
            if let mipTex = device.makeTexture(descriptor: mipDesc) {
                mipTex.label = "Bloom Mip \(i)"
                bloomMipChain.append(mipTex)
            }
            
            mipWidth /= 2
            mipHeight /= 2
        }
    }
    
    // MARK: - MTKViewDelegate
    
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        // Handle resize if needed
    }
    
    func draw(in view: MTKView) {
        guard let appState = appState else { return }
        
        // Load source texture if image changed
        if let image = appState.originalImage {
            let imageSize = CGSize(width: image.size.width, height: image.size.height)
            if imageSize != currentImageSize || sourceTexture == nil {
                sourceTexture = loadImageTexture(from: image)
                currentImageSize = imageSize
            }
        } else {
            sourceTexture = nil
            currentImageSize = .zero
        }
        
        guard let sourceTexture = sourceTexture,
              let drawable = view.currentDrawable,
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            return
        }
        
        // Ensure working textures exist
        ensureWorkingTextures(width: sourceTexture.width, height: sourceTexture.height)
        
        // Update time
        appState.time = Float(CFAbsoluteTimeGetCurrent() - startTime)
        
        // If showing original, just passthrough
        if appState.showBeforeAfter {
            renderPassthrough(commandBuffer: commandBuffer, source: sourceTexture, drawable: drawable)
        } else {
            // Full effects pipeline
            renderWithEffects(commandBuffer: commandBuffer, source: sourceTexture, drawable: drawable)
        }
        
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
    
    // MARK: - Render Passes
    
    private func renderPassthrough(commandBuffer: MTLCommandBuffer, source: MTLTexture, drawable: CAMetalDrawable) {
        guard let passthroughState = passthroughState else { return }
        
        let passDesc = MTLRenderPassDescriptor()
        passDesc.colorAttachments[0].texture = drawable.texture
        passDesc.colorAttachments[0].loadAction = .clear
        passDesc.colorAttachments[0].clearColor = MTLClearColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1.0)
        passDesc.colorAttachments[0].storeAction = .store
        
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDesc) else { return }
        encoder.label = "Passthrough"
        
        encoder.setRenderPipelineState(passthroughState)
        encoder.setFragmentTexture(source, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        
        encoder.endEncoding()
    }
    
    private func renderWithEffects(commandBuffer: MTLCommandBuffer, source: MTLTexture, drawable: CAMetalDrawable) {
        guard let workingTexture = workingTexture,
              let tempTexture = tempTexture,
              let bloomTexture = bloomTexture,
              let halationTexture = halationTexture else {
            return
        }
        
        // Copy source to working texture (with optional blur)
        applyBlur(commandBuffer: commandBuffer, source: source, destination: workingTexture, temp: tempTexture)
        
        // Apply bloom if enabled
        if appState.bloomEnabled {
            applyBloom(commandBuffer: commandBuffer, source: workingTexture, bloomTexture: bloomTexture)
        }
        
        // Apply halation if enabled
        if appState.halationEnabled {
            applyHalation(commandBuffer: commandBuffer, source: workingTexture, halationTexture: halationTexture)
        }
        
        // Final composite
        applyComposite(commandBuffer: commandBuffer,
                      source: workingTexture,
                      bloom: bloomTexture,
                      halation: halationTexture,
                      drawable: drawable)
    }
    
    // MARK: - Blur Pass
    
    /// Copies source to working texture, optionally applying blur
    private func applyBlur(commandBuffer: MTLCommandBuffer, source: MTLTexture, destination: MTLTexture, temp: MTLTexture) {
        guard let blurH = gaussianBlurHState, let blurV = gaussianBlurVState else {
            return
        }
        
        guard let computeEncoder = commandBuffer.makeComputeCommandEncoder() else { return }
        computeEncoder.label = "Blur Pass"
        
        let threadGroupSize = MTLSize(width: 8, height: 8, depth: 1)
        let threadGroups = MTLSize(
            width: (source.width + 7) / 8,
            height: (source.height + 7) / 8,
            depth: 1
        )
        
        switch appState.blurMode {
        case .off:
            // Use minimal blur as format-converting copy
            var radius: Float = 0.01
            
            computeEncoder.setComputePipelineState(blurH)
            computeEncoder.setTexture(source, index: 0)
            computeEncoder.setTexture(temp, index: 1)
            computeEncoder.setBytes(&radius, length: MemoryLayout<Float>.size, index: 0)
            computeEncoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadGroupSize)
            
            computeEncoder.setComputePipelineState(blurV)
            computeEncoder.setTexture(temp, index: 0)
            computeEncoder.setTexture(destination, index: 1)
            computeEncoder.setBytes(&radius, length: MemoryLayout<Float>.size, index: 0)
            computeEncoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadGroupSize)
            
        case .gaussian:
            var radius = appState.blurIntensity * 10.0 + 1.0
            
            computeEncoder.setComputePipelineState(blurH)
            computeEncoder.setTexture(source, index: 0)
            computeEncoder.setTexture(temp, index: 1)
            computeEncoder.setBytes(&radius, length: MemoryLayout<Float>.size, index: 0)
            computeEncoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadGroupSize)
            
            computeEncoder.setComputePipelineState(blurV)
            computeEncoder.setTexture(temp, index: 0)
            computeEncoder.setTexture(destination, index: 1)
            computeEncoder.setBytes(&radius, length: MemoryLayout<Float>.size, index: 0)
            computeEncoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadGroupSize)
            
        case .motion:
            guard let motionBlur = motionBlurState else {
                computeEncoder.endEncoding()
                return
            }
            
            var intensity = appState.blurIntensity
            var angle = appState.motionBlurAngle
            
            computeEncoder.setComputePipelineState(motionBlur)
            computeEncoder.setTexture(source, index: 0)
            computeEncoder.setTexture(destination, index: 1)
            computeEncoder.setBytes(&intensity, length: MemoryLayout<Float>.size, index: 0)
            computeEncoder.setBytes(&angle, length: MemoryLayout<Float>.size, index: 1)
            computeEncoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadGroupSize)
            
        case .radial:
            guard let radialBlur = radialBlurState else {
                computeEncoder.endEncoding()
                return
            }
            
            var intensity = appState.blurIntensity
            var center = SIMD2<Float>(appState.radialBlurCenterX, appState.radialBlurCenterY)
            
            computeEncoder.setComputePipelineState(radialBlur)
            computeEncoder.setTexture(source, index: 0)
            computeEncoder.setTexture(destination, index: 1)
            computeEncoder.setBytes(&intensity, length: MemoryLayout<Float>.size, index: 0)
            computeEncoder.setBytes(&center, length: MemoryLayout<SIMD2<Float>>.size, index: 1)
            computeEncoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadGroupSize)
        }
        
        computeEncoder.endEncoding()
    }
    
    // MARK: - Bloom Pass
    
    private func applyBloom(commandBuffer: MTLCommandBuffer, source: MTLTexture, bloomTexture: MTLTexture) {
        guard let threshold = bloomThresholdState,
              let downsample = bloomDownsampleState,
              let upsample = bloomUpsampleState,
              let blurH = gaussianBlurHState,
              let blurV = gaussianBlurVState,
              bloomMipChain.count >= bloomMipLevels,
              let tempTexture = tempTexture else {
            return
        }
        
        guard let computeEncoder = commandBuffer.makeComputeCommandEncoder() else { return }
        computeEncoder.label = "Bloom Pass"
        
        let threadGroupSize = MTLSize(width: 8, height: 8, depth: 1)
        
        // Threshold uniforms
        var thresholdParams = SIMD4<Float>(appState.bloomThreshold, appState.bloomSoftKnee, 0, 0)
        
        // Step 1: Threshold + downsample to first mip
        computeEncoder.setComputePipelineState(threshold)
        computeEncoder.setTexture(source, index: 0)
        computeEncoder.setTexture(bloomMipChain[0], index: 1)
        computeEncoder.setBytes(&thresholdParams, length: MemoryLayout<SIMD4<Float>>.size, index: 0)
        
        let mip0 = bloomMipChain[0]
        var threadGroups = MTLSize(
            width: (mip0.width + 7) / 8,
            height: (mip0.height + 7) / 8,
            depth: 1
        )
        computeEncoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadGroupSize)
        
        // Step 2: Progressive downsample
        for i in 1..<bloomMipLevels {
            computeEncoder.setComputePipelineState(downsample)
            computeEncoder.setTexture(bloomMipChain[i - 1], index: 0)
            computeEncoder.setTexture(bloomMipChain[i], index: 1)
            
            let mip = bloomMipChain[i]
            threadGroups = MTLSize(
                width: (mip.width + 7) / 8,
                height: (mip.height + 7) / 8,
                depth: 1
            )
            computeEncoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadGroupSize)
        }
        
        // Step 3: Blur at each mip level
        var blurRadius = appState.bloomRadius
        for i in (0..<bloomMipLevels).reversed() {
            let mip = bloomMipChain[i]
            
            // Horizontal blur
            computeEncoder.setComputePipelineState(blurH)
            computeEncoder.setTexture(mip, index: 0)
            computeEncoder.setTexture(tempTexture, index: 1)
            computeEncoder.setBytes(&blurRadius, length: MemoryLayout<Float>.size, index: 0)
            
            threadGroups = MTLSize(
                width: (mip.width + 7) / 8,
                height: (mip.height + 7) / 8,
                depth: 1
            )
            computeEncoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadGroupSize)
            
            // Vertical blur
            computeEncoder.setComputePipelineState(blurV)
            computeEncoder.setTexture(tempTexture, index: 0)
            computeEncoder.setTexture(mip, index: 1)
            computeEncoder.setBytes(&blurRadius, length: MemoryLayout<Float>.size, index: 0)
            computeEncoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadGroupSize)
        }
        
        // Step 4: Progressive upsample and combine
        var intensity: Float = 1.0
        for i in (0..<(bloomMipLevels - 1)).reversed() {
            computeEncoder.setComputePipelineState(upsample)
            computeEncoder.setTexture(bloomMipChain[i + 1], index: 0)
            computeEncoder.setTexture(bloomMipChain[i], index: 1)
            computeEncoder.setBytes(&intensity, length: MemoryLayout<Float>.size, index: 0)
            
            let mip = bloomMipChain[i]
            threadGroups = MTLSize(
                width: (mip.width + 7) / 8,
                height: (mip.height + 7) / 8,
                depth: 1
            )
            computeEncoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadGroupSize)
        }
        
        // Final upsample to bloom texture
        computeEncoder.setComputePipelineState(upsample)
        computeEncoder.setTexture(bloomMipChain[0], index: 0)
        computeEncoder.setTexture(bloomTexture, index: 1)
        computeEncoder.setBytes(&intensity, length: MemoryLayout<Float>.size, index: 0)
        
        threadGroups = MTLSize(
            width: (bloomTexture.width + 7) / 8,
            height: (bloomTexture.height + 7) / 8,
            depth: 1
        )
        computeEncoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadGroupSize)
        
        computeEncoder.endEncoding()
    }
    
    // MARK: - Halation Pass
    
    private func applyHalation(commandBuffer: MTLCommandBuffer, source: MTLTexture, halationTexture: MTLTexture) {
        guard let halationBlur = halationBlurState else { return }
        
        guard let computeEncoder = commandBuffer.makeComputeCommandEncoder() else { return }
        computeEncoder.label = "Halation Pass"
        
        var radius = appState.halationRadius
        var tintColor = SIMD3<Float>(appState.halationColorR, appState.halationColorG, appState.halationColorB)
        
        computeEncoder.setComputePipelineState(halationBlur)
        computeEncoder.setTexture(source, index: 0)
        computeEncoder.setTexture(halationTexture, index: 1)
        computeEncoder.setBytes(&radius, length: MemoryLayout<Float>.size, index: 0)
        computeEncoder.setBytes(&tintColor, length: MemoryLayout<SIMD3<Float>>.size, index: 1)
        
        let threadGroupSize = MTLSize(width: 8, height: 8, depth: 1)
        let threadGroups = MTLSize(
            width: (halationTexture.width + 7) / 8,
            height: (halationTexture.height + 7) / 8,
            depth: 1
        )
        computeEncoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadGroupSize)
        
        computeEncoder.endEncoding()
    }
    
    // MARK: - Composite Pass
    
    private func applyComposite(commandBuffer: MTLCommandBuffer, source: MTLTexture, bloom: MTLTexture, halation: MTLTexture, drawable: CAMetalDrawable) {
        guard let compositeState = compositeState else { return }
        
        let passDesc = MTLRenderPassDescriptor()
        passDesc.colorAttachments[0].texture = drawable.texture
        passDesc.colorAttachments[0].loadAction = .clear
        passDesc.colorAttachments[0].clearColor = MTLClearColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1.0)
        passDesc.colorAttachments[0].storeAction = .store
        
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDesc) else { return }
        encoder.label = "Composite"
        
        // Build uniforms from app state
        var uniforms = PostProcessUniforms(
            blurMode: Int32(appState.blurMode == .off ? 0 : 1),
            blurIntensity: appState.blurIntensity,
            motionBlurAngle: appState.motionBlurAngle,
            radialBlurCenterX: appState.radialBlurCenterX,
            radialBlurCenterY: appState.radialBlurCenterY,
            
            bloomIntensity: appState.bloomEnabled ? appState.bloomIntensity : 0,
            bloomThreshold: appState.bloomThreshold,
            bloomSoftKnee: appState.bloomSoftKnee,
            bloomRadius: appState.bloomRadius,
            
            halationEnabled: appState.halationEnabled ? 1 : 0,
            halationIntensity: appState.halationIntensity,
            halationRadius: appState.halationRadius,
            halationColor: SIMD3<Float>(appState.halationColorR, appState.halationColorG, appState.halationColorB),
            
            exposure: appState.exposure,
            contrast: appState.contrast,
            saturation: appState.saturation,
            temperature: appState.temperature,
            tint: appState.tint,
            toneMapMode: appState.toneMapMode.shaderValue,
            
            shadows: SIMD3<Float>(appState.shadowsR, appState.shadowsG, appState.shadowsB),
            midtones: SIMD3<Float>(appState.midtonesR, appState.midtonesG, appState.midtonesB),
            highlights: SIMD3<Float>(appState.highlightsR, appState.highlightsG, appState.highlightsB),
            
            vignetteEnabled: appState.vignetteEnabled ? 1 : 0,
            vignetteIntensity: appState.vignetteIntensity,
            vignetteSoftness: appState.vignetteSoftness,
            vignetteRoundness: appState.vignetteRoundness,
            
            chromaticAberrationEnabled: appState.chromaticAberrationEnabled ? 1 : 0,
            chromaticAberrationIntensity: appState.chromaticAberrationIntensity,
            
            grainEnabled: appState.grainEnabled ? 1 : 0,
            grainIntensity: appState.grainIntensity,
            grainSize: appState.grainSize,
            grainStyle: appState.grainStyle.shaderValue,
            
            dustEnabled: appState.dustEnabled ? 1 : 0,
            dustIntensity: appState.dustIntensity,
            scratchesEnabled: appState.scratchesEnabled ? 1 : 0,
            scratchIntensity: appState.scratchIntensity,
            
            lightLeaksEnabled: appState.lightLeaksEnabled ? 1 : 0,
            lightLeakIntensity: appState.lightLeakIntensity,
            lightLeakStyle: appState.lightLeakStyle.shaderValue,
            lightLeakSize: appState.lightLeakSize,
            lightLeakPositionX: appState.lightLeakPositionX,
            lightLeakPositionY: appState.lightLeakPositionY,
            
            channelMixerEnabled: appState.channelMixerEnabled ? 1 : 0,
            channelMixerR: SIMD3<Float>(appState.redInRed, appState.greenInRed, appState.blueInRed),
            channelMixerG: SIMD3<Float>(appState.redInGreen, appState.greenInGreen, appState.blueInGreen),
            channelMixerB: SIMD3<Float>(appState.redInBlue, appState.greenInBlue, appState.blueInBlue),
            
            echoEnabled: appState.echoEnabled ? 1 : 0,
            echoCount: Int32(appState.echoCount),
            echoDistance: appState.echoDistance,
            echoAngle: appState.echoAngle,
            echoDecay: appState.echoDecay,
            echoColorShift: appState.echoColorShift ? 1 : 0,
            echoColorShiftAmount: appState.echoColorShiftAmount,
            
            time: appState.time,
            screenWidth: Float(drawable.texture.width),
            screenHeight: Float(drawable.texture.height)
        )
        
        encoder.setRenderPipelineState(compositeState)
        encoder.setFragmentTexture(source, index: 0)
        encoder.setFragmentTexture(bloom, index: 1)
        encoder.setFragmentTexture(halation, index: 2)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<PostProcessUniforms>.stride, index: 0)
        
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        
        encoder.endEncoding()
    }
    
    // MARK: - Export
    
    func exportImage(to url: URL, completion: @escaping (Bool) -> Void) {
        guard let sourceTexture = sourceTexture,
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            completion(false)
            return
        }
        
        // Create output texture at source resolution - must match render pipeline format (bgra8Unorm)
        let outputDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: sourceTexture.width,
            height: sourceTexture.height,
            mipmapped: false
        )
        outputDesc.usage = [.renderTarget, .shaderRead]
        outputDesc.storageMode = .managed  // Required for CPU read-back on macOS
        
        guard let outputTexture = device.makeTexture(descriptor: outputDesc) else {
            completion(false)
            return
        }
        
        // Render to output texture
        ensureWorkingTextures(width: sourceTexture.width, height: sourceTexture.height)
        
        guard let workingTexture = workingTexture,
              let tempTexture = tempTexture,
              let bloomTexture = bloomTexture,
              let halationTexture = halationTexture else {
            completion(false)
            return
        }
        
        // Run the pipeline
        applyBlur(commandBuffer: commandBuffer, source: sourceTexture, destination: workingTexture, temp: tempTexture)
        
        if appState.bloomEnabled {
            applyBloom(commandBuffer: commandBuffer, source: workingTexture, bloomTexture: bloomTexture)
        }
        
        if appState.halationEnabled {
            applyHalation(commandBuffer: commandBuffer, source: workingTexture, halationTexture: halationTexture)
        }
        
        // Composite to output texture
        guard let compositeState = compositeState else {
            completion(false)
            return
        }
        
        let passDesc = MTLRenderPassDescriptor()
        passDesc.colorAttachments[0].texture = outputTexture
        passDesc.colorAttachments[0].loadAction = .clear
        passDesc.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        passDesc.colorAttachments[0].storeAction = .store
        
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDesc) else {
            completion(false)
            return
        }
        
        var uniforms = buildUniforms(screenWidth: Float(outputTexture.width), screenHeight: Float(outputTexture.height))
        
        encoder.setRenderPipelineState(compositeState)
        encoder.setFragmentTexture(workingTexture, index: 0)
        encoder.setFragmentTexture(bloomTexture, index: 1)
        encoder.setFragmentTexture(halationTexture, index: 2)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<PostProcessUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        
        // Synchronize and read back
        #if os(macOS)
        if let blitEncoder = commandBuffer.makeBlitCommandEncoder() {
            blitEncoder.synchronize(resource: outputTexture)
            blitEncoder.endEncoding()
        }
        #endif
        
        commandBuffer.addCompletedHandler { _ in
            self.saveTexture(outputTexture, to: url, completion: completion)
        }
        
        commandBuffer.commit()
    }
    
    private func buildUniforms(screenWidth: Float, screenHeight: Float) -> PostProcessUniforms {
        return PostProcessUniforms(
            blurMode: Int32(appState.blurMode == .off ? 0 : 1),
            blurIntensity: appState.blurIntensity,
            motionBlurAngle: appState.motionBlurAngle,
            radialBlurCenterX: appState.radialBlurCenterX,
            radialBlurCenterY: appState.radialBlurCenterY,
            
            bloomIntensity: appState.bloomEnabled ? appState.bloomIntensity : 0,
            bloomThreshold: appState.bloomThreshold,
            bloomSoftKnee: appState.bloomSoftKnee,
            bloomRadius: appState.bloomRadius,
            
            halationEnabled: appState.halationEnabled ? 1 : 0,
            halationIntensity: appState.halationIntensity,
            halationRadius: appState.halationRadius,
            halationColor: SIMD3<Float>(appState.halationColorR, appState.halationColorG, appState.halationColorB),
            
            exposure: appState.exposure,
            contrast: appState.contrast,
            saturation: appState.saturation,
            temperature: appState.temperature,
            tint: appState.tint,
            toneMapMode: appState.toneMapMode.shaderValue,
            
            shadows: SIMD3<Float>(appState.shadowsR, appState.shadowsG, appState.shadowsB),
            midtones: SIMD3<Float>(appState.midtonesR, appState.midtonesG, appState.midtonesB),
            highlights: SIMD3<Float>(appState.highlightsR, appState.highlightsG, appState.highlightsB),
            
            vignetteEnabled: appState.vignetteEnabled ? 1 : 0,
            vignetteIntensity: appState.vignetteIntensity,
            vignetteSoftness: appState.vignetteSoftness,
            vignetteRoundness: appState.vignetteRoundness,
            
            chromaticAberrationEnabled: appState.chromaticAberrationEnabled ? 1 : 0,
            chromaticAberrationIntensity: appState.chromaticAberrationIntensity,
            
            grainEnabled: appState.grainEnabled ? 1 : 0,
            grainIntensity: appState.grainIntensity,
            grainSize: appState.grainSize,
            grainStyle: appState.grainStyle.shaderValue,
            
            dustEnabled: appState.dustEnabled ? 1 : 0,
            dustIntensity: appState.dustIntensity,
            scratchesEnabled: appState.scratchesEnabled ? 1 : 0,
            scratchIntensity: appState.scratchIntensity,
            
            lightLeaksEnabled: appState.lightLeaksEnabled ? 1 : 0,
            lightLeakIntensity: appState.lightLeakIntensity,
            lightLeakStyle: appState.lightLeakStyle.shaderValue,
            lightLeakSize: appState.lightLeakSize,
            lightLeakPositionX: appState.lightLeakPositionX,
            lightLeakPositionY: appState.lightLeakPositionY,
            
            channelMixerEnabled: appState.channelMixerEnabled ? 1 : 0,
            channelMixerR: SIMD3<Float>(appState.redInRed, appState.greenInRed, appState.blueInRed),
            channelMixerG: SIMD3<Float>(appState.redInGreen, appState.greenInGreen, appState.blueInGreen),
            channelMixerB: SIMD3<Float>(appState.redInBlue, appState.greenInBlue, appState.blueInBlue),
            
            echoEnabled: appState.echoEnabled ? 1 : 0,
            echoCount: Int32(appState.echoCount),
            echoDistance: appState.echoDistance,
            echoAngle: appState.echoAngle,
            echoDecay: appState.echoDecay,
            echoColorShift: appState.echoColorShift ? 1 : 0,
            echoColorShiftAmount: appState.echoColorShiftAmount,
            
            time: appState.time,
            screenWidth: screenWidth,
            screenHeight: screenHeight
        )
    }
    
    private func saveTexture(_ texture: MTLTexture, to url: URL, completion: @escaping (Bool) -> Void) {
        let width = texture.width
        let height = texture.height
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        
        var pixelData = [UInt8](repeating: 0, count: width * height * bytesPerPixel)
        
        texture.getBytes(
            &pixelData,
            bytesPerRow: bytesPerRow,
            from: MTLRegion(origin: MTLOrigin(x: 0, y: 0, z: 0),
                           size: MTLSize(width: width, height: height, depth: 1)),
            mipmapLevel: 0
        )
        
        // Convert BGRA to RGBA for PNG export
        for i in stride(from: 0, to: pixelData.count, by: 4) {
            let b = pixelData[i]
            let r = pixelData[i + 2]
            pixelData[i] = r
            pixelData[i + 2] = b
        }
        
        // Create CGImage
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: &pixelData,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ),
        let cgImage = context.makeImage() else {
            DispatchQueue.main.async { completion(false) }
            return
        }
        
        // Save as PNG using CGImageDestination for better compatibility
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            DispatchQueue.main.async { completion(false) }
            return
        }
        
        CGImageDestinationAddImage(destination, cgImage, nil)
        
        let success = CGImageDestinationFinalize(destination)
        DispatchQueue.main.async { completion(success) }
    }
}
