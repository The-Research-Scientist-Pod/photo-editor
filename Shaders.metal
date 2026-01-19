//
//  Shaders.metal
//  PhotoEffects
//
//  Metal shaders for photo post-processing effects
//

#include <metal_stdlib>
using namespace metal;

// MARK: - Uniforms

struct PostProcessUniforms {
    // Blur
    int blurMode;
    float blurIntensity;
    float motionBlurAngle;
    float radialBlurCenterX;
    float radialBlurCenterY;
    float _pad0;
    float _pad1;
    float _pad2;
    
    // Bloom
    float bloomIntensity;
    float bloomThreshold;
    float bloomSoftKnee;
    float bloomRadius;
    
    // Halation
    int halationEnabled;
    float halationIntensity;
    float halationRadius;
    float _pad3;
    float3 halationColor;
    float _pad4;
    
    // Color grading
    float exposure;
    float contrast;
    float saturation;
    float temperature;
    float tint;
    int toneMapMode;
    float _pad5;
    float _pad6;
    
    // Color wheels
    float3 shadows;
    float _pad7;
    float3 midtones;
    float _pad8;
    float3 highlights;
    float _pad9;
    
    // Vignette
    int vignetteEnabled;
    float vignetteIntensity;
    float vignetteSoftness;
    float vignetteRoundness;
    
    // Chromatic aberration
    int chromaticAberrationEnabled;
    float chromaticAberrationIntensity;
    float _pad10;
    float _pad11;
    
    // Grain
    int grainEnabled;
    float grainIntensity;
    float grainSize;
    int grainStyle;
    
    // Dust & Scratches
    int dustEnabled;
    float dustIntensity;
    int scratchesEnabled;
    float scratchIntensity;
    
    // Light Leaks
    int lightLeaksEnabled;
    float lightLeakIntensity;
    int lightLeakStyle;
    float lightLeakSize;
    float lightLeakPositionX;
    float lightLeakPositionY;
    float _pad12;
    float _pad13;
    
    // Channel mixer
    int channelMixerEnabled;
    float _pad14;
    float _pad15;
    float _pad16;
    float3 channelMixerR;
    float _pad17;
    float3 channelMixerG;
    float _pad18;
    float3 channelMixerB;
    float _pad19;
    
    // Echo/Ghost effect
    int echoEnabled;
    int echoCount;
    float echoDistance;
    float echoAngle;
    float echoDecay;
    int echoColorShift;
    float echoColorShiftAmount;
    float _pad21;
    
    // Time and screen info
    float time;
    float screenWidth;
    float screenHeight;
    float _pad20;
};

// MARK: - Utility Functions

// Hash function for noise
float hash(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float hash2(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

// 2D noise
float noise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    
    return mix(mix(hash(i + float2(0.0, 0.0)),
                   hash(i + float2(1.0, 0.0)), u.x),
               mix(hash(i + float2(0.0, 1.0)),
                   hash(i + float2(1.0, 1.0)), u.x), u.y);
}

// Fractal Brownian Motion noise
float fbm(float2 p, int octaves) {
    float value = 0.0;
    float amplitude = 0.5;
    float frequency = 1.0;
    
    for (int i = 0; i < octaves; i++) {
        value += amplitude * noise(p * frequency);
        amplitude *= 0.5;
        frequency *= 2.0;
    }
    
    return value;
}

// Luminance calculation
float luminance(float3 color) {
    return dot(color, float3(0.2126, 0.7152, 0.0722));
}

// sRGB to Linear
float3 srgbToLinear(float3 srgb) {
    return pow(srgb, float3(2.2));
}

// Linear to sRGB
float3 linearToSrgb(float3 linear) {
    return pow(clamp(linear, 0.0, 1.0), float3(1.0 / 2.2));
}

// MARK: - Tone Mapping Functions

float3 reinhardTonemap(float3 x) {
    return x / (1.0 + x);
}

float3 acesTonemap(float3 x) {
    float a = 2.51;
    float b = 0.03;
    float c = 2.43;
    float d = 0.59;
    float e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

float3 filmicTonemap(float3 x) {
    float A = 0.15;
    float B = 0.50;
    float C = 0.10;
    float D = 0.20;
    float E = 0.02;
    float F = 0.30;
    return ((x * (A * x + C * B) + D * E) / (x * (A * x + B) + D * F)) - E / F;
}

// MARK: - White Balance

float3 applyWhiteBalance(float3 color, float temperature, float tint) {
    float3 warm = float3(1.0, 0.9, 0.8);
    float3 cool = float3(0.8, 0.9, 1.0);
    float3 green = float3(0.9, 1.0, 0.9);
    float3 magenta = float3(1.0, 0.9, 1.0);
    
    float3 tempMix = mix(cool, warm, temperature * 0.5 + 0.5);
    float3 tintMix = mix(green, magenta, tint * 0.5 + 0.5);
    
    return color * tempMix * tintMix;
}

// MARK: - Color Wheels (Lift/Gamma/Gain style)

float3 applyColorWheels(float3 color, float3 shadows, float3 midtones, float3 highlights) {
    float lum = luminance(color);
    
    float shadowWeight = 1.0 - smoothstep(0.0, 0.333, lum);
    float highlightWeight = smoothstep(0.666, 1.0, lum);
    float midtoneWeight = 1.0 - shadowWeight - highlightWeight;
    midtoneWeight = max(midtoneWeight, 0.0);
    
    float3 colorMult = shadows * shadowWeight + midtones * midtoneWeight + highlights * highlightWeight;
    return color * colorMult;
}

// MARK: - Film Grain

float3 applyGrain(float3 color, float2 uv, float intensity, float grainSize, int style, float time) {
    float2 noiseCoord = uv * grainSize * 500.0;
    noiseCoord += fract(float2(time * 123.456, time * 789.012));
    
    float grain;
    
    if (style == 0) {
        // Fine grain - simple high-frequency noise
        grain = hash(noiseCoord) - 0.5;
    } else if (style == 1) {
        // Coarse grain - lower frequency with clumping
        grain = noise(noiseCoord * 0.5) - 0.5;
        grain += (hash(noiseCoord) - 0.5) * 0.3;
    } else if (style == 2) {
        // Ektachrome - colored grain with slight channel variance
        float r = hash(noiseCoord + float2(0.0, 0.0)) - 0.5;
        float g = hash(noiseCoord + float2(1.0, 0.0)) - 0.5;
        float b = hash(noiseCoord + float2(0.0, 1.0)) - 0.5;
        float3 coloredGrain = float3(r * 1.1, g * 0.9, b * 1.0);
        float lumWeight = 1.0 - luminance(color) * 0.5;
        return color + coloredGrain * intensity * lumWeight;
    } else {
        // T-Max style - high contrast with subtle structure
        float base = noise(noiseCoord * 0.3);
        float detail = hash(noiseCoord);
        grain = mix(base, detail, 0.7) - 0.5;
        grain *= 1.2; // Slightly more contrasty
    }
    
    // Apply more grain to darker areas (film characteristic)
    float lumWeight = 1.0 - luminance(color) * 0.5;
    
    return color + float3(grain * intensity * lumWeight * 2.0);
}

// MARK: - Dust & Scratches

float3 applyDust(float3 color, float2 uv, float intensity, float time) {
    // Random dust particles
    float2 dustCoord = uv * 200.0;
    dustCoord += floor(time * 0.5) * 50.0; // Change slowly
    
    float dust = 0.0;
    
    // Multiple dust particle sizes
    for (int i = 0; i < 3; i++) {
        float2 offset = float2(float(i) * 17.3, float(i) * 31.7);
        float particle = hash(floor(dustCoord * (0.5 + float(i) * 0.3) + offset));
        particle = step(0.995 - intensity * 0.01, particle);
        dust = max(dust, particle * (0.3 + float(i) * 0.2));
    }
    
    return mix(color, float3(0.9, 0.85, 0.8), dust * intensity);
}

float3 applyScratches(float3 color, float2 uv, float intensity, float time) {
    float scratch = 0.0;
    
    // Vertical scratches
    float scratchSeed = floor(time * 0.3) * 7.0;
    
    for (int i = 0; i < 5; i++) {
        float x = hash(float2(float(i) + scratchSeed, 0.0));
        float width = 0.001 + hash(float2(float(i) * 2.0, scratchSeed)) * 0.002;
        float scratchIntensity = hash(float2(float(i) * 3.0, scratchSeed));
        
        if (scratchIntensity > 0.7) {
            float dist = abs(uv.x - x);
            float scratchLine = 1.0 - smoothstep(0.0, width, dist);
            
            // Vary along length
            float vary = noise(float2(uv.y * 50.0, float(i)));
            scratchLine *= step(0.3, vary);
            
            scratch = max(scratch, scratchLine * (scratchIntensity - 0.7) * 3.0);
        }
    }
    
    return mix(color, float3(0.95, 0.9, 0.85), scratch * intensity);
}

// MARK: - Light Leaks

float3 applyLightLeak(float3 color, float2 uv, float intensity, int style, float2 position, float size, float time) {
    float2 leakCenter = position;
    float2 diff = uv - leakCenter;
    
    // Organic shape using noise
    float angle = atan2(diff.y, diff.x);
    float noiseVal = fbm(float2(angle * 2.0 + time * 0.1, length(diff) * 3.0), 4);
    
    float dist = length(diff) / size;
    dist += noiseVal * 0.3;
    
    float leak = 1.0 - smoothstep(0.0, 1.0, dist);
    leak = pow(leak, 1.5);
    
    float3 leakColor;
    
    if (style == 0) {
        // Warm - orange/red
        leakColor = float3(1.0, 0.6, 0.2);
    } else if (style == 1) {
        // Cool - cyan/blue
        leakColor = float3(0.3, 0.7, 1.0);
    } else if (style == 2) {
        // Rainbow - varies with position
        float hue = fract(angle / 6.28318 + noiseVal * 0.5);
        // Simple HSV to RGB for saturated colors
        float3 rgb = clamp(abs(fract(hue + float3(0.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
        leakColor = rgb;
    } else {
        // Flare - bright white center with color fringe
        float3 core = float3(1.0, 0.98, 0.95);
        float3 fringe = float3(1.0, 0.5, 0.3);
        leakColor = mix(fringe, core, smoothstep(0.3, 0.0, dist));
    }
    
    // Additive blend for light leak
    return color + leakColor * leak * intensity;
}

// MARK: - Halation (Film light bleed)

// Soft threshold for bloom/halation
float3 softThreshold(float3 color, float threshold, float knee) {
    float brightness = max(color.r, max(color.g, color.b));
    float soft = brightness - threshold + knee;
    soft = clamp(soft, 0.0, 2.0 * knee);
    soft = soft * soft / (4.0 * knee + 0.0001);
    float contribution = max(soft, brightness - threshold);
    contribution /= max(brightness, 0.0001);
    return color * max(contribution, 0.0);
}

// MARK: - Blur Compute Kernels

// Gaussian blur horizontal pass
kernel void gaussianBlurH(
    texture2d<float, access::read> input [[texture(0)]],
    texture2d<float, access::write> output [[texture(1)]],
    constant float &radius [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    int width = input.get_width();
    int height = input.get_height();
    if (int(gid.x) >= width || int(gid.y) >= height) return;
    
    // 9-tap Gaussian weights
    float weights[9] = {0.0162, 0.0540, 0.1216, 0.1933, 0.2270, 0.1933, 0.1216, 0.0540, 0.0162};
    
    float4 sum = float4(0.0);
    float weightSum = 0.0;
    
    for (int i = -4; i <= 4; i++) {
        int x = clamp(int(gid.x) + int(float(i) * radius), 0, width - 1);
        sum += input.read(uint2(x, gid.y)) * weights[i + 4];
        weightSum += weights[i + 4];
    }
    
    output.write(sum / weightSum, gid);
}

// Gaussian blur vertical pass
kernel void gaussianBlurV(
    texture2d<float, access::read> input [[texture(0)]],
    texture2d<float, access::write> output [[texture(1)]],
    constant float &radius [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    int width = input.get_width();
    int height = input.get_height();
    if (int(gid.x) >= width || int(gid.y) >= height) return;
    
    float weights[9] = {0.0162, 0.0540, 0.1216, 0.1933, 0.2270, 0.1933, 0.1216, 0.0540, 0.0162};
    
    float4 sum = float4(0.0);
    float weightSum = 0.0;
    
    for (int i = -4; i <= 4; i++) {
        int y = clamp(int(gid.y) + int(float(i) * radius), 0, height - 1);
        sum += input.read(uint2(gid.x, y)) * weights[i + 4];
        weightSum += weights[i + 4];
    }
    
    output.write(sum / weightSum, gid);
}

// Motion blur kernel
kernel void motionBlur(
    texture2d<float, access::read> input [[texture(0)]],
    texture2d<float, access::write> output [[texture(1)]],
    constant float &intensity [[buffer(0)]],
    constant float &angle [[buffer(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    int width = input.get_width();
    int height = input.get_height();
    if (int(gid.x) >= width || int(gid.y) >= height) return;
    
    float2 dir = float2(cos(angle), sin(angle));
    float radius = intensity * 50.0; // Map 0-1 to pixel radius
    
    int samples = 15;
    float4 sum = float4(0.0);
    
    for (int i = 0; i < samples; i++) {
        float t = (float(i) / float(samples - 1) - 0.5) * 2.0;
        float2 offset = dir * t * radius;
        int2 samplePos = int2(gid) + int2(offset);
        samplePos = clamp(samplePos, int2(0), int2(width - 1, height - 1));
        sum += input.read(uint2(samplePos));
    }
    
    output.write(sum / float(samples), gid);
}

// Radial blur kernel (zoom blur)
kernel void radialBlur(
    texture2d<float, access::read> input [[texture(0)]],
    texture2d<float, access::write> output [[texture(1)]],
    constant float &intensity [[buffer(0)]],
    constant float2 &center [[buffer(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    int width = input.get_width();
    int height = input.get_height();
    if (int(gid.x) >= width || int(gid.y) >= height) return;
    
    float2 uv = float2(gid) / float2(width, height);
    float2 centerPos = center;
    float2 dir = uv - centerPos;
    
    int samples = 20;
    float4 sum = float4(0.0);
    
    for (int i = 0; i < samples; i++) {
        float t = float(i) / float(samples - 1);
        float scale = 1.0 - intensity * 0.3 * t;
        float2 sampleUV = centerPos + dir * scale;
        sampleUV = clamp(sampleUV, float2(0.0), float2(1.0));
        int2 samplePos = int2(sampleUV * float2(width, height));
        sum += input.read(uint2(samplePos));
    }
    
    output.write(sum / float(samples), gid);
}

// MARK: - Bloom Kernels

// Threshold and downsample for bloom
kernel void bloomThreshold(
    texture2d<float, access::read> input [[texture(0)]],
    texture2d<float, access::write> output [[texture(1)]],
    constant float4 &params [[buffer(0)]],  // x = threshold, y = softKnee
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= output.get_width() || gid.y >= output.get_height()) return;
    
    // 2x2 downsample
    uint2 srcCoord = gid * 2;
    float4 s0 = input.read(srcCoord + uint2(0, 0));
    float4 s1 = input.read(srcCoord + uint2(1, 0));
    float4 s2 = input.read(srcCoord + uint2(0, 1));
    float4 s3 = input.read(srcCoord + uint2(1, 1));
    
    float4 avg = (s0 + s1 + s2 + s3) * 0.25;
    
    float threshold = params.x;
    float softKnee = params.y * threshold;
    float3 thresholded = softThreshold(avg.rgb, threshold, softKnee);
    
    output.write(float4(thresholded, 1.0), gid);
}

// Downsample for bloom mip chain
kernel void bloomDownsample(
    texture2d<float, access::read> input [[texture(0)]],
    texture2d<float, access::write> output [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= output.get_width() || gid.y >= output.get_height()) return;
    
    uint2 srcCoord = gid * 2;
    uint2 maxCoord = uint2(input.get_width() - 1, input.get_height() - 1);
    
    float4 s0 = input.read(min(srcCoord + uint2(0, 0), maxCoord));
    float4 s1 = input.read(min(srcCoord + uint2(1, 0), maxCoord));
    float4 s2 = input.read(min(srcCoord + uint2(0, 1), maxCoord));
    float4 s3 = input.read(min(srcCoord + uint2(1, 1), maxCoord));
    
    float4 avg = (s0 + s1 + s2 + s3) * 0.25;
    output.write(avg, gid);
}

// Upsample and combine for bloom
kernel void bloomUpsample(
    texture2d<float, access::read> input [[texture(0)]],
    texture2d<float, access::read_write> output [[texture(1)]],
    constant float &intensity [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= output.get_width() || gid.y >= output.get_height()) return;
    
    // Bilinear upsample
    float2 uv = (float2(gid) + 0.5) / float2(output.get_width(), output.get_height());
    float2 srcSize = float2(input.get_width(), input.get_height());
    float2 srcCoord = uv * srcSize - 0.5;
    
    int2 coord0 = int2(floor(srcCoord));
    float2 frac = srcCoord - float2(coord0);
    
    int2 c00 = clamp(coord0, int2(0), int2(srcSize) - 1);
    int2 c10 = clamp(coord0 + int2(1, 0), int2(0), int2(srcSize) - 1);
    int2 c01 = clamp(coord0 + int2(0, 1), int2(0), int2(srcSize) - 1);
    int2 c11 = clamp(coord0 + int2(1, 1), int2(0), int2(srcSize) - 1);
    
    float4 s00 = input.read(uint2(c00));
    float4 s10 = input.read(uint2(c10));
    float4 s01 = input.read(uint2(c01));
    float4 s11 = input.read(uint2(c11));
    
    float4 upsampled = mix(mix(s00, s10, frac.x), mix(s01, s11, frac.x), frac.y);
    
    float4 existing = output.read(gid);
    output.write(existing + upsampled * intensity, gid);
}

// MARK: - Halation Kernel

kernel void halationBlur(
    texture2d<float, access::read> input [[texture(0)]],
    texture2d<float, access::write> output [[texture(1)]],
    constant float &radius [[buffer(0)]],
    constant float3 &tintColor [[buffer(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    int width = input.get_width();
    int height = input.get_height();
    if (int(gid.x) >= width || int(gid.y) >= height) return;
    
    // Large radius blur for halation
    float pixelRadius = radius * 100.0;
    int sampleRadius = int(pixelRadius);
    sampleRadius = min(sampleRadius, 30);
    
    float4 sum = float4(0.0);
    float weightSum = 0.0;
    
    for (int dy = -sampleRadius; dy <= sampleRadius; dy += 2) {
        for (int dx = -sampleRadius; dx <= sampleRadius; dx += 2) {
            float dist = length(float2(dx, dy));
            if (dist <= pixelRadius) {
                float weight = exp(-dist * dist / (2.0 * pixelRadius * pixelRadius / 9.0));
                int2 samplePos = int2(gid) + int2(dx, dy);
                samplePos = clamp(samplePos, int2(0), int2(width - 1, height - 1));
                sum += input.read(uint2(samplePos)) * weight;
                weightSum += weight;
            }
        }
    }
    
    float4 blurred = sum / max(weightSum, 1.0);
    // Tint the halation
    blurred.rgb *= tintColor;
    output.write(blurred, gid);
}

// MARK: - Final Composite Shader

struct VertexOut {
    float4 position [[position]];
    float2 uv;
};

vertex VertexOut compositeVertex(uint vertexID [[vertex_id]]) {
    VertexOut out;
    
    // Full-screen triangle
    float2 positions[3] = {
        float2(-1.0, -1.0),
        float2(3.0, -1.0),
        float2(-1.0, 3.0)
    };
    
    float2 uvs[3] = {
        float2(0.0, 1.0),
        float2(2.0, 1.0),
        float2(0.0, -1.0)
    };
    
    out.position = float4(positions[vertexID], 0.0, 1.0);
    out.uv = uvs[vertexID];
    
    return out;
}

fragment float4 compositeFragment(
    VertexOut in [[stage_in]],
    texture2d<float> sourceTexture [[texture(0)]],
    texture2d<float> bloomTexture [[texture(1)]],
    texture2d<float> halationTexture [[texture(2)]],
    constant PostProcessUniforms &uniforms [[buffer(0)]]
) {
    constexpr sampler linearSampler(filter::linear, address::clamp_to_edge);
    
    float2 uv = in.uv;
    
    // Echo/Ghost effect - must be applied first before other effects
    float3 color;
    if (uniforms.echoEnabled && uniforms.echoCount > 1) {
        float2 dir = float2(cos(uniforms.echoAngle), sin(uniforms.echoAngle));
        
        float totalWeight = 0.0;
        color = float3(0.0);
        
        for (int i = 0; i < uniforms.echoCount && i < 8; i++) {
            float t = float(i) / float(uniforms.echoCount - 1);
            float2 offset = dir * t * uniforms.echoDistance;
            float2 sampleUV = uv - offset;  // Offset backwards so main image is on top
            
            float weight = pow(1.0 - uniforms.echoDecay, float(i));
            
            float3 sampleColor;
            if (uniforms.echoColorShift && i > 0) {
                // RGB separation for echoes
                float colorOffset = uniforms.echoColorShiftAmount * 0.01 * float(i);
                float r = sourceTexture.sample(linearSampler, sampleUV + dir * colorOffset).r;
                float g = sourceTexture.sample(linearSampler, sampleUV).g;
                float b = sourceTexture.sample(linearSampler, sampleUV - dir * colorOffset).b;
                sampleColor = float3(r, g, b);
            } else {
                sampleColor = sourceTexture.sample(linearSampler, sampleUV).rgb;
            }
            
            color += sampleColor * weight;
            totalWeight += weight;
        }
        
        color /= totalWeight;
    } else if (uniforms.chromaticAberrationEnabled) {
        // Chromatic aberration (only if echo not enabled)
        float2 center = float2(0.5, 0.5);
        float2 dir = uv - center;
        float dist = length(dir) * uniforms.chromaticAberrationIntensity * 0.02;
        
        float r = sourceTexture.sample(linearSampler, uv + dir * dist).r;
        float g = sourceTexture.sample(linearSampler, uv).g;
        float b = sourceTexture.sample(linearSampler, uv - dir * dist).b;
        color = float3(r, g, b);
    } else {
        color = sourceTexture.sample(linearSampler, uv).rgb;
    }
    
    // Channel mixer
    if (uniforms.channelMixerEnabled) {
        float3 mixed;
        mixed.r = dot(color, uniforms.channelMixerR);
        mixed.g = dot(color, uniforms.channelMixerG);
        mixed.b = dot(color, uniforms.channelMixerB);
        color = mixed;
    }
    
    // Add bloom
    if (uniforms.bloomIntensity > 0) {
        float3 bloom = bloomTexture.sample(linearSampler, uv).rgb;
        color += bloom * uniforms.bloomIntensity;
    }
    
    // Add halation
    if (uniforms.halationEnabled) {
        float3 halation = halationTexture.sample(linearSampler, uv).rgb;
        color += halation * uniforms.halationIntensity;
    }
    
    // Exposure
    color *= pow(2.0, uniforms.exposure);
    
    // White balance
    color = applyWhiteBalance(color, uniforms.temperature, uniforms.tint);
    
    // Tone mapping
    if (uniforms.toneMapMode == 1) {
        color = reinhardTonemap(color);
    } else if (uniforms.toneMapMode == 2) {
        color = acesTonemap(color);
    } else if (uniforms.toneMapMode == 3) {
        float3 whiteScale = 1.0 / filmicTonemap(float3(11.2));
        color = filmicTonemap(color) * whiteScale;
    }
    
    // Contrast
    color = (color - 0.5) * uniforms.contrast + 0.5;
    
    // Color wheels
    color = applyColorWheels(color, uniforms.shadows, uniforms.midtones, uniforms.highlights);
    
    // Saturation
    float lum = luminance(color);
    color = mix(float3(lum), color, uniforms.saturation);
    
    // Light leaks
    if (uniforms.lightLeaksEnabled) {
        color = applyLightLeak(color, uv, uniforms.lightLeakIntensity,
                               uniforms.lightLeakStyle,
                               float2(uniforms.lightLeakPositionX, uniforms.lightLeakPositionY),
                               uniforms.lightLeakSize, uniforms.time);
    }
    
    // Vignette
    if (uniforms.vignetteEnabled) {
        float2 center = float2(0.5, 0.5);
        float2 diff = uv - center;
        
        float aspect = uniforms.screenWidth / uniforms.screenHeight;
        if (uniforms.vignetteRoundness < 1.0) {
            diff.x *= mix(1.0, aspect, 1.0 - uniforms.vignetteRoundness);
        }
        
        float dist = length(diff) * 2.0;
        float vignette = 1.0 - smoothstep(1.0 - uniforms.vignetteSoftness,
                                          1.0 + uniforms.vignetteSoftness * 0.5, dist);
        vignette = mix(1.0, vignette, uniforms.vignetteIntensity);
        
        color *= vignette;
    }
    
    // Film grain
    if (uniforms.grainEnabled) {
        color = applyGrain(color, uv, uniforms.grainIntensity, uniforms.grainSize,
                          uniforms.grainStyle, uniforms.time);
    }
    
    // Dust
    if (uniforms.dustEnabled) {
        color = applyDust(color, uv, uniforms.dustIntensity, uniforms.time);
    }
    
    // Scratches
    if (uniforms.scratchesEnabled) {
        color = applyScratches(color, uv, uniforms.scratchIntensity, uniforms.time);
    }
    
    // Final clamp
    color = clamp(color, 0.0, 1.0);
    
    return float4(color, 1.0);
}

// MARK: - Simple Passthrough (for before/after)

fragment float4 passthroughFragment(
    VertexOut in [[stage_in]],
    texture2d<float> sourceTexture [[texture(0)]]
) {
    constexpr sampler linearSampler(filter::linear, address::clamp_to_edge);
    return sourceTexture.sample(linearSampler, in.uv);
}
