// OmniRTX_Universal.fx
// Universal Screen-Space Ray-Traced Global Illumination & Reflections for ReShade.
// Compatible with DX9, DX10, DX11, DX12, OpenGL, and Vulkan games supported by ReShade.
//
// Made by Rishon — anyone can use and modify this, please give credit.

#include "ReShade.fxh"

uniform int UI_RayCount <
    ui_type = "slider";
    ui_min = 1; ui_max = 16; ui_step = 1;
    ui_label = "Ray Count";
    ui_tooltip = "Higher = cleaner bounce lighting; 2-4 recommended for gameplay, 8-16 for screenshots.";
> = 3;

uniform int UI_RaySteps <
    ui_type = "slider";
    ui_min = 6; ui_max = 32; ui_step = 1;
    ui_label = "Ray March Steps";
> = 14;

uniform float UI_RayLength <
    ui_type = "slider";
    ui_min = 0.05; ui_max = 1.0; ui_step = 0.01;
    ui_label = "Ray Length (Screen Radius)";
> = 0.32;

uniform float UI_GIIntensity <
    ui_type = "slider";
    ui_min = 0.0; ui_max = 3.0; ui_step = 0.05;
    ui_label = "Indirect GI Intensity";
> = 1.15;

uniform float UI_ReflectionAmount <
    ui_type = "slider";
    ui_min = 0.0; ui_max = 1.5; ui_step = 0.05;
    ui_label = "Glossy Reflection Boost";
> = 0.45;

uniform float UI_AOStrength <
    ui_type = "slider";
    ui_min = 0.0; ui_max = 1.5; ui_step = 0.05;
    ui_label = "Ray-Traced Ambient Occlusion";
> = 0.55;

uniform float UI_DepthFade <
    ui_type = "slider";
    ui_min = 0.1; ui_max = 1.0; ui_step = 0.05;
    ui_label = "Far Sky Fade Threshold";
> = 0.92;

uniform int UI_DebugMode <
    ui_type = "combo";
    ui_items = "Final Composite\0GI Bounce Only\0AO Only\0Reconstructed Normals\0";
    ui_label = "Debug View";
> = 0;

uniform uint FRAME_COUNT < source = "framecount"; >;

texture2D TexOmniGI { Width = BUFFER_WIDTH; Height = BUFFER_HEIGHT; Format = RGBA16F; };
sampler2D SampOmniGI { Texture = TexOmniGI; };

texture2D TexOmniDenoised { Width = BUFFER_WIDTH; Height = BUFFER_HEIGHT; Format = RGBA16F; };
sampler2D SampOmniDenoised { Texture = TexOmniDenoised; };

static const float OMNI_PI = 3.14159265;

float3 GetViewPos(float2 uv)
{
    float depth = ReShade::GetLinearizedDepth(uv);
    float2 ndc = uv * 2.0 - 1.0;
    // Approximate FOV projection in normalized view space for engine-agnostic marching
    float aspect = float(BUFFER_WIDTH) / float(BUFFER_HEIGHT);
    return float3(ndc.x * aspect * depth, -ndc.y * depth, depth);
}

// Reconstructs smooth view-space surface normals using minimum-gradient depth differences.
float3 ReconstructNormal(float2 uv)
{
    float2 px = ReShade::PixelSize;
    float3 pC = GetViewPos(uv);
    float3 pL = GetViewPos(uv - float2(px.x, 0.0));
    float3 pR = GetViewPos(uv + float2(px.x, 0.0));
    float3 pD = GetViewPos(uv - float2(0.0, px.y));
    float3 pU = GetViewPos(uv + float2(0.0, px.y));

    float3 dX = abs(pR.z - pC.z) < abs(pC.z - pL.z) ? (pR - pC) : (pC - pL);
    float3 dY = abs(pU.z - pC.z) < abs(pC.z - pD.z) ? (pU - pC) : (pC - pD);
    return normalize(cross(dY, dX));
}

float InterleavedGradientNoise(float2 pos, uint frame)
{
    float2 p = pos + float2(frame % 64u, (frame * 7u) % 64u) * 5.588238;
    return frac(52.9829189 * frac(dot(p, float2(0.06711056, 0.00583715))));
}

float2 R2Sample(uint idx, float jitter)
{
    return frac(float2(idx * 0.75487766, idx * 0.56984029) + jitter);
}

float3 SampleHemisphereCosine(float3 n, float2 u)
{
    float r = sqrt(saturate(u.x));
    float phi = 2.0 * OMNI_PI * u.y;
    float3 localDir = float3(r * cos(phi), r * sin(phi), sqrt(max(0.0, 1.0 - u.x)));

    float3 up = abs(n.z) < 0.999 ? float3(0.0, 0.0, 1.0) : float3(1.0, 0.0, 0.0);
    float3 tangent = normalize(cross(up, n));
    float3 bitangent = cross(n, tangent);
    return normalize(tangent * localDir.x + bitangent * localDir.y + n * localDir.z);
}

void PS_OmniTrace(float4 vpos : SV_Position, float2 uv : TEXCOORD, out float4 outGI : SV_Target)
{
    float depth = ReShade::GetLinearizedDepth(uv);
    if (depth >= UI_DepthFade)
    {
        outGI = float4(0.0, 0.0, 0.0, 1.0);
        return;
    }

    float3 origin = GetViewPos(uv);
    float3 normal = ReconstructNormal(uv);
    float3 viewDir = normalize(-origin);

    float jitter = InterleavedGradientNoise(vpos.xy, FRAME_COUNT);
    float3 accumGI = 0.0;
    float  accumAO = 0.0;

    [loop]
    for (int i = 0; i < UI_RayCount; ++i)
    {
        float2 u = R2Sample(uint(i) + (FRAME_COUNT % 16u) * 16u, jitter);
        float3 dir = SampleHemisphereCosine(normal, u);
        if (i == 0 && UI_ReflectionAmount > 0.01)
        {
            float3 reflDir = reflect(-viewDir, normal);
            dir = normalize(lerp(dir, reflDir, 0.45));
        }

        float2 rayDirSS = float2(dir.x, -dir.y);
        float stepScale = UI_RayLength / float(UI_RaySteps);
        float hitFound = 0.0;
        float3 hitColor = 0.0;

        [loop]
        for (int s = 1; s <= UI_RaySteps; ++s)
        {
            float t = (float(s) + jitter * 0.5) * stepScale;
            float2 sampleUV = uv + rayDirSS * t;
            if (any(sampleUV < 0.001) || any(sampleUV > 0.999))
                break;

            float sampleDepth = ReShade::GetLinearizedDepth(sampleUV);
            float expectedDepth = depth + dir.z * t * 0.5;
            float thickness = 0.025 + depth * 0.04;

            if (expectedDepth > sampleDepth && (expectedDepth - sampleDepth) < thickness)
            {
                hitColor = tex2Dlod(ReShade::BackBuffer, float4(sampleUV, 0, 0)).rgb;
                // Soft firefly clamp so bloomed UI/lights don't explode the denoiser
                float lum = dot(hitColor, float3(0.2126, 0.7152, 0.0722));
                if (lum > 1.2)
                    hitColor *= (1.2 / lum);
                hitFound = 1.0 - saturate(float(s) / float(UI_RaySteps));
                break;
            }
        }

        accumGI += hitColor * hitFound;
        accumAO += hitFound;
    }

    float invRays = 1.0 / float(max(1, UI_RayCount));
    float ao = 1.0 - saturate(accumAO * invRays * UI_AOStrength);
    outGI = float4(accumGI * invRays, ao);
}

void PS_OmniDenoise(float4 vpos : SV_Position, float2 uv : TEXCOORD, out float4 outFiltered : SV_Target)
{
    float centerDepth = ReShade::GetLinearizedDepth(uv);
    float3 centerNormal = ReconstructNormal(uv);
    float4 sum = tex2D(SampOmniGI, uv);
    float totalW = 1.0;

    float2 px = ReShade::PixelSize * 2.0;

    [unroll]
    for (int y = -2; y <= 2; ++y)
    {
        [unroll]
        for (int x = -2; x <= 2; ++x)
        {
            if (x == 0 && y == 0) continue;
            float2 sUV = uv + float2(x, y) * px;
            float sDepth = ReShade::GetLinearizedDepth(sUV);
            float3 sNorm = ReconstructNormal(sUV);

            float wD = exp(-abs(centerDepth - sDepth) * 60.0);
            float wN = pow(saturate(dot(centerNormal, sNorm)), 16.0);
            float w = wD * wN;

            sum += tex2D(SampOmniGI, sUV) * w;
            totalW += w;
        }
    }

    outFiltered = sum / totalW;
}

float3 PS_OmniComposite(float4 vpos : SV_Position, float2 uv : TEXCOORD) : SV_Target
{
    float3 base = tex2D(ReShade::BackBuffer, uv).rgb;
    float4 giAo = tex2D(SampOmniDenoised, uv);

    if (UI_DebugMode == 1) return giAo.rgb * UI_GIIntensity;
    if (UI_DebugMode == 2) return giAo.aaa;
    if (UI_DebugMode == 3) return ReconstructNormal(uv) * 0.5 + 0.5;

    float depth = ReShade::GetLinearizedDepth(uv);
    float skyFade = 1.0 - smoothstep(UI_DepthFade * 0.85, UI_DepthFade, depth);

    float3 lit = base * lerp(1.0, giAo.a, skyFade);
    lit += giAo.rgb * (base * 0.65 + 0.35) * UI_GIIntensity * skyFade;
    return saturate(lit);
}

technique OmniRTX_Universal
{
    pass TracePass
    {
        VertexShader = PostProcessVS;
        PixelShader  = PS_OmniTrace;
        RenderTarget = TexOmniGI;
    }
    pass DenoisePass
    {
        VertexShader = PostProcessVS;
        PixelShader  = PS_OmniDenoise;
        RenderTarget = TexOmniDenoised;
    }
    pass CompositePass
    {
        VertexShader = PostProcessVS;
        PixelShader  = PS_OmniComposite;
    }
}
